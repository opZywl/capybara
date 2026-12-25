// Varre os projetos git das pastas configuradas e atualiza cada um do jeito
// completo, igual ao comando /capybara-pull: fetch --all --prune --tags,
// pull --rebase --autostash, submodules e Git LFS.
//
// Nao faz push, commit, reset --hard nem troca de branch. Conflito de rebase
// para e e reportado: quem resolve e a pessoa.
const fs = require('node:fs')
const path = require('node:path')
const { execFile } = require('node:child_process')
const { repoRoot, lerSources, syncDesligado, repoDeMemorias } = require('./raiz')
const IGNORAR = new Set(['node_modules', 'dist', 'build', 'out', 'vendor', 'target', '.next', '.venv', 'venv'])
const PARALELO = 3

// Raizes: o sources.json do capybara quando existe; senao a pasta que contem
// este repositorio, que serve pra qualquer pessoa sem configurar nada.
function roots() {
  const cfg = lerSources()
  const lista = cfg && Array.isArray(cfg.scan_roots) ? cfg.scan_roots.filter((r) => typeof r === 'string') : []
  if (!lista.length) lista.push(path.dirname(repoRoot()))
  const extras = cfg && cfg.extra_projects ? Object.values(cfg.extra_projects) : []
  return { lista: [...new Set(lista)], extras: extras.filter((e) => typeof e === 'string') }
}

function listRepos(profundidade = 2) {
  const { lista, extras } = roots()
  const achados = new Map()
  const ehRepo = (dir) => {
    try {
      return fs.statSync(path.join(dir, '.git')).isDirectory() || fs.statSync(path.join(dir, '.git')).isFile()
    } catch {
      return false
    }
  }
  const anda = (dir, nivel) => {
    if (ehRepo(dir)) {
      achados.set(path.resolve(dir), path.basename(dir))
      return // nao desce em submodulo/repo aninhado
    }
    if (nivel <= 0) return
    let itens = []
    try {
      itens = fs.readdirSync(dir, { withFileTypes: true })
    } catch {
      return
    }
    for (const it of itens) {
      if (!it.isDirectory() || it.name.startsWith('.') || IGNORAR.has(it.name)) continue
      anda(path.join(dir, it.name), nivel - 1)
    }
  }
  for (const raiz of lista) anda(raiz, profundidade)
  for (const e of extras) if (ehRepo(e)) achados.set(path.resolve(e), path.basename(e))
  const fora = syncDesligado() ? repoDeMemorias().toLowerCase() : null
  return [...achados].filter(([dir]) => dir.toLowerCase() !== fora).map(([dir, nome]) => ({ dir, nome })).sort((a, b) => a.nome.localeCompare(b.nome))
}

function git(dir, args, timeout = 45000, maxBuffer = 8 * 1024 * 1024) {
  return new Promise((resolve) => {
    execFile(
      'git',
      ['-C', dir, ...args],
      { timeout, windowsHide: true, maxBuffer },
      (err, stdout, stderr) => {
        resolve({
          ok: !err,
          out: String(stdout || '').trim(),
          err: String(stderr || (err && err.message) || '').trim(),
        })
      },
    )
  })
}

async function pool(itens, limite, tarefa) {
  const saida = new Array(itens.length)
  let i = 0
  const trabalhador = async () => {
    for (;;) {
      const meu = i++
      if (meu >= itens.length) return
      saida[meu] = await tarefa(itens[meu], meu)
    }
  }
  await Promise.all(Array.from({ length: Math.max(1, Math.min(limite, itens.length)) }, trabalhador))
  return saida
}

function emRebase(dir) {
  return fs.existsSync(path.join(dir, '.git', 'rebase-merge')) || fs.existsSync(path.join(dir, '.git', 'rebase-apply'))
}

async function origemDe(dir, ramo) {
  if (!ramo || ramo === 'HEAD') return null
  const origem = await git(dir, ['rev-parse', '--verify', `origin/${ramo}`])
  return origem.ok ? { ref: `origin/${ramo}`, upstream: false } : null
}

async function alvoDe(dir, ramo) {
  const up = await git(dir, ['rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}'])
  if (up.ok) return { ref: up.out, upstream: true }
  return origemDe(dir, ramo)
}

async function statusOf({ dir, nome }) {
  const st = await git(dir, ['--no-optional-locks', 'status', '--porcelain=v2', '--branch'], 45000, 32 * 1024 * 1024)
  const cab = {}
  let mudancas = 0
  for (const l of st.ok ? st.out.split('\n') : []) {
    if (l.startsWith('# ')) {
      const [, chave, ...valor] = l.split(' ')
      cab[chave] = valor.join(' ')
    } else if (l) mudancas++
  }
  let ramo = cab['branch.head'] === '(detached)' ? 'HEAD' : cab['branch.oid'] === '(initial)' ? '?' : cab['branch.head']
  const lido = !!ramo && ramo !== '(unknown)'
  if (!lido) {
    const ramoR = await git(dir, ['rev-parse', '--abbrev-ref', 'HEAD'])
    ramo = ramoR.ok ? ramoR.out : '?'
  }
  const info = {
    nome,
    dir,
    ramo,
    mudancas,
    atras: 0,
    frente: 0,
    upstream: null,
    erro: null,
    fetchMs: null,
  }
  try {
    info.fetchMs = Date.now() - fs.statSync(path.join(dir, '.git', 'FETCH_HEAD')).mtimeMs
  } catch {}
  if (emRebase(dir)) {
    info.erro = 'rebase em andamento'
    return info
  }
  if (ramo === 'HEAD') {
    info.erro = 'HEAD solta'
    return info
  }
  const ab = /^\+(\d+) -(\d+)$/.exec(cab['branch.ab'] || '')
  if (ab) {
    info.upstream = cab['branch.upstream']
    info.atras = Number(ab[2])
    info.frente = Number(ab[1])
    return info
  }
  const alvo = lido && !cab['branch.upstream'] ? await origemDe(dir, ramo) : await alvoDe(dir, ramo)
  if (!alvo) {
    info.erro = 'sem remoto'
    return info
  }
  info.upstream = alvo.ref
  const contagem = await git(dir, ['rev-list', '--left-right', '--count', `${alvo.ref}...HEAD`])
  if (contagem.ok) {
    const [a, f] = contagem.out.split(/\s+/).map(Number)
    info.atras = a || 0
    info.frente = f || 0
  } else {
    info.erro = 'nao deu pra comparar com o remoto'
  }
  return info
}

async function scan() {
  return pool(listRepos(), PARALELO, statusOf)
}

async function fetchAll() {
  const repos = listRepos()
  await pool(repos, 5, (r) => git(r.dir, ['fetch', '--all', '--prune', '--tags', '--quiet'], 120000))
  return pool(repos, PARALELO, statusOf)
}

// `--autostash` guarda o que o git rastreia, mas nao os arquivos novos que
// ainda nao entraram no controle de versao. Se o update traz um arquivo que ja
// existe solto na pasta, o git recusa a atualizacao inteira. Entao esses
// arquivos sao guardados dentro do .git antes de puxar, e a pessoa e avisada
// de onde eles foram parar — nada e apagado.
async function guardaNaoRastreados(dir, alvoRef) {
  const st = await git(dir, ['status', '--porcelain', '--untracked-files=all'])
  if (!st.ok) return []
  const soltos = st.out
    .split('\n')
    .filter((l) => l.startsWith('??'))
    .map((l) => l.slice(3).trim().replace(/^"|"$/g, ''))
  if (!soltos.length) return []

  const chegando = await git(dir, ['diff', '--name-only', 'HEAD', alvoRef])
  if (!chegando.ok || !chegando.out) return []
  const novos = new Set(chegando.out.split('\n').filter(Boolean))

  const colidem = soltos.filter((s) => (s.endsWith('/') ? [...novos].some((n) => n.startsWith(s)) : novos.has(s)))
  if (!colidem.length) return []

  const carimbo = new Date().toISOString().replace(/[:.]/g, '-')
  const abrigo = path.join(dir, '.git', 'capybara-nao-rastreados', carimbo)
  const movidos = []
  for (const rel of colidem) {
    const de = path.join(dir, rel)
    const para = path.join(abrigo, rel)
    try {
      fs.mkdirSync(path.dirname(para), { recursive: true })
      fs.renameSync(de, para)
      movidos.push(rel)
    } catch {}
  }
  return movidos.length ? [{ abrigo, movidos }] : []
}

// O mesmo roteiro do /capybara-pull, um repo por vez.
async function pull(dir) {
  const nome = path.basename(dir)
  if (emRebase(dir)) {
    return { ok: false, nome, texto: 'rebase em andamento — resolva com git rebase --continue ou --abort' }
  }
  const ramoR = await git(dir, ['rev-parse', '--abbrev-ref', 'HEAD'])
  const ramo = ramoR.ok ? ramoR.out : ''
  if (!ramo || ramo === 'HEAD') return { ok: false, nome, texto: 'HEAD solta — sem branch pra atualizar' }

  const antes = await git(dir, ['rev-parse', 'HEAD'])
  const fetch = await git(dir, ['fetch', '--all', '--prune', '--tags'], 120000)
  if (!fetch.ok) return { ok: false, nome, texto: `fetch falhou: ${(fetch.err || '').split('\n').pop()}` }

  const alvo = await alvoDe(dir, ramo)
  if (!alvo) return { ok: true, nome, texto: 'sem upstream — nada pra puxar', semRemoto: true }

  const abrigos = await guardaNaoRastreados(dir, alvo.ref)
  const guardados = abrigos.length ? abrigos[0] : null

  const args = alvo.upstream
    ? ['pull', '--rebase', '--autostash']
    : ['pull', '--rebase', '--autostash', 'origin', ramo]
  const puxada = await git(dir, args, 180000)
  const nota = guardados
    ? ` · ${guardados.movidos.length} arquivo(s) solto(s) guardados em ${path.relative(dir, guardados.abrigo)}`
    : ''

  if (!puxada.ok) {
    if (emRebase(dir)) {
      return { ok: false, nome, conflito: true, texto: `conflito no rebase — resolva e rode git rebase --continue${nota}` }
    }
    // O rebase passou e so a volta das suas mudancas conflitou: os commits
    // entraram e o git deixou tudo guardado no stash.
    const depoisFalha = await git(dir, ['rev-parse', 'HEAD'])
    const avancou = antes.ok && depoisFalha.ok && antes.out !== depoisFalha.out
    if (avancou && /autostash|stash/i.test(`${puxada.err} ${puxada.out}`)) {
      return {
        ok: true,
        stash: true,
        nome,
        texto: `atualizado, mas suas mudancas locais conflitaram — estao salvas em git stash list${nota}`,
      }
    }
    return {
      ok: false,
      nome,
      texto: `${(puxada.err || puxada.out || 'pull falhou').split('\n').slice(-2).join(' ')}${nota}`,
    }
  }

  // O git sai com codigo 0 mesmo quando a volta do autostash conflita: os
  // commits entram e o arquivo fica com as marcacoes de conflito. Sem esta
  // checagem o widget diria "atualizado" com o arquivo quebrado no disco.
  const depoisPull = await git(dir, ['status', '--porcelain'])
  const emConflito = depoisPull.ok
    ? depoisPull.out.split('\n').filter((l) => /^(DD|AU|UD|UA|DU|AA|UU)/.test(l)).length
    : 0
  if (emConflito) {
    return {
      ok: true,
      atencao: true,
      nome,
      texto: `atualizado, mas ${emConflito} arquivo(s) ficaram com conflito das suas mudancas — veja git status; elas tambem seguem em git stash list${nota}`,
    }
  }

  const passos = []
  if (fs.existsSync(path.join(dir, '.gitmodules'))) {
    const sub = await git(dir, ['submodule', 'update', '--init', '--recursive'], 180000)
    passos.push(sub.ok ? 'submodules' : 'submodules falharam')
  }
  const lfs = await git(dir, ['lfs', 'ls-files'], 30000)
  if (lfs.ok && lfs.out) {
    const p = await git(dir, ['lfs', 'pull'], 180000)
    passos.push(p.ok ? 'lfs' : 'lfs falhou')
  }

  const depois = await git(dir, ['rev-parse', 'HEAD'])
  let resumo = 'ja estava atualizado'
  if (antes.ok && depois.ok && antes.out !== depois.out) {
    const novos = await git(dir, ['rev-list', '--count', `${antes.out}..${depois.out}`])
    resumo = `${novos.ok ? novos.out : '?'} commit(s) novos`
  }
  return { ok: true, nome, texto: `${passos.length ? `${resumo} · ${passos.join(' · ')}` : resumo}${nota}` }
}

async function pullAll(dirs) {
  const alvos = dirs && dirs.length ? dirs : (await scan()).filter((s) => s.atras > 0).map((s) => s.dir)
  return pool(alvos, 4, (dir) => pull(dir))
}

module.exports = { listRepos, scan, fetchAll, pull, pullAll, roots }
