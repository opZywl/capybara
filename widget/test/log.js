// Ordem da atividade em tempo real.
//
// O daemon so escreve a hora, sem data, e o arquivo atravessa a virada do dia
// (o computador desliga e liga). Carimbar tudo com hoje fazia as linhas da noite
// anterior irem pro fim da lista e esconderem as de agora — que e exatamente o
// que aparecia no painel.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'capy-log-'))
const root = path.join(tmp, 'claude-swap')
fs.mkdirSync(root, { recursive: true })
process.env.XDG_DATA_HOME = tmp

const swap = require('../swap')
swap.setStateDir(tmp)

const results = []
const check = (nome, ok, extra) => results.push(`${ok ? 'PASS  ' : 'FALHOU'}  ${nome}${extra ? ` :: ${extra}` : ''}`)

const doisDigitos = (n) => String(n).padStart(2, '0')
function iso(d) {
  return `${d.getFullYear()}-${doisDigitos(d.getMonth() + 1)}-${doisDigitos(d.getDate())}`
}

// auto.log: ontem a noite e hoje de manha, no mesmo arquivo e sem data nenhuma
const autoLog = path.join(tmp, 'auto.log')
fs.writeFileSync(
  autoLog,
  [
    '22:10:04  Account-1 (a@exemplo.com): 60% used (switch at 85%)',
    '22:11:07  no switch: already-consuming-soonest',
    '22:11:09  Account-2 (b@exemplo.com): 50% used',
    '10:13:20  projetos: scan',
    '10:18:44  projetos: scan',
    '10:33:35  no switch: already-consuming-soonest',
    '',
  ].join('\n'),
)
// o arquivo foi mexido hoje: e daqui que a reconstrucao das datas comeca
const hoje = new Date()
fs.utimesSync(autoLog, hoje, hoje)

// claude-swap.log: esse ja traz data completa
fs.writeFileSync(
  path.join(root, 'claude-swap.log'),
  `${iso(hoje)} 10:08:50,935 - INFO - Switched from account 2 to 1\n`,
)

const { linhas } = swap.readLog()
const texto = linhas.map((l) => `${l.dia ? `${l.dia} ` : ''}${l.hora} ${l.texto}`)

check('le as duas fontes juntas', linhas.length === 7, `${linhas.length} linhas`)
check(
  'a linha mais recente e a de agora, nao a de ontem a noite',
  linhas[linhas.length - 1].hora === '10:33',
  texto[texto.length - 1],
)
check(
  'as da noite anterior ficam no comeco',
  linhas[0].hora === '22:10' && linhas[1].hora === '22:11',
  texto.slice(0, 2).join(' | '),
)
check(
  'a virada do dia foi reconstruida',
  linhas[0].ordem.slice(0, 10) < linhas[linhas.length - 1].ordem.slice(0, 10),
  `${linhas[0].ordem} -> ${linhas[linhas.length - 1].ordem}`,
)
check(
  'linha de ontem mostra o dia, pra nao se passar por agora',
  !!linhas[0].dia && /^\d{2}\/\d{2}$/.test(linhas[0].dia),
  linhas[0].dia,
)
check('linha de hoje nao repete o dia', linhas[linhas.length - 1].dia == null)
check(
  'a linha com data propria entra na ordem certa',
  texto.findIndex((t) => /Switched/.test(t)) === 3,
  texto.join(' | ').slice(0, 160),
)
check('nada foi escrito dentro do cswap', fs.readdirSync(root).sort().join(',') === 'claude-swap.log')

// o mesmo arquivo lido de novo tem que dar o mesmo resultado
const dnv = swap.readLog()
check(
  'ler de novo da o mesmo (nada depende de quando rodou)',
  JSON.stringify(dnv.linhas) === JSON.stringify(linhas),
)

// atividade e o que acontece nesta sessao: o que ficou de antes some da tela
const abertoEm = new Date(hoje)
abertoEm.setHours(10, 15, 0, 0)
const daSessao = swap.readLog(80, abertoEm.getTime()).linhas
check(
  'abrindo o widget, so a atividade desta sessao aparece',
  daSessao.length === 2 && daSessao.every((l) => l.hora >= '10:15'),
  daSessao.map((l) => l.hora).join(','),
)
check('nada de ontem sobra na lista', daSessao.every((l) => !l.dia))

// o que o widget faz entra na mesma linha do tempo, nao grudado no fim
const meus = [
  { hora: '11:08', ordem: `${iso(hoje)} 11:08`, nivel: 'INFO', texto: 'troca automática no ar', daqui: true },
  { hora: '11:18', ordem: `${iso(hoje)} 11:18`, nivel: 'INFO', texto: 'projetos: scan', daqui: true },
]
const juntos = swap.misturaLog(daSessao, meus)
const horas = juntos.map((l) => l.hora)
check(
  'atividade do widget entra na ordem do relogio, nao no fim',
  horas.join(',') === [...horas].sort().join(','),
  horas.join(' '),
)
check(
  'a linha mais recente continua sendo a ultima',
  juntos[juntos.length - 1].hora === '11:18' && juntos[juntos.length - 1].daqui === true,
)
const empate = swap.misturaLog(
  [{ hora: '11:20', ordem: `${iso(hoje)} 11:20`, texto: 'do gerenciador' }],
  [{ hora: '11:20', ordem: `${iso(hoje)} 11:20`, texto: 'meu', daqui: true }],
)
check(
  'empate no mesmo minuto mantem a ordem de chegada',
  empate.map((l) => l.texto).join(',') === 'do gerenciador,meu',
)

// e o arquivo proprio da atividade pode ser zerado de verdade
check('da pra zerar a atividade quando ninguem esta escrevendo', swap.limpaAutoLog() === true)
check('zerado, so resta o log do proprio cswap', swap.readLog().linhas.length === 1)

fs.rmSync(tmp, { recursive: true, force: true })
console.log(results.join('\n'))
const falhas = results.filter((r) => r.startsWith('FALHOU')).length
console.log(`\n${results.length - falhas}/${results.length} passaram`)
process.exit(falhas ? 1 : 0)
