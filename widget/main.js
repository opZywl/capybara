const { app, BrowserWindow, ipcMain, screen, Notification, shell, dialog, Tray, Menu } = require('electron')
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')
const { createUsageTracker } = require('./usage')
const swap = require('./swap')
const renew = require('./renew')
const git = require('./git')
const capy = require('./capy')
const autostart = require('./autostart')

const DATA_DIR = process.env.CLAUDE_CONFIG_DIR
  ? path.join(process.env.CLAUDE_CONFIG_DIR, 'capybara')
  : path.join(os.homedir(), '.capybara')

if (process.env.CLAUDE_CONFIG_DIR) {
  fs.mkdirSync(DATA_DIR, { recursive: true })
  app.setPath('userData', path.join(DATA_DIR, 'electron'))
}

const EXTERNAL_CONFIG = path.join(DATA_DIR, 'config.json')

swap.setStateDir(DATA_DIR)
renew.setStateDir(DATA_DIR)

// Se o processo principal morrer, tem que sobrar rastro em algum lugar.
const ERROS = path.join(DATA_DIR, 'erros.log')
function anota(assunto, detalhe) {
  try {
    fs.mkdirSync(DATA_DIR, { recursive: true })
    fs.appendFileSync(ERROS, `${new Date().toISOString()} ${assunto} ${detalhe}\n`)
    const st = fs.statSync(ERROS)
    if (st.size > 512 * 1024) fs.truncateSync(ERROS, 0)
  } catch {}
}
process.on('uncaughtException', (e) => anota('EXCECAO', (e && e.stack) || String(e)))
process.on('unhandledRejection', (e) => anota('PROMESSA', (e && e.stack) || String(e)))

let win
let pollTimer
let uso = null
let tickRodando = false
let tickLogo = false
let config
let bandeja
// so o "Sair" da bandeja e o quit do sistema encerram de verdade; o X esconde
let saindoDeVez = false

function loadConfig() {
  const defaults = {
    plan: 'max5x',
    startWithWindows: true,
    desktopShortcut: true,
    fecharVaiPraBandeja: true,
    sessionTokenBudget: 630000000,
    weeklyTokenBudget: 3450000000,
    weeklyAnchorIso: null,
    alerts: true,
    alertThresholds: [80, 95],
    fireThreshold: 90,
    capyThreshold: 85,
    pollIntervalMs: 4000,
    activeThresholdMs: 20000,
    sleepThresholdMs: 300000,
    cswap: true,
    // o gerenciador so consulta a API de tempos em tempos (180-270s, ele mesmo
    // ajusta). Ligado, o widget dispara a consulta no instante em que ele
    // libera, em vez de esperar o proximo tick da troca automatica.
    cswapRefresh: true,
    autoSwitchOnStart: true,
    // Aquecer = uma chamada minima em cada conta so pra iniciar a janela de
    // 5h e renovar o OAuth. Sem isso, chegar no PC com todas frias custa a
    // primeira janela inteira e so revela conta com token vencido na hora do
    // aperto.
    aquecerAoAbrir: true,
    aquecerModelo: 'haiku',
    aquecerStagger: 0,
  }
  for (const p of [EXTERNAL_CONFIG, path.join(__dirname, 'config.json')]) {
    try {
      return { ...defaults, ...JSON.parse(fs.readFileSync(p, 'utf8')) }
    } catch {}
  }
  return defaults
}

// O alerta tem que usar o mesmo numero que aparece na tela. Enquanto houver
// conta ativa, e o limite real dela; sem isso, cai na estimativa local.
let ultimosReais = null
function limitesReais() {
  return ultimosReais
}
const armed = new Set()
function checkAlerts(config, d, reais) {
  if (!config.alerts || !Notification.isSupported()) return
  const ths = config.alertThresholds || [80, 95]
  const scopes = [
    ['sessão', reais && reais.session != null ? reais.session : d.session.pct],
    ['uso semanal', reais && reais.week != null ? reais.week : d.week.pct],
  ]
  for (const [name, pct] of scopes) {
    for (const t of ths) {
      const key = `${name}:${t}`
      if (pct >= t) {
        if (!armed.has(key)) {
          armed.add(key)
          new Notification({
            title: 'Capybara',
            body: `Sua ${name} passou de ${t}% — agora em ${Math.round(pct)}%`,
            silent: false,
          }).show()
        }
      } else {
        armed.delete(key)
      }
    }
  }
}

function createWindow() {
  config = loadConfig()
  const area = screen.getPrimaryDisplay().workArea
  const W = 336
  const H = 600
  const saved = loadWindowState()
  const [x, y] = saved
    ? clampToScreen(saved.right - W, saved.bottom - H, W, H)
    : [area.x + area.width - W - 20, area.y + area.height - H - 20]

  win = new BrowserWindow({
    width: W,
    height: H,
    x,
    y,
    // sem icone aqui o Windows usa o do Electron no alt-tab e ao minimizar
    icon: path.join(__dirname, 'icon.png'),
    frame: false,
    transparent: true,
    backgroundColor: '#00000000',
    resizable: false,
    alwaysOnTop: true,
    skipTaskbar: true,
    hasShadow: false,
    fullscreenable: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  })

  win.setAlwaysOnTop(true, 'floating')
  // alt+f4 e o fechar do sistema passam por aqui, nao pelo X do widget
  win.on('close', (e) => {
    if (saindoDeVez) return
    if (config.fecharVaiPraBandeja === false || !criaBandeja()) return
    e.preventDefault()
    escondeNaBandeja()
  })
  win.on('show', () => {
    atualizaMenuBandeja()
    agendaTick(0)
  })
  win.on('hide', atualizaMenuBandeja)
  win.on('restore', () => agendaTick(0))
  win.on('move', saveWindowState)
  win.on('moved', saveWindowState)
  win.loadFile(path.join(__dirname, 'renderer', 'index.html'))

  win.webContents.once('did-finish-load', () => {
    win.webContents.send('config', config)
    agendaTick(0)
  })
  win.webContents.on('did-finish-load', esqueceEnvios)
}

const INTERVALO_ESCONDIDO_MS = 15000

function intervaloDoTick() {
  const base = Number(config.pollIntervalMs) > 0 ? Number(config.pollIntervalMs) : 4000
  return win && !win.isDestroyed() && win.isVisible() && !win.isMinimized() ? base : Math.max(base, INTERVALO_ESCONDIDO_MS)
}

function agendaTick(ms) {
  if (saindoDeVez) return
  if (tickRodando) {
    if (ms === 0) tickLogo = true
    return
  }
  clearTimeout(pollTimer)
  pollTimer = setTimeout(tick, ms == null ? intervaloDoTick() : ms)
}

async function tick() {
  pollTimer = null
  if (saindoDeVez || !win || win.isDestroyed()) return
  tickRodando = true
  try {
    tickSwap()
  } catch (err) {
    anota('CONTAS', String((err && err.stack) || err))
  }
  try {
    if (!uso) uso = createUsageTracker({ watch: true, indice: path.join(DATA_DIR, 'uso-indice.json') })
    const data = await uso.refresh(config)
    if (win && !win.isDestroyed()) {
      win.webContents.send('usage', data)
      checkAlerts(config, data, limitesReais())
    }
  } catch (err) {
    anota('USO', String((err && err.stack) || err))
    if (win && !win.isDestroyed()) win.webContents.send('usage-error', String(err))
  }
  tickRodando = false
  const logo = tickLogo
  tickLogo = false
  if (win && !win.isDestroyed()) agendaTick(logo ? 0 : undefined)
}

// Cresce e encolhe ancorado no canto inferior direito da propria janela, nao
// no canto da tela: quem arrastou o widget pra outro lugar continua la.
ipcMain.on('resize', (_e, w, h) => {
  if (!win || win.isDestroyed()) return
  const width = Math.max(280, Math.round(w))
  const height = Math.max(200, Math.round(h))
  const [ow, oh] = win.getContentSize()
  const [x, y] = win.getPosition()
  win.setContentSize(width, height)
  win.setPosition(...clampToScreen(x + (ow - width), y + (oh - height), width, height))
  saveWindowState()
})

function clampToScreen(x, y, width, height) {
  const area = screen.getDisplayMatching({ x, y, width, height }).workArea
  return [
    Math.round(Math.min(Math.max(x, area.x), area.x + area.width - width)),
    Math.round(Math.min(Math.max(y, area.y), area.y + area.height - height)),
  ]
}

const WINDOW_STATE = path.join(DATA_DIR, 'window.json')
let saveWindowTimer = null
function saveWindowState() {
  clearTimeout(saveWindowTimer)
  saveWindowTimer = setTimeout(() => {
    if (!win || win.isDestroyed()) return
    const normal = win.isMinimized() ? win.getNormalBounds() : null
    const [x, y] = normal ? [normal.x, normal.y] : win.getPosition()
    const [w, h] = normal ? [normal.width, normal.height] : win.getContentSize()
    try {
      fs.mkdirSync(DATA_DIR, { recursive: true })
      fs.writeFileSync(WINDOW_STATE, JSON.stringify({ right: x + w, bottom: y + h }))
    } catch {}
  }, 500)
}
function loadWindowState() {
  try {
    const s = JSON.parse(fs.readFileSync(WINDOW_STATE, 'utf8'))
    if (Number.isFinite(s.right) && Number.isFinite(s.bottom)) return s
  } catch {}
  return null
}

ipcMain.on('open-usage', () => shell.openExternal('https://claude.ai/settings/usage'))
ipcMain.on('open-site', () => shell.openExternal('https://lucas-lima.xyz/'))

// claude-swap: le a lista de contas e o cache de uso dele, sem escrever nada.
// Enquanto a conta propria do widget nao estiver conectada, a conta ativa do
// cswap alimenta os medidores de sessao e semana.
let ultimoLog = ''
// Atividade e o que esta acontecendo agora: o que ficou da sessao anterior nao
// volta pra tela. Este carimbo e o piso de tudo que aparece no painel.
const abertoEm = Date.now()
// O log da troca automatica conta o que ela faz; o que a pessoa manda daqui
// tambem e atividade, entao entra na mesma lista.
const feitosAqui = []
function registra(texto, nivel = 'INFO') {
  const d = new Date()
  const hora = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
  const dia = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  feitosAqui.push({
    hora,
    // sem isto a linha nao tem como entrar na ordem junto com a do gerenciador
    ordem: `${dia} ${hora}`,
    nivel,
    texto,
    daqui: true,
  })
  if (feitosAqui.length > 40) feitosAqui.shift()
  ultimoLog = ''
}
let ultimoVigia = 0
let ultimosEnvios = {}
function esqueceEnvios() {
  ultimosEnvios = {}
  ultimoLog = ''
}
function mandaSeMudou(canal, valor) {
  if (!win.isVisible()) return
  const chave = JSON.stringify(valor, (k, x) =>
    typeof x !== 'number' ? x : k === 'resetMs' ? Math.floor(x / 60000) : k === 'ageMs' ? Math.round(x / 60000) : x,
  )
  if (ultimosEnvios[canal] === chave) return
  ultimosEnvios[canal] = chave
  win.webContents.send(canal, valor)
}
function tickSwap() {
  if (!win || win.isDestroyed()) return
  if (config.cswap === false) {
    mandaSeMudou('accounts', null)
    return
  }
  // vigia: subir a troca automatica so na abertura nao basta — ela pode cair
  // no meio do dia e ninguem percebe ate o limite estourar
  if (Date.now() - ultimoVigia > 60000) {
    ultimoVigia = Date.now()
    garanteAutoSwitch().then((subiu) => {
      if (subiu) anunciaAutoSwitch(true)
    })
  }
  let data = null
  try {
    data = swap.readAccounts()
  } catch (err) {
    anota('CONTAS', String((err && err.stack) || err))
    mandaSeMudou('accounts', { erro: String((err && err.message) || err), accounts: [] })
    return
  }
  mandaSeMudou('accounts', data)
  const log = win.isVisible() ? swap.readLog(80, abertoEm) : null
  const carimbo = log && `${log.carimbo}|${feitosAqui.length}`
  if (log && carimbo !== ultimoLog) {
    ultimoLog = carimbo
    win.webContents.send('log', swap.misturaLog(log.linhas, feitosAqui))
  }
  if (!data) return
  if (config.cswapRefresh) swap.refresh(data.nextPollMs)
  const active = data.accounts.find((a) => a.active)
  const five = active && active.five
  const seven = active && active.seven
  ultimosReais = five || seven ? { session: five ? five.pct : null, week: seven ? seven.pct : null } : null
  mandaSeMudou(
    'real-usage',
    five || seven
      ? {
          session: five || { pct: 0, resetMs: null },
          week: seven || { pct: 0, resetMs: null },
          source: 'cswap',
        }
      : null,
  )
}

// Painel do claude-swap: toda escrita vira uma chamada do CLI `cswap`.
const IDENT = /^[A-Za-z0-9._@+-]{1,120}$/
const ALIAS = /^[A-Za-z0-9._-]{1,40}$/
const CONFIG_KEYS = {
  'autoswitch.threshold': (v) => (Number(v) >= 50 && Number(v) <= 99.9 ? String(Number(v)) : null),
  'autoswitch.intervalSeconds': (v) => (Number.isInteger(+v) && +v >= 15 ? String(+v) : null),
  'autoswitch.cooldownSeconds': (v) => (Number.isInteger(+v) && +v >= 0 ? String(+v) : null),
  'autoswitch.hysteresisPct': (v) => (Number(v) >= 0 && Number(v) <= 100 ? String(Number(v)) : null),
  'autoswitch.strategy': (v) => (v === 'best' || v === 'consume-first' ? v : null),
  'autoswitch.weeklyReserve': (v) => (v === true || v === 'true' ? 'true' : 'false'),
  'autoswitch.includeApiKeyAccounts': (v) => (v === true || v === 'true' ? 'true' : 'false'),
  'autoswitch.unhealthyTicks': (v) => (Number.isInteger(+v) && +v >= 1 && +v <= 100 ? String(+v) : null),
  'autoswitch.model': (v) => (/^[A-Za-z0-9 .,-]{1,80}$/.test(String(v)) ? String(v).trim() : null),
  'ui.theme': (v) => (/^[a-z-]{1,20}$/.test(String(v)) ? String(v) : null),
}

const fail = (message) => ({ ok: false, message })
function optAliasSlot(payload, args) {
  const alias = String(payload.alias || '').trim()
  if (alias) {
    if (!ALIAS.test(alias) || /^\d+$/.test(alias)) return fail('apelido invalido')
    args.push('--alias', alias)
  }
  const slot = payload.slot === '' || payload.slot == null ? null : Number(payload.slot)
  if (slot != null) {
    if (!Number.isInteger(slot) || slot < 1 || slot > 99) return fail('slot invalido')
    args.push('--slot', String(slot))
  }
  return null
}
const done = (message, r) => ({
  ok: !r || r.ok,
  message: r && !r.ok ? (r.stderr || r.stdout || '').trim().split('\n').slice(-3).join(' ') || message : message,
})

function nomeDa(numero) {
  const conta = swap.readAccounts().accounts.find((c) => String(c.number) === String(numero))
  return conta ? conta.alias || conta.email.split('@')[0] : ''
}
function comNome(numero) {
  const nome = nomeDa(numero)
  return nome ? `${numero} (${nome})` : String(numero)
}
const NADA = 'nada foi adicionado'
function apelidoComDono(r) {
  const m = /Alias '([^']+)' is already used by account (\d+)/.exec(r.stderr)
  return m && `${m[1]} já é da conta ${comNome(m[2])}`
}
function recadoDoAdd(r) {
  const texto = `${r.stdout}\n${r.stderr}`
  const acha = (re) => (re.exec(texto) || [])[1]
  if (apelidoComDono(r)) return fail(`o apelido ${apelidoComDono(r)}; ${NADA}`)
  if (/No active Claude account/.test(texto)) return fail(`o Claude Code está sem login; use /login nele e tente de novo`)
  if (/Cancelled/.test(texto)) {
    const slot = acha(/Slot (\d+) already occupied/)
    if (!slot) return fail(`o cswap cancelou; ${NADA}`)
    return fail(`o slot ${slot} já é da conta ${nomeDa(slot) || slot}; ${NADA}. Escolha outro ou deixe em branco`)
  }
  const renovada = acha(/^Updated (?:credentials|token|API key) for Account (\d+)/m)
  const numero = renovada || acha(/^Added Account (\d+)/m)
  const conta = numero ? `conta ${comNome(numero)}` : 'conta'
  const antes = acha(/^Moved from slot (\d+)/m)
  const recado = renovada ? 'já estava guardada; o login dela foi atualizado' : `guardada${antes ? `; ela saiu do slot ${antes}` : ''}`
  return { ...done(`${conta} ${recado}`, r), numero }
}
function semContaEmUso() {
  if (!swap.temContas()) return 'adicione uma conta antes'
  const { activeNumber, foraDaLista } = swap.readAccounts()
  if (activeNumber) return null
  return foraDaLista
    ? 'a conta que está no Claude Code ainda não foi guardada aqui; adicione ela antes'
    : 'nenhuma conta em uso; clique no nome de uma para entrar com ela'
}
const quantas = (n, uma, varias) => (n ? [`${n} ${n === 1 ? uma : varias}`] : [])
function recadoDoImport(r) {
  const feito = r.ok && /Done: (\d+) imported, (\d+) overwritten, (\d+) skipped(?:, (\d+) replaced)?/.exec(r.stderr)
  if (!feito) return done('contas importadas', r)
  const [novas, trocadas, puladas, mortas] = feito.slice(1).map((n) => Number(n || 0))
  const atualizadas = trocadas + mortas
  if (!novas && !atualizadas) {
    if (!puladas) return fail('o arquivo não tem nenhuma conta')
    return fail('nada mudou: as contas do arquivo já estão aqui. Para trocar o login delas, marque "Sobrescrever contas que já existem"')
  }
  const partes = [
    ...quantas(novas, 'conta nova', 'contas novas'),
    ...quantas(atualizadas, 'com o login atualizado', 'com o login atualizado'),
    ...quantas(puladas, 'já estava aqui', 'já estavam aqui'),
  ]
  const { activeNumber } = swap.readAccounts()
  const chegouLogin = swap.loginDaConta(activeNumber) === 'sem-login'
  const agora = semContaEmUso() || (chegouLogin ? `clique em ${nomeDa(activeNumber)} para usar o login importado` : '')
  return { ok: true, message: `${partes.join(', ')}${agora ? `. ${agora[0].toUpperCase()}${agora.slice(1)}` : ''}` }
}
const SEM_TROCA = {
  'only-one-account': 'só há uma conta guardada; adicione outra para poder trocar',
  'usage-unavailable': 'falta a leitura de uso de alguma conta, então não dá para comparar. Use "Rotacionar para a próxima"',
  'candidates-exhausted': 'todas as outras contas estão no limite; a conta não mudou',
  'no-valid-target': 'nenhuma outra conta está na rotação e com login; a conta não mudou',
}
async function rotaciona(...args) {
  if (!swap.temContas()) return fail('adicione uma conta antes')
  const { ok, data, error } = await swap.runJson(['switch', ...args, '--json'])
  if (!ok || !data) return fail(error || 'o cswap não respondeu')
  const conta = data.to && comNome(data.to.number)
  if (data.switched) return { ok: true, message: `agora na conta ${conta}` }
  if (data.reason === 'already-best') return { ok: true, message: `conta ${conta} já é a que tem mais folga` }
  if (data.reason === 'already-active' && !args.length) return rotaciona('--strategy', 'next-available')
  return fail(semContaEmUso() || SEM_TROCA[data.reason] || data.message)
}
const TRANQUILA = 'nada a fazer, a conta ativa está tranquila'
const SEM_LEITURA = 'nada foi trocado: não deu para ler o uso das contas agora'
const SEM_ACAO = {
  'below-threshold': TRANQUILA,
  'already-consuming-soonest': TRANQUILA,
  'already-consuming-priority': TRANQUILA,
  cooldown: 'nada foi trocado: a última troca foi há pouco, e ainda corre a espera mínima entre trocas',
  'active-usage-unknown': SEM_LEITURA,
  'active-idle': 'nada foi trocado: o Claude Code está parado, e o uso volta a ser lido na sua próxima mensagem',
  'stale-usage': SEM_LEITURA,
  'reset-unknown': SEM_LEITURA,
  'active-api-key': 'a conta em uso é de API key, que não tem limite para acompanhar',
}
const SO_COM_CONTA_EM_USO = new Set(['auto-once', 'auto-dry', 'renew-all', 'renew-force', 'renew-dry', 'renew-sync'])

const AUTO_RECENTE_MS = 5000
const AUTO_NO_PAINEL_MS = 60000

async function swapState(rapido = false) {
  const versao = await swap.readVersion()
  const instalado = swap.instalado()
  const present = swap.isPresent()
  const [settings, auto] = await Promise.all([
    instalado ? (rapido && swap.ajustesConhecidos()) || swap.readSettings() : null,
    swap.detectAuto(AUTO_NO_PAINEL_MS),
  ])
  return {
    present,
    instalado,
    accounts: present ? swap.readAccounts() : null,
    settings,
    auto: { ...auto, saidaAoVivo: swap.temSaidaAoVivo() },
    versao,
    mappings: present ? swap.readMappings() : [],
  }
}

async function swapAction(action, payload = {}) {
  const id = String(payload.id != null ? payload.id : '')
  const falta = SO_COM_CONTA_EM_USO.has(action) && semContaEmUso()
  if (falta) return fail(falta)
  if (payload.dono) {
    const { accounts } = swap.readAccounts() || {}
    const conta = (accounts || []).find((c) => String(c.number) === id)
    if (!conta || conta.email !== payload.dono || (conta.orgUuid || null) !== (payload.donoOrg || null)) {
      return fail('a lista de contas mudou; confira e tente de novo')
    }
  }
  switch (action) {
    case 'state':
      return { ok: true, state: await swapState() }

    case 'auto-start':
      if (!swap.temContas()) return fail('adicione uma conta antes de ligar a troca automática')
      return naTravaAuto(async () => {
        const atual = await swap.detectAuto(AUTO_RECENTE_MS)
        if (atual.incerto) return fail('não deu pra conferir se a troca automática já está ligada; tente de novo')
        if (atual.running) return { ok: true, message: `auto já estava ligado (pid ${atual.pid})` }
        if (Date.now() - ultimaSubida < 45000) return { ok: true, message: 'auto acabou de subir' }
        const s = await swap.readSettings()
        const get = (k, d) => (s && s.values[k] ? s.values[k].value : d)
        ultimaSubida = Date.now()
        const started = swap.startAuto({
          threshold: get('autoswitch.threshold', 90),
          strategy: get('autoswitch.strategy', 'best'),
          interval: get('autoswitch.intervalSeconds', 60),
        })
        if (!started.pid) {
          ultimaSubida = 0
          return fail('a troca automática não subiu: o gerenciador de contas não foi encontrado')
        }
        return { ok: true, message: `auto ligado (pid ${started.pid})` }
      })
    case 'auto-stop':
      return naTravaAuto(async () => {
        const n = await swap.stopAuto()
        if (n < 0) return fail('não deu pra conferir os processos agora; nada foi parado, tente de novo')
        ultimaSubida = 0
        return { ok: n > 0, message: n > 0 ? 'auto parado' : 'nenhum processo de auto encontrado' }
      })
    // `auto --once` usa o codigo de saida como resposta: 0 trocou, 2 nada a
    // fazer, 3 quis trocar mas nao tinha alvo, 1 erro de verdade.
    case 'auto-once':
    case 'auto-dry': {
      const args = ['auto', '--once']
      if (action === 'auto-dry') args.push('--dry-run')
      const r = await swap.run(args, { timeout: 90000 })
      swap.invalidateAuto()
      const recado = {
        0: action === 'auto-dry' ? 'simulacao: trocaria de conta agora' : 'trocou de conta',
        2: SEM_ACAO[(/no switch: ([a-z-]+)/.exec(r.stdout) || [])[1]] || 'nada foi trocado agora',
        3: 'queria trocar mas nao ha conta disponivel',
      }
      if (r.code === 1 || r.code === -1) {
        return fail((r.stderr || r.stdout || 'falhou').trim().split('\n').slice(-2).join(' '))
      }
      return { ok: true, message: recado[r.code] || `codigo ${r.code}` }
    }

    case 'config-set': {
      const validate = CONFIG_KEYS[payload.key]
      if (!validate) return fail(`chave desconhecida: ${payload.key}`)
      const value = validate(payload.value)
      if (value == null) return fail(`valor invalido para ${payload.key}`)
      const r = await swap.run(['config', 'set', payload.key, value])
      if (r.ok) swap.anotaAjuste(payload.key, value)
      return done(`${payload.key} = ${value}`, r)
    }
    case 'config-unset': {
      if (!CONFIG_KEYS[payload.key]) return fail(`chave desconhecida: ${payload.key}`)
      const r = await swap.run(['config', 'unset', payload.key])
      if (r.ok) swap.voltaAoPadrao(payload.key)
      return done(`${payload.key} voltou ao padrao`, r)
    }

    // Aquecimento. Nao passa por `switch`: o `cswap run` isola a sessao num
    // CLAUDE_CONFIG_DIR proprio, entao a conta ativa fica onde estava mesmo se
    // isto falhar no meio.
    case 'renew-sync': {
      const r = await renew.sincronizaCofre()
      return { ok: r.ok, message: r.message, aquecimento: renew.estado() }
    }
    case 'renew-state':
      return { ok: true, aquecimento: renew.estado() }
    case 'renew-all':
    case 'renew-dry':
    case 'renew-force': {
      const opts = {
        modelo: config.aquecerModelo || renew.MODELO_PADRAO,
        stagger: Number(config.aquecerStagger || 0),
        dryRun: action === 'renew-dry',
        force: action === 'renew-force',
        incluirDesligadas: !!payload.incluirDesligadas,
      }
      const r = await renew.aquecerTodas(opts, (ev) => avisaAquecimento(ev))
      return { ok: r.ok, message: r.message, aquecimento: renew.estado(), itens: r.itens }
    }
    case 'renew-one': {
      if (!IDENT.test(id)) return fail('conta invalida')
      const r = await renew.aquecerTodas(
        {
          apenas: id,
          force: true,
          incluirDesligadas: true,
          modelo: config.aquecerModelo || renew.MODELO_PADRAO,
        },
        (ev) => avisaAquecimento(ev),
      )
      return { ok: r.ok, message: r.message, aquecimento: renew.estado(), itens: r.itens }
    }

    case 'switch': {
      if (!IDENT.test(id)) return fail('conta invalida')
      const emUso = { ok: true, message: `conta ${comNome(id)} já está em uso` }
      const login = swap.loginDaConta(id)
      if (login === 'em-uso') return emUso
      let r = await swap.run(login === 'sem-login' ? ['switch', id, '--force'] : ['switch', id])
      if (r.ok && /Already on/.test(r.stdout)) {
        const { data } = await swap.runJson(['status', '--json'])
        if (!data || !data.active || data.active.usageStatus !== 'no_credentials') return emUso
        r = await swap.run(['switch', id, '--force'])
      }
      return done(`conta ${comNome(id)} ativada`, r)
    }
    case 'switch-best':
      return rotaciona('--strategy', 'best')
    case 'switch-rotate':
      return rotaciona()
    case 'switch-next':
      return rotaciona('--strategy', 'next-available')
    case 'slots-swap': {
      const outro = String(payload.outro || '')
      if (!IDENT.test(id) || !IDENT.test(outro)) return fail('conta invalida')
      if (id === outro) return fail('escolha duas contas diferentes')
      return done(`slots de ${id} e ${outro} trocados`, await swap.run(['swap', id, outro]))
    }
    case 'enable':
      if (!IDENT.test(id)) return fail('conta invalida')
      return done(`conta ${id} de volta a rotacao`, await swap.run(['enable', id]))
    case 'disable':
      if (!IDENT.test(id)) return fail('conta invalida')
      return done(`conta ${id} fora da rotacao`, await swap.run(['disable', id]))
    case 'alias-set': {
      const name = String(payload.name || '').trim()
      if (!IDENT.test(id)) return fail('conta invalida')
      if (!ALIAS.test(name) || /^\d+$/.test(name)) return fail('apelido invalido (letras, numeros, . - _)')
      return done(`apelido ${name} salvo`, await swap.run(['alias', id, name]))
    }
    case 'alias-unset':
      if (!IDENT.test(id)) return fail('conta invalida')
      return done('apelido removido', await swap.run(['alias', id, '--unset']))
    case 'remove':
      if (!IDENT.test(id)) return fail('conta invalida')
      // O cswap pede confirmacao no stdin; a UI ja confirmou antes de chegar aqui.
      return done(`conta ${id} removida`, await swap.run(['remove', id], { stdin: 'y\n' }))
    case 'move': {
      const slot = Number(payload.slot)
      if (!IDENT.test(id) || !Number.isInteger(slot) || slot < 1 || slot > 99) return fail('slot invalido')
      const conta = comNome(id)
      const dono = nomeDa(slot)
      const r = await swap.run(['move', id, String(slot)])
      if (r.ok && /^Already in slot/m.test(r.stdout)) return done(`conta ${conta} já está no slot ${slot}`)
      const trocou = r.ok && /^Swapped Account/m.test(r.stdout)
      return done(`conta ${conta} movida para o slot ${slot}${trocou ? `; o slot ${slot} já era da conta ${dono || slot}, e as duas trocaram de lugar` : ''}`, r)
    }

    case 'add': {
      const args = ['add']
      const extra = optAliasSlot(payload, args)
      if (extra) return extra
      return recadoDoAdd(await swap.run(args))
    }
    case 'add-token': {
      const token = String(payload.token || '').trim()
      if (!token || /\s/.test(token) || token.length > 400) return fail('token invalido')
      const args = ['add-token', '-']
      const extra = optAliasSlot(payload, []) || optAliasSlot({ slot: payload.slot }, args)
      if (extra) return extra
      const email = String(payload.email || '').trim()
      if (email) {
        if (!IDENT.test(email)) return fail('email invalido')
        args.push('--email', email)
      }
      const r = await swap.run(args, { stdin: `${token}\n` })
      const guardou = recadoDoAdd(r)
      const alias = String(payload.alias || '').trim()
      if (!guardou.ok || !alias) return guardou
      if (!guardou.numero) return { ...guardou, message: `${guardou.message}, mas sem o apelido; grave ele com o botão direito na conta` }
      const a = await swap.run(['alias', guardou.numero, alias])
      if (a.ok) return recadoDoAdd(r)
      return { ...guardou, message: `${guardou.message}, mas sem o apelido: ${apelidoComDono(a) || done('', a).message}` }
    }
    case 'token-status': {
      const r = await swap.run(['list', '--token-status'])
      return { ok: r.ok, message: r.ok ? 'diagnostico atualizado' : 'falhou', texto: r.stdout || r.stderr }
    }
    case 'upgrade': {
      const r = await swap.run(['upgrade'], { timeout: 120000 })
      swap.esqueceAjustes()
      let texto = r.stdout || r.stderr || ''
      // Instalacao via `pip install --user` nao e detectada pelo self-upgrade.
      if (/install method/i.test(texto)) {
        texto += `\n\nInstalado com pip --user? Atualize com:\n  python -m pip install --user "${path.join(
          __dirname,
          '..',
          'claude-swap',
        )}" --upgrade\n\nFeche a troca automatica e o painel do terminal antes.`
      }
      return { ok: true, message: 'veja o retorno', texto }
    }

    case 'export': {
      if (!swap.temContas()) return fail('ainda não há conta para exportar')
      const r = await dialog.showSaveDialog(win, {
        title: 'Exportar contas',
        defaultPath: path.join(os.homedir(), 'contas.capybara'),
        filters: [{ name: 'contas do capybara', extensions: ['capybara', 'cswap'] }],
      })
      if (r.canceled || !r.filePath) return { ok: true, message: 'exportacao cancelada' }
      const args = ['export', r.filePath]
      if (payload.completo) args.push('--full')
      if (id) {
        if (!IDENT.test(id)) return fail('conta invalida')
        args.push('--account', id)
      }
      const e = await swap.run(args)
      const fora = [...e.stderr.matchAll(/^Skipping Account-(\d+)/gm)].map((m) => comNome(m[1]))
      if (e.ok && fora.length) return fail(`exportado para ${r.filePath}, mas sem ${fora.join(', ')}: falta o login guardado. Entre com ela no Claude Code, adicione de novo e exporte outra vez`)
      return done(`exportado para ${r.filePath}`, e)
    }
    case 'import': {
      const r = await dialog.showOpenDialog(win, {
        title: 'Importar contas',
        properties: ['openFile'],
        // .cswap continua na lista pra abrir arquivo exportado antes da troca
        filters: [{ name: 'contas do capybara', extensions: ['capybara', 'cswap'] }],
      })
      if (r.canceled || !r.filePaths.length) return { ok: true, message: 'importacao cancelada' }
      const args = ['import', r.filePaths[0]]
      if (payload.sobrescrever) args.push('--force')
      return recadoDoImport(await swap.run(args))
    }
    case 'map': {
      if (!IDENT.test(id)) return fail('conta invalida')
      const r = await dialog.showOpenDialog(win, {
        title: 'Pasta que sempre usa esta conta',
        properties: ['openDirectory'],
      })
      if (r.canceled || !r.filePaths.length) return { ok: true, message: 'mapeamento cancelado' }
      return done(`pasta mapeada para a conta ${id}`, await swap.run(['map', id, r.filePaths[0]]))
    }
    case 'unmap': {
      const dir = String(payload.dir || '')
      if (!dir) return fail('pasta invalida')
      return done('mapeamento removido', await swap.run(['unmap', dir]))
    }

    default:
      return fail(`acao desconhecida: ${action}`)
  }
}

// Comandos do proprio repositorio capybara (os .ps1 da raiz).
ipcMain.handle('capy-action', async (_e, action, payload) => {
  const p = payload || {}
  if (action !== 'state') registra(`capybara: ${action}${p.cmd ? ` ${p.cmd}` : ''}`)
  try {
    if (action === 'state') {
      return {
        ok: true,
        presente: capy.existe(),
        ultimoSync: capy.ultimoSync(),
        syncDesligado: capy.syncDesligado(),
        raizes: capy.raizes(),
      }
    }
    if (action === 'auto-atualizar') {
      const r = await git.pull(capy.repoRoot())
      const sair = config.fecharVaiPraBandeja === false ? 'feche o widget' : 'clique em Sair no ícone da bandeja (o X só esconde)'
      const abrir = app.isPackaged ? 'capybara.cmd --build' : 'capybara.cmd'
      return {
        ok: r.ok,
        message: r.ok ? `capybara: ${r.texto}` : `não deu: ${r.texto}`,
        texto: r.mudou || r.atencao || r.stash ? `${r.texto}\n\nPara usar a versão nova, ${sair} e rode ${abrir}.` : r.texto,
      }
    }
    if (action === 'erros') {
      let texto = ''
      try {
        const linhas = fs.readFileSync(ERROS, 'utf8').split('\n').filter((l) => l.trim())
        texto = linhas.slice(-40).join('\n')
      } catch {
        texto = ''
      }
      return { ok: true, message: `registro em ${ERROS}`, texto: texto || 'nenhum erro registrado ate agora' }
    }
    if (action === 'add-project') {
      const r = await dialog.showOpenDialog(win, {
        title: 'Pasta pra entrar no sync do capybara',
        properties: ['openDirectory'],
      })
      if (r.canceled || !r.filePaths.length) return { ok: true, message: 'cancelado' }
      const saida = await capy.executar('add-project', [r.filePaths[0], '--root'])
      return { ok: saida.ok, message: saida.ok ? 'pasta adicionada' : 'falhou', texto: saida.texto, raizes: capy.raizes() }
    }
    if (action === 'run') {
      const args = Array.isArray(p.args) ? p.args : []
      const saida = await capy.executar(String(p.cmd || ''), args, Number(p.timeout) || 240000)
      return {
        ok: saida.ok,
        // doctor e health saem com codigo != 0 so por acharem avisos, entao o
        // recado nao afirma que quebrou: manda ler o retorno.
        message: saida.ok ? 'pronto' : 'terminou com aviso ou erro — veja abaixo',
        texto: saida.texto,
        ultimoSync: capy.ultimoSync(),
        syncDesligado: capy.syncDesligado(),
      }
    }
    return { ok: false, message: `acao desconhecida: ${action}` }
  } catch (err) {
    return { ok: false, message: String((err && err.message) || err) }
  }
})

// Repositorios: varredura local e barata; fetch e pull so quando pedido.
let gitCache = null
function osNomes(repos) {
  const vistos = repos.slice(0, 3).map((r) => r.nome).join(', ')
  return repos.length > 3 ? `${vistos} e mais ${repos.length - 3}` : vistos
}
ipcMain.handle('git-action', async (_e, action, payload) => {
  const p = payload || {}
  if (action !== 'state') registra(`projetos: ${action}`)
  try {
    if (action === 'state') {
      if (!gitCache) gitCache = await git.scan()
      return { ok: true, repos: gitCache }
    }
    if (action === 'scan') {
      gitCache = await git.scan()
      return { ok: true, repos: gitCache, message: `${gitCache.length} projetos lidos` }
    }
    if (action === 'check') {
      gitCache = await git.fetchAll()
      const atras = gitCache.filter((r) => r.atras > 0).length
      const mudos = gitCache.filter((r) => r.semResposta)
      if (mudos.length && mudos.length === gitCache.length) {
        return { ok: false, repos: gitCache, message: 'nenhum projeto respondeu; confira a internet e o login do Git' }
      }
      const resumo = atras ? `${atras} atrasado(s)` : mudos.length ? 'nenhum atraso no que respondeu' : 'tudo em dia'
      return { ok: !mudos.length, repos: gitCache, message: mudos.length ? `${resumo} · sem resposta: ${osNomes(mudos)}` : resumo }
    }
    if (action === 'pull') {
      if (!p.dir || typeof p.dir !== 'string') return { ok: false, message: 'projeto invalido' }
      const r = await git.pull(p.dir)
      gitCache = await git.scan()
      return { ok: r.ok, repos: gitCache, message: `${path.basename(p.dir)}: ${r.texto || (r.ok ? 'atualizado' : 'falhou')}` }
    }
    if (action === 'pull-all') {
      const res = await git.pullAll()
      gitCache = await git.scan()
      if (!res.length) return { ok: true, repos: gitCache, message: 'nenhum projeto atrasado' }
      const ruins = res.filter((r) => !r.ok)
      const atencao = res.filter((r) => r.ok && (r.atencao || r.stash))
      const guardou = res.filter((r) => r.guardou)
      const parados = res.filter((r) => r.parados && r.parados.length)
      const partes = []
      if (res.length - ruins.length) partes.push(`${res.length - ruins.length} de ${res.length} atualizados`)
      if (atencao.length) partes.push(`suas mudanças conflitaram, veja: ${osNomes(atencao)}`)
      if (guardou.length) partes.push(`arquivos seus guardados em .git/capybara-nao-rastreados: ${osNomes(guardou)}`)
      if (parados.length) partes.push(`submódulo com commit seu ficou como estava: ${osNomes(parados)}`)
      if (ruins.length) partes.push(`falhou: ${osNomes(ruins)}`)
      return { ok: !ruins.length, repos: gitCache, message: partes.join(' · ') || 'nada a fazer' }
    }
    return { ok: false, message: `acao desconhecida: ${action}` }
  } catch (err) {
    return { ok: false, message: String((err && err.message) || err) }
  }
})

ipcMain.handle('swap-action', async (_e, action, payload) => {
  try {
    const r = await swapAction(action, payload || {})
    if (action !== 'state') registra(`contas: ${action} — ${r.message || (r.ok ? 'ok' : 'falhou')}`, r.ok ? 'INFO' : 'WARNING')
    if (action !== 'state') agendaTick(0)
    if (r.ok && action !== 'state') r.state = await swapState(true)
    return r
  } catch (err) {
    return { ok: false, message: String((err && err.message) || err) }
  }
})

ipcMain.on('save-config', (_e, patch) => {
  let obj = {}
  for (const p of [EXTERNAL_CONFIG, path.join(__dirname, 'config.json')]) {
    try {
      obj = JSON.parse(fs.readFileSync(p, 'utf8'))
      break
    } catch {}
  }
  Object.assign(obj, patch)
  try {
    fs.mkdirSync(path.dirname(EXTERNAL_CONFIG), { recursive: true })
    fs.writeFileSync(EXTERNAL_CONFIG, JSON.stringify(obj, null, 2))
  } catch {}
  config = loadConfig()
  armed.clear()
  if (win && !win.isDestroyed()) win.webContents.send('config', config)
  if (config.fecharVaiPraBandeja === false) {
    if (bandeja) bandeja.destroy()
    bandeja = null
  } else {
    criaBandeja()
  }
  applyAutoStart()
})

// O X: com a bandeja ligada ele esconde em vez de encerrar, senao um clique
// errado derruba a troca automatica junto.
ipcMain.on('quit', () => {
  if (config.fecharVaiPraBandeja !== false && criaBandeja()) return escondeNaBandeja()
  encerra()
})
ipcMain.on('esconder', () => {
  if (criaBandeja()) escondeNaBandeja()
})

function encerra() {
  saindoDeVez = true
  app.quit()
}
function escondeNaBandeja() {
  if (!win || win.isDestroyed()) return
  win.hide()
  atualizaMenuBandeja()
}
function mostraDaBandeja() {
  if (!win || win.isDestroyed()) return
  if (win.isMinimized()) win.restore()
  win.show()
  win.focus()
  atualizaMenuBandeja()
}
function atualizaMenuBandeja() {
  if (!bandeja) return
  const escondido = !win || win.isDestroyed() || !win.isVisible()
  bandeja.setContextMenu(
    Menu.buildFromTemplate([
      escondido
        ? { label: 'Abrir capybara', click: mostraDaBandeja }
        : { label: 'Esconder na bandeja', click: escondeNaBandeja },
      { type: 'separator' },
      { label: 'Sair', click: encerra },
    ]),
  )
  bandeja.setToolTip(escondido ? 'capybara (escondido)' : 'capybara')
}
function criaBandeja() {
  if (bandeja) return true
  try {
    bandeja = new Tray(path.join(__dirname, 'icon.png'))
    bandeja.on('click', () => (win && win.isVisible() ? escondeNaBandeja() : mostraDaBandeja()))
    atualizaMenuBandeja()
    return true
  } catch (e) {
    anota('BANDEJA', String((e && e.message) || e))
    bandeja = null
    return false
  }
}

// Respeita a escolha da pessoa em vez de re-registrar a cada abertura.
// Padrao ligado (config.startWithWindows), mas desmarcar realmente desliga.
async function applyAutoStart() {
  if (process.platform !== 'win32') return
  try {
    autostart.usaMesa(app.getPath('desktop'))
  } catch {}
  if (config.startWithWindows !== false) {
    if (!autostart.instalado()) await autostart.instalar(__dirname, app.isPackaged, process.execPath)
  } else {
    autostart.remover()
  }
  if (config.desktopShortcut !== false) {
    if (!autostart.noDesktop()) await autostart.instalarNoDesktop(__dirname, app.isPackaged, process.execPath)
  } else {
    autostart.removerDoDesktop()
  }
}

// Depois de ligar o computador o widget sobe pelo atalho, e a troca automatica
// precisa subir junto — senao nada disso adianta.
const ESTRATEGIA_PT = { best: 'mais folga', 'consume-first': 'consumo primeiro', 'next-available': 'proxima livre' }
let ultimaSubida = 0
// Abrindo o widget, a primeira linha da atividade diz em que pe esta a troca
// automatica — sem isso o painel fica mudo ate o primeiro tick do daemon.
let ultimoAnuncio = { texto: '', em: 0 }
function anuncia(texto, nivel) {
  if (texto === ultimoAnuncio.texto && Date.now() - ultimoAnuncio.em < 60000) return
  ultimoAnuncio = { texto, em: Date.now() }
  registra(texto, nivel)
}
async function anunciaAutoSwitch(subiuAgora) {
  if (config.cswap === false || !swap.temContas()) return
  try {
    // recem-subido o processo ainda nao aparece no detect: nesse caso o que
    // vale e o ajuste gravado, que foi com o que ele subiu
    const atual = subiuAgora ? { running: true } : await swap.detectAuto(AUTO_RECENTE_MS)
    if (atual.incerto) {
      anuncia('não deu pra conferir a troca automática agora; confiro de novo em 1 min', 'WARNING')
      return
    }
    if (!atual.running) {
      anuncia('troca automática desligada', 'WARNING')
      return
    }
    const s = await swap.readSettings()
    const valor = (k, d) => (s && s.values[k] ? s.values[k].value : d)
    const limite = Math.round(Number(atual.threshold != null ? atual.threshold : valor('autoswitch.threshold', 90)))
    const modo = atual.strategy || valor('autoswitch.strategy', 'best')
    anuncia(
      `troca automática ${subiuAgora ? 'ligada agora' : 'no ar'} · troca em ${limite}% · ${ESTRATEGIA_PT[modo] || modo}`,
    )
  } catch {}
}
// A tela precisa ver conta por conta enquanto roda: sao ~10s cada, e um
// botao mudo por um minuto parece travado.
function avisaAquecimento(ev) {
  if (!win || win.isDestroyed()) return
  try {
    win.webContents.send('aquecimento', ev)
  } catch {}
}

// O caso que isto resolve: abrir o PC com todas as contas frias. Aquece so as
// que estao com a janela parada, uma vez, e nunca na frente do usuario.
async function garanteAquecimento() {
  if (config.aquecerAoAbrir === false || config.cswap === false) return false
  if (semContaEmUso()) return false
  try {
    const antes = renew.estado()
    if (!antes.frias) {
      // "nao precisa" nao e o mesmo que "esta no ar": conta que falhou ha pouco
      // esta em recuo, e dizer que a janela dela roda seria mentira no log.
      const emRecuo = antes.contas.filter((c) => c.falha).length
      const noAr = antes.total - emRecuo
      anota(
        'AQUECER',
        `nada a fazer: ${noAr} com a janela no ar${emRecuo ? `, ${emRecuo} em recuo apos falhar` : ''}`,
      )
      return false
    }
    anota('AQUECER', `${antes.frias} de ${antes.total} conta(s) fria(s), aquecendo`)
    const r = await renew.aquecerTodas(
      {
        modelo: config.aquecerModelo || renew.MODELO_PADRAO,
        stagger: Number(config.aquecerStagger || 0),
      },
      (ev) => avisaAquecimento(ev),
    )
    anota('AQUECER', r.message)
    registra(`aquecimento: ${r.message}`, r.ok ? 'INFO' : 'WARNING')
    if (win && !win.isDestroyed()) win.webContents.send('aquecimento', { tipo: 'fim', estado: renew.estado() })
    return true
  } catch (e) {
    anota('AQUECER', `falhou: ${e && e.message}`)
    return false
  }
}

// A cada 20min: devolve pro cofre a rotacao que o claude fez no login vivo.
// Sem isto, uma sequencia de falhas de rede na consulta de uso deixa o cofre
// com uma geracao ja consumida, e a conta morre quando o autoswitch sai dela.
const INTERVALO_SYNC_MS = 20 * 60 * 1000
let syncTimer = null
let ultimoAvisoCofre = null
async function sincronizaCofreAgora() {
  if (config.cswap === false || semContaEmUso()) return
  try {
    const r = await renew.sincronizaCofre()
    if (r.pulado) {
      if (r.message !== ultimoAvisoCofre) {
        registra(r.message, 'WARNING')
        anota('COFRE', r.message)
      }
      ultimoAvisoCofre = r.message
      return
    }
    ultimoAvisoCofre = null
    if (!r.ok) anota('COFRE', `resync falhou: ${r.message}`)
  } catch (e) {
    anota('COFRE', `resync falhou: ${e && e.message}`)
  }
}
function ligaSyncCofre() {
  if (syncTimer) return
  syncTimer = setInterval(sincronizaCofreAgora, INTERVALO_SYNC_MS)
  if (syncTimer.unref) syncTimer.unref()
}

let travaAuto = Promise.resolve()
function naTravaAuto(fn) {
  const p = travaAuto.then(fn, fn)
  travaAuto = p.catch(() => {})
  return p
}

let garantindoAuto = null
function garanteAutoSwitch() {
  if (!garantindoAuto) {
    garantindoAuto = naTravaAuto(sobeAutoSeFaltar).finally(() => {
      garantindoAuto = null
    })
  }
  return garantindoAuto
}

const INCERTOS_ANTES_DE_ARRISCAR = 5
let incertosSeguidos = 0
let anotouSemCswap = false
async function sobeAutoSeFaltar() {
  if (config.autoSwitchOnStart === false || config.cswap === false) return false
  if (!swap.temContas()) return false
  // sem espera nao adianta: se a subida anterior ainda esta engatinhando, o
  // detectAuto nao a enxerga e a gente subiria uma segunda
  if (Date.now() - ultimaSubida < 45000) return false
  try {
    const atual = await swap.detectAuto(AUTO_RECENTE_MS)
    if (atual.incerto) {
      incertosSeguidos += 1
      if (incertosSeguidos < INCERTOS_ANTES_DE_ARRISCAR || swap.autoSalvoVivo(atual.pids || [])) return false
    } else {
      incertosSeguidos = 0
      if (atual.running) return false
    }
    const s = await swap.readSettings()
    const valor = (k, d) => (s && s.values[k] ? s.values[k].value : d)
    ultimaSubida = Date.now()
    const r = swap.startAuto({
      threshold: valor('autoswitch.threshold', 90),
      strategy: valor('autoswitch.strategy', 'best'),
      interval: valor('autoswitch.intervalSeconds', 60),
    })
    if (!r || !r.pid) {
      ultimaSubida = 0
      if (!anotouSemCswap) anota('AUTO', 'a troca automatica nao subiu: cswap nao encontrado')
      anotouSemCswap = true
      return false
    }
    anotouSemCswap = false
    anota('AUTO', `troca automatica subiu (pid ${r.pid}) · ${(r.args || []).join(' ')}`)
    return true
  } catch (e) {
    anota('AUTO', `nao deu pra subir a troca automatica: ${e && e.message}`)
    return false
  }
}

// Uma janela so. Dois widgets brigariam pelo mesmo cswap e pelos mesmos
// arquivos de estado; a segunda tentativa so traz a que ja esta aberta pra
// frente.
const soUm = app.requestSingleInstanceLock()
if (!soUm) {
  anota('SEGUNDA', 'ja tinha um aberto, trazendo ele pra frente')
  app.quit()
} else {
  app.on('second-instance', () => {
    if (!win || win.isDestroyed()) return
    if (win.isMinimized()) win.restore()
    win.show()
    win.focus()
  })

  app.whenReady().then(() => {
    anota('ABRIU', `versao ${app.getVersion()} · empacotado ${app.isPackaged}`)
    if (process.platform === 'win32') app.setAppUserModelId('com.opzywl.capybara')
    createWindow() // define `config`
    if (config.fecharVaiPraBandeja !== false) criaBandeja()
    applyAutoStart()
    // com o daemon parado ninguem segura o arquivo: da pra apagar de verdade a
    // atividade da sessao passada antes de subir a nova
    swap.detectAuto(0).then((a) => {
      if (!a.running && !a.incerto) swap.limpaAutoLog()
      garanteAutoSwitch().then(anunciaAutoSwitch)
      // depois da troca automatica: aquecer leva ~10s por conta e nao pode
      // segurar a subida do resto
      setTimeout(() => garanteAquecimento(), 8000)
      setTimeout(() => {
        sincronizaCofreAgora()
        ligaSyncCofre()
      }, 20000)
    })
  })
}

app.on('window-all-closed', () => {
  clearTimeout(pollTimer)
  if (uso) uso.close()
  encerra()
})
// escondido na bandeja a janela continua viva, entao o `before-quit` e o unico
// lugar que pega o encerramento vindo de fora (desligar o computador, taskkill)
app.on('before-quit', () => {
  saindoDeVez = true
})

module.exports = { garanteAutoSwitch }
