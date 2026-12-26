<div align="center">
  <img src="assets/capybara.png" alt="capybara" width="100" />
</div>

# SETUP - Bootstrap + sync + guardrails

O Capybara sao dois repositorios:

- **`capybara`** (este): o widget, as skills, agents, commands e todos os comandos abaixo.
- **`capybara-memory`** (privado, na pasta ao lado): o **backup vivo** das memorias,
  chats e settings do Claude Code de **TODOS** os projetos que voce abrir, em qualquer pasta.

O backup se liga por PC, com `memoria.cmd ligar`. Num PC desligado nenhuma memoria sai
nem eh restaurada, e o resto funciona igual.

## Comandos

| Comando | O que faz | Quando rodar |
|---------|-----------|--------------|
| `capybara.cmd` | Abre o widget (`--build` gera o `.exe` antes) | uso diario |
| `bootstrap.cmd` | All-in-one: setup + install-hook + sync + status | depois de clonar (recomendado) |
| `setup.cmd` | Skills, agents e commands globais + sources.json + pre-commit hook. Com as memorias ligadas, restaura tudo e guarda antes, em `~/.claude/capybara-antes/`, o que este PC tinha de diferente | passo individual do bootstrap |
| `memoria.cmd` | Mostra se este PC envia memorias, e pra onde | conferir |
| `memoria.cmd ligar [endereco]` | Libera o envio, instala o hook SessionEnd e ja manda o que mudou neste PC. Sem o `capybara-memory` aqui, baixa do endereco e restaura as memorias antes | PC em que voce quer o backup |
| `memoria.cmd desligar` | Tira o hook e trava `sync`, `snapshot` e o `git push` do `capybara-memory` | PC que nao deve enviar memoria |
| `doctor.cmd` | Diagnostico ponta a ponta: repo, plugins, hooks, skills, docs | antes de commit/push |
| `doctor.cmd --strict` | Igual ao doctor normal, mas avisos viram falha | release/check final |
| `skills.cmd status` | Mostra biblioteca Capybara, instalacao e hook SessionStart | conferir skills |
| `skills.cmd install` | Instala `skills/capybara-*` em `~/.claude/skills` + SessionStart | ativar fluxo Capybara |
| `skills.cmd snapshots` | Lista snapshots criados antes de installs/rollback | auditoria/recuperacao |
| `skills.cmd rollback` | Restaura o ultimo snapshot de skills/settings | desfazer instalacao ruim |
| `skills.cmd verify` | Valida manifests, vendor e skills ativas | antes de commit/push |
| `skills.cmd sync-upstream` | Atualiza `vendor/superpowers` e regenera skills Capybara | quando quiser puxar melhorias |
| `sync.cmd` | source -> `capybara-memory` + commit + push | sempre que houver memoria nova |
| `sync.cmd --background` | Silencioso (pra hook) | usado pelo install-hook |
| `sync.cmd --dry-run` | Mostra o que faria sem mudar nada | debug |
| `sync.cmd --no-pull` | Pula o `git pull --rebase` que ele faz antes | sem rede |
| `sync.cmd --no-chats` | Nao copia as conversas `.jsonl` | sync rapido |
| `sync.cmd --check-only` | exit 1 se ha drift, 0 se sincronizado | CI/script |
| `status.cmd` | Dashboard: o que falta enviar, o que chegou de outro PC, git, hook, logs, scan_roots | quando quiser ver o estado |
| `add-project.cmd <path>` | Adiciona projeto fora de scan_roots | projeto em local diferente |
| `add-project.cmd <path> --nome <copia>` | Liga o projeto a uma copia que ja existe | pasta mudou de lugar, ou tem outro nome no outro PC |
| `add-project.cmd <path> --root` | Adiciona scan_root (varre filhos) | nova pasta de projetos |
| `restore.cmd --list` | Lista projetos no backup | descobrir o que pode restaurar |
| `restore.cmd <projeto>` | Restaura memoria/skills de 1 projeto | recuperar memoria perdida |
| `restore.cmd --all` | Restaura todos | maquina nova sem `setup` |
| `memory-diff.cmd <proj>` | Lista memorias do projeto | inspecao |
| `memory-diff.cmd <proj> <mem>` | Diff de conteudo entre source e backup | inspecao detalhada |
| `install-hook.cmd` | Instala SessionEnd hook (auto-sync). O `memoria.cmd ligar` ja faz | uma vez, opt-in |
| `uninstall-hook.cmd` | Remove o hook | quando quiser desativar |
| `snapshot.cmd` | Cria tag `snapshot-YYYY-WW` (ISO week) no `capybara-memory` + push | toda segunda (manual ou via /schedule) |
| `health.cmd` | Relatorio de memorias antigas/invalidas/duplicadas | revisao periodica |
| `health.cmd --days 60` | Custom cutoff | inspecao mais agressiva |
| `tests\run-all.cmd` | Roda a test suite | apos editar qualquer script |
| `help.cmd` | Lista TODOS os comandos do capybara com one-liner | quando esquecer o que tem |
| `search-memory.cmd "<termo>"` | Busca full-text nas memorias (source) | "onde foi que falei sobre X?" |
| `search-memory.cmd --backup "<termo>"` | Busca no `capybara-memory` | inspecao historica |
| `search-memory.cmd --regex "<padrao>"` | Interpreta como regex | busca avancada |
| `update.cmd` | Baixa a versao nova, envia o que mudou aqui (`sync`), traz o que veio do outro PC (`setup`) e mostra o `status` | apos outra maquina enviar |
| `update.cmd --so-baixar` | So baixa a versao nova. Eh o que o `capybara.cmd` usa | sem mexer em memoria nem skill |
| `update.cmd --no-setup` | Baixa e envia, sem trazer nem reinstalar | mais rapido |
| `update.cmd --force-clean` | Joga fora o que voce mudou na pasta antes de baixar | use com cautela |
| `discover.cmd` | Lista todos projetos do PC com classificacao (BK/LM/NS/NM) | quando quiser visao geral |
| `discover.cmd --deep` | Escaneia drives configurados em `discovery.scan_paths` | descobrir candidatos sem memoria |
| `discover.cmd --ultra-deep` | Scan sem limite de profundidade (pesado) | uso pontual |
| `add-project.cmd <path> --watch` | Adiciona em scan_roots + discovery.scan_paths | path novo a monitorar |
| `add-project.cmd <path> --no-sync` | So adiciona, nao roda sync depois | quando vai adicionar varios |

Quase todos tem versao `.sh` pra Linux/Mac/Git Bash. Eles pedem o bash 4.4 ou mais novo, e o do macOS eh o 3.2: `brew install bash`.

## Fluxo recomendado pra maquina nova

```cmd
git clone https://github.com/opZywl/capybara
cd capybara
.\memoria.cmd ligar
.\bootstrap.cmd
```

Na primeira vez, passe o endereco do seu repositorio privado: `memoria.cmd ligar https://github.com/SEU-USUARIO/capybara-memory.git`. O passo a passo esta em [Backup das memorias](README.pt-BR.md#backup-das-memórias). **Pule essa linha** se este PC nao deve receber nem enviar memorias. O `bootstrap.cmd` faz o resto: skills, agents, commands, restore, sync inicial e status.

No PowerShell, o primeiro comando local precisa do prefixo `.\`. Depois do bootstrap, o Capybara instala descoberta global segura, entao `skills.cmd`, `doctor.cmd`, `sync.cmd` e os outros launchers funcionam sem `.\` em qualquer pasta.

Com as memorias ligadas voce nao toca em mais nada: toda memoria nova que Claude criar em qualquer projeto vira backup + push automatico.

## sources.json (per-machine config)

Cada maquina tem seu proprio `sources.json` (gitignored). Estrutura:

```json
{
  "scan_roots": [
    "C:\\projetos",
    "D:\\dev\\side-projects"
  ],
  "extra_projects": {
    "experimento-x": "E:\\Lab\\experimento-x"
  },
  "memory_repo": "D:\\backup\\capybara-memory",
  "sync": true
}
```

- **`scan_roots`**: pastas onde sync procura filhos (cada filho que tenha memoria no `~/.claude/projects/` vira backup).
- **`extra_projects`**: paths absolutos especificos (usar se o projeto fica fora dos scan_roots).
- **`memory_repo`** (opcional): onde esta o clone do `capybara-memory`. Sem essa chave, eh a pasta ao lado deste repo.
- **`sync`** (opcional): `false` desliga as memorias neste PC. Prefira `memoria.cmd ligar|desligar`, que tambem cuida do hook e da trava do git. Com a trava posta o PC continua desligado mesmo se este arquivo sumir.

Comandos pra editar sem mexer no JSON:

```cmd
add-project.cmd C:\dev\side-project           :: adiciona em extra_projects
add-project.cmd D:\dev --root                 :: adiciona em scan_roots
```

Criado automaticamente por `setup.cmd`, com a pasta em que o capybara foi clonado como default.

## Cobertura do sync

| Source | Backup (no `capybara-memory`) | Quando |
|--------|--------|--------|
| `~/.claude/projects/<encoded>/memory/` | `backups/projects/<nome>/memory/` | per-projeto (qualquer Claude project) |
| (auto) | `backups/projects/<nome>/SOURCE.txt` | metadata: caminho absoluto do source |
| `~/.claude/settings.json` | `backups/global/settings.json` | global |
| `~/.claude/skills/` | `backups/global/skills/` | global (skills Capybara e outras, se existir) |
| `~/.claude/agents/` | `backups/global/agents/` | global (se existir) |
| `~/.claude/commands/` | `backups/global/commands/` | global (se existir) |
| `~/.claude/CLAUDE.md` | `backups/global/CLAUDE.md` | global (se existir) |
| `<proj>/.claude/skills/` | `backups/projects/<proj>/skills/` | **so se untracked** pelo git do projeto |
| `<proj>/.claude/agents/` | `backups/projects/<proj>/agents/` | **so se untracked** |
| `<proj>/.claude/commands/` | `backups/projects/<proj>/commands/` | **so se untracked** |

**Por que "so se untracked"?** Se o projeto ja versiona `.claude/skills/` no seu git proprio, nao faz sentido duplicar. Sync detecta via `git ls-files` e pula. So pega o que voce realmente teria perdido.

## Como funciona a descoberta de projetos

1. Sync varre `~/.claude/projects/` (qualquer pasta encoded do Claude, de qualquer disco)
2. Pra cada uma, acha a pasta de verdade, nesta ordem:
   - `extra_projects` do `sources.json`, se a pasta existe
   - `backups/projects/<nome>/SOURCE.txt` (gravado em syncs anteriores), se leva a essa mesma pasta
   - as pastas do disco, descendo pelo nome encoded a partir dos `scan_roots` e do disco
3. Memory sempre eh backupeada (mesmo sem source path - basta existir em `~/.claude/projects/`)
4. Skills/agents/commands so se source path resolvido E untracked upstream

Isso significa que **se voce abrir Claude Code em qualquer pasta nova**, o sync vai pegar a memoria automaticamente, sem voce precisar adicionar manualmente.

### Com que nome cada projeto fica na copia

- O nome da pasta: `C:\projetos\site` vira `backups/projects/site`.
- Se esse nome ja eh de outra pasta, entra na frente o nome da pasta de cima: `C:\projetos\cliente\site` vira `cliente-site`. O primeiro continua `site`.
- Em outro PC, o projeto cai na copia que tem o mesmo caminho a partir do `scan_roots` de la.
- `add-project.cmd <path> --nome <copia>` escolhe na mao. Serve pra quem mudou a pasta de lugar ou usa outro nome no outro PC. Veja os nomes com `restore.cmd --list`.

Quando o sync cria uma copia nova, ele diz `Projeto novo` e o nome dela.

## Biblioteca Capybara de skills

O repo agora tem duas camadas:

- `vendor/superpowers/`: espelho 100% preservado do upstream usado como materia-prima e auditoria.
- `skills/capybara-*`: biblioteca ativa, adaptada para Capybara/opZywl, sem trocar a identidade do projeto.

Comandos principais:

```cmd
skills.cmd list
skills.cmd install
skills.cmd snapshots
skills.cmd rollback
skills.cmd verify
skills.cmd sync-upstream --source <pasta-do-superpowers>
```

`skills.cmd install` copia as skills para `~/.claude/skills/capybara-*` e adiciona um hook `SessionStart` separado em `~/.claude/settings.json`. Esse hook injeta apenas a skill de entrada `capybara-using-capybara`; o auto-sync de memoria continua separado no `SessionEnd` instalado por `install-hook.cmd`.

Toda instalacao cria antes um snapshot em `~/.claude/capybara-skill-snapshots/<timestamp>/` com as skills gerenciadas e o `settings.json`. Se algo ficar estranho:

```cmd
skills.cmd snapshots
skills.cmd rollback
```

`rollback` tambem cria um snapshot `pre-rollback` antes de restaurar, entao sempre existe caminho de volta.

## Encoding do path (referencia)

Claude Code codifica:
- Drive letter lowercase: `C:` -> `c`
- Tudo que nao eh letra sem acento nem numero vira `-`: `:` `\` `.` `_`, espaco, acento
- Maiusculas e minusculas ficam como estao

Exemplos:
- `C:\projetos\capybara` -> `c--projetos-capybara`
- `C:\projetos\Loja Virtual` -> `c--projetos-Loja-Virtual`
- `D:\dev\my_app` -> `d--dev-my-app`

O decoder em `lib-paths.ps1`/`lib-paths.sh` reverte andando pelas pastas: em cada nivel tenta o nome mais longo primeiro, pra resolver ambiguidades (`-` original vs `_` vs espaco).

## Auto-sync (hook SessionEnd)

O `memoria.cmd ligar` ja instala. Pra instalar so ele:

```cmd
install-hook.cmd
```

Adiciona em `~/.claude/settings.json`:
```json
{
  "hooks": {
    "SessionEnd": [
      {
        "matcher": ".*",
        "hooks": [
          { "type": "command", "command": "cd \"C:/<pasta>/capybara\" && MSYS_NO_PATHCONV=1 cmd.exe /d /c \".\\sync.cmd\" --background", "timeout": 15 }
        ]
      }
    ]
  }
}
```

Toda vez que Claude Code encerrar uma sessao (em qualquer projeto), dispara `sync.cmd --background` que faz tudo silenciosamente. Voce nunca precisa lembrar.

No Windows quem chama o hook eh o Git Bash. Por isso ele entra na pasta antes e so depois chama o `sync.cmd`: assim funciona ate com `&`, `^` ou parenteses no nome da pasta. Se o seu `settings.json` tem uma forma antiga, use `install-hook.cmd` e `skills.cmd install` uma vez pra trocar. A que comeca com `cmd /c` nao roda.

Backup do `settings.json` em `settings.json.bak-<timestamp>` antes de mexer.

Pra desativar so o automatico: `uninstall-hook.cmd`. Pra parar de enviar de vez neste PC: `memoria.cmd desligar`. Desligado, o `install-hook.cmd` se recusa a instalar e o `sync.cmd` sai sem copiar nada, mesmo se um hook antigo ou o plugin chamar.

## Pre-commit hook (block de secrets)

Ativado por `setup.cmd` via `git config core.hooksPath hooks`. Roda em todo `git commit` deste repo. Bloqueia se detectar:

- Memoria no repo errado: `backups/`, `memory/*.md` ou conversa `.jsonl` (o lugar delas eh o `capybara-memory`)
- SSH private keys (`-----BEGIN ... PRIVATE KEY-----`)
- SSH public blobs (`ssh-rsa AAAA...`, `ssh-ed25519 AAAA...`)
- OpenAI keys (`sk-...`)
- Anthropic keys (`sk-ant-...`)
- GitHub tokens (`ghp_, gho_, ghs_, ghu_, ghr_, github_pat_`)
- Slack tokens (`xox[bpars]-...`)
- AWS keys (`AKIA...`)
- URLs com credenciais inline (`postgres://user:pass@...`, mongodb, mysql, redis, amqp)

Allowlist pra docs (SETUP.md, CLAUDE.md, README.md, hooks/) evita false positive em exemplos.

Bypass (use por sua conta): `git commit --no-verify`.

## Logs

- `logs/sync.log` - timestamp + resultado de cada execucao
- Gitignored (per-machine)
- Formato: `[YYYY-MM-DD HH:MM:SS] [FG|BG] <evento>`

## Onde a memoria fica

Source (autoritativo, atualizado pelo Claude Code):
```
%USERPROFILE%\.claude\projects\<encoded>\memory\
```

Backup (repo `capybara-memory`):
```
backups/projects/<nome>/memory/
backups/projects/<nome>/SOURCE.txt        (metadata: source path absoluto)
backups/projects/<nome>/skills/           (so se untracked upstream)
backups/projects/<nome>/agents/           (so se untracked upstream)
backups/projects/<nome>/commands/         (so se untracked upstream)
backups/global/settings.json
backups/global/agents/                    (se existir em ~/.claude/)
backups/global/commands/                  (se existir em ~/.claude/)
backups/global/CLAUDE.md                  (se existir em ~/.claude/)
```

## Multi-maquina

Cada PC tem o seu `sources.json`, entao da pra ligar as memorias num e deixar desligadas no outro.

O `sync` faz `git pull --rebase origin main` no `capybara-memory` antes de qualquer write, pra commitar em cima do ultimo state do remote. `--no-pull` desliga.

Cada PC anota em `~/.claude/capybara-enviados.txt` o SHA-256 do que mandou e do que recebeu. A nota decide quem eh mais novo:

- O arquivo daqui eh igual a nota e o da copia mudou: veio do outro PC. O `sync` nao mexe nele, e o `setup` (ou o `update`) traz.
- O arquivo daqui mudou desde a nota: eh daqui. O `sync` manda, e o `setup` deixa como esta.
- Os dois mudaram: o `sync` manda o daqui, e o do outro PC fica no historico do Git.
- Skill, agente ou comando que estava na nota e sumiu daqui: sai da copia.

PC novo ou formatado nao tem a nota, entao nao apaga nada. Sem ela, um arquivo daqui so conta como antigo se esse mesmo conteudo ja esteve nesse mesmo lugar no historico do `capybara-memory`.

Se o `git add`, o commit ou o push falham, o `sync` avisa na tela e grava `ERRO` no `logs/sync.log`. No widget aparece `envio parado`.

Cada maquina aparece no commit message: `sync: (memoria) [NOME-DO-PC] atualiza...`.

## Snapshots semanais

```cmd
snapshot.cmd
```

Cria tag git `snapshot-2026-W20` (ISO week atual) no `capybara-memory` e da push. Backup imutavel - util pra voltar ao state de uma semana especifica sem caçar no git log.

Pra agendar automaticamente toda segunda 9h, use `/schedule` do Claude Code:
```
/schedule weekly --on monday --at 09:00 -- snapshot.cmd
```

Ou Windows Task Scheduler: criar tarefa rodando o caminho completo do `snapshot.cmd` semanalmente.

## Memory health check

```cmd
health.cmd
```

Lista:
- Memorias com >90 dias sem update (talvez obsoletas? cutoff configurable via `--days N`)
- Sem frontmatter YAML
- Sem campo `description:`
- `type:` invalido (deve ser user/feedback/project/reference)
- Mesmo nome em mais de 1 projeto (identico = ok, conteudo diferente = alerta)
- Projetos sem `SOURCE.txt`

Util pra revisao mensal: o que ainda eh relevante? Algo precisa atualizar?

## Test suite

```cmd
tests\run-all.cmd
```

Os principais:
- `test-instalador.ps1`, `test-instalador.sh` - `capybara.cmd` e `capybara.sh` com Node, npm, Python e Electron de mentira: o que cada um confere, instala e diz
- `test-update.ps1`, `test-update.sh` - baixar a versao nova sem perder nem travar o que a pessoa mudou na pasta
- `test-sync-dois-pcs.ps1`, `test-sync-dois-pcs.sh` - PC formatado, dois PCs, commit que falhou e repositorio vazio: so some da copia o que foi apagado de proposito
- `test-dois-pcs-conteudo.ps1`, `test-dois-pcs-conteudo.sh` - cada PC envia so o que mudou nele, e recebe o que mudou no outro
- `test-dois-pcs-casos.ps1`, `test-dois-pcs-casos.sh` - anotacao que nao subiu, conversa que cresceu, pasta esvaziada, memoria em subpasta e `git add` que falha
- `test-nomes-iguais.ps1`, `test-nomes-iguais.sh` - pastas com o mesmo nome nao misturam memoria, nem no mesmo PC nem entre dois
- `test-permissions.ps1`, `test-permissions.sh` - `permissions` muda so o modo de aprovacao, e deixa em paz o arquivo que nao consegue ler
- `test-hooks.ps1`, `test-hooks.sh` - os comandos dos hooks rodam como o Claude Code chama, e a skill chega no campo certo
- `test-memoria.ps1`, `test-memoria-pc-novo.ps1`, `test-memoria-sh.sh` - desligado nao copia, nao commita, nao envia e nao restaura; religar manda o que mudou; PC novo restaura antes do primeiro envio
- `test-sync-dry-run.ps1` - `sync --dry-run` e `--check-only` nao mexem em nenhum dos dois repos
- `test-sync-lock.ps1`, `test-sync-dir.ps1`, `test-sync-conflito.ps1`, `test-sync-sh.sh` - o sync de verdade, em repositorios de mentira
- `test-sem-parar.ps1` - pasta sem Git, `settings.json` vazio e programa que escreve um aviso nao param o script no meio
- `test-renew.sh` - o `renew.sh` le a rotacao na mesma pasta que o `cswap` usa em cada sistema
- `test-sintaxe.ps1` - todo `.ps1` abre no PowerShell 5.1
- `test-encoding.ps1` - encoder/decoder + Get-FrontmatterField + Read-SourcesConfig
- `test-skills.ps1` - valida manifests, vendor e `skills/capybara-*`
- `test-doctor.ps1` - roda diagnostico ponta a ponta em modo CI

Nenhum teste toca no `capybara-memory` de verdade. A parte bash (`tests/run-all.sh`) e a PowerShell rodam no GitHub Actions a cada push/PR. La a PowerShell vai dividida em quatro; pra rodar so uma parte aqui: `tests\run-all.cmd -Parte 2/4`.

## GitHub Actions

`.github/workflows/validate.yml` roda em cada push/PR:
1. Confere que nao ha memoria neste repo
2. Valida os manifests e as skills, e roda o doctor ponta a ponta (`doctor.sh --ci`)
3. Secret scan (mesma logica do pre-commit, escaneia TODOS arquivos do repo)
4. Shellcheck nos scripts shell
5. Test suite bash
6. Test suite PowerShell, no Windows

Falha o CI se algo critico quebrar (memoria no repo, manifest invalido, secret detectado, etc.).

`.github/workflows/widget.yml` roda os testes do widget quando `widget/` muda.

`.github/workflows/pages.yml` monta e testa o site quando `site/`, `docs/assets/` ou um dos READMEs muda, e publica no GitHub Pages so a partir da `main`. Pra ver o site na sua maquina, rode `node site/monta.mjs` e `python -m http.server 4173 --directory build/site`, e abra <http://localhost:4173>.

## Troubleshooting

- **`sync` diz "memorias desligadas neste PC"**: eh a configuracao deste PC, nao um erro. `memoria.cmd ligar` volta a enviar.
- **"repositorio de memorias nao encontrado"**: o `capybara-memory` nao esta na pasta ao lado. `memoria.cmd ligar <endereco>` baixa, ou aponte `memory_repo` no `sources.json`.
- **`git push` no `capybara-memory` falha citando `envio-de-memorias-desligado-neste-pc`**: eh a trava do `memoria.cmd desligar`, de proposito.
- **`sync` diz "Push falhou"**: rede caiu ou token expirou. Commit local foi feito, roda de novo quando voltar.
- **`pre-commit` bloqueando algo que nao eh secret**: edita `hooks/pre-commit` pra refinar padroes ou usa `git commit --no-verify` pra bypass (com cautela).
- **`status` mostra drift "tracked upstream"**: normal, sync ignora porque ja esta no git do projeto upstream.
- **`restore --list` mostra "(sem SOURCE.txt)"**: sync ainda nao rodou em "modo write" - rode `sync.cmd` uma vez.
- **Projeto nao detectado pelo sync**: confere `status.cmd` (mostra scan_roots) e adiciona via `add-project.cmd <path>` se ele esta fora.
- **Maquina nova: hook nao dispara**: o `install-hook` baka caminho absoluto no `settings.json`. Se mover o repo, rode `install-hook.cmd` de novo.
