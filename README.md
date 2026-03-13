# Domain Expansion

A Claude Code plugin that sets up your full dev environment on a fresh Mac in a single command. Named after Jujutsu Kaisen's Domain Expansion — one invocation, total control over your territory.

## What It Does

Run `/domain-expansion` in Claude Code and it sets up everything in 4 phases:

**Phase 1 — System Tools**
Installs Homebrew, Ghostty terminal, and oh-my-zsh.

**Phase 2 — Shell Config**
Deploys your `.zshrc`, `.zprofile`, `.zshenv`, and Ghostty config. Backs up any existing configs before overwriting.

**Phase 3 — Claude Code Setup**
Configures the npx-wrapper, 3 Playwright MCP instances, Granola MCP, Claude settings (merged, not replaced), and installs standard plugins.

**Phase 4 — Verification**
Runs checks on everything and reports pass/fail.

## Prerequisites

- macOS (Apple Silicon or Intel)
- Claude Code installed
- Internet connection

## Install

```bash
claude plugin marketplace add kofifort/domain-expansion
claude plugin install domain-expansion
```

Restart Claude Code, then:

```
/domain-expansion
```

## Post-Setup Checklist

After the script completes:

1. **Connect OAuth MCPs** — Gmail, Google Calendar, and Linear need browser auth
2. **Restart Claude Code** — Required for MCPs and plugins to load
3. **Open a new Ghostty window** — Theme and keybinds apply to new windows only

## Idempotency

Safe to re-run. Every tool checks if it's already installed before acting. Shell configs are backed up to `~/.config/domain-expansion-backups/<timestamp>/` before overwriting.

## License

MIT
