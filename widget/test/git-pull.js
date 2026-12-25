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

function cria(nome) {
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

  try {
    fs.rmSync(tmp, { recursive: true, force: true })
  } catch {}

  console.log(results.join('\n'))
  const falhas = results.filter((r) => r.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
