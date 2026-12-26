const Module = require('node:module')
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-auto-'))
process.env.CLAUDE_CONFIG_DIR = tmp

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

const semRuido = (base) => new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

let estadoAuto = { running: false, incerto: true }
let demoraMs = 0
let salvoVivo = false
const pidsVivos = new Set()
let retornoStop = 1
let limpezasLog = 0
const subidas = []
let semPrograma = false
const swapFake = semRuido({
  temContas: () => true,
  readAccounts: () => null,
  readLog: () => ({ carimbo: '', linhas: [] }),
  detectAuto: () => new Promise((r) => setTimeout(() => r({ ...estadoAuto }), demoraMs)),
  readSettings: async () => ({ values: {} }),
  startAuto: (o) => {
    if (semPrograma) return { pid: null, args: ['auto'] }
    subidas.push(o)
    return { pid: 4242 + subidas.length, args: ['auto'] }
  },
  stopAuto: async () => retornoStop,
  autoSalvoVivo: (extras = []) => salvoVivo || (extras || []).some((p) => pidsVivos.has(p)),
  limpaAutoLog: () => {
    limpezasLog += 1
    return true
  },
  misturaLog: (a) => a,
  setStateDir() {},
})

let acao = null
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
    setLoginItemSettings() {},
  },
  BrowserWindow: function () {
    return semRuido({
      getContentSize: () => [336, 400],
      getPosition: () => [0, 0],
      isDestroyed: () => false,
      isMinimized: () => false,
      isVisible: () => true,
      webContents: semRuido({}),
    })
  },
  Tray: function () {
    return semRuido({})
  },
  Menu: { buildFromTemplate: (itens) => itens },
  ipcMain: {
    on() {},
    handle: (canal, fn) => {
      if (canal === 'swap-action') acao = fn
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
  if (pedido === './swap') return swapFake
  if (pedido === './renew') return semRuido({ setStateDir() {}, estado: () => ({ frias: 0, contas: [], total: 0 }) })
  if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
  return carregar.apply(this, arguments)
}
let main
try {
  main = require(alvo)
} finally {
  Module._load = carregar
}

const espera = (ms) => new Promise((r) => setTimeout(r, ms))
const garante = () => main.garanteAutoSwitch()

;(async () => {
  check('main.js expoe garanteAutoSwitch', main && typeof main.garanteAutoSwitch === 'function')
  check('main.js registrou o handler do painel', typeof acao === 'function')
  await espera(50)
  check('ao abrir com a lista de processos incerta, nao sobe auto as cegas', subidas.length === 0, `${subidas.length} subida(s)`)
  check('e nao apaga a saida do loop que pode estar vivo', limpezasLog === 0)

  estadoAuto = { running: true, incerto: false }
  await garante()
  check('auto ja rodando nao sobe outro', subidas.length === 0)

  estadoAuto = { running: false, incerto: true }
  for (let i = 0; i < 4; i++) await garante()
  check('lista de processos falhando (PC acordando) nao sobe outro', subidas.length === 0)
  salvoVivo = true
  await garante()
  check('falhando por muito tempo, mas com o auto salvo ainda vivo: nao sobe', subidas.length === 0)
  salvoVivo = false
  estadoAuto = { running: true, incerto: true, pids: [555] }
  pidsVivos.add(555)
  await garante()
  check('falhando por muito tempo, com um loop de fora visto por ultimo ainda vivo: nao duplica', subidas.length === 0)
  pidsVivos.clear()
  estadoAuto = { running: false, incerto: true }
  await garante()
  check('falhando por muito tempo e o auto salvo morreu: sobe um (senao nunca subiria)', subidas.length === 1, `${subidas.length} subida(s)`)
  await garante()
  check('logo depois de subir, nao sobe de novo', subidas.length === 1)

  estadoAuto = { running: false, incerto: false }
  const parado = await acao({}, 'auto-stop', {})
  check('parar pelo painel funciona', parado && parado.ok === true, parado && parado.message)

  demoraMs = 40
  const r = await Promise.all([garante(), garante(), garante()])
  check('tres pedidos do vigia ao mesmo tempo sobem UM auto so', subidas.length === 2, `${subidas.length} subida(s)`)
  check('e todos recebem a mesma resposta', r.every((x) => x === true), JSON.stringify(r))

  await acao({}, 'auto-stop', {})
  const [, botao] = await Promise.all([garante(), acao({}, 'auto-start', {})])
  check('botao ligar ao mesmo tempo que o vigia nao sobe um segundo loop', subidas.length === 3, `${subidas.length} subida(s)`)
  check('e o botao responde que ja subiu', botao && botao.ok === true, botao && botao.message)

  await acao({}, 'auto-stop', {})
  const [botao2] = await Promise.all([acao({}, 'auto-start', {}), garante()])
  check('vigia chegando depois do botao tambem nao duplica', subidas.length === 4, `${subidas.length} subida(s)`)
  check('botao sozinho sobe normal', botao2 && botao2.ok === true && /ligado/.test(botao2.message || ''), botao2 && botao2.message)

  await acao({}, 'auto-stop', {})
  semPrograma = true
  const anotacoes = () => (fs.readFileSync(path.join(tmp, 'capybara', 'erros.log'), 'utf8').match(/nao subiu/g) || []).length
  const semNada = [await garante(), await garante(), await garante()]
  check('sem o gerenciador, o vigia nao diz que subiu', semNada.every((x) => x === false), JSON.stringify(semNada))
  check('e anota isso uma vez so, nao a cada minuto', anotacoes() === 1, `${anotacoes()} anotacoes`)
  const botao3 = await acao({}, 'auto-start', {})
  check('o botao tambem diz que nao subiu', botao3 && botao3.ok === false && /não foi encontrado/.test(botao3.message), botao3 && botao3.message)
  semPrograma = false
  check('instalado o gerenciador, o vigia sobe sozinho', (await garante()) === true && subidas.length === 5, `${subidas.length} subida(s)`)

  retornoStop = -1
  const naoParou = await acao({}, 'auto-stop', {})
  check('parar sem conseguir listar os processos nao finge que parou', naoParou && naoParou.ok === false, naoParou && naoParou.message)
})()
  .catch((e) => check('o teste rodou ate o fim', false, (e && e.message) || String(e)))
  .finally(() => {
    try {
      fs.rmSync(tmp, { recursive: true, force: true })
    } catch {}
    console.log(results.join('\n'))
    const falhas = results.filter((x) => x.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas || !results.length ? 1 : 0)
  })
