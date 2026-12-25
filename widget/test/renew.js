// Confere o aquecimento. O que este teste protege acima de tudo sao as duas
// regras de seguranca aprendidas na marra:
//
//   1. NUNCA chamar `cswap run`. Ele roda o claude num perfil isolado, o claude
//      rotaciona a familia de tokens la dentro e nada sincroniza de volta pro
//      cofre — a conta parece viva na lista e morre quando voce troca pra ela.
//   2. So a conta ATIVA pode ser aquecida, nem com --force.
//
// NADA e executado: `swap` e `child_process.spawn` sao dubles que so anotam.
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')
const cp = require('node:child_process')

const results = []
function check(nome, ok, detalhe) {
  results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${detalhe ? ` :: ${detalhe}` : ''}`)
}

const HORA = 60 * 60 * 1000
function conta(number, { alias = null, pct = 0, resetMs = null, disabled = false, active = false, orgUuid = null } = {}) {
  return {
    number,
    alias,
    active,
    email: `c${number}@exemplo.com`,
    orgUuid,
    disabled,
    five: resetMs === null && pct === null ? null : { pct, resetMs, clock: '23:00' },
  }
}

const cswapChamadas = []
let contasFake = []
const VIVO_OK = { lido: true, temAccess: true, temRefresh: true, expira: 2000, email: 'c1@exemplo.com', org: null }
const COFRE_OK = { lido: true, temAccess: true, temRefresh: true, expira: 1000 }
let vivoFake = { ...VIVO_OK }
let cofreFake = { ...COFRE_OK }
let mesmaGeracaoFake = false
let saidaAdd = 'ok'
const leiturasCofre = []
const listasJson = []
const swapFake = {
  backupRoot: () => 'raiz',
  readAccounts: () => ({ activeNumber: 1, accounts: contasFake, nextPollMs: null, staleCache: false }),
  loginVivo: () => vivoFake,
  cofreDe: (n, e, o) => {
    leiturasCofre.push(o || {})
    return cofreFake
  },
  mesmaGeracao: () => mesmaGeracaoFake,
  run: async (args, opts) => {
    cswapChamadas.push({ args, opts: opts || {} })
    return { ok: true, code: 0, stdout: args[0] === 'add' ? saidaAdd : 'ok', stderr: '' }
  },
  runJson: async (args) => {
    listasJson.push(args)
    return { ok: true, data: { accounts: [] }, error: null }
  },
}
const swapPath = require.resolve('../swap.js')
require.cache[swapPath] = { id: swapPath, filename: swapPath, loaded: true, exports: swapFake }

// Duble do spawn: o renew fala com o `claude` por aqui.
const claudeChamadas = []
let proximoFalha = null
cp.spawn = (bin, args, opts) => {
  claudeChamadas.push({ bin, args, opts: opts || {} })
  const falha = proximoFalha
  proximoFalha = null
  const ouvintes = {}
  const fake = {
    stdout: { on: (e, cb) => (ouvintes[`out:${e}`] = cb) },
    stderr: { on: (e, cb) => (ouvintes[`err:${e}`] = cb) },
    stdin: { end() {}, write() {} },
    kill() {},
    on: (e, cb) => {
      if (e === 'close') {
        setImmediate(() => {
          if (falha) ouvintes['err:data'] && ouvintes['err:data'](falha)
          cb(falha ? 1 : 0)
        })
      }
    },
  }
  return fake
}

const binFake = fs.mkdtempSync(path.join(os.tmpdir(), 'renew-bin-'))
const binExe = fs.mkdtempSync(path.join(os.tmpdir(), 'renew-exe-'))
fs.writeFileSync(path.join(binFake, 'claude.cmd'), '')
fs.writeFileSync(path.join(binExe, 'claude.exe'), '')
process.env.PATH = binFake
function logico(c) {
  if (!c || !/^cmd(\.exe)?$/i.test(path.basename(c.bin))) return c
  const partes = [...String(c.args[3] || '').slice(1, -1).matchAll(/"([^"]*)"/g)].map((m) => m[1])
  return { bin: partes[0] || '', args: partes.slice(1), opts: c.opts }
}

const renew = require('../renew.js')
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'renew-teste-'))
renew.setStateDir(tmp)
const marcaPath = path.join(tmp, 'aquecimento.json')
const limpa = () => {
  cswapChamadas.length = 0
  claudeChamadas.length = 0
  listasJson.length = 0
}

;(async () => {
  // ---- REGRA 1: nunca `cswap run` ----
  contasFake = [conta(1, { active: true }), conta(2), conta(3, { alias: 'star' })]
  limpa()
  await renew.aquecerTodas({ force: true })
  check(
    'NUNCA chama `cswap run` (regra que derrubava o login das contas)',
    cswapChamadas.every((c) => c.args[0] !== 'run'),
    cswapChamadas.map((c) => c.args[0]).join(',') || '(nenhuma)',
  )
  check(
    'e nunca `switch` — aquecer nao pode mexer na conta ativa',
    cswapChamadas.every((c) => c.args[0] !== 'switch'),
  )

  // ---- REGRA 2: so a conta ativa ----
  check('so a conta ativa recebe chamada', claudeChamadas.length === 1, `${claudeChamadas.length} chamada(s)`)
  const r1 = await renew.aquecerTodas({ force: true })
  const naoAtivas = r1.itens.filter((i) => i.numero !== 1)
  check(
    'as nao-ativas sao puladas mesmo com --force',
    naoAtivas.length === 2 && naoAtivas.every((i) => /so a conta ativa/.test(i.pulada || '')),
    naoAtivas.map((i) => i.pulada).join(' | '),
  )
  check('e a mensagem nao diz que elas ja estao quentes', r1.message === '1 aquecida', r1.message)
  const clicada = await renew.aquecerTodas({ apenas: '2', force: true, incluirDesligadas: true })
  check(
    'clicar numa conta que nao esta em uso explica por que nao aqueceu',
    clicada.ok === false && /só a conta em uso/i.test(clicada.message) && /conta 2/.test(clicada.message),
    clicada.message,
  )
  contasFake = [conta(2), conta(3)]
  const ninguem = await renew.aquecerTodas({ force: true })
  check('sem nenhuma conta em uso, diz isso', ninguem.ok === false && /nenhuma conta em uso/.test(ninguem.message), ninguem.message)
  contasFake = [conta(1, { active: true }), conta(2), conta(3, { alias: 'star' })]
  check(
    'aquece() recusa direto uma conta nao-ativa',
    (await renew.aquece(conta(9), {})).ok === false,
  )

  // ---- a chamada em si ----
  limpa()
  await renew.aquecerTodas({ force: true })
  const a = logico(claudeChamadas[0])
  check('fala com o claude, nao com o cswap', a && /claude(\.cmd|\.exe)?$/i.test(path.basename(a.bin)), a && a.bin)
  check('monta `-p ok --model haiku`', a && a.args.join(' ') === '-p ok --model haiku', a && a.args.join(' '))
  if (process.platform === 'win32') {
    const c = claudeChamadas[0]
    check(
      'no Windows o claude.cmd passa pelo cmd.exe /d /s /c com cada argumento entre aspas',
      /^cmd(\.exe)?$/i.test(path.basename(c.bin)) &&
        c.args.slice(0, 3).join(' ') === '/d /s /c' &&
        c.args[3] === `""${path.join(binFake, 'claude.cmd')}" "-p" "ok" "--model" "haiku""` &&
        c.opts.windowsVerbatimArguments === true,
      `${c.bin} ${c.args.join(' ')}`,
    )
    process.env.PATH = binExe
    limpa()
    await renew.aquecerTodas({ force: true })
    const e = claudeChamadas[0]
    check(
      'com o claude.exe do instalador nativo no PATH, roda direto sem cmd.exe',
      e && e.bin === path.join(binExe, 'claude.exe') && e.args.join(' ') === '-p ok --model haiku' && !e.opts.windowsVerbatimArguments,
      e && `${e.bin} ${e.args.join(' ')}`,
    )
    process.env.PATH = binFake
    limpa()
    const injetado = await renew.aquece(conta(1, { active: true }), { modelo: 'haiku & calc' })
    check('modelo com caractere de shell e recusado antes de abrir qualquer processo', !injetado.ok && claudeChamadas.length === 0, injetado.erro)
  }
  check(
    'CLAUDE_CONFIG_DIR sai do ambiente (senao a chamada iria pro perfil errado)',
    a && a.opts.env && a.opts.env.CLAUDE_CONFIG_DIR === undefined,
  )
  check(
    'ANTHROPIC_API_KEY sai do ambiente (senao ignora o login OAuth)',
    a && a.opts.env && a.opts.env.ANTHROPIC_API_KEY === undefined,
  )
  limpa()
  await renew.aquecerTodas({ modelo: 'sonnet', force: true })
  check('respeita o modelo pedido', logico(claudeChamadas[0]).args.includes('sonnet'))

  // ---- quem e frio ----
  check('sem bloco de 5h a conta e fria', renew.janelaFria(conta(1, { pct: null, resetMs: null })) === true)
  check('reset no passado conta como fria', renew.janelaFria(conta(1, { pct: 25, resetMs: -5000 })) === true)
  check('reset no futuro significa janela no ar', renew.janelaFria(conta(1, { pct: 0, resetMs: 4 * HORA })) === false)
  check(
    'pct alto com reset vencido ainda e fria (o pct nao e o sinal)',
    renew.janelaFria(conta(1, { pct: 90, resetMs: -1 })) === true,
  )

  // ---- nao gasta a toa ----
  fs.rmSync(marcaPath, { force: true })
  contasFake = [conta(1, { active: true, resetMs: 4 * HORA })]
  limpa()
  const quente = await renew.aquecerTodas({})
  check('conta com a janela no ar nao recebe chamada', claudeChamadas.length === 0)
  check('e o resultado explica o motivo', /ja esta rodando/.test(quente.itens[0].pulada || ''))
  check('e a mensagem diz que ela ja esta quente', quente.ok === true && quente.message === '1 já quente', quente.message)
  check('sem nada aquecido nao roda o `cswap list --json` a toa', listasJson.length === 0, `${listasJson.length} chamada(s)`)

  limpa()
  const simulado = await renew.aquecerTodas({ dryRun: true, force: true })
  check('--dry-run nao chama nada', claudeChamadas.length === 0)
  check('e a mensagem nao diz que aqueceu', simulado.message === '1 seria aquecida', simulado.message)

  // ---- falha e recuo ----
  fs.rmSync(marcaPath, { force: true })
  contasFake = [conta(1, { active: true })]
  limpa()
  proximoFalha = 'Your organization has disabled Claude subscription access\r\nLaunching Account-1 (x)'
  const ruim = await renew.aquecerTodas({})
  check('falha e reportada', ruim.ok === false && ruim.itens[0].ok === false)
  check('o motivo real e preservado', /organization has disabled/.test(ruim.itens[0].erro || ''))
  check('o ruido "Launching Account-N" nao vaza', !/Launching Account/.test(ruim.itens[0].erro || ''))
  check('a falha fica gravada pra servir de recuo', !!(JSON.parse(fs.readFileSync(marcaPath, 'utf8')).falhas || {})['1'])
  check('aquecimento que falhou tambem nao roda o `cswap list --json`', listasJson.length === 0, `${listasJson.length} chamada(s)`)

  limpa()
  const denovo = await renew.aquecerTodas({})
  check('conta que acabou de falhar nao e martelada', claudeChamadas.length === 0)
  check('e a tela recebe o porque', /falhou ha pouco/.test(denovo.itens[0].pulada || ''))
  check('e a mensagem nao diz que ela ja esta quente', denovo.message === '1 em recuo após falhar', denovo.message)

  // ---- sucesso limpa o recuo ----
  fs.rmSync(marcaPath, { force: true })
  limpa()
  await renew.aquecerTodas({})
  const m2 = JSON.parse(fs.readFileSync(marcaPath, 'utf8'))
  check('sucesso grava quando foi aquecida', !!(m2.contas && m2.contas['1']))
  check(
    'conta aquecida de verdade: um `cswap list --json` le o uso novo',
    listasJson.length === 1 && listasJson[0].join(' ') === 'list --json',
    `${listasJson.length} chamada(s)`,
  )
  check('e nao deixa falha pendurada', !m2.falhas || !m2.falhas['1'])
  limpa()
  await renew.aquecerTodas({})
  check('aquecida ha pouco nao repete', claudeChamadas.length === 0)

  // ---- guarda do cofre ----
  contasFake = [conta(1, { active: true, alias: 'tom' }), conta(2)]
  limpa()
  const sync = await renew.sincronizaCofre()
  check('sincroniza o cofre da conta ATIVA', sync.ok && sync.numero === 1, `conta ${sync.numero}`)
  check(
    'usa `add --slot <ativa>` (resync sem trocar quem esta ativo)',
    cswapChamadas[0] && cswapChamadas[0].args.slice(0, 3).join(' ') === 'add --slot 1',
    cswapChamadas[0] && cswapChamadas[0].args.join(' '),
  )
  check('preserva o apelido', cswapChamadas[0].args.includes('tom'))
  check('nunca usa `switch` pra sincronizar', cswapChamadas.every((c) => c.args[0] !== 'switch'))
  contasFake = [conta(1), conta(2)]
  check('sem conta ativa, nao faz nada', (await renew.sincronizaCofre()).ok === false)

  const tentaGravar = async (vivo, cofre) => {
    vivoFake = { ...VIVO_OK, ...vivo }
    cofreFake = { ...COFRE_OK, ...cofre }
    contasFake = [conta(1, { active: true, alias: 'tom' }), conta(2)]
    limpa()
    const r = await renew.sincronizaCofre()
    return { r, gravou: cswapChamadas.some((c) => c.args[0] === 'add') }
  }
  const vazio = await tentaGravar({ temAccess: false, temRefresh: false })
  check(
    'login vivo sem token NAO sobrescreve o cofre (foi assim que a tom perdeu a credencial)',
    !vazio.gravou && vazio.r.ok === false && vazio.r.pulado === true,
    vazio.r.message,
  )
  check('o aviso diz que o cofre foi preservado e como recuperar', /preservado/.test(vazio.r.message || '') && /\/login/.test(vazio.r.message || ''))
  const outra = await tentaGravar({ email: 'outra@exemplo.com' })
  check('login vivo de outra conta nao grava no slot da ativa', !outra.gravou && outra.r.pulado === true, outra.r.message)
  const semRefresh = await tentaGravar({ temRefresh: false })
  check('login vivo que perdeu o refresh token nao apaga o que o cofre tem', !semRefresh.gravou && semRefresh.r.pulado === true)
  const setupToken = await tentaGravar({ temRefresh: false }, { temRefresh: false })
  check('conta de setup-token (sem refresh no cofre tambem) continua sincronizando', setupToken.gravou && setupToken.r.ok === true)
  const caixa = await tentaGravar({ email: 'C1@Exemplo.COM' })
  check('email com maiuscula diferente ainda e a mesma conta', caixa.gravou)
  const semEmail = await tentaGravar({ email: null })
  check('sem email no config vivo, decide so pelos tokens', semEmail.gravou)
  if (process.platform !== 'darwin') {
    const ilegivel = await tentaGravar({ lido: false, temAccess: false, temRefresh: false })
    check('login vivo ilegivel nao grava nada', !ilegivel.gravou && ilegivel.r.pulado === true)
  }
  const saudavel = await tentaGravar({}, {})
  check('login vivo saudavel sincroniza normalmente', saudavel.gravou && saudavel.r.ok === true && !saudavel.r.pulado)
  check('a guarda le o cofre na hora, sem cache', leiturasCofre.length > 0 && leiturasCofre[leiturasCofre.length - 1].semCache === true)

  const cofreMaisNovo = await tentaGravar({ expira: 1000 }, { expira: 5000 })
  check(
    'cofre com geracao mais nova que o login vivo NAO e sobrescrito pela geracao velha',
    !cofreMaisNovo.gravou && cofreMaisNovo.r.pulado === true,
    cofreMaisNovo.r.message,
  )
  const vivoMaisNovo = await tentaGravar({ expira: 9000 }, { expira: 5000 })
  check('login vivo rotacionado (mais novo) e o que o resync existe pra salvar', vivoMaisNovo.gravou && vivoMaisNovo.r.ok === true)
  const semExpira = await tentaGravar({ expira: null }, { expira: null })
  check('sem data de expiracao, decide pelos outros criterios', semExpira.gravou)

  mesmaGeracaoFake = true
  const emDia = await tentaGravar({}, {})
  check('mesma geracao no vivo e no cofre: nao roda cswap add a toa', !emDia.gravou && emDia.r.ok === true && !emDia.r.pulado)
  mesmaGeracaoFake = false

  contasFake = [conta(1, { active: true, alias: 'tom', disabled: true })]
  vivoFake = { ...VIVO_OK }
  cofreFake = { ...COFRE_OK }
  limpa()
  const desligada = await renew.sincronizaCofre()
  check(
    'conta ativa fora da rotacao nao e religada pelo resync (cswap add --slot devolve ela pra rotacao)',
    !cswapChamadas.some((c) => c.args[0] === 'add') && desligada.pulado === true,
    desligada.message,
  )

  const outraOrg = await tentaGravar({ org: 'org-b' })
  contasFake[0].orgUuid = 'org-a'
  limpa()
  const outraOrg2 = await renew.sincronizaCofre()
  check(
    'mesmo email em outra organizacao nao grava no slot da ativa',
    outraOrg.gravou && !cswapChamadas.some((c) => c.args[0] === 'add') && outraOrg2.pulado === true,
    outraOrg2.message,
  )

  saidaAdd = 'Slot 1 already occupied\nCancelled'
  const cancelado = await tentaGravar({}, {})
  check('cswap add que cancelou (sai com 0) nao e contado como sincronizado', cancelado.gravou && cancelado.r.ok === false, cancelado.r.message)
  saidaAdd = 'ok'

  vivoFake = { ...VIVO_OK }
  cofreFake = { ...COFRE_OK }

  // ---- estado pra tela ----
  contasFake = [conta(1, { active: true, resetMs: 4 * HORA }), conta(2)]
  const st = renew.estado()
  check('estado traz todas as contas com rotulo', st.total === 2 && !!st.contas[0].rotulo)

  let marcaAtual = {}
  try {
    marcaAtual = JSON.parse(fs.readFileSync(marcaPath, 'utf8'))
  } catch {}
  fs.writeFileSync(
    marcaPath,
    JSON.stringify({
      ...marcaAtual,
      falhas: {
        1: { quando: new Date(Date.now() - 48 * HORA).toISOString(), motivo: 'spawn EINVAL' },
        2: { quando: new Date(Date.now() - HORA).toISOString(), motivo: 'sem acesso' },
      },
    }),
  )
  const comFalhas = renew.estado()
  check('falha que ja passou do recuo de 12h nao aparece mais como falha', comFalhas.contas[0].falha === null, JSON.stringify(comFalhas.contas[0].falha))
  check('falha dentro do recuo continua aparecendo', !!comFalhas.contas[1].falha)

  fs.rmSync(tmp, { recursive: true, force: true })
  fs.rmSync(binFake, { recursive: true, force: true })
  fs.rmSync(binExe, { recursive: true, force: true })
  console.log(results.join('\n'))
  const falhas = results.filter((r) => r.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
