// Garante que so um widget roda por vez.
//
// Dois abertos brigariam pelo mesmo cswap e pelos mesmos arquivos de estado.
// Aqui o `electron` e dublê: da pra fingir que o cadeado ja esta com outro
// processo e conferir que o segundo desiste sem abrir janela nenhuma.
const Module = require('node:module')
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')
const dados = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-instancia-'))
process.env.CLAUDE_CONFIG_DIR = dados

const results = []
const check = (nome, ok) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}`)

// qualquer metodo que o main chamar e que o dublê nao tenha vira no-op
const semRuido = (base) =>
  new Proxy(base, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })

function carrega(cadeadoLivre) {
  const registro = { janelas: 0, saiu: false, pronto: false, eventos: [] }
  const electronFake = {
    app: {
      requestSingleInstanceLock: () => cadeadoLivre,
      whenReady: () => ({
        then(fn) {
          registro.pronto = true
          fn()
          return { catch() {} }
        },
      }),
      setPath() {},
      setAppUserModelId() {},
      setLoginItemSettings() {},
      getVersion: () => '1.0.0',
      isPackaged: false,
      quit() {
        registro.saiu = true
      },
      on(evento) {
        registro.eventos.push(evento)
      },
    },
    BrowserWindow: function () {
      registro.janelas += 1
      // o resto da janela e no-op: o que este teste olha e se ela chegou a
      // existir, nao o que o main faz com ela depois
      return semRuido({
        getContentSize: () => [336, 400],
        getPosition: () => [0, 0],
        isDestroyed: () => false,
        isMinimized: () => false,
        webContents: semRuido({}),
      })
    },
    ipcMain: { on() {}, handle() {} },
    screen: {
      getPrimaryDisplay: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
      getDisplayMatching: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }),
    },
    Notification: function () {},
    shell: { openExternal() {} },
    dialog: { showSaveDialog: async () => ({ canceled: true }), showOpenDialog: async () => ({ canceled: true }) },
  }
  electronFake.Notification.isSupported = () => false

  const carregar = Module._load
  const alvo = path.join(__dirname, '..', 'main.js')
  Module._load = function (pedido) {
    if (pedido === 'electron') return electronFake
    if (pedido === './autostart') return semRuido({ instalado: () => true, noDesktop: () => true })
    return carregar.apply(this, arguments)
  }
  try {
    delete require.cache[require.resolve(alvo)]
    require(alvo)
  } finally {
    Module._load = carregar
  }
  return registro
}

const segundo = carrega(false)
check('sem o cadeado, o segundo widget nao abre janela', segundo.janelas === 0)
check('sem o cadeado, o segundo widget encerra sozinho', segundo.saiu === true)
check('sem o cadeado, nem chega a esperar o app ficar pronto', segundo.pronto === false)

const primeiro = carrega(true)
check('com o cadeado, o primeiro widget abre normalmente', primeiro.janelas === 1)
check('com o cadeado, o primeiro widget nao encerra', primeiro.saiu === false)
check(
  'o primeiro escuta second-instance pra trazer a janela pra frente',
  primeiro.eventos.includes('second-instance'),
)

check('o teste escreve na pasta temporaria, nao no ~/.capybara de verdade', fs.existsSync(path.join(dados, 'capybara', 'erros.log')))
fs.rmSync(dados, { recursive: true, force: true })

console.log(results.join('\n'))
const falhas = results.filter((r) => r.startsWith('FALHOU')).length
console.log(`\n${results.length - falhas}/${results.length} passaram`)
process.exit(falhas ? 1 : 0)
