// Leitura barata do cswap: o que nao mudou nao vira processo.
//
// Nenhum cswap nem PowerShell de verdade roda: spawn e execFile sao dublês que
// respondem como o `cswap config list --json` e a lista de processos, e contam
// quantas vezes foram chamados.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const cp = require('node:child_process')
const { EventEmitter } = require('node:events')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-cache-'))
const raiz = path.join(tmp, 'claude-swap')
fs.mkdirSync(raiz, { recursive: true })
process.env.XDG_DATA_HOME = tmp
const AJUSTES = path.join(raiz, 'settings.json')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))

const comandos = []
const dub = { atrasoMs: 0, falha: false, somar: 0, extras: [] }
const limiarNoArquivo = () => {
  try {
    const v = JSON.parse(fs.readFileSync(AJUSTES, 'utf8')).autoswitch.threshold
    return { value: Number(v) + dub.somar, isSet: true }
  } catch {
    return { value: 90, isSet: false }
  }
}
const filhosAuto = []
cp.spawn = (_bin, args) => {
  comandos.push(args.join(' '))
  const filho = new EventEmitter()
  filho.stdout = new EventEmitter()
  filho.stderr = new EventEmitter()
  filho.stdin = { write() {}, end() {} }
  filho.kill = () => {}
  if (args[0] === 'auto') {
    Object.assign(filho, { pid: process.pid, exitCode: null, signalCode: null, unref() {} })
    filhosAuto.push(filho)
    return filho
  }
  const limiar = limiarNoArquivo()
  setTimeout(() => {
    if (dub.falha) {
      filho.stderr.emit('data', 'deu ruim')
      filho.emit('close', 1)
      return
    }
    filho.stdout.emit(
      'data',
      JSON.stringify({ schemaVersion: 1, path: AJUSTES, settings: [{ key: 'autoswitch.threshold', ...limiar }, ...dub.extras] }),
    )
    filho.emit('close', 0)
  }, dub.atrasoMs)
  return filho
}
const listagens = { feitas: 0, atrasos: [], linhas: [] }
const foraDaFila = []
cp.execFile = (bin, args, _opts, cb) => {
  if (bin !== 'powershell' && bin !== 'ps') {
    foraDaFila.push(args.join(' '))
    setTimeout(() => cb(null, '', ''), 0)
    return { kill() {} }
  }
  listagens.feitas += 1
  if (listagens.falha) {
    setTimeout(() => cb(new Error('tempo esgotado'), '', ''), 0)
    return { kill() {} }
  }
  const sep = bin === 'ps' ? ' ' : '|'
  const saida = listagens.linhas.map(([pid, cmd]) => `${pid}${sep}${cmd}`).join('\n')
  setTimeout(() => cb(null, saida, ''), listagens.atrasos.length ? listagens.atrasos.shift() : 0)
  return { kill() {} }
}
const swap = require('../swap')
swap.setStateDir(tmp)

let carimbo = Date.now()
const gravaAjustes = (threshold) => {
  fs.writeFileSync(AJUSTES, JSON.stringify({ autoswitch: { threshold } }))
  carimbo += 5000
  fs.utimesSync(AJUSTES, new Date(carimbo), new Date(carimbo))
}
const listas = () => comandos.filter((c) => c === 'config list --json').length
const limiar = (s) => s && s.values['autoswitch.threshold'] && s.values['autoswitch.threshold'].value

;(async () => {
  gravaAjustes(85)
  const a = await swap.readSettings()
  const b = await swap.readSettings()
  check('ler os ajustes duas vezes sem o arquivo mudar abre um processo so', listas() === 1 && limiar(a) === 85 && limiar(b) === 85, `${listas()} processo(s)`)

  gravaAjustes(80)
  const c = await swap.readSettings()
  check('settings.json mudou: le de novo', listas() === 2 && limiar(c) === 80, `${listas()} / ${limiar(c)}`)

  swap.esqueceAjustes()
  const d = await swap.readSettings()
  check('depois de esquecer, le de novo mesmo com o arquivo igual', listas() === 3 && limiar(d) === 80, `${listas()}`)

  gravaAjustes(70)
  dub.atrasoMs = 20
  const juntas = await Promise.all([swap.readSettings(), swap.readSettings(), swap.readSettings()])
  check('tres leituras ao mesmo tempo dividem um processo so', listas() === 4 && juntas.every((s) => limiar(s) === 70), `${listas()}`)

  const emVoo = swap.readSettings()
  check('leitura com o cache valido nao espera processo nenhum', listas() === 4 && limiar(await emVoo) === 70)

  swap.esqueceAjustes()
  const velha = swap.readSettings()
  await espera(1)
  dub.somar = 1
  swap.esqueceAjustes()
  const nova = swap.readSettings()
  const [antiga, atual] = await Promise.all([velha, nova])
  check('pedido feito depois de esquecer (ex.: upgrade) nao pega carona na leitura velha', limiar(antiga) === 70 && limiar(atual) === 71, `${limiar(antiga)} / ${limiar(atual)}`)
  const depois = await swap.readSettings()
  check('e a leitura velha nao fica guardada no lugar da nova', limiar(depois) === 71 && listas() === 6, `${limiar(depois)} / ${listas()}`)

  swap.esqueceAjustes()
  const sozinha = swap.readSettings()
  await espera(1)
  dub.somar = 2
  swap.esqueceAjustes()
  await sozinha
  const fresca = await swap.readSettings()
  check('leitura que termina depois de esquecer nao vale como atual', limiar(fresca) === 72 && listas() === 8, `${limiar(fresca)} / ${listas()}`)
  dub.atrasoMs = 0
  dub.somar = 0

  dub.falha = true
  swap.esqueceAjustes()
  const falhou = await swap.readSettings()
  dub.falha = false
  const recuperou = await swap.readSettings()
  check('falha do cswap nao fica guardada', falhou === null && limiar(recuperou) === 70 && listas() === 10, `${listas()}`)

  fs.rmSync(AJUSTES)
  const semArquivo = await swap.readSettings()
  const semArquivo2 = await swap.readSettings()
  check('sem settings.json (tudo no padrao) tambem guarda', limiar(semArquivo) === 90 && limiar(semArquivo2) === 90 && listas() === 11, `${listas()}`)
  gravaAjustes(75)
  check('settings.json criado depois: le de novo', limiar(await swap.readSettings()) === 75 && listas() === 12, `${listas()}`)

  const AUTO_JSON = path.join(tmp, 'auto.json')
  const AUTO_LOG = path.join(tmp, 'auto.log')
  const LOOP = '"C:\\Py\\Scripts\\cswap.exe" auto --threshold 85 --strategy best --interval 60'
  const MORTO = 2147483000
  const salvaAuto = (pid, intervalo = 60) =>
    fs.writeFileSync(
      AUTO_JSON,
      JSON.stringify({ pid, args: ['auto', '--threshold', '85', '--strategy', 'best', '--interval', String(intervalo)], startedAt: Date.now() }),
    )
  const saidaHa = (ms) => {
    fs.writeFileSync(AUTO_LOG, '10:00:00  Account-1: 40% used\n')
    const t = new Date(Date.now() - ms)
    fs.utimesSync(AUTO_LOG, t, t)
  }
  let n

  salvaAuto(process.pid)
  saidaHa(5000)
  listagens.linhas = []
  n = listagens.feitas
  const vivo = await swap.detectAuto(0)
  check(
    'auto do widget no ar (pid salvo vivo e saida recente) e reconhecido sem listar processos',
    vivo.running && vivo.mine && !vivo.incerto && vivo.pid === process.pid && vivo.threshold === 85 && vivo.strategy === 'best' && listagens.feitas === n,
    `${JSON.stringify(vivo)} / ${listagens.feitas - n} listagem(ns)`,
  )

  salvaAuto(MORTO)
  n = listagens.feitas
  const morto = await swap.detectAuto(0)
  check('pid salvo morto: confere pela lista de processos', !morto.running && listagens.feitas === n + 1, `${listagens.feitas - n}`)

  salvaAuto(process.pid)
  saidaHa(200000)
  listagens.linhas = [[process.pid, LOOP]]
  n = listagens.feitas
  const parado = await swap.detectAuto(0)
  check('saida parada ha mais de 2,5 ciclos: confere pela lista de processos', parado.running && listagens.feitas === n + 1, `${listagens.feitas - n}`)

  salvaAuto(process.pid, 300)
  saidaHa(400000)
  n = listagens.feitas
  await swap.detectAuto(0)
  check('ciclo mais longo gravado no auto.json estica a tolerancia', listagens.feitas === n, `${listagens.feitas - n}`)

  fs.rmSync(AUTO_JSON, { force: true })
  const subiu = swap.startAuto({ threshold: 85, strategy: 'best', interval: 60 })
  saidaHa(1000000)
  listagens.linhas = []
  n = listagens.feitas
  const doFilho = await swap.detectAuto(0)
  check(
    'subido por este widget: vale enquanto o filho estiver vivo, mesmo antes da primeira saida',
    doFilho.running && doFilho.pid === subiu.pid && listagens.feitas === n,
    `${JSON.stringify(doFilho)} / ${listagens.feitas - n}`,
  )
  saidaHa(0)
  filhosAuto[filhosAuto.length - 1].exitCode = 1
  n = listagens.feitas
  const caiu = await swap.detectAuto(0)
  check('filho que saiu: nao confia na saida recente e confere pela lista', !caiu.running && listagens.feitas === n + 1, `${listagens.feitas - n}`)

  salvaAuto(process.pid)
  saidaHa(1000)
  listagens.linhas = [[process.pid, LOOP], [4243, `python.exe ${LOOP}`]]
  const mortos = []
  const killReal = process.kill
  process.kill = (pid, sinal) => {
    if (sinal === 0) return killReal.call(process, pid, 0)
    mortos.push(pid)
    return true
  }
  n = listagens.feitas
  await swap.stopAuto()
  process.kill = killReal
  check(
    'parar lista todos os processos do loop mesmo com o auto reconhecido sem lista',
    listagens.feitas === n + 1 && mortos.includes(4243) && mortos.includes(process.pid),
    `${listagens.feitas - n} / ${mortos.join(',')}`,
  )

  swap.invalidateAuto()
  listagens.linhas = [[555, LOOP]]
  listagens.atrasos = [20]
  n = listagens.feitas
  const [x, y] = await Promise.all([swap.detectAuto(0), swap.detectAuto(0)])
  check('duas conferencias ao mesmo tempo listam os processos uma vez so', listagens.feitas === n + 1 && x.running && y.running, `${listagens.feitas - n}`)

  n = listagens.feitas
  await swap.detectAuto(60000)
  check('quem aceita resposta de ate 1 min nao lista de novo', listagens.feitas === n, `${listagens.feitas - n}`)

  swap.invalidateAuto()
  listagens.atrasos = [40, 5]
  const velho = swap.detectAuto(0)
  await espera(1)
  swap.invalidateAuto()
  listagens.linhas = []
  const novo = await swap.detectAuto(0)
  await velho
  const guardado = await swap.detectAuto(60000)
  check(
    'listagem que termina depois de invalidar nao vira o estado guardado',
    !novo.running && !guardado.running,
    `${novo.running} / ${guardado.running}`,
  )

  const consultas = () => comandos.filter((c) => c === 'list --json').length
  swap.refresh(null)
  swap.refresh(Date.now() + 60000)
  await espera(5)
  check('refresh sem conta pra consultar, ou antes da hora, nao abre processo', consultas() === 0 && foraDaFila.length === 0, `${consultas()} / ${foraDaFila.length}`)

  dub.atrasoMs = 30
  const acao = swap.run(['switch', '2'])
  swap.refresh(Date.now() - 1000)
  await espera(5)
  const durante = consultas()
  await acao
  await espera(50)
  dub.atrasoMs = 0
  check(
    'refresh entra na fila do cswap: espera o comando em andamento e nao roda por fora',
    durante === 0 && consultas() === 1 && foraDaFila.length === 0,
    `${durante} / ${consultas()} / ${foraDaFila.length}`,
  )

  swap.refresh(Date.now() - 1000)
  await espera(5)
  const agoraReal = Date.now
  Date.now = () => agoraReal() + 61000
  swap.refresh(Date.now() - 1000)
  await espera(5)
  Date.now = agoraReal
  check('refresh no maximo uma vez por minuto', consultas() === 2, `${consultas()}`)

  dub.extras = [
    { key: 'autoswitch.model', value: null, isSet: false },
    { key: 'autoswitch.includeApiKeyAccounts', value: false, isSet: false },
    { key: 'autoswitch.strategy', value: 'best', isSet: false },
    { key: 'autoswitch.unhealthyTicks', value: 5, isSet: true },
  ]
  gravaAjustes(85)
  await swap.readSettings()
  let antes = listas()
  swap.anotaAjuste('autoswitch.threshold', '80')
  swap.anotaAjuste('autoswitch.model', 'Fable')
  swap.anotaAjuste('autoswitch.includeApiKeyAccounts', 'true')
  swap.anotaAjuste('autoswitch.strategy', 'consume-first')
  const anotados = swap.ajustesConhecidos()
  const v = (s, k) => s && s.values[k] && s.values[k].value
  check(
    'ajuste gravado vale na hora, no tipo que o cswap devolve, sem abrir processo',
    listas() === antes &&
      v(anotados, 'autoswitch.threshold') === 80 &&
      anotados.values['autoswitch.threshold'].isSet === true &&
      v(anotados, 'autoswitch.model') === 'Fable' &&
      v(anotados, 'autoswitch.includeApiKeyAccounts') === true &&
      v(anotados, 'autoswitch.strategy') === 'consume-first',
    JSON.stringify(anotados && anotados.values),
  )
  swap.voltaAoPadrao('autoswitch.model')
  const voltou = swap.ajustesConhecidos()
  check(
    'voltar a um padrao que o widget ja viu tambem vale na hora',
    listas() === antes && !!voltou && v(voltou, 'autoswitch.model') === null && voltou.values['autoswitch.model'].isSet === false,
    JSON.stringify(voltou && voltou.values['autoswitch.model']),
  )
  gravaAjustes(80)
  const conferida = await swap.readSettings()
  await swap.readSettings()
  check('a leitura normal seguinte confere com o cswap uma vez so', listas() === antes + 1 && limiar(conferida) === 80, `${listas() - antes}`)

  swap.voltaAoPadrao('autoswitch.unhealthyTicks')
  check('padrao que o widget nunca viu: nao chuta, a proxima resposta le de novo', swap.ajustesConhecidos() === null)
  await swap.readSettings()
  swap.anotaAjuste('autoswitch.weeklyReserve', 'true')
  check('chave que o cswap nao listou: nao chuta', swap.ajustesConhecidos() === null)
  await swap.readSettings()

  gravaAjustes(81)
  check('ajustes guardados com o settings.json mexido por fora nao valem', swap.ajustesConhecidos() === null)
  await swap.readSettings()
  check('e voltam a valer depois de lidos', limiar(swap.ajustesConhecidos()) === 81)

  gravaAjustes(70)
  dub.atrasoMs = 20
  const emVooAntes = swap.readSettings()
  await espera(1)
  swap.anotaAjuste('autoswitch.strategy', 'consume-first')
  await emVooAntes
  dub.atrasoMs = 0
  check('leitura que ja estava em voo nao apaga o ajuste anotado', v(swap.ajustesConhecidos(), 'autoswitch.strategy') === 'consume-first')
  await swap.readSettings()

  salvaAuto(process.pid)
  saidaHa(1000)
  listagens.linhas = [[process.pid, LOOP], [4243, `python.exe ${LOOP}`]]
  const killDeVerdade = process.kill
  let recusa = null
  process.kill = (pid, sinal) => {
    if (sinal === 0) return killDeVerdade.call(process, pid, 0)
    if (pid === recusa) throw Object.assign(new Error('acesso negado'), { code: 'EPERM' })
    return true
  }
  n = listagens.feitas
  await swap.stopAuto()
  const aposParar = await swap.detectAuto(60000)
  const aposParar2 = await swap.detectAuto(5000)
  check(
    'depois de parar todos os processos o estado ja e "parado", sem listar de novo',
    listagens.feitas === n + 1 && !aposParar.running && !aposParar.incerto && !aposParar2.running,
    `${listagens.feitas - n} / ${JSON.stringify(aposParar)}`,
  )
  salvaAuto(process.pid)
  recusa = 4243
  n = listagens.feitas
  await swap.stopAuto()
  await swap.detectAuto(60000)
  process.kill = killDeVerdade
  check('se algum processo nao morreu, a conferencia seguinte lista de novo', listagens.feitas === n + 2, `${listagens.feitas - n}`)

  fs.writeFileSync(
    AUTO_JSON,
    JSON.stringify({ pid: process.ppid, args: ['auto', '--interval', '60'], startedAt: Date.now() - (os.uptime() + 600) * 1000 }),
  )
  saidaHa(1000)
  listagens.linhas = []
  n = listagens.feitas
  const antesDoBoot = await swap.detectAuto(0)
  check('auto.json de antes do boot (pid reaproveitado) nao vale: confere pela lista', !antesDoBoot.running && listagens.feitas === n + 1, `${JSON.stringify(antesDoBoot)} / ${listagens.feitas - n}`)

  salvaAuto(process.ppid)
  fs.writeFileSync(AUTO_LOG, '')
  n = listagens.feitas
  const logZerado = await swap.detectAuto(0)
  check('log zerado na abertura nao vale como auto no ar: confere pela lista', !logZerado.running && listagens.feitas === n + 1, `${JSON.stringify(logZerado)} / ${listagens.feitas - n}`)

  salvaAuto(process.pid)
  saidaHa(1000)
  swap.limpaAutoLog()
  check('zerar o log da sessao anterior tambem esquece o auto.json', !fs.existsSync(AUTO_JSON) && fs.statSync(AUTO_LOG).size === 0)

  salvaAuto(4999)
  listagens.linhas = []
  const mortos2 = []
  process.kill = (pid, sinal) => {
    if (sinal === 0) return killDeVerdade.call(process, pid, 0)
    mortos2.push(pid)
    return true
  }
  await swap.stopAuto()
  process.kill = killDeVerdade
  check('parar nao mata o pid do auto.json que a lista nao mostra como cswap auto', !mortos2.includes(4999), mortos2.join(','))

  salvaAuto(process.pid)
  saidaHa(1000)
  listagens.linhas = [[process.pid, LOOP], [4243, `python.exe ${LOOP}`]]
  process.kill = (pid, sinal) => {
    if (sinal === 0) return killDeVerdade.call(process, pid, 0)
    if (pid === 4243) throw Object.assign(new Error('nao existe'), { code: 'ESRCH' })
    return true
  }
  n = listagens.feitas
  await swap.stopAuto()
  await swap.detectAuto(60000)
  process.kill = killDeVerdade
  check('processo que ja tinha saido (ESRCH, o trampolim do uv) conta como parado', listagens.feitas === n + 1, `${listagens.feitas - n}`)

  fs.rmSync(AUTO_JSON, { force: true })
  listagens.linhas = []
  swap.invalidateAuto()
  await swap.detectAuto(0)
  salvaAuto(process.ppid)
  saidaHa(1000)
  await swap.detectAuto(0)
  saidaHa(10 * 60000)
  listagens.falha = true
  const semLista = await swap.detectAuto(0)
  listagens.falha = false
  check('listagem que falha parte do ultimo estado bom visto pelo caminho rapido', semLista.running && semLista.incerto, JSON.stringify(semLista))

  n = listagens.feitas
  const depoisDaFalha = await swap.detectAuto(60000)
  check('resposta incerta nao fica valendo: a proxima pergunta lista de novo', listagens.feitas === n + 1 && !depoisDaFalha.incerto, `${listagens.feitas - n}`)
})()
  .catch((e) => check('a suite rodou ate o fim', false, (e && e.stack) || String(e)))
  .finally(() => {
    try {
      fs.rmSync(tmp, { recursive: true, force: true })
    } catch {}
    console.log(results.join('\n'))
    const falhas = results.filter((r) => r.startsWith('FALHOU')).length
    console.log(`\n${results.length - falhas}/${results.length} passaram`)
    process.exit(falhas ? 1 : 0)
  })
