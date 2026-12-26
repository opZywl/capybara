// Cria e remove os atalhos de verdade, mas num diretorio temporario: nem a
// pasta Startup nem a area de trabalho reais sao tocadas.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-inicio-'))
process.env.APPDATA = tmp
process.env.USERPROFILE = tmp
delete process.env.OneDrive
delete process.env.OneDriveCommercial
fs.mkdirSync(path.join(tmp, 'Desktop'), { recursive: true })

const autostart = require('../autostart')

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

;(async () => {
  if (process.platform !== 'win32') {
    console.log('PASS    (fora do Windows nao ha atalho pra criar)\n\n1/1 passaram')
    process.exit(0)
  }

  const alvo = autostart.caminhoAtalho()
  check('o atalho vai pra pasta de inicializacao do usuario', alvo.includes('Startup') && alvo.startsWith(tmp), alvo)
  check('comeca sem atalho', !autostart.instalado())

  // um executavel de mentira so pra existir um alvo valido
  const falso = path.join(tmp, 'app.exe')
  fs.writeFileSync(falso, '')

  const semExe = await autostart.instalar(path.join(tmp, 'nao-existe'), false, path.join(tmp, 'sumiu.exe'))
  check('recusa quando o executavel nao existe', semExe.ok === false, semExe.erro)
  check('e nao deixa atalho pela metade', !autostart.instalado())

  const r = await autostart.instalar(tmp, true, falso)
  check('cria o atalho', r.ok, r.erro || '')
  check('o arquivo existe no disco', autostart.instalado())

  const dobrado = await autostart.instalar(tmp, true, falso)
  check('instalar de novo nao quebra', dobrado.ok && autostart.instalado())

  const rem = autostart.remover()
  check('remove o atalho', rem.ok && !autostart.instalado())
  check('remover sem ter atalho nao quebra', autostart.remover().ok)

  // area de trabalho: mesmo atalho, outra pasta
  const naMesa = autostart.caminhoAtalhoDesktop()
  check('o atalho da area de trabalho vai pro Desktop do usuario', naMesa.startsWith(path.join(tmp, 'Desktop')), naMesa)
  check('comeca sem atalho na area de trabalho', !autostart.noDesktop())

  const semIco = await autostart.instalarNoDesktop(tmp, true, falso)
  check('sem .ico proprio, o atalho cai no executavel', String(semIco.icone).endsWith('.exe'), semIco.icone)

  // o Windows guarda o icone por caminho: com .ico proprio, arte nova e caminho
  // novo, e o atalho para de mostrar o desenho velho depois de reconstruir
  fs.writeFileSync(path.join(tmp, 'capybara.ico'), '')
  const d = await autostart.instalarNoDesktop(tmp, true, falso)
  check('cria o atalho na area de trabalho', d.ok, d.erro || '')
  check('e ele prefere o .ico proprio ao executavel', d.ok && String(d.icone).endsWith('capybara.ico'), d.icone)
  check('o caminho do icone e absoluto, senao o Windows nao o acha', path.isAbsolute(String(d.icone)))

  const relativo = await autostart.instalarNoDesktop('.', true, falso)
  check(
    'mesmo com raiz relativa o icone sai absoluto',
    relativo.icone == null || path.isAbsolute(String(relativo.icone)),
    String(relativo.icone),
  )
  check('os dois atalhos convivem', autostart.noDesktop() && !autostart.instalado())
  check('remove o da area de trabalho', autostart.removerDoDesktop().ok && !autostart.noDesktop())

  // com OneDrive ligado a area de trabalho de verdade fica dentro dele
  const nuvem = path.join(tmp, 'OneDrive')
  fs.mkdirSync(path.join(nuvem, 'Desktop'), { recursive: true })
  process.env.OneDrive = nuvem
  check(
    'com OneDrive ligado o atalho vai pra area de trabalho de verdade',
    autostart.caminhoAtalhoDesktop().startsWith(path.join(nuvem, 'Desktop')),
    autostart.caminhoAtalhoDesktop(),
  )
  const mesaPt = path.join(nuvem, 'Área de Trabalho')
  fs.mkdirSync(mesaPt)
  autostart.usaMesa(mesaPt)
  const naMesaPt = await autostart.instalarNoDesktop(tmp, true, falso)
  check('OneDrive em portugues: vale a pasta que o Windows diz', naMesaPt.ok && fs.existsSync(path.join(mesaPt, 'Capybara.lnk')), JSON.stringify(naMesaPt))
  autostart.usaMesa(path.join(tmp, 'nao-existe'))
  check('pasta que nao existe nao vale', autostart.caminhoAtalhoDesktop().startsWith(path.join(nuvem, 'Desktop')), autostart.caminhoAtalhoDesktop())
  autostart.usaMesa(null)
  delete process.env.OneDrive

  fs.rmSync(tmp, { recursive: true, force: true })
  console.log(results.join('\n'))
  const falhas = results.filter((x) => x.startsWith('FALHOU')).length
  console.log(`\n${results.length - falhas}/${results.length} passaram`)
  process.exit(falhas ? 1 : 0)
})()
