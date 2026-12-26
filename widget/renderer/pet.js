const SVGNS = 'http://www.w3.org/2000/svg'
const el = (id) => document.getElementById(id)
// Nome de branch, de pasta e apelido vem de fora: entram na tela como texto.
const esc = (v) => String(v == null ? '' : v).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)

// Claude pixel-art sprite
const SPRITE = [
  '.########.',
  '.########.',
  '##########',
  '###o##o###',
  '##########',
  '.########.',
  '.########.',
  '.#.#..#.#.',
  '.#.#..#.#.',
]

;(function buildPixel() {
  const body = el('body')
  const eyes = el('eyes')
  const C = 10
  SPRITE.forEach((row, r) => {
    for (let c = 0; c < row.length; c++) {
      const ch = row[c]
      if (ch === '.') continue
      const rect = document.createElementNS(SVGNS, 'rect')
      rect.setAttribute('x', c * C)
      rect.setAttribute('y', r * C)
      rect.setAttribute('width', C)
      rect.setAttribute('height', C)
      body.appendChild(rect)
      if (ch === 'o') {
        const eye = document.createElementNS(SVGNS, 'rect')
        eye.setAttribute('x', c * C)
        eye.setAttribute('y', r * C)
        eye.setAttribute('width', C)
        eye.setAttribute('height', C)
        eyes.appendChild(eye)
      }
    }
  })
})()

// capivara de oculos, uma celula por bloco. 'o' e vazado (oculos, boca, vao
// entre as patas), 'f' e fumaca, que sobe sozinha.
const SPRITE_85 = [
  '...........###....##...........f....',
  '...........###...###............f...',
  '...........#############........f...',
  '............#############......f....',
  '............##############..........',
  '...........#################........',
  '..........###################..f....',
  '.......##......................f....',
  '.......########.......#....f........',
  '.......########....#..#.............',
  '.......#########......##......#.f...',
  '.......##########....####....##.f...',
  '......#######################.#..f..',
  '......#########################..f..',
  '.....##########################.f...',
  '....###########################.....',
  '....#######################.........',
  '...########################..#......',
  '...#########################..######',
  '...#################.########..#####',
  '...##################.........#.....',
  '...####################..........##.',
  '..#####################........#...#',
  '.######################.............',
  '.######################.............',
  '.######################.............',
  '.######################.............',
  '.######################.............',
  '.###################.###............',
  '.###################.###............',
  '.#############.#####.###............',
  '.#############..####..###...........',
  '###############..####.###...........',
  '.###############.####.###...........',
]

;(function buildCapivara() {
  const corpo = el('cap-corpo')
  const fumaca = el('cap-fumaca')
  if (!corpo) return
  SPRITE_85.forEach((linha, y) => {
    for (let x = 0; x < linha.length; x++) {
      const ch = linha[x]
      if (ch === '.' || ch === 'o') continue
      const r = document.createElementNS(SVGNS, 'rect')
      r.setAttribute('x', x)
      r.setAttribute('y', y)
      r.setAttribute('width', 1)
      r.setAttribute('height', 1)
      if (ch === 'f') {
        r.setAttribute('class', 'cap-f')
        r.style.animationDelay = `${(y * 0.18).toFixed(2)}s`
        fumaca.appendChild(r)
      } else {
        corpo.appendChild(r)
      }
    }
  })
})()

// hard hat (mechanic mode): pixel-art bitmap so it matches the pet's blocky look
;(function buildHat() {
  const g = el('hardhat')
  if (!g) return
  // L = highlight, Y = main, D = shadow rim, B = brim
  const HAT = [
    '.....YLLY.....',
    '...YYYLLYYY...',
    '..YYYYLLYYYY..',
    '.YYYYYLLYYYYY.',
    '.DDDDDDDDDDDD.',
    'BBBBBBBBBBBBBB',
  ]
  const COL = { L: '#ffe27a', Y: '#f5c518', D: '#d99a00', B: '#c98f14' }
  const C = 8 // cell size in svg units
  const cols = HAT[0].length
  const ox = 50 - (cols * C) / 2 // centered on the head (center x = 50)
  const oy = -24 // rises above the head, brim ends just over the eyes
  HAT.forEach((row, r) => {
    for (let c = 0; c < row.length; c++) {
      const ch = row[c]
      if (ch === '.') continue
      const rect = document.createElementNS(SVGNS, 'rect')
      rect.setAttribute('x', ox + c * C)
      rect.setAttribute('y', oy + r * C)
      rect.setAttribute('width', C)
      rect.setAttribute('height', C)
      rect.setAttribute('fill', COL[ch])
      g.appendChild(rect)
    }
  })
})()

// night scene backdrop (clouds, crescent moon, stars, dotted ground/sky)
;(function buildScene() {
  const s = el('scene')
  if (!s) return
  const add = (tag, attrs) => {
    const e = document.createElementNS(SVGNS, tag)
    for (const k in attrs) e.setAttribute(k, attrs[k])
    s.appendChild(e)
  }
  // dotted top + bottom (sky + ground)
  for (let x = 4; x <= 212; x += 9) {
    add('circle', { cx: x, cy: 6, r: 1.3, fill: '#fff', 'fill-opacity': 0.85 })
    add('circle', { cx: x, cy: 130, r: 1.3, fill: '#fff', 'fill-opacity': 0.85 })
  }
  // clouds (blocky, dark gray)
  const cloud = (x, y, b, m, t) => {
    add('rect', { x: x + 12, y: y, width: t, height: 9, fill: '#3a3a3a' })
    add('rect', { x: x + 5, y: y + 7, width: m, height: 9, fill: '#3a3a3a' })
    add('rect', { x: x, y: y + 14, width: b, height: 10, fill: '#3a3a3a' })
  }
  cloud(16, 10, 58, 42, 22)
  cloud(120, 50, 40, 28, 15)
  // stars (small plus)
  const star = (x, y) => {
    add('rect', { x: x - 3, y: y - 0.7, width: 6, height: 1.4, fill: '#d8d8d8' })
    add('rect', { x: x - 0.7, y: y - 3, width: 1.4, height: 6, fill: '#d8d8d8' })
  }
  ;[
    [100, 16],
    [60, 22],
    [150, 100],
    [196, 56],
    [205, 98],
    [128, 26],
    [182, 22],
    [202, 14],
  ].forEach(([x, y]) => {
    star(x, y)
  })
})()

// reading mode: the doc's filename slowly cycles through project docs, since
// it's a Claude app "reading" different files (a gentle fade between names)
const NOMES_DOC = [
  'README.md',
  'ARCHITECTURE.md',
  'api.md',
  'AUTH.md',
  'MIGRATION.md',
  'CONTRIBUTING.md',
  'usage.md',
  'config.md',
]
let nomeDoc = 0
function trocaNomeDoDoc() {
  const node = el('dc-fname')
  const corpo = document.body.classList
  const aparece = corpo.contains('act-reading') && !corpo.contains('collapsed') && !corpo.contains('cena-on')
  if (!node || document.hidden || !aparece) return
  node.style.opacity = '0'
  setTimeout(() => {
    nomeDoc = (nomeDoc + 1) % NOMES_DOC.length
    node.textContent = NOMES_DOC[nomeDoc]
    node.style.opacity = '1'
  }, 260)
}
setInterval(trocaNomeDoDoc, 3800)

// cenas: desenha as faixas da cena escolhida e diz qual serve pra hora atual
let cenaAtual = null
function desenhaCena(nome) {
  const svg = el('cena')
  if (cenaAtual === nome) return
  cenaAtual = nome
  for (const a of svg.getAnimations({ subtree: true })) a.cancel()
  svg.innerHTML = ''
  const c = CENAS[nome]
  if (!c) return
  svg.setAttribute('viewBox', `0 0 ${c.largura} ${c.altura}`)
  // paisagem (night, day) ocupa a largura; personagem (working, sleeping) tem
  // tamanho de bicho, senao fica gigante e estourando o palco
  const ehPaisagem = c.largura / c.altura >= 2
  svg.classList.toggle('paisagem', ehPaisagem)
  document.body.classList.toggle('cena-paisagem', ehPaisagem)
  const frag = document.createDocumentFragment()
  for (const [grupo, pedacos] of Object.entries(c.grupos)) {
    const g = document.createElementNS(SVGNS, 'g')
    g.setAttribute('class', `cg-${grupo}`)
    pedacos.forEach((pedaco, i) => {
      // cada pedaco e um elemento so: assim estrela, zzz e nuvem podem piscar
      // ou boiar em tempos diferentes
      const p = document.createElementNS(SVGNS, 'g')
      p.style.animationDelay = `${((i * 0.37) % 2.2).toFixed(2)}s`
      for (const [y, x, larg] of pedaco) {
        const r = document.createElementNS(SVGNS, 'rect')
        r.setAttribute('x', x)
        r.setAttribute('y', y)
        r.setAttribute('width', larg)
        r.setAttribute('height', 1)
        p.appendChild(r)
      }
      g.appendChild(p)
    })
    frag.appendChild(g)
  }
  // cada olho e um vazio no desenho: tapa o vazio com a cor do corpo e poe uma
  // pupila por cima, que e o que anda atras do cursor. De frente sao dois, e os
  // dois piscam juntos.
  if (c.olhos && c.olhos.length) {
    const g = document.createElementNS(SVGNS, 'g')
    g.setAttribute('class', 'cg-olho')
    for (const [bx, by, bw, bh] of c.olhos) {
      // a orbita cresce meia celula pra cada lado e a pupila ocupa quase toda
      // ela: no tamanho que o bicho aparece, um olho pequeno some
      const ox = bx - 0.6
      const oy = by - 0.6
      const ow = bw + 1.2
      const oh = bh + 1.2
      const fundo = document.createElementNS(SVGNS, 'rect')
      fundo.setAttribute('x', ox)
      fundo.setAttribute('y', oy)
      fundo.setAttribute('width', ow)
      fundo.setAttribute('height', oh)
      fundo.setAttribute('class', 'olho-fundo')
      const piscar = document.createElementNS(SVGNS, 'g')
      piscar.setAttribute('class', 'olho-piscar')
      piscar.style.transformOrigin = `${(ox + ow / 2).toFixed(2)}px ${(oy + oh / 2).toFixed(2)}px`
      const pupila = document.createElementNS(SVGNS, 'rect')
      pupila.setAttribute('x', (ox + ow * 0.12).toFixed(2))
      pupila.setAttribute('y', (oy + oh * 0.12).toFixed(2))
      pupila.setAttribute('width', (ow * 0.76).toFixed(2))
      pupila.setAttribute('height', (oh * 0.76).toFixed(2))
      pupila.setAttribute('class', 'olho-pupila')
      piscar.appendChild(pupila)
      g.appendChild(fundo)
      g.appendChild(piscar)
    }
    frag.appendChild(g)
  }
  // oculos escuros: o vao ja e o proprio vidro, entao o reflexo e uma faixa
  // clara recortada no formato dele, atravessando de tempos em tempos
  if (c.vidro && c.vidro.length) {
    const id = `vidro-${nome}`
    const defs = document.createElementNS(SVGNS, 'defs')
    const recorte = document.createElementNS(SVGNS, 'clipPath')
    recorte.setAttribute('id', id)
    let x0 = Infinity
    let x1 = -Infinity
    let y0 = Infinity
    let y1 = -Infinity
    for (const [y, x, larg] of c.vidro) {
      const r = document.createElementNS(SVGNS, 'rect')
      r.setAttribute('x', x)
      r.setAttribute('y', y)
      r.setAttribute('width', larg)
      r.setAttribute('height', 1)
      recorte.appendChild(r)
      x0 = Math.min(x0, x)
      x1 = Math.max(x1, x + larg)
      y0 = Math.min(y0, y)
      y1 = Math.max(y1, y + 1)
    }
    defs.appendChild(recorte)
    frag.appendChild(defs)
    const g = document.createElementNS(SVGNS, 'g')
    g.setAttribute('class', 'cg-vidro')
    g.setAttribute('clip-path', `url(#${id})`)
    const brilho = document.createElementNS(SVGNS, 'rect')
    brilho.setAttribute('class', 'vidro-brilho')
    brilho.setAttribute('x', (x0 - 2.4).toFixed(2))
    brilho.setAttribute('y', (y0 - 0.5).toFixed(2))
    brilho.setAttribute('width', 1.6)
    brilho.setAttribute('height', (y1 - y0 + 1).toFixed(2))
    brilho.style.setProperty('--vidro-fim', `${(x1 - x0 + 4).toFixed(2)}px`)
    g.appendChild(brilho)
    frag.appendChild(g)
  }
  if (c.boca) {
    const [mx, my] = c.boca
    const g = document.createElementNS(SVGNS, 'g')
    g.setAttribute('class', 'cg-boca')
    const fundo = document.createElementNS(SVGNS, 'rect')
    fundo.setAttribute('x', mx - 0.8)
    fundo.setAttribute('y', my - 0.8)
    fundo.setAttribute('width', 2.6)
    fundo.setAttribute('height', 2.6)
    fundo.setAttribute('class', 'boca-fundo')
    const vao = document.createElementNS(SVGNS, 'rect')
    vao.setAttribute('x', mx - 0.5)
    vao.setAttribute('y', my - 0.1)
    vao.setAttribute('width', 2)
    vao.setAttribute('height', 1)
    vao.setAttribute('class', 'boca-vao')
    vao.style.transformOrigin = `${mx + 0.5}px ${my + 0.4}px`
    g.appendChild(fundo)
    g.appendChild(vao)
    frag.appendChild(g)
  }
  // buracos com vida propria (lagrima escorrendo, olho rodopiando): o vazio e
  // tapado com a cor do corpo e redesenhado por cima, dentro de um grupo que
  // pode andar sem arrastar o resto do bicho
  if (c.vivos && c.vivos.length) {
    const porGrupo = new Map()
    for (const v of c.vivos) {
      const remendo = document.createElementNS(SVGNS, 'rect')
      remendo.setAttribute('x', v.c[0] - 0.2)
      remendo.setAttribute('y', v.c[1] - 0.2)
      remendo.setAttribute('width', v.c[2] + 0.4)
      remendo.setAttribute('height', v.c[3] + 0.4)
      frag.appendChild(remendo)
      const p = document.createElementNS(SVGNS, 'g')
      for (const [y, x, larg] of v.f) {
        const r = document.createElementNS(SVGNS, 'rect')
        r.setAttribute('x', x)
        r.setAttribute('y', y)
        r.setAttribute('width', larg)
        r.setAttribute('height', 1)
        r.setAttribute('class', 'vivo-vao')
        p.appendChild(r)
      }
      if (!porGrupo.has(v.g)) porGrupo.set(v.g, [])
      porGrupo.get(v.g).push(p)
    }
    for (const [nomeGrupo, pedacos] of porGrupo) {
      const g = document.createElementNS(SVGNS, 'g')
      g.setAttribute('class', `cg-${nomeGrupo}`)
      pedacos.forEach((p, i) => {
        p.style.animationDelay = `${(i * 0.45).toFixed(2)}s`
        g.appendChild(p)
      })
      frag.appendChild(g)
    }
  }
  svg.appendChild(frag)
}

// onde a moeda tem que chegar: a boca do desenho que estiver na tela,
// convertida pra coordenada da area onde as moedas voam
function pontoDaBoca() {
  const c = CENAS[cenaAtual]
  const svg = el('cena')
  const zona = el('dropzone')
  if (!c || !c.boca || !document.body.classList.contains('cena-on')) return [MOUTH_X, MOUTH_Y]
  const rs = svg.getBoundingClientRect()
  const rz = zona.getBoundingClientRect()
  if (!rs.width || !rz.width) return [MOUTH_X, MOUTH_Y]
  // o desenho e centralizado dentro do svg pelo preserveAspectRatio
  const escala = Math.min(rs.width / c.largura, rs.height / c.altura)
  const ox = rs.left + (rs.width - c.largura * escala) / 2
  const oy = rs.top + (rs.height - c.altura * escala) / 2
  const px = ox + (c.boca[0] + 0.5) * escala
  const py = oy + (c.boca[1] + 0.5) * escala
  return [((px - rz.left) / rz.width) * 86, ((py - rz.top) / rz.height) * 77]
}
// de dia o sol, de noite a lua — pela hora de quem esta olhando
function cenaDaHora() {
  const h = new Date().getHours()
  return h >= 6 && h < 18 ? 'day' : 'night'
}

// helpers
function fmtTokens(t) {
  t = t || 0
  if (t >= 1e9) return `${(t / 1e9).toFixed(2)}B`
  if (t >= 1e6) return `${(t / 1e6).toFixed(1)}M`
  if (t >= 1e3) return `${(t / 1e3).toFixed(1)}k`
  return String(t)
}
function fmtReset(ms) {
  if (!ms || ms <= 0) return 'now'
  const h = Math.floor(ms / 3600000)
  const m = Math.floor((ms % 3600000) / 60000)
  return h > 0 ? `${h}h ${m}m` : `${m}m`
}
function setState(name) {
  const b = document.body
  ;[...b.classList].forEach((c) => {
    if (c.startsWith('state-')) b.classList.remove(c)
  })
  b.classList.add(`state-${name}`)
}

// coins (Claude "eating" tokens) — arc in, spin, get gulped with a crumb pop
const W = 86
const H = 77
const MOUTH_X = 43
const MOUTH_Y = 46

function spawnCoin() {
  const zone = el('dropzone')
  const coin = document.createElement('div')
  coin.className = 'coin'
  const sz = 6 + Math.random() * 3
  coin.style.width = coin.style.height = `${sz.toFixed(1)}px`

  const side = Math.floor(Math.random() * 4)
  let x, y
  if (side === 0) {
    x = Math.random() * W
    y = -10
  } else if (side === 1) {
    x = W + 10
    y = Math.random() * H * 0.7
  } else if (side === 2) {
    x = Math.random() * W
    y = H + 10
  } else {
    x = -10
    y = Math.random() * H * 0.7
  }
  coin.style.left = `${x}px`
  coin.style.top = `${y}px`
  zone.appendChild(coin)

  const [bocaX, bocaY] = pontoDaBoca()
  const dx = bocaX - x
  const dy = bocaY - y
  // perpendicular offset -> curved arc toward the mouth
  const mxo = dx * 0.5 - dy * 0.18
  const myo = dy * 0.5 + dx * 0.18
  const rot = (Math.random() * 2 - 1) * 320
  const anim = coin.animate(
    [
      { transform: 'translate(0,0) scale(0.7) rotate(0deg)', opacity: 0.95 },
      {
        transform: `translate(${mxo}px,${myo}px) scale(1) rotate(${(rot * 0.6).toFixed(0)}deg)`,
        opacity: 1,
        offset: 0.55,
      },
      {
        transform: `translate(${dx}px,${dy}px) scale(0.2) rotate(${rot.toFixed(0)}deg)`,
        opacity: 0,
      },
    ],
    { duration: 780 + Math.random() * 320, easing: 'cubic-bezier(0.45,0,0.55,1)' },
  )
  anim.onfinish = () => {
    coin.remove()
    popCrumbs()
    chomp() // mouth opens to eat it
    nibble() // tiny gulp reaction
  }
}

// the mouth opens and snaps shut on each token
function chomp() {
  const vao = document.querySelector('#cena .boca-vao')
  if (vao) {
    vao.animate(
      [{ transform: 'scaleY(0.2)' }, { transform: 'scaleY(1)', offset: 0.4 }, { transform: 'scaleY(0.2)' }],
      { duration: 240, easing: 'ease-in-out' },
    )
  }
  el('mouth').animate(
    [
      { transform: 'scaleY(0.1)' },
      { transform: 'scaleY(1)', offset: 0.4 },
      { transform: 'scaleY(0.1)' },
    ],
    { duration: 240, easing: 'ease-in-out' },
  )
}

// quick squash of the whole pet on each gulp (doesn't fight the hop on #claude)
function nibble() {
  if (document.body.classList.contains('cena-on')) {
    const cena = el('cena')
    const mola = cena.animate(
      [{ transform: 'scale(1,1)' }, { transform: 'scale(1.05,0.95)', offset: 0.5 }, { transform: 'scale(1,1)' }],
      { duration: 200, easing: 'ease' },
    )
    mola.onfinish = () => mola.cancel()
  }
  el('pet').animate(
    [
      { transform: 'scale(1, 1)' },
      { transform: 'scale(1.06, 0.94)', offset: 0.5 },
      { transform: 'scale(1, 1)' },
    ],
    { duration: 200, easing: 'ease' },
  )
}

// poke reaction: bouncy squish + little hearts floating up
function popHearts() {
  const zone = el('dropzone')
  const n = 5
  for (let i = 0; i < n; i++) {
    const h = document.createElement('div')
    h.className = 'heart'
    h.textContent = '♥'
    // spread across lanes along the width + a little jitter
    const baseX = 14 + i * 15 + (Math.random() * 6 - 3)
    h.style.left = `${baseX.toFixed(0)}px`
    h.style.top = `${(14 + Math.random() * 12).toFixed(0)}px`
    zone.appendChild(h)
    // fan outward from the center
    const dx = (baseX - 43) * 0.55 + (Math.random() * 8 - 4)
    const a = h.animate(
      [
        { transform: 'translate(0, 8px) scale(0.4)', opacity: 0 },
        {
          transform: `translate(${(dx * 0.5).toFixed(1)}px, -12px) scale(1.3)`,
          opacity: 1,
          offset: 0.3,
        },
        { transform: `translate(${dx.toFixed(1)}px, -48px) scale(0.85)`, opacity: 0 },
      ],
      { duration: 1100 + Math.random() * 350, easing: 'ease-out', delay: i * 120 },
    )
    a.onfinish = () => h.remove()
  }
}
function pokePet() {
  oneShot('poke', 850)
  popHearts()
}

function popCrumbs() {
  const zone = el('dropzone')
  for (let i = 0; i < 3; i++) {
    const c = document.createElement('div')
    c.className = 'crumb'
    c.style.left = `${MOUTH_X}px`
    c.style.top = `${MOUTH_Y}px`
    zone.appendChild(c)
    const ang = Math.random() * Math.PI * 2
    const d = 5 + Math.random() * 8
    const a = c.animate(
      [
        { transform: 'translate(0,0) scale(1)', opacity: 0.9 },
        {
          transform: `translate(${(Math.cos(ang) * d).toFixed(1)}px, ${(Math.sin(ang) * d - 4).toFixed(1)}px) scale(0.2)`,
          opacity: 0,
        },
      ],
      { duration: 240 + Math.random() * 160, easing: 'ease-out' },
    )
    a.onfinish = () => c.remove()
  }
}

// continuous stream while working; faster when burning more tokens/min
let eatTimer = null
let eating = false
let currentRate = 0
function eatInterval() {
  return Math.max(750, 1700 - Math.min(850, currentRate / 2600))
}
function startEating() {
  stopEating()
  const loop = () => {
    if (document.hidden) {
      eatTimer = null
      return
    }
    spawnCoin()
    eatTimer = setTimeout(loop, eatInterval())
  }
  loop()
}
function stopEating() {
  if (eatTimer) clearTimeout(eatTimer)
  eatTimer = null
}

// 30-day map
function renderHeat(days) {
  const row = el('heat-row')
  row.innerHTML = ''
  const max = Math.max(1, ...days)
  days.forEach((v, i) => {
    const sq = document.createElement('div')
    let lv = 0
    if (v > 0) {
      const r = v / max
      lv = r < 0.3 ? 1 : r < 0.6 ? 2 : r < 0.85 ? 3 : 4
    }
    sq.className = `sq${lv ? ` lv${lv}` : ''}`
    const daysAgo = days.length - 1 - i
    sq.title = `${daysAgo === 0 ? 'hoje' : `${daysAgo}d atrás`} · ${fmtTokens(v)} tokens`
    row.appendChild(sq)
  })
}

// by model (7 days): tokens gastos e, quando a conta reporta limite proprio
// daquele modelo (Fable, por exemplo), o quanto ja foi desse limite
let limitesPorModelo = []
// contas como estao agora: e o que diz se ainda ha pra onde trocar
let contasAgora = []
let loginForaDaLista = false
function limiteDe(rotulo) {
  const alvo = String(rotulo).toLowerCase()
  const m = limitesPorModelo.find((x) => alvo.startsWith(String(x.name).toLowerCase()))
  return m ? Math.round(m.pct) : null
}
function renderModels(list) {
  const box = el('bymodel-list')
  box.innerHTML = ''
  const top = list.slice(0, 4)
  const vistos = new Set(top.map((m) => String(m.label).toLowerCase().split(' ')[0]))
  const semUso = limitesPorModelo
    .filter((x) => !vistos.has(String(x.name).toLowerCase()))
    .map((x) => ({ label: x.name, tokens: 0 }))
  const linhas = [...top, ...semUso]
  const max = Math.max(1, ...linhas.map((m) => m.tokens))
  for (const m of linhas) {
    const lim = limiteDe(m.label)
    const row = document.createElement('div')
    row.className = 'mrow'
    row.innerHTML =
      `<span class="mname">${esc(m.label)}</span>` +
      `<span class="mbar"><i style="width:${(m.tokens / max) * 100}%"></i></span>` +
      `<span class="mval">${m.tokens ? fmtTokens(m.tokens) : '—'}</span>` +
      (lim != null ? `<span class="mlim${lim >= 80 ? ' high' : ''}">${lim}%</span>` : '<span class="mlim"></span>')
    box.appendChild(row)
  }
  if (!linhas.length) {
    box.innerHTML = '<div class="mrow" style="opacity:.5">sem atividade</div>'
  }
}

// contas do claude-swap
const USO_VELHO_MS = 7 * 60000
const USO_VELHO_ESGOTADO_MS = 11 * 60000
function fmtAge(ms) {
  if (ms == null) return ''
  const m = Math.round(ms / 60000)
  if (m < 1) return 'agora'
  if (m < 60) return `${m}min`
  const h = Math.floor(m / 60)
  return h < 24 ? `${h}h` : `${Math.floor(h / 24)}d`
}
// hora em que a janela zera, no fuso de quem esta olhando
function fmtHora(ms) {
  if (ms == null) return null
  const d = new Date(Date.now() + ms)
  const hora = d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' })
  const hoje = new Date()
  if (d.toDateString() === hoje.toDateString()) return hora
  return `${d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' })} ${hora}`
}
// status da conta, do mesmo cache que o painel do cswap le: token vivo, token
// que parou de responder, conta de castigo esperando ou leitura velha
const SAUDE = {
  ok: { curto: 'vivo', classe: 'boa' },
  morto: { curto: 'token morto', classe: 'ruim' },
  'sem-cred': { curto: 'sem credencial', classe: 'ruim' },
  erro: { curto: 'erro', classe: 'ruim' },
  espera: { curto: 'em espera', classe: 'meia' },
  velho: { curto: 'leitura antiga', classe: 'meia' },
  'sem-dado': { curto: 'sem leitura', classe: 'meia' },
}
function seloSaude(a) {
  const s = SAUDE[a.saude]
  if (!s) return ''
  return `<span class="saude ${s.classe}" title="${esc(a.saudeTexto)}">${s.curto}</span>`
}
function pctCell(w) {
  if (!w) return '<span class="acs-pct off">—</span>'
  const p = Math.round(w.pct)
  return `<span class="acs-pct${p >= 80 ? ' high' : ''}">${p}%</span>`
}
function metricaHtml(rotulo, w, destaque) {
  const pct = w ? Math.round(w.pct) : null
  const quando = w && w.resetMs != null ? fmtHora(w.resetMs) : null
  const falta = w && w.resetMs != null && w.resetMs < 24 * 3600000 ? fmtReset(w.resetMs) : null
  return (
    `<div class="acs-m${destaque ? ' modelo' : ''}">` +
    `<span class="acs-lbl">${esc(rotulo)}</span>` +
    `<span class="acs-bar"><i style="width:${pct != null ? Math.min(100, pct) : 0}%"></i></span>` +
    (pct != null
      ? `<span class="acs-pct${pct >= 80 ? ' high' : ''}">${pct}%</span>`
      : '<span class="acs-pct off">—</span>') +
    `<span class="acs-when">${quando ? (falta ? `${quando} · ${falta}` : quando) : ''}</span>` +
    `</div>`
  )
}
const SEM_PORCENTAGEM = {
  programa: {
    titulo: 'Sem conta configurada',
    texto: 'Os tokens acima vêm dos seus logs. Para ver quanto do limite já foi, configure o gerenciador de contas.',
    botao: 'Como configurar',
    tela: 'menu',
  },
  contas: {
    titulo: 'Sem conta configurada',
    texto: 'Os tokens acima vêm dos seus logs. Para ver quanto do limite já foi, adicione a conta que você usa no Claude Code.',
    botao: 'Adicionar conta',
    tela: 'add',
  },
  desligadas: {
    titulo: 'Contas desligadas',
    texto: 'Os tokens acima vêm dos seus logs. Para ver quanto do limite já foi, marque "Várias contas" nas configurações.',
    botao: 'Abrir configurações',
    tela: 'configuracoes',
  },
  entrar: {
    titulo: 'Nenhuma conta em uso',
    texto: 'O Claude Code não está com nenhuma das contas guardadas aqui. Clique no nome de uma para entrar com ela.',
  },
  fora: {
    titulo: 'Conta em uso fora da lista',
    texto: 'A conta que está no Claude Code ainda não foi guardada aqui. Adicione antes de trocar, senão vai precisar logar nela de novo.',
    botao: 'Adicionar conta',
    tela: 'add',
  },
  leitura: {
    titulo: 'Esperando a primeira leitura',
    texto: 'A conta está guardada, mas o uso dela ainda não foi lido. Costuma levar um minuto. Se demorar, o selo ao lado do nome diz o motivo.',
  },
}
function motivoSemPorcentagem() {
  if (currentConfig.cswap === false) return SEM_PORCENTAGEM.desligadas
  if (loginForaDaLista) return SEM_PORCENTAGEM.fora
  if (contasAgora.length) return contasAgora.some((a) => a.active) ? SEM_PORCENTAGEM.leitura : SEM_PORCENTAGEM.entrar
  return swapState && swapState.present ? SEM_PORCENTAGEM.contas : SEM_PORCENTAGEM.programa
}
function renderSemPorcentagem() {
  const m = motivoSemPorcentagem()
  el('limits-vazio-tit').textContent = m.titulo
  el('limits-vazio-txt').textContent = m.texto
  el('limits-ajuda').textContent = m.botao || ''
  el('limits-ajuda').hidden = !m.botao
}
function renderAccounts(d) {
  const box = el('accounts-list')
  const wrap = el('accounts')
  const div = el('accounts-divider')
  const list = d && d.accounts ? d.accounts : []
  const erro = el('acs-erro')
  const deuErro = !!(d && d.erro)
  erro.textContent = deuErro ? `não deu pra ler as contas: ${d.erro}` : ''
  erro.hidden = !deuErro
  document.body.classList.toggle('cswap-on', list.length > 0)
  wrap.hidden = !list.length && !deuErro
  div.hidden = wrap.hidden
  contasAgora = list
  loginForaDaLista = !!(list.length && d.foraDaLista)
  renderSemPorcentagem()
  if (!list.length) {
    box.innerHTML = ''
    el('acs-age').textContent = ''
    limitesPorModelo = []
    renderMini(list, null)
    if (lastData) renderModels(lastData.byModel || [])
    return
  }
  let freshest = null
  box.innerHTML = ''
  for (const a of list) {
    if (a.ageMs != null && (freshest == null || a.ageMs < freshest)) freshest = a.ageMs
    const item = document.createElement('div')
    item.className = `acs-item${a.active ? ' active' : ''}${a.disabled ? ' off' : ''}`
    const name = a.alias || a.email.split('@')[0]
    item.title = `${a.email}${a.org ? ` · ${a.org}` : ''}${a.error ? ` · ${a.error}` : ''}`
    const modelos = (a.scoped || [])
      .map((m) => metricaHtml(m.name, { pct: m.pct, resetMs: m.resetMs != null ? m.resetMs : null }, true))
      .join('')
    item.innerHTML =
      `<div class="acs-row">` +
      `<span class="acs-dot"></span>` +
      `<span class="acs-name">${esc(name)}</span>` +
      (a.plano ? `<span class="plan-badge">${esc(a.plano)}</span>` : '') +
      seloSaude(a) +
      `</div>` +
      metricaHtml('5h', a.five) +
      metricaHtml('7d', a.seven) +
      modelos
    const cabecalho = item.querySelector('.acs-row')
    cabecalho.title = a.active ? 'conta em uso' : `usar ${name} agora`
    cabecalho.addEventListener('click', () => swapCall('switch', daConta(a)))
    item.addEventListener('contextmenu', (e) => {
      e.preventDefault()
      openCtx(a, e.clientX, e.clientY)
    })
    box.appendChild(item)
  }
  const ativa = list.find((a) => a.active)
  renderMini(list, ativa)
  limitesPorModelo = ativa && ativa.scoped ? ativa.scoped : []
  if (lastData) renderModels(lastData.byModel || [])
  const idade = ativa && ativa.ageMs != null ? ativa.ageMs : freshest
  const age = fmtAge(idade)
  const falhou = !!(ativa && ativa.error)
  const esgotada = !!(ativa && ativa.five && ativa.five.pct >= 100)
  const velho = !falhou && idade != null && idade > (esgotada ? USO_VELHO_ESGOTADO_MS : USO_VELHO_MS)
  const rotulo = el('acs-age')
  rotulo.textContent = age ? `uso · ${age}${falhou ? ' · falhou' : velho ? ' · sem atualizar' : ''}` : 'uso'
  rotulo.className = falhou ? 'erro' : velho ? 'velho' : ''
  rotulo.title = falhou
    ? `A última consulta do uso falhou (${ativa.error}). O número é o da última consulta boa; o cswap tenta de novo sozinho.`
    : velho
      ? 'O uso da conta ativa está sem atualizar há mais tempo que o normal (3 a 5 min): o cswap pode não estar conseguindo consultar.'
      : 'Uso da conta ativa. A Anthropic libera umas 30 consultas por hora, então o cswap atualiza a cada 3 a 5 min.'
}

// atividade da troca automatica, lida do log em tempo real
function renderLog(linhas) {
  const box = el('log-linhas')
  const bloco = el('log')
  const div = el('log-divider')
  const lista = Array.isArray(linhas) ? linhas : []
  bloco.hidden = !lista.length
  div.hidden = !lista.length
  if (!lista.length) {
    box.innerHTML = ''
    return
  }
  box.innerHTML = lista
    .slice(-60)
    .map(
      (l) =>
        `<div class="log-linha ${l.nivel === 'ERROR' ? 'erro' : l.nivel === 'WARNING' ? 'aviso' : ''}${
          l.daqui ? ' daqui' : ''
        }">` +
        `<span class="log-hora">${esc(l.dia ? `${l.dia} ` : '')}${esc(l.hora)}</span><span class="log-txt">${esc(l.texto)}</span></div>`,
    )
    .join('')
  box.scrollTop = box.scrollHeight
}
window.api.onLog((linhas) => {
  renderLog(linhas)
  fitSize()
})
el('log-head').addEventListener('click', () => {
  document.body.classList.toggle('log-open')
  el('log-linhas').scrollTop = el('log-linhas').scrollHeight
  fitSize()
})

const PAINEIS = ['settings-open', 'swap-open', 'git-open', 'capy-open']
let painelGuardado = null
function abrePainel(painel) {
  painelGuardado = null
  document.body.classList.remove('collapsed', ...PAINEIS)
  document.body.classList.add(painel)
  closeCtx()
}
function alternaCompacto() {
  const b = document.body.classList
  closeCtx()
  if (b.toggle('collapsed')) {
    painelGuardado = PAINEIS.find((p) => b.contains(p)) || null
    b.remove(...PAINEIS)
  } else if (painelGuardado) {
    b.add(painelGuardado)
    painelGuardado = null
  }
  aplicaCena(estadoAtual, atividadeAtual)
  fitSize()
}

// painel dos comandos do capybara
const CAPY_TITULOS = {
  menu: 'capybara',
  projetos: 'projetos e drift',
  memoria: 'memória',
  skills: 'skills',
  buscar: 'buscar',
  pastas: 'pastas do sync',
  manutencao: 'diagnóstico e manutenção',
}
let capyBusy = false
let capyRaizes = { scan: [], extras: [] }
function capyLog(msg, bad) {
  const n = el('capy-log')
  n.textContent = msg || ''
  n.classList.toggle('bad', !!bad)
}
function goCapy(view) {
  const alvo = CAPY_TITULOS[view] ? view : 'menu'
  for (const v of document.querySelectorAll('#capy-body .capy-view')) {
    v.classList.toggle('on', v.dataset.view === alvo)
  }
  el('capy-title').textContent = CAPY_TITULOS[alvo]
  el('capy-back').hidden = alvo === 'menu'
  el('capy-out').hidden = true
  el('capy-lista').hidden = true
  capyLog('')
  fitSize()
}
async function capyCall(action, payload) {
  if (capyBusy) {
    capyLog('espere o comando anterior terminar', true)
    return null
  }
  capyBusy = true
  document.body.classList.add('capy-busy')
  if (action !== 'state') capyLog('rodando…', false)
  let r
  try {
    r = await window.api.capyAction(action, payload || {})
  } catch (e) {
    r = { ok: false, message: String(e) }
  }
  capyBusy = false
  document.body.classList.remove('capy-busy')
  if (r) {
    if (r.raizes) capyRaizes = r.raizes
    if (r.ultimoSync !== undefined) mostraUltimoSync(r.ultimoSync, r.syncDesligado)
    if (r.presente !== undefined) el('capy-ausente').hidden = !!r.presente
    if (r.presente !== undefined) el('capy-body').hidden = !r.presente
    if (r.message && action !== 'state') capyLog(r.message, !r.ok)
    if (r.texto) mostraSaida(r.texto, payload || {})
    renderCapyRaizes()
  }
  fitSize()
  return r
}
// `skills list` sai como nome + descricao numa linha so, ilegivel num painel
// estreito. Aqui vira um item por skill, com a descricao embaixo.
function comoSkills(texto) {
  const itens = []
  for (const linha of texto.split('\n')) {
    const m = /^\s{2,}(\S+)\s{2,}(.+?)\s*$/.exec(linha)
    if (m) itens.push({ nome: m[1], desc: m[2] })
  }
  return itens.length >= 2 ? itens : null
}
function mostraSaida(texto, payload) {
  const out = el('capy-out')
  const lista = el('capy-lista')
  const skills = payload.cmd === 'skills' ? comoSkills(texto) : null
  if (skills) {
    lista.innerHTML = skills
      .map(
        (s) =>
          `<div class="capy-skill"><div class="capy-skill-nome">${esc(s.nome.replace(/^capybara-/, ''))}</div>` +
          `<div class="capy-skill-desc">${esc(s.desc)}</div></div>`,
      )
      .join('')
    lista.hidden = false
    out.hidden = true
    capyLog(`${skills.length} skills`, false)
    return
  }
  out.textContent = texto
  out.hidden = false
  lista.hidden = true
}
function mostraUltimoSync(u, desligado) {
  if (desligado || !u || u.ageMs == null) {
    el('capy-sync-txt').textContent = desligado
      ? 'envio de memórias desligado neste PC'
      : u && u.parado
        ? 'envio parado: o último sync falhou'
        : 'nunca sincronizado por aqui'
    document.body.classList.remove('capy-recente')
    return
  }
  const min = Math.round(u.ageMs / 60000)
  const quando = min < 1 ? 'agora' : min < 60 ? `há ${min}min` : min < 1440 ? `há ${Math.floor(min / 60)}h` : `há ${Math.floor(min / 1440)}d`
  el('capy-sync-txt').textContent = u.parado ? `envio parado · último ${quando}` : `último sync ${quando}`
  document.body.classList.toggle('capy-recente', !u.parado && min < 720)
}
function renderCapyRaizes() {
  const box = el('capy-raizes')
  if (!box) return
  const todas = [...capyRaizes.scan.map((p) => ['raiz', p]), ...capyRaizes.extras.map((p) => ['extra', p])]
  el('capy-n-pastas').textContent = todas.length ? `${todas.length} ›` : '›'
  box.innerHTML = todas.length
    ? todas.map(([tipo, p]) => `<div class="swm"><span class="swm-dir">${esc(p)}</span><span class="git-tag">${tipo}</span></div>`).join('')
    : '<div class="set-hint set-hint-left">Nenhuma pasta configurada: o sync usa a pasta que contém o repositório.</div>'
}
function openCapy() {
  abrePainel('capy-open')
  goCapy('menu')
  capyCall('state')
}
el('capybtn').addEventListener('click', () => {
  if (document.body.classList.contains('capy-open')) {
    document.body.classList.remove('capy-open')
    return fitSize()
  }
  openCapy()
})
el('capy-close').addEventListener('click', () => {
  document.body.classList.remove('capy-open')
  fitSize()
})
el('capy-back').addEventListener('click', () => goCapy('menu'))
for (const b of document.querySelectorAll('#capy-body .capy-item')) {
  b.addEventListener('click', () => goCapy(b.dataset.go))
}
for (const b of document.querySelectorAll('#capy-body [data-cmd]')) {
  b.addEventListener('click', () =>
    capyCall('run', { cmd: b.dataset.cmd, args: b.dataset.args ? [b.dataset.args] : [] }),
  )
}
el('capy-sync').addEventListener('click', () => capyCall('run', { cmd: 'sync', args: [], timeout: 300000 }))
el('capy-add').addEventListener('click', () => capyCall('add-project'))
el('capy-erros').addEventListener('click', () => capyCall('erros'))
el('capy-atualizar').addEventListener('click', () => capyCall('auto-atualizar'))
el('capy-diff').addEventListener('click', () => {
  const proj = el('capy-proj').value.trim()
  if (!proj) return capyLog('escreva o nome do projeto', true)
  capyCall('run', { cmd: 'memory-diff', args: [proj] })
})
el('capy-restore').addEventListener('click', () => {
  const proj = el('capy-proj').value.trim()
  if (!proj) return capyLog('escreva o nome do projeto', true)
  const b = el('capy-restore')
  if (b.dataset.confirmando !== proj) {
    b.dataset.confirmando = proj
    b.textContent = `Confirmar ${proj}`
    return capyLog('isso sobrescreve a memória local desse projeto — clique de novo', true)
  }
  b.dataset.confirmando = ''
  b.textContent = 'Restaurar'
  capyCall('run', { cmd: 'restore', args: [proj] })
})
el('capy-busca-memoria').addEventListener('click', () => {
  const t = el('capy-termo').value.trim()
  if (!t) return capyLog('escreva o que procurar', true)
  capyCall('run', { cmd: 'search-memory', args: [t] })
})

// painel dos repositorios
const GIT_GRUPOS = [
  { id: 'atras', rotulo: 'atrasados', filtro: (r) => r.atras > 0, alerta: true },
  { id: 'mudancas', rotulo: 'com mudanças', filtro: (r) => r.mudancas > 0 },
  { id: 'dia', rotulo: 'em dia', filtro: (r) => !r.atras && !r.mudancas && !r.erro && !r.semResposta },
  { id: 'mudos', rotulo: 'sem resposta', filtro: (r) => !!r.semResposta },
  { id: 'atencao', rotulo: 'sem remoto', filtro: (r) => !!r.erro },
]
let gitRepos = []
let gitGrupo = 'atras'
let gitBusy = false
let varreduraGit = null
function gitLog(msg, bad) {
  const n = el('git-log')
  n.textContent = msg || ''
  n.classList.toggle('bad', !!bad)
}
async function gitCall(action, payload) {
  if (gitBusy) {
    if (action === 'state') gitLog('lendo os projetos…')
    else gitLog('espere a tarefa anterior terminar', true)
    return null
  }
  gitBusy = true
  document.body.classList.add('git-busy')
  if (action !== 'state') gitLog(action === 'check' ? 'buscando no remoto…' : 'trabalhando…', false)
  let r
  try {
    if (action !== 'state') await varreduraGit
    r = await window.api.gitAction(action, payload || {})
  } catch (e) {
    r = { ok: false, message: String(e) }
  }
  gitBusy = false
  document.body.classList.remove('git-busy')
  if (r && r.repos) {
    gitRepos = r.repos
    renderGit()
  }
  gitLog(r && r.message, r && !r.ok)
  fitSize()
  return r
}
function renderGit() {
  el('git-total').textContent = gitRepos.length ? `${gitRepos.length} projetos` : ''
  const atrasados = gitRepos.filter((r) => r.atras > 0).length
  document.body.classList.toggle('git-atrasado', atrasados > 0)

  const chips = el('git-chips')
  chips.innerHTML = ''
  for (const g of GIT_GRUPOS) {
    const n = gitRepos.filter(g.filtro).length
    if (!n && g.id !== 'atras') continue
    const b = document.createElement('button')
    b.className = `git-chip${gitGrupo === g.id ? ' on' : ''}${g.alerta && n ? ' alerta' : ''}`
    b.innerHTML = `<b>${n}</b>${g.rotulo}`
    b.addEventListener('click', () => {
      gitGrupo = g.id
      renderGit()
      fitSize()
    })
    chips.appendChild(b)
  }

  const grupo = GIT_GRUPOS.find((g) => g.id === gitGrupo) || GIT_GRUPOS[0]
  const lista = gitRepos.filter(grupo.filtro)
  const box = el('git-lista')
  box.innerHTML = ''
  for (const r of lista) {
    const row = document.createElement('div')
    row.className = 'git-row'
    row.title = `${r.dir}\n${r.upstream || 'sem upstream'}`
    row.innerHTML =
      `<span class="git-nome">${esc(r.nome)}</span>` +
      `<span class="git-ramo">${esc(r.ramo)}</span>` +
      (r.atras ? `<span class="git-tag atras">↓${r.atras}</span>` : '') +
      (r.frente ? `<span class="git-tag frente">↑${r.frente}</span>` : '') +
      (r.mudancas ? `<span class="git-tag">●${r.mudancas}</span>` : '') +
      (r.semResposta ? '<span class="git-tag">sem resposta</span>' : '') +
      (r.erro ? `<span class="git-tag">${esc(r.erro)}</span>` : '')
    row.addEventListener('click', () => gitCall('pull', { dir: r.dir }))
    box.appendChild(row)
  }
  if (!lista.length) {
    box.innerHTML = `<div class="git-mais">${
      gitGrupo === 'atras' ? 'nenhum projeto atrasado' : 'nada aqui'
    }</div>`
  }
}
function openGit() {
  abrePainel('git-open')
  gitLog('')
  renderGit()
  fitSize()
  gitCall('state')
}
el('gitbtn').addEventListener('click', () => {
  if (document.body.classList.contains('git-open')) {
    document.body.classList.remove('git-open')
    return fitSize()
  }
  openGit()
})
el('git-close').addEventListener('click', () => {
  document.body.classList.remove('git-open')
  fitSize()
})
el('git-check').addEventListener('click', () => gitCall('check'))
el('git-pull').addEventListener('click', () => gitCall('pull-all'))

// painel do claude-swap
let swapState = null
let swapBusy = false
function swapLog(msg, bad) {
  const n = el('sw-log')
  n.textContent = msg || ''
  n.classList.toggle('bad', !!bad)
  fitSize()
}
const daConta = (a, resto) => ({ id: a.number, dono: a.email, donoOrg: a.orgUuid, ...resto })
async function swapCall(action, payload) {
  if (swapBusy) {
    swapLog('espere o comando anterior terminar', true)
    return null
  }
  swapBusy = true
  document.body.classList.add('sw-busy')
  swapLog(action === 'state' ? '' : 'executando…', false)
  let r
  try {
    r = await window.api.swapAction(action, payload || {})
  } catch (e) {
    r = { ok: false, message: String(e) }
  }
  swapBusy = false
  document.body.classList.remove('sw-busy')
  if (r && r.state) applySwapState(r.state)
  if (action !== 'state') swapLog(r ? r.message || (r.ok ? 'feito' : 'falhou') : 'sem resposta', !(r && r.ok))
  if (r && r.texto) {
    const out = el('sw-out')
    out.textContent = r.texto.trim()
    out.hidden = false
    fitSize()
  }
  return r
}
function cfg(key, fallback) {
  const v = swapState && swapState.settings && swapState.settings.values[key]
  return v && v.value != null ? v.value : fallback
}
let ajustesNaTela = {}
function fillSwapSettings(soMudados = false) {
  const poe = (id, prop, valor) => {
    if (soMudados && ajustesNaTela[id] === valor) return
    ajustesNaTela[id] = valor
    el(id)[prop] = valor
  }
  poe('sw-threshold', 'value', Math.round(Number(cfg('autoswitch.threshold', 90))))
  poe('sw-strategy', 'value', cfg('autoswitch.strategy', 'best'))
  poe('sw-reserva', 'checked', cfg('autoswitch.weeklyReserve', true) === true)
  poe('sw-interval', 'value', Math.round(Number(cfg('autoswitch.intervalSeconds', 60))))
  poe('sw-cooldown', 'value', Math.round(Number(cfg('autoswitch.cooldownSeconds', 300))))
  poe('sw-hysteresis', 'value', Math.round(Number(cfg('autoswitch.hysteresisPct', 10))))
  poe('sw-unhealthy', 'value', Math.round(Number(cfg('autoswitch.unhealthyTicks', 3))))
  poe('sw-model', 'value', cfg('autoswitch.model', '') || '')
  poe('sw-tema', 'value', cfg('ui.theme', 'auto') || 'auto')
  poe('sw-apikey', 'checked', cfg('autoswitch.includeApiKeyAccounts', false) === true)
}
const ESTRATEGIA = { best: 'mais folga', 'consume-first': 'reseta antes' }
const VIEW_TITLES = {
  menu: 'contas',
  auto: 'auto-switch',
  avancado: 'avançado',
  contas: 'todas as contas',
  aquecer: 'aquecer contas',
  add: 'adicionar conta',
  pastas: 'pastas fixas',
  backup: 'backup',
  padroes: 'valores padrão',
  diagnostico: 'diagnóstico',
}
let swapView = 'menu'
function goSwap(view) {
  swapView = VIEW_TITLES[view] ? view : 'menu'
  for (const v of document.querySelectorAll('#sw-body .sw-view')) {
    v.classList.toggle('on', v.dataset.view === swapView)
  }
  el('sw-out').hidden = true
  if (swapView === 'aquecer') carregaAquecimento()
  el('sw-title').textContent = VIEW_TITLES[swapView]
  el('sw-back').hidden = swapView === 'menu'
  closeCtx()
  swapLog('')
  fitSize()
}
function accountsList() {
  return swapState && swapState.accounts ? swapState.accounts.accounts : []
}
function accountRow(a, cls) {
  const row = document.createElement('div')
  row.className = `${cls}${a.active ? ' active' : ''}${a.disabled ? ' off' : ''}`
  const name = a.alias || a.email.split('@')[0]
  const five = a.five ? `${Math.round(a.five.pct)}%` : '—'
  const seven = a.seven ? `${Math.round(a.seven.pct)}%` : '—'
  row.innerHTML =
    `<span class="acs-dot"></span>` +
    `<span class="swa-num">${a.number}</span>` +
    `<span class="swa-name">${esc(name)}</span>` +
    (a.plano ? `<span class="plan-badge">${esc(a.plano)}</span>` : '') +
    seloSaude(a) +
    `<span class="swa-pct">${five} · ${seven}</span>`
  row.title = `${a.email}${a.org ? ` · ${a.org}` : ''}${a.disabled ? ' · fora da rotação' : ''}`
  row.addEventListener('click', () => swapCall('switch', daConta(a)))
  row.addEventListener('contextmenu', (e) => {
    e.preventDefault()
    openCtx(a, e.clientX, e.clientY)
  })
  return row
}
function renderSwapAccounts() {
  const box = el('sw-accounts')
  box.innerHTML = ''
  const list = accountsList()
  for (const a of list) box.appendChild(accountRow(a, 'swa'))
  if (!list.length) box.innerHTML = '<div class="set-hint set-hint-left">Nenhuma conta cadastrada ainda.</div>'
  el('sw-n-contas').textContent = list.length ? `${list.length} ›` : '›'
  el('sw-n-pastas').textContent = ((swapState && swapState.mappings) || []).length
    ? `${swapState.mappings.length} ›`
    : '›'
}

// Aquecimento: uma chamada minima por conta so pra por a janela de 5h no ar.
// O pct nao e sinal confiavel aqui (uma chamada curta continua marcando 0%);
// quem diz se a janela esta rodando e o reset.
let aquecimento = null
const aqEmCurso = new Map()
function fmtQuando(iso) {
  if (!iso) return 'nunca'
  const d = Date.parse(iso)
  if (!d) return 'nunca'
  const min = Math.round((Date.now() - d) / 60000)
  if (min < 1) return 'agora'
  if (min < 60) return `há ${min} min`
  const h = Math.round(min / 60)
  return h < 24 ? `há ${h}h` : `há ${Math.round(h / 24)}d`
}
function renderAquecimento() {
  const box = el('sw-aq-lista')
  if (!box) return
  const st = aquecimento
  if (!st || !st.contas || !st.contas.length) {
    box.innerHTML = '<div class="set-hint set-hint-left">Nenhuma conta gerenciada ainda.</div>'
    el('sw-n-aquecer').textContent = '›'
    return
  }
  box.innerHTML = st.contas
    .map((c) => {
      const curso = aqEmCurso.get(c.numero)
      const estado = curso || (c.falha ? 'sem acesso' : c.fria ? 'fria' : 'no ar')
      const cls = curso ? ' aq-curso' : c.falha ? ' aq-erro' : c.fria ? ' aq-fria' : ' aq-ok'
      const dir = curso ? '…' : c.falha ? fmtQuando(c.falha.quando) : c.fria ? 'parada' : fmtQuando(c.quandoIso)
      const tip = c.falha && c.falha.motivo ? ` title="${esc(c.falha.motivo)}"` : ''
      return `<div class="aq-row${cls}" data-n="${c.numero}"${tip}><span class="aq-nome">${esc(c.rotulo)}</span><span class="aq-estado">${estado}</span><span class="aq-dir">${dir}</span></div>`
    })
    .join('')
  el('sw-n-aquecer').textContent = st.frias ? `${st.frias} fria${st.frias > 1 ? 's' : ''} ›` : 'no ar ›'
}
// Os tres campos de preferencia vivem no painel de contas, mas quem os
// preenchia era o populateSettings() — que so roda ao abrir a engrenagem. Sem
// isto a tela mostrava "aquecer ao abrir" desmarcado mesmo estando ligado.
function preencheAjustesAquecimento() {
  const c = currentConfig || {}
  el('sw-aq-boot').checked = c.aquecerAoAbrir !== false
  el('sw-aq-modelo').value = c.aquecerModelo || 'haiku'
  el('sw-aq-stagger').value = String(c.aquecerStagger || 0)
}
async function carregaAquecimento() {
  preencheAjustesAquecimento()
  const r = await window.api.swapAction('renew-state', {})
  if (r && r.aquecimento) {
    aquecimento = r.aquecimento
    renderAquecimento()
  }
}
window.api.onAquecimento((ev) => {
  if (!ev) return
  if (ev.tipo === 'inicio') {
    const n = Number(String(ev.rotulo || '').split(' ')[0])
    aqEmCurso.set(n, 'aquecendo')
    renderAquecimento()
  } else if (ev.tipo === 'item' && ev.item) {
    aqEmCurso.delete(ev.item.numero)
    if (ev.item.pulada) swapLog(`${ev.item.rotulo}: ${ev.item.pulada}`, false)
    else if (ev.item.simulado) swapLog(`${ev.item.rotulo}: simulado`, false)
    else if (ev.item.ok) swapLog(`${ev.item.rotulo}: aquecida em ${Math.round(ev.item.ms / 1000)}s`, false)
    else swapLog(`${ev.item.rotulo}: ${ev.item.erro || 'falhou'}`, true)
    renderAquecimento()
  } else if (ev.tipo === 'fim') {
    aqEmCurso.clear()
    if (ev.estado) aquecimento = ev.estado
    renderAquecimento()
  }
})

// modo compacto: qual conta esta em uso, como ela esta e quantas existem
function renderMini(list, ativa) {
  const lim = el('mini-limites')
  const cnt = el('mini-contas')
  if (!ativa) {
    lim.hidden = true
    cnt.hidden = true
    return
  }
  const linha = (rotulo, w) =>
    w
      ? `<div class="mini-lim${w.pct >= 80 ? ' high' : ''}"><span>${rotulo}</span><b>${Math.round(w.pct)}%</b></div>`
      : ''
  lim.innerHTML = linha('5h', ativa.five) + linha('7d', ativa.seven)
  lim.hidden = !lim.innerHTML
  const posicao = list.findIndex((a) => a.active) + 1
  cnt.textContent = list.length > 1 ? `${posicao} de ${list.length} contas` : '1 conta'
  cnt.hidden = false
}

// menu de contexto da conta (botao direito)
let ctxAccount = null
function closeCtx() {
  el('ctx').hidden = true
  el('ctx-form').hidden = true
  ctxAccount = null
}
function ctxAsk(label, value, onOk) {
  el('ctx-items').hidden = true
  el('ctx-head').textContent = label
  const form = el('ctx-form')
  form.hidden = false
  const field = el('ctx-field')
  field.value = value || ''
  field.focus()
  field.select()
  el('ctx-ok').onclick = () => {
    const v = field.value.trim()
    closeCtx()
    onOk(v)
  }
  field.onkeydown = (e) => {
    if (e.key === 'Enter') el('ctx-ok').click()
    if (e.key === 'Escape') closeCtx()
  }
}
function openCtx(a, x, y) {
  ctxAccount = a
  const menu = el('ctx')
  const items = el('ctx-items')
  items.hidden = false
  el('ctx-form').hidden = true
  el('ctx-head').textContent = a.email
  items.innerHTML = ''
  const add = (label, fn, danger) => {
    const b = document.createElement('button')
    b.textContent = label
    if (danger) b.className = 'danger'
    b.addEventListener('click', fn)
    items.appendChild(b)
  }
  if (!a.active) add('usar agora', () => (closeCtx(), swapCall('switch', daConta(a))))
  add('apelido', () =>
    ctxAsk(`apelido de ${a.email}`, a.alias || '', (v) =>
      swapCall(v ? 'alias-set' : 'alias-unset', daConta(a, { name: v })),
    ),
  )
  add(a.disabled ? 'voltar pra rotação' : 'tirar da rotação', () =>
    (closeCtx(), swapCall(a.disabled ? 'enable' : 'disable', daConta(a))),
  )
  add('mover de slot', () =>
    ctxAsk(`novo slot de ${a.email}`, String(a.number), (v) => swapCall('move', daConta(a, { slot: Number(v) }))),
  )
  add('trocar de slot com', () =>
    ctxAsk(`trocar o slot de ${a.number} com qual conta?`, '', (v) =>
      swapCall('slots-swap', daConta(a, { outro: v })),
    ),
  )
  add('pasta fixa', () => (closeCtx(), swapCall('map', daConta(a))))
  // levar essa conta pra outro PC: o login vai junto, entao la nao precisa
  // logar de novo
  add('exportar esta conta', () => (closeCtx(), swapCall('export', daConta(a, { completo: true }))))
  add(
    'remover',
    () =>
      ctxAsk(`digite REMOVER para apagar ${a.email}`, '', (v) => {
        if (v.toUpperCase() !== 'REMOVER') return swapLog('remoção cancelada', false)
        swapCall('remove', daConta(a))
      }),
    true,
  )
  menu.hidden = false
  menu.style.left = '0px'
  menu.style.top = '0px'
  const r = menu.getBoundingClientRect()
  menu.style.left = `${Math.max(6, Math.min(x, window.innerWidth - r.width - 6))}px`
  menu.style.top = `${Math.max(6, Math.min(y, window.innerHeight - r.height - 6))}px`
}
document.addEventListener('click', (e) => {
  if (!el('ctx').hidden && !el('ctx').contains(e.target)) closeCtx()
})
const PADROES_ROTULOS = {
  'autoswitch.threshold': 'trocar em (%)',
  'autoswitch.strategy': 'estratégia',
  'autoswitch.weeklyReserve': 'reserva semanal',
  'autoswitch.intervalSeconds': 'intervalo (s)',
  'autoswitch.cooldownSeconds': 'espera entre trocas (s)',
  'autoswitch.hysteresisPct': 'vantagem mínima (%)',
  'autoswitch.unhealthyTicks': 'falhas até doente',
  'autoswitch.includeApiKeyAccounts': 'contas de API key',
  'autoswitch.model': 'limite por modelo',
  'ui.theme': 'tema',
}
function renderPadroes() {
  const box = el('sw-padroes')
  box.innerHTML = ''
  const vals = (swapState && swapState.settings && swapState.settings.values) || {}
  for (const [key, rotulo] of Object.entries(PADROES_ROTULOS)) {
    const v = vals[key]
    if (!v) continue
    const row = document.createElement('div')
    row.className = `swp${v.isSet ? ' set' : ''}`
    const valor = v.value === null || v.value === '' ? '—' : String(v.value)
    row.innerHTML =
      `<span class="swp-nome">${rotulo}</span>` +
      `<span class="swp-val">${esc(valor)}</span>` +
      `<span class="swp-tag">${v.isSet ? 'seu' : 'padrão'}</span>`
    if (v.isSet) {
      const b = document.createElement('button')
      b.textContent = '↺'
      b.title = `voltar ${rotulo} ao padrão`
      b.addEventListener('click', () => swapCall('config-unset', { key }))
      row.appendChild(b)
    }
    box.appendChild(row)
  }
}
function renderExportContas() {
  const sel = el('sw-exp-conta')
  const atual = sel.value
  sel.innerHTML = '<option value="">todas as contas</option>'
  for (const a of accountsList()) {
    const o = document.createElement('option')
    o.value = String(a.number)
    o.textContent = `${a.number} · ${a.alias || a.email}`
    sel.appendChild(o)
  }
  sel.value = atual
}
function renderSwapMappings() {
  const box = el('sw-mappings')
  box.innerHTML = ''
  const list = (swapState && swapState.mappings) || []
  if (!list.length) {
    box.innerHTML = '<div class="set-hint set-hint-left">Nenhuma pasta fixa. Use "pasta fixa" numa conta.</div>'
    return
  }
  for (const m of list) {
    const row = document.createElement('div')
    row.className = 'swm'
    row.innerHTML = `<span class="swm-dir">${esc(m.dir)}</span><span class="swm-mail">${esc(m.email)}</span>`
    const btn = document.createElement('button')
    btn.textContent = 'remover'
    btn.addEventListener('click', () => swapCall('unmap', { dir: m.dir }))
    row.appendChild(btn)
    box.appendChild(row)
  }
}
function applySwapState(s) {
  swapState = s
  const auto = s.auto || { running: false }
  const vazio = !accountsList().length
  el('sw-missing').hidden = s.present && s.instalado !== false
  el('sw-body').hidden = !s.present
  el('sw-vazio').hidden = !vazio
  document.body.classList.toggle('sem-contas', vazio)
  document.body.classList.toggle('auto-on', !!auto.running)
  renderSemPorcentagem()
  const detail = auto.running
    ? `auto ligado${auto.threshold != null ? ` · ${Math.round(auto.threshold)}%` : ''}${
        auto.strategy ? ` · ${ESTRATEGIA[auto.strategy] || auto.strategy}` : ''
      }`
    : 'auto desligado'
  el('sw-auto-text').textContent = auto.running && !auto.mine ? `${detail} · fora do widget` : detail
  el('sw-auto-btn').textContent = auto.running ? 'Parar auto-switch' : 'Ativar auto-switch'
  el('sw-auto-btn').dataset.act = auto.running ? 'auto-stop' : 'auto-start'
  el('set-swap-state').textContent = !s.present ? 'não instalado' : vazio && !auto.running ? 'nenhuma conta' : detail
  el('sw-fora').hidden = !(auto.running && (!auto.mine || !auto.saidaAoVivo))
  el('sw-auto-x').textContent = `${Math.round(Number(cfg('autoswitch.threshold', 90)))}% ›`
  const aberto = document.body.classList.contains('swap-open') || painelGuardado === 'swap-open'
  if (!aberto || s.settings) fillSwapSettings(aberto)
  el('sw-versao').textContent = s.versao ? `${s.versao} ›` : '›'
  el('sw-versao-txt').textContent = s.versao || '—'
  renderSwapAccounts()
  renderAquecimento()
  renderSwapMappings()
  renderPadroes()
  renderExportContas()
  fitSize()
}

// one-shot reaction (adds a class, removes after ms)
function oneShot(cls, ms) {
  document.body.classList.add(cls)
  setTimeout(() => document.body.classList.remove(cls), ms)
}

// session-reset celebration: jump + a colorful confetti burst
const CONFETTI_COLORS = ['#ffd23f', '#ff5d86', '#7ec77d', '#6db3f2', '#e0805a', '#c89bff']
function spawnConfetti(i) {
  const zone = el('dropzone')
  const p = document.createElement('div')
  p.className = 'confetti'
  p.style.background = CONFETTI_COLORS[i % CONFETTI_COLORS.length]
  const w = 4 + Math.random() * 4
  p.style.width = `${w.toFixed(1)}px`
  p.style.height = `${(w + 2 + Math.random() * 4).toFixed(1)}px`
  p.style.left = '43px'
  p.style.top = '38px'
  zone.appendChild(p)
  // launch up + outward, then fall back down with a tumble
  const ang = -Math.PI / 2 + (Math.random() * 2 - 1) * 1.15
  const speed = 34 + Math.random() * 36
  const ux = Math.cos(ang) * speed
  const uy = Math.sin(ang) * speed // negative = upward
  const fallY = 50 + Math.random() * 40
  const rot = (Math.random() * 2 - 1) * 600
  const a = p.animate(
    [
      { transform: 'translate(0,0) rotate(0) scale(0.5)', opacity: 1 },
      {
        transform: `translate(${ux.toFixed(0)}px, ${uy.toFixed(0)}px) rotate(${(rot * 0.4).toFixed(0)}deg) scale(1)`,
        opacity: 1,
        offset: 0.4,
      },
      {
        transform: `translate(${(ux * 1.4).toFixed(0)}px, ${fallY.toFixed(0)}px) rotate(${rot.toFixed(0)}deg) scale(0.9)`,
        opacity: 0,
      },
    ],
    { duration: 1150 + Math.random() * 550, easing: 'cubic-bezier(0.25, 0.7, 0.4, 1)' },
  )
  a.onfinish = () => p.remove()
}
function celebrate() {
  oneShot('celebrate', 1300)
  for (let i = 0; i < 24; i++) spawnConfetti(i)
}

// Quando a cena aparece:
//   dormindo  -> sempre a capivara dormindo, com os zzz do proprio desenho
//   minimizado -> sempre a cena da hora (dia ou noite)
//   trabalhando -> a capivara no laptop; executando, a da varinha
//   parado    -> alterna entre as duas capivaras ociosas e, de vez em quando,
//                a paisagem da hora
const CENA_LIGADA_MS = 12000
const CENA_DESLIGADA_MS = 48000
const OCIOSAS = ['idle', 'capybara', 'ocioso1', 'ocioso0']
// estados que tem cara propria: a cena e o proprio nome do estado
const CARAS_DE_ESTADO = ['stressed', 'tired', 'esgotado', 'chovendo']
// so as caras de frente balancam; chovendo e de perfil, com guarda-chuva
const APERTO = ['stressed', 'tired', 'esgotado']
const FRONTAIS = ['capybara', 'ocioso0', ...APERTO]
// a de oculos e a preferida: entra em uma volta sim, outra nao, e as outras se
// revezam no meio. No rodizio simples ela demorava demais pra aparecer
const RODIZIO = ['ocioso0', 'capybara', 'ocioso0', 'idle', 'ocioso0', 'ocioso1', 'ocioso0', 'capybara']
const OCIOSA_TROCA_MS = 7000
// parado, o rodizio ganha uma cena que combina com o quanto ja foi gasto:
// quase nada -> festa; no meio do caminho -> boiando na agua
const HUMOR = [
  { cena: 'happy', ate: 10 },
  { cena: 'swimming', de: 25, ate: 60 },
]
function rodizioDaVez(pct) {
  const extras = HUMOR.filter(
    (h) => CENAS[h.cena] && pct != null && pct >= (h.de || 0) && pct <= h.ate,
  ).map((h) => h.cena)
  if (!extras.length) return RODIZIO
  // intercalado, pra cena do momento aparecer entre as fixas e nao em bloco
  const out = []
  RODIZIO.forEach((n, i) => {
    out.push(n)
    if (i % 2 === 1) out.push(extras[Math.floor(i / 2) % extras.length])
  })
  return out
}
let estadoAtual = 'idle'
let atividadeAtual = null
// quanto da sessao de 5h ja foi: e o que escolhe a cena de humor do rodizio
let pctAgora = null
let cenaLigada = false
let cenaVirouEm = Date.now()
let ociosaAtual = 0
let ociosaVirouEm = Date.now()
function ociosaDaVez() {
  const disponiveis = rodizioDaVez(pctAgora).filter((n) => CENAS[n])
  if (!disponiveis.length) return null
  const agora = Date.now()
  if (agora - ociosaVirouEm > OCIOSA_TROCA_MS) {
    ociosaAtual = (ociosaAtual + 1) % disponiveis.length
    ociosaVirouEm = agora
  }
  return disponiveis[ociosaAtual % disponiveis.length]
}
function aplicaCena(st, atividade) {
  const b = document.body
  const minimizado = b.classList.contains('collapsed')
  let nome = null
  if (CENAS[st] && CARAS_DE_ESTADO.includes(st)) {
    nome = st
  } else if (st === 'sleeping') {
    nome = 'sleeping'
  } else if (st === 'working' && CENAS.working) {
    nome = atividade === 'running' && CENAS.star ? 'star' : 'working'
  } else if (st === 'idle' && !minimizado && !cenaLigada && ociosaDaVez()) {
    nome = ociosaDaVez()
  } else if (minimizado) {
    // minimizado nao ha espaco pro bicho reagir: a cena fica sempre
    nome = cenaDaHora()
  } else {
    const agora = Date.now()
    const limite = cenaLigada ? CENA_LIGADA_MS : CENA_DESLIGADA_MS
    if (agora - cenaVirouEm > limite) {
      cenaLigada = !cenaLigada
      cenaVirouEm = agora
    }
    if (cenaLigada) nome = cenaDaHora()
  }
  if (nome) desenhaCena(nome)
  b.classList.toggle('cena-on', !!nome)
  b.classList.toggle('cena-sono', nome === 'sleeping')
  b.classList.toggle('cena-trabalho', nome === 'working' || nome === 'star')
  b.classList.toggle('cena-estrela', nome === 'star')
  b.classList.toggle('cena-cara', FRONTAIS.includes(nome))
  b.classList.toggle('cena-aperto', APERTO.includes(nome))
  b.classList.toggle('cena-nado', nome === 'swimming')
}

// main render
let prevState = null
let prevPct = null
let lastData = null
function render(d) {
  lastData = d
  // % comes only from the connected account — no estimates
  const liveOn = !!realUsage
  document.body.classList.toggle('live', liveOn)
  el('live-tag').textContent = 'live'
  const sessPct = liveOn ? realUsage.session.pct : 0
  const sessReset = liveOn ? realUsage.session.resetMs : null
  const sessActive = liveOn && sessReset != null
  const wkPct = liveOn ? realUsage.week.pct : 0
  const wkReset = liveOn ? realUsage.week.resetMs : null

  const fireAt = currentConfig.fireThreshold ?? 90
  const capyAt = currentConfig.capyThreshold ?? 85
  // acabou tudo: a semana no teto, ou nenhuma conta com folga pra onde trocar.
  // Diferente do 5h no teto, que passa em algumas horas.
  const semSaida =
    liveOn &&
    (wkPct >= 100 || (contasAgora.length > 0 && contasAgora.every((a) => a.five && a.five.pct >= 100)))
  pctAgora = liveOn ? sessPct : null
  // no teto da sessao: chorando se o reset ta perto, debaixo do guarda-chuva se
  // ainda falta mais de uma hora de espera
  const esperaLonga = sessReset != null && sessReset > 3600000
  let st = semSaida
    ? 'esgotado'
    : liveOn && sessPct >= 100
      ? esperaLonga && CENAS.chovendo
        ? 'chovendo'
        : 'tired'
      : liveOn && sessPct >= fireAt
        ? 'stressed'
        : liveOn && sessPct >= capyAt
          ? 'limite'
          : d.active
            ? 'working'
            : d.sleeping
              ? 'sleeping'
              : 'idle'
  const acts = ['editing', 'reading', 'planning', 'running', 'researching', 'delegating', 'waiting']
  let curActivity = d.activity
  // dev override from `./pet <state>` (base states or an activity name)
  if (debugState) {
    const map = {
      working: 'working',
      sleeping: 'sleeping',
      fire: 'stressed',
      limite: 'limite',
      capivara: 'limite',
      tired: 'tired',
      esgotado: 'esgotado',
      chovendo: 'chovendo',
      idle: 'idle',
    }
    if (map[debugState]) {
      st = map[debugState]
      curActivity = null
    } else if (acts.includes(debugState)) {
      st = 'working'
      curActivity = debugState
    }
  }
  setState(st)
  estadoAtual = st
  atividadeAtual = curActivity
  aplicaCena(st, curActivity)
  // expose the current activity as a body class so per-action animations can
  // hook it (e.g. body.act-reading). Only while actively working.
  for (const a of acts) {
    document.body.classList.toggle(`act-${a}`, st === 'working' && curActivity === a)
  }
  if (prevState && prevState !== st) {
    if (st === 'sleeping') oneShot('drowse', 700)
    else if (prevState === 'sleeping') oneShot('wake', 700)
  }
  prevState = st

  const actLabels = {
    editing: 'editando', reading: 'lendo', planning: 'planejando',
    running: 'executando', researching: 'pesquisando',
    delegating: 'delegando', waiting: 'aguardando'
  }
  const word =
    st === 'working'
      ? (curActivity ? (actLabels[curActivity] || curActivity) : 'trabalhando')
      : st === 'sleeping'
        ? 'dormindo'
        : st === 'limite'
          ? 'na hora de trocar'
          : st === 'stressed'
            ? 'pegando fogo'
            : st === 'tired'
              ? 'no limite'
              : st === 'chovendo'
                ? 'esperando resetar'
                : st === 'esgotado'
                  ? 'acabou tudo'
                  : 'ocioso'
  el('status-text').textContent = word
  el('mini-text').textContent = word
  el('rate').textContent =
    d.active && d.tokensPerMin > 0
      ? `${fmtTokens(d.tokensPerMin)} tok/min`
      : `${fmtTokens(d.today.tokens)} tokens hoje`

  if (liveOn && prevPct != null && sessActive && prevPct - sessPct > 25) celebrate()
  prevPct = sessPct
  el('session-pct').textContent = `${Math.round(sessPct)}%`
  const mini = el('mini-pct')
  mini.textContent = liveOn ? `${Math.round(sessPct)}%` : '—'
  mini.classList.toggle('high', liveOn && sessPct >= 80)
  const sf = el('session-fill')
  sf.style.width = `${sessPct}%`
  sf.classList.toggle('high', sessPct >= 80)
  el('session-sub').textContent = sessActive
    ? `reset em ${fmtReset(sessReset)} · ${fmtTokens(d.session.tokens)} tokens`
    : 'sem sessão ativa'

  el('week-pct').textContent = `${Math.round(wkPct)}%`
  const wf = el('week-fill')
  wf.style.width = `${wkPct}%`
  wf.classList.toggle('high', wkPct >= 80)
  el('week-sub').textContent =
    wkReset != null
      ? `reset em ${fmtReset(wkReset)} · ${fmtTokens(d.week.tokens)} tokens`
      : `${fmtTokens(d.week.tokens)} tokens · últimos 7 dias`

  renderModels(d.byModel || [])
  renderHeat(d.days30 || [])
  el('month-total').textContent = `${fmtTokens(d.monthTokens)} tokens`

  currentRate = d.tokensPerMin || 0
  if (st === 'working') {
    if (!eating) {
      eating = true
      startEating()
    }
  } else if (eating) {
    eating = false
    stopEating()
  }

  fitSize()
}

// fit the window to the content (no leftover border)
let lastH = 0
let lastW = 0
let fitAgendado = false
function fitSize() {
  if (fitAgendado) return
  fitAgendado = true
  requestAnimationFrame(() => {
    fitAgendado = false
    const collapsed = document.body.classList.contains('collapsed')
    const w = collapsed ? 150 : 336
    const h = Math.min(el('card').offsetHeight, window.screen.availHeight - 40)
    if (Math.abs(h - lastH) > 2 || w !== lastW) {
      lastH = h
      lastW = w
      window.api.resize(w, h)
    }
  })
}

let currentConfig = {}
let realUsage = null
let debugState = null
window.api.onDebugState((o) => {
  const s = o?.state
  if (s === 'poke') return pokePet()
  if (s === 'celebrate') return celebrate()
  debugState = s === 'auto' || s === 'clear' || !s ? null : s
  if (lastData) render(lastData)
})
window.api.onUsage(render)
window.api.onError((msg) => {
  el('status-text').textContent = 'error'
  console.error(msg)
})
window.api.onConfig((cfg) => {
  currentConfig = cfg || {}
})
// estado do cswap: uma leitura ao abrir e depois a cada 10s
async function pollSwap() {
  if (swapBusy) return
  try {
    const r = await window.api.swapAction('state', {})
    if (r && r.state) applySwapState(r.state)
  } catch {}
}
function pollSwapSeVisivel() {
  if (!document.hidden) pollSwap()
}
pollSwap()
setInterval(pollSwapSeVisivel, 10000)
gitCall('state')
let ultimaVarreduraGit = Date.now()
function varreGitSeVisivel() {
  if (document.hidden || gitBusy || varreduraGit || document.body.classList.contains('git-open')) return
  ultimaVarreduraGit = Date.now()
  varreduraGit = window.api
    .gitAction('scan', {})
    .then((r) => {
      if (!r || !r.repos || gitBusy || document.body.classList.contains('git-open')) return
      gitRepos = r.repos
      renderGit()
      fitSize()
    })
    .catch(() => {})
    .finally(() => {
      varreduraGit = null
    })
}
setInterval(varreGitSeVisivel, 300000)
const QUADROS_POR_SEGUNDO = 24
const inicioDaAnimacao = new WeakMap()
function avancaAnimacoes() {
  if (document.hidden) return
  const agora = performance.now()
  for (const a of document.getAnimations()) {
    if (a instanceof CSSTransition || !a.effect || a.playState === 'finished') continue
    let inicio = inicioDaAnimacao.get(a)
    if (inicio === undefined) {
      if (a.playState !== 'running') continue
      inicio = agora - (a.currentTime || 0)
      inicioDaAnimacao.set(a, inicio)
      a.pause()
    }
    const t = agora - inicio
    if (t >= a.effect.getComputedTiming().endTime) a.finish()
    else a.currentTime = t
  }
}
setInterval(avancaAnimacoes, 1000 / QUADROS_POR_SEGUNDO)
document.addEventListener('visibilitychange', () => {
  if (document.hidden) return
  pollSwap()
  if (eating && !eatTimer) startEating()
  if (Date.now() - ultimaVarreduraGit >= 300000) varreGitSeVisivel()
})

window.api.onAccounts((d) => {
  renderAccounts(d)
  const active = d && d.accounts ? d.accounts.find((a) => a.active) : null
  if (active) showProfile({ email: active.email, name: active.alias, plan: active.plano || null })
  else if (d && !d.erro) showProfile(null)
  fitSize()
})
window.api.onRealUsage((u) => {
  realUsage = u || null
  if (lastData) render(lastData)
})

// logged-in account chip (email + plan) shown top-left when connected
function showProfile(p) {
  const chip = el('account-chip')
  const mini = el('mini-acct')
  if (!p?.email) {
    chip.hidden = true
    mini.hidden = true
    return
  }
  // expanded: full email chip in the top bar
  el('ac-email').textContent = p.email
  chip.title = p.name ? `${p.name} · ${p.email}` : p.email
  setPlan(el('ac-plan'), p.plan)
  chip.hidden = false
  // collapsed: short name + plan in the mini block (email won't fit at 116px)
  el('mini-acct-name').textContent = p.name || p.email.split('@')[0]
  setPlan(el('mini-acct-plan'), p.plan)
  mini.hidden = false
}
function setPlan(node, plan) {
  if (plan) {
    node.textContent = plan
    node.hidden = false
  } else {
    node.hidden = true
  }
}
window.api.onProfile(showProfile)

// Esc fecha o que estiver aberto, do mais interno pro mais externo.
document.addEventListener('keydown', (e) => {
  if (e.key !== 'Escape') return
  const b = document.body
  if (!el('ctx').hidden) return closeCtx()
  if (b.classList.contains('swap-open')) {
    b.classList.remove('swap-open')
    if (swapFromSettings) b.classList.add('settings-open')
    return fitSize()
  }
  if (b.classList.contains('git-open') || b.classList.contains('capy-open')) {
    b.classList.remove('git-open', 'capy-open')
    return fitSize()
  }
  if (b.classList.contains('settings-open')) {
    b.classList.remove('settings-open')
    clearSaveDirty()
    return fitSize()
  }
  alternaCompacto()
})

el('close').addEventListener('click', () => window.api.quit())
el('bandeja').addEventListener('click', () => window.api.esconder())
el('usage').addEventListener('click', () => window.api.openUsage())
el('brand').addEventListener('click', () => window.api.openSite())
el('limits-ajuda').addEventListener('click', () => {
  const { tela } = motivoSemPorcentagem()
  if (tela === 'configuracoes') openSettings()
  else openSwap(null, tela)
})

// settings panel
// snapshot of the editable fields, to tell whether there are unsaved changes
let settingsBaseline = null
function snapshotSettings() {
  return JSON.stringify({
    autostart: el('set-autostart').checked,
    atalho: el('set-atalho').checked,
    bandeja: el('set-bandeja').checked,
    autoswitch: el('set-auto-start').checked,
    cswap: el('set-cswap').checked,
    cswapRefresh: el('set-cswap-refresh').checked,
    alerts: el('set-alerts').checked,
    t1: el('set-t1').value,
    t2: el('set-t2').value,
    fire: el('set-fire').value,
  })
}
function refreshSaveDirty() {
  if (settingsBaseline == null) return
  el('set-save').classList.toggle('dirty', snapshotSettings() !== settingsBaseline)
}
function clearSaveDirty() {
  settingsBaseline = snapshotSettings()
  el('set-save').classList.remove('dirty')
}
function populateSettings() {
  const c = currentConfig || {}
  el('set-autostart').checked = c.startWithWindows !== false
  el('set-atalho').checked = c.desktopShortcut !== false
  el('set-bandeja').checked = c.fecharVaiPraBandeja !== false
  el('set-auto-start').checked = c.autoSwitchOnStart !== false
  el('set-cswap').checked = c.cswap !== false
  el('set-cswap-refresh').checked = c.cswapRefresh === true
  el('set-alerts').checked = c.alerts !== false
  const th = c.alertThresholds || [80, 95]
  el('set-t1').value = th[0] != null ? th[0] : 80
  el('set-t2').value = th[1] != null ? th[1] : 95
  el('set-fire').value = c.fireThreshold != null ? c.fireThreshold : 90
  clearSaveDirty() // fields now match the saved config
}
function openSettings() {
  abrePainel('settings-open')
  populateSettings()
  fitSize()
}
el('gear').addEventListener('click', openSettings)
let smilRodando = null
function sincronizaSmil() {
  const rodar = document.body.classList.contains('settings-open')
  if (rodar === smilRodando) return
  smilRodando = rodar
  for (const id of ['gears', 'claude']) {
    const svg = el(id)
    if (!svg || typeof svg.pauseAnimations !== 'function') continue
    if (rodar) svg.unpauseAnimations()
    else svg.pauseAnimations()
  }
}
new MutationObserver(sincronizaSmil).observe(document.body, { attributes: true, attributeFilter: ['class'] })
sincronizaSmil()
// the "connect" placeholder jumps straight to settings
// custom number steppers (▲ / ▼)
for (const b of document.querySelectorAll('.num-btn')) {
  b.addEventListener('click', () => {
    const input = el(b.dataset.for)
    const min = Number(input.min) || 1
    const max = Number(input.max) || 100
    const next = (Number.parseInt(input.value, 10) || 0) + Number(b.dataset.step)
    input.value = Math.min(max, Math.max(min, next))
    refreshSaveDirty() // steppers change the value without an 'input' event
  })
}
// light up Save whenever an editable field changes
for (const id of ['set-autostart', 'set-atalho', 'set-bandeja', 'set-auto-start', 'set-cswap', 'set-cswap-refresh', 'set-alerts', 'set-t1', 'set-t2', 'set-fire']) {
  el(id).addEventListener('input', refreshSaveDirty)
  el(id).addEventListener('change', refreshSaveDirty)
}
el('set-cancel').addEventListener('click', () => {
  document.body.classList.remove('settings-open')
  clearSaveDirty()
  fitSize()
})
el('set-save').addEventListener('click', () => {
  const num = (id) => parseFloat(el(id).value)
  const fire = num('set-fire')
  window.api.saveConfig({
    startWithWindows: el('set-autostart').checked,
    desktopShortcut: el('set-atalho').checked,
    fecharVaiPraBandeja: el('set-bandeja').checked,
    autoSwitchOnStart: el('set-auto-start').checked,
    cswap: el('set-cswap').checked,
    cswapRefresh: el('set-cswap-refresh').checked,
    alerts: el('set-alerts').checked,
    alertThresholds: [num('set-t1'), num('set-t2')]
      .filter((n) => n >= 1 && n <= 100)
      .sort((a, b) => a - b),
    fireThreshold: fire >= 1 && fire <= 99 ? fire : 90,
  })
  clearSaveDirty()
  document.body.classList.remove('settings-open')
  fitSize()
})
// painel do cswap: abrir, fechar e acoes
let swapFromSettings = false
function openSwap(origem, tela = 'menu') {
  swapFromSettings = origem === 'settings'
  abrePainel('swap-open')
  fillSwapSettings()
  goSwap(tela)
  swapCall('state')
}
el('set-swap-open').addEventListener('click', () => openSwap('settings'))
el('swapbtn').addEventListener('click', () => {
  if (document.body.classList.contains('swap-open')) {
    document.body.classList.remove('swap-open')
    closeCtx()
    swapLog('')
    return fitSize()
  }
  openSwap()
})
el('sw-close').addEventListener('click', () => {
  document.body.classList.remove('swap-open')
  if (swapFromSettings) document.body.classList.add('settings-open')
  closeCtx()
  swapLog('')
  fitSize()
})
el('sw-back').addEventListener('click', () => goSwap('menu'))
el('sw-primeira').addEventListener('click', () => goSwap('add'))
for (const b of document.querySelectorAll('#sw-body .sw-item')) {
  b.addEventListener('click', () => goSwap(b.dataset.go))
}
el('sw-auto-btn').addEventListener('click', (e) => swapCall(e.currentTarget.dataset.act || 'auto-start'))
el('sw-religar').addEventListener('click', async () => {
  const r = await swapCall('auto-stop')
  if (r && r.ok) swapCall('auto-start')
})
el('sw-switch-best').addEventListener('click', () => swapCall('switch-best'))
el('sw-switch-rotate').addEventListener('click', () => swapCall('switch-rotate'))
el('sw-switch-next').addEventListener('click', () => swapCall('switch-next'))
el('sw-aq-run').addEventListener('click', () => swapCall('renew-all'))
el('sw-aq-force').addEventListener('click', () => swapCall('renew-force'))
el('sw-aq-dry').addEventListener('click', () => swapCall('renew-dry'))
el('sw-aq-sync').addEventListener('click', () => swapCall('renew-sync'))
el('sw-aq-lista').addEventListener('click', (e) => {
  const row = e.target.closest('.aq-row')
  if (row && row.dataset.n) swapCall('renew-one', { id: row.dataset.n })
})
el('sw-aq-save').addEventListener('click', () => {
  const m = el('sw-aq-modelo').value.trim()
  const st = Number(el('sw-aq-stagger').value.trim())
  window.api.saveConfig({
    aquecerAoAbrir: el('sw-aq-boot').checked,
    aquecerModelo: m || 'haiku',
    aquecerStagger: Number.isFinite(st) && st >= 0 ? st : 0,
  })
  swapLog('preferências de aquecimento salvas', false)
})
el('sw-once').addEventListener('click', () => swapCall('auto-once'))
el('sw-dry').addEventListener('click', () => swapCall('auto-dry'))
el('sw-token-status').addEventListener('click', () => swapCall('token-status'))
el('sw-upgrade').addEventListener('click', () => swapCall('upgrade'))
el('sw-add').addEventListener('click', async () => {
  const r = await swapCall('add', { alias: el('sw-add-alias').value.trim(), slot: el('sw-add-slot').value.trim() })
  if (r && r.ok) for (const id of ['sw-add-alias', 'sw-add-slot']) el(id).value = ''
})
el('sw-add-token').addEventListener('click', async () => {
  const token = el('sw-token').value.trim()
  if (!token) return swapLog('cole o setup-token ou a API key primeiro', true)
  const r = await swapCall('add-token', {
    token,
    alias: el('sw-token-alias').value.trim(),
    email: el('sw-token-email').value.trim(),
    slot: el('sw-token-slot').value.trim(),
  })
  if (r && r.ok) {
    for (const id of ['sw-token', 'sw-token-alias', 'sw-token-email', 'sw-token-slot']) el(id).value = ''
  }
})
el('sw-export-all').addEventListener('click', () =>
  swapCall('export', { completo: el('sw-exp-full').checked }),
)
el('sw-export').addEventListener('click', () =>
  swapCall('export', { id: el('sw-exp-conta').value, completo: el('sw-exp-full').checked }),
)
el('sw-import').addEventListener('click', () =>
  swapCall('import', { sobrescrever: el('sw-imp-force').checked }),
)
async function saveSwapConfig() {
  if (!swapState || !swapState.settings) return swapLog('ainda lendo os seus ajustes; tente de novo em alguns segundos', true)
  const pairs = [
    ['autoswitch.threshold', Number(el('sw-threshold').value)],
    ['autoswitch.strategy', el('sw-strategy').value],
    ['autoswitch.weeklyReserve', el('sw-reserva').checked],
    ['autoswitch.intervalSeconds', Number(el('sw-interval').value)],
    ['autoswitch.cooldownSeconds', Number(el('sw-cooldown').value)],
    ['autoswitch.hysteresisPct', Number(el('sw-hysteresis').value)],
    ['autoswitch.unhealthyTicks', Number(el('sw-unhealthy').value)],
    ['autoswitch.includeApiKeyAccounts', el('sw-apikey').checked],
    ['ui.theme', el('sw-tema').value],
  ]
  const model = el('sw-model').value.trim()
  for (const [key, value] of pairs) {
    const r = await window.api.swapAction('config-set', { key, value })
    if (!r || !r.ok) return swapLog(`${key}: ${(r && r.message) || 'falhou'}`, true)
  }
  const r = await window.api.swapAction(model ? 'config-set' : 'config-unset', {
    key: 'autoswitch.model',
    value: model,
  })
  if (!r || !r.ok) return swapLog(`autoswitch.model: ${(r && r.message) || 'falhou'}`, true)
  if (r.state) applySwapState(r.state)
  if (swapState && swapState.auto && swapState.auto.running) {
    const parou = await window.api.swapAction('auto-stop')
    const subiu = parou && parou.ok ? await window.api.swapAction('auto-start') : null
    return swapLog(
      subiu && subiu.ok ? 'ajustes salvos e troca automática religada com eles' : 'ajustes salvos; religue a troca automática pra valer',
      !(subiu && subiu.ok),
    )
  }
  swapLog('ajustes salvos', false)
}
el('sw-cfg-save').addEventListener('click', saveSwapConfig)
el('sw-cfg-save2').addEventListener('click', saveSwapConfig)

el('min').addEventListener('click', alternaCompacto)
// double-click the pet to collapse / expand
el('pet').addEventListener('dblclick', alternaCompacto)

// poke the pet -> bouncy squish + hearts
el('pet').addEventListener('click', () => pokePet())

// as pupilas da cena tambem olham pro cursor (de frente sao duas)
function olhaPraCursor(e) {
  const pupilas = document.querySelectorAll('#cena .olho-pupila')
  if (!pupilas.length) return
  const svg = el('cena')
  const r = svg.getBoundingClientRect()
  if (!r.width) return
  const dx = Math.max(-1, Math.min(1, (e.clientX - (r.left + r.width / 2)) / (r.width / 2)))
  const dy = Math.max(-1, Math.min(1, (e.clientY - (r.top + r.height / 2)) / (r.height / 2)))
  const c = CENAS[cenaAtual]
  // celula grande (cara de frente) precisa de passo maior pra dar pra ver
  const passo = c ? Math.max(0.3, 8 / Math.max(c.largura, c.altura)) : 0.32
  for (const p of pupilas) {
    p.style.transform = `translate(${(dx * passo).toFixed(3)}px, ${(dy * passo * 0.8).toFixed(3)}px)`
  }
}
window.addEventListener('mousemove', olhaPraCursor)

// eyes follow the cursor
const eyesG = el('eyes')
window.addEventListener('mousemove', (e) => {
  const b = document.body.classList
  if (b.contains('state-sleeping') || b.contains('state-tired')) return
  const r = el('pet').getBoundingClientRect()
  const dx = e.clientX - (r.left + r.width / 2)
  const dy = e.clientY - (r.top + r.height / 2)
  const len = Math.hypot(dx, dy) || 1
  eyesG.setAttribute(
    'transform',
    `translate(${((dx / len) * 3).toFixed(2)} ${((dy / len) * 2).toFixed(2)})`,
  )
})
window.addEventListener('mouseout', (e) => {
  if (!e.relatedTarget) eyesG.setAttribute('transform', 'translate(0 0)')
})

// welcome wave
document.body.classList.add('greet')
setTimeout(() => document.body.classList.remove('greet'), 1200)
