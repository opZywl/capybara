[![EN](https://img.shields.io/badge/lang-EN-blue)](SECURITY.md) [![PT-BR](https://img.shields.io/badge/lang-PT--BR-green)](docs/pt-BR/SECURITY.md)

# Security policy

## Supported versions

Only the `main` branch receives security fixes. `capybara.cmd` downloads it before opening the widget.

## Reporting a vulnerability

Do not open a public issue. Use one of these private channels:

- the **Report a vulnerability** button in the repository's [Security](https://github.com/opZywl/capybara/security/advisories/new) tab;
- or the email contato@lucas-lima.dev.

Include what happens, how to reproduce it and what the impact is. Reports are reviewed as soon as possible, and you will hear back about the fix.

Never send tokens, real account emails or anything from the logins folder.

## What is sensitive

| What | Where it is | Take care |
|---|---|---|
| The logins of your accounts | `.claude-swap-backup`, in your user folder. On Linux, `~/.local/share/claude-swap` | On Windows they are not encrypted: whoever gets into your Windows account can use them. Do not put this folder in the cloud |
| Exported accounts (`cswap export`) | The file you chose | It contains the logins. Delete it after importing |
| The memory backup | Your `capybara-memory` repository | It includes the whole `settings.json`, with any API key in it. Keep the repository private: capybara does not check that for you |
| Saved conversations | The same repository, only for the projects you choose | They go as they are, with anything you have pasted |

- **Network:** the widget and the account manager talk to Anthropic, to check usage and renew logins, and to PyPI, to check the version. Git talks to your repositories. There is no capybara server and no data collection.
- **Skills and commands** are instructions that Claude follows on your computer. Read them before installing, here or in any other project.
- **`permissions.cmd grant-all` and `bootstrap.cmd --grant-all`** turn off the approval prompts of the AI tools. They exist for personal machines. `permissions.cmd revoke` undoes it in Claude Code; for the other tools, restore the backup it made.
- **Commits:** the hook in `hooks/` blocks keys and memories, but it is a safety net, not a guarantee.

## Out of scope

- Attacks by someone who is already inside your Windows account.
- Flaws in Claude Code, Electron, Git or Python.
- Limits and rules of Anthropic's plans.
