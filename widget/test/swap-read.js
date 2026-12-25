// Verifica a leitura do claude-swap: ordem das contas, conta ativa, conta fora
// da rotacao, conta sem dado em cache — e que nada dentro do cswap e escrito.
const fs = require('node:fs')
const path = require('node:path')

const { casa: tmp, raiz: root, bin } = require('./casa-falsa')('glass-swap-')
fs.mkdirSync(path.join(root, 'cache'), { recursive: true })

const now = Math.floor(Date.now() / 1000)
fs.writeFileSync(
  path.join(root, 'sequence.json'),
  JSON.stringify({
    activeAccountNumber: 2,
    sequence: [2, 1],
    accounts: {
      1: { email: 'um@exemplo.com', alias: 'um', organizationName: 'Org Um' },
      2: { email: 'dois@exemplo.com', alias: 'dois', organizationName: 'Org Dois' },
      3: { email: 'tres@exemplo.com', organizationName: 'Org Tres' },
    },
  }),
)
fs.writeFileSync(
  path.join(root, 'cache', 'usage.json'),
  JSON.stringify({
    schemaVersion: 2,
    accounts: {
      1: {
        email: 'um@exemplo.com',
        fetchedAt: now - 120,
        lastError: null,
        lastGood: {
          five_hour: { pct: 8, resets_at: new Date(Date.now() + 3600000).toISOString(), clock: '17:40' },
          seven_day: { pct: 42, resets_at: new Date(Date.now() + 86400000).toISOString(), clock: 'Aug 11' },
          scoped: [{ name: 'Fable', pct: 17 }],
        },
        nextPollAt: now + 180,
      },
      2: { email: 'dois@exemplo.com', fetchedAt: now - 30, lastError: null, lastGood: {}, nextPollAt: now + 60 },
    },
  }),
)

const cp = require('node:child_process')
const execFileReal = cp.execFile
let processosFake = { erro: null, linhas: [] }
cp.execFile = (bin, args, opts, cb) => {
  if (bin !== 'powershell' && bin !== 'ps') return execFileReal(bin, args, opts, cb)
  const sep = bin === 'ps' ? ' ' : '|'
  const saida = processosFake.linhas.map(([pid, cmd]) => `${pid}${sep}${cmd}`).join('\n')
  setImmediate(() => cb(processosFake.erro, processosFake.erro ? '' : saida, ''))
  return { kill() {} }
}
const swap = require('../swap')
swap.setStateDir(tmp)

const snapshot = () =>
  fs
    .readdirSync(root, { recursive: true })
    .map((f) => {
      const p = path.join(root, String(f))
      const st = fs.statSync(p)
      return `${f}:${st.isFile() ? st.size : 'dir'}:${st.mtimeMs}`
    })
    .sort()
    .join('\n')

const before = snapshot()
const d = swap.readAccounts()
const after = snapshot()

const results = []
const check = (name, pass, extra) =>
  results.push(`${pass ? 'PASS  ' : 'FALHOU'}  ${name}${extra ? ` :: ${extra}` : ''}`)

check('cswap detectado', swap.isPresent())
check('a pasta lida e a da casa do teste', swap.backupRoot() === root, swap.backupRoot())
const sistemaReal = Object.getOwnPropertyDescriptor(process, 'platform')
const pastaEm = (sistema, xdg) => {
  Object.defineProperty(process, 'platform', { ...sistemaReal, value: sistema })
  if (xdg != null) process.env.XDG_DATA_HOME = xdg
  try {
    return swap.backupRoot()
  } finally {
    Object.defineProperty(process, 'platform', sistemaReal)
    delete process.env.XDG_DATA_HOME
  }
}
const dados = path.join(tmp, 'dados')
fs.mkdirSync(path.join(dados, 'claude-swap'), { recursive: true })
const legada = path.join(tmp, '.claude-swap-backup')
const doLinux = path.join(tmp, '.local', 'share', 'claude-swap')
const guarda = (dir) => {
  fs.mkdirSync(dir, { recursive: true })
  fs.writeFileSync(path.join(dir, 'sequence.json'), JSON.stringify({ accounts: {} }))
}
const semSequencia = (fn) => {
  const p = path.join(root, 'sequence.json')
  const texto = fs.readFileSync(p)
  fs.rmSync(p)
  try {
    return fn()
  } finally {
    fs.writeFileSync(p, texto)
  }
}
check('Windows ignora o XDG_DATA_HOME, igual o cswap', pastaEm('win32', dados) === legada, pastaEm('win32', dados))
check('macOS tambem', pastaEm('darwin', dados) === legada, pastaEm('darwin', dados))
semSequencia(() => {
  check('Linux sem XDG_DATA_HOME usa ~/.local/share/claude-swap', pastaEm('linux') === doLinux, pastaEm('linux'))
  check('Linux com XDG_DATA_HOME usa a pasta dele', pastaEm('linux', dados) === path.join(dados, 'claude-swap'), pastaEm('linux', dados))
  const nova = path.join(tmp, 'ainda-nao-existe')
  check('mesmo que ela ainda nao exista', pastaEm('linux', nova) === path.join(nova, 'claude-swap'), pastaEm('linux', nova))
  check('XDG_DATA_HOME vazio nao conta', pastaEm('linux', '') === doLinux, pastaEm('linux', ''))
  check('XDG_DATA_HOME relativo nao conta', pastaEm('linux', 'dados') === doLinux, pastaEm('linux', 'dados'))
  check('o til do XDG_DATA_HOME vira a pasta do usuario', pastaEm('linux', '~/dados') === path.join(dados, 'claude-swap'), pastaEm('linux', '~/dados'))
  guarda(legada)
  check('Linux com contas so na pasta antiga le de la, ate o cswap mudar elas de lugar', pastaEm('linux') === legada, pastaEm('linux'))
  guarda(doLinux)
  check('com contas nas duas, vale a nova', pastaEm('linux') === doLinux, pastaEm('linux'))
  for (const dir of [legada, doLinux]) if (dir !== root) fs.rmSync(dir, { recursive: true, force: true })
})
const achaEm = (dir) => {
  const programa = path.join(dir, process.platform === 'win32' ? 'cswap.exe' : 'cswap')
  const antes = swap.instalado()
  fs.mkdirSync(dir, { recursive: true })
  fs.writeFileSync(programa, '')
  const depois = swap.instalado()
  fs.rmSync(programa)
  return !antes && depois && !swap.instalado()
}
check('programa numa pasta do PATH', achaEm(bin))
check('programa posto pelo pip no Windows, mesmo fora do PATH', achaEm(path.join(process.env.APPDATA, 'Python', 'Python313', 'Scripts')))
check('programa em ~/.local/bin, que so entra no PATH no proximo login', achaEm(path.join(tmp, '.local', 'bin')))
check('programa posto pelo pip no macOS', achaEm(path.join(tmp, 'Library', 'Python', '3.13', 'bin')))
const seqInteira = fs.readFileSync(path.join(root, 'sequence.json'))
fs.writeFileSync(path.join(root, 'sequence.json'), String(seqInteira).slice(0, 40))
check('sequence.json pego no meio da escrita: vale a ultima leitura boa', swap.readAccounts().accounts.length === 3 && swap.temContas())
fs.rmSync(path.join(root, 'sequence.json'))
check('sequence.json apagado: lista vazia', swap.readAccounts().accounts.length === 0 && !swap.temContas())
fs.writeFileSync(path.join(root, 'sequence.json'), seqInteira)
check('3 contas lidas (inclui a fora da rotacao)', d && d.accounts.length === 3)
check('ordem segue a rotacao do cswap (2, 1, depois o resto)', d.accounts.map((a) => a.number).join(',') === '2,1,3')
check('conta ativa e a do sequence', d.activeNumber === 2 && d.accounts[0].active && !d.accounts[1].active)
check('conta fora da rotacao marcada como disabled', d.accounts[2].disabled === true && d.accounts[0].disabled === false)
check('percentuais lidos do cache', d.accounts[1].five.pct === 8 && d.accounts[1].seven.pct === 42)
check('reset convertido para milissegundos', d.accounts[1].five.resetMs > 0 && d.accounts[1].five.resetMs <= 3600000)
check('modelo com escopo proprio preservado', d.accounts[1].scoped[0].name === 'Fable' && d.accounts[1].scoped[0].pct === 17)
check('conta ativa sem lastGood nao inventa numero', d.accounts[0].five === null && d.accounts[0].seven === null)
check('conta sem entrada no cache fica sem idade', d.accounts[2].ageMs === null)
check('idade calculada a partir de fetchedAt', d.accounts[1].ageMs >= 120000 && d.accounts[1].ageMs < 130000)
check(
  'nextPollMs e quando o cswap volta a consultar: o menor entre as contas, esperando a leitura fresca envelhecer',
  Math.round(d.nextPollMs / 1000) === now + 150,
  `${Math.round(d.nextPollMs / 1000) - now}`,
)
check('nada dentro do cswap foi escrito', before === after)

check('conta saudavel aparece com token vivo', d.accounts[1].saude === 'ok', d.accounts[1].saudeTexto)
check('conta sem leitura nenhuma nao finge estar bem', d.accounts[2].saude === 'sem-dado')

// status de cada conta, do mesmo cache que o painel do cswap le
const caminhoCache = path.join(root, 'cache', 'usage.json')
const base = JSON.parse(fs.readFileSync(caminhoCache, 'utf8'))
const comCache = (extra) => {
  const c = JSON.parse(JSON.stringify(base))
  Object.assign(c.accounts['1'], extra)
  fs.writeFileSync(caminhoCache, JSON.stringify(c))
  return swap.readAccounts().accounts.find((a) => a.number === 1)
}
check('token que parou de responder vira token morto', comCache({ authDeadStrikes: 2 }).saude === 'morto')
check(
  'conta de castigo mostra quanto falta',
  (() => {
    const a = comCache({ backoffUntil: now + 600 })
    return a.saude === 'espera' && /min$/.test(a.saudeTexto)
  })(),
)
check('erro na ultima leitura aparece', comCache({ lastError: 'HTTP 401' }).saude === 'erro')
check('falhas seguidas contam como erro', comCache({ consecutiveFailures: 3 }).saude === 'erro')
check('leitura velha nao se passa por atual', comCache({ fetchedAt: now - 3 * 3600 }).saude === 'velho')
check('token morto tem prioridade sobre o resto', comCache({ authDeadStrikes: 1, lastError: 'x' }).saude === 'morto')
fs.writeFileSync(caminhoCache, JSON.stringify(base))

const portao = (mudancas) => {
  const c = JSON.parse(JSON.stringify(base))
  for (const [n, extra] of Object.entries(mudancas)) c.accounts[n] = { ...(c.accounts[n] || {}), ...extra }
  fs.writeFileSync(caminhoCache, JSON.stringify(c))
  const ms = swap.readAccounts().nextPollMs
  return ms == null ? null : Math.round(ms / 1000) - now
}
const velha = { nextPollAt: now - 3000000, fetchedAt: now - 3000000 }
check('conta morta nao segura o portao do refresh aberto', portao({ 1: { ...velha, authDeadStrikes: 1 } }) === 150)
check('conta fora da rotacao nao conta (o cswap nao consulta)', portao({ 3: velha }) === 150)
check('conta de castigo so conta quando o castigo acaba', portao({ 1: { nextPollAt: now - 100, fetchedAt: now - 1000, backoffUntil: now + 1000 }, 2: { nextPollAt: now + 5000 } }) === 1000)
check('leitura reservada por outro coletor (cswap auto) tambem espera', portao({ 1: { nextPollAt: now - 100, fetchedAt: now - 1000, claimUntil: now + 700 }, 2: { nextPollAt: now + 5000 } }) === 700)
check('conta vencida e com leitura velha abre o portao', portao({ 1: { nextPollAt: now - 100, fetchedAt: now - 1000 } }) === -100)
check('todas as contas mortas: portao fechado', portao({ 1: { ...velha, authDeadStrikes: 1 }, 2: { ...velha, authDeadStrikes: 1 } }) === null)
fs.rmSync(caminhoCache)
check('sem cache nenhum o portao abre, pra existir a primeira leitura', swap.readAccounts().nextPollMs === 0)
fs.writeFileSync(caminhoCache, JSON.stringify(base))
const arquivoSeq = path.join(root, 'sequence.json')
const seqAntes = fs.readFileSync(arquivoSeq, 'utf8')
const seqComChave = JSON.parse(seqAntes)
seqComChave.accounts['1'].kind = 'api_key'
fs.writeFileSync(arquivoSeq, JSON.stringify(seqComChave))
check('conta por chave de API, sem uso pra ler, nao deixa o portao sempre aberto', portao({ 1: { nextPollAt: null, fetchedAt: null } }) > 0)
fs.writeFileSync(arquivoSeq, seqAntes)
fs.writeFileSync(caminhoCache, JSON.stringify(base))

const legacyCache = JSON.parse(fs.readFileSync(path.join(root, 'cache', 'usage.json'), 'utf8'))
legacyCache.schemaVersion = 1
fs.writeFileSync(path.join(root, 'cache', 'usage.json'), JSON.stringify(legacyCache))
const legacy = swap.readAccounts()
check(
  'cache de schema desconhecido e ignorado sem quebrar a lista',
  legacy.accounts.length === 3 && legacy.accounts.every((a) => a.five === null),
)
fs.writeFileSync(caminhoCache, JSON.stringify(base))

const caminhoSeq = path.join(root, 'sequence.json')
const seqBase = fs.readFileSync(caminhoSeq, 'utf8')
const seqDesligada = JSON.parse(seqBase)
seqDesligada.accounts['1'].disabled = true
fs.writeFileSync(caminhoSeq, JSON.stringify(seqDesligada))
const desligada = swap.readAccounts().accounts.find((a) => a.number === 1)
check('conta desativada pelo `cswap disable` (flag, continua no sequence) sai como disabled', desligada.disabled === true)
check('conta desativada continua no sequence e o cswap consulta: conta no portao', portao({ 1: velha }) < 0, `${portao({ 1: velha })}`)
fs.writeFileSync(caminhoCache, JSON.stringify(base))
fs.writeFileSync(caminhoSeq, seqBase)
check('sem a flag volta a contar como na rotacao', swap.readAccounts().accounts.find((a) => a.number === 1).disabled === false)

const TOKEN_FALSO = 'token-falso-que-nao-pode-vazar'
const credDir = path.join(root, 'credentials')
fs.mkdirSync(credDir, { recursive: true })
const cofre1 = path.join(credDir, '.creds-1-um@exemplo.com.enc')
let carimboCofre = Date.now()
const gravaCofre = (conteudo) => {
  const texto = typeof conteudo === 'string' ? conteudo : JSON.stringify(conteudo)
  fs.writeFileSync(cofre1, Buffer.from(texto, 'utf8').toString('base64'))
  carimboCofre += 5000
  const t = new Date(carimboCofre)
  fs.utimesSync(cofre1, t, t)
  return swap.readAccounts().accounts.find((a) => a.number === 1)
}
const oauth = (o) => ({ claudeAiOauth: { scopes: ['user:inference'], subscriptionType: 'max', ...o }, organizationUuid: 'x' })

check('cofre com os dois tokens nao muda a saude', gravaCofre(oauth({ accessToken: TOKEN_FALSO, refreshToken: TOKEN_FALSO })).saude === 'ok')
const semCred = gravaCofre(oauth({ accessToken: '', refreshToken: '' }))
check('cofre com os tokens apagados vira "sem credencial"', semCred.saude === 'sem-cred', semCred.saudeTexto)
check('e o texto manda refazer o login', /login/.test(semCred.saudeTexto || ''))
check('cofre sem campo de token nenhum tambem e sem credencial', gravaCofre(oauth({})).saude === 'sem-cred')
check('setup-token (so accessToken) nao e alarme falso', gravaCofre(oauth({ accessToken: TOKEN_FALSO })).saude === 'ok')
check('API key crua no cofre nao e alarme falso', gravaCofre('chave-de-api-crua-de-teste').saude === 'ok')
check('cofre corrompido nao e alarme falso', gravaCofre('{nao e json').saude === 'ok')
check(
  'sem credencial tem prioridade ate sobre token morto',
  (() => {
    gravaCofre(oauth({ accessToken: '', refreshToken: '' }))
    return comCache({ authDeadStrikes: 3, lastError: 'x' }).saude === 'sem-cred'
  })(),
)
check('conta sem credencial (o cswap nao consulta) nao segura o portao aberto', portao({ 1: velha }) === 150, `${portao({ 1: velha })}`)
fs.writeFileSync(caminhoCache, JSON.stringify(base))
fs.rmSync(cofre1, { force: true })
check('conta sem arquivo no cofre (keychain do mac) nao vira alarme', swap.readAccounts().accounts.find((a) => a.number === 1).saude === 'ok')

gravaCofre(oauth({ accessToken: TOKEN_FALSO, refreshToken: '', expiresAt: 1790000000000 }))
const doCofre = swap.cofreDe(1, 'um@exemplo.com')
check('cofreDe diz o que tem sem devolver o token', doCofre.lido && doCofre.temAccess && !doCofre.temRefresh && !JSON.stringify(doCofre).includes(TOKEN_FALSO))
check('cofreDe traz a expiracao pra comparar geracao', doCofre.expira === 1790000000000)
check('cofreDe sem email nao le nada', swap.cofreDe(1, '').lido === false)
const stCofre = fs.statSync(cofre1)
fs.writeFileSync(cofre1, Buffer.from(JSON.stringify(oauth({ accessToken: 'z'.repeat(TOKEN_FALSO.length - 17), refreshToken: 'w'.repeat(17), expiresAt: 1790000000001 }))).toString('base64'))
fs.utimesSync(cofre1, stCofre.atime, stCofre.mtime)
check('mesmo tamanho e mtime: o conteudo trocado e de verdade', fs.statSync(cofre1).size === stCofre.size)
check('sem semCache o cache normal continua valendo', swap.cofreDe(1, 'um@exemplo.com').temRefresh === false)
check('com semCache le o arquivo na hora, mesmo com mtime igual', swap.cofreDe(1, 'um@exemplo.com', { semCache: true }).temRefresh === true)
check('a conta leva o org do sequence pra guarda comparar', swap.readAccounts().accounts.find((a) => a.number === 2).orgUuid === null)
const antesLeitura = snapshot()
swap.readAccounts()
swap.cofreDe(1, 'um@exemplo.com')
check('ler o cofre nao escreve nada dentro do cswap', snapshot() === antesLeitura)

const casa = path.join(tmp, 'casa')
fs.mkdirSync(path.join(casa, '.claude'), { recursive: true })
const credVivo = path.join(casa, '.claude', '.credentials.json')
fs.writeFileSync(path.join(casa, '.claude.json'), JSON.stringify({ oauthAccount: { emailAddress: 'um@exemplo.com' } }))
fs.writeFileSync(credVivo, JSON.stringify(oauth({ accessToken: TOKEN_FALSO, refreshToken: TOKEN_FALSO })))
const vivo = swap.loginVivo(casa)
check('loginVivo le tokens e email do login vivo', vivo.lido && vivo.temAccess && vivo.temRefresh && vivo.email === 'um@exemplo.com')
check('loginVivo nunca devolve o token', !JSON.stringify(vivo).includes(TOKEN_FALSO))
fs.writeFileSync(path.join(casa, '.claude.json'), JSON.stringify({ oauthAccount: { emailAddress: 'um@exemplo.com', organizationUuid: 'org-um' } }))
check('loginVivo traz a organizacao', swap.loginVivo(casa).org === 'org-um')
fs.writeFileSync(cofre1, Buffer.from(JSON.stringify(oauth({ accessToken: TOKEN_FALSO, refreshToken: TOKEN_FALSO }))).toString('base64'))
check('mesmaGeracao: mesmo refresh no vivo e no cofre', swap.mesmaGeracao(1, 'um@exemplo.com', casa) === true)
fs.writeFileSync(cofre1, Buffer.from(JSON.stringify(oauth({ accessToken: TOKEN_FALSO, refreshToken: `${TOKEN_FALSO}-outro` }))).toString('base64'))
check('mesmaGeracao: refresh diferente', swap.mesmaGeracao(1, 'um@exemplo.com', casa) === false)
check('mesmaGeracao devolve so booleano', typeof swap.mesmaGeracao(1, 'um@exemplo.com', casa) === 'boolean')
fs.writeFileSync(credVivo, JSON.stringify(oauth({ accessToken: '', refreshToken: '' })))
const vivoVazio = swap.loginVivo(casa)
check('loginVivo enxerga o login apagado pelo claude', vivoVazio.lido && !vivoVazio.temAccess && !vivoVazio.temRefresh)
fs.writeFileSync(path.join(casa, '.claude', '.config.json'), JSON.stringify({ oauthAccount: { emailAddress: 'legado@exemplo.com' } }))
check('config legado em .claude/.config.json tem prioridade, igual o cswap', swap.loginVivo(casa).email === 'legado@exemplo.com')
fs.rmSync(credVivo, { force: true })
check('sem arquivo de credencial, loginVivo diz que nao leu', swap.loginVivo(casa).lido === false)

;(async () => {
  const LOOP = '"C:\\Python\\Scripts\\cswap.exe" auto --threshold 85 --strategy consume-first --interval 60'
  processosFake = { erro: null, linhas: [[111, LOOP]] }
  const a1 = await swap.detectAuto(0)
  check('auto rodando e detectado', a1.running === true && a1.pid === 111 && a1.threshold === 85 && a1.incerto === false)
  processosFake = { erro: Object.assign(new Error('tempo esgotado'), { killed: true }), linhas: [] }
  const a2 = await swap.detectAuto(0)
  check('lista de processos que falha fica incerta, nao vira "auto parado"', a2.incerto === true && a2.running === true, JSON.stringify(a2))
  const mortos = []
  const killReal = process.kill
  process.kill = (pid, sinal) => {
    if (sinal === 0) return killReal.call(process, pid, 0)
    mortos.push(pid)
    return true
  }
  fs.writeFileSync(path.join(tmp, 'auto.json'), JSON.stringify({ pid: 111 }))
  const parouIncerto = await swap.stopAuto()
  check('parar com a lista falhando nao mata nada e avisa', parouIncerto === -1 && mortos.length === 0, `${parouIncerto} / ${mortos.join(',')}`)
  check('e nao apaga o registro do auto', fs.existsSync(path.join(tmp, 'auto.json')))
  processosFake = { erro: null, linhas: [[111, LOOP], [112, `python.exe ${LOOP}`], [113, `python.exe ${LOOP}`], [120, 'cswap.exe auto --once']] }
  const todos = await swap.detectAuto(0)
  check('detecta todos os processos do loop (lancador + python)', JSON.stringify(todos.pids) === '[111,112,113]', JSON.stringify(todos.pids))
  check('e reconhece o loop como nosso se qualquer um deles e o pid salvo', todos.mine === true)
  const parou = await swap.stopAuto()
  check('parar mata o loop inteiro, nao so o primeiro processo', [111, 112, 113].every((p) => mortos.includes(p)) && !mortos.includes(120) && parou === 3, mortos.join(','))
  process.kill = killReal
  fs.writeFileSync(path.join(tmp, 'auto.json'), JSON.stringify({ pid: process.pid }))
  check('autoSalvoVivo: pid salvo que existe', swap.autoSalvoVivo() === true)
  fs.writeFileSync(path.join(tmp, 'auto.json'), JSON.stringify({ pid: 2147483000 }))
  check('autoSalvoVivo: pid salvo que ja morreu', swap.autoSalvoVivo() === false)
  fs.rmSync(path.join(tmp, 'auto.json'), { force: true })
  check('autoSalvoVivo: sem registro', swap.autoSalvoVivo() === false)
  check('autoSalvoVivo: loop visto por ultimo ainda vivo conta', swap.autoSalvoVivo([process.pid]) === true)
  check('autoSalvoVivo: loop visto por ultimo que morreu nao conta', swap.autoSalvoVivo([2147483000]) === false)
  processosFake = { erro: null, linhas: [[222, 'cswap.exe auto --once'], [223, 'cswap.exe auto --once --dry-run']] }
  const a3 = await swap.detectAuto(0)
  check('`auto --once` nao se passa pelo loop', a3.running === false && a3.incerto === false)
  processosFake = { erro: null, linhas: [] }
  const a4 = await swap.detectAuto(0)
  check('sem processo nenhum, parado com certeza', a4.running === false && a4.incerto === false)
  processosFake = { erro: null, linhas: [[333, 'python.exe outro_script.py auto'], [334, LOOP]] }
  const a5 = await swap.detectAuto(0)
  check('processo que nao e do cswap nao conta', a5.running === true && a5.pid === 334)

  fs.rmSync(tmp, { recursive: true, force: true })

  console.log(results.join('\n'))
  const failed = results.filter((r) => r.startsWith('FALHOU')).length
  console.log(`\n${results.length - failed}/${results.length} passaram`)
  process.exit(failed ? 1 : 0)
})()
