import { spawnSync } from 'node:child_process'
import { readFileSync, readdirSync } from 'node:fs'
import { join, posix } from 'node:path'
import { fileURLToPath } from 'node:url'
import { Script } from 'node:vm'
import './monta.mjs'
import { idiomas, url } from './textos.mjs'

const raiz = fileURLToPath(new URL('..', import.meta.url))
const saida = join(raiz, 'build', 'site')
const repositorio = 'https://github.com/opZywl/capybara'
const guias = { en: 'README.md', 'pt-BR': 'README.pt-BR.md' }

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const nenhum = (nome, achados) => check(nome, !achados.length, [...new Set(achados)].join(' | '))

const le = (...partes) => readFileSync(join(raiz, ...partes), 'utf8').replace(/\r\n/g, '\n')
const publicados = new Set(readdirSync(saida, { recursive: true }).map((nome) => nome.replaceAll('\\', '/')))
const dentro = (caminho) => join(saida, ...caminho.split('/'))
const semTags = (html) => html.replace(/<[^>]+>/g, '').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&')
const blocos = (markdown) => [...markdown.matchAll(/^```\w*\n([\s\S]*?)\n```$/gm)].map((m) => m[1])
const ancoras = (markdown) =>
  [...markdown.replace(/^```[\s\S]*?^```$/gm, '').matchAll(/^#+ (.+)$/gm)].map((m) =>
    m[1].toLowerCase().replace(/[^\p{L}\p{N} _-]/gu, '').replace(/ /g, '-')
  )

function tamanho(arquivo) {
  const b = readFileSync(arquivo)
  if (b.readUInt32BE(0) === 0x89504e47) return [b.readUInt32BE(16), b.readUInt32BE(20)]
  const tipo = b.toString('latin1', 12, 16)
  if (tipo === 'VP8X') return [1 + b.readUIntLE(24, 3), 1 + b.readUIntLE(27, 3)]
  if (tipo === 'VP8L') return [1 + (b.readUInt32LE(21) & 0x3fff), 1 + ((b.readUInt32LE(21) >> 14) & 0x3fff)]
  return [b.readUInt16LE(26) & 0x3fff, b.readUInt16LE(28) & 0x3fff]
}

function inteiro(arquivo) {
  const b = readFileSync(arquivo)
  if (arquivo.endsWith('.webp')) return b.toString('latin1', 0, 4) === 'RIFF' && b.readUInt32LE(4) + 8 === b.length
  if (arquivo.endsWith('.woff2')) return b.toString('latin1', 0, 4) === 'wOF2' && b.readUInt32BE(8) === b.length
  if (arquivo.endsWith('.png')) return b.length > 20 && b.toString('latin1', b.length - 8, b.length - 4) === 'IEND'
  return b.length > 0
}

const erroDe = (codigo) => {
  try {
    new Script(codigo)
  } catch (erro) {
    return erro.message
  }
}

function foraDoPar(html) {
  const abertas = []
  const sozinhas = /^(area|base|br|col|embed|hr|img|input|link|meta|source|track|wbr)$/
  const limpo = html.replace(/<!--[\s\S]*?-->/g, '').replace(/(<(script|style)\b[^>]*>)[\s\S]*?(<\/\2>)/g, '$1$3')
  for (const [, fecha, tag, resto] of limpo.matchAll(/<(\/?)([a-z][a-z0-9]*)\b((?:"[^"]*"|'[^']*'|[^'">])*)>/gi)) {
    if (fecha) {
      const aberta = abertas.pop()
      if (aberta !== tag) return [`</${tag}> fecha <${aberta ?? 'nada'}>`]
    } else if (!sozinhas.test(tag) && !resto.endsWith('/')) abertas.push(tag)
  }
  return abertas.map((tag) => `<${tag}> sem fechar`)
}

function leTags(html) {
  return [...html.matchAll(/<([a-z][a-z0-9]*)\b((?:"[^"]*"|'[^']*'|[^'">])*)>/g)].map(([, tag, resto]) => ({
    tag,
    ...Object.fromEntries([...resto.matchAll(/([\w:-]+)(?:="([^"]*)")?/g)].map((m) => [m[1], m[2] ?? '']))
  }))
}

const chaves = Object.fromEntries(Object.entries(idiomas).map(([idioma, textos]) => [idioma, Object.keys(textos)]))
nenhum('mesmas chaves de texto nos dois idiomas', [
  ...chaves.en.filter((chave) => !chaves['pt-BR'].includes(chave)).map((chave) => `falta ${chave} em pt-BR`),
  ...chaves['pt-BR'].filter((chave) => !chaves.en.includes(chave)).map((chave) => `falta ${chave} em en`)
])
nenhum('nenhum texto vazio', Object.entries(idiomas).flatMap(([idioma, textos]) => Object.keys(textos).filter((chave) => !textos[chave].trim() && !['pasta', 'base'].includes(chave)).map((chave) => `${chave} em ${idioma}`)))
nenhum('todo desenho esta inteiro', readdirSync(join(raiz, 'site', 'desenhos')).filter((nome) => !/^<svg [\s\S]*<(path|rect)\b[\s\S]*<\/svg>$/.test(le('site', 'desenhos', nome).trim())))
nenhum('todo arquivo publicado esta inteiro', [...publicados].filter((nome) => /\.\w+$/.test(nome) && !inteiro(dentro(nome))))

const paginas = {}
for (const [idioma, textos] of Object.entries(idiomas)) {
  const caminho = `${textos.pasta}index.html`
  check(`${idioma}: a pagina existe`, publicados.has(caminho), caminho)
  const html = readFileSync(dentro(caminho), 'utf8')
  paginas[caminho] = { html, tags: leTags(html), ids: [...html.matchAll(/ id="([^"]+)"/g)].map((m) => m[1]) }
}

const css = readFileSync(dentro('site.css'), 'utf8')
const usadosNoCss = [...css.matchAll(/url\(["']?([^"')]+)["']?\)/g)].map((m) => m[1])
nenhum('css: so usa arquivo do proprio site', [...usadosNoCss.filter((alvo) => !publicados.has(alvo)), ...(css.match(/@import[^;]*/g) ?? [])])

const regras = css.replace(/\/\*[\s\S]*?\*\//g, '').replace(/"[^"]*"|'[^']*'/g, '')
let abertas = 0
const sobra = [...regras].some((letra) => (abertas += letra === '{' ? 1 : letra === '}' ? -1 : 0) < 0)
check('css: tem regras e toda chave fecha', regras.includes('{') && !sobra && !abertas, abertas && `faltam ${abertas}`)

const js = readFileSync(dentro('site.mjs'), 'utf8')
const doNode = spawnSync(process.execPath, ['--check', dentro('site.mjs')], { encoding: 'utf8' })
check('js: sem erro de sintaxe', doNode.status === 0, doNode.stderr.match(/^\w*Error: .*/m)?.[0])
const seletores = [...js.matchAll(/(?:acha|querySelectorAll)\('([^']+)'\)/g)].map((m) => m[1])
nenhum('js: nao busca nada fora', js.match(/\bfetch\b|XMLHttpRequest|sendBeacon|WebSocket|\bimport\b|https?:\/\//g) ?? [])

for (const [idioma, textos] of Object.entries(idiomas)) {
  const caminho = `${textos.pasta}index.html`
  const { html, tags, ids } = paginas[caminho]
  const de = (tag) => tags.filter((t) => t.tag === tag)
  const guia = le(guias[idioma])

  nenhum(`${idioma}: nenhum id repetido`, ids.filter((id, i) => ids.indexOf(id) !== i))
  nenhum(`${idioma}: toda tag fecha`, foraDoPar(html))
  nenhum(`${idioma}: script da pagina sem erro de sintaxe`, [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => erroDe(m[1])).filter(Boolean))

  const classes = new Set(tags.flatMap((t) => (t.class ?? '').split(/\s+/)))
  nenhum(`${idioma}: tudo que o js procura existe na pagina`, seletores.filter((seletor) => seletor.split(' ').some((parte) =>
    parte.startsWith('#') ? !ids.includes(parte.slice(1)) : parte.startsWith('.') ? !classes.has(parte.slice(1)) : !de(parte).length
  )))

  const internos = [
    ...de('a').map((t) => t.href),
    ...de('link').filter((t) => !['canonical', 'alternate'].includes(t.rel)).map((t) => t.href),
    ...de('img').map((t) => t.src),
    ...de('source').map((t) => t.srcset),
    ...de('script').filter((t) => 'src' in t).map((t) => t.src),
    ...[...html.matchAll(/url\(([^)]+)\)/g)].map((m) => m[1])
  ].filter((alvo) => !/^https?:/.test(alvo))
  nenhum(`${idioma}: links e imagens de dentro existem`, internos.filter((alvo) => {
    const [arquivo, ancora] = alvo.split('#')
    let destino = arquivo ? posix.join(textos.pasta, arquivo) : caminho
    if (destino.endsWith('/')) destino = posix.join(destino, 'index.html')
    return !publicados.has(destino) || (Boolean(ancora) && !paginas[destino]?.ids.includes(ancora))
  }))

  nenhum(`${idioma}: nada vem de outro dominio`, tags.flatMap(({ tag, ...atributos }) => {
    if (tag === 'a') return []
    return Object.values(atributos).filter((valor) => /(^|[\s(])(https?:)?\/\//.test(valor) && !(['link', 'meta'].includes(tag) && valor.startsWith(url)))
  }))

  nenhum(`${idioma}: imagens com texto e na proporcao certa`, [...de('img'), ...de('source')].filter((t) => {
    const imagem = posix.join(textos.pasta, t.src ?? t.srcset)
    return (t.tag === 'img' && !t.alt) || !publicados.has(imagem) || tamanho(dentro(imagem)).join() !== [t.width, t.height].join()
  }).map((t) => t.src ?? t.srcset))

  const link = (rel, hreflang) => de('link').find((t) => t.rel === rel && t.hreflang === hreflang)?.href
  const meta = (nome) => de('meta').find((t) => [t.name, t.property].includes(nome))?.content
  check(`${idioma}: lang, titulo e descricao`, de('html')[0].lang === idioma && html.includes(`<title>${textos.titulo}</title>`) && meta('description') === textos.descricao)
  check(`${idioma}: titulo, texto e endereco ao compartilhar`, meta('og:title') === textos.titulo && meta('og:description') === textos.descricao && meta('og:url') === url + textos.pasta)
  check(`${idioma}: canonical e hreflang`, link('canonical') === url + textos.pasta && link('alternate', 'en') === url && link('alternate', 'pt-BR') === `${url}pt-BR/` && link('alternate', 'x-default') === url)
  const social = meta('og:image').replace(url, '')
  check(`${idioma}: imagem de compartilhamento`, publicados.has(social) && tamanho(dentro(social)).join() === [meta('og:image:width'), meta('og:image:height')].join(), meta('og:image'))
  nenhum(`${idioma}: sem JavaScript, nenhum botao morto aparece`, de('button').filter((t) => !('hidden' in t)).map((t) => t.id || t.class))

  check(`${idioma}: o ${guias[idioma]} leva para o site`, guia.includes(`href="${url}${textos.pasta}"`), url + textos.pasta)

  const sufixo = idioma === 'en' ? '' : `.${idioma}`
  nenhum(`${idioma}: a demonstracao esta no idioma da pagina`, internos.map((alvo) => posix.basename(alvo)).filter((nome) => nome.startsWith('demo') && !['demo', 'demo-parada', 'demo-cel', 'demo-cel-parada'].some((parte) => nome === `${parte}${sufixo}.webp`)))
  const saidas = de('a').map((t) => t.href).filter((alvo) => /^https?:/.test(alvo))
  nenhum(`${idioma}: links do GitHub ficam neste repositorio e neste idioma`, saidas.filter((alvo) => alvo.startsWith('https://github.com/')).filter((alvo) => {
    const doRepositorio = alvo === repositorio || ['/', '#'].includes(alvo.replace(repositorio, '')[0])
    const outroGuia = Object.values(guias).some((nome) => nome !== guias[idioma] && alvo.includes(`/${nome}`))
    return !doRepositorio || outroGuia || (idioma !== 'en' && alvo.endsWith('#readme'))
  }))
  check(`${idioma}: leva ao outro idioma`, de('a').some((t) => t.id === 'idioma' && t.hreflang && t.hreflang !== idioma && posix.join('/', textos.pasta, t.href) === posix.join('/', idiomas[t.hreflang]?.pasta ?? '?')))

  const comandos = [...html.matchAll(/<pre\b[^>]*>([\s\S]*?)<\/pre>/g)].map((m) => semTags(m[1]))
  const doGuia = blocos(guia)
  nenhum(`${idioma}: todo terminal tem o seu botao de copiar`, [...html.matchAll(/<pre\b([^>]*)>[\s\S]*?<\/pre>(<button class="copiar"[^>]*>[^<]+<\/button>)?/g)].filter(([, atributos, botao]) => {
    const id = atributos.match(/ id="([^"]+)"/)?.[1]
    return !id || !botao?.includes(`aria-describedby="${id}"`)
  }).map(([, atributos]) => atributos.trim() || '<pre>'))
  check(`${idioma}: tem os comandos de instalar`, comandos.some((bloco) => bloco.includes('git clone')) && comandos.some((bloco) => bloco.includes('winget')))
  nenhum(`${idioma}: comandos iguais aos do ${guias[idioma]}`, comandos.filter((bloco) => !doGuia.includes(bloco)))
  nenhum(`${idioma}: requisitos iguais aos do ${guias[idioma]}`, ['requisitoClaude', 'requisitoGit', 'requisitoNode', 'requisitoPython'].filter((chave) => {
    const [, destino, nome] = textos[chave].match(/<a href="([^"]+)">([^<]+)<\/a>/)
    return !guia.includes(`[${nome}](${destino})`)
  }))

  nenhum(`${idioma}: links para o repositorio existem`, de('a').map((t) => t.href).filter((alvo) => alvo.startsWith(`${repositorio}/blob/main/`)).filter((alvo) => {
    const [arquivo, ancora] = decodeURIComponent(alvo.slice(`${repositorio}/blob/main/`.length)).split('#')
    return !readdirSync(raiz).includes(arquivo) || (Boolean(ancora) && !ancoras(le(arquivo)).includes(ancora))
  }))
}

const escritos = {
  ...Object.fromEntries(Object.entries(paginas).map(([caminho, { html }]) => [caminho, html])),
  ...Object.fromEntries(['textos.mjs', 'pagina.html', 'site.css', 'site.mjs', 'monta.mjs'].map((nome) => [`site/${nome}`, le('site', nome)]))
}
nenhum('nenhum travessao longo', Object.keys(escritos).filter((nome) => /\u2014|&mdash;|&#8212;|&#x2014;/i.test(escritos[nome])))
nenhum('nenhum e-mail alem do de exemplo', Object.entries(escritos).flatMap(([nome, texto]) => (texto.match(/[\w.+-]+@[\w-]+(\.[\w-]+)+/g) ?? []).filter((email) => email !== 'contato@lucas-lima.dev').map((email) => `${nome}: ${email}`)))

console.log(results.join('\n'))
const falhas = results.filter((r) => r.startsWith('FALHOU')).length
console.log(`\n${results.length - falhas}/${results.length} passaram`)
process.exit(falhas ? 1 : 0)
