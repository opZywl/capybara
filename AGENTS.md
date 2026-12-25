# Capybara

A desktop widget for Claude Code usage and accounts, a library of agent skills, and the scripts that back up Claude's memories.

- Read `CLAUDE.md` for the project context and the rules for changing it.
- Memories live in a separate private repository, `capybara-memory`, cloned next to this one. Never commit memories, chats or `backups/` here.
- Sync is per machine. When `sync` answers that memories are turned off on this PC, that is the user's choice: do not turn it back on and do not push `capybara-memory` unless they ask.
- Use `skills/capybara-using-capybara/SKILL.md` as the entry point for the skills library.
- `vendor/superpowers/` keeps the original files and license of the skills. Do not edit it by hand: active skills live in `skills/`.
- Do not remove existing backup, sync, restore, hook, or memory behavior while extending the toolkit.
