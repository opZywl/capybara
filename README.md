<div align="center">
<img src="docs/assets/banner.svg" alt="capybara: the pixel art capybara works on a laptop, puts on sunglasses when usage reaches 85% and falls asleep once the account is switched" width="100%">
<h3>How much Claude Code you have used, with a capybara keeping an eye on it.</h3>
<p>A Windows widget that shows the limits of your accounts, switches accounts by itself before you run out and updates your repositories with one click.</p>

<a href="https://opzywl.github.io/capybara/"><img src="https://img.shields.io/badge/website-online-d57658?style=flat-square&labelColor=0c0c0d" alt="Website online"></a>
<img src="https://img.shields.io/badge/Windows-10%20and%2011-d57658?style=flat-square&labelColor=0c0c0d" alt="Windows 10 and 11">
<img src="https://img.shields.io/badge/Electron-42-d57658?style=flat-square&labelColor=0c0c0d" alt="Electron 42">
<img src="https://img.shields.io/badge/Node.js-22.12%2B-d57658?style=flat-square&labelColor=0c0c0d" alt="Node.js 22.12 or newer">
<img src="https://img.shields.io/badge/Python-3.12%2B-d57658?style=flat-square&labelColor=0c0c0d" alt="Python 3.12 or newer">
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-d57658?style=flat-square&labelColor=0c0c0d" alt="MIT license"></a>

<a href="#install">Install</a> · <a href="#first-steps">First steps</a> · <a href="#troubleshooting">Help</a><br>
Website: <a href="https://opzywl.github.io/capybara/">opzywl.github.io/capybara</a><br>
Leia em <a href="README.pt-BR.md">português</a><br>
</div>

## Demo
<p align="center">
<img src="docs/assets/demo.webp" alt="The widget follows Claude Code usage, the capybara puts on its sunglasses at 85%, the account changes from zywl to lucas, three outdated repositories are updated with one click and the window goes compact" width="100%">
</p>

<p align="center"><sub>This is the widget's own screen. The accounts, projects and numbers are examples.</sub></p>

The widget and capybara's commands are in Brazilian Portuguese; the account manager answers in English. In this guide, every button comes with its translation.

## The idea
The Claude Code limit tends to show up at the worst time, in the middle of a task. capybara keeps that information in sight, in a small window: how much of the session and of the week is gone, and when it comes back. If you have more than one account, it moves to another one before the current one runs out, and your next message already goes through the new account.

And there is the capybara. It works when Claude works, puts on sunglasses when it is time to switch, opens an umbrella when you hit the limit and sleeps when you stop.

There are three independent parts. Use only the ones you want:

| Part | What it does | To start |
|---|---|---|
| [Widget](#install) | Usage, accounts, repositories and the capybara | `.\capybara.cmd` |
| [Skills and slash commands](#skills-and-slash-commands) | Teaches Claude Code to plan, find bugs, test and review | `.\bootstrap.cmd` |
| [Memory backup](#memory-backup) | Saves what Claude has learned to a private repository of yours | [See the steps](#memory-backup) |

Want just the skills or just the backup? Git is enough: do the `git clone` and the `cd capybara` from [Install](#install) and skip `.\capybara.cmd`. Node.js and Python are for the widget and the accounts.

**In this guide:** [install](#install) · [first steps](#first-steps) · [the screen](#the-screen-part-by-part) · [the capybara](#the-capybara) · [accounts](#accounts) · [repositories](#repositories) · [commands in the panel](#commands-in-the-panel) · [settings](#settings) · [skills](#skills-and-slash-commands) · [memories](#memory-backup) · [every command](#every-command) · [how it works](#how-it-works) · [security](#security-and-privacy) · [troubleshooting](#troubleshooting) · [update and remove](#update-and-remove)

## Install
You need Windows 10 or 11, [Claude Code](https://code.claude.com/docs) installed and used at least once on this PC, and three programs:

| Program | What for |
|---|---|
| [Git](https://git-scm.com/download/win) | Downloading capybara and keeping it up to date |
| [Node.js 22.12](https://nodejs.org) or newer | Opening the widget |
| [Python 3.12](https://www.python.org/downloads/) or newer | Accounts, percentages and automatic switching |

To see what is missing, open PowerShell and run `git --version`, `node --version` and `python --version`. Windows can install whatever fails or is older than in the table. Run the line for each one you are missing:

```powershell
winget install Git.Git
winget install OpenJS.NodeJS.LTS
winget install Python.Python.3.13
```

Then close PowerShell and open it again, or it will not find what you have just installed.

Now go into the folder where your projects are and run the lines below. `C:\projects` is an example: use yours. If you do not have one yet, create it with `mkdir C:\projects`.

```powershell
cd C:\projects
git clone https://github.com/opZywl/capybara.git
cd capybara
.\capybara.cmd
```

`capybara.cmd` checks the environment, downloads the dependencies, installs the account manager and opens the widget in the bottom right corner. The first time takes a few minutes. If Git or Node.js is missing, it stops and says which one. Without Python, the widget opens with the tokens only.

From then on, the widget starts with Windows and keeps a **Capybara** shortcut on the desktop. You can turn both off in the [settings](#settings).

Every command in this guide that starts with `.\` runs inside that `capybara` folder. Opened another PowerShell? Go back to it with `cd C:\projects\capybara`.

| Command | What it does |
|---|---|
| `.\capybara.cmd` | Updates capybara, installs whatever is missing and opens the widget |
| `.\capybara.cmd --build` | Builds the program at `widget\dist\win-unpacked\Capybara.exe` and opens that one |
| `.\capybara.cmd --sem-cswap` | Skips the account manager |
| `.\capybara.cmd --help` | Lists the options |

## First steps
The widget opens already showing the tokens you have spent, read from Claude Code's own logs. The percentages appear once it knows an account.

1. **Save the account you already use.** With Claude Code logged in to it, click **Adicionar conta** (add account) on the widget's home screen. Write a nickname, with no spaces or accents: it is the name shown in the list. Then click **Adicionar a conta logada agora** (add the account that is logged in now), leaving **slot** empty. The percentages appear in about a minute.

2. **Got another account?** In Claude Code, use `/login` and sign in to it. In the widget, click **⇄**, then **adicionar conta** and **Adicionar a conta logada agora**, leaving **slot** empty. Repeat for each one. Do not use `/logout` in between: it may cancel the login you have just saved.

   The new account did not show up in the list? The browser probably signed in to the previous one again. Repeat `/login`, press `c` to copy the link and open it in a private window.

3. **Choose when to switch.** Only one account? Skip this step. Automatic switching turns itself on, and **⇄** goes green. It switches at 90%. To change that, open **⇄** and **auto-switch**, pick the percentage and click **Salvar** (save).

<table>
<tr>
<td width="50%"><img src="docs/assets/add-account.webp" alt="Add account panel, with nickname, slot, the button that adds the account logged in now and the token form"></td>
<td width="50%"><img src="docs/assets/auto-switch.webp" alt="Auto-switch panel, with the switching percentage, the strategy, the weekly reserve and the buttons to check now and to simulate"></td>
</tr>
</table>

That's it. Keep using Claude Code as usual.

## The screen, part by part
<table>
<tr>
<td width="48%" valign="top"><img src="docs/assets/screen.webp" alt="The widget's home screen with seventeen numbered parts"></td>
<td valign="top">

**At the top**

1. **capybara commands:** skills, backup, search and diagnostics.
2. **Repositories.** After **Verificar** (check), the icon turns red if one of them is behind.
3. **Accounts and automatic switching.** Green while switching is on.
4. **Settings.**
5. Opens the usage page on Claude's website.
6. Makes the widget compact. The same button undoes it and brings back the panel that was open.
7. Hides it in the tray, next to the clock. If you cannot see the icon there, click the small **^** arrow.
8. Closes it. By default, it just goes to the tray.

**In the middle**

9. The account in use and its plan.
10. **The capybara.** Click to pet it; double-click to make the widget compact.
11. What Claude is doing and the tokens per minute. When it is idle, today's tokens.
12. **The 5-hour session:** how much is gone, how long until it resets and the tokens spent.
13. **The week,** across every model.
14. **Your accounts.** The green dot marks the one in use. Click a name to switch; right-click for the options. In the corner, how long ago the usage was read.

**At the bottom**

15. Tokens per model over the last 7 days and, when there is one, how much of that model's limit is gone.
16. **Activity:** the readings and the switches since the widget opened. Click to see more lines.
17. The last 30 days, compared with the busiest day. Hover to see the tokens of each one.

</td>
</tr>
</table>

The percentages are for the account in use. The token counts include every account used on this PC. From 80% on, the session or week bar turns red; in the lists, it is the number that turns red.

The widget stays on top of the other windows. Drag it by the top part to wherever you like, and it remembers the spot. `Esc` closes the open panel; on the home screen, it toggles the compact mode:

<p align="center">
<img src="docs/assets/compact.webp" alt="Four compact widgets: the capybara at its laptop, sitting in front of the sunset, on the mountain at night and under its umbrella" width="100%">
</p>

## The capybara
Every scene is a real state. One glance tells you whether it is time to stop.

<p align="center">
<img src="docs/assets/moods.svg" alt="Twelve capybara moods: working, running, idle, sleeping, party, floating, time to switch, on fire, at the limit, waiting for the reset, all used up and compact" width="100%">
</p>

It sometimes wears sunglasses while idle too, but facing you. When it is time to switch, it is seen from the side, with smoke, and the text turns yellow. With a single account, reaching 100% of the session already shows **acabou tudo** (all used up).

Its eyes follow the mouse while it is over the widget. When usage drops all at once, because the session was reset or the account changed, it celebrates with confetti.

Why a capybara? Because it is calm, persistent and never forgets. Just like this repository: it stays in its corner and works without making noise.

## Accounts
<table>
<tr>
<td width="50%"><img src="docs/assets/accounts.webp" alt="All accounts panel, with zywl on Enterprise, lucas on Max 20x, lima on Max 5x and dev on Pro, and the buttons to switch"></td>
<td width="50%"><img src="docs/assets/account-menu.webp" alt="Right-click menu of an account: use now, nickname, take out of rotation, move to slot, swap slot with, pinned folder, export this account and remove"></td>
</tr>
</table>

Click an account's name and Claude Code starts using it. No need to log out, log in or restart: your next message already goes through the new account. Your conversations, projects and settings stay the same.

The panel on the left opens in **⇄** and **contas** (accounts). Its buttons switch without you choosing: **Ir para a conta com mais folga** (go to the one with the most room), **Rotacionar para a próxima** (move to the next one) and **Próxima disponível** (next available, skipping the ones that have run out).

Right-click to see what you can do with each one:

| Option | What it does |
|---|---|
| **usar agora** (use now) | Switches to it |
| **apelido** (nickname) | Changes the name shown in the list |
| **tirar da rotação** (take out of rotation) | The account stays saved, but automatic switching does not pick it |
| **mover de slot**, **trocar de slot com** (move, swap slots) | Changes the order of the list |
| **pasta fixa** (pinned folder) | Inside the chosen folder, the `cswap run` command opens with this account. Plain `claude` does not change |
| **exportar esta conta** (export this account) | Saves the login, the Claude Code settings and the logins of the tools connected to it (MCP) to a file. The file [is as good as a password](#moving-to-another-pc) |
| **remover** (remove) | Deletes the saved login. Asks for confirmation |

The badge next to the name tells whether the account is fine:

| Badge | What it means |
|---|---|
| **vivo** (alive) | The login works |
| **em espera** (on hold) | The last reading failed, for lack of internet for example, or the server asked for a break. It comes back by itself |
| **leitura antiga**, **sem leitura** (old reading, no reading) | The usage has not been read for a while, or has never been read |
| **erro** (error) | The last reading failed. It tries again by itself |
| **token morto**, **sem credencial** (dead token, no credential) | Sign in to that account in Claude Code (`/login`) and click **Adicionar a conta logada agora** |

### Automatic switching
Every minute, capybara checks whether it is time to switch. When the current account reaches the percentage you chose, it moves to the one with the most room. If all of them run out, it waits for the first one to come back.

The options are in **⇄**, under **auto-switch** and **avançado** (advanced):

| Option | Default | What it changes |
|---|---|---|
| **Trocar de conta ao chegar em (%)** (switch at) | 90 | Applies to the session and to the week, whichever gets there first. Use 50 to 99 |
| **Estratégia** (strategy) | a com mais folga | *A com mais folga* (most room) switches only at that percentage. *A que reseta antes* (resets first) does not wait: it starts with the quota that expires soonest |
| **Reserva semanal** (weekly reserve) | on | Only for *a que reseta antes*. An account that is almost used up is kept until the current one reaches that percentage |
| **Checar agora**, **Simular** (check now, simulate) | | Checks right away and switches if needed. *Simular* only says what it would do |
| **Intervalo entre checagens** (check interval) | 60 s | How often it checks |
| **Espera mínima entre trocas** (minimum wait between switches) | 300 s | Keeps it from hopping between accounts |
| **Vantagem mínima do alvo (%)** (minimum advantage) | 10 | How much more room the other account must have. Use 0 to 50 |
| **Falhas até marcar conta como doente** (failures allowed) | 3 | After that many failed readings, it leaves the account |
| **Também trocar por limite de modelo** (also switch when a model hits its limit) | empty | Write `Opus`, `Fable` or `all` to count the model's weekly limit too |
| **Permitir contas de API key** (allow API key accounts) | off | API key accounts are billed per use. When allowed, they are the last resort |

Anthropic limits how often usage can be read. That is why the current account is read every 3 to 5 minutes, and every minute when it is close to the limit. Between readings, the number stands still.

**To turn switching off,** uncheck **Ligar a troca automática junto** (start automatic switching too) in the [settings](#settings) and click **Salvar**. Only then, in **⇄**, click **Parar auto-switch** (stop auto-switch). The other way around, the widget turns it back on within a minute. Closing the widget does not stop it: switching runs on its own.

### Warming up
The 5-hour session only starts counting at the first message. On startup, the widget sends a minimal message, using Haiku, so the session starts before you need it. Only on the account in use, and only if it has no session running. To turn it off, open **⇄** and **aquecer contas** (warm up accounts), uncheck **Aquecer sozinho ao abrir o widget** (warm up by itself when the widget opens) and click **Salvar**.

### Moving to another PC
<table>
<tr>
<td width="50%"><img src="docs/assets/backup.webp" alt="Backup panel, with the buttons to export all accounts, export the chosen one and import from a file"></td>
<td valign="top">

1. On this PC, open **⇄** and **backup**, then click **Exportar todas as contas** (export all accounts).
2. On the other one, [install capybara](#install), open the same panel and click **Importar de um arquivo** (import from a file).
3. Click the name of the account you want to use. Claude Code starts using it.

**The file is as good as a password.** It is plain text, and whoever has it can get into your accounts. Carry it on a USB stick, import it soon and delete it afterwards: the login inside may stop working within a few days.

Using both PCs at the same time? Sign in with `/login` on the second one instead. The same login in two places can knock one of them out.

</td>
</tr>
</table>

### From the terminal
The account manager also works without the widget, through the `cswap` command. If the terminal does not recognize it, write `python -m claude_swap` instead. Only the letter `y` confirms what it asks. Wherever it asks for an account, use the number, the e-mail or the nickname.

<details>
<summary><b>cswap commands</b></summary>
<br>

| Command | What it does |
|---|---|
| `cswap` | Opens a panel in the terminal |
| `cswap list` | Shows the accounts, the plans, the usage and when each limit resets |
| `cswap status` | Shows the account in use |
| `cswap add` | Saves the account that is logged in now |
| `cswap add-token` | Saves an account by token. Asks without showing it on screen. Its usage does not show up, and automatic switching does not pick it |
| `cswap switch` | Moves to the next account |
| `cswap switch lucas` | Goes straight to one account |
| `cswap switch --strategy best` | Goes to the one with the most room |
| `cswap alias 2 lucas` | Gives it a nickname |
| `cswap disable dev`, `cswap enable dev` | Takes the account out of rotation and puts it back |
| `cswap swap 1 2`, `cswap move dev 1` | Changes the order |
| `cswap threshold lima 80` | A switching limit for this account only |
| `cswap priority zywl 10` | Its priority in the `priority-consume-first` strategy. The highest number goes first |
| `cswap auto` | Automatic switching in this terminal, until you press `Ctrl+C` |
| `cswap auto --once --dry-run` | Only says what it would do now |
| `cswap run lima` | Opens Claude Code with another account in this terminal only. Experimental |
| `cswap map lima C:\projects\shop` | Inside that folder, `cswap run` always uses this account |
| `cswap unmap C:\projects\shop` | Undoes it |
| `cswap config` | Shows every setting |
| `cswap config set autoswitch.threshold 85` | Changes one of them |
| `cswap export contas.capybara`, `cswap import contas.capybara` | Takes the accounts to another PC |
| `cswap remove dev` | Deletes the saved login of an account |
| `cswap purge` | Deletes everything it has saved. Asks for confirmation |

The terminal has two more strategies, `weekly-first` and `priority-consume-first`. The widget's panel does not know these two, and its **Salvar** button gives an error: if you use one of them, change the other options from the terminal as well.

Automatic switching only reads the settings when it starts. After a `cswap config set`, go to **⇄** and click **Parar auto-switch** and then **Ativar auto-switch** (start auto-switch). The details are in [auto-switch](claude-swap/docs/auto-switch.md).

</details>

## Repositories
<table>
<tr>
<td width="50%"><img src="docs/assets/repositories.webp" alt="Repositories panel, with three projects behind and the buttons to check and to update them"></td>
<td valign="top">

The GitHub icon shows all your Git projects in one place.

1. **Verificar** (check) asks the servers and shows which ones are behind. A project whose server did not answer shows up under **sem resposta** (no answer).
2. **Atualizar atrasados** (update the ones behind) brings in whatever is missing, in all of them.

**One click on a row** updates only that project.

In the list, `↓` are commits to download, `↑` are your own commits not sent yet and `●` are files you have changed.

</td>
</tr>
</table>

Updating sends nothing and does not delete your work. Your commits go on top of the ones that arrived, and uncommitted changes are set aside and then put back. Submodules and Git LFS come along. If a file that is not in Git, such as a `.env`, has the same name as one that is arriving, it is moved to `.git/capybara-nao-rastreados/` and the panel tells you. A submodule with a commit that exists only on your machine stays as it is.

If your commits conflict with the ones that arrived, the panel tells you and the project stops halfway. In its folder, `git rebase --abort` takes it back to how it was. If you would rather solve it, fix the files, mark them with `git add` and run `git rebase --continue`. If the conflict is with something you had not committed, the update goes in anyway: fix the marks inside the file. Your version stays saved and shows up in `git stash list`.

capybara looks for the projects that sit in the same folder as it does, or one folder below. Are yours somewhere else? Add the folder:

```powershell
.\add-project.cmd C:\projects --root --no-sync
```

Run it once for each folder and click **Verificar**.

## Commands in the panel
<table>
<tr>
<td width="50%"><img src="docs/assets/commands.webp" alt="capybara panel, with sync now, projects and drift, memory, skills, search, sync folders and diagnostics and maintenance"></td>
<td valign="top">

The box icon runs capybara's commands without opening the terminal.

- **diagnóstico e manutenção** (diagnostics and maintenance): checks the installation, shows the widget's errors and Claude's permissions, and updates capybara.
- **skills:** lists, checks and installs the skills in Claude Code.
- **buscar** (search): looks for a term in every memory on this PC.
- **pastas do sync** (sync folders): the folders where your projects are.

The others are for those who turned on the [memory backup](#memory-backup):

- **Sincronizar agora** (sync now): sends what has changed.
- **projetos e drift** (projects and drift): what changed here and has not been sent yet.
- **memória** (memory): checks and restores a project's memory.

</td>
</tr>
</table>

## Settings
<table>
<tr>
<td width="50%" valign="top"><img src="docs/assets/settings.webp" alt="Settings panel, with the options for startup, tray, accounts, alerts and the percentage at which the capybara catches fire"></td>
<td valign="top">

- **Iniciar com o Windows** (start with Windows).
- **Atalho na área de trabalho** (desktop shortcut): unchecking deletes the shortcut.
- **Fechar esconde na bandeja** (closing hides it in the tray): unchecked, × really quits the widget.
- **Várias contas** (several accounts): unchecked, the widget stops reading the accounts and, once reopened, shows only the tokens. Automatic switching goes on until you [turn it off](#automatic-switching).
- **Ligar a troca automática junto** (start automatic switching too): if switching stops, the widget turns it back on.
- **Buscar o uso mais recente** (get the latest usage): reads the usage as soon as the saved reading expires.
- **Alertas** (alerts): a Windows notification when the session or the week goes past 80%, and another one past 95%. You can change both numbers. With no saved account, the figure is an estimate and may be wrong.
- **Pegar fogo em (%)** (catch fire at) is when the capybara starts burning.

Click **Salvar** (save) to apply.

</td>
</tr>
</table>

Everything is stored in `.capybara\config.json`, in your user folder, created the first time you click **Salvar**. The percentage for the sunglasses can only be changed in that file: it is `capyThreshold`, which starts at 85. After changing it, click **Salvar** again to apply.

## Skills and slash commands
Skills are instructions that Claude Code opens by itself when the subject matches. The ones here teach a way of working: agree on the idea before writing, plan in small steps, test first, find the cause before fixing and review before delivering. The slash commands call that on demand.

Choose **one** of the two ways to install. If you do both, everything shows up twice.

**As a plugin.** It touches nothing else on the computer, and you do not even need to download capybara. In Claude Code, run one at a time:

```text
/plugin marketplace add opZywl/capybara
```

```text
/plugin install capybara@opzywl
```

This way the commands get a prefix: `/cap-start` becomes `/capybara:cap-start`.

**With the installer.** It copies skills, agents and commands to `~/.claude`, adds a session start hook to your `settings.json` and makes capybara's commands work in any terminal:

```powershell
.\bootstrap.cmd
```

| In Claude Code | What happens |
|---|---|
| `/cap-start` | Starts something from scratch: talks the idea over, checks the `.gitignore`, creates a separate branch and writes the plan |
| `/cap-fix` | Looks for the cause of a bug in four phases, and only then fixes it |
| `/cap-review` | Reviews what changed and waits for your decision before touching anything |
| `/cap-finish` | Runs the tests and closes the branch: merge, open a PR, leave it or discard it |
| `/cap-gitignore` | Checks whether a dependency, a build or a secret is about to go into Git, and completes the `.gitignore` |
| `/capybara-pull` | Updates the project in the current folder, with submodules and Git LFS |
| `/capybara-list`, `/capybara-switch`... | Your [accounts](#accounts), without leaving the conversation |

<details>
<summary><b>The skills and when each one comes in</b></summary>
<br>

| Skill | Comes in when |
|---|---|
| `capybara-using-capybara` | The conversation starts: teaches how to look for the others |
| `capybara-brainstorming` | Claude is about to create something new: asks questions and writes down what was agreed |
| `capybara-writing-plans` | The idea was approved: splits it into small tasks |
| `capybara-using-git-worktrees` | The work needs a separate copy of the project |
| `capybara-executing-plans` | Claude will follow a finished plan to the end, stopping only if something gets stuck |
| `capybara-subagent-driven-development` | Claude will follow the plan with one agent per task and a review after each one |
| `capybara-dispatching-parallel-agents` | There are tasks that do not depend on each other |
| `capybara-test-driven-development` | Claude is about to write code: the test comes first |
| `capybara-systematic-debugging` | Something broke |
| `capybara-verification-before-completion` | Claude is about to say it is done: it has to prove it first |
| `capybara-requesting-code-review` | Claude finished a part and wants a review |
| `capybara-receiving-code-review` | Claude got review comments |
| `capybara-finishing-a-development-branch` | Everything is done: tests, merge or PR |
| `capybara-gitignore-hygiene` | Claude is about to create, install, build or commit |
| `capybara-writing-skills` | Claude is about to create or change a skill |

</details>

You outrank the skills: what you ask in the conversation and what is in your `CLAUDE.md` come first. That is where you set the language of the answers, the commit format and which branch to start from, and the `/cap-*` commands follow it.

Want an agent that knows your project? Copy the template in [agents/](agents/README.md) (in Portuguese), write your own rules and run `.\skills.cmd install`.

There are manifests for Cursor, Codex, OpenCode and Gemini, each with what the tool supports. OpenCode has its own [install guide](.opencode/INSTALL.md).

## Memory backup
Claude Code takes notes on what it learns about each project, and those notes exist only on your computer. capybara keeps a copy in a private repository of yours, with history, and brings it back on another PC.

Your `CLAUDE.md`, your `settings.json` and your skills, agents and commands are copied too. Conversations stay out, unless you choose the project.

> [!WARNING]
> `settings.json` goes in full, with any API key that is in it. To leave that file out, turn **Add README** on in step 1 and, before step 3, do this in the new repository: click **Add file** and **Create new file**, name it `.gitignore`, write the line `/backups/global/settings.json` and save with **Commit changes**. And make sure the repository really is private: capybara does not check that for you.

> [!NOTE]
> The first time on each PC, `ligar` also installs the [skills](#skills-and-slash-commands), just like `bootstrap.cmd`. Only want the backup? Run `.\skills.cmd uninstall` afterwards. If you use the plugin, remove one of the two.

1. On GitHub, create a **private** repository called `capybara-memory`. It can start out empty.

2. Is Git new on this PC? Tell it who you are, just once. Without that, nothing is sent:

   ```powershell
   git config --global user.name "YOUR-NAME"
   git config --global user.email YOUR-EMAIL
   ```

3. In the capybara folder, turn the backup on (`ligar`) with the address of that repository:

   ```powershell
   .\memoria.cmd ligar https://github.com/YOUR-USER/capybara-memory.git
   ```

Done. It downloads the repository to the folder next to it and sends everything for the first time. From then on, it sends what is new by itself every time you close a Claude Code session. To send right away, click **Sincronizar agora** (sync now) in the widget or run `.\sync.cmd`. The panel shows how long ago the last one was.

**Using more than one PC?** Each PC only sends what you changed on it. What changed on the other one stays in the copy, and `.\update.cmd` brings it here. If you change the same file on both, the last one to send wins. A skill, agent or command you delete on one PC leaves the copy the next time it sends, and stays on the other until you delete it there too. A memory deleted on the PC stays in the copy. Earlier versions are in the Git history.

| I need to | Command |
|---|---|
| See whether sending is on | `.\memoria.cmd` |
| See what is left to send and what came from another PC | `.\status.cmd` |
| Bring what changed on another PC, or the memory of a project I downloaded later | `.\update.cmd` |
| Find where I wrote something down | `.\search-memory.cmd "term"` |
| See the saved projects | `.\restore.cmd --list` |
| Bring back a project's memory, over the one on the PC | `.\restore.cmd online-shop` |
| Compare a memory with the saved copy | `.\memory-diff.cmd online-shop MEMORY.md` |
| Find old or duplicated memories | `.\health.cmd` |
| Stop sending from this PC | `.\memoria.cmd desligar` |

### On another PC, or after reinstalling Windows
1. Download your projects first, because a memory only goes back to a project that is already on the PC. Say where they are with `.\add-project.cmd C:\projects --root --no-sync`.
2. Repeat steps 2 and 3. `ligar` brings everything back before sending anything.

If that PC already has a memory that differs from the saved one, it stays as it is, and is then the one that goes to the copy. `CLAUDE.md`, the skills, the agents and the commands come back over what is there: a version on the PC that differs goes to `.claude\capybara-antes`, in your user folder. `settings.json` does not come back by itself.

Each project is saved under the name of its folder. Two projects whose folders have the same name stay apart: the second one gets the name of the folder above it in front, as in `client-site`. Moved or renamed a project and want to keep using the old copy? See its name with `.\restore.cmd --list` and run `.\add-project.cmd C:\new\place --nome online-shop` (`--nome` means name).

<details>
<summary><b>The sources.json file</b></summary>
<br>

It keeps the choices of this PC. It lives in the capybara folder and does not go to Git. `bootstrap.cmd`, `memoria.cmd` and `add-project.cmd` create it and fill it in; `chat_projects` and `memory_repo` are written by hand.

```json
{
  "scan_roots": ["C:\\projects"],
  "extra_projects": {},
  "chat_projects": ["online-shop"],
  "sync": true
}
```

| Key | What for |
|---|---|
| `scan_roots` | The folders where your projects are |
| `extra_projects` | Projects outside those folders, or saved under another name: `{ "online-shop": "D:\\shop" }` |
| `chat_projects` | The projects whose conversations will be copied. Starts empty |
| `memory_repo` | The folder of the memory repository, if it is not the one next to capybara's |
| `sync` | `false` turns sending off. Prefer `.\memoria.cmd desligar`, which also locks `git push` |

In the paths, use double backslashes, as in the example. A conversation goes as it is, even with a password you may have pasted into it: think before adding a project to `chat_projects`.

</details>

## Every command
Run them inside the capybara folder, with `.\` in front. After `bootstrap.cmd`, open a new terminal and they work in any folder, without the `.\`. Keep the `.cmd` at the end: without it, `help`, for example, opens the terminal's own help.

Check the option before pressing Enter: several commands ignore an option they do not know and run anyway.

<details>
<summary><b>Day to day</b></summary>
<br>

| Command | What it does |
|---|---|
| `capybara.cmd` | Updates and opens the widget |
| `status.cmd` | Shows what is left to send, Git, the hooks, the skills and the last syncs |
| `doctor.cmd` | Looks for problems in the repository and in the installation. `--strict` treats warnings as errors |
| `update.cmd` | Downloads the new version, sends the memories that changed here, brings the ones that changed on another PC and installs the skills again. What you changed in the folder stays, and whatever touches the same lines as the new version goes to `git stash`. `--so-baixar` only downloads, `--no-setup` neither brings nor installs, `--force-clean` throws away what you changed in the folder |
| `renew.cmd` | [Warms up](#warming-up) the account in use. `--dry-run` only shows what it would do, `--force` does it even if the session is already counting |
| `renew.cmd --diagnostico` | Shows which saved logins are out of date. If one shows up, sign in to it with `/login` and click **Adicionar a conta logada agora** |
| `help.cmd` | Lists the commands in the terminal |

</details>

<details>
<summary><b>Skills</b></summary>
<br>

| Command | What it does |
|---|---|
| `bootstrap.cmd` | Installs skills, agents, slash commands and the global commands |
| `skills.cmd` | Shows what is in the repository and what is installed |
| `skills.cmd list` | Lists the skills and what each one does |
| `skills.cmd install` | Installs again, after you change something in `skills/`, `commands/` or `agents/` |
| `skills.cmd verify` | Checks that the files are right |
| `skills.cmd snapshots` | Lists the copies made before each installation |
| `skills.cmd rollback` | Takes the skills and `settings.json` back to the last copy |
| `skills.cmd uninstall` | Removes what was installed |
| `permissions.cmd` | Shows what Claude can do without asking |

`permissions.cmd grant-all` turns off every permission prompt in Claude Code and other AIs. Nothing here needs it. Do not use it on a PC that holds anything important.

</details>

<details>
<summary><b>Memories and projects</b></summary>
<br>

| Command | What it does |
|---|---|
| `memoria.cmd` | Shows whether sending is on. `ligar` and `desligar` turn it on and off |
| `sync.cmd` | Sends now. `--dry-run` only shows, `--no-chats` skips the conversations, `--no-pull` does not download first |
| `setup.cmd` | Brings from the copy what is missing or newer, and installs capybara's skills. What you changed here and have not sent yet stays as it is |
| `restore.cmd <project>` | Brings back a project's memory, over the one on the PC. `--list` shows which ones exist, `--all` brings them all |
| `search-memory.cmd "term"` | Searches the memories. `--backup` searches the copy, `--regex` accepts a regular expression |
| `memory-diff.cmd <project> <memory>` | Compares a memory with the copy. With only the project, lists the ones it has |
| `health.cmd` | Points out memories that are old, duplicated or have a bad header. `--days 30` changes what counts as old |
| `chats.cmd` | Shows the conversations here and the saved ones. `backup` saves those of the projects in `chat_projects`, `restore` brings the missing ones |
| `snapshot.cmd` | Marks this week's version in the memory repository, so you can go back to it |
| `add-project.cmd <folder> --root` | Adds a folder of projects. Without `--root`, adds a single project, and `--nome <project>` says which copy is its own. `--no-sync` does not send the memories afterwards |
| `discover.cmd` | Lists the projects on the PC and which ones already have memories. `--deep` looks in more places |
| `install-hook.cmd`, `uninstall-hook.cmd` | Adds and removes the sync at the end of the session |

</details>

**Linux and macOS.** The widget is made for Windows. Elsewhere, `bash capybara.sh` installs and opens it, but without automatic startup, the shortcut or the command panel. If installing cswap fails, install pipx (`sudo apt install pipx` or `brew install pipx`) and run it again.

Almost every other command has a `.sh` version, with fewer options. On macOS they need a newer bash than the system's: `brew install bash`. The skills work there as a [plugin](#skills-and-slash-commands), because the installer needs PowerShell.

## How it works
```mermaid
flowchart LR
  A[Claude Code<br>logs on your PC] -- read by --> W[Widget<br>Electron]
  B[Anthropic<br>usage of each account] -- query --> C[Account manager<br>Python]
  C -- percentages and times --> W
  C -- changes the login --> A
  D[Your repositories<br>Git] <--> W
```

- **Tokens and activity** come from the logs Claude Code itself writes in `.claude\projects`. The widget only reads them.
- **Percentages and times** come from Anthropic, queried with each account's login. They are not an estimate.
- **Switching** saves the current login and puts the other account's in its place. If something fails halfway, it undoes it.
- **Automatic switching** is a separate process. It keeps going even with the widget closed.
- **The capybara** is pixel art drawn in SVG, with the scene picked from the usage and from what Claude is doing.

```
capybara.cmd        checks, installs and opens the widget
widget/             the app and the capybara
claude-swap/        the account manager
skills/             the Claude Code skills
commands/, agents/  the slash commands and the agents
agent-hooks/        what runs at the start and end of each session
hooks/              a check for secrets before each commit
site/               the website
tests/              tests for the commands
```

Going to change the code? The tests and the conventions are in [how to contribute](CONTRIBUTING.md).

## Security and privacy
- **What leaves the PC:** the usage and plan queries, the login renewal and the [warm-up](#warming-up) message, straight to Anthropic, and one question a day to PyPI about the account manager's version. There is no capybara server in between, and no data collection.
- **What else uses the network:** Git, when you check or update repositories, and the memory backup, if you turn it on.
- **Where the logins are:** in `.claude-swap-backup`, in your user folder (on Linux, in `~/.local/share/claude-swap`). On Windows they are not encrypted: whoever gets into your Windows account can use them. Do not put that folder in the cloud or send it to anyone.
- **A token is a password.** To add one, use **adicionar conta** (add account) in the widget or `cswap add-token` in the terminal: neither shows what you type. Do not paste it into a conversation with Claude.
- **The widget neither deletes nor sends anything from your projects.** It only downloads what is missing, when you click.

Use only accounts that are yours, and check what Anthropic's terms say about your plan.

## Troubleshooting
- **PowerShell does not recognize `capybara.cmd`:** go into the capybara folder and write `.\` in front.
- **The window opens and closes:** run `.\capybara.cmd` from PowerShell instead of double-clicking it. That way the message stays on screen.
- **`npm install` fails:** check the version with `node --version`. It must be 22.12 or newer.
- **It says "Sem conta configurada" (no account set up):** the first account still has to be saved. It is step 1 of the [first steps](#first-steps).
- **It stays on "Esperando a primeira leitura" (waiting for the first reading):** the [badge](#accounts) next to the account's name says what happened.
- **The widget says "Gerenciador de contas não encontrado nesta máquina" (account manager not found on this machine), the terminal says "No module named claude_swap" or `capybara.cmd` says "Nao achei o Python 3.12 ou mais novo" (Python 3.12 or newer not found) or that installing cswap failed:** Python is missing, was installed after capybara or is older than 3.12. Check with `python --version` and, if you need to, run `winget install Python.Python.3.13`. Then close the widget with **Sair** (quit) in the tray and run `.\capybara.cmd` in a new terminal.
- **The percentage differs from Claude's:** it is the previous reading. It updates in a few minutes.
- **The account shows up as token morto (dead token):** sign in to it in Claude Code (`/login`) and click **Adicionar a conta logada agora**. The nickname and the place in the list stay.
- **Automatic switching does not switch:** the **atividade** (activity) line says why. Usually the other accounts are close to the limit too, or were taken out of rotation.
- **Automatic switching comes back by itself:** uncheck **Ligar a troca automática junto** and click **Salvar** before clicking **Parar auto-switch**.
- **The terminal does not recognize `cswap`:** use `python -m claude_swap`. But `renew.cmd` and the `/capybara-*` account commands need the short name. To get it, paste this into PowerShell and then reopen the terminal and Claude Code:

  ```powershell
  $folder = python -c "import sysconfig; print(sysconfig.get_path('scripts', 'nt_user'))"
  [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ";$folder", 'User')
  ```

- **The repositories panel is empty:** add your projects folder with `.\add-project.cmd C:\projects --root --no-sync`.
- **The × does not close it:** it hides the widget in the tray. To quit, right-click the icon near the clock and choose **Sair**.
- **The `/` commands show up twice:** the plugin and the installer are both there. Remove one of them.
- **`memoria.cmd ligar` says "Nao deu pra baixar" (could not download):** the address is wrong, the repository does not exist yet or Git is not signed in to your GitHub account. Check that and run it again with the address, as in [step 3](#memory-backup).
- **Sending says "Commit falhou" (commit failed):** Git does not know who you are. Do [step 2](#memory-backup) and run `.\sync.cmd` again. It picks up what was left behind.
- **`doctor.cmd` complains about the memories:** if you do not want the backup, run `.\memoria.cmd desligar`. `doctor.cmd` then knows it was your choice and stops warning you.
- **I moved the folder:** open the widget with `.\capybara.cmd`, in the new folder, and redo the shortcuts: in the settings, uncheck **Iniciar com o Windows** and **Atalho na área de trabalho**, click **Salvar**, check both and save again. If you turned the backup on, take `capybara-memory` along and run `.\memoria.cmd ligar`. If you installed the skills, run `.\skills.cmd install`.

Still stuck? The box icon has **diagnóstico e manutenção**, with **Erros do widget** (widget errors) and **Diagnóstico** (diagnostics). Open an [issue](https://github.com/opZywl/capybara/issues) with what shows up there, without tokens or e-mails.

## Update and remove
**The widget:** close it with **Sair** (quit) in the tray and run `.\capybara.cmd`. It downloads the new version before opening. The desktop shortcut only opens the widget; it does not update it. If you installed it with `--build`, use `.\capybara.cmd --build`: otherwise the shortcut and Windows startup keep opening the old program. If the widget does not open after that, delete the `widget\node_modules` folder and run it again.

**The skills:** `.\capybara.cmd` already downloads the new version. After it, open **skills** in the box icon and click **Instalar skills** (install skills), or run `.\skills.cmd install`. If you do not use the widget, `.\update.cmd` downloads the new version and installs the skills again. Whatever you changed in `commands/` and `agents/` stays. With the plugin, run `/plugin marketplace update opzywl` and start another Claude Code session.

**The account manager:** in the capybara folder, with [automatic switching off](#automatic-switching):

```powershell
python -m pip install --user --upgrade .\claude-swap
```

The terminal may say that a newer version of claude-swap is available and suggest `cswap upgrade`. Ignore it: that is not the version the widget uses, and with it **Salvar** in auto-switch starts to fail. To hide the notice, run `python -m claude_swap config set updates.check false`.

**To remove everything,** in this order:

1. In the settings, uncheck **Iniciar com o Windows**, **Atalho na área de trabalho** and **Ligar a troca automática junto**. Click **Salvar**.
2. In **⇄**, click **Parar auto-switch**. Then, on the tray icon, **Sair**.
3. If you turned the memories on, run `.\memoria.cmd desligar`.
4. If you ran `bootstrap.cmd` or `memoria.cmd ligar`, run `.\skills.cmd uninstall`: both install the skills. If you used the plugin, remove it with `/plugin`.
5. Delete the saved logins and the manager, one command at a time. Both ask for confirmation. Answer `y`: with `yes`, the first one cancels. Claude Code stays logged in to the current account:

   ```powershell
   python -m claude_swap purge
   python -m pip uninstall claude-swap
   ```

6. Delete the capybara folder, `.capybara` in your user folder, and `%APPDATA%\Capybara`. If you ran either command from step 4, also take the capybara folder out of `Path`, in Windows' **Environment Variables**.
7. In `.claude`, in your user folder, safety copies of your settings are left behind: `capybara-skill-snapshots`, `capybara-antes` and `settings.json.bak-...`. If you turned the backup on, the `capybara-memory` folder and the repository on GitHub are left too. Delete whatever you do not want to keep.

## More guides
- [Auto-switch](claude-swap/docs/auto-switch.md): the strategies and the options in detail
- [What changed in the widget](widget/CHANGELOG.md) in each version, in Portuguese
- [OpenCode](.opencode/INSTALL.md): how to use the skills in it

## Contributing
Bugs, ideas and pull requests are welcome. See [how to contribute](CONTRIBUTING.md), the [code of conduct](CODE_OF_CONDUCT.md) and the [security policy](SECURITY.md).

## License
capybara is open source, under the [MIT license](LICENSE). Use it at home or at work, change it, share it and even sell it. Just keep the license notice with it. It comes with no warranty.

The widget, the account manager and the skills started from open source projects and keep the original notice, also MIT, in their own folders: [widget](widget/LICENSE), [account manager](claude-swap/LICENSE) and [skills](vendor/superpowers/LICENSE). The website's title font is [Jersey 10](https://fonts.google.com/specimen/Jersey+10), under the [SIL Open Font License](site/jersey-OFL.txt).

capybara is not an Anthropic product. Claude and Claude Code are Anthropic's trademarks.

<p align="center">
<img src="docs/assets/icon.svg" alt="The capybara's face, wearing sunglasses" width="120"><br>
<sub>Made by <a href="https://lucas-lima.xyz">Lucas Lima (Zywl)</a> · <a href="https://github.com/opZywl">@opZywl</a> · <a href="https://www.linkedin.com/in/lucsp-lima/">LinkedIn</a></sub>
</p>
