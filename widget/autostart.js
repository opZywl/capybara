// Atalho na pasta de inicializacao do Windows. O `setLoginItemSettings` do
// Electron so serve pro app empacotado; rodando do codigo ele registraria o
// electron.exe sem argumento nenhum e o widget nunca abriria. Aqui o atalho e
// escrito na mao, apontando pro que realmente precisa rodar.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { execFile } = require('node:child_process')

const NOME = 'Capybara.lnk'

function pastaInicializacao() {
  const appdata = process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming')
  return path.join(appdata, 'Microsoft', 'Windows', 'Start Menu', 'Programs', 'Startup')
}

// Com OneDrive ligado a area de trabalho de verdade fica dentro dele, com o nome
// no idioma do Windows. Quem sabe qual e o sistema; os outros sao reserva.
let mesaDoSistema = null
const usaMesa = (p) => {
  mesaDoSistema = p
}

function pastaAreaDeTrabalho() {
  const candidatos = [
    mesaDoSistema,
    process.env.OneDrive && path.join(process.env.OneDrive, 'Desktop'),
    process.env.OneDriveCommercial && path.join(process.env.OneDriveCommercial, 'Desktop'),
    path.join(process.env.USERPROFILE || os.homedir(), 'Desktop'),
  ].filter(Boolean)
  for (const p of candidatos) {
    try {
      if (fs.statSync(p).isDirectory()) return p
    } catch {}
  }
  return candidatos[candidatos.length - 1]
}

function caminhoAtalho() {
  return path.join(pastaInicializacao(), NOME)
}

function caminhoAtalhoDesktop() {
  return path.join(pastaAreaDeTrabalho(), NOME)
}

function existe(p) {
  try {
    return fs.statSync(p).isFile()
  } catch {
    return false
  }
}

function instalado() {
  return existe(caminhoAtalho())
}

function noDesktop() {
  return existe(caminhoAtalhoDesktop())
}

// Empacotado: o proprio .exe. Rodando do codigo: o electron com a pasta do
// widget como argumento.
function alvo(raiz, empacotado, execPath) {
  if (empacotado) return { exe: execPath, args: '', dir: path.dirname(execPath) }
  const electron = path.join(raiz, 'node_modules', 'electron', 'dist', 'electron.exe')
  return { exe: electron, args: `"${raiz}"`, dir: raiz }
}

// O Windows guarda o icone do atalho por caminho e nao percebe quando o .exe
// muda por dentro: reconstruir o app deixava o atalho com o desenho antigo.
// Apontando pra um .ico proprio, cada arte nova e um caminho novo pro cache — e
// o atalho para de depender do executavel.
function icone(raiz, empacotado) {
  const candidatos = [
    empacotado && process.resourcesPath && path.join(process.resourcesPath, 'capybara.ico'),
    path.join(raiz, 'capybara.ico'),
  ]
    .filter(Boolean)
    // o atalho guarda o caminho como veio: relativo, o Windows nao acha o icone
    .map((p) => path.resolve(p))
  return candidatos.find(existe) || null
}

function powershell(script, timeout = 20000) {
  return new Promise((resolve) => {
    execFile(
      'powershell',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', script],
      { timeout, windowsHide: true },
      (err, _out, stderr) => resolve({ ok: !err, erro: String(stderr || (err && err.message) || '').trim() }),
    )
  })
}

const escapa = (s) => String(s).replace(/'/g, "''")

async function escrever(destino, raiz, empacotado, execPath) {
  if (process.platform !== 'win32') return { ok: false, erro: 'so no Windows' }
  const { exe, args, dir } = alvo(raiz, empacotado, execPath)
  if (!existe(exe)) return { ok: false, erro: 'executavel nao encontrado' }
  const ico = icone(raiz, empacotado)
  try {
    fs.mkdirSync(path.dirname(destino), { recursive: true })
  } catch {}
  // reescrever por cima nem sempre convence o Explorer a reler: apagar antes e
  // criar de novo faz ele tratar como atalho novo
  apaga(destino)
  const script = [
    `$s = (New-Object -ComObject WScript.Shell).CreateShortcut('${escapa(destino)}')`,
    `$s.TargetPath = '${escapa(exe)}'`,
    args ? `$s.Arguments = '${escapa(args)}'` : `$s.Arguments = ''`,
    `$s.WorkingDirectory = '${escapa(dir)}'`,
    `$s.WindowStyle = 7`,
    `$s.Description = 'capybara'`,
    // .lnk so aceita ico/exe/dll; sem o ico proprio sobra o executavel, que
    // rodando do codigo e o do Electron
    ico ? `$s.IconLocation = '${escapa(ico)},0'` : empacotado ? `$s.IconLocation = '${escapa(exe)},0'` : '$null = 0',
    `$s.Save()`,
  ].join('; ')
  const r = await powershell(script)
  if (!r.ok) return { ok: false, erro: r.erro || 'nao deu pra criar o atalho' }
  if (!existe(destino)) return { ok: false, erro: 'atalho nao apareceu' }
  return { ok: true, erro: null, caminho: destino, icone: ico || (empacotado ? exe : null) }
}

function instalar(raiz, empacotado, execPath) {
  return escrever(caminhoAtalho(), raiz, empacotado, execPath)
}

function instalarNoDesktop(raiz, empacotado, execPath) {
  return escrever(caminhoAtalhoDesktop(), raiz, empacotado, execPath)
}

function apaga(p) {
  try {
    fs.unlinkSync(p)
  } catch {}
  return { ok: !existe(p) }
}

const remover = () => apaga(caminhoAtalho())
const removerDoDesktop = () => apaga(caminhoAtalhoDesktop())

module.exports = {
  instalar,
  remover,
  instalado,
  caminhoAtalho,
  instalarNoDesktop,
  removerDoDesktop,
  noDesktop,
  caminhoAtalhoDesktop,
  usaMesa,
}
