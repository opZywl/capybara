// Quanto custa, em processos, cada leitura do painel, da vigia e da abertura.
//
// O swap.js e o de verdade; child_process, electron, renew, autostart e usage
// sao dublês. Nada do cswap nem do PowerShell roda: cada chamada e contada e
// respondida aqui, e o relogio e adiantado na mao.
const Module = require('node:module')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const cp = require('node:child_process')
const { EventEmitter } = require('node:events')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))
const semRuido = (base) => new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-custo-'))
const raiz = path.join(tmp, 'claude-swap')
fs.mkdirSync(path.join(raiz, 'cache'), { recursive: true })
process.env.XDG_DATA_HOME = tmp
const AJUSTES = path.join(raiz, 'settings.json')
const PADROES = {
  'autoswitch.threshold': 90,
  'autoswitch.strategy': 'best',
  'autoswitch.intervalSeconds': 60,
  'autoswitch.includeApiKeyAccounts': false,
  'autoswitch.model': null,
}
const noArquivo = () => {
  try {
    return JSON.parse(fs.readFileSync(AJUSTES, 'utf8'))
  } catch {
    return {}
  }
}
let marca = Date.now()
const gravaNoArquivo = (o) => {
  fs.writeFileSync(AJUSTES, JSON.stringify(o))
  marca += 5000
  fs.utimesSync(AJUSTES, new Date(marca), new Date(marca))
}
gravaNoArquivo({ 'autoswitch.threshold': 85 })
fs.writeFileSync(
  path.join(raiz, 'sequence.json'),
  JSON.stringify({ activeAccountNumber: 1, sequence: [1, 2], accounts: { 1: { email: 'um@exemplo.com' }, 2: { email: 'dois@exemplo.com' } } }),
)
const LOOP = '"C:\\Py\\Scripts\\cswap.exe" auto --threshold 85 --strategy best --interval 60'
const ARGS = ['auto', '--threshold', '85', '--strategy', 'best', '--interval', '60']

let deslocamento = 0
const agoraReal = Date.now
Date.now = () => agoraReal() + deslocamento
const ligadaReal = os.uptime
os.uptime = () => ligadaReal() + deslocamento / 1000

const conta = { ps: 0, cfg: 0, ver: 0, auto: 0, outros: 0 }
const zera = () => Object.keys(conta).forEach((k) => (conta[k] = 0))
const dub = { linhas: [], filhos: [] }
cp.execFile = (bin, _args, _opts, cb) => {
  if (bin !== 'powershell' && bin !== 'ps') {
    conta.outros += 1
    setImmediate(() => cb && cb(null, '', ''))
    return { kill() {} }
  }
  conta.ps += 1
  const sep = bin === 'ps' ? ' ' : '|'
  const saida = dub.linhas.map(([pid, cmd]) => `${pid}${sep}${cmd}`).join('\n')
  setImmediate(() => cb(null, saida, ''))
  return { kill() {} }
}
cp.spawn = (_bin, args) => {
  const filho = new EventEmitter()
  filho.stdout = new EventEmitter()
  filho.stderr = new EventEmitter()
  filho.stdin = { write() {}, end() {} }
  filho.kill = () => {}
  const a = args.join(' ')
  if (args[0] === 'auto' && !args.includes('--once')) {
    conta.auto += 1
    Object.assign(filho, { pid: process.pid, exitCode: null, signalCode: null, unref() {} })
    dub.filhos.push(filho)
    return filho
  }
  let saida = ''
  if (a === 'config list --json') {
    conta.cfg += 1
    const o = noArquivo()
    saida = JSON.stringify({
      schemaVersion: 1,
      path: AJUSTES,
      settings: Object.keys(PADROES).map((key) => ({ key, value: key in o ? o[key] : PADROES[key], isSet: key in o })),
    })
  } else if (args[0] === 'config' && (args[1] === 'set' || args[1] === 'unset')) {
    conta.outros += 1
    const o = noArquivo()
    const p = PADROES[args[2]]
    if (args[1] === 'unset') delete o[args[2]]
    else o[args[2]] = typeof p === 'boolean' ? args[3] === 'true' : typeof p === 'number' ? Number(args[3]) : args[3]
    gravaNoArquivo(o)
  } else if (a === '--version') {
    conta.ver += 1
    saida = 'cswap 0.25.0'
  } else {
    conta.outros += 1
  }
  setImmediate(() => {
    filho.stdout.emit('data', saida)
    filho.emit('close', 0)
  })
  return filho
}

function abre(nome, { autoVivo }) {
  process.env.CLAUDE_CONFIG_DIR = path.join(tmp, nome)
  const dados = path.join(tmp, nome, 'capybara')
  fs.mkdirSync(dados, { recursive: true })
  fs.writeFileSync(
    path.join(dados, 'config.json'),
    JSON.stringify({ alerts: false, startWithWindows: false, desktopShortcut: false, aquecerAoAbrir: false, cswapRefresh: false }),
  )
  const autoLog = path.join(dados, 'auto.log')
  const batimento = () => {
    fs.appendFileSync(autoLog, '10:00:00  Account-1: 40% used\n')
    const d = new Date(Date.now())
    fs.utimesSync(autoLog, d, d)
  }
  if (autoVivo) {
    fs.writeFileSync(path.join(dados, 'auto.json'), JSON.stringify({ pid: process.pid, args: ARGS, startedAt: Date.now() }))
    batimento()
  }
  const reg = { acao: null }
  const janela = semRuido({
    getContentSize: () => [336, 600],
    getPosition: () => [0, 0],
    isDestroyed: () => false,
    isMinimized: () => false,
    isVisible: () => true,
    webContents: semRuido({}),
  })
  const electronFake = {
    app: {
      requestSingleInstanceLock: () => true,
      whenReady: () => ({ then: (fn) => (fn(), { catch() {} }) }),
      getVersion: () => '1.0.0',
      isPackaged: false,
      quit() {},
      on() {},
      setPath() {},
      setAppUserModelId() {},
    },
    BrowserWindow: function () {
      return janela
    },
    Tray: function () {
      return semRuido({})
    },
    Menu: { buildFromTemplate: (i) => i },
    ipcMain: {
      on() {},
      handle: (canal, fn) => {
        if (canal === 'swap-action') reg.acao = fn
      },
    },
    screen: {
      getPrimaryDisplay: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
      getDisplayMatching: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
    },
    Notification: function () {},
    shell: { openExternal() {} },
    dialog: {},
  }
  electronFake.Notification.isSupported = () => false
  const alvo = path.join(__dirname, '..', 'main.js')
  const carregar = Module._load
  Module._load = function (pedido) {
    if (pedido === 'electron') return electronFake
    if (pedido === './renew') return semRuido({ setStateDir() {}, estado: () => ({ frias: 0, contas: [], total: 0 }) })
    if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
    if (pedido === './usage') return { createUsageTracker: () => semRuido({ refresh: async () => ({}) }) }
    return carregar.apply(this, arguments)
  }
  try {
    delete require.cache[require.resolve(alvo)]
    delete require.cache[require.resolve(path.join(__dirname, '..', 'swap.js'))]
    reg.main = require(alvo)
  } finally {
    Module._load = carregar
  }
  reg.batimento = batimento
  return reg
}

;(async () => {
  dub.linhas = [[process.pid, LOOP]]
  zera()
  const a = abre('vivo', { autoVivo: true })
  const primeiro = await a.acao({}, 'state', {})
  await espera(30)
  check('abrir com o auto do widget no ar nao lista processos', conta.ps === 0, `${conta.ps} PowerShell`)
  check('e o painel ja ve o auto ligado', primeiro.state.auto.running === true && primeiro.state.auto.mine === true)
  check('e nao sobe outro', conta.auto === 0, `${conta.auto}`)

  zera()
  for (let i = 0; i < 5; i++) {
    deslocamento += 60000
    a.batimento()
    await a.main.garanteAutoSwitch()
  }
  check('vigia de 5 min com o auto do widget no ar nao lista processos', conta.ps === 0 && conta.auto === 0, `${conta.ps} PowerShell`)

  zera()
  for (let i = 0; i < 6; i++) {
    deslocamento += 10000
    await a.acao({}, 'state', {})
  }
  check('painel lendo o estado a cada 10 s por 1 min nao abre processo nenhum', conta.ps + conta.cfg + conta.ver === 0, JSON.stringify(conta))

  zera()
  deslocamento += 200000
  await a.main.garanteAutoSwitch()
  check('saida do auto parada: a vigia volta a conferir pela lista de processos', conta.ps === 1 && conta.auto === 0, JSON.stringify(conta))

  dub.linhas = []
  zera()
  const b = abre('sem-auto', { autoVivo: false })
  await b.acao({}, 'state', {})
  await espera(30)
  check('abrir sem troca automatica lista os processos uma vez so e sobe uma', conta.ps === 1 && conta.auto === 1, JSON.stringify(conta))
  const logo = await b.acao({}, 'state', {})
  check('logo depois de subir o painel ja ve o auto ligado, sem listar de novo', logo.state.auto.running === true && conta.ps === 1, JSON.stringify(conta))

  zera()
  dub.filhos[dub.filhos.length - 1].exitCode = 1
  deslocamento += 61000
  await b.main.garanteAutoSwitch()
  check('auto que morreu: a vigia percebe e sobe outro', conta.ps === 1 && conta.auto === 1, JSON.stringify(conta))

  await b.acao({}, 'state', {})
  zera()
  let ultima = null
  for (const [key, value] of [
    ['autoswitch.threshold', 86],
    ['autoswitch.strategy', 'consume-first'],
    ['autoswitch.intervalSeconds', 30],
    ['autoswitch.includeApiKeyAccounts', true],
  ]) {
    ultima = await b.acao({}, 'config-set', { key, value })
  }
  ultima = await b.acao({}, 'config-unset', { key: 'autoswitch.model' })
  check('salvar os ajustes nao rele o cswap a cada resposta', conta.cfg === 0 && conta.ps === 0 && conta.outros === 5, JSON.stringify(conta))
  const val = (r, k) => r && r.state && r.state.settings && r.state.settings.values[k]
  check(
    'e a resposta ja mostra o que foi gravado',
    val(ultima, 'autoswitch.threshold').value === 86 &&
      val(ultima, 'autoswitch.strategy').value === 'consume-first' &&
      val(ultima, 'autoswitch.intervalSeconds').value === 30 &&
      val(ultima, 'autoswitch.includeApiKeyAccounts').value === true &&
      val(ultima, 'autoswitch.model').isSet === false,
    JSON.stringify(ultima && ultima.state && ultima.state.settings),
  )
  zera()
  const conferido = await b.acao({}, 'state', {})
  check(
    'o painel confere com o cswap uma vez na leitura seguinte',
    conta.cfg === 1 && val(conferido, 'autoswitch.threshold').value === 86 && val(conferido, 'autoswitch.threshold').isSet === true,
    JSON.stringify(conta),
  )

  const killReal = process.kill
  process.kill = (pid, sinal) => {
    if (sinal === 0) return killReal.call(process, pid, 0)
    dub.linhas = dub.linhas.filter(([p]) => p !== pid)
    return true
  }
  dub.linhas = [[process.pid, LOOP]]
  zera()
  const parou = await b.acao({}, 'auto-stop', {})
  const subiu = await b.acao({}, 'auto-start', {})
  process.kill = killReal
  check('desligar e religar a troca automatica lista os processos uma vez so (a do desligar)', conta.ps === 1 && conta.auto === 1, JSON.stringify(conta))
  check(
    'e cada resposta ja mostra o auto como ficou',
    parou.ok && parou.state.auto.running === false && subiu.ok && subiu.state.auto.running === true,
    `${parou.ok} ${parou.state && parou.state.auto.running} ${subiu.ok} ${subiu.state && subiu.state.auto.running}`,
  )

  dub.linhas = [[4242, LOOP]]
  zera()
  const c = abre('alheio', { autoVivo: false })
  await c.acao({}, 'state', {})
  await espera(30)
  const abertura = conta.ps
  zera()
  await c.acao({}, 'config-set', { key: 'autoswitch.threshold', value: 87 })
  await c.acao({}, 'config-set', { key: 'autoswitch.strategy', value: 'best' })
  check('gravar ajuste com um auto de fora no ar nao lista os processos de novo', abertura === 1 && conta.ps === 0 && conta.auto === 0, `${abertura} / ${JSON.stringify(conta)}`)
})()
  .catch((e) => check('a suite rodou ate o fim', false, (e && e.stack) || String(e)))
  .finally(() => {
    Date.now = agoraReal
    try {
      fs.rmSync(tmp, { recursive: true, force: true })
    } catch {}
    console.log(results.join('\n'))
    const falhas = results.filter((r) => r.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas ? 1 : 0)
  })
