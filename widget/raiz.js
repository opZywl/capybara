// Onde esta a raiz do repositorio capybara.
//
// Rodando do codigo, e a pasta acima do widget. Empacotado, `__dirname` cai
// dentro do .asar e essa conta da errado — entao a busca tambem sobe a partir
// do executavel. `CAPYBARA_REPO` manda mais que tudo, pra quem instalar o .exe
// longe do repositorio.
const fs = require('node:fs')
const path = require('node:path')

const MARCA = 'sync.ps1'

function temMarca(dir) {
  try {
    return fs.statSync(path.join(dir, MARCA)).isFile()
  } catch {
    return false
  }
}

function candidatos() {
  const lista = []
  if (process.env.CAPYBARA_REPO) lista.push(process.env.CAPYBARA_REPO)
  lista.push(path.join(__dirname, '..'))
  let dir = path.dirname(process.execPath)
  for (let i = 0; i < 6 && dir && dir !== path.dirname(dir); i++) {
    lista.push(dir)
    dir = path.dirname(dir)
  }
  return lista
}

let cache = null
function repoRoot() {
  const chave = process.env.CAPYBARA_REPO || ''
  if (cache && cache.chave === chave) return cache.valor
  const achado = candidatos().find(temMarca) || path.join(__dirname, '..')
  cache = { chave, valor: path.resolve(achado) }
  return cache.valor
}

function temRepo() {
  return temMarca(repoRoot())
}

function lerSources() {
  try {
    return JSON.parse(fs.readFileSync(path.join(repoRoot(), 'sources.json'), 'utf8').replace(/^\uFEFF/, ''))
  } catch {
    return null
  }
}

function repoDeMemorias() {
  const cfg = lerSources() || {}
  return path.resolve(cfg.memory_repo || path.join(path.dirname(repoRoot()), 'capybara-memory'))
}

function pushTravado() {
  try {
    return fs.readFileSync(path.join(repoDeMemorias(), '.git', 'config'), 'utf8').includes('envio-de-memorias-desligado-neste-pc')
  } catch {
    return false
  }
}

function syncDesligado() {
  const cfg = lerSources() || {}
  const chave = Object.keys(cfg).find((k) => k.toLowerCase() === 'sync')
  return (!!chave && /^(false|0|nao|no|off|desligado)$/i.test(String(cfg[chave]))) || pushTravado()
}

module.exports = { repoRoot, temRepo, lerSources, syncDesligado, repoDeMemorias }
