// O X nao pode derrubar a troca automatica junto.
//
// Com a bandeja ligada ele so esconde a janela; encerrar de verdade e so pelo
// "Sair" da bandeja ou por um pedido do sistema. O `electron` aqui e dublê: da
// pra clicar em tudo sem abrir janela nenhuma.
const Module = require('node:module')
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')
const dados = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-bandeja-'))
process.env.CLAUDE_CONFIG_DIR = dados

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

const semRuido = (base) =>
  new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

let puxou = null
function monta() {
  const reg = { visivel: true, saiu: 0, bandejas: 0, menu: [], ouvintes: {}, ipc: {} }
  const janela = semRuido({
    getContentSize: () => [336, 400],
    getPosition: () => [0, 0],
    isDestroyed: () => false,
    isMinimized: () => false,
    isVisible: () => reg.visivel,
    show: () => {
      reg.visivel = true
    },
    hide: () => {
      reg.visivel = false
    },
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
      quit: () => {
        reg.saiu += 1
      },
      on: (evento, fn) => {
        reg.ouvintes[`app:${evento}`] = fn
      },
      setPath() {},
      setAppUserModelId() {},
      setLoginItemSettings() {},
    },
    BrowserWindow: function () {
      return janela
    },
    Tray: function () {
      reg.bandejas += 1
      return semRuido({
        setContextMenu: (m) => {
          reg.menu = m
        },
      })
    },
    Menu: { buildFromTemplate: (itens) => itens },
    ipcMain: {
      on: (canal, fn) => {
        reg.ipc[canal] = fn
      },
      handle: (canal, fn) => {
        reg.ipc[canal] = fn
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
    if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
    if (pedido === './git') return semRuido({ pull: async () => puxou })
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
    delete require.cache[require.resolve(alvo)]
    delete require.cache[require.resolve(path.join(__dirname, '..', 'config.json'))]
    require(alvo)
  } finally {
    Module._load = carregar
  }
  return reg
}

const r = monta()
check('a bandeja e criada ao abrir', r.bandejas === 1)
check('o menu comeca com esconder e sair', r.menu.map((i) => i.label || i.type).join(',') === 'Esconder na bandeja,separator,Sair', JSON.stringify(r.menu.map((i) => i.label)))

r.ipc.quit()
check('o X esconde em vez de encerrar', r.visivel === false && r.saiu === 0)
check('escondido, o menu passa a oferecer abrir', r.menu[0].label === 'Abrir capybara')

r.menu[0].click()
check('abrir pela bandeja traz a janela de volta', r.visivel === true && r.saiu === 0)

r.ipc.esconder()
check('o botao de esconder tambem manda pra bandeja', r.visivel === false)

r.menu.find((i) => i.label === 'Sair').click()
check('so o Sair da bandeja encerra de verdade', r.saiu === 1)

// alt+f4 / fechar do sistema
const r2 = monta()
let barrado = false
r2.ouvintes.close({ preventDefault: () => (barrado = true) })
check('alt+f4 tambem so esconde', barrado && r2.visivel === false && r2.saiu === 0)

// depois de pedir pra sair, o fechar tem que passar
const r3 = monta()
r3.ouvintes['app:before-quit']()
let barrado3 = false
r3.ouvintes.close({ preventDefault: () => (barrado3 = true) })
check('pedido de encerrar do sistema nao e barrado', barrado3 === false)

async function atualiza(resposta) {
  puxou = { ok: true, ...resposta }
  return (await r3.ipc['capy-action']({}, 'auto-atualizar', {})).texto
}
;(async () => {
  const veio = await atualiza({ mudou: true, texto: '2 commit(s) novos' })
  check('versao nova do capybara: ensina a sair de verdade, porque o X so esconde', /Sair no ícone da bandeja.*rode capybara\.cmd\.$/s.test(veio), veio)
  const nada = await atualiza({ mudou: false, texto: 'ja estava atualizado' })
  check('sem versao nova, nao manda fechar nada', nada === 'ja estava atualizado', nada)

  check('o teste escreve na pasta temporaria, nao no ~/.capybara de verdade', fs.existsSync(path.join(dados, 'capybara', 'erros.log')))
  fs.rmSync(dados, { recursive: true, force: true })

  console.log(results.join('\n'))
  const falhas = results.filter((x) => x.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
