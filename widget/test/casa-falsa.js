const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

module.exports = function casaFalsa(prefixo) {
  const casa = fs.mkdtempSync(path.join(os.tmpdir(), prefixo))
  process.env.HOME = casa
  process.env.USERPROFILE = casa
  delete process.env.XDG_DATA_HOME
  delete process.env.CLAUDE_CONFIG_DIR
  if (os.homedir() !== casa) throw new Error('a casa do teste nao pegou: nada pode rodar na casa de verdade')
  const raiz =
    process.platform === 'linux' ? path.join(casa, '.local', 'share', 'claude-swap') : path.join(casa, '.claude-swap-backup')
  fs.mkdirSync(raiz, { recursive: true })
  return { casa, raiz }
}
