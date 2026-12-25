// Aquecimento: uma chamada minima na conta ATIVA, so pra iniciar a janela de
// 5h, que so comeca a contar na primeira interacao.
//
// AVISO — por que apenas a conta ativa:
//
// A versao anterior aquecia todas via `cswap run`. Isso derruba o login das
// contas. `cswap run` roda o claude num CLAUDE_CONFIG_DIR isolado; o claude
// rotaciona a familia de tokens la dentro e nada sincroniza de volta pro cofre
// (o proprio cswap documenta isso em session.py). O `cswap switch` grava no
// login vivo a credencial do cofre — que virou uma geracao ja consumida, e o
// servidor responde 401 pra sempre. Resultado: a conta parece viva na lista
// (o uso e lido do perfil de sessao) mas morre no instante em que voce troca
// pra ela.
//
// Nao ha como sincronizar de volta sem efeito colateral: `cswap add` sempre
// marca a conta como ativa. Entao a conta ativa e a unica que da pra aquecer
// com seguranca — nela a chamada vai pro login vivo, que o cswap mantem em dia.
//
// Conta envenenada se recupera com: CLAUDE_CONFIG_DIR=<perfil da sessao> cswap
// add --slot N  (ver `renew.cmd --diagnostico`).
const fs = require('node:fs')
const path = require('node:path')
const { spawn, execFile } = require('node:child_process')
const swap = require('./swap')

const MODELO_PADRAO = 'haiku'
const PROMPT_PADRAO = 'ok'
const TIMEOUT_PADRAO = 120000
const ARG_SEGURO = /^[\w.:@[\]/-]+$/

let stateDir = null
function setStateDir(dir) {
  stateDir = dir
}
function marcaPath() {
  return path.join(stateDir || '.', 'aquecimento.json')
}
function leMarca() {
  try {
    const o = JSON.parse(fs.readFileSync(marcaPath(), 'utf8'))
    return o && typeof o === 'object' ? o : {}
  } catch {
    return {}
  }
}
function gravaMarca(o) {
  try {
    fs.mkdirSync(path.dirname(marcaPath()), { recursive: true })
    fs.writeFileSync(marcaPath(), JSON.stringify(o, null, 2))
  } catch {}
}

// O `cswap run` recusa rodar se ja existe CLAUDE_CONFIG_DIR no ambiente — e o
// widget pode ter subido justamente de uma sessao que tinha um. A chave de API
// tambem sai: com ela setada o claude ignora o login OAuth e o aquecimento
// nao contaria pra conta certa.
function envLimpa() {
  const env = { ...process.env }
  delete env.CLAUDE_CONFIG_DIR
  delete env.ANTHROPIC_API_KEY
  delete env.ANTHROPIC_AUTH_TOKEN
  return env
}

function pctDe(c) {
  return c && c.five && typeof c.five.pct === 'number' ? c.five.pct : null
}

// Janela parada e o sinal real de conta fria: sem resets_at futuro, o ciclo de
// 5h ainda nem comecou a contar.
function janelaFria(c) {
  if (!c || !c.five) return true
  if (typeof c.five.resetMs !== 'number') return true
  return c.five.resetMs <= 0
}

function listaContas() {
  const st = swap.readAccounts()
  return st && Array.isArray(st.accounts) ? st.accounts : []
}

function alvos({ incluirDesligadas = false, apenas = null } = {}) {
  let cs = listaContas()
  if (!incluirDesligadas) cs = cs.filter((c) => !c.disabled)
  if (apenas != null) {
    const id = String(apenas).toLowerCase()
    cs = cs.filter((c) => String(c.number) === id || (c.email || '').toLowerCase() === id || (c.alias || '').toLowerCase() === id)
  }
  return cs
}

function rotulo(c) {
  return c.alias ? `${c.number} (${c.alias})` : `${c.number} (${c.email || 'sem email'})`
}

// Conta ja aquecida e com janela rodando nao precisa de outra chamada; o
// objetivo e ter o ciclo no ar, nao queimar quota a toa.
//
// O recuo depois de falhar importa: conta com o acesso cortado pela org nunca
// vai aquecer, e sem isto ela seria tentada de novo a cada vez que o widget
// abre. Passadas 12h vale um novo teste, caso o acesso tenha voltado.
const RECUO_FALHA_MS = 12 * 60 * 60 * 1000
const JANELA_REPETE_MS = 4 * 60 * 60 * 1000
function falhaEmRecuo(marca, numero) {
  const f = marca.falhas && marca.falhas[String(numero)]
  return f && f.quando && Date.now() - Date.parse(f.quando) < RECUO_FALHA_MS ? f : null
}
const NAO_ATIVA = 'so a conta ativa pode ser aquecida com seguranca'
function precisa(c, marca, { force = false } = {}) {
  // Conta que nao e a ativa nao pode ser aquecida: ver AVISO no topo. Nem com
  // --force — forcar aqui derruba o login da conta.
  if (!c.active) return NAO_ATIVA
  if (force) return null
  if (!janelaFria(c)) return 'a janela de 5h ja esta rodando'
  const q = marca.contas && marca.contas[String(c.number)]
  if (q && Date.now() - Date.parse(q) < JANELA_REPETE_MS) return 'aquecida ha menos de 4h'
  const f = falhaEmRecuo(marca, c.number)
  if (f) {
    return `falhou ha pouco (${f.motivo || 'sem motivo'}) — nova tentativa em 12h`
  }
  return null
}

// O cswap sempre imprime "Launching Account-N ..."; sem tirar essa linha o
// motivo da falha chega na tela junto com ruido.
function motivoDe(r) {
  const linhas = String(r.stderr || r.stdout || '')
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l && !/^Launching Account-/.test(l))
  return linhas[0] || `codigo ${r.code}`
}

// So a conta ativa, e falando com o `claude` direto — nunca `cswap run`. Ver o
// AVISO no topo: `cswap run` roda num perfil isolado, o claude rotaciona o
// token la dentro e o cofre fica com uma geracao ja consumida.
async function aquece(c, opts = {}) {
  if (!c.active) {
    return { ok: false, code: -1, ms: 0, erro: 'recusado: so a conta ativa pode ser aquecida' }
  }
  const modelo = opts.modelo || MODELO_PADRAO
  const prompt = opts.prompt || PROMPT_PADRAO
  const t0 = Date.now()
  const r = await execClaude(['-p', prompt, '--model', modelo], opts.timeout || TIMEOUT_PADRAO)
  return { ok: r.ok, code: r.code, ms: Date.now() - t0, erro: r.ok ? null : motivoDe(r) }
}

function achaNoPath(nome) {
  for (const dir of String(process.env.PATH || '').split(path.delimiter)) {
    const p = path.join(dir.replace(/"/g, ''), nome)
    try {
      if (dir && fs.statSync(p).isFile()) return p
    } catch {}
  }
  return null
}

function comandoClaude(args) {
  if (process.platform !== 'win32') return { bin: 'claude', args }
  const cmd = achaNoPath('claude.cmd')
  const exe = cmd ? null : achaNoPath('claude.exe')
  if (exe) return { bin: exe, args }
  if (!cmd) return { erro: 'claude nao encontrado no PATH' }
  if (/[%!"\r\n]/.test(cmd)) return { erro: `caminho do claude.cmd com % ! ou aspas, que o cmd.exe interpretaria: ${cmd}` }
  if (!args.every((a) => ARG_SEGURO.test(a))) return { erro: 'modelo recusado: use so letras, numeros e . _ - : @ / [ ]' }
  const linha = [cmd, ...args].map((a) => `"${a}"`).join(' ')
  return {
    bin: process.env.ComSpec || 'cmd.exe',
    args: ['/d', '/s', '/c', `"${linha}"`],
    opts: { windowsVerbatimArguments: true },
  }
}

function execClaude(args, timeout) {
  return new Promise((resolve) => {
    const cmd = comandoClaude(args)
    if (cmd.erro) {
      resolve({ ok: false, code: -1, stdout: '', stderr: cmd.erro })
      return
    }
    let child
    try {
      child = spawn(cmd.bin, cmd.args, {
        windowsHide: true,
        stdio: ['pipe', 'pipe', 'pipe'],
        env: envLimpa(),
        ...cmd.opts,
      })
    } catch (e) {
      resolve({ ok: false, code: -1, stdout: '', stderr: String((e && e.message) || e) })
      return
    }
    let out = ''
    let err = ''
    let done = false
    const finish = (r) => {
      if (done) return
      done = true
      clearTimeout(timer)
      resolve(r)
    }
    const timer = setTimeout(() => {
      try {
        if (child.exitCode === null && child.signalCode === null) {
          if (process.platform === 'win32' && child.pid) {
            const taskkill = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'taskkill.exe')
            execFile(taskkill, ['/pid', String(child.pid), '/T', '/F'], { windowsHide: true }, () => child.kill())
          } else child.kill()
        }
      } catch {}
      finish({ ok: false, code: -1, stdout: out, stderr: `tempo esgotado em ${timeout}ms` })
    }, timeout)
    child.stdout.on('data', (d) => {
      if (out.length < 20000) out += d
    })
    child.stderr.on('data', (d) => {
      if (err.length < 20000) err += d
    })
    child.on('error', (e) => finish({ ok: false, code: -1, stdout: out, stderr: String((e && e.message) || e) }))
    child.on('exit', (code) => {
      const folga = setTimeout(() => finish({ ok: code === 0, code, stdout: out, stderr: err }), 500)
      if (folga.unref) folga.unref()
    })
    child.on('close', (code) => finish({ ok: code === 0, code, stdout: out, stderr: err }))
    try {
      child.stdin.end()
    } catch {}
  })
}

// Guarda contra a morte silenciosa de conta.
//
// Enquanto uma conta esta ativa, o claude rotaciona o token dela no login vivo.
// O cswap so devolve essa rotacao pro cofre quando uma consulta de uso da certo
// (ele exige o veredito do probe). Se a rede falhar por algumas horas — e falha
// —, o cofre fica com uma geracao ja consumida sem ninguem perceber. Na hora em
// que o autoswitch sair dessa conta, ela morre: 401 pra sempre.
//
// `cswap add` na conta que JA e a ativa e um resync seguro: grava a credencial
// viva no cofre e nao mexe em quem esta ativo (o slot ja era o ativo).
function motivoPraNaoGravar(ativa, vivo, cofre) {
  const n = ativa.number
  if (ativa.disabled) return `conta ${n} está fora da rotação; resync pulado pra não religar ela`
  if (vivo.email && ativa.email && vivo.email.toLowerCase() !== String(ativa.email).toLowerCase()) {
    return `login vivo é de outra conta (${vivo.email}); cofre da conta ${n} preservado`
  }
  if (vivo.org && ativa.orgUuid && vivo.org !== ativa.orgUuid) {
    return `login vivo é de outra organização; cofre da conta ${n} preservado`
  }
  if (!vivo.lido) return process.platform === 'darwin' ? null : `não deu pra ler o login vivo; cofre da conta ${n} preservado`
  if (!vivo.temAccess) {
    return `login vivo da conta ${n} está sem token; cofre preservado. Faça /login e rode cswap add --slot ${n}`
  }
  if (!vivo.temRefresh && cofre.temRefresh) return `login vivo da conta ${n} perdeu o refresh token; cofre preservado`
  if (cofre.lido && cofre.expira != null && vivo.expira != null && cofre.expira > vivo.expira) {
    return `cofre da conta ${n} tem uma geração mais nova que o login vivo; cofre preservado`
  }
  return null
}

async function sincronizaCofre() {
  const ativa = listaContas().find((c) => c.active)
  if (!ativa) return { ok: false, message: 'nenhuma conta ativa' }
  const n = ativa.number
  const pula = motivoPraNaoGravar(ativa, swap.loginVivo(), swap.cofreDe(n, ativa.email, { semCache: true }))
  if (pula) return { ok: false, pulado: true, numero: n, message: pula }
  if (swap.mesmaGeracao(n, ativa.email)) return { ok: true, numero: n, message: `cofre da conta ${n} já estava em dia` }
  const args = ['add', '--slot', String(n)]
  if (ativa.alias) args.push('--alias', ativa.alias)
  const r = await swap.run(args, { timeout: 60000, env: envLimpa() })
  const cancelou = /cancel/i.test(`${r.stdout || ''}\n${r.stderr || ''}`)
  const ok = r.ok && !cancelou
  return {
    ok,
    numero: n,
    message: ok ? `cofre da conta ${n} sincronizado` : cancelou ? `o cswap cancelou o resync da conta ${n}` : motivoDe(r),
  }
}

function espera(ms) {
  return new Promise((r) => setTimeout(r, ms))
}

function resumo(itens, { apenas = null } = {}) {
  const emUso = itens.filter((i) => i.pulada !== NAO_ATIVA)
  if (!emUso.length && apenas != null) return `só a conta em uso pode ser aquecida: entre na conta ${itens[0].rotulo} antes`
  if (!emUso.length) return 'nenhuma conta em uso para aquecer'
  const quantas = (filtro, uma, varias) => {
    const n = emUso.filter(filtro).length
    return n ? `${n} ${n > 1 ? varias : uma}` : ''
  }
  const recuo = (i) => /^falhou/.test(i.pulada || '')
  return [
    quantas((i) => i.ok && !i.pulada && !i.simulado, 'aquecida', 'aquecidas'),
    quantas((i) => i.simulado, 'seria aquecida', 'seriam aquecidas'),
    quantas((i) => i.pulada && !recuo(i), 'já quente', 'já quentes'),
    quantas(recuo, 'em recuo após falhar', 'em recuo após falhar'),
    quantas((i) => !i.ok, 'falhou', 'falharam'),
  ]
    .filter(Boolean)
    .join(' · ')
}

// Serial de proposito: o `run` do swap.js ja enfileira pra nao brigar pelos
// locks do cswap, e duas sessoes subindo juntas so atrapalhariam a leitura.
async function aquecerTodas(opts = {}, onProgress = null) {
  const cs = alvos(opts)
  const marca = leMarca()
  marca.contas = marca.contas || {}
  const passo = (e) => {
    if (typeof onProgress === 'function') {
      try {
        onProgress(e)
      } catch {}
    }
  }

  if (!cs.length) return { ok: false, message: 'nenhuma conta gerenciada encontrada', itens: [] }

  const itens = []
  for (let i = 0; i < cs.length; i++) {
    const c = cs[i]
    const base = { numero: c.number, email: c.email, alias: c.alias, rotulo: rotulo(c), antes: pctDe(c) }
    const motivo = precisa(c, marca, opts)
    if (motivo) {
      const item = { ...base, pulada: motivo, ok: true }
      itens.push(item)
      passo({ tipo: 'item', indice: i, total: cs.length, item })
      continue
    }

    passo({ tipo: 'inicio', indice: i, total: cs.length, rotulo: base.rotulo })
    if (opts.dryRun) {
      const item = { ...base, simulado: true, ok: true }
      itens.push(item)
      passo({ tipo: 'item', indice: i, total: cs.length, item })
      continue
    }

    const r = await aquece(c, opts)
    marca.falhas = marca.falhas || {}
    if (r.ok) {
      marca.contas[String(c.number)] = new Date().toISOString()
      delete marca.falhas[String(c.number)]
    } else {
      marca.falhas[String(c.number)] = { quando: new Date().toISOString(), motivo: (r.erro || '').slice(0, 160) }
    }
    const item = { ...base, ...r }
    itens.push(item)
    passo({ tipo: 'item', indice: i, total: cs.length, item })

    const pausa = Number(opts.stagger || 0)
    if (pausa > 0 && i < cs.length - 1) await espera(pausa * 1000)
  }

  if (!opts.dryRun) {
    marca.ultimo = new Date().toISOString()
    gravaMarca(marca)
  }

  // A leitura de "depois" so faz sentido com o cache renovado. O swap.refresh()
  // nao serve aqui: ele e disparo-e-esquece e tem trava de 60s, entao a tela
  // mostraria o mesmo numero de antes e pareceria que nada aconteceu.
  if (!opts.dryRun && !opts.semRefresh && itens.some((i) => !i.pulada && i.ok)) {
    const r = await swap.runJson(['list', '--json'])
    const linhas = r.ok && r.data && Array.isArray(r.data.accounts) ? r.data.accounts : []
    const depois = new Map(
      linhas.map((a) => [
        Number(a.number),
        a.usage && a.usage.fiveHour && typeof a.usage.fiveHour.pct === 'number' ? a.usage.fiveHour.pct : null,
      ]),
    )
    const reset = new Map(linhas.map((a) => [Number(a.number), (a.usage && a.usage.fiveHour && a.usage.fiveHour.clock) || null]))
    for (const it of itens) {
      if (depois.has(it.numero)) it.depois = depois.get(it.numero)
      if (reset.has(it.numero)) it.reset = reset.get(it.numero)
    }
  }

  return {
    ok: itens.every((i) => i.ok) && itens.some((i) => i.pulada !== NAO_ATIVA),
    message: resumo(itens, opts),
    itens,
    ultimo: marca.ultimo || null,
  }
}

// Quantas contas estao frias agora — o badge do menu usa isto pra avisar sem
// precisar rodar nada.
function pendentes(opts = {}) {
  const marca = leMarca()
  return alvos(opts).filter((c) => !precisa(c, marca, {})).length
}

function estado(opts = {}) {
  const marca = leMarca()
  const cs = alvos(opts)
  return {
    ultimo: marca.ultimo || null,
    total: cs.length,
    frias: cs.filter((c) => !precisa(c, marca, {})).length,
    contas: cs.map((c) => ({
      numero: c.number,
      rotulo: rotulo(c),
      pct: pctDe(c),
      fria: janelaFria(c),
      resetMs: c.five && typeof c.five.resetMs === 'number' ? c.five.resetMs : null,
      quandoIso: (marca.contas && marca.contas[String(c.number)]) || null,
      falha: falhaEmRecuo(marca, c.number),
    })),
  }
}

module.exports = { setStateDir, aquecerTodas, aquece, estado, pendentes, alvos, janelaFria, sincronizaCofre, MODELO_PADRAO, PROMPT_PADRAO }
