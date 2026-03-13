---
allowed-tools:
  - Bash
  - Read
---

Run the domain expansion setup script to configure this machine's full dev environment.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/setup.sh"
```

After the script completes, print the following post-setup checklist:

## Post-Setup Checklist

1. **Connect OAuth MCPs manually** — Gmail, Google Calendar, and Linear require browser-based OAuth. Add them via `claude mcp add` or the Claude Code settings UI.
2. **Restart Claude Code** — Required for MCP servers and plugin changes to take effect.
3. **Open a new Ghostty window** — The Gotham theme and keybinds won't apply to existing windows.
