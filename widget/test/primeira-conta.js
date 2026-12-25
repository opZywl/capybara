const Module = require('node:module')
const fs = require('node:fs')
const path = require('node:path')
const cp = require('node:child_process')
const { EventEmitter } = require('node:events')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))
const semRuido = (base) => new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

const { casa, raiz, bin } = require('./casa-falsa')('capy-primeira-')
const programa = path.join(bin, process.platform === 'win32' ? 'cswap.exe' : 'cswap')
process.env.CLAUDE_CONFIG_DIR = path.join(casa, 'perfil')
const dados = path.join(casa, 'perfil', 'capybara')
fs.mkdirSync(dados, { recursive: true })
fs.writeFileSync(
  path.join(dados, 'config.json'),
  JSON.stringify({ pollIntervalMs: 30, alerts: false, startWithWindows: false, desktopShortcut: false }),
)

const feitos = []
const zera = () => feitos.splice(0)
cp.execFile = (nome, _args, _opts, cb) => {
  feitos.push(nome === 'powershell' || nome === 'ps' ? 'lista de processos' : nome)
  setImmediate(() => cb && cb(null, '', ''))
  return { kill() {} }
}
cp.spawn = (_bin, args) => {
  const filho = new EventEmitter()
  filho.stdout = new EventEmitter()
  filho.stderr = new EventEmitter()
  filho.stdin = { write() {}, end() {} }
  filho.kill = () => {}
  filho.unref = () => {}
  const comando = args.join(' ')
  feitos.push(comando)
  if (args[0] === 'auto') return Object.assign(filho, { pid: process.pid, exitCode: null, signalCode: null })
  const achou = fs.existsSync(programa)
  if (args[0] === 'switch') {
    setImmediate(() => {
      filho.stdout.emit('data', JSON.stringify({ schemaVersion: 1, error: { type: 'ConfigError', message: 'motivo do cswap' } }))
      filho.emit('close', 1)
    })
    return filho
  }
  setImmediate(() => {
    if (!achou) return filho.emit('error', Object.assign(new Error('spawn cswap ENOENT'), { code: 'ENOENT' }))
    if (comando === '--version') filho.stdout.emit('data', 'cswap 0.25.0')
    if (comando === 'config list --json') filho.stdout.emit('data', JSON.stringify({ path: path.join(raiz, 'settings.json'), settings: [] }))
    filho.emit('close', 0)
  })
  return filho
}

const reg = { enviados: [], dialogos: 0, acao: null, carregou: null }
const janela = semRuido({
  getContentSize: () => [336, 600],
  getPosition: () => [0, 0],
  isDestroyed: () => false,
  isMinimized: () => false,
  isVisible: () => true,
  webContents: semRuido({
    once: (evento, fn) => {
      if (evento === 'did-finish-load') reg.carregou = fn
    },
    send: (canal, d) => reg.enviados.push({ canal, d }),
  }),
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
      if (canal === 'swap-action') reg.acao = (acao, payload) => fn({}, acao, payload || {})
    },
  },
  screen: {
    getPrimaryDisplay: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
    getDisplayMatching: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
  },
  Notification: function () {},
  shell: { openExternal() {} },
  dialog: {
    showSaveDialog: async () => {
      reg.dialogos += 1
      return { canceled: true }
    },
  },
}
electronFake.Notification.isSupported = () => false
const uso = { session: { pct: 0 }, week: { pct: 0 } }
const carregar = Module._load
Module._load = function (pedido) {
  if (pedido === 'electron') return electronFake
  if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
  if (pedido === './usage') return { createUsageTracker: () => semRuido({ refresh: async () => uso }) }
  return carregar.apply(this, arguments)
}
const swap = require('../swap')
const main = require('../main')
Module._load = carregar

const guarda = (contas) =>
  fs.writeFileSync(
    path.join(raiz, 'sequence.json'),
    JSON.stringify({ activeAccountNumber: Number(Object.keys(contas)[0]) || null, sequence: Object.keys(contas).map(Number), accounts: contas }),
  )
const ultimo = (canal) => (reg.enviados.filter((e) => e.canal === canal).pop() || {}).d
const auto = () => feitos.filter((f) => f.startsWith('auto'))

;(async () => {
  await espera(40)
  const sem = (await reg.acao('state')).state
  check('sem o programa, o painel diz que ele nao foi achado', sem.instalado === false && sem.present === false, JSON.stringify(sem))
  check('e sem o programa nao ha conta nem ajuste', sem.accounts === null && sem.settings === null)
  check('abrir sem conta nenhuma nao liga a troca automatica', auto().length === 0, auto().join(' | '))

  zera()
  for (let i = 0; i < 6; i++) await reg.acao('state')
  check('sem o programa, ler o painel nao fica tentando chamar ele', feitos.length === 0, feitos.join(' | '))

  fs.mkdirSync(bin, { recursive: true })
  fs.writeFileSync(programa, '')
  const novo = (await reg.acao('state')).state
  check('instalou com o widget aberto: o painel aparece sem reabrir', novo.instalado === true && novo.present === true, JSON.stringify(novo))
  check('com a lista de contas vazia, nao ausente', !!novo.accounts && Array.isArray(novo.accounts.accounts) && novo.accounts.accounts.length === 0 && novo.accounts.activeNumber === null)
  check('com a versao e os ajustes', novo.versao === '0.25.0' && !!novo.settings, `${novo.versao}`)

  zera()
  for (let i = 0; i < 6; i++) await reg.acao('state')
  check('sem conta, ler o painel seis vezes nao abre processo nenhum', feitos.length === 0, feitos.join(' | '))

  zera()
  const ligou = await reg.acao('auto-start')
  check('ligar a troca automatica sem conta e recusado, dizendo o que falta', ligou.ok === false && /conta/.test(ligou.message) && auto().length === 0, ligou.message)
  check('a vigia tambem nao liga nada, nem lista processos', (await main.garanteAutoSwitch()) === false && feitos.length === 0, feitos.join(' | '))
  const exportou = await reg.acao('export', { completo: true })
  check('exportar sem conta e recusado antes de perguntar onde salvar', exportou.ok === false && /conta/.test(exportou.message) && reg.dialogos === 0, exportou.message)

  const girou = await reg.acao('switch-rotate')
  check('rotacionar sem conta diz o que falta', girou.ok === false && girou.message === 'adicione uma conta antes', girou.message)

  guarda({})
  const resto = (await reg.acao('state')).state
  check('sequence.json sem conta (sobra de um add que falhou) conta como vazio', resto.present === true && resto.accounts.accounts.length === 0)
  check('e nao libera a troca automatica', (await main.garanteAutoSwitch()) === false && auto().length === 0, auto().join(' | '))

  zera()
  reg.carregou()
  await espera(200)
  check('com a lista vazia, o widget nao fica chamando o cswap', feitos.length === 0, feitos.join(' | '))

  guarda({ 1: { email: 'contato@lucas-lima.dev', alias: 'zywl' } })
  fs.mkdirSync(path.join(raiz, 'cache'), { recursive: true })
  const agora = Math.floor(Date.now() / 1000)
  fs.writeFileSync(
    path.join(raiz, 'cache', 'usage.json'),
    JSON.stringify({ schemaVersion: 2, accounts: { 1: { fetchedAt: agora, nextPollAt: agora + 180, lastGood: { five_hour: { pct: 42 }, seven_day: { pct: 61 } } } } }),
  )
  const uma = (await reg.acao('state')).state
  check('a primeira conta aparece', uma.accounts.accounts.length === 1 && uma.accounts.accounts[0].alias === 'zywl')
  await espera(120)
  check('sem ninguem logado no Claude Code, ela ainda nao conta como em uso', uma.accounts.activeNumber === null && !ultimo('real-usage'), JSON.stringify(ultimo('real-usage')))
  fs.writeFileSync(path.join(casa, 'perfil', '.claude.json'), JSON.stringify({ oauthAccount: { emailAddress: 'contato@lucas-lima.dev' } }))
  const recusou = await reg.acao('switch-rotate')
  check('recusa do cswap em JSON vira a frase dela na tela', recusou.ok === false && recusou.message === 'motivo do cswap', recusou.message)
  zera()
  check('e a troca automatica pode ligar', (await main.garanteAutoSwitch()) === true && auto().length === 1, feitos.join(' | '))
  await espera(120)
  const comUso = ultimo('real-usage')
  check('as porcentagens dela vao pra tela', !!comUso && comUso.session.pct === 42, JSON.stringify(comUso))

  fs.rmSync(path.join(raiz, 'sequence.json'))
  await espera(120)
  check('apagar todas as contas limpa as porcentagens da tela', ultimo('real-usage') === null, JSON.stringify(ultimo('real-usage')))
  check('e esvazia a lista', !!ultimo('accounts') && ultimo('accounts').accounts.length === 0, JSON.stringify(ultimo('accounts')))

  guarda({ 1: { email: 'contato@lucas-lima.dev' } })
  fs.rmSync(programa)
  check('conta guardada e programa sumido: o painel continua mostrando a conta', swap.isPresent() === true && swap.temContas() === true)
})()
  .catch((e) => check('a suite rodou ate o fim', false, (e && e.stack) || String(e)))
  .finally(() => {
    try {
      fs.rmSync(casa, { recursive: true, force: true })
    } catch {}
    console.log(results.join('\n'))
    const falhas = results.filter((r) => r.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas ? 1 : 0)
  })
