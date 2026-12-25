// Onde o widget reabre: o canto inferior direito gravado no window.json tem que
// ser o da janela de verdade, mesmo quando ela e minimizada.
const Module = require('node:module')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))
const semRuido = (base) => new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

const dados = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-janela-'))
fs.mkdirSync(path.join(dados, 'capybara'), { recursive: true })
fs.writeFileSync(
  path.join(dados, 'capybara', 'config.json'),
  JSON.stringify({ alerts: false, startWithWindows: false, desktopShortcut: false, aquecerAoAbrir: false, cswap: false }),
)
process.env.CLAUDE_CONFIG_DIR = dados
const ESTADO = path.join(dados, 'capybara', 'window.json')

const reg = { ouvintes: {}, minimizada: false }
const janela = semRuido({
  getPosition: () => [100, 200],
  getContentSize: () => (reg.minimizada ? [0, 0] : [336, 600]),
  getNormalBounds: () => ({ x: 100, y: 200, width: 336, height: 600 }),
  isDestroyed: () => false,
  isMinimized: () => reg.minimizada,
  isVisible: () => true,
  on: (evento, fn) => {
    reg.ouvintes[evento] = fn
  },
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

const alvo = path.join(__dirname, '..', 'main.js')
const carregar = Module._load
Module._load = function (pedido) {
  if (pedido === 'electron') return electronFake
  if (pedido === './swap') {
    return semRuido({
      isPresent: () => false,
      readAccounts: () => null,
      detectAuto: async () => ({ running: true, incerto: false, pids: [] }),
      readSettings: async () => ({ values: {} }),
      setStateDir() {},
    })
  }
  if (pedido === './usage') return { createUsageTracker: () => semRuido({ refresh: async () => ({}) }) }
  if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
  if (pedido === './renew') return semRuido({ setStateDir() {}, estado: () => ({ frias: 0, contas: [], total: 0 }) })
  return carregar.apply(this, arguments)
}
try {
  require(alvo)
} finally {
  Module._load = carregar
}

const gravado = () => {
  try {
    return JSON.parse(fs.readFileSync(ESTADO, 'utf8'))
  } catch {
    return null
  }
}

async function main() {
  reg.ouvintes.move()
  await espera(650)
  const normal = gravado()
  check('janela normal grava o canto inferior direito dela', normal && normal.right === 436 && normal.bottom === 800, JSON.stringify(normal))

  fs.rmSync(ESTADO, { force: true })
  reg.minimizada = true
  reg.ouvintes.move()
  await espera(650)
  const minimizada = gravado()
  check(
    'minimizar nao grava o canto errado (o conteudo some, a janela nao)',
    minimizada && minimizada.right === 436 && minimizada.bottom === 800,
    JSON.stringify(minimizada),
  )
}

main()
  .catch((e) => check('a suite rodou ate o fim', false, (e && e.stack) || String(e)))
  .finally(() => {
    try {
      fs.rmSync(dados, { recursive: true, force: true })
    } catch {}
    console.log(results.join('\n'))
    const falhas = results.filter((r) => r.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas ? 1 : 0)
  })
