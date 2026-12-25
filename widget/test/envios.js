// O que o tick do cswap manda pro painel: so o que mudou, e nada com a janela
// escondida. electron, swap e usage sao dublês; o main.js e o de verdade.
const Module = require('node:module')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))
const semRuido = (base) => new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

const dados = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-envios-'))
fs.mkdirSync(path.join(dados, 'capybara'), { recursive: true })
fs.writeFileSync(
  path.join(dados, 'capybara', 'config.json'),
  JSON.stringify({
    pollIntervalMs: 30,
    alerts: false,
    startWithWindows: false,
    desktopShortcut: false,
    aquecerAoAbrir: false,
    autoSwitchOnStart: false,
    cswapRefresh: true,
  }),
)
process.env.CLAUDE_CONFIG_DIR = dados

const setTimeoutReal = global.setTimeout
global.setTimeout = (fn, ms, ...resto) => setTimeoutReal(fn, ms === 15000 ? 60 : ms, ...resto)

const reg = { visivel: true, enviados: [], ouvintes: {}, carregou: null, recarregou: null, refreshes: 0 }
const contas = { pct: 40, resetMs: 3 * 3600000 + 30 * 60000 + 50000, ageMs: 2 * 60000, log: 'a' }
const janela = semRuido({
  getContentSize: () => [336, 400],
  getPosition: () => [0, 0],
  isDestroyed: () => false,
  isMinimized: () => false,
  isVisible: () => reg.visivel,
  show: () => {
    reg.visivel = true
    if (reg.ouvintes.show) reg.ouvintes.show()
  },
  hide: () => {
    reg.visivel = false
    if (reg.ouvintes.hide) reg.ouvintes.hide()
  },
  on: (evento, fn) => {
    reg.ouvintes[evento] = fn
  },
  webContents: semRuido({
    once: (evento, fn) => {
      if (evento === 'did-finish-load') reg.carregou = fn
    },
    on: (evento, fn) => {
      if (evento === 'did-finish-load') reg.recarregou = fn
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
    on: (evento, fn) => {
      reg.ouvintes[`app:${evento}`] = fn
    },
    setPath() {},
    setAppUserModelId() {},
  },
  BrowserWindow: function () {
    return janela
  },
  Tray: function () {
    return semRuido({})
  },
  Menu: { buildFromTemplate: (itens) => itens },
  ipcMain: { on() {}, handle() {} },
  screen: {
    getPrimaryDisplay: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
    getDisplayMatching: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
  },
  Notification: function () {},
  shell: { openExternal() {} },
  dialog: {},
}
electronFake.Notification.isSupported = () => false

const conta = () => ({
  number: 1,
  active: true,
  email: 'um@exemplo.com',
  alias: 'um',
  saude: 'ok',
  five: { pct: contas.pct, resetMs: contas.resetMs, clock: null },
  seven: { pct: 10, resetMs: contas.resetMs + 86400000, clock: null },
  scoped: [],
  ageMs: contas.ageMs,
})
const swapFake = semRuido({
  temContas: () => true,
  readAccounts: () => ({ activeNumber: 1, accounts: [conta()], nextPollMs: null, staleCache: false }),
  readLog: () => ({ carimbo: contas.log, linhas: [{ hora: '10:00', texto: contas.log }] }),
  misturaLog: (linhas) => linhas,
  refresh: () => {
    reg.refreshes += 1
  },
  detectAuto: async () => ({ running: true, incerto: false, pids: [] }),
  readSettings: async () => ({ values: {} }),
  limpaAutoLog: () => true,
  setStateDir() {},
})

const alvo = path.join(__dirname, '..', 'main.js')
const carregar = Module._load
Module._load = function (pedido) {
  if (pedido === 'electron') return electronFake
  if (pedido === './swap') return swapFake
  if (pedido === './usage') return { createUsageTracker: () => semRuido({ refresh: async () => ({ session: { pct: 0 }, week: { pct: 0 } }) }) }
  if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
  if (pedido === './renew') return semRuido({ setStateDir() {}, estado: () => ({ frias: 0, contas: [], total: 0 }) })
  return carregar.apply(this, arguments)
}
try {
  require(alvo)
} finally {
  Module._load = carregar
}

const quantos = (canal) => reg.enviados.filter((e) => e.canal === canal).length
const ultimo = (canal) => {
  const l = reg.enviados.filter((e) => e.canal === canal)
  return l.length ? l[l.length - 1].d : undefined
}
const zera = () => (reg.enviados = [])
const ticks = async (n, entre = () => {}) => {
  for (let i = 0; i < n; i++) {
    entre()
    await espera(35)
  }
}

async function main() {
  reg.carregou()
  await ticks(10, () => (contas.resetMs -= 3000))
  check(
    'janela aberta, nada mudou no minuto: contas, uso real e atividade vao uma vez so',
    quantos('accounts') === 1 && quantos('real-usage') === 1 && quantos('log') === 1,
    `${quantos('accounts')} / ${quantos('real-usage')} / ${quantos('log')}`,
  )

  zera()
  contas.pct = 41
  await ticks(4)
  check(
    'percentual mudou: manda de novo, uma vez',
    quantos('accounts') === 1 && quantos('real-usage') === 1 && ultimo('real-usage').session.pct === 41,
    `${quantos('accounts')} / ${quantos('real-usage')}`,
  )

  zera()
  contas.resetMs = Math.floor(contas.resetMs / 60000) * 60000 - 1000
  await ticks(4)
  check('virou o minuto do reset: manda de novo', quantos('accounts') === 1 && quantos('real-usage') === 1, `${quantos('accounts')} / ${quantos('real-usage')}`)

  zera()
  contas.ageMs += 20000
  await ticks(3)
  const mesmaIdade = quantos('accounts')
  contas.ageMs += 30000
  await ticks(3)
  check('idade da leitura so conta quando muda o minuto mostrado', mesmaIdade === 0 && quantos('accounts') === 1, `${mesmaIdade} / ${quantos('accounts')}`)

  zera()
  contas.log = 'b'
  await ticks(3)
  check('atividade nova vai uma vez', quantos('log') === 1 && quantos('accounts') === 0, `${quantos('log')} / ${quantos('accounts')}`)

  zera()
  const refreshAntes = reg.refreshes
  janela.hide()
  contas.pct = 50
  contas.log = 'c'
  await espera(400)
  check(
    'escondida na bandeja: nao manda contas, uso real nem atividade',
    quantos('accounts') + quantos('real-usage') + quantos('log') === 0,
    `${quantos('accounts')} / ${quantos('real-usage')} / ${quantos('log')}`,
  )
  check('mas segue de olho no cswap (refresh e vigia)', reg.refreshes > refreshAntes, `${reg.refreshes - refreshAntes}`)

  janela.show()
  await espera(25)
  check(
    'ao reabrir manda na hora o que mudou enquanto estava escondida',
    quantos('accounts') === 1 && quantos('real-usage') === 1 && quantos('log') === 1 && ultimo('real-usage').session.pct === 50,
    `${quantos('accounts')} / ${quantos('real-usage')} / ${quantos('log')}`,
  )

  zera()
  await ticks(3)
  const parado = quantos('accounts') + quantos('real-usage') + quantos('log')
  if (reg.recarregou) reg.recarregou()
  await ticks(3)
  check(
    'painel recarregado (ctrl+r) recebe tudo de novo mesmo sem mudanca',
    parado === 0 && quantos('accounts') === 1 && quantos('real-usage') === 1 && quantos('log') === 1,
    `${parado} / ${quantos('accounts')} / ${quantos('real-usage')} / ${quantos('log')}`,
  )

  if (reg.ouvintes['app:window-all-closed']) reg.ouvintes['app:window-all-closed']()
}

main()
  .catch((e) => check('a suite rodou ate o fim', false, (e && e.stack) || String(e)))
  .finally(() => {
    global.setTimeout = setTimeoutReal
    try {
      fs.rmSync(dados, { recursive: true, force: true })
    } catch {}
    console.log(results.join('\n'))
    const falhas = results.filter((r) => r.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas ? 1 : 0)
  })
