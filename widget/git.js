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

// Num worktree ou submodulo o .git e um arquivo que aponta pra pasta de verdade.
function pastaGit(dir) {
  const ponto = path.join(dir, '.git')
  try {
    return path.resolve(dir, /^gitdir: (.+)/.exec(fs.readFileSync(ponto, 'utf8'))[1].trim())
  } catch {
    return ponto
  }
}

function emRebase(dir) {
  const pasta = pastaGit(dir)
  return fs.existsSync(path.join(pasta, 'rebase-merge')) || fs.existsSync(path.join(pasta, 'rebase-apply'))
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

// Quem nao respondeu na ultima busca. A leitura local nao tem como saber disso,
// e sem esta marca o projeto voltaria a aparecer como "em dia".
const mudos = new Set()

// Um segundo remoto que saiu do ar nao pode impedir o que importa: se o `--all`
// falhar, vale a resposta do remoto de onde a branch puxa.
async function busca(dir) {
  let r = await git(dir, ['fetch', '--all', '--prune', '--tags', '--quiet'], 120000)
  if (!r.ok) {
    const remotos = await git(dir, ['remote'])
    if (remotos.out.includes('\n')) r = await git(dir, ['fetch', '--prune', '--tags', '--quiet'], 120000)
  }
  if (r.ok) mudos.delete(path.resolve(dir))
  else mudos.add(path.resolve(dir))
  return r
}

// O git explica o motivo na primeira linha "fatal:" e termina com um conselho
// generico; mostrar a ultima linha deixava a pessoa sem saber o que houve.
function motivoDe(erro) {
  const linhas = String(erro || '').split('\n').filter((l) => l.trim())
  return (linhas.find((l) => /^(fatal|error): /.test(l)) || linhas.pop() || 'sem detalhe').replace(/^(fatal|error): /, '')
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
    semResposta: mudos.has(dir),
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
  await pool(listRepos(), 5, (r) => busca(r.dir))
  return scan()
}

// `--autostash` guarda o que o git rastreia, mas nao o que so existe aqui. Se o
// update traz um arquivo com o mesmo nome, o git recusa a atualizacao inteira
// quando o daqui esta solto, e passa por cima sem avisar quando o daqui esta no
// .gitignore (um .env, por exemplo). Entao os dois casos vao pra dentro do .git
// antes de puxar, voltam se o lugar deles ficar livre, e a pessoa e avisada de
// onde ficou o que nao voltou. Nada e apagado.
const SEM_CAIXA = process.platform === 'win32' || process.platform === 'darwin'
const LOTE = 100

// O pedaco do caminho que ja tem dono aqui: o proprio arquivo, um arquivo no
// lugar de uma pasta que vai chegar, ou uma pasta no lugar do arquivo.
function jaOcupado(dir, rel) {
  let caminho = ''
  for (const parte of rel.split('/')) {
    caminho = caminho ? `${caminho}/${parte}` : parte
    try {
      if (!fs.lstatSync(path.join(dir, caminho)).isDirectory()) return caminho
    } catch {
      return null
    }
  }
  return caminho
}

function muda(de, para) {
  fs.mkdirSync(path.dirname(para), { recursive: true })
  fs.renameSync(de, para)
}

async function guardaNaoRastreados(dir, alvoRef) {
  const guardados = { abrigo: path.join(pastaGit(dir), 'capybara-nao-rastreados', new Date().toISOString().replace(/[:.]/g, '-')), movidos: [] }
  const chegando = await git(dir, ['diff', '--name-only', '-z', '--no-renames', '--diff-filter=A', 'HEAD', alvoRef])
  if (!chegando.ok) return { ...guardados, erro: 'não deu pra comparar com o que vem chegando' }
  const ocupados = [...new Set(chegando.out.split('\0').map((rel) => rel && jaOcupado(dir, rel)).filter(Boolean))]

  const colidem = []
  for (let i = 0; i < ocupados.length; i += LOTE) {
    const alvos = ocupados.slice(i, i + LOTE).map((rel) => `:(${SEM_CAIXA ? 'icase,' : ''}literal)${rel}`)
    const soltos = await git(dir, ['ls-files', '-z', '--others', '--', ...alvos])
    if (!soltos.ok) return { ...guardados, erro: 'não deu pra conferir os arquivos que não estão no Git' }
    colidem.push(...soltos.out.split('\0').filter(Boolean))
  }

  for (const rel of colidem) {
    try {
      muda(path.join(dir, rel), path.join(guardados.abrigo, rel))
      guardados.movidos.push(rel)
    } catch {
      devolve(dir, guardados)
      return { ...guardados, erro: `não deu pra guardar ${rel} (está aberto em outro programa?)` }
    }
  }
  return guardados
}

function devolve(dir, guardados) {
  guardados.movidos = guardados.movidos.filter((rel) => {
    if (fs.existsSync(path.join(dir, rel))) return true
    try {
      muda(path.join(guardados.abrigo, rel), path.join(dir, rel))
      return false
    } catch {
      return true
    }
  })
  if (!guardados.movidos.length) fs.rmSync(guardados.abrigo, { recursive: true, force: true })
}

// `git submodule update` volta o submodulo pro commit que o projeto pede. Um
// commit que so existe ali sairia do lugar, muitas vezes sem branch nenhuma
// apontando pra ele. Esses submodulos ficam como a pessoa deixou.
async function submodulosComCommitSeu(dir, antes) {
  const st = await git(dir, ['submodule', 'status', '--recursive'], 60000)
  const caminhos = (st.ok ? st.out.split('\n') : [])
    .map((l) => /^[ +U]?([0-9a-f]{40,64}) (.+?)(?: \([^()]*\))?$/.exec(l.trimEnd()))
    .filter(Boolean)
  const seus = await pool(caminhos, PARALELO, async ([, sha, rel]) => {
    const sozinhos = await git(path.join(dir, rel), ['rev-list', '--count', 'HEAD', '--not', '--remotes', '--tags'])
    if (sozinhos.ok && sozinhos.out === '0') return null
    const pedido = await git(dir, ['rev-parse', '--verify', '--quiet', `${antes}:${rel}`])
    return pedido.ok && pedido.out === sha ? null : rel
  })
  return seus.filter(Boolean)
}

async function atualizaSubmodulos(dir, antes) {
  const seus = await submodulosComCommitSeu(dir, antes)
  const lidos = await git(dir, ['config', '-z', '-f', '.gitmodules', '--get-regexp', '\\.path$'])
  const todos = lidos.ok ? lidos.out.split('\0').filter(Boolean).map((l) => l.slice(l.indexOf('\n') + 1)) : []
  const parados = todos.filter((p) => seus.some((s) => s === p || s.startsWith(`${p}/`)))
  const livres = todos.filter((p) => !parados.includes(p))
  const sub = livres.length
    ? await git(dir, ['submodule', 'update', '--init', '--recursive', '--', ...livres], 180000)
    : { ok: true }
  return { ok: sub.ok, atualizou: livres.length > 0, parados }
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
  const fetch = await busca(dir)
  if (!fetch.ok) return { ok: false, nome, texto: `não deu pra consultar o servidor: ${motivoDe(fetch.err)}` }

  const alvo = await alvoDe(dir, ramo)
  if (!alvo) return { ok: true, nome, texto: 'sem upstream — nada pra puxar', semRemoto: true }

  const parente = await git(dir, ['merge-base', 'HEAD', alvo.ref])
  if (!parente.ok) {
    return { ok: false, nome, texto: 'o projeto recomeçou do zero no servidor e não tem mais nada em comum com o daqui; nada foi mexido' }
  }
  const falta = await git(dir, ['rev-list', '--count', `HEAD..${alvo.ref}`])
  const chegam = falta.ok ? Number(falta.out) : 0
  const guardados = chegam ? await guardaNaoRastreados(dir, alvo.ref) : { movidos: [] }
  if (guardados.erro) return { ok: false, nome, texto: `${guardados.erro}; nada foi atualizado` }

  const args = ['-c', 'submodule.recurse=false', 'pull', '--rebase', '--autostash', ...(alvo.upstream ? [] : ['origin', ramo])]
  const puxada = chegam ? await git(dir, args, 180000) : falta
  if (guardados.abrigo && !emRebase(dir)) devolve(dir, guardados)
  const guardou = guardados.movidos.length
  const nota = guardou
    ? ` · ${guardou} arquivo(s) seu(s) com o mesmo nome do que chegou, guardados em ${path.relative(dir, guardados.abrigo)}`
    : ''

  if (!puxada.ok) {
    if (emRebase(dir)) {
      return { ok: false, nome, guardou, conflito: true, texto: `conflito no rebase — resolva e rode git rebase --continue${nota}` }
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
        guardou,
        texto: `atualizado, mas suas mudancas locais conflitaram — estao salvas em git stash list${nota}`,
      }
    }
    return {
      ok: false,
      nome,
      guardou,
      texto: `${(puxada.err || puxada.out || 'pull falhou').split('\n').slice(-2).join(' ')}${nota}`,
    }
  }

  // O git sai com codigo 0 mesmo quando a volta do autostash conflita: os
  // commits entram e o arquivo fica com as marcacoes de conflito. Sem esta
  // checagem o widget diria "atualizado" com o arquivo quebrado no disco.
  const depoisPull = chegam ? await git(dir, ['status', '--porcelain']) : { ok: false }
  const emConflito = depoisPull.ok
    ? depoisPull.out.split('\n').filter((l) => /^(DD|AU|UD|UA|DU|AA|UU)/.test(l)).length
    : 0
  if (emConflito) {
    return {
      ok: true,
      atencao: true,
      nome,
      guardou,
      texto: `atualizado, mas ${emConflito} arquivo(s) ficaram com conflito das suas mudancas — veja git status; elas tambem seguem em git stash list${nota}`,
    }
  }

  const passos = []
  let parados = []
  if (fs.existsSync(path.join(dir, '.gitmodules'))) {
    const sub = await atualizaSubmodulos(dir, antes.out)
    parados = sub.parados
    if (sub.atualizou) passos.push(sub.ok ? 'submodules' : 'submodules falharam')
    if (parados.length) passos.push(`com commit seu, ficou como estava: ${parados.join(', ')}`)
  }
  const lfs = await git(dir, ['lfs', 'ls-files'], 30000)
  if (lfs.ok && lfs.out) {
    const p = await git(dir, ['lfs', 'pull'], 180000)
    passos.push(p.ok ? 'lfs' : 'lfs falhou')
  }

  const depois = await git(dir, ['rev-parse', 'HEAD'])
  const mudou = antes.ok && depois.ok && antes.out !== depois.out
  const resumo = mudou ? `${chegam} commit(s) novos` : 'ja estava atualizado'
  return { ok: true, nome, guardou, parados, mudou, texto: `${passos.length ? `${resumo} · ${passos.join(' · ')}` : resumo}${nota}` }
}

async function pullAll(dirs) {
  const alvos = dirs && dirs.length ? dirs : (await scan()).filter((s) => s.atras > 0).map((s) => s.dir)
  return pool(alvos, 4, (dir) => pull(dir))
}

module.exports = { listRepos, scan, fetchAll, pull, pullAll, roots }
