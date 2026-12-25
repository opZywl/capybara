[![EN](https://img.shields.io/badge/lang-EN-blue)](CONTRIBUTING.md) [![PT-BR](https://img.shields.io/badge/lang-PT--BR-green)](docs/pt-BR/CONTRIBUTING.md)

# Contributing

Thanks for your interest in capybara! Bugs, ideas and pull requests are welcome.

## Before you start

- **Found a problem or have an idea?** Open an [issue](https://github.com/opZywl/capybara/issues/new/choose) using one of the templates.
- **Found a security flaw?** Do not open a public issue. See the [security policy](SECURITY.md).
- Issues and pull requests can be written in English or Portuguese.
- By taking part, you agree to the [code of conduct](CODE_OF_CONDUCT.md).
- Contributions are published under the project's [MIT license](LICENSE).

## Setting up the environment

You will need Windows 10 or 11, [Git](https://git-scm.com/download/win), [Node.js 22.12](https://nodejs.org) or newer and [Python 3.12](https://www.python.org/downloads/) or newer.

```powershell
git clone https://github.com/opZywl/capybara.git
cd capybara
git config core.hooksPath hooks
.\capybara.cmd
```

The third line turns on the check that blocks keys and memories before each commit. `capybara.cmd` checks your setup, installs what is missing and opens the widget. What each folder holds is in the [README](README.md#how-it-works).

## Making a change

1. Create a branch from `main`.
2. Make the change and run the checks for what you touched:

   | You changed | Run |
   |---|---|
   | The widget (`widget/`) | `npm test`, inside `widget` |
   | A script in the main folder, a hook or a skill | `.\tests\run-all.cmd` and `bash tests/run-all.sh` |
   | The account manager (`claude-swap/`) | `uv run pytest`, inside `claude-swap` |
   | The website (`site/`) | `node site/testa.mjs` |

   The tests use made-up accounts, folders and repositories. They do not touch your logins or your memories.

3. If the change shows up on the widget's screen, open it and look, in the full and in the compact window. For the website, run `node site/monta.mjs` and `python -m http.server 4173 --directory build/site`, and open <http://localhost:4173>.
4. Write commits in the format `type: (scope) description`, for example `fix: (widget) keep the window on the same monitor`.
5. Open the pull request and fill in the template. CI must pass before the merge.

## Project conventions

- Widget and script text in Brazilian Portuguese. In `.ps1` files, text in quotes uses only unaccented letters: Windows PowerShell reads the file in another encoding.
- README, website and these documents in both languages, English and Brazilian Portuguese.
- No comments in new code.
- A new dependency needs a good reason: discuss it in an issue first.
- Nothing personal: no real emails, tokens, client names or user folders. In examples and pictures, use made-up accounts.
- The license files in `widget/`, `claude-swap/` and `vendor/superpowers/` stay as they are.
