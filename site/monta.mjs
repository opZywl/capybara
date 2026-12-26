import { copyFile, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import { basename, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { idiomas, url } from './textos.mjs'

const raiz = fileURLToPath(new URL('..', import.meta.url))
const saida = join(raiz, 'build', 'site')
const copias = {
  site: ['site.css', 'site.mjs', 'jersey.woff2', 'jersey-OFL.txt', 'demo-parada.webp', 'demo-parada.pt-BR.webp', 'demo-cel.webp', 'demo-cel.pt-BR.webp', 'demo-cel-parada.webp', 'demo-cel-parada.pt-BR.webp', 'social.png'],
  'docs/assets': ['icon.svg', 'demo.webp', 'demo.pt-BR.webp', 'accounts.webp', 'repositories.webp', 'compact.webp']
}

await rm(saida, { recursive: true, force: true })
await mkdir(saida, { recursive: true })
for (const [pasta, nomes] of Object.entries(copias)) {
  await Promise.all(nomes.map((nome) => copyFile(join(raiz, pasta, nome), join(saida, nome))))
}

const desenhos = {}
for (const nome of await readdir(join(raiz, 'site', 'desenhos'))) {
  const desenho = await readFile(join(raiz, 'site', 'desenhos', nome), 'utf8')
  desenhos[`desenho:${basename(nome, '.svg')}`] = desenho.trim()
}

const pagina = await readFile(join(raiz, 'site', 'pagina.html'), 'utf8')
for (const textos of Object.values(idiomas)) {
  const valores = { url, ...desenhos, ...textos }
  const sobras = new Set(Object.keys(valores))
  const html = pagina.replace(/\{\{([\w:-]+)\}\}/g, (_, chave) => {
    if (!(chave in valores)) throw new Error(`Falta "${chave}" em ${textos.lang}`)
    sobras.delete(chave)
    return chave.endsWith('Comandos') ? valores[chave].replace(/.+\n?/g, '<span>$&</span>') : valores[chave]
  })
  if (sobras.size) throw new Error(`Sem uso em ${textos.lang}: ${[...sobras].join(', ')}`)
  await mkdir(join(saida, textos.pasta), { recursive: true })
  await writeFile(join(saida, textos.pasta, 'index.html'), html)
}
console.log('Site montado em build/site')
