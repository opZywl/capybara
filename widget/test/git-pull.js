// Monta repositorios descartaveis numa pasta temporaria e roda o pull de
// verdade contra eles. Nenhum projeto da pessoa e tocado.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { execFileSync } = require('node:child_process')

const git = require('../git')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-git-'))
const g = (dir, ...args) =>
  execFileSync('git', ['-C', dir, ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim()

function criaDoZero(nome) {
  const remoto = path.join(tmp, `${nome}.git`)
  const origem = path.join(tmp, `${nome}-origem`)
  const clone = path.join(tmp, nome)
  execFileSync('git', ['init', '--bare', '-b', 'main', remoto], { stdio: 'ignore' })
  execFileSync('git', ['clone', '--quiet', remoto, origem], { stdio: 'ignore' })
  g(origem, 'config', 'user.email', 'teste@exemplo.com')
  g(origem, 'config', 'user.name', 'Teste')
  fs.writeFileSync(path.join(origem, 'leia.txt'), 'inicio\n')
  g(origem, 'add', '.')
  g(origem, 'commit', '-m', 'inicio')
  g(origem, 'push', '--quiet', 'origin', 'main')
  execFileSync('git', ['clone', '--quiet', remoto, clone], { stdio: 'ignore' })
  g(clone, 'config', 'user.email', 'teste@exemplo.com')
  g(clone, 'config', 'user.name', 'Teste')
  return { remoto, origem, clone }
}

// Criar do zero sao dez chamadas de git; os casos copiam um molde pronto.
let molde = null
function cria(nome) {
  if (!molde) molde = criaDoZero('molde')
  const novo = {}
  for (const [parte, dir] of Object.entries(molde)) {
    novo[parte] = path.join(tmp, path.basename(dir).replace('molde', nome))
    fs.cpSync(dir, novo[parte], { recursive: true })
    if (parte === 'remoto') continue
    const cfg = path.join(novo[parte], '.git', 'config')
    fs.writeFileSync(cfg, fs.readFileSync(cfg, 'utf8').replace('molde.git', `${nome}.git`))
  }
  return novo
}

function publica(origem, arquivos, msg) {
  for (const [rel, txt] of Object.entries(arquivos)) {
    const p = path.join(origem, rel)
    fs.mkdirSync(path.dirname(p), { recursive: true })
    fs.writeFileSync(p, txt)
  }
  g(origem, 'add', '.')
  g(origem, 'commit', '-m', msg)
  g(origem, 'push', '--quiet', 'origin', 'main')
}

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

;(async () => {
  // 1) caso simples: so puxar
  {
    const { origem, clone } = cria('simples')
    publica(origem, { 'novo.txt': 'oi\n' }, 'novo arquivo')
    const r = await git.pull(clone)
    check('projeto limpo atualiza', r.ok && /1 commit/.test(r.texto), r.texto)
    check('arquivo novo chegou no disco', fs.existsSync(path.join(clone, 'novo.txt')))
  }

  // 2) o caso que quebrava: arquivo solto com o mesmo nome do que vem chegando
  {
    const { origem, clone } = cria('solto')
    fs.writeFileSync(path.join(clone, 'package-lock.json'), 'meu conteudo local\n')
    publica(origem, { 'package-lock.json': 'conteudo do remoto\n' }, 'lock do remoto')
    const r = await git.pull(clone)
    check('arquivo solto colidindo nao trava mais o update', r.ok, r.texto)
    check(
      'o que veio do remoto ficou no lugar',
      fs.readFileSync(path.join(clone, 'package-lock.json'), 'utf8').includes('remoto'),
    )
    const abrigo = path.join(clone, '.git', 'capybara-nao-rastreados')
    const guardado = fs.existsSync(abrigo)
      ? fs
          .readdirSync(abrigo)
          .map((d) => path.join(abrigo, d, 'package-lock.json'))
          .find((p) => fs.existsSync(p))
      : null
    check('meu arquivo foi guardado, nao apagado', !!guardado)
    check(
      'o conteudo guardado e o meu mesmo',
      guardado && fs.readFileSync(guardado, 'utf8').includes('meu conteudo local'),
    )
    check('o aviso diz onde ficou', /guardados em/.test(r.texto), r.texto)
  }

  // 3) pasta solta inteira colidindo
  {
    const { origem, clone } = cria('pasta')
    fs.mkdirSync(path.join(clone, 'utils'), { recursive: true })
    fs.writeFileSync(path.join(clone, 'utils', 'meu.ts'), 'local\n')
    publica(origem, { 'utils/deles.ts': 'remoto\n' }, 'pasta utils')
    const r = await git.pull(clone)
    check('pasta solta colidindo nao trava o update', r.ok, r.texto)
    check('arquivo do remoto chegou', fs.existsSync(path.join(clone, 'utils', 'deles.ts')))
  }

  // 4) mudanca local em arquivo que tambem mudou no remoto
  {
    const { origem, clone } = cria('conflito')
    publica(origem, { 'leia.txt': 'versao do remoto\n' }, 'muda leia')
    fs.writeFileSync(path.join(clone, 'leia.txt'), 'minha versao\n')
    const r = await git.pull(clone)
    check('mudanca local conflitante e sinalizada, nao dada como sucesso mudo', r.atencao === true, r.texto)
    check('o aviso manda olhar o status e o stash', /conflito.*status.*stash/is.test(r.texto), r.texto)
    check('minhas mudancas continuam guardadas no stash', /autostash/.test(g(clone, 'stash', 'list')))
    const commits = g(clone, 'log', '--oneline').split('\n').length
    check('os commits do remoto entraram assim mesmo', commits >= 2, `${commits} commits`)
  }

  // 5) sem upstream nao inventa nada
  {
    const { clone } = cria('sem-upstream')
    g(clone, 'checkout', '--quiet', '-b', 'solta')
    const r = await git.pull(clone)
    check('branch sem remoto avisa em vez de falhar', r.ok && /sem upstream/.test(r.texto), r.texto)
  }

  // 6) ja atualizado
  {
    const { clone } = cria('em-dia')
    const r = await git.pull(clone)
    check('projeto em dia responde que ja estava atualizado', r.ok && /ja estava/.test(r.texto), r.texto)
  }

  const abrigados = (clone) => {
    const abrigo = path.join(clone, '.git', 'capybara-nao-rastreados')
    if (!fs.existsSync(abrigo)) return {}
    const achados = {}
    for (const rel of fs.readdirSync(abrigo, { recursive: true }).map(String)) {
      const p = path.join(abrigo, rel)
      if (fs.statSync(p).isFile()) achados[rel.split(path.sep).slice(1).join('/')] = fs.readFileSync(p, 'utf8')
    }
    return achados
  }

  // 7) arquivo ignorado pelo git: o pull passaria por cima sem avisar
  {
    const { origem, clone } = cria('ignorado')
    publica(origem, { '.gitignore': '.env\nsegredos/\n' }, 'ignora')
    await git.pull(clone)
    fs.writeFileSync(path.join(clone, '.env'), 'SENHA=minha\n')
    fs.mkdirSync(path.join(clone, 'segredos'))
    fs.writeFileSync(path.join(clone, 'segredos', 'chave.txt'), 'minha chave\n')
    fs.writeFileSync(path.join(origem, '.env'), 'SENHA=exemplo\n')
    fs.writeFileSync(path.join(origem, 'segredos'), 'virou arquivo\n')
    g(origem, 'add', '-f', '.env', 'segredos')
    g(origem, 'commit', '-q', '-m', 'exemplo')
    g(origem, 'push', '--quiet', 'origin', 'main')
    const r = await git.pull(clone)
    const guardados = abrigados(clone)
    check('arquivo ignorado com o mesmo nome e guardado', r.ok && guardados['.env'] === 'SENHA=minha\n', r.texto)
    check('pasta ignorada no lugar de um arquivo que chega e guardada', guardados['segredos/chave.txt'] === 'minha chave\n')
    check('o resultado conta quantos ficaram guardados', r.guardou === 2, String(r.guardou))
    check('o do servidor ficou no lugar', fs.readFileSync(path.join(clone, '.env'), 'utf8').includes('exemplo'))
  }

  // 8) a pessoa tirou o arquivo do controle de versao: o pull traria o do
  // servidor e o rebase apagaria os dois
  {
    const { origem, clone } = cria('destrackeado')
    publica(origem, { '.env': 'SENHA=exemplo\n' }, 'exemplo')
    await git.pull(clone)
    g(clone, 'rm', '-q', '--cached', '.env')
    fs.writeFileSync(path.join(clone, '.gitignore'), '.env\n')
    g(clone, 'add', '.gitignore')
    g(clone, 'commit', '-q', '-m', 'tira o .env do git')
    fs.writeFileSync(path.join(clone, '.env'), 'SENHA=minha\n')
    publica(origem, { 'novo.txt': 'oi\n' }, 'outra coisa')
    const r = await git.pull(clone)
    check('arquivo que saiu do git continua no lugar com o conteudo da pessoa', r.ok && fs.existsSync(path.join(clone, '.env')) && fs.readFileSync(path.join(clone, '.env'), 'utf8') === 'SENHA=minha\n', r.texto)
    check('nada fica guardado a toa', !r.guardou && !fs.existsSync(path.join(clone, '.git', 'capybara-nao-rastreados', 'x')) && !Object.keys(abrigados(clone)).length)
  }

  // 9) nome com acento, espaco e caixa diferente
  {
    const { origem, clone } = cria('acento')
    fs.writeFileSync(path.join(clone, 'relatório final.txt'), 'meu\n')
    publica(origem, { 'relatório final.txt': 'deles\n' }, 'relatorio')
    const r = await git.pull(clone)
    check('nome com acento e espaco nao trava', r.ok && abrigados(clone)['relatório final.txt'] === 'meu\n', r.texto)
  }

  // 10) arquivo que nao da pra tirar do lugar: nada e atualizado
  {
    const { origem, clone } = cria('preso')
    fs.writeFileSync(path.join(clone, 'a.txt'), 'meu a\n')
    fs.writeFileSync(path.join(clone, 'b.txt'), 'meu b\n')
    publica(origem, { 'a.txt': 'deles\n', 'b.txt': 'deles\n' }, 'os dois')
    const antes = g(clone, 'rev-parse', 'HEAD')
    const muda = fs.renameSync
    fs.renameSync = (de, para) => {
      if (path.basename(de) === 'b.txt' && !de.includes('capybara-nao-rastreados')) throw Object.assign(new Error('EBUSY'), { code: 'EBUSY' })
      return muda(de, para)
    }
    const r = await git.pull(clone)
    fs.renameSync = muda
    check('arquivo preso para tudo antes de puxar', !r.ok && /b\.txt/.test(r.texto) && g(clone, 'rev-parse', 'HEAD') === antes, r.texto)
    check('o que ja tinha saido volta pro lugar', fs.readFileSync(path.join(clone, 'a.txt'), 'utf8') === 'meu a\n' && fs.readFileSync(path.join(clone, 'b.txt'), 'utf8') === 'meu b\n')
  }

  // 11) submodulo com commit da pessoa fica; o irmao segue
  {
    const permite = { GIT_CONFIG_COUNT: '1', GIT_CONFIG_KEY_0: 'protocol.file.allow', GIT_CONFIG_VALUE_0: 'always' }
    Object.assign(process.env, permite)
    const minha = cria('lib minha')
    const irma = cria('lib-irma')
    const { remoto, origem } = cria('com-submodulo')
    g(origem, 'submodule', '--quiet', 'add', minha.remoto, 'libs/minha lib')
    g(origem, 'submodule', '--quiet', 'add', irma.remoto, 'libs/irma')
    g(origem, 'commit', '-q', '-m', 'submodulos')
    g(origem, 'push', '--quiet', 'origin', 'main')
    const app = path.join(tmp, 'app')
    execFileSync('git', ['clone', '--quiet', '--recurse-submodules', remoto, app], { stdio: 'ignore' })
    const sub = path.join(app, 'libs', 'minha lib')
    g(sub, 'config', 'user.email', 'teste@exemplo.com')
    g(sub, 'config', 'user.name', 'Teste')
    fs.writeFileSync(path.join(sub, 'leia.txt'), 'meu conserto\n')
    g(sub, 'commit', '-q', '-am', 'conserto')
    const meu = g(sub, 'rev-parse', 'HEAD')

    const parado = await git.pull(app)
    check('sem novidade, o commit no submodulo fica', g(sub, 'rev-parse', 'HEAD') === meu && fs.readFileSync(path.join(sub, 'leia.txt'), 'utf8') === 'meu conserto\n', parado.texto)
    check('a tela diz qual submodulo ficou como estava', /ficou como estava: libs\/minha lib/.test(parado.texto) && parado.parados.join() === 'libs/minha lib', parado.texto)

    for (const x of [minha, irma]) publica(x.origem, { 'novidade.txt': 'oi\n' }, 'novidade')
    g(path.join(origem, 'libs', 'irma'), 'pull', '--quiet', 'origin', 'main')
    g(path.join(origem, 'libs', 'minha lib'), 'pull', '--quiet', 'origin', 'main')
    g(origem, 'commit', '-q', '-am', 'avanca os dois')
    g(origem, 'push', '--quiet', 'origin', 'main')
    const r = await git.pull(app)
    check('com novidade, o commit no submodulo continua la', r.ok && g(sub, 'rev-parse', 'HEAD') === meu, r.texto)
    check('o outro submodulo avanca', fs.existsSync(path.join(app, 'libs', 'irma', 'novidade.txt')))

    g(sub, 'checkout', '--quiet', 'origin/main')
    const livre = await git.pull(app)
    check('sem commit so dela, o submodulo volta a acompanhar o projeto', livre.ok && !livre.parados.length && fs.existsSync(path.join(sub, 'novidade.txt')), livre.texto)
    for (const chave of Object.keys(permite)) delete process.env[chave]
  }

  // 12) o projeto recomecou do zero no servidor
  {
    const { origem, clone } = cria('recomecado')
    g(origem, 'checkout', '--quiet', '--orphan', 'nova')
    g(origem, 'commit', '-q', '-m', 'do zero')
    g(origem, 'push', '--quiet', '--force', 'origin', 'nova:main')
    fs.writeFileSync(path.join(clone, 'meu.txt'), 'meu\n')
    const antes = g(clone, 'rev-parse', 'HEAD')
    const r = await git.pull(clone)
    check('historico trocado no servidor nao mexe em nada', !r.ok && /do zero/.test(r.texto) && g(clone, 'rev-parse', 'HEAD') === antes && !fs.existsSync(path.join(clone, '.git', 'rebase-merge')), r.texto)
  }

  // 13) um segundo remoto que saiu do ar nao segura a atualizacao
  {
    const { origem, clone } = cria('dois-remotos')
    g(clone, 'remote', 'add', 'morto', path.join(tmp, 'nao-existe.git'))
    publica(origem, { 'novo.txt': 'oi\n' }, 'novo')
    const r = await git.pull(clone)
    check('segundo remoto fora do ar nao impede de atualizar', r.ok && fs.existsSync(path.join(clone, 'novo.txt')), r.texto)
    g(clone, 'remote', 'set-url', 'origin', path.join(tmp, 'tambem-nao.git'))
    const caiu = await git.pull(clone)
    check('sem resposta do servidor principal, diz que nao consultou', !caiu.ok && /consultar o servidor: .*tambem-nao\.git/.test(caiu.texto), caiu.texto)
  }

  // 13b) o rebase recria os commits da pessoa; eles nao contam como novidade
  {
    const { origem, clone } = cria('com-meu-commit')
    fs.writeFileSync(path.join(clone, 'meu.txt'), 'meu\n')
    g(clone, 'add', '.')
    g(clone, 'commit', '-q', '-m', 'meu')
    publica(origem, { 'novo.txt': 'oi\n' }, 'novo')
    const r = await git.pull(clone)
    check('a contagem de novidades nao inclui os commits da pessoa', r.ok && /^1 commit\(s\) novos/.test(r.texto), r.texto)
    g(clone, 'rm', '-q', '--cached', 'novo.txt')
    g(clone, 'commit', '-q', '-m', 'tirei do git')
    const parado = await git.pull(clone)
    check('sem nada chegando, nenhum arquivo sai do lugar', parado.ok && !parado.guardou && /ja estava/.test(parado.texto) && fs.existsSync(path.join(clone, 'novo.txt')) && !Object.keys(abrigados(clone)).length, parado.texto)
  }

  // 14) conflito num worktree: la o .git e um arquivo, e o rebase mora fora dele
  {
    const { origem, clone } = cria('arvore')
    const wt = path.join(tmp, 'arvore-wt')
    g(clone, 'worktree', 'add', '-q', '-b', 'wt', wt, 'origin/main')
    fs.writeFileSync(path.join(wt, 'leia.txt'), 'meu\n')
    g(wt, 'commit', '-q', '-am', 'meu')
    publica(origem, { 'leia.txt': 'deles\n' }, 'deles')
    const r = await git.pull(wt)
    check('conflito num worktree e reconhecido como conflito', !r.ok && r.conflito === true, r.texto)
    const de_novo = await git.pull(wt)
    check('e nao tenta de novo por cima do rebase parado', !de_novo.ok && /rebase em andamento/.test(de_novo.texto), de_novo.texto)
  }

  try {
    fs.rmSync(tmp, { recursive: true, force: true })
  } catch {}

  console.log(results.join('\n'))
  const falhas = results.filter((r) => r.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
