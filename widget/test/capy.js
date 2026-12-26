// Testa o executor dos comandos do repositorio contra um repositorio de
// mentira montado numa pasta temporaria. Os scripts de verdade nunca rodam.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-cmd-'))
fs.writeFileSync(path.join(tmp, 'sync.ps1'), 'Write-Output "sincronizado $($args -join \' \')"\n')
fs.writeFileSync(path.join(tmp, 'doctor.ps1'), 'Write-Output "tudo certo"; exit 1\n')
fs.writeFileSync(path.join(tmp, 'skills.ps1'), 'Write-Output "  capybara-teste   descricao"\n')
fs.mkdirSync(path.join(tmp, 'logs'), { recursive: true })
fs.writeFileSync(path.join(tmp, 'logs', 'sync.log'), '[2026-01-01 10:00:00] [FG] push OK\n')
fs.writeFileSync(
  path.join(tmp, 'sources.json'),
  JSON.stringify({ scan_roots: ['C:\\projetos'], extra_projects: { um: 'C:\\projetos\\um' } }),
)

process.env.CAPYBARA_REPO = tmp
const capy = require('../capy')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

;(async () => {
  check('acha a raiz pelo CAPYBARA_REPO', capy.repoRoot() === fs.realpathSync(tmp) || capy.repoRoot() === tmp)
  check('reconhece que os scripts existem', capy.existe())

  const u = capy.ultimoSync()
  check('le a ultima linha do log de sync', !!u && /push OK/.test(u.linha), u && u.linha)
  const idade = Date.now() - new Date(2026, 0, 1, 10, 0, 0).getTime()
  check('a idade do sync vem da hora escrita no log, nao da data do arquivo', Math.abs(u.ageMs - idade) < 5000 && !u.parado, `${u.ageMs}`)
  const log = path.join(tmp, 'logs', 'sync.log')
  fs.appendFileSync(log, '[2026-01-02 10:00:00] [BG] nao rodou: repositorio de memorias nao encontrado\n')
  const v = capy.ultimoSync()
  check('sync que nao rodou nao conta como envio e aparece como parado', v.parado && Math.abs(v.ageMs - idade) < 5000, JSON.stringify(v))
  fs.appendFileSync(log, '[2026-01-03 10:00:00] [BG] commit OK\n[2026-01-03 10:00:02] [BG] ERRO push (commit local mantido): sem rede\n')
  check('push que falhou tambem', capy.ultimoSync().parado && Math.abs(capy.ultimoSync().ageMs - idade) < 5000)
  fs.appendFileSync(log, '[2026-01-04 10:00:00] [BG] no-op\n')
  check('sync sem novidade volta a contar', !capy.ultimoSync().parado && Math.abs(idade - capy.ultimoSync().ageMs - 3 * 24 * 3600 * 1000) < 5000)
  const r = capy.raizes()
  check('le as pastas do sources.json', r.scan.length === 1 && r.extras.length === 1, JSON.stringify(r))

  const sources = path.join(tmp, 'sources.json')
  check('sem a chave sync, o envio conta como ligado', capy.syncDesligado() === false)
  fs.writeFileSync(sources, '\uFEFF' + JSON.stringify({ scan_roots: ['C:\\projetos'], sync: false }))
  check('sync false aparece como desligado, mesmo com BOM do PowerShell', capy.syncDesligado() === true)
  check('BOM nao esconde as pastas', capy.raizes().scan.length === 1)
  for (const cru of ['{"sync": "false"}', '{"sync": 0}', '{"Sync": false}']) {
    fs.writeFileSync(sources, cru)
    check(`${cru} desliga, igual nos scripts`, capy.syncDesligado() === true)
  }
  for (const cru of ['{"sync": true}', '{"sync": null}', '{ quebrado']) {
    fs.writeFileSync(sources, cru)
    check(`${cru} nao conta como desligado`, capy.syncDesligado() === false)
  }
  const mem = path.join(tmp, 'memorias')
  fs.mkdirSync(path.join(mem, '.git'), { recursive: true })
  fs.writeFileSync(path.join(mem, '.git', 'config'), '[remote "origin"]\n\tpushurl = envio-de-memorias-desligado-neste-pc\n')
  fs.writeFileSync(sources, JSON.stringify({ memory_repo: mem }))
  check('com a trava do git posta, continua desligado mesmo sem a chave sync', capy.syncDesligado() === true)

  const ok = await capy.executar('sync', [])
  check('roda um script e devolve a saida', ok.ok && /sincronizado/.test(ok.texto), ok.texto)

  const comArg = await capy.executar('sync', ['--dry-run'])
  check('passa a opcao liberada pro script', comArg.ok && /--dry-run/.test(comArg.texto), comArg.texto)

  const avisa = await capy.executar('doctor', [])
  check('codigo de saida != 0 nao esconde a saida', !avisa.ok && /tudo certo/.test(avisa.texto), avisa.texto)

  // bloqueios: nenhum destes pode chegar a abrir um processo
  const bloqueios = [
    ['permissions grant-all', 'permissions', ['grant-all']],
    ['permissions revoke', 'permissions', ['revoke']],
    ['restore --all', 'restore', ['--all']],
    ['comando fora da lista', 'purge', []],
    ['opcao inventada', 'doctor', ['--o-que-for']],
    ['tentativa de emendar comando', 'sync', ['; rm -rf /']],
    ['argumento com quebra de linha', 'search-memory', ['a\nb']],
    ['argumento gigante', 'search-memory', ['x'.repeat(500)]],
  ]
  for (const [nome, cmd, args] of bloqueios) {
    const b = await capy.executar(cmd, args)
    check(`bloqueia ${nome}`, b.ok === false && !/sincronizado|tudo certo/.test(b.texto), b.texto)
  }

  const real = path.join(__dirname, '..', '..')
  fs.writeFileSync(path.join(tmp, 'status.ps1'), `. '${path.join(real, 'lib-paths.ps1').replace(/'/g, "''")}'\nWrite-Host "cora$([char]0xE7)$([char]0xE3)o"\n`)
  const acento = await capy.executar('status', [])
  check('acento chega inteiro no painel', acento.ok && acento.texto === 'coração', acento.texto)
  fs.copyFileSync(path.join(real, 'permissions.ps1'), path.join(tmp, 'permissions.ps1'))
  fs.appendFileSync(path.join(tmp, 'permissions.ps1'), '\nWrite-Host "cora$([char]0xE7)$([char]0xE3)o"\n')
  const casa = process.env.USERPROFILE
  process.env.USERPROFILE = tmp
  const perm = await capy.executar('permissions', ['status'])
  process.env.USERPROFILE = casa
  check('acento chega inteiro tambem no permissions', /coração$/.test(perm.texto), perm.texto.slice(-60))

  const livre = await capy.executar('skills', ['list'])
  check('skills list passa e sai no formato de lista', livre.ok && /capybara-teste/.test(livre.texto), livre.texto)
  check('a primeira linha chega com o recuo, senao a primeira skill some da lista', livre.texto === '  capybara-teste   descricao', JSON.stringify(livre.texto))

  const REPO = path.join(__dirname, '..', '..')
  const le = (...p) => fs.readFileSync(path.join(REPO, ...p), 'utf8')
  const textos = (lista) => [...lista.matchAll(/'([^']+)'/g)].map((m) => m[1])
  const naTela = [
    ...[...le('widget', 'renderer', 'index.html').matchAll(/data-cmd="([^"]+)"(?: data-args="([^"]+)")?/g)].map((m) => [m[1], m[2] ? [m[2]] : []]),
    ...[...le('widget', 'renderer', 'pet.js').matchAll(/cmd: '([^']+)', args: (\[[^\]]*\])/g)].map((m) => [m[1], textos(m[2])]),
    ...[...le('widget', 'main.js').matchAll(/capy\.executar\('([^']+)', (\[.*\])\)/g)].map((m) => [m[1], textos(m[2])]),
  ]
  const semNotas = (cmd) => le(capy.SCRIPTS[cmd]).split('\n').filter((l) => !/^\s*#/.test(l)).join('\n')
  const atende = (cmd, arg) => new RegExp(`-(?:not)?contains '${arg}'|-(?:eq|ne) '${arg}'|'${arg}'\\s*\\{|^param\\(.*= '${arg}'\\)`, 'm').test(semNotas(cmd))
  check('achou os botoes e as chamadas da tela', naTela.length >= 15, String(naTela.length))
  for (const [cmd, args] of naTela) {
    check(`a tela oferece ${[cmd, ...args].join(' ')}: o widget deixa passar`, capy.validar(cmd, args) === null, capy.validar(cmd, args) || '')
  }
  const oferecidos = [...naTela, ...Object.entries(capy.ARGS_OK).map(([cmd, args]) => [cmd, [...args]])]
  for (const par of new Set(oferecidos.flatMap(([cmd, args]) => args.map((a) => `${cmd} ${a}`)))) {
    const [cmd, arg] = par.split(' ')
    check(`${capy.SCRIPTS[cmd]} atende ${arg}`, atende(cmd, arg))
  }
  check(
    'todo comando da lista tem o script no repositorio',
    Object.values(capy.SCRIPTS).every((s) => fs.existsSync(path.join(REPO, s))),
  )

  fs.rmSync(tmp, { recursive: true, force: true })
  console.log(results.join('\n'))
  const falhas = results.filter((x) => x.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
