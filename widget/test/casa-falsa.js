const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

module.exports = function casaFalsa(prefixo) {
  const casa = fs.mkdtempSync(path.join(os.tmpdir(), prefixo))
  const bin = path.join(casa, 'bin')
  Object.assign(process.env, {
    HOME: casa,
    USERPROFILE: casa,
    APPDATA: path.join(casa, 'AppData', 'Roaming'),
    LOCALAPPDATA: path.join(casa, 'AppData', 'Local'),
    PATH: bin,
  })
  for (const nome of ['XDG_DATA_HOME', 'CLAUDE_CONFIG_DIR', 'CSWAP_BIN']) delete process.env[nome]
  if (os.homedir() !== casa) throw new Error('a casa do teste nao pegou: nada pode rodar na casa de verdade')
  const raiz =
    process.platform === 'linux' ? path.join(casa, '.local', 'share', 'claude-swap') : path.join(casa, '.claude-swap-backup')
  fs.mkdirSync(raiz, { recursive: true })
  return { casa, raiz, bin }
}
