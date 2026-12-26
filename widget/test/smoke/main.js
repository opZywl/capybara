// Smoke test: carrega o preload + renderer REAIS do projeto, dispara cliques e
// verifica que os handlers responderam (DOM muda / IPC chega no main).
const { app, BrowserWindow, ipcMain } = require('electron')
const path = require('node:path')

const ROOT = path.join(__dirname, '..', '..')
const { getUsage } = require(path.join(ROOT, 'usage.js'))

app.commandLine.appendSwitch('disable-features', 'CalculateNativeWinOcclusion')

let gotResize = false
let savedConfig = null
ipcMain.on('resize', () => (gotResize = true))
ipcMain.on('save-config', (_e, patch) => (savedConfig = patch))
ipcMain.on('quit', () => {})
ipcMain.on('open-usage', () => {})
ipcMain.on('auth-start', () => {})

// Estado de cswap fixo pro harness: o app real nunca usa isto, so o teste.
const swapCalls = []
const FAKE_STATE = {
  present: true,
  accounts: {
    activeNumber: 1,
    accounts: [
      {
        number: 1,
        alias: 'star',
        email: 'star@exemplo.com',
        org: null,
        active: true,
        disabled: false,
        five: { pct: 8, resetMs: 3600000, clock: '17:40' },
        seven: { pct: 42, resetMs: 90000000, clock: 'Aug 11' },
        scoped: [],
        ageMs: 60000,
        error: null,
      },
      {
        number: 2,
        alias: 'dev',
        email: 'dev@exemplo.com',
        org: null,
        active: false,
        disabled: true,
        five: null,
        seven: null,
        scoped: [],
        ageMs: null,
        error: null,
      },
    ],
    nextPollMs: null,
    staleCache: false,
  },
  settings: {
    path: 'settings.json',
    values: {
      'autoswitch.threshold': { value: 85, isSet: true },
      'autoswitch.strategy': { value: 'consume-first', isSet: true },
      'autoswitch.weeklyReserve': { value: true, isSet: false },
      'autoswitch.intervalSeconds': { value: 60, isSet: false },
      'autoswitch.cooldownSeconds': { value: 300, isSet: false },
      'autoswitch.hysteresisPct': { value: 10, isSet: false },
      'autoswitch.unhealthyTicks': { value: 3, isSet: false },
      'autoswitch.includeApiKeyAccounts': { value: false, isSet: false },
      'autoswitch.model': { value: null, isSet: false },
      'ui.theme': { value: 'auto', isSet: false },
    },
  },
  auto: { running: false, pid: null, threshold: null, strategy: null, mine: false },
  versao: '0.25.0b1',
  mappings: [],
}
// Uma conta no ar, uma fria e uma que a org bloqueou: os tres estados que a
// tela de aquecimento precisa saber desenhar.
const FAKE_AQUECIMENTO = {
  ultimo: new Date(Date.now() - 30 * 60000).toISOString(),
  total: 3,
  frias: 2,
  contas: [
    { numero: 1, rotulo: '1 (tom)', pct: 4, fria: false, resetMs: 3 * 3600000, quandoIso: new Date(Date.now() - 30 * 60000).toISOString(), falha: null },
    { numero: 2, rotulo: '2 (dev)', pct: null, fria: true, resetMs: null, quandoIso: null, falha: null },
    {
      numero: 9,
      rotulo: '9 (morta)',
      pct: null,
      fria: true,
      resetMs: null,
      quandoIso: null,
      falha: { quando: new Date(Date.now() - 2 * 3600000).toISOString(), motivo: 'Your organization has disabled Claude subscription access' },
    },
  ],
}
let estadoSwap = FAKE_STATE
const respostaDe = {}
ipcMain.handle('swap-action', (_e, action, payload) => {
  swapCalls.push({ action, payload })
  if (respostaDe[action]) return respostaDe[action]
  if (action === 'renew-state') return { ok: true, aquecimento: FAKE_AQUECIMENTO }
  if (String(action).startsWith('renew-')) {
    return { ok: true, message: '1 aquecida - 1 ja quente', aquecimento: FAKE_AQUECIMENTO, state: estadoSwap }
  }
  return { ok: true, message: 'ok', state: estadoSwap }
})

// Repositorios de mentira pro harness: nenhum git roda aqui.
const gitCalls = []
const FAKE_REPOS = [
  { nome: 'projeto-um', dir: 'C:\\repos\\projeto-um', ramo: 'main', mudancas: 3, atras: 8, frente: 0, upstream: 'origin/main', erro: null },
  { nome: 'projeto-dois', dir: 'C:\\repos\\projeto-dois', ramo: 'dev', mudancas: 0, atras: 2, frente: 0, upstream: 'origin/dev', erro: null },
  { nome: 'projeto-tres', dir: 'C:\\repos\\projeto-tres', ramo: 'main', mudancas: 5, atras: 0, frente: 1, upstream: 'origin/main', erro: null },
  { nome: 'projeto-quatro', dir: 'C:\\repos\\projeto-quatro', ramo: 'main', mudancas: 0, atras: 0, frente: 0, upstream: 'origin/main', erro: null },
  { nome: 'projeto-cinco', dir: 'C:\\repos\\projeto-cinco', ramo: 'main', mudancas: 0, atras: 0, frente: 0, upstream: null, erro: 'sem remoto' },
  { nome: 'projeto-seis', dir: 'C:\\repos\\projeto-seis', ramo: '<img/src=x/onerror=window.invadiu=1>', mudancas: 0, atras: 0, frente: 0, upstream: 'origin/main', erro: null, semResposta: true },
]
let varreduraLenta = null
ipcMain.handle('git-action', async (_e, action, payload) => {
  gitCalls.push({ action, payload })
  if (action === 'scan') await varreduraLenta
  return { ok: true, message: 'ok', repos: FAKE_REPOS }
})

// Comandos do capybara: nenhum powershell roda neste harness.
const capyCalls = []
let syncDesligado = false
let ultimoSync = { ageMs: 45 * 60000, parado: false, linha: 'sync ok' }
ipcMain.handle('capy-action', (_e, action, payload) => {
  capyCalls.push({ action, payload })
  return {
    ok: true,
    message: 'ok',
    presente: true,
    ultimoSync,
    syncDesligado,
    raizes: { scan: ['C:\\repos'], extras: [] },
    texto:
      action !== 'run'
        ? undefined
        : payload && payload.cmd === 'skills'
          ? '  capybara-brainstorming     Use antes de qualquer trabalho criativo, pra explorar o que a pessoa quer.\n' +
            '  capybara-writing-plans     Use quando ja existe um pedido claro e falta o plano.\n' +
            '  capybara-using-capybara    Use ao comecar qualquer conversa.'
          : 'saida de exemplo do script',
  }
})

const results = []
const check = (name, pass) => results.push(`${pass ? 'PASS  ' : 'FALHOU'}  ${name}`)

// Espera por condicao em vez de timeout fixo: o fitSize() do renderer depende
// de requestAnimationFrame, que o Chromium estrangula em janela transparente,
// entao "esperar 600ms" fica flaky.
async function waitFor(cond, ms = 5000) {
  const t0 = Date.now()
  for (;;) {
    if (await cond()) return true
    if (Date.now() - t0 > ms) return false
    await new Promise((r) => setTimeout(r, 80))
  }
}

app.whenReady().then(async () => {
  const win = new BrowserWindow({
    // visivel: requestAnimationFrame (usado por fitSize) nao roda em janela oculta
    show: true,
    opacity: 0,
    webPreferences: {
      preload: path.join(ROOT, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  })

  const recusados = []
  win.webContents.on('console-message', (e) => {
    if (/Uncaught/.test(e.message)) results.push(`FALHOU  erro no renderer: ${e.message}`)
    if (/Content Security Policy/.test(e.message)) recusados.push(e.message)
  })

  await win.loadFile(path.join(ROOT, 'renderer', 'index.html'))
  const js = (code) => win.webContents.executeJavaScript(code, true)

  check(
    'window.api tem todos os metodos usados',
    await js(
      `['onUsage','onConfig','onDebugState','quit','resize'].every(k => typeof window.api[k] === 'function')`,
    ),
  )

  win.webContents.send('config', {
    plan: 'max5x',
    alerts: true,
    alertThresholds: [80, 95],
    fireThreshold: 77,
    // valores fora do padrao de proposito: se a tela de aquecimento mostrar
    // 'haiku'/0/marcado, ela nao esta lendo a config de verdade
    aquecerAoAbrir: false,
    aquecerModelo: 'sonnet',
    aquecerStagger: 45,
  })
  win.webContents.send(
    'usage',
    await getUsage({ plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 }),
  )
  // O HTML estatico traz "—" em #week-sub; so render() escreve tokens ali.
  // (Nao usar #status-text: ele vira "ocioso" na Task 5 e o teste ficaria ambiguo.)
  const rendered = await waitFor(async () =>
    /tokens/.test(await js(`document.getElementById('week-sub').textContent`)),
  )
  const wsub = await js(`document.getElementById('week-sub').textContent`)
  check(`onUsage registrado: render() rodou (week-sub="${wsub}")`, rendered)
  // Nao ha checagem de resize aqui: o fitSize() do renderer roda dentro de
  // requestAnimationFrame, que o Chromium estrangula em janela transparente.
  // O comportamento funciona no app real; so nao e observavel neste harness.

  const CONTAS = {
    activeNumber: 1,
    accounts: [
      {
        number: 1,
        alias: 'star',
        email: 'star@exemplo.com',
        plano: 'Max 5x',
        org: null,
        active: true,
        disabled: false,
        five: { pct: 8, resetMs: 3600000, clock: '17:40' },
        seven: { pct: 42, resetMs: 90000000, clock: 'Aug 11 14:00' },
        scoped: [{ name: 'Fable', pct: 17, resetMs: 90000000 }],
        ageMs: 60000,
        error: null,
        saude: 'ok',
        saudeTexto: 'token vivo',
      },
      {
        number: 2,
        alias: 'dev',
        email: 'dev@exemplo.com',
        plano: 'Pro',
        org: null,
        active: false,
        disabled: false,
        five: null,
        seven: null,
        scoped: [],
        ageMs: null,
        error: null,
        saude: 'morto',
        saudeTexto: 'token não responde',
      },
    ],
    nextPollMs: null,
    staleCache: false,
  }
  win.webContents.send('accounts', CONTAS)
  check(
    'contas do cswap renderizadas (2 linhas)',
    await waitFor(
      async () => (await js(`document.querySelectorAll('#accounts-list .acs-row').length`)) === 2,
    ),
  )
  check(
    'conta ativa marcada e conta sem dado mostra travessao',
    await js(
      `document.querySelector('#accounts-list .acs-item').classList.contains('active') &&
       document.querySelectorAll('#accounts-list .acs-item')[1].querySelectorAll('.acs-pct.off').length === 2`,
    ),
  )
  const idadeDoUso = () => js(`(() => { const e = document.getElementById('acs-age'); return e.textContent + '|' + e.className + '|' + e.title })()`)
  const comAtiva = (mudanca, outra) => ({
    ...CONTAS,
    accounts: [{ ...CONTAS.accounts[0], ...mudanca }, { ...CONTAS.accounts[1], ...outra }],
  })
  win.webContents.send('accounts', comAtiva({ ageMs: 4 * 60000 }, { ageMs: 10000 }))
  check(
    'idade do uso e a da conta ativa, nao a da conta consultada por ultimo',
    await waitFor(async () => /^uso · 4min\|\|/.test(await idadeDoUso())),
  )
  win.webContents.send('accounts', comAtiva({ ageMs: 12 * 60000 }))
  check(
    'uso da conta ativa parado ha muito tempo fica marcado como sem atualizar',
    await waitFor(async () => /^uso · 12min · sem atualizar\|velho\|/.test(await idadeDoUso())),
  )
  win.webContents.send('accounts', comAtiva({ ageMs: 4 * 60000, error: 'http-429' }))
  check(
    'ultima consulta do uso que falhou aparece em vermelho com o motivo',
    await waitFor(async () => /^uso · 4min · falhou\|erro\|.*http-429/.test(await idadeDoUso())),
  )
  win.webContents.send('accounts', CONTAS)
  check('uso em dia volta ao normal', await waitFor(async () => /^uso · 1min\|\|/.test(await idadeDoUso())))

  win.webContents.send('profile', { email: 'pessoa.sobrenome@provedor-longo.com', name: null, plan: null })
  check(
    'email do topo aparece inteiro, sem corte',
    await waitFor(async () =>
      js(
        `(() => {
           const e = document.getElementById('ac-email')
           return e.textContent === 'pessoa.sobrenome@provedor-longo.com' &&
                  e.scrollWidth <= e.clientWidth + 1
         })()`,
      ),
    ),
  )
  check(
    'o email fica numa linha propria, abaixo dos botoes',
    await js(
      `document.getElementById('account-chip').getBoundingClientRect().top >=
         document.getElementById('controls').getBoundingClientRect().bottom - 1 &&
       document.getElementById('ac-email').getBoundingClientRect().height < 20`,
    ),
  )

  check(
    'inicial so lista as contas, sem botao de gerenciar',
    await js(
      `!document.querySelector('#accounts button') &&
       document.querySelectorAll('#accounts-list .acs-item').length === 2`,
    ),
  )
  check(
    'o plano aparece ao lado do apelido',
    await js(
      `(() => {
         const b = document.querySelectorAll('#accounts-list .acs-item .plan-badge')
         return b.length === 2 && b[0].textContent === 'Max 5x' && b[1].textContent === 'Pro'
       })()`,
    ),
  )
  check(
    'o status da conta aparece do lado do plano',
    await js(
      `(() => {
         const s = document.querySelectorAll('#accounts-list .acs-item .saude')
         return s.length === 2 &&
                s[0].textContent === 'vivo' && s[0].classList.contains('boa') &&
                s[1].textContent === 'token morto' && s[1].classList.contains('ruim') &&
                s[1].title === 'token não responde'
       })()`,
    ),
  )
  win.webContents.send('log', [
    { hora: '13:28', nivel: 'INFO', texto: 'Switched from account 1 to 2' },
    { hora: '14:51', nivel: 'WARNING', texto: 'Account 1 near limit' },
    { hora: '14:52', nivel: 'ERROR', texto: 'usage fetch failed', tick: true, dia: '08/08' },
  ])
  check(
    'atividade aparece com hora e nivel',
    await waitFor(async () =>
      js(
        `(() => {
           const l = document.querySelectorAll('#log-linhas .log-linha')
           return !document.getElementById('log').hidden && l.length === 3 &&
                  l[0].querySelector('.log-hora').textContent === '13:28' &&
                  l[1].classList.contains('aviso') && l[2].classList.contains('erro') &&
                  l[2].querySelector('.log-hora').textContent === '08/08 14:52'
         })()`,
      ),
    ),
  )
  check(
    'atividade comeca recolhida e expande no clique',
    (await js(`getComputedStyle(document.getElementById('log-linhas')).maxHeight`)) === '42px' &&
      (await js(
        `document.getElementById('log-head').click();
         getComputedStyle(document.getElementById('log-linhas')).maxHeight`,
      )) === '220px',
  )
  await js(`document.getElementById('log-head').click()`)
  check(
    'cada limite vira uma linha com rotulo, barra, % e quando zera',
    await js(
      `(() => {
         const item = document.querySelector('#accounts-list .acs-item')
         const ms = item.querySelectorAll('.acs-m')
         return ms.length === 3 &&
                ms[0].querySelector('.acs-lbl').textContent === '5h' &&
                /^(\\d{2}\\/\\d{2} )?\\d{2}:\\d{2} · /.test(ms[0].querySelector('.acs-when').textContent) &&
                ms[1].querySelector('.acs-lbl').textContent === '7d' &&
                ms[2].classList.contains('modelo') &&
                ms[2].querySelector('.acs-lbl').textContent === 'Fable'
       })()`,
    ),
  )
  check(
    'limite do Fable aparece em por modelo mesmo sem gasto',
    await js(
      `(() => {
         const linhas = [...document.querySelectorAll('#bymodel-list .mrow')]
         const fable = linhas.find((l) => l.querySelector('.mname').textContent === 'Fable')
         return !!fable && fable.querySelector('.mval').textContent === '—' &&
                fable.querySelector('.mlim').textContent === '17%'
       })()`,
    ),
  )
  check(
    'marca no canto leva pro site',
    await js(
      `document.getElementById('brand').textContent === 'capybara' &&
       typeof window.api.openSite === 'function'`,
    ),
  )
  await js(`document.querySelectorAll('#accounts-list .acs-item')[1].querySelector('.acs-row').click()`)
  check(
    'clicar numa conta da inicial ja troca de conta',
    await waitFor(async () => swapCalls.some((c) => c.action === 'switch' && c.payload.id === 2)),
  )
  await js(
    `document.querySelector('#accounts-list .acs-row').dispatchEvent(
       new MouseEvent('contextmenu', { bubbles: true, clientX: 40, clientY: 40 }))`,
  )
  check(
    'botao direito abre o menu de contexto da conta, sem o campo de texto',
    await js(
      `!document.getElementById('ctx').hidden &&
       getComputedStyle(document.getElementById('ctx-form')).display === 'none' &&
       [...document.querySelectorAll('#ctx-items button')].some(b => b.textContent === 'apelido')`,
    ),
  )
  const itensCtx = JSON.parse(
    await js(`JSON.stringify([...document.querySelectorAll('#ctx-items button')].map(b => b.textContent))`),
  )
  check(
    `menu de contexto tem tudo que a conta precisa (${itensCtx.join(', ')})`,
    ['apelido', 'mover de slot', 'trocar de slot com', 'pasta fixa', 'exportar esta conta', 'remover'].every((i) =>
      itensCtx.includes(i),
    ),
  )
  check(
    'menu de contexto sem reticencias e com texto inteiro',
    await js(
      `(() => {
         const bs = [...document.querySelectorAll('#ctx-items button')]
         return bs.every(b => !/[.…]{1,3}$/.test(b.textContent)) &&
                bs.every(b => b.scrollWidth <= b.clientWidth + 1)
       })()`,
    ),
  )
  check(
    'clicar em apelido troca a lista pelo campo de texto',
    await js(
      `[...document.querySelectorAll('#ctx-items button')].find(b => b.textContent === 'apelido').click();
       getComputedStyle(document.getElementById('ctx-items')).display === 'none' &&
       getComputedStyle(document.getElementById('ctx-form')).display === 'flex'`,
    ),
  )
  await js(
    `document.getElementById('ctx-field').value = 'principal';
     document.getElementById('ctx-ok').click()`,
  )
  check(
    'apelido digitado no menu vira alias-set no cswap',
    await waitFor(async () =>
      swapCalls.some((c) => c.action === 'alias-set' && c.payload.name === 'principal'),
    ),
  )

  check(
    'configuracoes mostram o estado do auto',
    await waitFor(
      async () => (await js(`document.getElementById('set-swap-state').textContent`)) === 'auto desligado',
    ),
  )
  check(
    'botao da barra abre o painel direto da inicial',
    await js(
      `document.getElementById('swapbtn').click();
       document.body.classList.contains('swap-open') &&
       document.querySelector('.sw-view[data-view="menu"]').classList.contains('on') &&
       [...document.querySelectorAll('#sw-body .sw-item')].some(b => b.textContent.includes('adicionar conta'))`,
    ),
  )
  check(
    'fechar vindo da barra volta pra inicial, nao pras configuracoes',
    await js(
      `document.getElementById('sw-close').click();
       !document.body.classList.contains('swap-open') &&
       !document.body.classList.contains('settings-open')`,
    ),
  )
  check(
    'painel do cswap abre no menu, sem rolagem',
    await js(
      `document.getElementById('gear').click();
       document.getElementById('set-swap-open').click();
       document.body.classList.contains('swap-open') &&
       document.querySelector('.sw-view[data-view="menu"]').classList.contains('on') &&
       getComputedStyle(document.getElementById('swap')).overflowY !== 'auto'`,
    ),
  )
  check(
    'menu leva pra tela de contas e o voltar retorna',
    (await js(
      `document.querySelector('.sw-item[data-go="contas"]').click();
       document.querySelector('.sw-view[data-view="contas"]').classList.contains('on') &&
       document.querySelectorAll('#sw-accounts .swa').length === 2 &&
       document.getElementById('sw-title').textContent`,
    )) === 'todas as contas' &&
      (await js(
        `document.getElementById('sw-back').click();
         document.querySelector('.sw-view[data-view="menu"]').classList.contains('on')`,
      )),
  )
  check(
    'menu tem a tela de aquecer contas, com quantas estao frias',
    (await js(
      `document.getElementById('sw-back').click();
       document.querySelector('.sw-item[data-go="aquecer"]').click();
       document.querySelector('.sw-view[data-view="aquecer"]').classList.contains('on') &&
       document.getElementById('sw-title').textContent`,
    )) === 'aquecer contas' &&
      // a lista vem de uma ida ao main, entao ela chega depois do clique
      (await waitFor(async () => (await js(`document.getElementById('sw-n-aquecer').textContent`)) === '2 frias ›')),
  )
  check(
    'cada conta mostra o proprio estado: no ar, fria e sem acesso',
    await waitFor(
      async () =>
        (await js(
          `[...document.querySelectorAll('#sw-aq-lista .aq-row')].map(r => r.querySelector('.aq-estado').textContent).join('|')`,
        )) === 'no ar|fria|sem acesso',
    ),
  )
  check(
    'as preferencias vem da config, sem depender de abrir a engrenagem',
    await waitFor(async () => {
      const v = await js(
        `[document.getElementById('sw-aq-boot').checked,
          document.getElementById('sw-aq-modelo').value,
          document.getElementById('sw-aq-stagger').value].join('|')`,
      )
      return v === 'false|sonnet|45'
    }),
    await js(
      `[document.getElementById('sw-aq-boot').checked,
        document.getElementById('sw-aq-modelo').value,
        document.getElementById('sw-aq-stagger').value].join('|')`,
    ),
  )
  check(
    'a conta bloqueada explica o motivo ao passar o mouse',
    await waitFor(async () => {
      const t = await js(`document.querySelector('#sw-aq-lista .aq-row.aq-erro')?.getAttribute('title') || ''`)
      return t.includes('organization has disabled')
    }),
  )
  check(
    'tela de auto-switch traz os valores do cswap',
    await js(
      `document.querySelector('.sw-item[data-go="auto"]').click();
       document.getElementById('sw-threshold').value === '85' &&
       document.getElementById('sw-strategy').value === 'consume-first' &&
       document.getElementById('sw-reserva').checked === true`,
    ),
  )
  // O painel ignora clique enquanto outro comando roda, entao insiste ate o
  // comando chegar no main (ou desistir no tempo limite).
  const clicaEspera = async (id, acao, ms = 6000) => {
    const t0 = Date.now()
    for (;;) {
      await js(`document.getElementById('${id}').click()`)
      if (await waitFor(async () => swapCalls.some((c) => c.action === acao), 700)) {
        return waitFor(async () => !(await js(`document.body.classList.contains('sw-busy')`)), 3000)
      }
      if (Date.now() - t0 > ms) return false
    }
  }
  check(
    'checar agora e simular chamam o auto --once',
    (await clicaEspera('sw-once', 'auto-once')) && (await clicaEspera('sw-dry', 'auto-dry')),
  )
  await js(
    `document.getElementById('sw-back').click(); document.querySelector('.sw-item[data-go="aquecer"]').click()`,
  )
  check(
    'aquecer, forcar e simular mandam a acao certa pro main',
    (await clicaEspera('sw-aq-run', 'renew-all')) &&
      (await clicaEspera('sw-aq-force', 'renew-force')) &&
      (await clicaEspera('sw-aq-dry', 'renew-dry')),
  )
  check(
    'clicar numa conta da lista aquece so ela',
    await (async () => {
      const t0 = Date.now()
      for (;;) {
        await js(`document.querySelector('#sw-aq-lista .aq-row[data-n="2"]').click()`)
        if (await waitFor(async () => swapCalls.some((c) => c.action === 'renew-one' && c.payload && c.payload.id === '2'), 700)) return true
        if (Date.now() - t0 > 6000) return false
      }
    })(),
  )
  await js(
    `document.getElementById('sw-back').click(); document.querySelector('.sw-item[data-go="contas"]').click()`,
  )
  check(
    'tela de contas tem rotacionar e proxima disponivel',
    (await clicaEspera('sw-switch-rotate', 'switch-rotate')) &&
      (await clicaEspera('sw-switch-next', 'switch-next')),
  )
  check(
    'valores padrao listam as chaves com origem',
    await js(
      `document.getElementById('sw-back').click();
       document.querySelector('.sw-item[data-go="padroes"]').click();
       document.querySelectorAll('#sw-padroes .swp').length === 10 &&
       document.querySelectorAll('#sw-padroes .swp.set').length === 2 &&
       document.querySelectorAll('#sw-padroes .swp.set button').length === 2`,
    ),
  )
  check(
    'voltar ao padrao dispara config-unset da chave',
    (await js(`document.querySelector('#sw-padroes .swp.set button').click(); true`)) &&
      (await waitFor(async () =>
        swapCalls.some((c) => c.action === 'config-unset' && c.payload.key.startsWith('autoswitch.')),
      )),
  )
  check(
    'diagnostico mostra a versao e roda os comandos',
    (await js(
      `document.getElementById('sw-back').click();
       document.querySelector('.sw-item[data-go="diagnostico"]').click();
       document.getElementById('sw-versao-txt').textContent === '0.25.0b1'`,
    )) &&
      (await clicaEspera('sw-token-status', 'token-status')) &&
      (await clicaEspera('sw-upgrade', 'upgrade')),
  )
  check(
    'adicionar conta manda apelido e slot',
    (await js(
      `document.getElementById('sw-back').click();
       document.querySelector('.sw-item[data-go="add"]').click();
       document.getElementById('sw-add-alias').value = 'nova';
       document.getElementById('sw-add-slot').value = '7';
       document.getElementById('sw-add').click(); true`,
    )) &&
      (await waitFor(async () =>
        swapCalls.some((c) => c.action === 'add' && c.payload.alias === 'nova' && c.payload.slot === '7'),
      )),
  )
  await js(
    `document.getElementById('sw-back').click();
     document.querySelector('.sw-item[data-go="backup"]').click();
     document.getElementById('sw-exp-full').checked = true;
     document.getElementById('sw-imp-force').checked = true`,
  )
  check(
    'backup manda --full e --force',
    (await clicaEspera('sw-export', 'export')) &&
      (await clicaEspera('sw-import', 'import')) &&
      swapCalls.some((c) => c.action === 'export' && c.payload.completo === true) &&
      swapCalls.some((c) => c.action === 'import' && c.payload.sobrescrever === true),
  )
  // levar tudo de uma vez: sem conta escolhida, o cswap exporta a rotacao toda
  await js(`document.getElementById('sw-exp-conta').value = '2'`)
  swapCalls.length = 0
  check(
    'exportar todas ignora a conta escolhida no seletor',
    (await clicaEspera('sw-export-all', 'export')) &&
      swapCalls.some((c) => c.action === 'export' && !c.payload.id),
    JSON.stringify(swapCalls.map((c) => c.payload)),
  )
  swapCalls.length = 0
  check(
    'exportar a escolhida manda o numero da conta',
    (await clicaEspera('sw-export', 'export')) &&
      swapCalls.some((c) => c.action === 'export' && c.payload.id === '2'),
  )
  await js(`document.getElementById('sw-back').click(); document.querySelector('.sw-item[data-go="auto"]').click()`)
  check(
    'uma tela por vez fica visivel',
    (await js(`[...document.querySelectorAll('#sw-body .sw-view')].filter(v => v.classList.contains('on')).length`)) ===
      1,
  )
  await js(`document.getElementById('sw-back').click(); document.getElementById('sw-auto-btn').click()`)
  check(
    'botao ativar dispara auto-start',
    await waitFor(async () => swapCalls.some((c) => c.action === 'auto-start')),
  )
  check(
    'fechar o painel volta para configuracoes',
    await js(
      `document.getElementById('sw-close').click();
       document.body.classList.contains('settings-open') && !document.body.classList.contains('swap-open')`,
    ),
  )
  await js(`document.getElementById('set-cancel').click()`)

  check(
    'painel do capybara abre pelo botao proprio, no menu',
    await js(
      `document.getElementById('capybtn').click();
       document.body.classList.contains('capy-open') &&
       document.querySelector('.capy-view[data-view="menu"]').classList.contains('on') &&
       [...document.querySelectorAll('#capy-body .capy-item')].length === 6`,
    ),
  )
  check(
    'menu mostra quando foi o ultimo sync',
    await waitFor(
      async () => (await js(`document.getElementById('capy-sync-txt').textContent`)) === 'último sync há 45min',
    ),
  )
  check(
    'sincronizar agora chama o sync do repo',
    (await js(`document.getElementById('capy-sync').click()`)) === undefined &&
      (await waitFor(async () => capyCalls.some((c) => c.action === 'run' && c.payload.cmd === 'sync'))),
  )
  check(
    'saida do script aparece no painel',
    await waitFor(async () =>
      js(
        `!document.getElementById('capy-out').hidden &&
         document.getElementById('capy-out').textContent === 'saida de exemplo do script'`,
      ),
    ),
  )
  syncDesligado = true
  check(
    'com o envio desligado, o menu avisa em vez de mostrar a hora do ultimo sync',
    (await js(`document.getElementById('capy-sync').click()`)) === undefined &&
      (await waitFor(
        async () =>
          (await js(`document.getElementById('capy-sync-txt').textContent`)) === 'envio de memórias desligado neste PC',
      )),
  )
  syncDesligado = false
  ultimoSync = { ageMs: 3 * 3600000, parado: true, linha: 'nao rodou' }
  check(
    'sync que falhou aparece como envio parado, sem a bolinha verde',
    (await js(`document.getElementById('capy-sync').click()`)) === undefined &&
      (await waitFor(() =>
        js(`document.getElementById('capy-sync-txt').textContent === 'envio parado · último há 3h' && !document.body.classList.contains('capy-recente')`),
      )),
  )
  ultimoSync = { ageMs: 45 * 60000, parado: false, linha: 'sync ok' }
  check(
    'skills viram cartoes com nome e descricao, nao um paredao de texto',
    (await js(
      `document.getElementById('capy-back').click();
       document.querySelector('.capy-item[data-go="skills"]').click();
       document.querySelector('.capy-view[data-view="skills"] [data-args="list"]').click(); true`,
    )) &&
      (await waitFor(async () =>
        js(
          `(() => {
             const itens = [...document.querySelectorAll('#capy-lista .capy-skill')]
             return itens.length === 3 &&
                    document.getElementById('capy-out').hidden &&
                    itens[0].querySelector('.capy-skill-nome').textContent === 'brainstorming' &&
                    itens[0].querySelector('.capy-skill-desc').textContent.startsWith('Use antes')
           })()`,
        ),
      )),
  )
  check(
    'saida que nao e lista continua como texto puro',
    (await js(
      `document.getElementById('capy-back').click();
       document.querySelector('.capy-item[data-go="projetos"]').click();
       document.querySelector('.capy-view[data-view="projetos"] [data-cmd="status"]').click(); true`,
    )) &&
      (await waitFor(async () =>
        js(
          `!document.getElementById('capy-out').hidden &&
           document.getElementById('capy-lista').hidden`,
        ),
      )),
  )

  check(
    'manutencao roda doctor, snapshot, permissoes e testes',
    await js(
      `document.getElementById('capy-back').click();
       document.querySelector('.capy-item[data-go="manutencao"]').click();
       [...document.querySelectorAll('.capy-view[data-view="manutencao"] [data-cmd]')].map(b => b.dataset.cmd).join(',')`,
    ) === 'doctor,doctor,snapshot,permissions,testes',
  )
  check(
    'busca na memoria exige termo e depois manda o comando',
    (await js(
      `document.getElementById('capy-back').click();
       document.querySelector('.capy-item[data-go="buscar"]').click();
       document.getElementById('capy-busca-memoria').click();
       document.getElementById('capy-log').textContent`,
    )) === 'escreva o que procurar' &&
      (await js(
        `document.getElementById('capy-termo').value = 'anotacao';
         document.getElementById('capy-busca-memoria').click(); true`,
      )) &&
      (await waitFor(async () =>
        capyCalls.some((c) => c.payload.cmd === 'search-memory' && c.payload.args[0] === 'anotacao'),
      )),
  )
  check(
    'restaurar memoria pede confirmacao antes de rodar',
    (await js(
      `document.getElementById('capy-back').click();
       document.querySelector('.capy-item[data-go="memoria"]').click();
       document.getElementById('capy-proj').value = 'projeto-um';
       document.getElementById('capy-restore').click();
       document.getElementById('capy-restore').textContent`,
    )) === 'Confirmar projeto-um' &&
      !capyCalls.some((c) => c.payload && c.payload.cmd === 'restore') &&
      (await js(`document.getElementById('capy-restore').click(); true`)) &&
      (await waitFor(async () =>
        capyCalls.some((c) => c.payload.cmd === 'restore' && c.payload.args[0] === 'projeto-um'),
      )),
  )
  check(
    'pastas do sync listam as raizes configuradas',
    await js(
      `document.getElementById('capy-back').click();
       document.querySelector('.capy-item[data-go="pastas"]').click();
       document.querySelectorAll('#capy-raizes .swm').length === 1 &&
       document.getElementById('capy-raizes').textContent.includes('C:\\\\repos')`,
    ),
  )
  await js(`document.getElementById('capy-close').click()`)

  check(
    'painel de repositorios abre pelo botao do github',
    await js(
      `document.getElementById('gitbtn').click();
       document.body.classList.contains('git-open') &&
       !document.body.classList.contains('swap-open')`,
    ),
  )
  check(
    'atrasados aparecem por padrao, com contadores por grupo',
    await waitFor(async () =>
      js(
        `(() => {
           const rows = [...document.querySelectorAll('#git-lista .git-row')]
           const chips = [...document.querySelectorAll('.git-chip')].map(c => c.textContent)
           return rows.length === 2 &&
                  rows[0].textContent.includes('projeto-um') &&
                  rows[0].textContent.includes('↓8') &&
                  chips.some(c => c.startsWith('2atrasados')) &&
                  chips.some(c => c.startsWith('2com mudanças')) &&
                  document.body.classList.contains('git-atrasado')
         })()`,
      ),
    ),
  )
  check(
    'trocar de grupo filtra a lista',
    await js(
      `[...document.querySelectorAll('.git-chip')].find(c => c.textContent.includes('sem remoto')).click();
       document.querySelectorAll('#git-lista .git-row').length === 1 &&
       document.querySelector('#git-lista .git-row').textContent.includes('projeto-cinco')`,
    ),
  )
  check(
    'projeto que nao respondeu fica fora dos em dia, no grupo dele',
    await js(
      `(() => {
         const chips = [...document.querySelectorAll('.git-chip')]
         const mudos = chips.find(c => c.textContent.includes('sem resposta'))
         const contagem = chips.some(c => c.textContent === '1em dia') && mudos.textContent === '1sem resposta'
         mudos.click()
         const linhas = [...document.querySelectorAll('#git-lista .git-row')]
         return contagem && linhas.length === 1 && linhas[0].querySelector('.git-tag').textContent === 'sem resposta'
       })()`,
    ),
  )
  check(
    'nome de branch com HTML aparece como texto e nao vira elemento',
    await js(
      `document.querySelector('#git-lista .git-ramo').textContent === '<img/src=x/onerror=window.invadiu=1>' &&
       !document.querySelector('#git-lista img')`,
    ),
  )
  await js(`document.body.insertAdjacentHTML('beforeend', '<img id="intruso" src="x" onerror="window.invadiu = 1">'); true`)
  await new Promise((r) => setTimeout(r, 300))
  check(
    'a pagina recusa script embutido no HTML',
    await js(`document.getElementById('intruso').remove(); window.invadiu === undefined`),
  )
  check(
    'clicar num projeto pede o pull dele',
    (await js(
      `[...document.querySelectorAll('.git-chip')].find(c => c.textContent.includes('atrasados')).click();
       document.querySelector('#git-lista .git-row').click(); true`,
    )) &&
      (await waitFor(async () =>
        gitCalls.some((c) => c.action === 'pull' && c.payload.dir === 'C:\\repos\\projeto-um'),
      )),
  )
  check(
    'verificar e atualizar todos chamam o main',
    (await js(`document.getElementById('git-check').click()`)) === undefined &&
      (await waitFor(async () => gitCalls.some((c) => c.action === 'check'))) &&
      (await js(`document.getElementById('git-pull').click()`)) === undefined &&
      (await waitFor(async () => gitCalls.some((c) => c.action === 'pull-all'))),
  )
  await waitFor(() => js(`!gitBusy`))
  await js(`document.getElementById('git-close').click()`)

  const pedidosGit = (acao) => gitCalls.filter((c) => c.action === acao).length
  const varredurasFeitas = pedidosGit('scan')
  const buscasFeitas = pedidosGit('check')
  let terminaVarredura
  varreduraLenta = new Promise((r) => (terminaVarredura = r))
  await js(`varreGitSeVisivel()`)
  await waitFor(async () => pedidosGit('scan') === varredurasFeitas + 1)
  await js(`document.getElementById('gitbtn').click()`)
  check(
    'com a varredura automatica rodando, o painel de projetos abre sem travar',
    await waitFor(() => js(`document.body.classList.contains('git-open') && !document.body.classList.contains('git-busy') && document.querySelectorAll('#git-lista .git-row').length > 0`)),
  )
  await js(`document.getElementById('git-check').click()`)
  await new Promise((r) => setTimeout(r, 300))
  const esperouVarredura = pedidosGit('check') === buscasFeitas
  varreduraLenta = null
  terminaVarredura()
  check(
    'acao pedida durante a varredura automatica espera ela acabar e roda',
    esperouVarredura && (await waitFor(async () => pedidosGit('check') === buscasFeitas + 1)),
  )
  await waitFor(() => js(`!gitBusy`))
  await js(`document.getElementById('git-close').click()`)

  check('configuracoes fechadas, o SMIL das engrenagens e da chave de fenda fica pausado', await js(`document.getElementById('gears').animationsPaused() && document.getElementById('claude').animationsPaused()`))
  check(
    'clique no #gear abre configuracoes',
    await js(`document.getElementById('gear').click(); document.body.classList.contains('settings-open')`),
  )
  check(
    'configuracoes abertas, o SMIL volta a rodar',
    await js(`!document.getElementById('gears').animationsPaused() && !document.getElementById('claude').animationsPaused()`),
  )
  check(
    'config recebida: campo fire mostra o valor salvo (77)',
    (await js(`document.getElementById('set-fire').value`)) === '77',
  )
  check(
    'stepper aumenta o campo',
    (await js(
      `document.querySelector('.num-btn[data-for="set-fire"][data-step="1"]').click();
       document.getElementById('set-fire').value`,
    )) === '78',
  )
  check(
    'clique em Cancelar fecha configuracoes',
    await js(`document.getElementById('set-cancel').click(); !document.body.classList.contains('settings-open')`),
  )
  check('fechar configuracoes pausa o SMIL de novo', await js(`document.getElementById('gears').animationsPaused() && document.getElementById('claude').animationsPaused()`))
  // parado, pra ver a cena da hora; trabalhando o bicho no laptop tem prioridade
  const usoParado = await getUsage({ plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 })
  usoParado.active = false
  usoParado.sleeping = false
  win.webContents.send('usage', usoParado)
  await waitFor(async () => (await js(`estadoAtual`)) !== 'working')
  await js(`document.getElementById('min').click()`)
  const cena = JSON.parse(
    await js(
      `JSON.stringify({
         colapsado: document.body.classList.contains('collapsed'),
         cenaOn: document.body.classList.contains('cena-on'),
         retangulos: document.getElementById('cena').querySelectorAll('rect').length,
         viewBox: document.getElementById('cena').getAttribute('viewBox'),
         visivel: getComputedStyle(document.getElementById('cena')).display,
         hora: new Date().getHours(),
       })`,
    ),
  )
  const esperada = cena.hora >= 6 && cena.hora < 18 ? '0 0 108 43' : '0 0 118 39'
  check(
    `cena da hora aparece ao minimizar (${JSON.stringify(cena)})`,
    cena.colapsado && cena.cenaOn && cena.visivel === 'block' &&
      cena.retangulos > 40 && cena.viewBox === esperada,
  )
    const grupos = JSON.parse(
    await js(
      `JSON.stringify(
         [...document.querySelectorAll('#cena > g')].map((g) => ({
           nome: g.getAttribute('class'),
           pedacos: g.children.length,
           animados: [...g.children].filter((c) => getComputedStyle(c).animationName !== 'none').length,
           atrasos: new Set([...g.children].map((c) => c.style.animationDelay)).size,
         })))`,
    ),
  )
  const porNome = Object.fromEntries(grupos.map((g) => [g.nome, g]))
  check(
    `cena vem separada em grupos (${grupos.map((g) => g.nome + ':' + g.pedacos).join(' ')})`,
    grupos.length >= 4 && grupos.every((g) => g.nome.startsWith('cg-')),
  )
  check(
    'cenario fica parado e o resto tem animacao propria',
    grupos.every((g) =>
      g.nome === 'cg-fundo'
        ? g.animados === 0
        : g.nome === 'cg-olho' || g.nome === 'cg-boca' || g.animados === g.pedacos,
    ),
  )
  check(
    'a pupila segue o cursor por transicao e a piscada e separada dela',
    (await js(
      `(() => {
         const p = document.querySelector('#cena .olho-pupila')
         const b = document.querySelector('#cena .olho-piscar')
         const ep = getComputedStyle(p)
         const eb = getComputedStyle(b)
         return ep.animationName === 'none' &&
                ep.transitionProperty.includes('transform') &&
                eb.animationName === 'olho-pisca'
       })()`,
    )) === true,
  )
  check(
    'a boca existe e recebe a moeda no lugar certo',
    (await js(
      `(() => {
         const vao = document.querySelector('#cena .boca-vao')
         if (!vao) return false
         const [bx, by] = pontoDaBoca()
         return bx > 0 && bx < 86 && by > 0 && by < 77
       })()`,
    )) === true,
  )
  check(
    'trocar de cena no meio da mordida encerra a animacao da boca',
    (await js(
      `(() => {
         const cena = cenaAtual
         chomp()
         const mordida = document.querySelector('#cena .boca-vao').getAnimations()
         desenhaCena(cena === 'sleeping' ? 'happy' : 'sleeping')
         const paradas = mordida.length > 0 && mordida.every((a) => a.playState === 'idle')
         desenhaCena(cena)
         return paradas
       })()`,
    )) === true,
  )
  check(
    'a orbita do olho e maior que o vazio do desenho',
    (await js(
      `(() => {
         const f = document.querySelector('#cena .olho-fundo')
         const c = CENAS[cenaAtual]
         return +f.getAttribute('width') > c.olhos[0][2] && +f.getAttribute('height') > c.olhos[0][3]
       })()`,
    )) === true,
  )
  // de noite sao as estrelas piscando, de dia as nuvens passeando
  const salpicado = porNome['cg-estrelas'] || porNome['cg-nuvens']
  check(
    `o ceu se mexe em tempos diferentes (${salpicado ? `${salpicado.nome}: ${salpicado.atrasos} atrasos` : 'nenhum grupo de ceu'})`,
    !!salpicado && salpicado.pedacos > 3 && salpicado.atrasos > 3,
  )
  await js(`document.getElementById('min').click()`)

  const trabalhando = await getUsage({ plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 })
  trabalhando.active = true
  trabalhando.sleeping = false
  win.webContents.send('usage', trabalhando)
  check(
    'trabalhando mostra a capivara no laptop, com olho que segue o cursor',
    await waitFor(async () =>
      js(
        `(() => {
           const svg = document.getElementById('cena')
           const p = svg.querySelector('.olho-pupila')
           if (!p) return false
           window.dispatchEvent(new MouseEvent('mousemove', { clientX: 5, clientY: 5 }))
           const esq = p.style.transform
           window.dispatchEvent(new MouseEvent('mousemove', { clientX: 900, clientY: 500 }))
           const anim = getComputedStyle(svg).animationName.split(',')[0].trim()
           return (cenaAtual === 'working' || cenaAtual === 'star') &&
                  document.body.classList.contains('cena-trabalho') &&
                  (anim === 'cena-teclado' || anim === 'cena-varinha') &&
                  !!svg.querySelector('.olho-fundo') &&
                  esq !== p.style.transform
         })()`,
      ),
    ),
  )
  const mordida = JSON.parse(
    await js(
      `(async () => {
         const cena = document.getElementById('cena')
         const anima = Element.prototype.animate
         let mola = null
         Element.prototype.animate = function (...args) {
           const a = anima.apply(this, args)
           if (this === cena) mola = a
           return a
         }
         nibble()
         Element.prototype.animate = anima
         if (!mola) return JSON.stringify({ mola: null })
         await new Promise((r) => setTimeout(r, 450))
         const teclado = cena.getAnimations().find((a) => a.animationName === 'cena-teclado')
         if (!teclado) return JSON.stringify({ mola: mola.playState, teclado: null })
         const t0 = teclado.currentTime
         await new Promise((r) => setTimeout(r, 300))
         return JSON.stringify({ mola: mola.playState, avancou: Math.round(teclado.currentTime - t0) })
       })()`,
    ),
  )
  check(
    `a mordida sai do #cena quando acaba e o balanco do teclado segue avancando (${JSON.stringify(mordida)})`,
    mordida.mola === 'idle' && mordida.avancou >= 200,
  )

  const executando = await getUsage({ plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 })
  executando.active = true
  executando.sleeping = false
  executando.activity = 'running'
  win.webContents.send('usage', executando)
  await waitFor(async () => (await js(`cenaAtual`)) === 'star')
  const estrela = JSON.parse(
    await js(
      `(() => {
         const raios = [...document.querySelectorAll('#cena .cg-brilho > g')]
         return JSON.stringify({
           cena: cenaAtual,
           raios: raios.length,
           cintilam: raios.filter((r) => getComputedStyle(r).animationName === 'cena-cintila').length,
           atrasos: new Set(raios.map((r) => r.style.animationDelay)).size,
           varinha: getComputedStyle(document.getElementById('cena')).animationName.split(',')[0].trim() === 'cena-varinha',
           olho: !!document.querySelector('#cena .olho-pupila'),
           boca: !!document.querySelector('#cena .boca-vao'),
         })
       })()`,
    ),
  )
  check(
    `executando usa a capivara da varinha, com a estrela cintilando (${JSON.stringify(estrela)})`,
    estrela.cena === 'star' && estrela.raios >= 4 && estrela.cintilam === estrela.raios &&
      estrela.atrasos > 1 && estrela.varinha && estrela.olho && estrela.boca,
  )

  const dormindo = await getUsage({ plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 })
  dormindo.active = false
  dormindo.sleeping = true
  win.webContents.send('usage', dormindo)
  await waitFor(async () => (await js(`cenaAtual`)) === 'sleeping')
  const sono = JSON.parse(
    await js(
      `(() => {
         const corpo = [...document.querySelectorAll('#cena .cg-corpo > g')]
         const zzz = [...document.querySelectorAll('#cena .cg-zzz > g')]
         return JSON.stringify({
           cena: cenaAtual,
           ronca: corpo.length > 0 && corpo.every((c) => getComputedStyle(c).animationName === 'cena-ronca'),
           zzz: zzz.length,
           sobem: zzz.filter((z) => getComputedStyle(z).animationName === 'cena-sobe').length,
           atrasos: new Set(zzz.map((z) => z.style.animationDelay)).size,
         })
       })()`,
    ),
  )
  check(
    `dormindo respira devagar e solta zzz em tempos diferentes (${JSON.stringify(sono)})`,
    sono.ronca && sono.zzz >= 2 && sono.sobem === sono.zzz && sono.atrasos > 1,
  )

  // parado alterna entre as duas capivaras ociosas
  const parado = await getUsage({ plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 })
  parado.active = false
  parado.sleeping = false
  win.webContents.send('usage', parado)
  await waitFor(async () => (await js(`OCIOSAS.includes(cenaAtual)`)) === true)
  const ociosas = JSON.parse(
    await js(
      `(() => {
         const voltas = []
         pctAgora = 70 // fora das faixas de humor: so as quatro fixas
         for (let i = 0; i < RODIZIO.length; i++) {
           voltas.push({
             cena: cenaAtual,
             pedacos: document.querySelectorAll('#cena .cg-bicho > g').length,
             mexe: [...document.querySelectorAll('#cena .cg-bicho > g')]
               .every((g) => getComputedStyle(g).animationName !== 'none'),
             pupilas: document.querySelectorAll('#cena .olho-pupila').length,
             vidro: document.querySelectorAll('#cena .vidro-brilho').length,
             reflexo: [...document.querySelectorAll('#cena .vidro-brilho')]
               .every((v) => getComputedStyle(v).animationName === 'cena-reflexo'),
           })
           ociosaVirouEm = 0
           aplicaCena('idle', null)
         }
         return JSON.stringify(voltas)
       })()`,
    ),
  )
  const ociosasEsperadas = ['idle', 'capybara', 'ocioso1', 'ocioso0']
  const nomes = ociosas.map((o) => o.cena)
  check(
    `parado passa por todas as capivaras ociosas (${nomes.join(' -> ')})`,
    ociosasEsperadas.every((n) => nomes.includes(n)) &&
      nomes.every((n) => ociosasEsperadas.includes(n)),
  )
  const vezes = (n) => nomes.filter((x) => x === n).length
  check(
    `a de oculos e a que mais aparece (oculos ${vezes('ocioso0')} · frente ${vezes('capybara')} · perfil ${vezes('idle')}+${vezes('ocioso1')})`,
    vezes('ocioso0') >= nomes.length / 2 &&
      vezes('ocioso0') > vezes('capybara') &&
      vezes('capybara') > vezes('idle'),
  )
  check(
    `uma volta inteira do rodizio nao passa de 1 minuto (${await js(`(RODIZIO.length * OCIOSA_TROCA_MS) / 1000`)}s)`,
    (await js(`RODIZIO.length * OCIOSA_TROCA_MS`)) <= 60000,
  )

  // parado, o rodizio muda com o quanto ja foi gasto da sessao
  const humor = JSON.parse(
    await js(
      `JSON.stringify({
         quase: rodizioDaVez(5).filter((n) => n === 'happy').length,
         dezExato: rodizioDaVez(10).includes('happy'),
         meio: rodizioDaVez(40).filter((n) => n === 'swimming').length,
         borda25: rodizioDaVez(25).includes('swimming'),
         borda60: rodizioDaVez(60).includes('swimming'),
         fixas: RODIZIO.length,
         entre: rodizioDaVez(70),
         semDado: rodizioDaVez(null),
         festaNaoNada: rodizioDaVez(5).includes('swimming'),
       })`,
    ),
  )
  check(
    `gastando quase nada, a capivara de festa entra no rodizio (${humor.quase}x)`,
    humor.quase >= 2 && humor.dezExato && !humor.festaNaoNada,
  )
  check(
    `no meio do caminho, a capivara boiando entra (${humor.meio}x, bordas ${humor.borda25}/${humor.borda60})`,
    humor.meio >= 2 && humor.borda25 && humor.borda60,
  )
  check(
    'fora das faixas o rodizio fica so com as fixas',
    humor.entre.length === humor.fixas && humor.semDado.length === humor.fixas,
  )
  check(
    `toda capivara ociosa se mexe (${ociosas.map((o) => o.cena + ':' + o.pedacos).join(' ')})`,
    ociosas.every((o) => o.pedacos > 0 && o.mexe),
  )
  const cara = ociosas.find((o) => o.cena === 'capybara')
  check(
    `a capivara de frente tem os dois olhos seguindo o cursor (${cara ? cara.pupilas : 0})`,
    !!cara && cara.pupilas === 2,
  )
  const oculos = ociosas.find((o) => o.cena === 'ocioso0')
  check(
    `a de oculos escuros tem o reflexo atravessando o vidro (${JSON.stringify(oculos || null)})`,
    !!oculos && oculos.vidro === 1 && oculos.reflexo,
  )

  // o mascote antigo nao pode reaparecer em nenhum estado: sempre capivara
  const sobrou = JSON.parse(
    await js(
      `(() => {
         const b = document.body
         const antes = b.className
         const ruins = []
         for (const st of ['idle', 'working', 'sleeping', 'limite', 'stressed', 'tired', 'esgotado', 'chovendo']) {
           setState(st)
           aplicaCena(st, null)
           const claude = getComputedStyle(document.getElementById('claude')).display
           const capivara = getComputedStyle(document.getElementById('capivara')).display
           const cena = getComputedStyle(document.getElementById('cena')).display
           const dobrado = capivara !== 'none' && cena !== 'none'
           if (claude !== 'none' || (capivara === 'none' && cena === 'none') || dobrado) {
             ruins.push(st + ':claude=' + claude + ',capivara=' + capivara + ',cena=' + cena)
           }
         }
         b.className = antes
         return JSON.stringify(ruins)
       })()`,
    ),
  )
  check(
    `todo estado mostra uma capivara so e nunca o mascote antigo (${sobrou.join(' | ') || 'ok'})`,
    sobrou.length === 0,
  )

  // as caras de aperto: lagrima escorrendo e olho rodopiando
  const aperto = JSON.parse(
    await js(
      `(() => {
         const b = document.body
         const antes = b.className
         const out = {}
         for (const st of ['stressed', 'tired', 'esgotado']) {
           setState(st)
           aplicaCena(st, null)
           const vivos = [...document.querySelectorAll('#cena .cg-lagrima > g, #cena .cg-giro > g')]
           out[st] = {
             cena: cenaAtual,
             cara: getComputedStyle(document.querySelector('#cena .cg-bicho > g')).animationName,
             vivos: vivos.length,
             anima: vivos.map((v) => getComputedStyle(v).animationName),
             atrasos: new Set(vivos.map((v) => v.style.animationDelay)).size,
             remendos: document.querySelectorAll('#cena > rect').length,
           }
         }
         b.className = antes
         return JSON.stringify(out)
       })()`,
    ),
  )
  check(
    `90% usa a cara emburrada, mexendo (${aperto.stressed.cena} · ${aperto.stressed.cara})`,
    aperto.stressed.cena === 'stressed' && aperto.stressed.cara === 'cena-aflita',
  )
  check(
    `100% chora, com as duas lagrimas escorrendo em tempos diferentes (${JSON.stringify(aperto.tired)})`,
    aperto.tired.cena === 'tired' &&
      aperto.tired.vivos === 2 &&
      aperto.tired.anima.every((a) => a === 'cena-escorre') &&
      aperto.tired.atrasos === 2 &&
      aperto.tired.remendos === 2,
  )
  check(
    `acabou tudo: os dois olhos rodopiam (${JSON.stringify(aperto.esgotado)})`,
    aperto.esgotado.cena === 'esgotado' &&
      aperto.esgotado.vivos === 2 &&
      aperto.esgotado.anima.every((a) => a === 'cena-rodopia') &&
      aperto.esgotado.cara === 'cena-desiste',
  )

  // chuva, agua e balao: as cenas com peca solta em volta do bicho
  const soltos = JSON.parse(
    await js(
      `(() => {
         const b = document.body
         const antes = b.className
         const out = {}
         const olha = (cena, grupo, anim) => {
           desenhaCena(cena)
           const pecas = [...document.querySelectorAll('#cena .cg-' + grupo + ' > g')]
           out[cena] = {
             pecas: pecas.length,
             certas: pecas.filter((p) => getComputedStyle(p).animationName === anim).length,
             atrasos: new Set(pecas.map((p) => p.style.animationDelay)).size,
             olho: !!document.querySelector('#cena .olho-pupila'),
           }
         }
         setState('chovendo'); aplicaCena('chovendo', null); olha('chovendo', 'chuva', 'cena-chove')
         setState('idle'); desenhaCena('swimming'); olha('swimming', 'agua', 'cena-corre')
         desenhaCena('happy'); olha('happy', 'balao', 'cena-flutua')
         b.className = antes
         return JSON.stringify(out)
       })()`,
    ),
  )
  check(
    `esperando resetar: a chuva cai gota a gota (${JSON.stringify(soltos.chovendo)})`,
    soltos.chovendo.pecas >= 8 &&
      soltos.chovendo.certas === soltos.chovendo.pecas &&
      soltos.chovendo.atrasos > 3 &&
      soltos.chovendo.olho,
  )
  check(
    `boiando: a agua corre em volta (${JSON.stringify(soltos.swimming)})`,
    soltos.swimming.pecas >= 8 &&
      soltos.swimming.certas === soltos.swimming.pecas &&
      soltos.swimming.olho,
  )
  check(
    `festa: o balao flutua (${JSON.stringify(soltos.happy)})`,
    soltos.happy.pecas === 1 && soltos.happy.certas === 1 && soltos.happy.olho,
  )

  const visivel = (id) => js(`!!document.getElementById('${id}') && document.getElementById('${id}').offsetParent !== null`)
  const texto = (id) => js(`(document.getElementById('${id}') || {}).textContent || ''`)
  const usaEstado = async (estado) => {
    estadoSwap = estado
    await waitFor(() => js(`!swapBusy`))
    await js(`pollSwap()`)
  }
  const LISTA_VAZIA = { activeNumber: null, accounts: [], nextPollMs: null, staleCache: true }
  const SEM_CONTAS = { ...FAKE_STATE, instalado: true, accounts: LISTA_VAZIA }
  const SEM_PROGRAMA = { ...FAKE_STATE, present: false, instalado: false, accounts: null, settings: null, versao: null }

  win.webContents.send('real-usage', { session: { pct: 8, resetMs: 3600000 }, week: { pct: 42, resetMs: 90000000 }, source: 'cswap' })
  win.webContents.send('accounts', CONTAS)
  await waitFor(() => visivel('account-chip'))
  win.webContents.send('accounts', LISTA_VAZIA)
  win.webContents.send('real-usage', null)
  await usaEstado(SEM_CONTAS)
  check(
    'instalado e sem conta: a tela inicial convida a adicionar',
    (await waitFor(() => visivel('limits-vazio'))) && (await texto('limits-ajuda')) === 'Adicionar conta' && !/gerenciador/.test(await texto('limits-vazio-txt')),
  )
  check('e o e-mail da conta que saiu nao fica preso no topo', !(await visivel('account-chip')) && !(await visivel('accounts')))
  await js(`document.getElementById('limits-ajuda').click()`)
  check('o convite ja abre em adicionar conta', (await js(`document.body.classList.contains('swap-open') && swapView`)) === 'add' && (await visivel('sw-add')))
  await waitFor(() => js(`!swapBusy`))
  await js(`document.getElementById('sw-back').click()`)
  check(
    'painel de contas sem conta: explica e deixa o adicionar a vista',
    !(await visivel('sw-missing')) && (await visivel('sw-vazio')) && (await visivel('sw-primeira')) && !(await visivel('sw-auto-btn')),
  )
  await js(`(document.getElementById('sw-primeira') || document.body).click()`)
  check('o botao do aviso leva pro adicionar', (await js(`swapView`)) === 'add')
  const vazias = JSON.parse(
    await js(
      `JSON.stringify(Object.keys(VIEW_TITLES).map((v) => {
         goSwap(v)
         const on = [...document.querySelectorAll('#sw-body .sw-view.on')]
         return { v, telas: on.length, texto: on.map((o) => o.innerText).join(' ') }
       }))`,
    ),
  )
  check(
    'com a lista vazia, nenhuma tela do painel quebra',
    vazias.length === 10 && vazias.every((x) => x.telas === 1 && x.texto.trim() && !/undefined|NaN|null|\[object/.test(x.texto)),
  )
  await js(`goSwap('backup')`)
  check('sem conta, o backup so oferece trazer', !(await visivel('sw-export-all')) && !(await visivel('sw-export')) && (await visivel('sw-import')))
  await js(`goSwap('auto')`)
  check('sem conta, os ajustes da troca abrem, sem "agir agora"', (await visivel('sw-threshold')) && !(await visivel('sw-once')))
  check('as configuracoes dizem que falta a conta', (await texto('set-swap-state')) === 'nenhuma conta')
  await usaEstado({ ...SEM_CONTAS, auto: { running: true, pid: 9, threshold: 85, strategy: 'best', mine: true, saidaAoVivo: true } })
  await js(`goSwap('menu')`)
  check('troca automatica rodando sem conta ainda da pra parar', (await visivel('sw-auto-btn')) && (await texto('sw-auto-btn')) === 'Parar auto-switch')
  await usaEstado(SEM_CONTAS)
  await js(`document.getElementById('sw-close').click(); document.getElementById('min').click()`)
  check(
    'compacto sem conta: nada da conta antiga na tela',
    (await texto('mini-pct')) === '\u2014' && !(await visivel('mini-acct')) && !(await visivel('mini-contas')) && !(await visivel('mini-limites')),
  )
  await js(`document.getElementById('min').click()`)

  await usaEstado(SEM_PROGRAMA)
  await js(`document.getElementById('swapbtn').click()`)
  check('sem o programa: avisa e nao mostra o painel', (await visivel('sw-missing')) && !(await visivel('sw-body')) && (await texto('set-swap-state')) === 'não instalado')
  await usaEstado({ ...FAKE_STATE, instalado: false })
  check('contas guardadas e programa sumido: mostra as contas e o aviso', (await visivel('sw-missing')) && (await visivel('sw-body')) && !(await visivel('sw-vazio')))
  await usaEstado(FAKE_STATE)
  check('com conta, o painel volta ao normal', !(await visivel('sw-missing')) && !(await visivel('sw-vazio')) && (await visivel('sw-auto-btn')))
  await js(`document.getElementById('sw-close').click()`)
  win.webContents.send('accounts', { ...CONTAS, accounts: [{ ...CONTAS.accounts[0], five: null, seven: null }] })
  check('conta guardada e ainda sem leitura: nao diz que falta conta', await waitFor(async () => (await visivel('limits-vazio')) && !/sem conta/i.test(await texto('limits-vazio')) && !(await visivel('limits-ajuda'))))
  await js(`window.cfgAntes = currentConfig; currentConfig = { ...currentConfig, cswap: false }; true`)
  win.webContents.send('accounts', null)
  check('com as contas desligadas, o convite leva pras configuracoes', (await waitFor(async () => /desligadas/.test(await texto('limits-vazio-tit')))) && (await js(`document.getElementById('limits-ajuda').click(); document.body.classList.contains('settings-open')`)))
  await js(`document.getElementById('set-cancel').click(); currentConfig = window.cfgAntes; true`)
  await js(`openSwap(null, 'add')`)
  await waitFor(() => js(`!swapBusy`))
  const campos = (...ids) => js(`${JSON.stringify(ids)}.map((id) => document.getElementById(id).value).join('|')`)
  const enviaAdd = async (acao, botao, valores) => {
    for (const [id, valor] of Object.entries(valores)) await js(`document.getElementById('${id}').value = '${valor}'`)
    await js(`document.getElementById('${botao}').click()`)
    await waitFor(async () => /./.test(await texto('sw-log')) && (await js(`!swapBusy`)))
    return campos(...Object.keys(valores))
  }
  respostaDe.add = { ok: false, message: 'o slot 1 já é da conta zywl; nada foi adicionado. Escolha outro ou deixe em branco' }
  const recusado = await enviaAdd('add', 'sw-add', { 'sw-add-alias': 'nova', 'sw-add-slot': '1' })
  check(
    'slot com dono: o aviso aparece em vermelho e o que a pessoa digitou continua la',
    recusado === 'nova|1' && /nada foi adicionado/.test(await texto('sw-log')) && (await js(`document.getElementById('sw-log').classList.contains('bad')`)),
    `${recusado} / ${await texto('sw-log')}`,
  )
  delete respostaDe.add
  const aceito = await enviaAdd('add', 'sw-add', { 'sw-add-alias': 'nova', 'sw-add-slot': '3' })
  check('conta guardada: os campos ficam limpos pra proxima', aceito === '|', aceito)
  check(
    'o token digitado nao aparece na tela, e o campo tem a cara dos outros',
    await js(
      `(() => {
         const [a, b] = ['sw-token', 'sw-token-email'].map((id) => getComputedStyle(document.getElementById(id)))
         return document.getElementById('sw-token').type === 'password' && ['height', 'borderRadius', 'backgroundColor', 'padding', 'fontSize', 'width'].every((k) => a[k] === b[k])
       })()`,
    ),
  )
  await js(`document.getElementById('sw-close').click()`)
  const semNinguem = { ...CONTAS, activeNumber: null, foraDaLista: false, accounts: CONTAS.accounts.map((c) => ({ ...c, active: false })) }
  win.webContents.send('real-usage', null)
  win.webContents.send('accounts', semNinguem)
  check(
    'contas guardadas e nenhuma no Claude Code: diz pra clicar no nome de uma',
    (await waitFor(async () => (await texto('limits-vazio-tit')) === 'Nenhuma conta em uso')) &&
      /clique no nome/i.test(await texto('limits-vazio-txt')) &&
      !(await visivel('limits-ajuda')) &&
      !(await visivel('account-chip')),
    await texto('limits-vazio'),
  )
  win.webContents.send('accounts', { ...semNinguem, foraDaLista: true })
  check(
    'login que nao esta guardado: avisa antes de trocar e oferece adicionar',
    (await waitFor(async () => /fora da lista/.test(await texto('limits-vazio-tit')))) &&
      (await texto('limits-ajuda')) === 'Adicionar conta' &&
      (await js(`document.getElementById('limits-ajuda').click(); document.body.classList.contains('swap-open') && swapView`)) === 'add',
    await texto('limits-vazio'),
  )
  await waitFor(() => js(`!swapBusy`))
  await js(`document.getElementById('sw-close').click()`)
  win.webContents.send('accounts', CONTAS)
  await waitFor(() => visivel('account-chip'))
  const trocas = () => swapCalls.filter((c) => c.action === 'switch').map((c) => c.payload.id)
  swapCalls.length = 0
  await js(`document.querySelector('#accounts-list .acs-item.active .acs-row').click()`)
  check('clicar na conta marcada pede pra entrar com ela (o cswap decide se precisa)', await waitFor(async () => trocas().join() === '1'), trocas().join())
  await waitFor(() => js(`!swapBusy`))
  await js(`openSwap(null, 'contas')`)
  await waitFor(() => js(`!swapBusy && !!document.querySelector('#sw-accounts .swa.active')`))
  swapCalls.length = 0
  await js(`document.querySelector('#sw-accounts .swa.active').click()`)
  check('no painel de contas tambem', await waitFor(async () => trocas().join() === '1'), trocas().join())
  await waitFor(() => js(`!swapBusy`))
  await js(`document.getElementById('sw-close').click()`)
  win.webContents.send('accounts', { erro: 'falhou', accounts: [] })
  check('erro ao ler as contas aparece na tela', await waitFor(async () => (await visivel('acs-erro')) && /falhou/.test(await texto('acs-erro'))))
  win.webContents.send('accounts', CONTAS)
  await waitFor(() => visivel('account-chip'))

  const BOTOES = { capy: 'capybtn', git: 'gitbtn', swap: 'swapbtn', settings: 'gear' }
  const clica = (id) => js(`document.getElementById('${id}').click()`)
  const aVista = async () => {
    const lista = []
    for (const id of [...Object.keys(BOTOES), 'content', 'mini']) if (await visivel(id)) lista.push(id)
    return lista.join('+')
  }
  const telaInicial = () => js(`document.body.classList.remove('collapsed', 'settings-open', 'swap-open', 'git-open', 'capy-open')`)
  const empilhados = []
  for (const antes of Object.keys(BOTOES)) {
    for (const depois of Object.keys(BOTOES)) {
      if (antes === depois) continue
      await clica(BOTOES[antes])
      await clica(BOTOES[depois])
      const tela = await aVista()
      if (tela !== depois) empilhados.push(`${antes} e depois ${depois}: ${tela}`)
      await telaInicial()
    }
  }
  check(`abrir um painel fecha o que estava aberto (${empilhados.join('; ') || 'nos dois sentidos'})`, !empilhados.length)

  const compacta = {
    'no botao': () => clica('min'),
    'com dois cliques na capivara': () => js(`document.getElementById('pet').dispatchEvent(new MouseEvent('dblclick', { bubbles: true })); true`),
  }
  const aperta = (tecla) => js(`document.dispatchEvent(new KeyboardEvent('keydown', { key: '${tecla}' })); true`)
  for (const [como, compactar] of Object.entries(compacta)) {
    const passos = []
    for (const [painel, botao] of Object.entries(BOTOES)) {
      await clica(botao)
      const botaoDeCompactar = await visivel('min')
      await compactar()
      const pequeno = await aVista()
      await clica('min')
      const volta = await aVista()
      if (!botaoDeCompactar || pequeno !== 'mini' || volta !== painel) passos.push(`${painel}: ${botaoDeCompactar ? '' : 'sem botao, '}compacto mostra ${pequeno}, expandido mostra ${volta}`)
      await telaInicial()
    }
    check(`compactar ${como} guarda o painel aberto e expandir devolve (${passos.join('; ') || 'os quatro'})`, !passos.length)
  }
  await usaEstado(FAKE_STATE)
  await js(`openSwap('settings', 'auto')`)
  await waitFor(() => js(`!swapBusy`))
  await js(`document.getElementById('sw-threshold').value = '71'; document.getElementById('sw-add-alias').value = 'nova'; true`)
  await clica('min')
  await js(`pollSwap()`)
  await clica('min')
  const guardado = await campos('sw-threshold', 'sw-add-alias')
  check('o que a pessoa digitou nas contas continua la, na mesma tela', guardado === '71|nova' && (await js(`swapView`)) === 'auto' && (await aVista()) === 'swap')
  const comAjuste = (chave, value) => ({ ...FAKE_STATE, settings: { ...FAKE_STATE.settings, values: { ...FAKE_STATE.settings.values, [chave]: { value, isSet: true } } } })
  await js(`applySwapState(${JSON.stringify(comAjuste('autoswitch.intervalSeconds', 45))}); true`)
  check('ajuste que mudou aparece com o painel aberto, sem apagar o que a pessoa digitou', (await campos('sw-interval', 'sw-threshold')) === '45|71', await campos('sw-interval', 'sw-threshold'))
  const gravacoes = () => swapCalls.filter((c) => c.action === 'config-set').length
  const antesDeSalvar = gravacoes()
  await js(`swapState = null; document.getElementById('sw-cfg-save').click(); true`)
  check('salvar antes de ler os ajustes nao grava nada', gravacoes() === antesDeSalvar)
  await usaEstado(FAKE_STATE)
  await clica('sw-close')
  check('fechar o painel que voltou leva pra onde levava antes', (await aVista()) === 'settings')
  await js(`document.getElementById('set-t1').value = '63'; document.getElementById('set-t1').dispatchEvent(new Event('input')); true`)
  await clica('min')
  await aperta('Escape')
  check(
    'configuracoes: expandir com Esc traz o painel com o numero digitado e o Salvar aceso',
    (await aVista()) === 'settings' && (await campos('set-t1')) === '63' && (await js(`document.getElementById('set-save').classList.contains('dirty')`)),
  )
  await clica('min')
  await clica('gitbtn')
  const trocou = await aVista()
  await clica('git-close')
  await clica('min')
  await clica('min')
  check('abrir outro painel a partir do compacto esquece o guardado', trocou === 'git' && (await aVista()) === 'content')
  await telaInicial()

  check(
    'clique no #min colapsa o widget',
    await js(`document.getElementById('min').click(); document.body.classList.contains('collapsed')`),
  )
  win.webContents.send('accounts', CONTAS)
  await waitFor(async () => (await js(`document.getElementById('mini-acct-name').textContent`)) === 'star')
  const mini = JSON.parse(
    await js(
      `JSON.stringify({
         nome: document.getElementById('mini-acct-name').textContent,
         plano: document.getElementById('mini-acct-plan').textContent,
         planoOculto: document.getElementById('mini-acct-plan').hidden,
         limites: [...document.querySelectorAll('#mini-limites .mini-lim')]
           .map((l) => l.querySelector('span').textContent + ' ' + l.querySelector('b').textContent)
           .join(' · '),
         limitesOculto: document.getElementById('mini-limites').hidden,
         contas: document.getElementById('mini-contas').textContent,
       })`,
    ),
  )
  check(
    `compacto traz conta, plano, status e total (${JSON.stringify(mini)})`,
    mini.nome === 'star' &&
      mini.plano === 'Max 5x' &&
      !mini.planoOculto &&
      mini.limites === '5h 8% · 7d 42%' &&
      !mini.limitesOculto &&
      mini.contas === '1 de 2 contas',
  )
  check(
    'clique no pet dispara a reacao',
    await js(
      `document.body.classList.remove('collapsed');
       document.getElementById('pet').click();
       document.body.classList.contains('poke')`,
    ),
  )

  const aindaTrabalhando = await getUsage({ plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 })
  aindaTrabalhando.active = true
  aindaTrabalhando.sleeping = false
  win.webContents.send('usage', aindaTrabalhando)
  await waitFor(async () => (await js(`estadoAtual`)) === 'working')
  const quadrosPorSegundo = (ms) =>
    new Promise((resolve) => {
      let n = 0
      win.webContents.beginFrameSubscription(true, (_img, sujo) => {
        if (sujo && sujo.width > 0 && sujo.height > 0) n++
      })
      setTimeout(() => {
        win.webContents.endFrameSubscription()
        resolve((n * 1000) / ms)
      }, ms)
    })
  const qps = await quadrosPorSegundo(2000)
  check(`trabalhando e visivel, anima a no maximo ~24 quadros por segundo (${qps.toFixed(1)})`, qps > 5 && qps <= 27)
  const avanco = await js(
    `(async () => {
       const a = document.getAnimations().find((x) => !(x instanceof CSSTransition) && x.effect && x.effect.getComputedTiming().iterations === Infinity)
       if (!a) return 'sem animacao infinita'
       const t0 = a.currentTime
       await new Promise((r) => setTimeout(r, 500))
       return [a.playState, Math.round(a.currentTime - t0)]
     })()`,
  )
  check(
    `animacao infinita fica pausada e o limitador avanca o tempo dela (${JSON.stringify(avanco)})`,
    Array.isArray(avanco) && avanco[0] === 'paused' && avanco[1] >= 350 && avanco[1] <= 650,
  )
  const terminou = await js(
    `(async () => {
       let fim = false
       const a = document.getElementById('pet').animate([{ opacity: 1 }, { opacity: 0.99 }], { duration: 150 })
       a.onfinish = () => { fim = true }
       await new Promise((r) => setTimeout(r, 600))
       return fim && a.playState === 'finished'
     })()`,
  )
  check('animacao curta termina e dispara onfinish com o limitador', terminou)
  win.hide()
  check('janela escondida chega ao renderer como document.hidden', await waitFor(async () => js(`document.hidden`)))
  const avancoEscondida = await js(
    `(async () => {
       const a = document.getAnimations().find((x) => !(x instanceof CSSTransition) && x.effect && x.effect.getComputedTiming().iterations === Infinity)
       if (!a) return null
       const t0 = a.currentTime
       await new Promise((r) => setTimeout(r, 1500))
       return Math.round(a.currentTime - t0)
     })()`,
  )
  check(`escondida, o limitador nao avanca as animacoes (${avancoEscondida} ms)`, avancoEscondida === 0)
  const contaChamadas = (lista, acao) => lista.filter((c) => c.action === acao).length
  await js(
    `window.moedasNovas = 0
     window.obsMoedas = new MutationObserver((ms) => {
       for (const m of ms) for (const n of m.addedNodes) if (n.classList && n.classList.contains('coin')) window.moedasNovas++
     })
     window.obsMoedas.observe(document.getElementById('dropzone'), { childList: true }); true`,
  )
  await new Promise((r) => setTimeout(r, 3200))
  const moedasNovas = await js(`window.obsMoedas.disconnect(); window.moedasNovas`)
  check(`escondida trabalhando, nao nasce moeda (${moedasNovas} novas em 3,2 s)`, moedasNovas === 0)
  const estadosAntes = contaChamadas(swapCalls, 'state')
  const varredurasAntes = contaChamadas(gitCalls, 'scan')
  const nomeAntes = await js(`document.getElementById('dc-fname').textContent`)
  const classesAntes = await js(`document.body.className`)
  await js(`document.body.classList.add('act-reading'); document.body.classList.remove('collapsed', 'cena-on'); true`)
  await js(`typeof pollSwapSeVisivel === 'function' && pollSwapSeVisivel()`)
  await js(`typeof varreGitSeVisivel === 'function' && varreGitSeVisivel()`)
  await js(`typeof trocaNomeDoDoc === 'function' && trocaNomeDoDoc()`)
  await new Promise((r) => setTimeout(r, 1500))
  check(
    'escondida, o poll do painel de contas nao chama o principal',
    (await js(`typeof pollSwapSeVisivel`)) === 'function' && contaChamadas(swapCalls, 'state') === estadosAntes,
  )
  check(
    'escondida, a varredura git automatica nao roda',
    (await js(`typeof varreGitSeVisivel`)) === 'function' && contaChamadas(gitCalls, 'scan') === varredurasAntes,
  )
  check(
    'escondida, o nome do documento nao fica trocando',
    (await js(`typeof trocaNomeDoDoc === 'function' && document.getElementById('dc-fname').textContent`)) === nomeAntes,
  )
  await js(`document.body.className = ${JSON.stringify(classesAntes)}; true`)
  const pedidos = await js(
    `(() => {
       let n = 0
       const raf = window.requestAnimationFrame
       window.requestAnimationFrame = (f) => (n++, raf(f))
       for (let i = 0; i < 20; i++) fitSize()
       window.requestAnimationFrame = raf
       return n
     })()`,
  )
  check(`escondida, fitSize nao enfileira um quadro por chamada (${pedidos} pedidos em 20 chamadas)`, pedidos <= 1)
  const estadosEscondida = contaChamadas(swapCalls, 'state')
  win.show()
  check(
    'ao reaparecer, o painel de contas atualiza na hora',
    await waitFor(async () => contaChamadas(swapCalls, 'state') > estadosEscondida, 1500),
  )
  check('ao reaparecer trabalhando, o laco das moedas volta', await waitFor(async () => js(`eating && eatTimer !== null`)))

  check(`so o script de mentira esbarrou na regra de seguranca da pagina (${recusados.length} recusa)`, recusados.length === 1)

  console.log('\n' + results.join('\n'))
  const failed = results.filter((r) => r.startsWith('FALHOU')).length
  console.log(`\n${results.length - failed}/${results.length} passaram`)
  app.exit(failed ? 1 : 0)
})
