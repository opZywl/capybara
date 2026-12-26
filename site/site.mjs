const raiz = document.documentElement
const acha = (seletor) => document.querySelector(seletor)
const calmo = matchMedia('(prefers-reduced-motion: reduce)')

const hora = new Date().getHours()
if (hora >= 6 && hora < 18) raiz.dataset.hora = 'dia'

const idioma = acha('#idioma')
idioma.addEventListener('click', () => {
  idioma.hash = location.hash
  try {
    localStorage.setItem('capybara-idioma', idioma.hreflang)
  } catch {}
})

const pausa = acha('#pausa')
const paradas = document.querySelectorAll('.demo .parada')
let parado = calmo.matches || Boolean(navigator.connection?.saveData)
function mostra() {
  raiz.classList.toggle('parado', parado)
  raiz.classList.toggle('tocando', !parado)
  for (const fonte of paradas) fonte.media = parado ? fonte.dataset.tela : 'not all'
  pausa.setAttribute('aria-label', parado ? pausa.dataset.tocar : pausa.dataset.pausar)
}
pausa.hidden = false
pausa.addEventListener('click', () => {
  parado = !parado
  mostra()
})
calmo.addEventListener('change', () => {
  parado = calmo.matches
  mostra()
})
mostra()

const aviso = acha('#aviso')
for (const botao of document.querySelectorAll('.copiar')) {
  const rotulo = botao.textContent
  const linhas = botao.previousElementSibling
  let volta
  botao.hidden = false
  botao.addEventListener('click', async () => {
    let certo = true
    try {
      await navigator.clipboard.writeText(linhas.textContent.trim())
    } catch {
      certo = false
      getSelection().selectAllChildren(linhas)
    }
    botao.textContent = aviso.textContent = certo ? botao.dataset.pronto : botao.dataset.falha
    clearTimeout(volta)
    volta = setTimeout(() => {
      botao.textContent = rotulo
      aviso.textContent = ''
    }, certo ? 1800 : 5000)
  })
}

const olhos = [...document.querySelectorAll('.olho')]
let quadro
addEventListener('pointermove', ({ clientX, clientY, pointerType }) => {
  if (parado || pointerType !== 'mouse') return
  cancelAnimationFrame(quadro)
  quadro = requestAnimationFrame(() => {
    for (const olho of olhos) {
      const caixa = olho.getBoundingClientRect()
      if (!caixa.width || caixa.bottom < 0 || caixa.top > innerHeight) continue
      const x = clientX - caixa.left - caixa.width / 2
      const y = clientY - caixa.top - caixa.height / 2
      const longe = Math.hypot(x, y) || 1
      olho.style.transform = `translate(${(x / longe) * 0.45}px, ${(y / longe) * 0.45}px)`
    }
  })
})
