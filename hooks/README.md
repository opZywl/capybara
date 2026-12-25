# hooks/

Git hooks do repo capybara. Ativados via:

```
git config core.hooksPath hooks
```

(setup.ps1 / setup.sh fazem isso automaticamente).

## pre-commit

Bloqueia commit de memoria (`backups/`, `memory/*.md`, `*.jsonl`): o lugar dela e o repo `capybara-memory`.

Bloqueia tambem se detectar secrets em arquivos staged:

- SSH private keys
- OpenAI/Anthropic API keys
- GitHub/Slack tokens
- AWS keys
- URLs com credenciais embutidas (`mongodb://user:pass@...`)
- Chave em formato UUID em `?token=` ou em `ConvertTo-SecureString`

Bypass (use por sua conta): `git commit --no-verify`

## pre-push

Recusa o push que levaria memoria pra este repo. Pega o que o `pre-commit` nao ve: commit que chegou por rebase, ou feito antes de separar os repos.
