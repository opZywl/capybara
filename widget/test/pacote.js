// Garante que tudo que o app precisa em runtime entra no .exe.
//
// A lista `files` do electron-builder SUBSTITUI o padrao: um modulo novo que
// nao for adicionado ali some do pacote e o app abre sem janela nenhuma. Isso
// ja aconteceu duas vezes; aqui a conta e feita a partir dos `require` de
// verdade, entao nao depende de ninguem lembrar.
const fs = require('node:fs')
const path = require('node:path')

const ROOT = path.join(__dirname, '..')
const pkg = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8'))
const files = pkg.build.files

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

// Segue os require('./x') a partir das duas portas de entrada
function exigidos(entradas) {
  const vistos = new Set()
  const fila = [...entradas]
  while (fila.length) {
    const rel = fila.pop()
    if (vistos.has(rel)) continue
    vistos.add(rel)
    let src
    try {
      src = fs.readFileSync(path.join(ROOT, rel), 'utf8')
    } catch {
      continue
    }
    for (const m of src.matchAll(/require\(['"]\.\/([\w./-]+)['"]\)/g)) {
      const alvo = m[1].endsWith('.js') ? m[1] : `${m[1]}.js`
      fila.push(alvo)
    }
  }
  return [...vistos]
}

const cobre = (rel) =>
  files.some((f) => f === rel || (f.endsWith('/**') && rel.startsWith(f.slice(0, -2))))

const necessarios = exigidos(['main.js', 'preload.js'])
check(`segue os require e acha ${necessarios.length} modulos`, necessarios.length >= 7, necessarios.join(' '))

const faltando = necessarios.filter((r) => !cobre(r))
check('todo modulo exigido em runtime esta na lista do pacote', !faltando.length, faltando.join(', ') || 'nenhum de fora')

const inexistentes = necessarios.filter((r) => !fs.existsSync(path.join(ROOT, r)))
check('todo modulo exigido existe no disco', !inexistentes.length, inexistentes.join(', ') || 'todos presentes')

// o contrario: entrada na lista que ja nao existe mais (sobra de refactor)
const orfaos = files
  .filter((f) => !f.includes('*'))
  .filter((f) => !fs.existsSync(path.join(ROOT, f)))
check('a lista nao aponta pra arquivo que sumiu', !orfaos.length, orfaos.join(', ') || 'nenhum orfao')

// o que o renderer carrega tem que estar coberto pelo glob
const html = fs.readFileSync(path.join(ROOT, 'renderer', 'index.html'), 'utf8')
const doHtml = [...html.matchAll(/(?:src|href)="([^"]+)"/g)]
  .map((m) => m[1])
  .filter((h) => !/^(https?:|#|data:)/.test(h))
  .map((h) => path.posix.join('renderer', h))
const htmlFora = doHtml.filter((r) => !cobre(r))
check('css e js do renderer entram pelo glob', !htmlFora.length, htmlFora.join(', ') || doHtml.join(' '))

const icone = pkg.build.win && pkg.build.win.icon
check('o icone do executavel esta no pacote e no disco', !!icone && cobre(icone) && fs.existsSync(path.join(ROOT, icone)), String(icone))
check('o main apontado no package.json entra', cobre(pkg.main), pkg.main)

const testes = Object.keys(pkg.scripts).filter((s) => s.startsWith('test:'))
const semComando = fs
  .readdirSync(__dirname)
  .filter((f) => f.endsWith('.js') && f !== 'casa-falsa.js' && !testes.some((t) => pkg.scripts[t].endsWith(`test/${f}`)))
check('todo arquivo de teste tem um comando no package.json', !semComando.length, semComando.join(', ') || 'nenhum de fora')
const workflow = fs.readFileSync(path.join(ROOT, '..', '.github', 'workflows', 'widget.yml'), 'utf8')
for (const [onde, texto] of [['npm test', pkg.scripts.test], ['GitHub Actions', workflow]]) {
  const fora = testes.filter((t) => !new RegExp(`npm run ${t}(?![\\w-])`).test(texto))
  check(`${onde} roda todos os testes`, !fora.length, fora.join(', ') || 'nenhum de fora')
}

console.log(results.join('\n'))
const falhas = results.filter((r) => r.startsWith('FALHOU')).length
console.log(`\n${results.length - falhas}/${results.length} passaram`)
process.exit(falhas ? 1 : 0)
