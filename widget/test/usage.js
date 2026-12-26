// Testa a contagem que alimenta metade da tela inicial: tokens, sessao de 5h,
// por modelo, mapa de 30 dias e deteccao de atividade. Monta um ~/.claude de
// mentira numa pasta temporaria; os seus logs de verdade nao sao lidos.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { execFileSync } = require('node:child_process')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-uso-'))
const projetos = path.join(tmp, 'projects', 'c--exemplo')
fs.mkdirSync(projetos, { recursive: true })

const AGORA = Date.now()
const DIA = 24 * 3600 * 1000
const linha = (o) => JSON.stringify(o)
const uso = (i, o, cr = 0, cc = 0) => ({
  input_tokens: i,
  output_tokens: o,
  cache_read_input_tokens: cr,
  cache_creation_input_tokens: cc,
})
const msg = (ts, model, usage, id = null) => ({
  type: 'assistant',
  timestamp: new Date(ts).toISOString(),
  requestId: `req-${id || ts}`,
  message: { id: `msg-${id || ts}`, model, usage },
})

// sessao de agora: 100 + 50 + 20 + 30 = 200 tokens
const sessao = [
  msg(AGORA - 60000, 'claude-opus-5', uso(100, 50, 20, 30)),
  // repetido de proposito: mesmo id e mesmo requestId nao pode contar duas vezes
  msg(AGORA - 60000, 'claude-opus-5', uso(100, 50, 20, 30)),
  msg(AGORA - 2 * 60000, 'claude-opus-4-8', uso(10, 5)),
  msg(AGORA - 3 * DIA, 'claude-fable-5', uso(1000, 0)),
  msg(AGORA - 20 * DIA, 'claude-opus-5', uso(7, 0)),
  msg(AGORA - 60 * DIA, 'claude-opus-5', uso(999999, 0)), // fora dos 30 dias
  { type: 'user', timestamp: new Date(AGORA).toISOString(), message: { usage: uso(500, 500) } },
  { type: 'assistant', timestamp: new Date(AGORA).toISOString(), message: { model: '<synthetic>', usage: uso(400, 0) } },
  { type: 'assistant', message: { model: 'claude-opus-5', usage: uso(300, 0) } }, // sem timestamp
]
fs.writeFileSync(
  path.join(projetos, 'sessao.jsonl'),
  sessao.map(linha).join('\n') + '\n{ isso nao e json }\n\n',
)

process.env.CLAUDE_CONFIG_DIR = tmp
const { getUsage, createUsageTracker } = require('../usage')

const CONF = { plan: 'max5x', activeThresholdMs: 20000, sleepThresholdMs: 300000 }
const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

const pastas = [tmp]
const novaPasta = () => {
  const p = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-uso-inc-'))
  pastas.push(p)
  return p
}
const escreve = (arq, objs) => fs.writeFileSync(arq, objs.map(linha).join('\n') + '\n')
const acrescenta = (arq, objs) => fs.appendFileSync(arq, objs.map(linha).join('\n') + '\n')
const recente = (segundos, tokens, id) => msg(AGORA - segundos * 1000, 'claude-opus-5', uso(tokens, 0), id)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))
async function caso(nome, fn) {
  try {
    await fn()
  } catch (e) {
    check(nome, false, `erro: ${(e && e.message) || e}`)
  }
}

async function main() {
  const promessa = getUsage(CONF)
  check('getUsage devolve uma Promise (nao trava quem chama)', promessa instanceof Promise)
  const d = await promessa

  check('soma os quatro tipos de token', d.session.tokens === 215, `${d.session.tokens} (esperado 215)`)
  check('nao conta a mesma resposta duas vezes', d.session.tokens < 400, `${d.session.tokens}`)
  check('ignora linha quebrada, user, sintetico e sem data', d.monthTokens === 1222, `${d.monthTokens} (esperado 1222)`)
  check('deixa de fora o que passou de 30 dias', d.monthTokens < 999999)
  check('sessao de 5h fica ativa e com reset no futuro', d.session.active && d.session.resetMs > 0, `${Math.round(d.session.resetMs / 60000)}min`)
  check(
    'porcentagem da sessao bate com o orcamento do plano',
    Math.abs(d.session.pct - (215 / 630e6) * 100) < 1e-9,
    String(d.session.pct),
  )

  const modelos = Object.fromEntries(d.byModel.map((m) => [m.label, m.tokens]))
  check('rotula o modelo com familia e versao', 'Opus 4.8' in modelos && 'Opus' in modelos, JSON.stringify(modelos))
  check('separa o Fable dos outros', modelos.Fable === 1000, String(modelos.Fable))
  check('ordena por gasto', d.byModel[0].label === 'Fable', d.byModel[0].label)

  const meiaNoite = new Date(AGORA).setHours(0, 0, 0, 0)
  const hoje = [[AGORA - 60000, 200], [AGORA - 2 * 60000, 15]].filter(([ts]) => ts >= meiaNoite).reduce((a, [, n]) => a + n, 0)
  check('mapa tem 30 casas', d.days30.length === 30)
  check('gasto de hoje cai na ultima casa', d.days30[29] === hoje, `${d.days30[29]} (esperado ${hoje})`)
  check('gasto de 3 dias atras cai 3 casas antes', d.days30[26] === 1000, `${d.days30[26]}`)
  check('soma do mapa bate com o total do mes', d.days30.reduce((a, b) => a + b, 0) === d.monthTokens)
  check('tokens de hoje contam so a partir da meia-noite', d.today.tokens === hoje, `${d.today.tokens} (esperado ${hoje})`)
  check('ritmo por minuto sai dos ultimos 5 minutos', d.tokensPerMin === Math.round(215 / 5), `${d.tokensPerMin}`)

  check('arquivo mexido agora conta como ativo', d.active && !d.sleeping)

  await caso('blocos minusculos dao o mesmo resultado', async () => {
    const t = createUsageTracker({ projectsDir: path.join(tmp, 'projects'), chunkBytes: 7, watch: false, fullWalkMs: 0 })
    const m = await t.refresh(CONF)
    t.close()
    check(
      'blocos de 7 bytes somam igual aos blocos grandes',
      m.monthTokens === d.monthTokens && m.session.tokens === d.session.tokens && m.days30.join() === d.days30.join(),
      `${m.monthTokens}/${m.session.tokens}`,
    )
    check('so guarda na memoria o que esta na janela', t.stats().entries === 4, `${t.stats().entries} (esperado 4)`)
  })

  // arquivo velho: nada acontecendo ha muito tempo
  const antigo = path.join(projetos, 'antigo.jsonl')
  fs.writeFileSync(antigo, linha(msg(AGORA - 10 * DIA, 'claude-opus-5', uso(1, 0), 'velho')) + '\n')
  const dezMin = new Date(AGORA - 10 * 60000)
  for (const f of ['sessao.jsonl', 'antigo.jsonl']) fs.utimesSync(path.join(projetos, f), dezMin, dezMin)
  const parado = await getUsage(CONF)
  check('sem mexer nos arquivos, aparece como dormindo', !parado.active && parado.sleeping)

  await caso('rele so os bytes acrescentados', async () => {
    const dir = novaPasta()
    const arq = path.join(dir, 'a.jsonl')
    escreve(arq, Array.from({ length: 50 }, (_, i) => recente(300 - i, 10, `a${i}`)))
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const antes = await t.refresh(CONF)
    const tamanho = fs.statSync(arq).size
    acrescenta(arq, [recente(10, 5, 'a-novo')])
    const acrescentado = fs.statSync(arq).size - tamanho
    const depois = await t.refresh(CONF)
    const lidos = t.stats().bytesRead
    t.close()
    check('primeira leitura soma o arquivo inteiro', antes.monthTokens === 500, `${antes.monthTokens}`)
    check('segunda leitura soma o que entrou', depois.monthTokens === 505, `${depois.monthTokens}`)
    check('segunda leitura nao rele o arquivo inteiro', lidos <= acrescentado + 256, `${lidos} bytes lidos, ${acrescentado} novos, ${tamanho} no total`)
  })

  await caso('linha pela metade espera terminar', async () => {
    const dir = novaPasta()
    const arq = path.join(dir, 'p.jsonl')
    const inteira = linha(recente(20, 10, 'p1'))
    const metade = linha(recente(19, 7, 'p2'))
    fs.writeFileSync(arq, inteira + '\n' + metade.slice(0, 25))
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const r1 = await t.refresh(CONF)
    fs.appendFileSync(arq, metade.slice(25) + '\n')
    const r2 = await t.refresh(CONF)
    const r3 = await t.refresh(CONF)
    t.close()
    check('linha incompleta ainda nao conta', r1.monthTokens === 10, `${r1.monthTokens}`)
    check('linha completada conta uma vez', r2.monthTokens === 17 && r3.monthTokens === 17, `${r2.monthTokens}/${r3.monthTokens}`)
  })

  await caso('arquivo reescrito recomeca do zero', async () => {
    const dir = novaPasta()
    const arq = path.join(dir, 'r.jsonl')
    escreve(arq, [recente(20, 100, 'r1'), recente(19, 100, 'r2')])
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const r1 = await t.refresh(CONF)
    escreve(arq, [recente(10, 7, 'r3')])
    const r2 = await t.refresh(CONF)
    escreve(arq, [recente(9, 3, 'r4'), recente(8, 3, 'r5'), recente(7, 3, 'r6'), recente(6, 3, 'r7')])
    const r3 = await t.refresh(CONF)
    t.close()
    check('antes de reescrever soma tudo', r1.monthTokens === 200, `${r1.monthTokens}`)
    check('reescrito menor conta so o conteudo novo', r2.monthTokens === 7, `${r2.monthTokens}`)
    check('reescrito maior com outro conteudo conta so o conteudo novo', r3.monthTokens === 12, `${r3.monthTokens}`)
  })

  await caso('mesma resposta em dois arquivos', async () => {
    const dir = novaPasta()
    const a = path.join(dir, 'um.jsonl')
    const b = path.join(dir, 'dois.jsonl')
    escreve(a, [recente(30, 50, 'x')])
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const r1 = await t.refresh(CONF)
    escreve(b, [recente(30, 50, 'x'), recente(20, 5, 'y')])
    const r2 = await t.refresh(CONF)
    fs.rmSync(a)
    const r3 = await t.refresh(CONF)
    fs.rmSync(b)
    const r4 = await t.refresh(CONF)
    t.close()
    check('resposta repetida em outro arquivo conta uma vez', r1.monthTokens === 50 && r2.monthTokens === 55, `${r1.monthTokens}/${r2.monthTokens}`)
    check('apagar um dos arquivos mantem a resposta que esta no outro', r3.monthTokens === 55, `${r3.monthTokens}`)
    check('apagar todos zera a conta', r4.monthTokens === 0, `${r4.monthTokens}`)
  })

  await caso('linhas gigantes', async () => {
    const dir = novaPasta()
    const arq = path.join(dir, 'g.jsonl')
    const semUso = { type: 'user', timestamp: new Date(AGORA).toISOString(), message: { role: 'user', content: 'x'.repeat(3 * 1024 * 1024) } }
    const usoGigante = msg(AGORA - 5000, 'claude-opus-5', uso(1000, 0), 'gigante')
    usoGigante.message.content = 'y'.repeat(2 * 1024 * 1024)
    escreve(arq, [semUso, recente(6, 9, 'g1'), usoGigante, recente(4, 1, 'g2')])
    const t = createUsageTracker({ projectsDir: dir, chunkBytes: 64 * 1024, maxLineBytes: 1024 * 1024, watch: false, fullWalkMs: 0 })
    const r = await t.refresh(CONF)
    t.close()
    check('linha gigante sem uso e linha acima do limite ficam de fora sem travar', r.monthTokens === 10, `${r.monthTokens}`)
  })

  await caso('arquivo maior que 512 MiB', async () => {
    const dir = novaPasta()
    let livre = 0
    try {
      const s = fs.statfsSync(dir)
      livre = s.bavail * s.bsize
    } catch {}
    if (livre < 3 * 1024 ** 3) {
      results.push('PULOU   arquivo maior que 512 MiB :: pouco espaco livre')
      return
    }
    const arq = path.join(dir, 'gigante.jsonl')
    escreve(arq, [recente(20, 11, 'big1'), recente(19, 11, 'big2')])
    fs.truncateSync(arq, 600 * 1024 * 1024)
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const r1 = await t.refresh(CONF)
    const r2 = await t.refresh(CONF)
    const lidos2 = t.stats().bytesRead
    t.close()
    fs.rmSync(arq, { force: true })
    check('arquivo de 600 MiB tem os tokens contados', r1.monthTokens === 22 && r2.monthTokens === 22, `${r1.monthTokens}/${r2.monthTokens}`)
    check('o resto sem quebra de linha nao e relido a cada refresh', lidos2 === 0, `${lidos2} bytes`)
  })

  await caso('refresh cede a vez pro resto do programa', async () => {
    const dir = novaPasta()
    for (let i = 0; i < 20; i++) {
      escreve(path.join(dir, `e${i}.jsonl`), Array.from({ length: 200 }, (_, j) => recente(1000 + j, 1, `e${i}-${j}`)))
    }
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    let rodou = false
    setImmediate(() => {
      rodou = true
    })
    const r = await t.refresh(CONF).then((dados) => ({ dados, rodouAntes: rodou }))
    t.close()
    check('o event loop roda durante o refresh', r.rodouAntes)
    check('e a soma sai certa', r.dados.monthTokens === 4000, `${r.dados.monthTokens}`)
  })

  await caso('refresh concorrente', async () => {
    const dir = novaPasta()
    const semChave = (s, tokens) => ({ type: 'assistant', timestamp: new Date(AGORA - s * 1000).toISOString(), message: { model: 'claude-opus-5', usage: uso(tokens, 0) } })
    escreve(path.join(dir, 'c.jsonl'), [semChave(30, 10), semChave(20, 10), semChave(10, 10)])
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const [x, y] = await Promise.all([t.refresh(CONF), t.refresh(CONF)])
    const z = await t.refresh(CONF)
    t.close()
    check('dois refresh ao mesmo tempo nao contam em dobro', x.monthTokens === 30 && y.monthTokens === 30 && z.monthTokens === 30, `${x.monthTokens}/${y.monthTokens}/${z.monthTokens}`)
  })

  await caso('arquivo quente sem varredura completa', async () => {
    const dir = novaPasta()
    const arq = path.join(dir, 'q.jsonl')
    escreve(arq, [recente(30, 10, 'q1')])
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 1e9 })
    const r1 = await t.refresh(CONF)
    acrescenta(arq, [recente(5, 5, 'q2')])
    const r2 = await t.refresh(CONF)
    t.close()
    check('arquivo mexido ha pouco e conferido a cada refresh', r1.monthTokens === 10 && r2.monthTokens === 15, `${r1.monthTokens}/${r2.monthTokens}`)
  })

  await caso('arquivo novo pelo watch', async () => {
    const dir = novaPasta()
    escreve(path.join(dir, 'w.jsonl'), [recente(30, 10, 'w1')])
    const t = createUsageTracker({ projectsDir: dir, watch: true, fullWalkMs: 1e9 })
    const r1 = await t.refresh(CONF)
    fs.mkdirSync(path.join(dir, 'sessao', 'subagents'), { recursive: true })
    escreve(path.join(dir, 'sessao', 'subagents', 'agente.jsonl'), [recente(5, 5, 'w2')])
    let r2 = null
    for (let i = 0; i < 40; i++) {
      r2 = await t.refresh(CONF)
      if (r2.monthTokens === 15) break
      await espera(100)
    }
    t.close()
    check('arquivo criado depois aparece sem esperar a varredura completa', r1.monthTokens === 10 && r2.monthTokens === 15, `${r1.monthTokens}/${r2 && r2.monthTokens}`)
  })

  await caso('atividade do arquivo mais novo', async () => {
    const dir = novaPasta()
    const editando = msg(AGORA - 1000, 'claude-opus-5', uso(1, 0), 'ed')
    editando.message.content = [{ type: 'tool_use', id: 'toolu_1', name: 'Edit', input: {} }]
    escreve(path.join(dir, 'ativo.jsonl'), [recente(60, 1, 'at1'), editando])
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const r = await t.refresh(CONF)
    t.close()
    check('ultimo tool_use vira a atividade', r.active && r.activity === 'editing', `${r.active}/${r.activity}`)
  })

  await caso('atividade com a ultima linha gigante', async () => {
    const dir = novaPasta()
    const grande = msg(AGORA - 1000, 'claude-opus-5', uso(1, 0), 'gr')
    grande.message.content = [{ type: 'tool_use', id: 'toolu_2', name: 'Write', input: { content: 'x'.repeat(200 * 1024) } }]
    escreve(path.join(dir, 'gigante.jsonl'), [recente(60, 1, 'gi1'), grande])
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const r = await t.refresh(CONF)
    t.close()
    check('tool_use maior que 64 KB ainda vira a atividade', r.active && r.activity === 'editing', `${r.active}/${r.activity}`)
  })

  await caso('atividade atras de uma linha gigante', async () => {
    const dir = novaPasta()
    const rodando = msg(AGORA - 2000, 'claude-opus-5', uso(1, 0), 'rd')
    rodando.message.content = [{ type: 'tool_use', id: 'toolu_3', name: 'Bash', input: { command: 'ls' } }]
    const anexo = { type: 'attachment', timestamp: new Date(AGORA - 1000).toISOString(), conteudo: 'y'.repeat(300 * 1024) }
    escreve(path.join(dir, 'anexo.jsonl'), [recente(60, 1, 'an1'), rodando, anexo])
    const t = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0 })
    const r = await t.refresh(CONF)
    t.close()
    check('linha gigante no fim nao esconde o tool_use de antes', r.active && r.activity === 'running', `${r.active}/${r.activity}`)
  })

  await caso('dias do mapa seguem o calendario com horario de verao', async () => {
    const dir = novaPasta()
    const em = (iso, n, id) => msg(Date.parse(iso), 'claude-opus-5', uso(n, 0), id)
    escreve(path.join(dir, 'verao.jsonl'), [
      em('2026-02-07T23:30:00-05:00', 100, 'v1'),
      em('2026-02-08T00:30:00-05:00', 1000, 'v2'),
      em('2026-03-05T23:30:00-05:00', 1, 'v3'),
      em('2026-03-06T00:30:00-05:00', 10, 'v4'),
    ])
    const codigo = [
      `process.env.TZ = 'America/New_York'`,
      `const { createUsageTracker } = require(${JSON.stringify(require.resolve('../usage'))})`,
      `const t = createUsageTracker({ projectsDir: ${JSON.stringify(dir)}, watch: false, fullWalkMs: 0, agora: () => Date.parse('2026-03-09T12:00:00-04:00') })`,
      `t.refresh(${JSON.stringify(CONF)}).then((r) => { t.close(); process.stdout.write(JSON.stringify({ d: r.days30, m: r.monthTokens })) })`,
    ].join('\n')
    const saida = JSON.parse(execFileSync(process.execPath, ['-e', codigo], { encoding: 'utf8' }))
    check('virada do horario de verao nao empurra a noite pro dia seguinte', saida.d[25] === 1 && saida.d[26] === 10, `${saida.d[25]}/${saida.d[26]} (esperado 1/10)`)
    check('primeira casa do mapa comeca na meia-noite local', saida.d[0] === 1000 && saida.m === 1011, `${saida.d[0]}/${saida.m} (esperado 1000/1011)`)
  })

  await caso('sessao de quem usa muitas horas sem parar', async () => {
    const dir = novaPasta()
    const arq = path.join(dir, 'a.jsonl')
    const agora = () => AGORA
    const HORA = 3600
    const seguidas = []
    for (let h = 14; h >= 0; h -= 0.5) seguidas.push(recente(h * HORA, 1000, `h${h}`))
    escreve(arq, seguidas)
    const r = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, agora })
    const u = await r.refresh(CONF)
    check('14 horas seguidas: a janela de agora abriu ha 4 horas', Math.round(u.session.resetMs / 60000) === 60 && u.session.tokens === 9000, `${Math.round(u.session.resetMs / 60000)}min, ${u.session.tokens} tokens`)
    acrescenta(arq, [recente(0, 500, 'mais')])
    const v = await r.refresh(CONF)
    check('mensagem nova soma na mesma janela', Math.round(v.session.resetMs / 60000) === 60 && v.session.tokens === 9500, `${Math.round(v.session.resetMs / 60000)}min, ${v.session.tokens} tokens`)
    r.close()
    escreve(arq, [recente(11 * HORA, 7, 'velha'), recente(3 * HORA, 70, 'depois da pausa'), recente(HORA, 700, 'agora')])
    const p = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, agora })
    const w = await p.refresh(CONF)
    p.close()
    check('depois de uma pausa de 5 horas a fila recomeca', Math.round(w.session.resetMs / 60000) === 120 && w.session.tokens === 770, `${Math.round(w.session.resetMs / 60000)}min, ${w.session.tokens} tokens`)
  })

  await caso('indice persistido entre aberturas', async () => {
    const dir = novaPasta()
    const idx = path.join(novaPasta(), 'uso-indice.json')
    const a1 = path.join(dir, 'a.jsonl')
    const b1 = path.join(dir, 'sub', 'b.jsonl')
    fs.mkdirSync(path.join(dir, 'sub'))
    escreve(a1, [recente(600, 10, 'p1'), recente(500, 20, 'p2')])
    const semChave = { type: 'assistant', timestamp: new Date(AGORA - 300000).toISOString(), message: { model: 'claude-opus-5', usage: uso(5, 0) } }
    escreve(b1, [recente(400, 30, 'p3'), recente(400, 30, 'p3'), semChave])
    const a = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, indice: idx })
    const ra = await a.refresh(CONF)
    a.close()
    check('fechar grava o indice', fs.existsSync(idx))
    const b = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, indice: idx })
    const rb = await b.refresh(CONF)
    const lidosB = b.stats().bytesRead
    acrescenta(a1, [recente(100, 7, 'p4')])
    acrescenta(b1, [recente(400, 30, 'p3')])
    const rb2 = await b.refresh(CONF)
    b.close()
    check('abertura com indice nao rele os arquivos', lidosB === 0, `${lidosB} bytes`)
    check(
      'abertura com indice da o mesmo resultado',
      ra.monthTokens === 65 && rb.monthTokens === ra.monthTokens && rb.days30.join() === ra.days30.join() && JSON.stringify(rb.byModel) === JSON.stringify(ra.byModel) && rb.session.tokens === ra.session.tokens,
      `${rb.monthTokens}/${ra.monthTokens}`,
    )
    check('linha nova depois de reabrir soma e a repetida nao', rb2.monthTokens === 72, `${rb2.monthTokens} (esperado 72)`)
  })

  await caso('indice que nao serve e ignorado', async () => {
    const dir = novaPasta()
    const outra = novaPasta()
    const idx = path.join(novaPasta(), 'uso-indice.json')
    escreve(path.join(dir, 'a.jsonl'), [recente(300, 40, 's1')])
    escreve(path.join(outra, 'c.jsonl'), [recente(200, 3, 's2')])
    const a = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, indice: idx })
    await a.refresh(CONF)
    a.close()
    const c = createUsageTracker({ projectsDir: outra, watch: false, fullWalkMs: 0, indice: idx })
    const rc = await c.refresh(CONF)
    c.close()
    check('indice de outra pasta nao contamina', rc.monthTokens === 3, `${rc.monthTokens} (esperado 3)`)
    const quebrado = path.join(novaPasta(), 'uso-indice.json')
    fs.writeFileSync(quebrado, '{ "v": 1, "quebrado')
    const d = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, indice: quebrado })
    const rd = await d.refresh(CONF)
    d.close()
    check('indice corrompido e ignorado sem quebrar', rd.monthTokens === 40, `${rd.monthTokens} (esperado 40)`)
  })

  await caso('arquivo mexido com o widget fechado', async () => {
    const dir = novaPasta()
    const idx = path.join(novaPasta(), 'uso-indice.json')
    const f = path.join(dir, 'f.jsonl')
    const g = path.join(dir, 'g.jsonl')
    escreve(f, [recente(300, 11, 'r1')])
    escreve(g, [recente(250, 500, 'r9')])
    const a = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, indice: idx })
    await a.refresh(CONF)
    a.close()
    const antes = fs.statSync(f).size
    escreve(f, [recente(300, 22, 'r2')])
    fs.utimesSync(f, new Date(), new Date(AGORA - 1000))
    fs.rmSync(g)
    const b = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, indice: idx })
    const rb = await b.refresh(CONF)
    b.close()
    check('arquivo reescrito do mesmo tamanho e relido', fs.statSync(f).size === antes && rb.monthTokens === 22, `${rb.monthTokens} (esperado 22)`)
  })

  await caso('indice salvo sem esperar o fechamento', async () => {
    const dir = novaPasta()
    const idx = path.join(novaPasta(), 'uso-indice.json')
    escreve(path.join(dir, 'a.jsonl'), [recente(300, 9, 't1')])
    const a = createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 0, indice: idx, indiceMs: 0 })
    await a.refresh(CONF)
    await espera(300)
    const existe = fs.existsSync(idx)
    a.close()
    check('salva o indice de tempos em tempos', existe)
  })

  await caso('fechar no meio da leitura', async () => {
    const dir = novaPasta()
    const idx = path.join(novaPasta(), 'uso-indice.json')
    const f = path.join(dir, 'f.jsonl')
    const opcoes = { projectsDir: dir, watch: false, fullWalkMs: 0, indice: idx, chunkBytes: 64, maxLineBytes: 400 }
    fs.writeFileSync(f, linha(recente(300, 5, 'm0')) + '\n' + 'x'.repeat(600))
    const a = createUsageTracker(opcoes)
    await a.refresh(CONF)
    const alvo = fs.statSync(f).size + 64
    fs.appendFileSync(f, 'x\n' + linha(recente(200, 7, 'm1')) + '\n' + linha(recente(100, 11, 'm2')) + '\n')
    const fsp = require('node:fs/promises')
    const abre = fsp.open
    let fechouNoMeio = false
    fsp.open = async (...args) => {
      const fh = await abre(...args)
      if (args[0] !== f) return fh
      const le = fh.read.bind(fh)
      fh.read = (buf, off, len, pos) => {
        if (!fechouNoMeio && pos === alvo) {
          fechouNoMeio = true
          a.close()
        }
        return le(buf, off, len, pos)
      }
      return fh
    }
    try {
      await a.refresh(CONF)
    } finally {
      fsp.open = abre
    }
    const b = createUsageTracker(opcoes)
    const rb = await b.refresh(CONF)
    b.close()
    check(
      'fechar logo depois de uma linha gigante nao perde a linha seguinte',
      fechouNoMeio && rb.monthTokens === 23,
      `${fechouNoMeio ? 'fechou no meio' : 'nao fechou no meio'}, ${rb.monthTokens} (esperado 23)`,
    )
  })

  await caso('relogio adiantado e depois corrigido', async () => {
    const dir = novaPasta()
    const idx = path.join(novaPasta(), 'uso-indice.json')
    escreve(path.join(dir, 'a.jsonl'), [recente(600, 10, 'r1')])
    let salto = 0
    const abre = () => createUsageTracker({ projectsDir: dir, watch: false, fullWalkMs: 1e9, indice: idx, agora: () => AGORA + salto })
    const a = abre()
    const r1 = await a.refresh(CONF)
    salto = 60 * DIA
    const r2 = await a.refresh(CONF)
    salto = 0
    const r3 = await a.refresh(CONF)
    check('relogio que volta ao normal recupera o historico', r1.monthTokens === 10 && r2.monthTokens === 0 && r3.monthTokens === 10, `${r1.monthTokens}/${r2.monthTokens}/${r3.monthTokens} (esperado 10/0/10)`)
    salto = 60 * DIA
    await a.refresh(CONF)
    a.close()
    salto = 0
    const b = abre()
    const rb = await b.refresh(CONF)
    b.close()
    check('indice gravado com o relogio adiantado nao vale', rb.monthTokens === 10, `${rb.monthTokens} (esperado 10)`)
  })

  await caso('pasta vigiada apagada e recriada', async () => {
    const dir = path.join(novaPasta(), 'projects')
    fs.mkdirSync(dir)
    escreve(path.join(dir, 'a.jsonl'), [recente(30, 10, 'x1')])
    let salto = 0
    const t = createUsageTracker({ projectsDir: dir, watch: true, fullWalkMs: 1e9, agora: () => Date.now() + salto })
    const r1 = await t.refresh(CONF)
    fs.rmSync(dir, { recursive: true, force: true })
    await espera(300)
    const cpu = process.cpuUsage()
    const inicio = process.hrtime.bigint()
    await espera(700)
    const gasto = process.cpuUsage(cpu)
    const parte = (gasto.user + gasto.system) / (Number(process.hrtime.bigint() - inicio) / 1000)
    const r2 = await t.refresh(CONF)
    fs.mkdirSync(dir)
    escreve(path.join(dir, 'b.jsonl'), [recente(5, 5, 'x2')])
    salto = 10 * 60000
    const r3 = await t.refresh(CONF)
    t.close()
    check('apagar a pasta vigiada nao prende o processador', parte < 0.5, `${Math.round(parte * 100)}% de um nucleo`)
    check('pasta apagada zera e, recriada, volta a contar', r1.monthTokens === 10 && r2.monthTokens === 0 && r3.monthTokens === 5, `${r1.monthTokens}/${r2.monthTokens}/${r3.monthTokens} (esperado 10/0/5)`)
  })

  await caso('pasta que nao existe', async () => {
    const t = createUsageTracker({ projectsDir: path.join(tmp, 'nao-existe'), watch: true, fullWalkMs: 0 })
    const r = await t.refresh(CONF)
    t.close()
    check('pasta inexistente devolve zeros', r.monthTokens === 0 && r.days30.length === 30 && !r.active)
  })

  // pasta vazia nao pode explodir
  const vazio = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-uso-vazio-'))
  pastas.push(vazio)
  process.env.CLAUDE_CONFIG_DIR = vazio
  delete require.cache[require.resolve('../usage')]
  const semNada = await require('../usage').getUsage(CONF)
  check(
    'sem nenhum log, devolve zeros em vez de quebrar',
    semNada.monthTokens === 0 && semNada.days30.length === 30 && semNada.byModel.length === 0,
  )
}

main()
  .catch((e) => check('a suite rodou ate o fim', false, `erro: ${(e && e.stack) || e}`))
  .finally(() => {
    for (const p of pastas) {
      try {
        fs.rmSync(p, { recursive: true, force: true })
      } catch {}
    }
    console.log(results.join('\n'))
    const falhas = results.filter((r) => r.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas ? 1 : 0)
  })
