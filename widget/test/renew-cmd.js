const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const cp = require('node:child_process')

if (process.platform !== 'win32') {
  console.log('pulado: o claude.cmd so existe no Windows')
  process.exit(0)
}

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)
const espera = (ms) => new Promise((r) => setTimeout(r, ms))

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'renew-cmd-'))
const bin = path.join(tmp, 'pasta com espaco (x86)')
const vazia = path.join(tmp, 'vazia')
fs.mkdirSync(bin, { recursive: true })
fs.mkdirSync(vazia, { recursive: true })
const registro = path.join(bin, 'chamadas.jsonl')
const pidArq = path.join(bin, 'pid.txt')
const netoArq = path.join(bin, 'neto.txt')
fs.writeFileSync(
  path.join(bin, 'grava.js'),
  [
    "const fs = require('node:fs')",
    `fs.appendFileSync(${JSON.stringify(registro)}, JSON.stringify(process.argv.slice(2)) + '\\n')`,
    'if (process.env.CAPY_FAKE_DORME) {',
    `  fs.writeFileSync(${JSON.stringify(pidArq)}, String(process.pid))`,
    '  setTimeout(() => {}, Number(process.env.CAPY_FAKE_DORME))',
    '}',
    'if (process.env.CAPY_FAKE_NETO) {',
    "  const n = require('node:child_process').spawn(process.execPath, ['-e', 'setTimeout(() => {}, ' + Number(process.env.CAPY_FAKE_NETO) + ')'], { stdio: 'inherit', detached: true, windowsHide: true })",
    `  fs.writeFileSync(${JSON.stringify(netoArq)}, String(n.pid))`,
    '  n.unref()',
    '}',
  ].join('\n'),
)
fs.writeFileSync(
  path.join(bin, 'claude.cmd'),
  [
    '@ECHO off',
    'GOTO start',
    ':find_dp0',
    'SET dp0=%~dp0',
    'EXIT /b',
    ':start',
    'SETLOCAL',
    'CALL :find_dp0',
    `"${process.execPath}" "%dp0%\\grava.js"   %*`,
    '',
  ].join('\r\n'),
)
const sistema = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32')
process.env.PATH = `${bin};${sistema}`
delete process.env.CAPY_FAKE_DORME

const swapPath = require.resolve('../swap.js')
require.cache[swapPath] = { id: swapPath, filename: swapPath, loaded: true, exports: { readAccounts: () => ({ accounts: [] }) } }
const renew = require('../renew.js')

const chamadas = () =>
  fs.existsSync(registro)
    ? fs.readFileSync(registro, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l))
    : []
const ultima = () => chamadas().slice(-1)[0] || null
const ativa = { active: true, number: 1 }

;(async () => {
  let erroSpawn = null
  try {
    const c = cp.spawn('claude.cmd', ['-p', 'ok', '--model', 'haiku'], { windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] })
    c.on('error', () => {})
    c.kill()
  } catch (e) {
    erroSpawn = e
  }
  check(
    `reproduz o bug: spawn de .cmd sem shell da EINVAL no Node ${process.versions.node}`,
    !!erroSpawn && erroSpawn.code === 'EINVAL',
    erroSpawn ? erroSpawn.message : 'nao deu erro',
  )
  check('e o .cmd de mentira nao chegou a rodar', chamadas().length === 0)

  const r = await renew.aquece(ativa, {})
  check('o aquecimento roda o claude.cmd numa pasta com espaco e parenteses', r.ok, r.erro)
  check(
    'o claude recebe exatamente -p ok --model haiku',
    JSON.stringify(ultima()) === JSON.stringify(['-p', 'ok', '--model', 'haiku']),
    JSON.stringify(ultima()),
  )

  for (const modelo of [
    'sonnet[1m]',
    'us.anthropic.claude-haiku-4-5-20251001-v1:0',
    'claude-sonnet-4-5@20250929',
    'arn:aws:bedrock:us-east-1:123456789012:application-inference-profile/abc-123',
  ]) {
    const rm = await renew.aquece(ativa, { modelo })
    check(
      `modelo ${modelo} chega intacto`,
      rm.ok && JSON.stringify(ultima()) === JSON.stringify(['-p', 'ok', '--model', modelo]),
      rm.ok ? JSON.stringify(ultima()) : rm.erro,
    )
  }

  const alvo = path.join(tmp, 'injetado.txt')
  for (const modelo of [
    `haiku & echo x > "${alvo}"`,
    `haiku" & echo x > "${alvo}" & "`,
    `haiku | echo x > "${alvo}"`,
    'haiku%PATH%',
    'haiku^&calc',
    'haiku!x!',
    'haiku com espaco',
    'haiku\r\necho x',
  ]) {
    const antes = chamadas().length
    const rr = await renew.aquece(ativa, { modelo })
    check(
      `recusa o modelo ${JSON.stringify(modelo)} sem rodar nada`,
      !rr.ok && chamadas().length === antes && !fs.existsSync(alvo),
      rr.erro,
    )
  }

  process.env.PATH = `${vazia};${sistema}`
  const sem = await renew.aquece(ativa, {})
  check('sem claude no PATH o motivo e claro', !sem.ok && /nao encontrado/.test(sem.erro || ''), sem.erro)
  const estranha = path.join(tmp, 'pasta%PATH%')
  fs.mkdirSync(estranha)
  fs.copyFileSync(path.join(bin, 'claude.cmd'), path.join(estranha, 'claude.cmd'))
  process.env.PATH = `${estranha};${sistema}`
  const antesEstranha = chamadas().length
  const pc = await renew.aquece(ativa, {})
  check(
    'claude.cmd num caminho com % e recusado em vez de ir pro cmd.exe',
    !pc.ok && /caminho do claude\.cmd/.test(pc.erro || '') && chamadas().length === antesEstranha,
    pc.erro,
  )
  process.env.PATH = `${bin};${sistema}`

  process.env.CAPY_FAKE_NETO = '8000'
  const t0 = Date.now()
  const comNeto = await renew.aquece(ativa, { timeout: 4000 })
  const levou = Date.now() - t0
  delete process.env.CAPY_FAKE_NETO
  check(
    'claude que saiu com 0 e deixou um neto segurando a saida conta como ok, sem esperar o tempo esgotar',
    comNeto.ok && levou < 4000,
    `${comNeto.ok ? 'ok' : comNeto.erro} em ${levou} ms`,
  )
  const neto = fs.existsSync(netoArq) ? Number(fs.readFileSync(netoArq, 'utf8')) : 0
  if (neto) {
    try {
      process.kill(neto)
    } catch {}
  }

  process.env.CAPY_FAKE_DORME = '60000'
  const lento = await renew.aquece(ativa, { timeout: 2500 })
  delete process.env.CAPY_FAKE_DORME
  check('tempo esgotado e reportado', !lento.ok && /tempo esgotado/.test(lento.erro || ''), lento.erro)
  const pid = fs.existsSync(pidArq) ? Number(fs.readFileSync(pidArq, 'utf8')) : 0
  const vivo = (p) => {
    try {
      process.kill(p, 0)
      return true
    } catch {
      return false
    }
  }
  let morto = false
  for (let i = 0; i < 50 && pid && !morto; i++) {
    if (!vivo(pid)) morto = true
    else await espera(100)
  }
  check('no tempo esgotado o claude por baixo do cmd.exe morre junto', !!pid && morto, pid ? `pid ${pid}` : 'nao subiu')
  if (pid && !morto) {
    try {
      process.kill(pid)
    } catch {}
  }

  await espera(200)
  try {
    fs.rmSync(tmp, { recursive: true, force: true })
  } catch {}

  console.log(results.join('\n'))
  const falhas = results.filter((x) => x.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
