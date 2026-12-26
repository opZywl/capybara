// Ponte com o claude-swap. Leitura vem direto dos arquivos de estado dele;
// toda ESCRITA passa obrigatoriamente pelo CLI `cswap`, um comando por vez,
// pra nunca divergir do formato nem competir pelos locks dele.
const fs = require('node:fs')
const path = require('node:path')
const os = require('node:os')
const { execFile, spawn } = require('node:child_process')

const LEGACY_DIRNAME = '.claude-swap-backup'
const CACHE_SCHEMA = 2
const LEITURA_FRESCA_S = 180

function pastaDoLinux() {
  const xdg = String(process.env.XDG_DATA_HOME || '').replace(/^~(?=[\\/]|$)/, () => os.homedir())
  return path.join(path.isAbsolute(xdg) ? xdg : path.join(os.homedir(), '.local', 'share'), 'claude-swap')
}
function backupRoot() {
  const antiga = path.join(os.homedir(), LEGACY_DIRNAME)
  if (process.platform !== 'linux') return antiga
  const nova = pastaDoLinux()
  const temEstado = (dir) => fs.existsSync(path.join(dir, 'sequence.json'))
  return !temEstado(nova) && temEstado(antiga) ? antiga : nova
}

function readJson(p) {
  try {
    return JSON.parse(fs.readFileSync(p, 'utf8'))
  } catch {
    return null
  }
}

let seqLida = null
function leSequencia() {
  const p = path.join(backupRoot(), 'sequence.json')
  try {
    seqLida = { p, seq: JSON.parse(fs.readFileSync(p, 'utf8')) }
  } catch (e) {
    if (e.code === 'ENOENT' || (seqLida && seqLida.p !== p)) seqLida = null
  }
  return seqLida && seqLida.seq
}
function contasGuardadas() {
  const seq = leSequencia()
  return seq && seq.accounts && typeof seq.accounts === 'object' ? seq.accounts : {}
}
function temContas() {
  return Object.keys(contasGuardadas()).length > 0
}
function instalado() {
  return !!(versao || achaBin())
}
function isPresent() {
  return instalado() || temContas()
}

function windowOf(o) {
  if (!o || typeof o.pct !== 'number') return null
  return {
    pct: o.pct,
    resetMs: o.resets_at ? Date.parse(o.resets_at) - Date.now() : null,
    clock: o.clock || null,
  }
}

// O plano fica na copia do config daquela conta, em texto claro. O arquivo e
// grande, entao so e relido quando muda.
const planoCache = new Map()
function rotuloPlano(oa) {
  const tier = String(oa.organizationRateLimitTier || '')
  const tipo = String(oa.organizationType || '')
  const m = /max[_-]?(\d+)x/i.exec(tier)
  if (m) return `Max ${m[1]}x`
  if (/max/i.test(tipo)) return 'Max'
  if (/pro/i.test(tipo)) return 'Pro'
  if (/team/i.test(tipo)) return 'Team'
  if (/enterprise/i.test(tipo)) return 'Enterprise'
  return null
}
function planoDe(numero, email) {
  if (!email) return null
  const p = path.join(backupRoot(), 'configs', `.claude-config-${numero}-${email}.json`)
  try {
    const st = fs.statSync(p)
    const guardado = planoCache.get(p)
    if (guardado && guardado.mtimeMs === st.mtimeMs) return guardado.plano
    const oa = (readJson(p) || {}).oauthAccount || {}
    const plano = rotuloPlano(oa)
    planoCache.set(p, { mtimeMs: st.mtimeMs, plano })
    return plano
  } catch {
    return null
  }
}

// Le so o fim do arquivo: ele cresce pra sempre e a gente so quer o recente.
function hojeIso() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
function parseLinhaLog(l) {
  const m = /^(\d{4})-(\d{2})-(\d{2}) (\d{2}:\d{2}):\d{2}[.,]\d+\s*-\s*(\w+)\s*-\s*(.*)$/.exec(l.trim())
  if (!m) return { hora: '', nivel: 'INFO', texto: l.trim().slice(0, 200), ordem: '' }
  return {
    dia: `${m[3]}/${m[2]}`,
    hora: m[4],
    nivel: m[5].toUpperCase(),
    texto: m[6].slice(0, 200),
    ordem: `${m[1]}-${m[2]}-${m[3]} ${m[4]}`,
  }
}
// A saida do daemon so traz hora, sem data, e o arquivo atravessa a virada do
// dia (o computador desliga e liga). Carimbar tudo com hoje jogava as linhas da
// madrugada anterior pro fim da lista e escondia as de agora. Aqui a data e
// reconstruida de tras pra frente a partir do dia em que o arquivo foi mexido:
// quando a hora sobe em vez de cair, virou o dia anterior.
function parseTicks(linhas, mtimeMs) {
  const dia = new Date(mtimeMs)
  dia.setHours(0, 0, 0, 0)
  const out = []
  let seguinte = null
  for (let i = linhas.length - 1; i >= 0; i--) {
    const l = linhas[i].trim()
    const m = /^(\d{2}:\d{2}):\d{2}\s+(.*)$/.exec(l)
    if (!m) {
      out.unshift({ hora: '', nivel: 'INFO', texto: l.slice(0, 200), tick: true, ordem: '' })
      continue
    }
    if (seguinte && m[1] > seguinte) dia.setDate(dia.getDate() - 1)
    seguinte = m[1]
    out.unshift({
      dia: `${String(dia.getDate()).padStart(2, '0')}/${String(dia.getMonth() + 1).padStart(2, '0')}`,
      hora: m[1],
      nivel: /erro|error|fail/i.test(m[2]) ? 'ERROR' : 'INFO',
      texto: m[2].slice(0, 200),
      tick: true,
      ordem: `${diaIso(dia)} ${m[1]}`,
    })
  }
  return out
}
function diaIso(d) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
function leFim(p, limite = 24 * 1024) {
  const st = fs.statSync(p)
  const tam = Math.min(st.size, limite)
  const fd = fs.openSync(p, 'r')
  const buf = Buffer.alloc(tam)
  fs.readSync(fd, buf, 0, tam, st.size - tam)
  fs.closeSync(fd)
  const linhas = buf.toString('utf8').split('\n')
  if (st.size > tam) linhas.shift()
  return { st, linhas: linhas.filter((l) => l.trim()) }
}
// Zera a atividade da sessao anterior. So da pra apagar de verdade quando
// ninguem esta escrevendo: com o daemon vivo o descritor dele segue apontando
// pro fim do arquivo, e truncar deixaria um buraco de bytes nulos.
function limpaAutoLog() {
  try {
    fs.rmSync(autoPidPath(), { force: true })
  } catch {}
  try {
    fs.truncateSync(autoLogPath(), 0)
    return true
  } catch {
    return false
  }
}
function readLog(maxLinhas = 80, desde = null) {
  const partes = []
  const carimbos = []
  for (const [p, parser] of [
    [path.join(backupRoot(), 'claude-swap.log'), (linhas) => linhas.map(parseLinhaLog)],
    [autoLogPath(), parseTicks],
  ]) {
    try {
      const { st, linhas } = leFim(p)
      carimbos.push(`${st.size}:${Math.round(st.mtimeMs)}`)
      partes.push(parser(linhas.slice(-maxLinhas), st.mtimeMs))
    } catch {
      carimbos.push('')
    }
  }
  // as duas fontes usam hora local; ordenar por data+hora deixa a leitura na
  // ordem em que as coisas aconteceram, mesmo atravessando a virada do dia
  const hoje = diaIso(new Date())
  // `desde` corta o que e de antes desta sessao: atividade e o que esta
  // acontecendo agora, nao o historico da semana passada
  const piso = desde
    ? `${diaIso(new Date(desde))} ${String(new Date(desde).getHours()).padStart(2, '0')}:${String(
        new Date(desde).getMinutes(),
      ).padStart(2, '0')}`
    : null
  const todas = partes
    .flat()
    .filter((l) => !piso || (l.ordem && l.ordem >= piso))
    .sort((a, b) => String(a.ordem || '').localeCompare(String(b.ordem || '')))
    .map((l) => (l.ordem && l.ordem.slice(0, 10) !== hoje ? l : { ...l, dia: null }))
  return { carimbo: carimbos.join('|'), linhas: todas.slice(-maxLinhas) }
}

// Saude da conta, do mesmo cache que o painel do cswap usa: se o token ainda
// responde, se a ultima leitura falhou, se ela esta de castigo esperando, ou se
// o dado envelheceu porque ninguem consegue mais consultar aquela conta.
const SAUDE_VELHA_MS = 45 * 60 * 1000
function saudeDe(usage, semCredencial = false) {
  if (semCredencial) return { estado: 'sem-cred', texto: 'sem credencial no cofre · faça /login e cswap add' }
  if (!usage) return { estado: 'sem-dado', texto: 'sem leitura' }
  const agora = Date.now()
  if (Number(usage.authDeadStrikes) > 0) {
    return { estado: 'morto', texto: 'token não responde' }
  }
  if (usage.backoffUntil && Number(usage.backoffUntil) * 1000 > agora) {
    const falta = Math.max(1, Math.round((Number(usage.backoffUntil) * 1000 - agora) / 60000))
    return { estado: 'espera', texto: `em espera · ${falta}min` }
  }
  if (usage.lastError) return { estado: 'erro', texto: String(usage.lastError).slice(0, 60) }
  if (Number(usage.consecutiveFailures) > 0) {
    return { estado: 'erro', texto: `${usage.consecutiveFailures} falha(s) seguidas` }
  }
  if (!usage.fetchedAt) return { estado: 'sem-dado', texto: 'sem leitura' }
  if (agora - usage.fetchedAt * 1000 > SAUDE_VELHA_MS) {
    return { estado: 'velho', texto: 'leitura antiga' }
  }
  return { estado: 'ok', texto: 'token vivo' }
}

// Junta a atividade do gerenciador com o que o widget fez, na ordem em que
// aconteceu. Antes o que saia daqui era so grudado no fim, entao uma linha das
// 11:08 aparecia depois de uma das 11:20. Empate de minuto mantem a ordem de
// chegada.
function misturaLog(linhas, feitos, maxLinhas = 80) {
  return [...linhas, ...(feitos || [])]
    .map((l, i) => ({ l, i }))
    .sort((a, b) => String(a.l.ordem || '').localeCompare(String(b.l.ordem || '')) || a.i - b.i)
    .map((x) => x.l)
    .slice(-maxLinhas)
}

function tokensDe(blob) {
  const o = blob && typeof blob === 'object' ? blob.claudeAiOauth : null
  if (!o || typeof o !== 'object') return { lido: false, temAccess: false, temRefresh: false, expira: null }
  return {
    lido: true,
    temAccess: !!o.accessToken,
    temRefresh: !!o.refreshToken,
    expira: typeof o.expiresAt === 'number' ? o.expiresAt : null,
  }
}

function caminhoCofre(numero, email) {
  return path.join(backupRoot(), 'credentials', `.creds-${numero}-${email}.enc`)
}
function blobDoCofre(texto) {
  try {
    return JSON.parse(Buffer.from(String(texto).trim(), 'base64').toString('utf8'))
  } catch {
    return null
  }
}

const cofreCache = new Map()
function cofreDe(numero, email, { semCache = false } = {}) {
  if (!email) return tokensDe(null)
  const p = caminhoCofre(numero, email)
  let st
  try {
    st = fs.statSync(p)
  } catch {
    return tokensDe(null)
  }
  const guardado = cofreCache.get(p)
  if (!semCache && guardado && guardado.mtimeMs === st.mtimeMs && guardado.size === st.size) return guardado.tokens
  let texto
  try {
    texto = fs.readFileSync(p, 'utf8')
  } catch {
    return tokensDe(null)
  }
  const tokens = tokensDe(blobDoCofre(texto))
  cofreCache.set(p, { mtimeMs: st.mtimeMs, size: st.size, tokens })
  return tokens
}

function configDoClaude(pasta, base) {
  const antigo = path.join(pasta, '.config.json')
  try {
    const st = fs.statSync(antigo)
    if (st.isFile() && st.size) return antigo
  } catch {}
  return path.join(base, '.claude.json')
}
function configVivo(home) {
  return readJson(configDoClaude(path.join(home, '.claude'), home))
}
function credencialViva(home) {
  return readJson(path.join(home, '.claude', '.credentials.json'))
}

function loginVivo(home = os.homedir()) {
  const oa = ((configVivo(home) || {}).oauthAccount) || {}
  return {
    ...tokensDe(credencialViva(home)),
    email: oa.emailAddress ? String(oa.emailAddress) : null,
    org: oa.organizationUuid ? String(oa.organizationUuid) : null,
  }
}

function mesmaGeracao(numero, email, home = os.homedir()) {
  if (!email) return false
  const refreshDe = (b) =>
    b && b.claudeAiOauth && typeof b.claudeAiOauth.refreshToken === 'string' ? b.claudeAiOauth.refreshToken : ''
  let cofre = null
  try {
    cofre = blobDoCofre(fs.readFileSync(caminhoCofre(numero, email), 'utf8'))
  } catch {}
  const vivo = refreshDe(credencialViva(home))
  return !!vivo && vivo === refreshDe(cofre)
}

function perfilDoClaude() {
  const base = process.env.CLAUDE_CONFIG_DIR || os.homedir()
  const pasta = process.env.CLAUDE_CONFIG_DIR || path.join(base, '.claude')
  return { config: configDoClaude(pasta, base), credencial: path.join(pasta, '.credentials.json') }
}
let loginLido = { config: null, carimbo: null, quem: null }
function quemEstaLogado() {
  const { config } = perfilDoClaude()
  const carimbo = carimboDe(config)
  if (loginLido.config !== config) loginLido = { config, carimbo: null, quem: null }
  if (loginLido.carimbo === carimbo) return loginLido.quem
  const dados = carimbo === 'ausente' ? {} : readJson(config)
  if (dados) {
    const oa = dados.oauthAccount || {}
    loginLido = { config, carimbo, quem: { email: oa.emailAddress || null, org: oa.organizationUuid || '', chave: !!dados.primaryApiKey } }
  }
  return loginLido.quem
}
function ehDeQuem(conta, quem) {
  if (!quem || !quem.email || conta.email !== quem.email) return false
  return conta.organizationUuid === undefined || (conta.organizationUuid || '') === quem.org
}

function loginDaConta(numero) {
  const conta = contasGuardadas()[String(numero)]
  const quem = quemEstaLogado()
  if (!conta || !ehDeQuem(conta, quem)) return 'outra'
  if (process.platform === 'darwin') return 'nao-sei'
  if (conta.kind === 'api_key') return quem.chave ? 'em-uso' : 'sem-login'
  const { credencial } = perfilDoClaude()
  if (carimboDe(credencial) === 'ausente') return 'sem-login'
  const vivo = tokensDe(readJson(credencial))
  if (!vivo.lido) return 'nao-sei'
  const cofre = cofreDe(numero, conta.email, { semCache: true })
  const cofreMaisNovo = cofre.temAccess && cofre.expira != null && vivo.expira != null && cofre.expira > vivo.expira
  return !vivo.temAccess || cofreMaisNovo ? 'sem-login' : 'em-uso'
}

function entryFor(seqAccount, number, usage, activeNumber, inRotation) {
  const good = (usage && usage.lastGood) || {}
  const scoped = Array.isArray(good.scoped) ? good.scoped : []
  const cofre = cofreDe(number, seqAccount.email)
  const saude = saudeDe(usage, cofre.lido && !cofre.temAccess)
  return {
    saude: saude.estado,
    saudeTexto: saude.texto,
    number,
    alias: seqAccount.alias || null,
    email: seqAccount.email || '',
    orgUuid: seqAccount.organizationUuid || null,
    plano: planoDe(number, seqAccount.email),
    org: seqAccount.organizationName || null,
    active: number === activeNumber,
    disabled: !inRotation || !!seqAccount.disabled,
    five: windowOf(good.five_hour),
    seven: windowOf(good.seven_day),
    scoped: scoped
      .filter((s) => s && typeof s.pct === 'number')
      .map((s) => ({
        name: s.name || '',
        pct: s.pct,
        resetMs: s.resets_at ? Date.parse(s.resets_at) - Date.now() : null,
      })),
    ageMs: usage && usage.fetchedAt ? Date.now() - usage.fetchedAt * 1000 : null,
    error: (usage && usage.lastError) || null,
  }
}

function readAccounts() {
  const root = backupRoot()
  const seq = { ...leSequencia(), accounts: contasGuardadas() }

  const cache = readJson(path.join(root, 'cache', 'usage.json'))
  const table = cache && cache.schemaVersion === CACHE_SCHEMA && cache.accounts ? cache.accounts : {}
  const quem = quemEstaLogado()
  const logada = quem && Object.keys(seq.accounts).find((n) => ehDeQuem(seq.accounts[n], quem))
  const activeNumber = Number(quem ? logada : seq.activeAccountNumber) || null
  const rotation = Array.isArray(seq.sequence) ? seq.sequence.map(Number) : []
  const known = Object.keys(seq.accounts)
    .map(Number)
    .filter((n) => !Number.isNaN(n))
    .sort((a, b) => a - b)
  const order = [...rotation.filter((n) => seq.accounts[String(n)]), ...known.filter((n) => !rotation.includes(n))]

  const accounts = []
  const seen = new Set()
  for (const n of order) {
    if (seen.has(n)) continue
    seen.add(n)
    accounts.push(entryFor(seq.accounts[String(n)], n, table[String(n)], activeNumber, rotation.includes(n)))
  }

  let nextPollMs = cache || !accounts.length ? null : 0
  for (const conta of accounts) {
    const u = table[String(conta.number)]
    if (!rotation.includes(conta.number) || !u || Number(u.authDeadStrikes) > 0) continue
    if (seq.accounts[String(conta.number)].kind === 'api_key') continue
    if (conta.saude === 'sem-cred' && !conta.active) continue
    const fresca = Number(u.fetchedAt) ? Number(u.fetchedAt) + LEITURA_FRESCA_S : 0
    const ms = Math.max(Number(u.nextPollAt) || 0, Number(u.backoffUntil) || 0, Number(u.claimUntil) || 0, fresca) * 1000
    if (nextPollMs == null || ms < nextPollMs) nextPollMs = ms
  }

  return { activeNumber, foraDaLista: !!(quem && quem.email && !activeNumber), accounts, nextPollMs, staleCache: !cache }
}

const nomeDoBin = () => (process.platform === 'win32' ? 'cswap.exe' : 'cswap')
function ehArquivo(p) {
  try {
    return fs.statSync(p).isFile()
  } catch {
    return false
  }
}
function pastasDoBin() {
  const emCada = (raiz, sub, comeco = '') => {
    try {
      return fs.readdirSync(raiz).filter((d) => d.startsWith(comeco)).map((d) => path.join(raiz, d, sub))
    } catch {
      return []
    }
  }
  const { APPDATA = '', LOCALAPPDATA = '', PATH = '' } = process.env
  const daLoja = emCada(path.join(LOCALAPPDATA, 'Packages'), path.join('LocalCache', 'local-packages'), 'PythonSoftwareFoundation.Python.')
  return [
    ...emCada(path.join(APPDATA, 'Python'), 'Scripts'),
    ...daLoja.flatMap((d) => emCada(d, 'Scripts')),
    ...PATH.split(path.delimiter).map((d) => d.replace(/"/g, '')),
    path.join(os.homedir(), '.local', 'bin'),
    ...emCada(path.join(os.homedir(), 'Library', 'Python'), 'bin'),
  ].filter((d) => path.isAbsolute(d))
}
let binAchado = null
function achaBin() {
  if (binAchado && ehArquivo(binAchado)) return binAchado
  binAchado = [process.env.CSWAP_BIN, ...pastasDoBin().map((d) => path.join(d, nomeDoBin()))].find((p) => p && ehArquivo(p)) || null
  return binAchado
}
function resolveBin() {
  return achaBin() || nomeDoBin()
}

// Opcional (cswapRefresh): chama `cswap list --json`, que so faz o
// proprio cswap reavaliar o cache dele no ritmo que ele mesmo definiu.
let refreshing = false
let nextRefreshAt = 0
function refresh(nextPollMs) {
  if (refreshing) return
  const now = Date.now()
  if (now < nextRefreshAt) return
  if (nextPollMs == null || now < nextPollMs) return
  refreshing = true
  nextRefreshAt = now + 60000
  run(['list', '--json'], { timeout: 25000 }).then(() => {
    refreshing = false
  })
}

const ALLOWED = new Set([
  'list',
  'status',
  'config',
  'switch',
  'add',
  'add-token',
  'remove',
  'enable',
  'disable',
  'alias',
  'move',
  'swap',
  'map',
  'unmap',
  'export',
  'import',
  'auto',
  'upgrade',
  'run',
  '--version',
])

let versao = null
let versaoPedidaA = null
async function readVersion() {
  const bin = resolveBin()
  if (versao || versaoPedidaA === bin) return versao
  versaoPedidaA = bin
  const r = await run(['--version'])
  versao = r.ok ? (r.stdout || '').trim().replace(/^cswap\s*/i, '') || null : null
  return versao
}

let queue = Promise.resolve()
function exec(args, { stdin = null, timeout = 60000, env = null } = {}) {
  return new Promise((resolve) => {
    if (!Array.isArray(args) || !args.length || !ALLOWED.has(args[0])) {
      resolve({ ok: false, code: -1, stdout: '', stderr: `comando bloqueado: ${args && args[0]}` })
      return
    }
    let child
    try {
      child = spawn(resolveBin(), args, {
        windowsHide: true,
        stdio: ['pipe', 'pipe', 'pipe'],
        env: env || process.env,
      })
    } catch (e) {
      resolve({ ok: false, code: -1, stdout: '', stderr: String((e && e.message) || e) })
      return
    }
    let out = ''
    let err = ''
    let done = false
    const finish = (r) => {
      if (done) return
      done = true
      clearTimeout(timer)
      resolve(r)
    }
    const timer = setTimeout(() => {
      try {
        child.kill()
      } catch {}
      finish({ ok: false, code: -1, stdout: out, stderr: `tempo esgotado em ${timeout}ms` })
    }, timeout)
    child.stdout.on('data', (d) => {
      if (out.length < 200000) out += d
    })
    child.stderr.on('data', (d) => {
      if (err.length < 200000) err += d
    })
    child.on('error', (e) => finish({ ok: false, code: -1, stdout: out, stderr: String((e && e.message) || e) }))
    child.on('close', (code) => finish({ ok: code === 0, code, stdout: out, stderr: err }))
    // stdin sempre fecha: se o cswap pedir algo que a UI nao previu, ele recebe
    // EOF e cancela em vez de travar o processo pra sempre.
    try {
      if (stdin != null) child.stdin.write(stdin)
      child.stdin.end()
    } catch {}
  })
}

// Serializa: dois comandos ao mesmo tempo brigariam pelos locks do cswap.
function run(args, opts) {
  const next = () => exec(args, opts)
  queue = queue.then(next, next)
  return queue
}

function motivoEmJson(texto) {
  try {
    return JSON.parse(texto).error.message
  } catch {
    return ''
  }
}
async function runJson(args) {
  const r = await run(args)
  if (!r.ok) return { ok: false, data: null, error: motivoEmJson(r.stdout) || (r.stderr || r.stdout || '').trim() }
  try {
    return { ok: true, data: JSON.parse(r.stdout), error: null }
  } catch {
    return { ok: false, data: null, error: 'saida do cswap nao e JSON valido' }
  }
}

async function leAjustes() {
  const r = await runJson(['config', 'list', '--json'])
  if (!r.ok || !r.data || !Array.isArray(r.data.settings)) return null
  const values = {}
  for (const s of r.data.settings) values[s.key] = { value: s.value, isSet: !!s.isSet }
  return { path: r.data.path || null, values }
}

let ajustes = { caminho: null, carimbo: null, valor: null, anotado: false }
let ajustesEmVoo = null
let ajustesGeracao = 0
const padroes = new Map()
function carimboDe(p) {
  try {
    const st = fs.statSync(p)
    return `${st.mtimeMs}:${st.size}:${st.ino}`
  } catch {
    return 'ausente'
  }
}
async function readSettings() {
  const caminho = ajustes.caminho || path.join(backupRoot(), 'settings.json')
  if (ajustes.valor && ajustes.carimbo != null && ajustes.carimbo === carimboDe(caminho)) return ajustes.valor
  if (!ajustesEmVoo) {
    const geracao = ajustesGeracao
    const carimbo = carimboDe(caminho)
    const voo = leAjustes().then((valor) => {
      if (valor && geracao === ajustesGeracao) {
        const real = valor.path || caminho
        ajustes = { caminho: real, carimbo: real === caminho ? carimbo : null, valor, anotado: false }
        for (const [k, s] of Object.entries(valor.values)) if (!s.isSet) padroes.set(k, s.value)
      }
      return valor
    })
    const solta = () => {
      if (ajustesEmVoo === voo) ajustesEmVoo = null
    }
    voo.then(solta, solta)
    ajustesEmVoo = voo
  }
  return ajustesEmVoo
}
function esqueceAjustes() {
  ajustesGeracao += 1
  ajustesEmVoo = null
  padroes.clear()
  ajustes = { ...ajustes, carimbo: null, valor: null, anotado: false }
}
function anotaComo(chave, entrada) {
  ajustesGeracao += 1
  ajustesEmVoo = null
  const valor = ajustes.valor
  ajustes = { ...ajustes, carimbo: null, anotado: true, valor: { ...valor, values: { ...valor.values, [chave]: entrada } } }
}
function anotaAjuste(chave, texto) {
  const atual = ajustes.valor && ajustes.valor.values[chave]
  if (!atual) return esqueceAjustes()
  const v = atual.value
  const valor = typeof v === 'boolean' ? texto === 'true' : typeof v === 'number' ? Number(texto) : String(texto)
  anotaComo(chave, { value: valor, isSet: true })
}
function voltaAoPadrao(chave) {
  if (!ajustes.valor || !ajustes.valor.values[chave] || !padroes.has(chave)) return esqueceAjustes()
  anotaComo(chave, { value: padroes.get(chave), isSet: false })
}
function ajustesConhecidos() {
  if (!ajustes.valor) return null
  if (ajustes.anotado) return ajustes.valor
  const caminho = ajustes.caminho || path.join(backupRoot(), 'settings.json')
  return ajustes.carimbo != null && ajustes.carimbo === carimboDe(caminho) ? ajustes.valor : null
}

let stateDir = path.join(os.homedir(), '.capybara')
function setStateDir(dir) {
  stateDir = dir
}
function autoPidPath() {
  return path.join(stateDir, 'auto.json')
}

function parseAutoCmd(cmd) {
  const th = /--threshold[= ]+([\d.]+)/.exec(cmd)
  const st = /--strategy[= ]+([a-z-]+)/.exec(cmd)
  return {
    threshold: th ? Number(th[1]) : null,
    strategy: st ? st[1] : null,
  }
}

function listProcesses() {
  return new Promise((resolve) => {
    const done = (out, erro) => resolve({ ok: !erro, out: out || '' })
    if (process.platform === 'win32') {
      execFile(
        'powershell',
        [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          "Get-CimInstance Win32_Process -Filter \"Name='cswap.exe' OR Name='python.exe' OR Name='pythonw.exe'\" | ForEach-Object { \"$($_.ProcessId)|$($_.CommandLine)\" }",
        ],
        { timeout: 12000, windowsHide: true, maxBuffer: 4 * 1024 * 1024 },
        (e, out) => done(out, e),
      )
      return
    }
    execFile('ps', ['-eo', 'pid=,args='], { timeout: 12000, maxBuffer: 4 * 1024 * 1024 }, (e, out) => {
      done(
        String(out || '')
          .split('\n')
          .map((l) => l.trim().replace(/^(\d+)\s+/, '$1|'))
          .join('\n'),
        e,
      )
    })
  })
}

let autoCache = {
  at: 0,
  value: { running: false, incerto: false, pid: null, pids: [], threshold: null, strategy: null, mine: false },
}
let autoEmVoo = null
let autoGeracao = 0
let filhoAuto = null

function intervaloDoAuto(args) {
  const i = args.indexOf('--interval')
  const s = i >= 0 ? Number(args[i + 1]) : NaN
  return Number.isFinite(s) && s > 0 ? s : 60
}
function autoDoWidget() {
  let salvo
  try {
    salvo = JSON.parse(fs.readFileSync(autoPidPath(), 'utf8'))
  } catch {
    return null
  }
  const pid = Number(salvo && salvo.pid)
  if (!pid || !pidVivo(pid)) return null
  if (!(Number(salvo.startedAt) >= Date.now() - os.uptime() * 1000)) return null
  const args = Array.isArray(salvo.args) ? salvo.args.map(String) : []
  if (filhoAuto && filhoAuto.pid === pid) {
    if (filhoAuto.exitCode !== null || filhoAuto.signalCode !== null) return null
  } else {
    try {
      const st = fs.statSync(autoLogPath())
      if (!st.size || Date.now() - st.mtimeMs > Math.max(150000, intervaloDoAuto(args) * 2500)) return null
    } catch {
      return null
    }
  }
  return { running: true, incerto: false, pid, pids: [pid], mine: true, ...parseAutoCmd(args.join(' ')) }
}

async function detectAuto(maxAgeMs = 8000, { completo = false } = {}) {
  if (!completo) {
    const proprio = autoDoWidget()
    if (proprio) {
      autoCache = { at: autoCache.at, value: proprio }
      return proprio
    }
  }
  if (!autoCache.value.incerto && Date.now() - autoCache.at < maxAgeMs) return autoCache.value
  if (!autoEmVoo) {
    const voo = listaAuto(autoGeracao)
    const solta = () => {
      if (autoEmVoo === voo) autoEmVoo = null
    }
    voo.then(solta, solta)
    autoEmVoo = voo
  }
  return autoEmVoo
}

async function listaAuto(geracao) {
  const guarda = (value) => {
    if (geracao === autoGeracao) autoCache = { at: Date.now(), value }
    return value
  }
  const lista = await listProcesses()
  if (!lista.ok) return guarda({ ...autoCache.value, incerto: true })
  const achados = []
  for (const line of lista.out.split('\n')) {
    const sep = line.indexOf('|')
    if (sep < 1) continue
    const pid = Number(line.slice(0, sep).trim())
    const cmd = line.slice(sep + 1)
    if (!pid || !/cswap/i.test(cmd)) continue
    if (!/(^|[\s"])auto([\s"]|$)/.test(cmd)) continue
    if (/(^|[\s"])--once([\s"]|$)/.test(cmd)) continue
    achados.push({ pid, cmd })
  }
  const found = achados[0] || null
  let mine = false
  try {
    const saved = JSON.parse(fs.readFileSync(autoPidPath(), 'utf8'))
    mine = achados.some((a) => a.pid === Number(saved.pid))
  } catch {}
  const value = found
    ? { running: true, incerto: false, pid: found.pid, pids: achados.map((a) => a.pid), mine, ...parseAutoCmd(found.cmd) }
    : { running: false, incerto: false, pid: null, pids: [], threshold: null, strategy: null, mine: false }
  return guarda(value)
}

function pidVivo(pid) {
  if (!pid) return false
  try {
    process.kill(pid, 0)
    return true
  } catch (e) {
    return !!(e && e.code === 'EPERM')
  }
}
function autoSalvoVivo(extras = []) {
  let salvo = null
  try {
    salvo = Number(JSON.parse(fs.readFileSync(autoPidPath(), 'utf8')).pid)
  } catch {}
  return [salvo, ...(Array.isArray(extras) ? extras : [])].some((p) => pidVivo(Number(p)))
}

function temSaidaAoVivo() {
  try {
    return fs.statSync(autoLogPath()).size > 0
  } catch {
    return false
  }
}

function invalidateAuto() {
  autoGeracao += 1
  autoEmVoo = null
  autoCache = { at: 0, value: autoCache.value }
}

// O arquivo de log do gerenciador so registra evento (troca, erro). A linha
// de cada ciclo — "Account-1: 56% used (switch at 85%)" — sai no stdout, que
// e o que se ve rodando no terminal. Entao a saida e guardada num arquivo
// nosso e lida junto, senao a atividade fica parada entre uma troca e outra.
function autoLogPath() {
  return path.join(stateDir, 'auto.log')
}
function abreAutoLog() {
  try {
    fs.mkdirSync(stateDir, { recursive: true })
    try {
      if (fs.statSync(autoLogPath()).size > 512 * 1024) fs.truncateSync(autoLogPath(), 0)
    } catch {}
    return fs.openSync(autoLogPath(), 'a')
  } catch {
    return 'ignore'
  }
}
function startAuto({ threshold, strategy, interval } = {}) {
  const args = ['auto']
  if (threshold != null) args.push('--threshold', String(threshold))
  if (strategy) args.push('--strategy', strategy)
  // quanto menor, menos tempo entre a leitura nova chegar e a troca acontecer
  if (interval != null) args.push('--interval', String(Math.max(15, Math.round(interval))))
  const saida = abreAutoLog()
  const child = spawn(resolveBin(), args, {
    detached: true,
    stdio: ['ignore', saida, saida],
    windowsHide: true,
  })
  if (typeof saida === 'number') fs.closeSync(saida)
  child.on('error', () => {})
  if (!child.pid) return { pid: null, args }
  child.unref()
  filhoAuto = child
  try {
    fs.mkdirSync(stateDir, { recursive: true })
    fs.writeFileSync(autoPidPath(), JSON.stringify({ pid: child.pid, args, startedAt: Date.now() }, null, 2))
  } catch {}
  invalidateAuto()
  return { pid: child.pid, args }
}

async function stopAuto() {
  const cur = await detectAuto(0, { completo: true })
  if (cur.incerto) return -1
  const pids = new Set(cur.running ? cur.pids : [])
  try {
    const saved = Number(JSON.parse(fs.readFileSync(autoPidPath(), 'utf8')).pid)
    if (saved && filhoAuto && filhoAuto.pid === saved && filhoAuto.exitCode === null && filhoAuto.signalCode === null) pids.add(saved)
  } catch {}
  let killed = 0
  for (const pid of pids) {
    try {
      process.kill(pid)
      killed++
    } catch (e) {
      if (e && e.code === 'ESRCH') killed++
    }
  }
  try {
    fs.unlinkSync(autoPidPath())
  } catch {}
  invalidateAuto()
  if (killed === pids.size) {
    autoCache = { at: Date.now(), value: { running: false, incerto: false, pid: null, pids: [], threshold: null, strategy: null, mine: false } }
  }
  return killed
}

function readMappings() {
  const m = readJson(path.join(backupRoot(), 'mappings.json'))
  if (!m) return []
  const src = m.mappings && typeof m.mappings === 'object' ? m.mappings : m
  return Object.entries(src)
    .filter(([, v]) => v && typeof v === 'object')
    .map(([dir, v]) => ({ dir, email: v.email || '', orgUuid: v.orgUuid || v.org_uuid || null }))
}

module.exports = {
  instalado,
  temContas,
  isPresent,
  readAccounts,
  refresh,
  backupRoot,
  run,
  runJson,
  readSettings,
  esqueceAjustes,
  anotaAjuste,
  voltaAoPadrao,
  ajustesConhecidos,
  readVersion,
  readMappings,
  cofreDe,
  loginVivo,
  loginDaConta,
  mesmaGeracao,
  autoSalvoVivo,
  readLog,
  misturaLog,
  limpaAutoLog,
  detectAuto,
  temSaidaAoVivo,
  invalidateAuto,
  startAuto,
  stopAuto,
  setStateDir,
}
