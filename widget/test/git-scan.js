const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const crypto = require('node:crypto')
const cp = require('node:child_process')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-scan-'))
const raiz = path.join(tmp, 'raiz')
const projetos = path.join(tmp, 'projetos')
const apoio = path.join(tmp, 'apoio')
for (const d of [raiz, projetos, apoio]) fs.mkdirSync(d, { recursive: true })
fs.writeFileSync(path.join(raiz, 'sync.ps1'), '')
fs.writeFileSync(path.join(raiz, 'sources.json'), JSON.stringify({ scan_roots: [projetos] }))
fs.writeFileSync(
  path.join(tmp, 'gitconfig'),
  '[user]\n\tname = Teste\n\temail = teste@exemplo.com\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n',
)
process.env.CAPYBARA_REPO = raiz
process.env.GIT_CONFIG_GLOBAL = path.join(tmp, 'gitconfig')
process.env.GIT_CONFIG_NOSYSTEM = '1'
delete process.env.GIT_OPTIONAL_LOCKS

const chamadas = []
let ativos = 0
let pico = 0
const execFileReal = cp.execFile
cp.execFile = (bin, args, opts, cb) => {
  const i = args.indexOf('-C')
  chamadas.push({ dir: i >= 0 ? args[i + 1] : null, args })
  ativos++
  pico = Math.max(pico, ativos)
  return execFileReal(bin, args, opts, (...r) => {
    ativos--
    cb(...r)
  })
}

const g = (dir, ...args) =>
  cp.execFileSync('git', ['-C', dir, ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim()
const escreve = (dir, rel, txt) => {
  const p = path.join(dir, rel)
  fs.mkdirSync(path.dirname(p), { recursive: true })
  fs.writeFileSync(p, txt)
}
const commita = (dir, arquivos, msg) => {
  for (const [rel, txt] of Object.entries(arquivos)) escreve(dir, rel, txt)
  g(dir, 'add', '-A')
  g(dir, 'commit', '-q', '-m', msg)
}
const publica = (origem, arquivos, msg) => {
  commita(origem, arquivos, msg)
  g(origem, 'push', '-q', 'origin', 'HEAD')
}
const init = (dir) => cp.execFileSync('git', ['init', '-q', '-b', 'main', dir], { stdio: 'ignore' })
function clone(nome, destino = projetos) {
  const remoto = path.join(apoio, `${nome}.git`)
  const origem = path.join(apoio, `${nome}-origem`)
  const dir = path.join(destino, nome)
  cp.execFileSync('git', ['init', '-q', '--bare', '-b', 'main', remoto], { stdio: 'ignore' })
  cp.execFileSync('git', ['clone', '-q', remoto, origem], { stdio: 'ignore' })
  publica(origem, { 'leia.txt': 'inicio\n' }, 'inicio')
  cp.execFileSync('git', ['clone', '-q', remoto, dir], { stdio: 'ignore' })
  return { origem, dir }
}

const limpo = { mudancas: 0, atras: 0, frente: 0, upstream: 'origin/main', erro: null }
const semRemoto = { mudancas: 0, atras: 0, frente: 0, upstream: null, erro: 'sem remoto' }
const esperado = {}

clone('em-dia')
esperado['em-dia'] = { ramo: 'main', ...limpo }

{
  const { origem, dir } = clone('atras')
  publica(origem, { 'a.txt': '1\n' }, 'a')
  publica(origem, { 'b.txt': '2\n' }, 'b')
  g(dir, 'fetch', '-q')
  esperado.atras = { ramo: 'main', ...limpo, atras: 2 }
}
{
  const { dir } = clone('frente')
  commita(dir, { 'local.txt': 'x\n' }, 'local')
  esperado.frente = { ramo: 'main', ...limpo, frente: 1 }
}
{
  const { origem, dir } = clone('divergente')
  publica(origem, { 'a.txt': '1\n' }, 'a')
  publica(origem, { 'b.txt': '2\n' }, 'b')
  g(dir, 'fetch', '-q')
  commita(dir, { 'local.txt': 'x\n' }, 'local')
  esperado.divergente = { ramo: 'main', ...limpo, atras: 2, frente: 1 }
}
{
  const { origem, dir } = clone('sujo')
  publica(origem, { 'a.txt': 'a\n', 'apagar.txt': 'x\n' }, 'mais')
  g(dir, 'pull', '-q')
  escreve(dir, 'leia.txt', 'mudou\n')
  fs.rmSync(path.join(dir, 'apagar.txt'))
  g(dir, 'mv', 'a.txt', 'b.txt')
  escreve(dir, 'staged.txt', 's\n')
  g(dir, 'add', 'staged.txt')
  escreve(dir, 'novo.txt', 'n\n')
  escreve(dir, 'pasta/um.txt', '1\n')
  escreve(dir, 'pasta/dois.txt', '2\n')
  escreve(dir, 'ação.txt', 'c\n')
  esperado.sujo = { ramo: 'main', ...limpo, mudancas: 7 }
}
{
  const dir = path.join(projetos, 'local')
  init(dir)
  commita(dir, { 'x.txt': 'x\n' }, 'x')
  esperado.local = { ramo: 'main', ...semRemoto }
}
{
  const { dir } = clone('ramo-publicado')
  g(dir, 'checkout', '-q', '-b', 'feature')
  commita(dir, { 'f.txt': 'f\n' }, 'f')
  g(dir, 'push', '-q', 'origin', 'feature')
  commita(dir, { 'g.txt': 'g\n' }, 'g')
  esperado['ramo-publicado'] = { ramo: 'feature', ...limpo, upstream: 'origin/feature', frente: 1 }
}
{
  const { dir } = clone('ramo-local')
  g(dir, 'checkout', '-q', '-b', 'solta')
  esperado['ramo-local'] = { ramo: 'solta', ...semRemoto }
}
{
  const { dir } = clone('upstream-sumiu')
  g(dir, 'checkout', '-q', '-b', 'tmp')
  commita(dir, { 't.txt': 't\n' }, 't')
  g(dir, 'push', '-q', '-u', 'origin', 'tmp')
  g(dir, 'push', '-q', 'origin', '--delete', 'tmp')
  esperado['upstream-sumiu'] = { ramo: 'tmp', ...semRemoto }
}
{
  const dir = path.join(projetos, 'vazio')
  init(dir)
  escreve(dir, 'solto.txt', 's\n')
  esperado.vazio = { ramo: '?', ...semRemoto, mudancas: 1 }
}
{
  const remoto = path.join(apoio, 'vazio-clonado.git')
  cp.execFileSync('git', ['init', '-q', '--bare', '-b', 'main', remoto], { stdio: 'ignore' })
  cp.execFileSync('git', ['clone', '-q', remoto, path.join(projetos, 'vazio-clonado')], { stdio: 'ignore' })
  esperado['vazio-clonado'] = { ramo: '?', ...semRemoto }
}
{
  const { dir } = clone('solta')
  g(dir, 'checkout', '-q', '--detach')
  escreve(dir, 'leia.txt', 'mexi\n')
  esperado.solta = { ramo: 'HEAD', ...semRemoto, mudancas: 1, erro: 'HEAD solta' }
}
{
  const { origem, dir } = clone('rebase')
  publica(origem, { 'leia.txt': 'remoto\n' }, 'remoto')
  commita(dir, { 'leia.txt': 'local\n' }, 'local')
  g(dir, 'fetch', '-q')
  try {
    g(dir, 'rebase', 'origin/main')
  } catch {}
  esperado.rebase = { ramo: 'HEAD', ...semRemoto, mudancas: 1, erro: 'rebase em andamento' }
}
{
  const { origem, dir } = clone('ab-desligado')
  publica(origem, { 'a.txt': '1\n' }, 'a')
  g(dir, 'fetch', '-q')
  g(dir, 'config', 'status.aheadBehind', 'false')
  esperado['ab-desligado'] = { ramo: 'main', ...limpo, atras: 1 }
}
{
  const dir = path.join(projetos, 'upstream-local')
  init(dir)
  commita(dir, { 'x.txt': 'x\n' }, 'x')
  g(dir, 'checkout', '-q', '-b', 'dev')
  g(dir, 'branch', '-q', '--set-upstream-to=main')
  commita(dir, { 'y.txt': 'y\n' }, 'y')
  esperado['upstream-local'] = { ramo: 'dev', ...limpo, upstream: 'main', frente: 1 }
}
{
  const { dir: base } = clone('wt-base', apoio)
  g(base, 'worktree', 'add', '-q', '-b', 'wt-ramo', path.join(projetos, 'wt'), 'origin/main')
  esperado.wt = { ramo: 'wt-ramo', ...limpo }
}
{
  const dir = path.join(projetos, 'muitas-mudancas')
  init(dir)
  const blob = cp.execFileSync('git', ['-C', dir, 'hash-object', '-w', '--stdin'], { input: 'x\n', encoding: 'utf8' }).trim()
  const pasta = 'abcdefghij/'.repeat(8)
  const linhas = Array.from({ length: 42000 }, (_, i) => `100644 ${blob}\t${pasta}arquivo-${String(i).padStart(6, '0')}.txt\n`)
  cp.execFileSync('git', ['-C', dir, 'update-index', '--index-info'], { input: linhas.join('') })
  g(dir, 'update-ref', 'HEAD', g(dir, 'commit-tree', g(dir, 'write-tree'), '-m', 'muitos'))
  esperado['muitas-mudancas'] = { ramo: 'main', ...semRemoto, mudancas: 42000 }
}
{
  const { dir } = clone('index-velho')
  const antes = new Date(Date.now() - 3600 * 1000)
  fs.utimesSync(path.join(dir, 'leia.txt'), antes, antes)
  esperado['index-velho'] = { ramo: 'main', ...limpo }
}

const hashIndex = (dir) => {
  try {
    return crypto.createHash('sha256').update(fs.readFileSync(path.join(dir, '.git', 'index'))).digest('hex')
  } catch {
    return null
  }
}
const visivel = (r) => ({ ramo: r.ramo, mudancas: r.mudancas, atras: r.atras, frente: r.frente, upstream: r.upstream, erro: r.erro })
const maxProcessos = { local: 2, 'ramo-local': 2, vazio: 2, 'muitas-mudancas': 2, 'ramo-publicado': 3, 'upstream-sumiu': 3, 'vazio-clonado': 3 }

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

;(async () => {
  const git = require('../git')
  const nomes = fs.readdirSync(projetos)
  const indices = Object.fromEntries(nomes.map((n) => [n, hashIndex(path.join(projetos, n))]))
  const AGORA = Date.now()
  Date.now = () => AGORA

  chamadas.length = 0
  pico = 0
  const novo = await git.scan()
  const chamadasNovo = chamadas.length

  check('a varredura acha todos os projetos', novo.length === nomes.length, `${novo.length} de ${nomes.length}`)
  for (const r of novo) {
    const e = esperado[r.nome]
    check(`${r.nome}: o painel mostra o esperado`, !!e && JSON.stringify(visivel(r)) === JSON.stringify(e), JSON.stringify(visivel(r)))
    const fh = path.join(r.dir, '.git', 'FETCH_HEAD')
    const fetchMs = fs.existsSync(fh) ? AGORA - fs.statSync(fh).mtimeMs : null
    check(`${r.nome}: fetchMs sai do FETCH_HEAD`, r.fetchMs === fetchMs, `${r.fetchMs}`)
    check(
      `${r.nome}: mesmos campos, na mesma ordem`,
      Object.keys(r).join() === 'nome,dir,ramo,mudancas,atras,frente,upstream,erro,fetchMs,semResposta',
      Object.keys(r).join(),
    )
    const max = maxProcessos[r.nome] || 1
    const n = chamadas.filter((c) => c.dir === r.dir).length
    check(`${r.nome}: no maximo ${max} processo(s) git`, n <= max, `${n}`)
  }
  check('no maximo 3 processos git ao mesmo tempo', pico <= 3, `pico de ${pico}`)
  const regravados = nomes.filter((n) => hashIndex(path.join(projetos, n)) !== indices[n])
  check('a varredura nao regrava o .git/index de nenhum projeto', !regravados.length, regravados.join(', '))

  const umDeles = path.join(projetos, nomes[0])
  const lista = (cfg) => {
    fs.writeFileSync(path.join(raiz, 'sources.json'), JSON.stringify({ scan_roots: [projetos], memory_repo: umDeles, ...cfg }))
    return git.listRepos().map((r) => r.dir)
  }
  check('com o envio ligado, o repo de memorias entra na lista de projetos', lista({ sync: true }).includes(umDeles))
  const semMemorias = lista({ sync: false })
  check('com o envio desligado, so ele sai da lista', !semMemorias.includes(umDeles) && semMemorias.length === nomes.length - 1, `${semMemorias.length} de ${nomes.length}`)
  fs.writeFileSync(path.join(raiz, 'sources.json'), JSON.stringify({ scan_roots: [projetos] }))

  if (process.env.GIT_JS_ANTIGO) {
    const antigo = require(path.resolve(process.env.GIT_JS_ANTIGO))
    chamadas.length = 0
    const velho = await antigo.scan()
    for (const r of novo) {
      const v = velho.find((x) => x.dir === r.dir)
      check(`paridade com a versao antiga: ${r.nome}`, JSON.stringify(v) === JSON.stringify(r), JSON.stringify(v))
    }
    console.log(`processos git por varredura: ${chamadasNovo} agora, ${chamadas.length} na versao antiga`)
  }

  const poucos = path.join(tmp, 'poucos')
  fs.mkdirSync(poucos)
  for (const n of ['em-dia', 'atras', 'local']) fs.renameSync(path.join(projetos, n), path.join(poucos, n))
  fs.writeFileSync(path.join(raiz, 'sources.json'), JSON.stringify({ scan_roots: [poucos] }))
  const servidor = path.join(apoio, 'em-dia.git')
  const semResposta = (repos) => repos.filter((r) => r.semResposta).map((r) => r.nome).join()
  fs.renameSync(servidor, `${servidor}-fora`)
  check('verificar aponta so o projeto que nao respondeu', semResposta(await git.fetchAll()) === 'em-dia')
  check('a leitura seguinte, sem rede, continua sabendo disso', semResposta(await git.scan()) === 'em-dia')
  fs.renameSync(`${servidor}-fora`, servidor)
  check('quando ele responde, a marca some', semResposta(await git.fetchAll()) === '')

  try {
    fs.rmSync(tmp, { recursive: true, force: true })
  } catch {}

  console.log(results.join('\n'))
  const falhas = results.filter((r) => r.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
