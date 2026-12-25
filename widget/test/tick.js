const Module = require('node:module')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))
const semRuido = (base) => new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

const dados = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-tick-'))
fs.mkdirSync(path.join(dados, 'capybara'), { recursive: true })
fs.writeFileSync(
  path.join(dados, 'capybara', 'config.json'),
  JSON.stringify({
    pollIntervalMs: 40,
    alerts: false,
    startWithWindows: false,
    desktopShortcut: false,
    aquecerAoAbrir: false,
    autoSwitchOnStart: false,
  }),
)
process.env.CLAUDE_CONFIG_DIR = dados

const reg = { visivel: true, minimizada: false, optsUso: null, enviados: [], ouvintes: {}, carregou: null, refreshes: 0, emVoo: 0, maxEmVoo: 0, demoraMs: 0, fechou: false, ipc: {} }
const janela = semRuido({
  getContentSize: () => [336, 400],
  getPosition: () => [0, 0],
  isDestroyed: () => false,
  isMinimized: () => reg.minimizada,
  isVisible: () => reg.visivel,
  minimize: () => {
    reg.minimizada = true
    if (reg.ouvintes.minimize) reg.ouvintes.minimize()
  },
  restore: () => {
    reg.minimizada = false
    if (reg.ouvintes.restore) reg.ouvintes.restore()
  },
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
  ipcMain: {
    on: (canal, fn) => {
      reg.ipc[canal] = fn
    },
    handle() {},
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

const usoFake = {
  createUsageTracker: (opts) => (reg.optsUso = opts) && ({
    refresh: async () => {
      reg.refreshes += 1
      reg.emVoo += 1
      reg.maxEmVoo = Math.max(reg.maxEmVoo, reg.emVoo)
      await espera(reg.demoraMs)
      reg.emVoo -= 1
      return { session: { pct: 0 }, week: { pct: 0 }, n: reg.refreshes }
    },
    stats: () => ({}),
    close: () => {
      reg.fechou = true
    },
  }),
}

const alvo = path.join(__dirname, '..', 'main.js')
const carregar = Module._load
Module._load = function (pedido) {
  if (pedido === 'electron') return electronFake
  if (pedido === './usage') return usoFake
  if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
  if (pedido === './swap') {
    return semRuido({
      temContas: () => false,
      readAccounts: () => null,
      readLog: () => ({ carimbo: '', linhas: [] }),
      detectAuto: async () => ({ running: true }),
      readSettings: async () => ({ values: {} }),
      limpaAutoLog: () => true,
      misturaLog: (a) => a,
      setStateDir() {},
    })
  }
  return carregar.apply(this, arguments)
}
try {
  require(alvo)
} finally {
  Module._load = carregar
}

const conta = (canal) => reg.enviados.filter((e) => e.canal === canal).length

async function main() {
  reg.demoraMs = 200
  reg.carregou()
  await espera(30)
  check('o primeiro tick manda as contas sem esperar o uso', conta('accounts') >= 1 && conta('usage') === 0, `${conta('accounts')} contas, ${conta('usage')} uso`)
  await espera(500)
  check('manda o uso quando o refresh termina', conta('usage') >= 1, `${conta('usage')}`)
  check('nunca roda dois refresh ao mesmo tempo', reg.maxEmVoo === 1, `${reg.maxEmVoo} em voo`)

  reg.demoraMs = 0
  while (reg.emVoo) await espera(10)
  const visivel = reg.refreshes
  await espera(600)
  check('visivel, segue o intervalo da config', reg.refreshes - visivel >= 4, `${reg.refreshes - visivel} em 600 ms`)

  janela.hide()
  await espera(150)
  const escondido = reg.refreshes
  await espera(500)
  check('escondido na bandeja, desacelera', reg.refreshes - escondido === 0, `${reg.refreshes - escondido} em 500 ms`)

  janela.show()
  await espera(60)
  check('ao reabrir, atualiza na hora', reg.refreshes - escondido >= 1, `${reg.refreshes - escondido}`)

  janela.minimize()
  await espera(150)
  const minimizada = reg.refreshes
  await espera(500)
  check('minimizada, desacelera como escondida', reg.refreshes - minimizada === 0, `${reg.refreshes - minimizada} em 500 ms`)

  janela.restore()
  await espera(60)
  check('ao restaurar, atualiza na hora', reg.refreshes - minimizada >= 1, `${reg.refreshes - minimizada}`)

  const indice = path.join(dados, 'capybara', 'uso-indice.json')
  check(
    'o rastreador do uso guarda o indice na pasta do capybara',
    !!reg.optsUso && reg.optsUso.watch === true && reg.optsUso.indice === indice,
    JSON.stringify(reg.optsUso),
  )

  reg.ouvintes['app:window-all-closed']()
  const fechado = reg.refreshes
  await espera(300)
  check('fechando, para o tick e solta o rastreador', reg.fechou && reg.refreshes - fechado === 0, `${reg.fechou}/${reg.refreshes - fechado}`)
}

main()
  .catch((e) => check('a suite rodou ate o fim', false, `erro: ${(e && e.stack) || e}`))
  .finally(() => {
    try {
      fs.rmSync(dados, { recursive: true, force: true })
    } catch {}
    console.log(results.join('\n'))
    const falhas = results.filter((r) => r.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas ? 1 : 0)
  })
