[![EN](https://img.shields.io/badge/lang-EN-blue)](../../SECURITY.md) [![PT-BR](https://img.shields.io/badge/lang-PT--BR-green)](SECURITY.md)

# Política de segurança

## Versões com suporte

Só a branch `main` recebe correções de segurança. O `capybara.cmd` baixa a versão mais nova antes de abrir o widget.

## Como relatar uma vulnerabilidade

Não abra issue pública. Use um destes canais privados:

- o botão **Report a vulnerability** na aba [Security](https://github.com/opZywl/capybara/security/advisories/new) do repositório;
- ou o e-mail contato@lucas-lima.dev.

Inclua o que acontece, como reproduzir e qual o impacto. O relato é analisado o quanto antes, e você recebe retorno sobre a correção.

Nunca envie tokens, e-mails reais de contas nem nada da pasta dos logins.

## O que é sensível

| O quê | Onde fica | Cuidado |
|---|---|---|
| Os logins das suas contas | `.claude-swap-backup`, na sua pasta de usuário. No Linux, `~/.local/share/claude-swap` | No Windows eles não são criptografados: quem entra na sua conta do Windows consegue usar. Não coloque essa pasta em nuvem |
| Contas exportadas (`cswap export`) | O arquivo que você escolheu | Ele leva os logins. Apague depois de importar |
| O backup das memórias | O seu repositório `capybara-memory` | Leva o `settings.json` inteiro, com qualquer chave de API que esteja nele. Mantenha o repositório privado: o capybara não confere por você |
| Conversas guardadas | O mesmo repositório, só dos projetos que você escolher | Vão como estão, com tudo o que você colou nelas |

- **Rede:** o widget e o gerenciador de contas falam com a Anthropic, para ver o uso e renovar os logins, e com o PyPI, para ver a versão. O Git fala com os seus repositórios. Não há servidor do capybara nem coleta de dados.
- **Skills e comandos** são instruções que o Claude segue no seu computador. Leia antes de instalar, aqui ou em qualquer outro projeto.
- **`permissions.cmd grant-all` e `bootstrap.cmd --grant-all`** desligam os pedidos de aprovação das ferramentas de IA. Existem para máquina pessoal. `permissions.cmd revoke` desfaz no Claude Code; nas outras ferramentas, restaure a cópia que ele guardou.
- **Commits:** o hook de `hooks/` barra chaves e memórias, mas é uma rede de proteção, não uma garantia.

## Fora do escopo

- Ataques de quem já está dentro da sua conta do Windows.
- Falhas do Claude Code, do Electron, do Git ou do Python.
- Limites e regras dos planos da Anthropic.
