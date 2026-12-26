const fs = require('node:fs')
const fsp = require('node:fs/promises')
const path = require('node:path')
const os = require('node:os')

const CLAUDE_DIR = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude')
const PROJECTS_DIR = path.join(CLAUDE_DIR, 'projects')

function labelFor(model) {
  if (!model) return 'desconhecido'
  const m = model.toLowerCase()
  const fam = m.includes('opus')
    ? 'Opus'
    : m.includes('sonnet')
      ? 'Sonnet'
      : m.includes('haiku')
        ? 'Haiku'
        : m.includes('fable')
          ? 'Fable'
          : m.includes('mythos')
            ? 'Mythos'
            : null
  const ver = m.match(/-(\d)-(\d+)/)
  if (fam && ver) return `${fam} ${ver[1]}.${ver[2]}`
  if (fam) return fam
  return model
}

const rotulos = new Map()
function rotulo(model) {
  let r = rotulos.get(model)
  if (r === undefined) {
    r = labelFor(model)
    rotulos.set(model, r)
  }
  return r
}

function tokensOf(entry) {
  const u = entry.usage || {}
  return (
    (u.input_tokens || 0) +
    (u.output_tokens || 0) +
    (u.cache_read_input_tokens || 0) +
    (u.cache_creation_input_tokens || 0)
  )
}

const NL = 10
const MARCA_USO = Buffer.from('"usage"')
const DIGITAL_BYTES = 256
const PARALELO = 32
const BLOCO_PADRAO = 1024 * 1024
const LINHA_MAX_PADRAO = 16 * 1024 * 1024
const VARREDURA_PADRAO_MS = 60000
const VARREDURA_SEM_WATCH_MS = 15000
const QUENTE_PADRAO_MS = 10 * 60000
const INDICE_PADRAO_MS = 10 * 60000
const VERSAO_INDICE = 1

const modelos = new Map()
function interna(model) {
  if (typeof model !== 'string') return model
  const visto = modelos.get(model)
  if (visto !== undefined) return visto
  modelos.set(model, model)
  return model
}

function entradaDaLinha(texto) {
  let obj
  try {
    obj = JSON.parse(texto)
  } catch {
    return null
  }
  if (!obj || obj.type !== 'assistant' || !obj.message || !obj.message.usage) return null
  if (obj.message.model === '<synthetic>') return null
  const ts = Date.parse(obj.timestamp || obj.message.timestamp || 0)
  if (!ts) return null
  return {
    ts,
    model: interna(obj.message.model),
    tokens: tokensOf({ usage: obj.message.usage }),
    key: `${obj.message.id || ''}:${obj.requestId || obj.uuid || ''}`,
  }
}

function juntaCauda(cauda, vis) {
  if (vis.length >= DIGITAL_BYTES || !cauda || !cauda.length) {
    return Buffer.from(vis.subarray(Math.max(0, vis.length - DIGITAL_BYTES)))
  }
  const junto = Buffer.concat([cauda, vis])
  return junto.length > DIGITAL_BYTES ? Buffer.from(junto.subarray(junto.length - DIGITAL_BYTES)) : junto
}

async function listaJsonl(raiz) {
  const saida = []
  const fila = [raiz]
  while (fila.length) {
    const lote = fila.splice(0, PARALELO)
    const pastas = await Promise.all(
      lote.map((dir) =>
        fsp.readdir(dir, { withFileTypes: true }).then(
          (itens) => ({ dir, itens }),
          () => null,
        ),
      ),
    )
    for (const p of pastas) {
      if (!p) continue
      for (const it of p.itens) {
        const full = path.join(p.dir, it.name)
        if (it.isDirectory()) fila.push(full)
        else if (it.isFile() && it.name.endsWith('.jsonl')) saida.push(full)
      }
    }
  }
  return saida
}

async function statEmLote(caminhos) {
  const saida = new Map()
  for (let i = 0; i < caminhos.length; i += PARALELO) {
    const lote = caminhos.slice(i, i + PARALELO)
    const sts = await Promise.all(lote.map((p) => fsp.stat(p).catch(() => null)))
    for (let j = 0; j < lote.length; j++) if (sts[j]) saida.set(lote[j], sts[j])
  }
  return saida
}

const DAYS = 30
const SESSION_MS = 5 * 3600 * 1000

// map a Claude Code tool name to what the pet is "doing"
const ACTIVITY_BY_TOOL = {
  Edit: 'editing',
  MultiEdit: 'editing',
  Write: 'editing',
  NotebookEdit: 'editing',
  Read: 'reading',
  Grep: 'reading',
  Glob: 'reading',
  LS: 'reading',
  Bash: 'running',
  BashOutput: 'running',
  KillShell: 'running',
  WebSearch: 'researching',
  WebFetch: 'researching',
  Task: 'delegating',
  Agent: 'delegating',
  TodoWrite: 'planning',
  ExitPlanMode: 'planning',
  AskUserQuestion: 'waiting',
}

const CAUDA_INICIAL = 65536
const CAUDA_MAX = 8 * 1024 * 1024
let ultimaAtividade = null

// Classify what Claude Code is doing right now by reading the tail of the most
// recently touched session log: the latest tool_use → an activity, plan mode
// (permission-mode) wins over everything. Returns null when there's no signal.
async function detectActivity(file) {
  let fh
  try {
    fh = await fsp.open(file, 'r')
    const { size, mtimeMs } = await fh.stat()
    const u = ultimaAtividade
    if (u && u.file === file && u.size === size && u.mtimeMs === mtimeMs) return u.valor
    let len = Math.min(size, CAUDA_INICIAL)
    for (;;) {
      const buf = Buffer.alloc(len)
      await fh.read(buf, 0, len, size - len)
      const r = classificaCauda(buf.toString('utf8'))
      if (r.lidas > 0 || len >= size || len >= CAUDA_MAX) {
        ultimaAtividade = { file, size, mtimeMs, valor: r.valor }
        return r.valor
      }
      len = Math.min(size, len * 4, CAUDA_MAX)
    }
  } catch {
    return null
  } finally {
    if (fh) await fh.close().catch(() => {})
  }
}

function classificaCauda(raw) {
  const lines = raw.split('\n').filter(Boolean)
  let activity = null
  let permMode = null
  let lidas = 0
  for (let i = lines.length - 1; i >= 0 && i >= lines.length - 80; i--) {
    let o
    try {
      o = JSON.parse(lines[i])
    } catch {
      continue
    }
    lidas++
    if (permMode === null && (o.type === 'permission-mode' || o.type === 'mode')) {
      const v = o.mode || o.permissionMode || o.value
      if (typeof v === 'string') permMode = v
    }
    if (activity === null && o.type === 'assistant' && Array.isArray(o.message?.content)) {
      const blocks = o.message.content
      const tools = blocks.filter((b) => b && b.type === 'tool_use')
      if (tools.length) activity = ACTIVITY_BY_TOOL[tools[tools.length - 1].name] || 'working'
    }
    if (activity !== null && permMode !== null) break
  }
  return { lidas, valor: permMode === 'plan' ? 'planning' : activity }
}

// Plan presets (token budgets ~= 100%). Calibrated for Max 5x from the official
// panel (5h ~24% at 152M tokens, weekly ~62% at 2.14B); Pro/Max20x scaled by the
// plan multiplier. ESTIMATES — Anthropic doesn't publish exact numbers.
const PLAN_BUDGETS = {
  pro: { session: 126e6, week: 690e6 },
  max5x: { session: 630e6, week: 3450e6 },
  max20x: { session: 2520e6, week: 13800e6 },
}

function createUsageTracker(opcoes = {}) {
  const raiz = opcoes.projectsDir || PROJECTS_DIR
  const bloco = Math.max(1, Math.floor(opcoes.chunkBytes || BLOCO_PADRAO))
  const linhaMax = Math.max(1, Math.floor(opcoes.maxLineBytes || LINHA_MAX_PADRAO))
  const varreduraMs = opcoes.fullWalkMs == null ? VARREDURA_PADRAO_MS : opcoes.fullWalkMs
  const quenteMs = opcoes.hotMs == null ? QUENTE_PADRAO_MS : opcoes.hotMs
  const comWatch = !!opcoes.watch
  const agora = typeof opcoes.agora === 'function' ? opcoes.agora : Date.now
  const arquivoIndice = opcoes.indice || null
  const indiceMs = opcoes.indiceMs == null ? INDICE_PADRAO_MS : opcoes.indiceMs

  const arquivos = new Map()
  const porChave = new Map()
  const sujos = new Set()
  let semChaveTotal = 0
  let indicePendente = !!arquivoIndice
  let indiceSujo = false
  let indiceSalvoEm = 0
  let salvando = null
  let podarNaCarga = false
  let precisaVarrer = true
  let varridoEm = 0
  let observador = null
  let emCurso = null
  let diaPodado = null
  let inicioSessao = null
  let bufLeitura = null
  let lidos = 0
  let arquivosLidos = 0
  let medidas = { ms: 0, bytesRead: 0, filesRead: 0, files: 0, entries: 0, walked: false }

  function ligaObservador() {
    if (observador) return
    try {
      observador = fs.watch(raiz, { recursive: true, persistent: false }, (_tipo, nome) => {
        if (!nome) {
          precisaVarrer = true
          return
        }
        const relativo = String(nome)
        if (path.isAbsolute(relativo)) {
          desligaObservador()
          precisaVarrer = true
          return
        }
        if (relativo.endsWith('.jsonl')) sujos.add(path.join(raiz, relativo))
      })
      observador.on('error', () => {
        desligaObservador()
        precisaVarrer = true
      })
    } catch {
      observador = null
    }
  }

  function desligaObservador() {
    if (!observador) return
    try {
      observador.close()
    } catch {}
    observador = null
  }

  if (comWatch) ligaObservador()

  function recomeca() {
    arquivos.clear()
    porChave.clear()
    sujos.clear()
    semChaveTotal = 0
    precisaVarrer = true
    indiceSujo = true
    inicioSessao = null
  }

  // A janela de 5h abre na primeira mensagem depois que a anterior acaba. Sem uma
  // pausa que diga onde a fila comeca, so olhando todas as mensagens guardadas.
  function inicioPorTudo() {
    const ts = new Float64Array(porChave.size + semChaveTotal)
    let n = 0
    for (const v of porChave.values()) ts[n++] = v.e.ts
    for (const est of arquivos.values()) for (const e of est.semChave) ts[n++] = e.ts
    let inicio = null
    for (const t of ts.subarray(0, n).sort()) if (inicio === null || t >= inicio + SESSION_MS) inicio = t
    return inicio
  }

  function novoEstado() {
    return {
      tamanho: 0,
      mtimeMs: 0,
      ino: 0,
      inoLido: null,
      mtimeLido: null,
      offset: 0,
      vistoAte: -1,
      pulando: false,
      digital: null,
      chaves: [],
      semChave: [],
    }
  }

  function anotaStat(arq, st) {
    if (!st.isFile()) return
    let est = arquivos.get(arq)
    if (!est) {
      est = novoEstado()
      arquivos.set(arq, est)
    }
    est.tamanho = st.size
    est.mtimeMs = st.mtimeMs
    est.ino = st.ino || 0
  }

  function esquece(est) {
    indiceSujo = true
    for (const k of est.chaves) {
      const atual = porChave.get(k)
      if (!atual) continue
      atual.n -= 1
      if (atual.n <= 0) porChave.delete(k)
    }
    semChaveTotal -= est.semChave.length
    est.chaves = []
    est.semChave = []
  }

  function reinicia(est) {
    esquece(est)
    est.offset = 0
    est.vistoAte = -1
    est.pulando = false
    est.digital = null
  }

  function guarda(est, e, limite) {
    if (!e || e.ts < limite) return
    if (e.key === ':') {
      est.semChave.push(e)
      semChaveTotal += 1
      return
    }
    const atual = porChave.get(e.key)
    if (atual) {
      atual.n += 1
      est.chaves.push(atual.e.key)
    } else {
      porChave.set(e.key, { e, n: 1 })
      est.chaves.push(e.key)
    }
  }

  function poda(limite) {
    indiceSujo = true
    for (const [k, v] of porChave) if (v.e.ts < limite) porChave.delete(k)
    semChaveTotal = 0
    for (const est of arquivos.values()) {
      if (est.chaves.length) est.chaves = est.chaves.filter((k) => porChave.has(k))
      if (est.semChave.length) est.semChave = est.semChave.filter((e) => e.ts >= limite)
      semChaveTotal += est.semChave.length
    }
  }

  function processa(est, pedacos, final, limite) {
    const linhaBuf = pedacos.length ? Buffer.concat(pedacos.concat([final])) : final
    if (linhaBuf.indexOf(MARCA_USO) === -1) return
    guarda(est, entradaDaLinha(linhaBuf.toString('utf8')), limite)
  }

  async function leLinhas(fh, est, tamanho, limite) {
    if (!bufLeitura) bufLeitura = Buffer.allocUnsafe(bloco)
    const buf = bufLeitura
    let pos = est.pulando ? Math.max(est.vistoAte, est.offset) : est.offset
    let cauda = est.pulando ? null : est.digital
    let pulando = est.pulando
    let pedacos = []
    let tamPedacos = 0
    while (pos < tamanho) {
      const { bytesRead: n } = await fh.read(buf, 0, Math.min(buf.length, tamanho - pos), pos)
      if (!n) break
      lidos += n
      const vis = n === buf.length ? buf : buf.subarray(0, n)
      const primeiro = vis.indexOf(NL)
      if (primeiro === -1) {
        if (!pulando) {
          if (tamPedacos + n > linhaMax) {
            pulando = true
            pedacos = []
            tamPedacos = 0
          } else {
            pedacos.push(Buffer.from(vis))
            tamPedacos += n
          }
        }
        cauda = juntaCauda(cauda, vis)
        pos += n
        continue
      }
      if (!pulando && tamPedacos + primeiro <= linhaMax) processa(est, pedacos, vis.subarray(0, primeiro), limite)
      pulando = false
      est.pulando = false
      pedacos = []
      tamPedacos = 0
      const ultimo = vis.lastIndexOf(NL)
      let h = vis.indexOf(MARCA_USO, primeiro + 1)
      while (h !== -1 && h < ultimo) {
        const ini = vis.lastIndexOf(NL, h) + 1
        const fim = vis.indexOf(NL, h)
        if (fim - ini <= linhaMax) guarda(est, entradaDaLinha(vis.toString('utf8', ini, fim)), limite)
        h = vis.indexOf(MARCA_USO, fim + 1)
      }
      est.offset = pos + ultimo + 1
      est.digital = juntaCauda(cauda, vis.subarray(0, ultimo + 1))
      const resto = n - (ultimo + 1)
      if (resto > linhaMax) {
        pulando = true
      } else if (resto > 0) {
        pedacos.push(Buffer.from(vis.subarray(ultimo + 1)))
        tamPedacos = resto
      }
      cauda = juntaCauda(cauda, vis)
      pos += n
    }
    est.pulando = pulando
    est.vistoAte = pos
  }

  async function consome(arq, est, limite) {
    let fh
    try {
      fh = await fsp.open(arq, 'r')
    } catch {
      return
    }
    try {
      const st = await fh.stat()
      arquivosLidos += 1
      indiceSujo = true
      const ino = st.ino || 0
      if (
        (est.inoLido !== null && ino !== est.inoLido) ||
        st.size < est.offset ||
        (est.pulando && st.size < est.vistoAte)
      ) {
        reinicia(est)
      }
      if (est.digital && est.offset > 0) {
        const conf = Buffer.alloc(est.digital.length)
        const { bytesRead } = await fh.read(conf, 0, conf.length, est.offset - conf.length)
        lidos += bytesRead
        if (bytesRead !== conf.length || !conf.equals(est.digital)) reinicia(est)
      }
      est.inoLido = ino
      est.ino = ino
      est.tamanho = st.size
      est.mtimeMs = st.mtimeMs
      est.mtimeLido = st.mtimeMs
      await leLinhas(fh, est, st.size, limite)
    } catch {
    } finally {
      await fh.close().catch(() => {})
    }
  }

  async function atualizaArquivos(now) {
    const intervalo = comWatch && !observador ? Math.min(varreduraMs, VARREDURA_SEM_WATCH_MS) : varreduraMs
    if (precisaVarrer || Math.abs(now - varridoEm) >= intervalo) {
      precisaVarrer = false
      varridoEm = now
      sujos.clear()
      if (comWatch) ligaObservador()
      const sts = await statEmLote(await listaJsonl(raiz))
      for (const [arq, est] of arquivos) {
        if (sts.has(arq)) continue
        esquece(est)
        arquivos.delete(arq)
      }
      for (const [arq, st] of sts) anotaStat(arq, st)
      return true
    }
    const alvo = new Set(sujos)
    sujos.clear()
    const quente = now - quenteMs
    for (const [arq, est] of arquivos) if (est.mtimeMs >= quente) alvo.add(arq)
    if (!alvo.size) return false
    const lista = [...alvo]
    const sts = await statEmLote(lista)
    for (const arq of lista) {
      const st = sts.get(arq)
      if (st) {
        anotaStat(arq, st)
        continue
      }
      const est = arquivos.get(arq)
      if (!est) continue
      esquece(est)
      arquivos.delete(arq)
    }
    return false
  }

  function serializaIndice() {
    const modelosLista = []
    const idxModelo = new Map()
    const m = (x) => {
      if (typeof x !== 'string') return -1
      let i = idxModelo.get(x)
      if (i === undefined) {
        i = modelosLista.length
        modelosLista.push(x)
        idxModelo.set(x, i)
      }
      return i
    }
    const chaves = []
    const idxChave = new Map()
    for (const [k, v] of porChave) {
      idxChave.set(k, chaves.length)
      chaves.push([k, v.e.ts, v.e.tokens, m(v.e.model)])
    }
    const lista = []
    for (const [arq, est] of arquivos) {
      const ks = []
      for (const k of est.chaves) {
        const i = idxChave.get(k)
        if (i !== undefined) ks.push(i)
      }
      lista.push([
        arq,
        est.tamanho,
        est.mtimeMs,
        est.ino,
        est.inoLido,
        est.mtimeLido,
        est.offset,
        est.vistoAte,
        est.pulando ? 1 : 0,
        est.digital ? est.digital.toString('base64') : null,
        ks,
        est.semChave.map((e) => [e.ts, e.tokens, m(e.model)]),
      ])
    }
    return JSON.stringify({ v: VERSAO_INDICE, raiz, dia: diaPodado, modelos: modelosLista, chaves, arquivos: lista })
  }

  async function carregaIndice(hoje) {
    indicePendente = false
    let dados
    try {
      dados = JSON.parse(await fsp.readFile(arquivoIndice, 'utf8'))
    } catch {
      return
    }
    if (!dados || dados.v !== VERSAO_INDICE || dados.raiz !== raiz) return
    if (Number(dados.dia) > hoje) return
    if (!Array.isArray(dados.modelos) || !Array.isArray(dados.chaves) || !Array.isArray(dados.arquivos)) return
    try {
      const modelo = (i) => (i >= 0 ? interna(dados.modelos[i]) : undefined)
      const tabela = dados.chaves.map(([key, ts, tokens, mi]) => ({ e: { ts, model: modelo(mi), tokens, key }, n: 0 }))
      for (const [arq, tamanho, mtimeMs, ino, inoLido, mtimeLido, offset, vistoAte, pulando, digital, ks, sem] of dados.arquivos) {
        const est = novoEstado()
        est.tamanho = tamanho
        est.mtimeMs = mtimeMs
        est.ino = ino
        est.inoLido = inoLido
        est.mtimeLido = mtimeLido
        est.offset = offset
        est.vistoAte = vistoAte
        est.pulando = !!pulando
        est.digital = digital ? Buffer.from(digital, 'base64') : null
        for (const i of ks) {
          const v = tabela[i]
          if (!v) continue
          v.n += 1
          est.chaves.push(v.e.key)
        }
        for (const [ts, tokens, mi] of sem) est.semChave.push({ ts, model: modelo(mi), tokens, key: ':' })
        semChaveTotal += est.semChave.length
        arquivos.set(arq, est)
      }
      for (const v of tabela) if (v.n > 0) porChave.set(v.e.key, v)
      podarNaCarga = true
    } catch {
      recomeca()
    }
  }

  async function salvaIndice(now) {
    let texto
    try {
      texto = serializaIndice()
    } catch {
      return
    }
    indiceSujo = false
    indiceSalvoEm = now
    const tmp = `${arquivoIndice}.${process.pid}.tmp`
    try {
      await fsp.mkdir(path.dirname(arquivoIndice), { recursive: true })
      await fsp.writeFile(tmp, texto)
      await fsp.rename(tmp, arquivoIndice)
    } catch {
      indiceSujo = true
      await fsp.rm(tmp, { force: true }).catch(() => {})
    }
  }

  function fecha() {
    desligaObservador()
    if (!arquivoIndice || indicePendente || (!indiceSujo && !salvando)) return
    const tmp = `${arquivoIndice}.${process.pid}.saida.tmp`
    try {
      fs.mkdirSync(path.dirname(arquivoIndice), { recursive: true })
      fs.writeFileSync(tmp, serializaIndice())
      fs.renameSync(tmp, arquivoIndice)
      indiceSujo = false
    } catch {
      try {
        fs.rmSync(tmp, { force: true })
      } catch {}
    }
  }

  async function executa(config) {
    const t0 = process.hrtime.bigint()
    lidos = 0
    arquivosLidos = 0
    const now = agora()
    const dayMs = 24 * 3600 * 1000
    const startOfToday = new Date(now)
    startOfToday.setHours(0, 0, 0, 0)
    const todayMs = startOfToday.getTime()
    let weekStart = now - 7 * dayMs
    let weekResetMs = null
    if (config.weeklyAnchorIso) {
      const anchor = Date.parse(config.weeklyAnchorIso)
      if (!Number.isNaN(anchor)) {
        const period = 7 * dayMs
        const lastReset = anchor + Math.floor((now - anchor) / period) * period
        weekStart = lastReset
        weekResetMs = lastReset + period - now
      }
    }
    const inicioDia = new Array(DAYS)
    for (let i = 0; i < DAYS; i++) {
      const d = new Date(todayMs)
      d.setDate(d.getDate() - (DAYS - 1 - i))
      inicioDia[i] = d.getTime()
    }
    const start30 = inicioDia[0]
    const fiveMinAgo = now - 5 * 60000
    const recentCutoff = now - 12 * 3600 * 1000
    const scanCutoff = start30 - dayMs

    if (indicePendente) await carregaIndice(todayMs)
    if (diaPodado !== null && todayMs < diaPodado) recomeca()
    if (diaPodado !== todayMs || podarNaCarga) {
      if (diaPodado !== null || podarNaCarga) poda(scanCutoff)
      diaPodado = todayMs
      podarNaCarga = false
    }

    const varreu = await atualizaArquivos(now)
    for (const [arq, est] of arquivos) {
      if (est.mtimeMs < scanCutoff) continue
      if (est.tamanho === est.vistoAte && est.ino === est.inoLido && est.mtimeMs === est.mtimeLido) continue
      await consome(arq, est, scanCutoff)
    }

    let lastMtime = 0
    let newestFile = null
    for (const [arq, est] of arquivos) {
      if (est.mtimeMs < scanCutoff) continue
      if (est.mtimeMs > lastMtime) {
        lastMtime = est.mtimeMs
        newestFile = arq
      }
    }

    let todayTokens = 0
    let weekTokens = 0
    let monthTokens = 0
    const byModel = new Map() // tokens per model, 7 days
    const days30 = new Array(DAYS).fill(0) // tokens per day
    const recent = [] // last 12h, to detect the 5h session
    let last5mTokens = 0

    const soma = (e) => {
      if (e.ts < start30) return
      const t = e.tokens
      monthTokens += t

      let dayIdx = Math.min(DAYS - 1, Math.max(0, Math.floor((e.ts - start30) / dayMs)))
      while (dayIdx < DAYS - 1 && e.ts >= inicioDia[dayIdx + 1]) dayIdx++
      while (dayIdx > 0 && e.ts < inicioDia[dayIdx]) dayIdx--
      days30[dayIdx] += t

      if (e.ts >= weekStart) {
        weekTokens += t
        const lbl = rotulo(e.model)
        byModel.set(lbl, (byModel.get(lbl) || 0) + t)
      }
      if (e.ts >= todayMs) todayTokens += t
      if (e.ts >= recentCutoff) recent.push({ ts: e.ts, tokens: t })
      if (e.ts >= fiveMinAgo) last5mTokens += t
    }
    for (const v of porChave.values()) soma(v.e)
    for (const est of arquivos.values()) for (const e of est.semChave) soma(e)

    // 5h session window (like /usage "Current session")
    recent.sort((a, b) => a.ts - b.ts)
    let sStart = null
    let desde = recent.length - 1
    while (desde >= 0 && recent[desde].ts - (desde ? recent[desde - 1].ts : recentCutoff) < SESSION_MS) desde--
    if (desde < 0 && recent.length) {
      const serve = inicioSessao !== null && inicioSessao + SESSION_MS >= recentCutoff
      sStart = serve ? inicioSessao : inicioPorTudo()
    }
    for (let i = Math.max(0, desde); i < recent.length; i++) {
      if (sStart === null || recent[i].ts >= sStart + SESSION_MS) sStart = recent[i].ts
    }
    inicioSessao = sStart
    const sEnd = sStart === null ? null : sStart + SESSION_MS
    const planB = PLAN_BUDGETS[config.plan]
    const sessionBudget = planB ? planB.session : config.sessionTokenBudget
    const weeklyBudget = planB ? planB.week : config.weeklyTokenBudget

    const session = { tokens: 0, pct: 0, resetMs: 0, active: false }
    if (sStart !== null && now < sEnd) {
      let tk = 0
      for (const e of recent) if (e.ts >= sStart && e.ts < sEnd) tk += e.tokens
      session.tokens = tk
      session.active = true
      session.resetMs = sEnd - now
      session.pct = sessionBudget ? Math.min(100, (tk / sessionBudget) * 100) : 0
    }

    const weekPct = weeklyBudget ? Math.min(100, (weekTokens / weeklyBudget) * 100) : 0

    const lastActivityMs = lastMtime ? now - lastMtime : Infinity
    const active = lastActivityMs <= (config.activeThresholdMs || 20000)
    const sleeping = lastActivityMs >= (config.sleepThresholdMs || 300000)

    // what Claude is doing right now (only meaningful while active)
    const activity = active && newestFile ? await detectActivity(newestFile) : null

    const byModelArr = [...byModel.entries()]
      .map(([label, tokens]) => ({ label, tokens }))
      .sort((a, b) => b.tokens - a.tokens)

    medidas = {
      ms: Number(process.hrtime.bigint() - t0) / 1e6,
      bytesRead: lidos,
      filesRead: arquivosLidos,
      files: arquivos.size,
      entries: porChave.size + semChaveTotal,
      walked: varreu,
    }

    if (arquivoIndice && indiceSujo && !salvando && now - indiceSalvoEm >= indiceMs) {
      salvando = salvaIndice(now).finally(() => {
        salvando = null
      })
    }

    return {
      session,
      week: { tokens: weekTokens, pct: weekPct, resetMs: weekResetMs },
      today: { tokens: todayTokens },
      byModel: byModelArr,
      days30,
      monthTokens,
      tokensPerMin: Math.round(last5mTokens / 5),
      active,
      sleeping,
      activity,
      lastActivityMs,
      ts: now,
    }
  }

  function refresh(config) {
    if (!emCurso) {
      emCurso = executa(config || {}).finally(() => {
        emCurso = null
      })
    }
    return emCurso
  }

  return {
    refresh,
    stats: () => ({ ...medidas }),
    close: fecha,
  }
}

let padrao = null
function getUsage(config) {
  if (!padrao) padrao = createUsageTracker({ fullWalkMs: 0 })
  return padrao.refresh(config)
}

module.exports = { getUsage, createUsageTracker }
