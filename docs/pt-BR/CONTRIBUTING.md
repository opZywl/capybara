[![EN](https://img.shields.io/badge/lang-EN-blue)](../../CONTRIBUTING.md) [![PT-BR](https://img.shields.io/badge/lang-PT--BR-green)](CONTRIBUTING.md)

# Como contribuir

Obrigado pelo interesse no capybara! Defeitos, ideias e pull requests são bem-vindos.

## Antes de começar

- **Encontrou um problema ou tem uma ideia?** Abra uma [issue](https://github.com/opZywl/capybara/issues/new/choose) usando um dos modelos.
- **Encontrou uma falha de segurança?** Não abra issue pública. Veja a [política de segurança](SECURITY.md).
- Issues e pull requests podem ser escritos em português ou em inglês.
- Ao participar, você concorda com o [código de conduta](CODE_OF_CONDUCT.md).
- As contribuições são publicadas sob a [licença MIT](../../LICENSE) do projeto.

## Preparando o ambiente

Você vai precisar de Windows 10 ou 11, [Git](https://git-scm.com/download/win), [Node.js 22.12](https://nodejs.org) ou mais novo e [Python 3.12](https://www.python.org/downloads/) ou mais novo.

```powershell
git clone https://github.com/opZywl/capybara.git
cd capybara
git config core.hooksPath hooks
.\capybara.cmd
```

A terceira linha liga a conferência que barra chaves e memórias antes de cada commit. O `capybara.cmd` confere o ambiente, instala o que falta e abre o widget. O que há em cada pasta está no [README](../../README.pt-BR.md#como-funciona).

## Fazendo uma mudança

1. Crie uma branch a partir da `main`.
2. Faça a mudança e rode as verificações do que você alterou:

   | Você alterou | Rode |
   |---|---|
   | O widget (`widget/`) | `npm test`, dentro de `widget` |
   | Um script da pasta principal, um hook ou uma skill | `.\tests\run-all.cmd` e `bash tests/run-all.sh` |
   | O gerenciador de contas (`claude-swap/`) | `uv run pytest`, dentro de `claude-swap` |
   | O site (`site/`) | `node site/testa.mjs` |

   Os testes usam contas, pastas e repositórios inventados. Não mexem nos seus logins nem nas suas memórias.

3. Se a mudança aparece na tela do widget, abra e olhe, na janela inteira e na compacta. No site, rode `node site/monta.mjs` e `python -m http.server 4173 --directory build/site`, e abra <http://localhost:4173>.
4. Faça commits no formato `tipo: (escopo) descrição`, por exemplo `fix: (widget) mantem a janela no mesmo monitor`.
5. Abra o pull request preenchendo o modelo. O CI precisa passar antes do merge.

## Convenções do projeto

- Textos do widget e dos scripts em português do Brasil. Nos arquivos `.ps1`, texto entre aspas vai sem acento: o PowerShell do Windows lê o arquivo em outra codificação.
- README, site e estes documentos nos dois idiomas, inglês e português do Brasil.
- Sem comentários em código novo.
- Uma dependência nova precisa de um bom motivo: converse em uma issue antes.
- Nada pessoal: nem e-mail real, nem token, nem nome de cliente, nem pasta de usuário. Em exemplo e em imagem, use contas inventadas.
- Os arquivos de licença de `widget/`, `claude-swap/` e `vendor/superpowers/` ficam como estão.
