<div align="center">
  <img src="assets/capybara.png" alt="capybara" width="100" />
</div>

# CLAUDE.md do capybara

Widget de uso do Claude Code, biblioteca de skills, comandos de barra e os scripts que fazem backup das memórias. **As memórias não ficam aqui.**

## Dois repositórios

| Repositório | O que guarda |
|---|---|
| `capybara` (este, público) | a instalação: `widget/`, `claude-swap/`, `skills/`, `agents/`, `commands/`, hooks e os scripts `.cmd`/`.ps1`/`.sh` |
| `capybara-memory` (privado, de cada pessoa, na pasta ao lado) | as memórias por projeto, os chats e a cópia do `~/.claude` global |

- Memória, chat ou `backups/` nunca entram neste repo. O `.gitignore`, os hooks de commit e de push, o `doctor` e o CI barram.
- Os scripts acham o outro repo por `Get-MemoryRepo` (`lib-paths.ps1`) e `get_memory_repo` (`lib-paths.sh`): a pasta `../capybara-memory`, ou o caminho em `memory_repo` no `sources.json`.
- **O envio é ligado e desligado por PC** com `memoria.cmd ligar|desligar`. Desligado, nada é copiado, commitado, enviado nem restaurado, e o git recusa push no `capybara-memory`. Se o `sync` responder que está desligado, foi a pessoa que quis: não ligue de novo sem ela pedir.

## Comandos

| Comando | O que faz |
|---------|-----------|
| `capybara.cmd` | Abre o widget. `--build` gera o `.exe` antes |
| `bootstrap.cmd` | Máquina nova: setup, hook, primeiro sync e status (no PowerShell, a primeira vez é `.\bootstrap.cmd`). `--grant-all` libera as permissões das IAs, só em máquina pessoal |
| `memoria.cmd` | Mostra, liga ou desliga o envio de memórias deste PC |
| `sync.cmd` | Espelha as memórias no `capybara-memory`, commita e envia. Flags: `--dry-run`, `--no-pull`, `--no-chats`, `--check-only`, `--background` |
| `setup.cmd` | Instala skills, comandos globais e o pre-commit; com as memórias ligadas, restaura tudo |
| `update.cmd` | Baixa a versão nova, envia o que mudou neste PC, traz o que veio do outro e reinstala as skills. `--so-baixar` só baixa |
| `skills.cmd` | Instala, lista e verifica as skills. Cria snapshot antes de mexer; `rollback` desfaz |
| `doctor.cmd` | Diagnóstico ponta a ponta. `--strict` falha também em avisos |
| `status.cmd` | Painel: o que falta enviar, o que chegou de outro PC, git, hook, logs |
| `permissions.cmd` | `status`, `backup`, `grant-all`, `revoke`. `grant-all` desativa os prompts de aprovação |
| `restore.cmd`, `memory-diff.cmd`, `search-memory.cmd`, `health.cmd`, `discover.cmd`, `chats.cmd`, `snapshot.cmd` | Leitura e manutenção das memórias |
| `add-project.cmd <path>` | Registra projeto ou pasta extra no `sources.json`. `--nome` liga o projeto a uma cópia que já existe |
| `renew.cmd` | **Aquece a conta ativa**: uma chamada mínima só pra iniciar a janela de 5h. Fala com o `claude` direto. `--diagnostico` lista contas com o cofre desatualizado e como recuperar |

> **Nunca use `cswap run` para automação.** Ele roda o Claude num `CLAUDE_CONFIG_DIR` isolado; o Claude rotaciona a família de tokens lá dentro e **nada sincroniza de volta pro cofre** (documentado no próprio `claude-swap/src/claude_swap/session.py`). O `cswap switch` grava no login vivo a credencial do cofre, que virou geração consumida, e o servidor responde 401 pra sempre. A conta continua **parecendo viva** na lista (o uso é lido do perfil de sessão) e morre no instante em que você troca pra ela. Recuperação: entrar nela com `/login` no Claude Code e rodar `cswap add --slot N`. Diagnóstico: `renew.cmd --diagnostico`.

Quase todos têm versão `.sh`. Detalhes em [SETUP.md](SETUP.md).

`sources.json` é de cada máquina e fica fora do git: `scan_roots`, `extra_projects`, `chat_projects`, `memory_repo` e `sync`.

## Biblioteca de skills

- [skills/](skills/): skills `capybara-*` que disparam sozinhas. Mapa de quando cada uma entra: [docs/skills/README.md](docs/skills/README.md).
- [agent-hooks/](agent-hooks/): `session-start` injeta `capybara-using-capybara` no começo de cada sessão. Separado de [hooks/](hooks/), que é só dos git hooks.
- [.claude-plugin/](.claude-plugin/): marketplace `opzywl`: `/plugin marketplace add opZywl/capybara` e `/plugin install capybara@opzywl`. Há manifests também para Codex, Cursor, OpenCode e Gemini.
- `skills.cmd install` copia skills, agents e comandos pra `~/.claude` e sobrescreve o que estiver lá: mudança feita direto no `~/.claude` tem de voltar pra este repo antes.

## Regras pra mexer aqui

- **PT-BR** nas mensagens dos scripts e nos commits. O README é em inglês e em português: mudou um, muda o outro.
- Commits: `tipo: (escopo) descricao`, uma preocupação por commit. Stage por caminho, nunca `git add -A`.
- **Nada pessoal no repo.** Nome de cliente, e-mail, endereço interno, caminho de usuário: nada disso entra. Em exemplo e em imagem, só conta inventada.
- **Sem comentários no código novo.** Editar só as linhas pedidas, no estilo do arquivo.
- `.ps1` sem BOM roda no PowerShell 5.1 como ANSI: em texto entre aspas, só ASCII. Um travessão já deixou o `bootstrap.cmd` sem abrir; o `tests/test-sintaxe.ps1` pega isso.
- Caminho de usuário nunca fixo: `$env:USERPROFILE`, `$HOME` ou `os.homedir()`.
- Mudou script da raiz, hook ou skill: `tests\run-all.cmd` e `bash tests/run-all.sh`. Os testes de sync usam repositórios de mentira, nunca o `capybara-memory` de verdade.
- Mudou o widget: `npm test` em `widget/` e `capybara.cmd --build`. O `.exe` aberto segura a pasta `dist`.
- Mudou o site, ou um comando do README que aparece nele: `node site/testa.mjs`. A `main` publica sozinha no GitHub Pages.
- As licenças de `widget/`, `claude-swap/` e `vendor/superpowers/` ficam como estão.
