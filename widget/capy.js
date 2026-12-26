// Roda os comandos do proprio repositorio capybara (os .ps1 da raiz) e devolve
// a saida deles. Um comando por vez, lista fechada de scripts, argumentos
// passados como array — nunca por shell.
const fs = require('node:fs')
const path = require('node:path')
const { execFile } = require('node:child_process')
const { repoRoot, temRepo, lerSources, syncDesligado } = require('./raiz')

// `permissions grant-all/revoke` e `restore --all` ficam de fora de proposito:
// mexem em permissao de IA e sobrescrevem memoria local em massa.
const SCRIPTS = {
  sync: 'sync.ps1',
  status: 'status.ps1',
  doctor: 'doctor.ps1',
  health: 'health.ps1',
  skills: 'skills.ps1',
  permissions: 'permissions.ps1',
  snapshot: 'snapshot.ps1',
  'search-memory': 'search-memory.ps1',
  chats: 'chats.ps1',
  'memory-diff': 'memory-diff.ps1',
  restore: 'restore.ps1',
  'add-project': 'add-project.ps1',
  discover: 'discover.ps1',
  testes: path.join('tests', 'run-all.ps1'),
}

const ARGS_OK = {
  sync: new Set(['--dry-run', '--check-only']),
  doctor: new Set(['--strict']),
  skills: new Set(['list', 'verify', 'install', 'rollback']),
  permissions: new Set(['status', 'backup']),
  health: new Set([]),
  snapshot: new Set([]),
  status: new Set([]),
  chats: new Set(['status', 'backup']),
  discover: new Set([]),
  testes: new Set([]),
}

const limpaAnsi = (t) => String(t || '').replace(/\[[0-9;?]*[ -/]*[@-~]/g, '')

function existe() {
  return temRepo()
}

function validar(cmd, args) {
  if (!SCRIPTS[cmd]) return `comando desconhecido: ${cmd}`
  for (const a of args) {
    if (typeof a !== 'string' || !a.length || a.length > 400 || /[\r\n\0]/.test(a)) return 'argumento invalido'
  }
  const livres = new Set(['search-memory', 'memory-diff', 'restore', 'add-project'])
  if (livres.has(cmd)) {
    if (cmd === 'restore' && args.some((a) => a === '--all')) return 'restaurar tudo de uma vez so pelo terminal'
    return null
  }
  const permitidos = ARGS_OK[cmd] || new Set()
  for (const a of args) if (!permitidos.has(a)) return `opcao nao liberada aqui: ${a}`
  return null
}

let fila = Promise.resolve()
function executar(cmd, args = [], timeout = 240000) {
  const erro = validar(cmd, args)
  if (erro) return Promise.resolve({ ok: false, texto: erro })
  const tarefa = () =>
    new Promise((resolve) => {
      execFile(
        'powershell',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          path.join(repoRoot(), SCRIPTS[cmd]),
          ...args,
        ],
        {
          cwd: repoRoot(),
          timeout,
          windowsHide: true,
          maxBuffer: 8 * 1024 * 1024,
          env: { ...process.env, CAPYBARA_PAINEL: '1' },
        },
        (err, stdout, stderr) => {
          const texto = limpaAnsi(stdout) + (stderr ? `\n${limpaAnsi(stderr)}` : '')
          resolve({ ok: !err, texto: texto.replace(/^\s*\n/, '').trimEnd() || (err ? String(err.message) : 'sem saida') })
        },
      )
    })
  fila = fila.then(tarefa, tarefa)
  return fila
}

const ENVIOU = /^\[(\d+)-(\d+)-(\d+) (\d+):(\d+):(\d+)\] \[\w+\] (?:push OK|no-op)/
const PAROU = /\] (?:nao rodou|ERRO)/
function ultimoSync() {
  let linhas
  try {
    linhas = fs.readFileSync(path.join(repoRoot(), 'logs', 'sync.log'), 'utf8').split('\n').filter((l) => l.trim())
  } catch {
    return null
  }
  const ultima = limpaAnsi(linhas[linhas.length - 1] || '')
  let ageMs = null
  for (let i = linhas.length - 1; i >= 0 && ageMs === null; i--) {
    const m = ENVIOU.exec(linhas[i])
    if (m) ageMs = Date.now() - new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5], +m[6]).getTime()
  }
  return { ageMs, parado: PAROU.test(ultima), linha: ultima.slice(0, 160) }
}

function raizes() {
  const cfg = lerSources() || {}
  return {
    scan: Array.isArray(cfg.scan_roots) ? cfg.scan_roots : [],
    extras: cfg.extra_projects ? Object.keys(cfg.extra_projects) : [],
  }
}

module.exports = { existe, executar, validar, ultimoSync, raizes, syncDesligado, repoRoot, SCRIPTS, ARGS_OK }
