// Confere o argv que cada acao do painel monta pro cswap.
//
// NADA e executado: o `swap` real e trocado por um dublê que so anota os
// argumentos. Nenhuma conta e criada, trocada ou removida por este teste.
const Module = require('node:module')
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')
const dados = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-actions-'))
process.env.CLAUDE_CONFIG_DIR = dados
let pastaDados = null

const chamadas = []
let ultimoAuto = null
let pidFake = 4242
const mexidos = []
const AUTO_PARADO = { running: false, incerto: false, pid: null, threshold: null, strategy: null, mine: false }
let autoFake = { ...AUTO_PARADO }
const CONTAS = [
  { number: 1, alias: 'zywl', email: 'zywl@lucas-lima.dev', active: true },
  { number: 2, alias: null, email: 'contato@lucas-lima.dev', active: false },
]
let lidasFake = { activeNumber: 1, foraDaLista: false, accounts: CONTAS, nextPollMs: null, staleCache: false }
let loginFake = 'outra'
let respostas = []
let respostasJson = []
let statusFake = null
const swapFake = {
  instalado: () => true,
  temContas: () => true,
  isPresent: () => true,
  readAccounts: () => lidasFake,
  loginDaConta: () => loginFake,
  readSettings: async () => ({
    path: 'settings.json',
    values: {
      'autoswitch.threshold': { value: 85, isSet: true },
      'autoswitch.strategy': { value: 'consume-first', isSet: true },
      'autoswitch.intervalSeconds': { value: 15, isSet: true },
    },
  }),
  esqueceAjustes: () => mexidos.push('esquece'),
  anotaAjuste: (k, v) => mexidos.push(`anota ${k}=${v}`),
  voltaAoPadrao: (k) => mexidos.push(`volta ${k}`),
  ajustesConhecidos: () => null,
  readVersion: async () => '0.25.0b1',
  readMappings: () => [],
  detectAuto: async () => ({ ...autoFake }),
  temSaidaAoVivo: () => false,
  invalidateAuto: () => {},
  startAuto: (o) => {
    ultimoAuto = o
    return { pid: pidFake, args: ['auto', '--threshold', String(o.threshold), '--strategy', o.strategy] }
  },
  stopAuto: async () => 1,
  refresh: () => {},
  setStateDir: (d) => (pastaDados = d),
  backupRoot: () => 'raiz',
  run: async (args, opts) => {
    chamadas.push({ args, opts: opts || null })
    return { ok: true, code: 0, stdout: 'ok', stderr: '', ...respostas.shift() }
  },
  runJson: async (args) => {
    chamadas.push({ args, opts: null })
    return { ok: true, data: statusFake, error: null, ...respostasJson.shift() }
  },
}

let lidosGit = []
let puxados = []
const gitFake = {
  scan: async () => lidosGit,
  fetchAll: async () => lidosGit,
  pullAll: async () => puxados,
}

let handler = null
let doGit = null
const electronFake = {
  app: {
    whenReady: () => new Promise(() => {}),
    requestSingleInstanceLock: () => true,
    setPath() {},
    setLoginItemSettings() {},
    quit() {},
    on() {},
  },
  BrowserWindow: function () {},
  ipcMain: {
    on() {},
    handle: (canal, fn) => {
      if (canal === 'swap-action') handler = fn
      if (canal === 'git-action') doGit = fn
    },
  },
  screen: { getPrimaryDisplay: () => ({ workArea: { x: 0, y: 0, width: 1920, height: 1040 } }) },
  Notification: function () {},
  shell: { openExternal() {} },
  dialog: {
    showSaveDialog: async (_j, o) => {
      electronFake.__saveDefault = o && o.defaultPath
      return { canceled: false, filePath: 'C:\\tmp\\contas.capybara' }
    },
    showOpenDialog: async (_j, o) => {
      electronFake.__openFilters = ((o && o.filters) || []).flatMap((f) => f.extensions || [])
      return { canceled: false, filePaths: ['C:\\tmp\\contas.capybara'] }
    },
  },
}
electronFake.Notification.isSupported = () => false

const carregar = Module._load
Module._load = function (pedido, pai, principal) {
  if (pedido === 'electron') return electronFake
  if (pedido === './swap') return swapFake
  if (pedido === './git') return gitFake
  if (pedido === './autostart') return new Proxy({ instalado: () => true, noDesktop: () => true }, { get: (alvo, chave) => (chave in alvo ? alvo[chave] : () => {}) })
  return carregar.apply(this, arguments)
}
require(path.join(__dirname, '..', 'main.js'))
Module._load = carregar

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${!ok && extra ? ` :: ${extra}` : ''}`)

async function argv(acao, payload) {
  chamadas.length = 0
  const r = await handler({}, acao, payload || {})
  return { r, args: chamadas.map((c) => c.args), stdin: chamadas.map((c) => c.opts && c.opts.stdin) }
}
const igual = (a, b) => JSON.stringify(a) === JSON.stringify(b)

async function esperado(nome, acao, payload, args) {
  const v = await argv(acao, payload)
  check(`${nome} -> ${args.join(' ')}`, igual(v.args[0], args))
}
async function recusa(nome, acao, payload) {
  const v = await argv(acao, payload)
  check(`${nome} recusado sem chamar o cswap`, v.r.ok === false && v.args.length === 0)
}

;(async () => {
  if (!handler) {
    console.error('FALHOU  main.js nao registrou o handler swap-action')
    process.exit(1)
  }

  await esperado('trocar de conta', 'switch', { id: 2 }, ['switch', '2'])
  loginFake = 'em-uso'
  const jaEmUso = await argv('switch', { id: 1 })
  check('clicar na conta que ja esta em uso nao chama o cswap', jaEmUso.args.length === 0 && jaEmUso.r.ok, JSON.stringify(jaEmUso.args))
  check('e diz que ela ja esta em uso', /zywl.*já está em uso/.test(jaEmUso.r.message), jaEmUso.r.message)
  loginFake = 'sem-login'
  await esperado('conta marcada, mas sem login no Claude Code: entra com ela', 'switch', { id: 1 }, ['switch', '1', '--force'])
  loginFake = 'nao-sei'
  const JA = { stdout: 'Already on Account-1 (zywl@lucas-lima.dev)\nTo rewrite the live login from the stored backup, run: cswap --switch-to 1 --force' }
  respostas = [JA]
  statusFake = { active: { number: 1, usageStatus: 'no_credentials' } }
  const semSaber = await argv('switch', { id: 1 })
  check(
    'sem conseguir ler o login: pergunta pro cswap e entra se faltar credencial',
    igual(semSaber.args, [['switch', '1'], ['status', '--json'], ['switch', '1', '--force']]) && semSaber.r.ok,
    JSON.stringify(semSaber.args),
  )
  respostas = [JA]
  statusFake = { active: { number: 1, usageStatus: 'ok' } }
  const estavaBem = await argv('switch', { id: 1 })
  check(
    'e nao troca nada se o cswap diz que ela esta bem',
    igual(estavaBem.args, [['switch', '1'], ['status', '--json']]) && /já está em uso/.test(estavaBem.r.message),
    `${JSON.stringify(estavaBem.args)} ${estavaBem.r.message}`,
  )
  statusFake = null
  loginFake = 'outra'
  respostas = [{ ok: false, code: 1, stdout: '', stderr: 'Error: Account-2 has no stored credentials.' }]
  const naoFoi = await argv('switch', { id: 2 })
  check('troca recusada pelo cswap nao vira sucesso', naoFoi.r.ok === false && /no stored credentials/.test(naoFoi.r.message), naoFoi.r.message)

  lidasFake = { ...lidasFake, activeNumber: null }
  for (const acao of ['auto-once', 'auto-dry', 'renew-all', 'renew-force', 'renew-dry', 'renew-sync']) {
    const v = await argv(acao, {})
    check(`${acao} sem conta em uso: diz o que fazer, em vez de dizer que esta tudo certo`, !v.r.ok && !v.args.length && /nenhuma conta em uso/.test(v.r.message), v.r.message)
  }
  lidasFake = { ...lidasFake, foraDaLista: true }
  const visita = await argv('auto-once', {})
  check('com um login fora da lista, manda adicionar ele', !visita.r.ok && !visita.args.length && /adicione/.test(visita.r.message), visita.r.message)
  lidasFake = { ...lidasFake, activeNumber: 1, foraDaLista: false }

  const FOI = { switched: true, reason: 'switched', to: { number: 2, email: 'contato@lucas-lima.dev' } }
  const ficou = (reason) => ({ switched: false, reason, to: { number: 1, email: 'zywl@lucas-lima.dev' }, message: `motivo ${reason} do cswap` })
  const rodizio = async (acao, ...dados) => {
    respostasJson = dados.map((data) => ({ data }))
    const v = await argv(acao, {})
    respostasJson = []
    return v
  }
  for (const [nome, acao, args] of [
    ['conta com mais folga', 'switch-best', ['switch', '--strategy', 'best', '--json']],
    ['rotacionar', 'switch-rotate', ['switch', '--json']],
    ['proxima disponivel', 'switch-next', ['switch', '--strategy', 'next-available', '--json']],
  ]) {
    const v = await rodizio(acao, FOI)
    check(`${nome} -> ${args.join(' ')}`, igual(v.args, [args]), JSON.stringify(v.args))
    check(`${nome}: diz em que conta ficou`, v.r.ok && v.r.message === 'agora na conta 2 (contato)', v.r.message)
  }
  for (const [acao, reason, ok, texto] of [
    ['switch-best', 'already-best', true, /^conta 1 \(zywl\) já é a que tem mais folga$/],
    ['switch-best', 'usage-unavailable', false, /não dá para comparar.*Rotacionar para a próxima/],
    ['switch-best', 'candidates-exhausted', false, /estão no limite; a conta não mudou/],
    ['switch-next', 'candidates-exhausted', false, /estão no limite; a conta não mudou/],
    ['switch-rotate', 'only-one-account', false, /só há uma conta guardada/],
    ['switch-rotate', 'no-valid-target', false, /nenhuma outra conta/],
    ['switch-next', 'motivo-novo', false, /^motivo motivo-novo do cswap$/],
  ]) {
    const v = await rodizio(acao, ficou(reason))
    check(`${acao} que nao trocou (${reason}) nao diz que trocou`, v.r.ok === ok && texto.test(v.r.message) && v.args.length === 1, `${v.r.ok} ${v.r.message}`)
  }
  const preso = await rodizio('switch-rotate', ficou('already-active'), FOI)
  check(
    'rotacionar com a anotacao do cswap atrasada: anda a partir da conta em uso, em vez de ficar parado',
    igual(preso.args, [['switch', '--json'], ['switch', '--strategy', 'next-available', '--json']]) && preso.r.message === 'agora na conta 2 (contato)',
    JSON.stringify(preso.args),
  )
  lidasFake = { ...lidasFake, activeNumber: null, foraDaLista: true }
  const deFora = await rodizio('switch-rotate', ficou('unmanaged-account'))
  check('rotacionar com um login fora da lista manda adicionar ele antes', !deFora.r.ok && /adicione ela antes/.test(deFora.r.message), deFora.r.message)
  lidasFake = { ...lidasFake, activeNumber: 1, foraDaLista: false }
  await esperado('trocar slots', 'slots-swap', { id: 1, outro: 2 }, ['swap', '1', '2'])
  await esperado('mover de slot', 'move', { id: 2, slot: 5 }, ['move', '2', '5'])
  await esperado('tirar da rotacao', 'disable', { id: 2 }, ['disable', '2'])
  await esperado('voltar pra rotacao', 'enable', { id: 2 }, ['enable', '2'])
  await esperado('definir apelido', 'alias-set', { id: 2, name: 'dev' }, ['alias', '2', 'dev'])
  await esperado('tirar apelido', 'alias-unset', { id: 2 }, ['alias', '2', '--unset'])

  // So o argv: o dublê nao executa nada, nenhuma conta e removida.
  const rem = await argv('remove', { id: 9 })
  check('remover monta o argv certo e responde a confirmacao no stdin', igual(rem.args[0], ['remove', '9']) && rem.stdin[0] === 'y\n')

  await esperado('adicionar conta logada', 'add', { alias: 'nova', slot: 3 }, ['add', '--alias', 'nova', '--slot', '3'])
  await esperado('adicionar sem opcoes', 'add', {}, ['add'])

  const responde = async (acao, payload, resposta) => {
    respostas = [resposta]
    const v = await argv(acao, payload)
    respostas = []
    return v.r
  }
  const diz = async (nome, acao, payload, resposta, ok, texto) => {
    const r = await responde(acao, payload, resposta)
    check(nome, r.ok === ok && texto.test(r.message), `${r.ok} ${r.message}`)
  }
  const AVISO = "Notice: could not verify that the stored credential belongs to contato@lucas-lima.dev (the identity lookup did not resolve). Registering anyway; re-run where the check can complete to confirm.\n"
  await diz('conta nova: diz em que slot ela entrou', 'add', {}, { stdout: `${AVISO}Added Account 2: contato@lucas-lima.dev [lucas]` }, true, /^conta 2 \(contato\) guardada$/)
  await diz('conta que ja estava guardada: diz que so o login foi atualizado', 'add', {}, { stdout: `${AVISO}Updated credentials for Account 2 (contato@lucas-lima.dev [lucas]).` }, true, /^conta 2 \(contato\) já estava guardada; o login dela foi atualizado$/)
  await diz('conta que ja estava guardada em outro slot: diz de onde ela saiu', 'add', { slot: 2 }, { stdout: `${AVISO}Moved from slot 7 \u2192 2\nAdded Account 2: contato@lucas-lima.dev [lucas]` }, true, /^conta 2 \(contato\) guardada; ela saiu do slot 7$/)
  const OCUPADO = { stdout: 'Slot 1 already occupied\nzywl@lucas-lima.dev [zywl]\nOverwrite slot 1? [y/N] Cancelled' }
  await diz('slot com dono: nada foi adicionado, e a tela diz de quem ele e', 'add', { slot: 1 }, OCUPADO, false, /^o slot 1 já é da conta zywl; nada foi adicionado/)
  await diz('token em slot com dono tambem', 'add-token', { token: 'sk-ant-abc', slot: 1 }, OCUPADO, false, /^o slot 1 já é da conta zywl; nada foi adicionado/)
  await diz('pergunta cancelada sem dizer o slot tambem nao vira sucesso', 'add', {}, { stdout: 'Cancelled' }, false, /nada foi adicionado/)
  await diz('ninguem logado: manda fazer o login antes', 'add', {}, { ok: false, code: 1, stdout: '', stderr: 'Error: No active Claude account found. Please log in first.' }, false, /\/login/)
  await diz('mover pra um slot vazio', 'move', { id: 2, slot: 5 }, { stdout: 'Moved contato@lucas-lima.dev to slot 5' }, true, /^conta 2 \(contato\) movida para o slot 5$/)
  await diz('mover pra um slot com dono: as duas trocam de lugar, e a tela conta', 'move', { id: 2, slot: 1 }, { stdout: 'Swapped Account 2 and Account 1:\n  1: contato@lucas-lima.dev\n  2: zywl@lucas-lima.dev' }, true, /slot 1 já era da conta zywl.*trocaram/)
  await diz('mover pro slot em que ela ja esta', 'move', { id: 2, slot: 2 }, { stdout: 'Already in slot 2: contato@lucas-lima.dev' }, true, /^conta 2 \(contato\) já está no slot 2$/)
  await diz('apelido de outra conta: diz de quem', 'add', { alias: 'zywl' }, { ok: false, code: 1, stdout: '', stderr: "Error: Alias 'zywl' is already used by account 1" }, false, /^o apelido zywl já é da conta 1 \(zywl\); nada foi adicionado/)
  const comToken = { token: 'sk-ant-abc', slot: 4, email: 'a@b.com' }
  const GUARDOU = { stdout: 'Added Account 4: a@b.com [personal] (from API key)' }
  const registra = async (payload, ...seguidas) => {
    respostas = seguidas
    const v = await argv('add-token', payload)
    respostas = []
    return v
  }
  const semApelido = await registra(comToken, GUARDOU)
  check('registrar token', igual(semApelido.args, [['add-token', '-', '--slot', '4', '--email', 'a@b.com']]), JSON.stringify(semApelido.args))
  check('o token vai pelo stdin, fora da lista de processos', semApelido.stdin[0] === 'sk-ant-abc\n' && !JSON.stringify(semApelido.args).includes('sk-ant'), JSON.stringify(semApelido.args))
  const comApelido = await registra({ ...comToken, alias: 'api' }, GUARDOU, { stdout: "Set alias 'api' for Account 4" })
  check(
    'token com apelido: guarda e depois grava o apelido na conta que entrou',
    comApelido.r.ok && igual(comApelido.args, [['add-token', '-', '--slot', '4', '--email', 'a@b.com'], ['alias', '4', 'api']]),
    JSON.stringify(comApelido.args),
  )
  const tokenRenovado = await registra({ token: 'sk-ant-abc', email: 'a@b.com', alias: 'api' }, { stdout: 'Updated token for Account 6 (a@b.com [personal]).' }, {})
  check('token de conta que ja existe: o apelido vai pra ela', igual(tokenRenovado.args[1], ['alias', '6', 'api']) && /já estava guardada/.test(tokenRenovado.r.message), tokenRenovado.r.message)
  const apelidoRepetido = await registra({ ...comToken, alias: 'zywl' }, GUARDOU, { ok: false, code: 1, stdout: '', stderr: "Error: Alias 'zywl' is already used by account 1" })
  check(
    'apelido que ja tem dono: diz que o token entrou e que o apelido nao',
    apelidoRepetido.r.ok && /^conta 4 guardada, mas sem o apelido: zywl já é da conta 1 \(zywl\)$/.test(apelidoRepetido.r.message),
    apelidoRepetido.r.message,
  )
  const apelidoRecusado = await registra({ ...comToken, alias: 'api' }, GUARDOU, { ok: false, code: 1, stdout: '', stderr: 'Error: motivo do cswap' })
  check('outro erro no apelido tambem aparece', apelidoRecusado.r.ok && /mas sem o apelido: Error: motivo do cswap$/.test(apelidoRecusado.r.message), apelidoRecusado.r.message)
  const naoEntrou = await registra({ ...comToken, alias: 'api' }, { stdout: 'Slot 4 already occupied\nx@y.com [personal]\nOverwrite slot 4? [y/N] Cancelled' })
  check('token que nao entrou nao mexe em apelido nenhum', naoEntrou.r.ok === false && naoEntrou.args.length === 1, JSON.stringify(naoEntrou.args))
  await recusa('apelido invalido', 'add-token', { token: 'sk-ant-abc', alias: 'meu apelido' })

  await esperado('checar agora', 'auto-once', {}, ['auto', '--once'])
  await esperado('simular', 'auto-dry', {}, ['auto', '--once', '--dry-run'])
  await esperado('gravar ajuste', 'config-set', { key: 'autoswitch.threshold', value: 85 }, ['config', 'set', 'autoswitch.threshold', '85'])
  await esperado('gravar estrategia', 'config-set', { key: 'autoswitch.strategy', value: 'consume-first' }, ['config', 'set', 'autoswitch.strategy', 'consume-first'])
  await esperado('ligar reserva semanal', 'config-set', { key: 'autoswitch.weeklyReserve', value: true }, ['config', 'set', 'autoswitch.weeklyReserve', 'true'])
  await esperado('desligar reserva semanal', 'config-set', { key: 'autoswitch.weeklyReserve', value: false }, ['config', 'set', 'autoswitch.weeklyReserve', 'false'])
  await esperado('gravar tema', 'config-set', { key: 'ui.theme', value: 'dark' }, ['config', 'set', 'ui.theme', 'dark'])
  await esperado('voltar ao padrao', 'config-unset', { key: 'autoswitch.model' }, ['config', 'unset', 'autoswitch.model'])
  await esperado('diagnostico de tokens', 'token-status', {}, ['list', '--token-status'])
  await esperado('atualizar cswap', 'upgrade', {}, ['upgrade'])

  await esperado('exportar tudo', 'export', {}, ['export', 'C:\\tmp\\contas.capybara'])
  await esperado('exportar uma conta completa', 'export', { id: 2, completo: true }, ['export', 'C:\\tmp\\contas.capybara', '--full', '--account', '2'])
  await esperado('importar', 'import', {}, ['import', 'C:\\tmp\\contas.capybara'])
  await esperado('importar sobrescrevendo', 'import', { sobrescrever: true }, ['import', 'C:\\tmp\\contas.capybara', '--force'])
  const importou = (novas, trocadas, puladas, resto = '') => ({ stdout: '', stderr: `Done: ${novas} imported, ${trocadas} overwritten, ${puladas} skipped${resto}\n` })
  lidasFake = { ...lidasFake, activeNumber: null }
  await diz('importar em um PC novo: diz quantas entraram e o que fazer agora', 'import', {}, importou(2, 0, 0), true, /^2 contas novas\. Nenhuma conta em uso; clique no nome de uma/)
  lidasFake = { ...lidasFake, activeNumber: 1 }
  await diz('parte ja estava aqui: conta separado', 'import', {}, importou(1, 0, 2), true, /^1 conta nova, 2 já estavam aqui$/)
  await diz('todas ja estavam aqui: nada mudou, e diz como trocar o login', 'import', {}, importou(0, 0, 2), false, /^nada mudou: as contas do arquivo já estão aqui\..*"Sobrescrever contas que já existem"$/)
  await diz('login trocado porque o daqui tinha morrido', 'import', {}, importou(0, 0, 0, ', 1 replaced (dead token)'), true, /^1 com o login atualizado$/)
  loginFake = 'sem-login'
  await diz('login novo da conta em uso: diz pra clicar nela', 'import', { sobrescrever: true }, importou(0, 2, 0), true, /^2 com o login atualizado\. Clique em zywl para usar o login importado$/)
  loginFake = 'outra'
  await diz('arquivo sem conta nenhuma', 'import', {}, importou(0, 0, 0), false, /nenhuma conta/)
  await diz('arquivo que o cswap recusa', 'import', {}, { ok: false, code: 1, stdout: '', stderr: 'Error: motivo do cswap' }, false, /motivo do cswap/)
  check(
    'o arquivo sugerido no export e .capybara, nao .cswap',
    /contas\.capybara$/.test(electronFake.__saveDefault || '') && !/\.cswap$/.test(electronFake.__saveDefault || ''),
    electronFake.__saveDefault,
  )
  check(
    'mas abrir ainda aceita .cswap, pra quem exportou antes',
    (electronFake.__openFilters || []).includes('cswap') && (electronFake.__openFilters || []).includes('capybara'),
    JSON.stringify(electronFake.__openFilters),
  )

  await esperado('com o dono certo, age', 'remove', { id: 2, dono: 'contato@lucas-lima.dev', donoOrg: null }, ['remove', '2'])
  for (const acao of ['remove', 'switch', 'disable']) {
    await recusa(`${acao}: o slot mudou de dono depois que a tela foi desenhada`, acao, { id: 1, dono: 'contato@lucas-lima.dev', donoOrg: null })
  }
  const parou = (motivo) => ({ ok: false, code: 2, stdout: `10:00:00  Account-1: 5h 98% used\n10:00:00  no switch: ${motivo}\n`, stderr: '' })
  await diz('checar agora com folga', 'auto-once', {}, parou('below-threshold (5h 10% < 90%)'), true, /tranquila/)
  await diz('checar agora dentro da espera nao diz que esta tranquila', 'auto-once', {}, parou('cooldown'), true, /^nada foi trocado.*espera/)
  await diz('checar agora sem leitura de uso', 'auto-dry', {}, parou('active-usage-unknown (1/3 before failover)'), true, /não deu para ler o uso/)
  await diz('motivo novo do cswap nao vira tranquila', 'auto-once', {}, parou('motivo-novo'), true, /^nada foi trocado agora$/)
  await diz('exportar tudo com conta sem login guardado diz qual ficou de fora', 'export', {}, { stderr: 'Skipping Account-2 (contato@lucas-lima.dev): no stored credentials/config\nExported 1 account(s) to x' }, false, /mas sem 2 \(contato\)/)

  await esperado('mapear pasta', 'map', { id: 2 }, ['map', '2', 'C:\\tmp\\contas.capybara'])
  await esperado('desmapear', 'unmap', { dir: 'C:\\projeto' }, ['unmap', 'C:\\projeto'])

  // ligar/parar o auto nao passa pelo run(): e processo destacado
  const lig = await argv('auto-start', {})
  check('ligar auto usa startAuto com o que esta gravado', lig.r.ok && /85/.test(lig.r.message || '') === false && lig.args.length === 0)
  check(
    `o auto sobe com limite, estrategia e intervalo gravados (${JSON.stringify(ultimoAuto)})`,
    ultimoAuto &&
      ultimoAuto.threshold === 85 &&
      ultimoAuto.strategy === 'consume-first' &&
      ultimoAuto.interval === 15,
  )
  const par = await argv('auto-stop', {})
  check('parar auto usa stopAuto', par.r.ok && par.args.length === 0)
  pidFake = null
  const semCswap = await argv('auto-start', {})
  check('auto que nao subiu nao vira "auto ligado"', semCswap.r.ok === false && /não subiu/.test(semCswap.r.message), semCswap.r.message)
  pidFake = 4242

  autoFake = { ...AUTO_PARADO, running: true, pid: 777 }
  ultimoAuto = null
  const jaLigado = await argv('auto-start', {})
  check('ligar com o auto ja rodando nao sobe um segundo', jaLigado.r.ok === true && ultimoAuto === null)
  autoFake = { ...AUTO_PARADO, incerto: true }
  const semConferir = await argv('auto-start', {})
  check('ligar sem conseguir conferir os processos nao sobe as cegas', semConferir.r.ok === false && ultimoAuto === null)
  autoFake = { ...AUTO_PARADO }

  await recusa('apelido com espaco', 'alias-set', { id: 1, name: 'meu apelido' })
  await recusa('apelido so de numero', 'alias-set', { id: 1, name: '42' })
  await recusa('conta com caractere estranho', 'switch', { id: 'a; rm -rf /' })
  await recusa('slot fora da faixa', 'move', { id: 1, slot: 0 })
  await recusa('chave de config desconhecida', 'config-set', { key: 'autoswitch.qualquer', value: 1 })
  await recusa('threshold abaixo do minimo', 'config-set', { key: 'autoswitch.threshold', value: 10 })
  await recusa('estrategia invalida', 'config-set', { key: 'autoswitch.strategy', value: 'roleta' })
  await recusa('token com espaco', 'add-token', { token: 'sk ant' })
  await recusa('acao inexistente', 'nao-existe', {})

  const mexeu = async (acao, payload) => {
    const antes = mexidos.length
    await argv(acao, payload)
    return mexidos.slice(antes).join(' | ')
  }
  const gravou = await mexeu('config-set', { key: 'autoswitch.threshold', value: 85 })
  check('gravar ajuste anota o valor gravado nos ajustes guardados', gravou === 'anota autoswitch.threshold=85', gravou)
  const voltou = await mexeu('config-unset', { key: 'autoswitch.model' })
  check('voltar ao padrao anota o padrao', voltou === 'volta autoswitch.model', voltou)
  check('atualizar o cswap esquece os ajustes guardados (o padrao pode mudar)', (await mexeu('upgrade', {})) === 'esquece')
  check('trocar de conta nao mexe nos ajustes guardados', (await mexeu('switch', { id: 2 })) === '')

  const st = await argv('state', {})
  check(
    'state devolve contas, ajustes, auto, versao e pastas',
    st.r.ok &&
      st.r.state &&
      st.r.state.present &&
      st.r.state.accounts &&
      st.r.state.settings &&
      st.r.state.auto &&
      st.r.state.versao === '0.25.0b1' &&
      Array.isArray(st.r.state.mappings),
  )

  const projeto = (nome, resto) => ({ nome, atras: 0, mudancas: 0, ...resto })
  const verifica = async (nome, repos, ok, texto) => {
    lidosGit = repos
    const r = await doGit({}, 'check', {})
    check(nome, r.ok === ok && texto.test(r.message), `${r.ok} ${r.message}`)
  }
  const mudo = { semResposta: true }
  await verifica('verificar com todos respondendo e nada novo', [projeto('a'), projeto('b')], true, /^tudo em dia$/)
  await verifica('verificar com atraso', [projeto('a', { atras: 3 }), projeto('b')], true, /^1 atrasado\(s\)$/)
  await verifica('sem internet, verificar nao diz que esta tudo em dia', [projeto('a', mudo), projeto('b', mudo)], false, /^nenhum projeto respondeu; confira a internet/)
  await verifica('parte sem resposta: diz quais', [projeto('a'), projeto('b', mudo)], false, /^nenhum atraso no que respondeu · sem resposta: b$/)
  await verifica('muitos sem resposta: a lista nao estica a tela', [projeto('z', { atras: 1 }), ...'abcde'.split('').map((n) => projeto(n, mudo))], false, /^1 atrasado\(s\) · sem resposta: a, b, c e mais 2$/)
  const puxa = async (nome, res, ok, texto) => {
    puxados = res
    const r = await doGit({}, 'pull-all', {})
    check(nome, r.ok === ok && texto.test(r.message), `${r.ok} ${r.message}`)
  }
  await puxa('atualizar todos sem surpresa', [{ nome: 'a', ok: true }, { nome: 'b', ok: true }], true, /^2 de 2 atualizados$/)
  await puxa('atualizar todos diz onde ficou o arquivo da pessoa', [{ nome: 'a', ok: true, guardou: 1 }], true, /arquivos seus guardados em \.git\/capybara-nao-rastreados: a$/)
  await puxa('e qual submodulo ficou parado', [{ nome: 'a', ok: true, parados: ['lib'] }, { nome: 'b', ok: true, parados: [] }], true, /submódulo com commit seu ficou como estava: a$/)
  await puxa('mudancas que ficaram so no stash tambem aparecem', [{ nome: 'a', ok: true, stash: true }], true, /suas mudanças conflitaram, veja: a$/)
  await puxa('falha em um nao vira sucesso', [{ nome: 'a', ok: true }, { nome: 'b', ok: false }], false, /^1 de 2 atualizados · falhou: b$/)

  check('o teste usa a pasta temporaria, nao o ~/.capybara de verdade', pastaDados === path.join(dados, 'capybara'))
  fs.rmSync(dados, { recursive: true, force: true })

  console.log(results.join('\n'))
  const falhas = results.filter((r) => r.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
