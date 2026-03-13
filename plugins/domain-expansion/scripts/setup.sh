#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Domain Expansion — Full Dev Environment Setup
# =============================================================================
# Idempotent setup script for a fresh Mac. Safe to re-run.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$(dirname "$SCRIPT_DIR")"
CONFIGS_DIR="$PLUGIN_DIR/configs"
BACKUP_DIR="$HOME/.config/domain-expansion-backups/$(date +%Y%m%d-%H%M%S)"
LOG_DIR="$HOME/.config/domain-expansion-logs"
LOG_FILE="$LOG_DIR/setup-$(date +%Y%m%d-%H%M%S).log"
PASS=0
FAIL=0

mkdir -p "$LOG_DIR"

# Log to both stdout and file
log() { echo "$*" | tee -a "$LOG_FILE"; }
info()  { log "==> $*"; }
ok()    { log "  [OK] $*"; PASS=$((PASS + 1)); }
warn()  { log "  [WARN] $*"; }
fail()  { log "  [FAIL] $*"; FAIL=$((FAIL + 1)); }

# Ensure brew is on PATH even if shell hasn't sourced .zprofile yet
for _brew_path in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [ -f "$_brew_path" ] && eval "$($_brew_path shellenv)" && break
done

# Keep only the last 10 log files
ls -1t "$LOG_DIR"/setup-*.log 2>/dev/null | tail -n +11 | xargs rm -f 2>/dev/null || true

info "Domain Expansion started at $(date)"
info "Log file: $LOG_FILE"

backup_if_exists() {
    local target="$1"
    if [ -f "$target" ]; then
        mkdir -p "$BACKUP_DIR"
        cp "$target" "$BACKUP_DIR/$(basename "$target")"
        info "Backed up $target -> $BACKUP_DIR/"
    fi
}

check() {
    local label="$1"
    shift
    if "$@" &>/dev/null; then
        ok "$label"
    else
        fail "$label"
    fi
}

# =============================================================================
# PHASE 1: System Tools
# =============================================================================
info "Phase 1: System Tools"

# Homebrew
if command -v brew &>/dev/null; then
    ok "Homebrew already installed"
else
    info "Installing Homebrew (will prompt for sudo password)..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    if [ -f /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -f /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
    ok "Homebrew installed"
fi

# Ghostty
if brew list --cask ghostty &>/dev/null; then
    ok "Ghostty already installed"
else
    info "Installing Ghostty..."
    brew install --cask ghostty
    ok "Ghostty installed"
fi

# oh-my-zsh
if [ -d "$HOME/.oh-my-zsh" ]; then
    ok "oh-my-zsh already installed"
else
    info "Installing oh-my-zsh..."
    RUNZSH=no KEEP_ZSHRC=yes sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
    ok "oh-my-zsh installed"
fi

# =============================================================================
# PHASE 2: Shell Config
# =============================================================================
info "Phase 2: Shell Config"

# Ghostty config
mkdir -p "$HOME/.config/ghostty"
backup_if_exists "$HOME/.config/ghostty/config"
cp "$CONFIGS_DIR/ghostty.conf" "$HOME/.config/ghostty/config"
ok "Ghostty config installed"

# .zshrc
backup_if_exists "$HOME/.zshrc"
cp "$CONFIGS_DIR/zshrc.template" "$HOME/.zshrc"
ok ".zshrc installed"

# .zprofile
backup_if_exists "$HOME/.zprofile"
cp "$CONFIGS_DIR/zprofile.template" "$HOME/.zprofile"
ok ".zprofile installed"

# .zshenv
backup_if_exists "$HOME/.zshenv"
cp "$CONFIGS_DIR/zshenv.template" "$HOME/.zshenv"
ok ".zshenv installed"

# =============================================================================
# PHASE 3: Claude Code Setup
# =============================================================================
info "Phase 3: Claude Code Setup"

# npx-wrapper (resolves brew prefix dynamically for Intel/ARM compatibility)
mkdir -p "$HOME/bin"
BREW_PREFIX="$(brew --prefix)"
cat > "$HOME/bin/npx-wrapper" << WRAPPER
#!/usr/bin/env bash
exec ${BREW_PREFIX}/bin/npx "\$@"
WRAPPER
chmod +x "$HOME/bin/npx-wrapper"
ok "npx-wrapper created at ~/bin/npx-wrapper (using $BREW_PREFIX)"

# Playwright MCP instances
mkdir -p "$HOME/.playwright-profiles/instance-"{1,2,3}

for i in 1 2 3; do
    name="playwright"
    [ "$i" -gt 1 ] && name="playwright-$i"
    if claude mcp list 2>/dev/null | grep -q "^${name}:"; then
        ok "MCP already configured: $name"
    else
        claude mcp add -s user "$name" -- "$HOME/bin/npx-wrapper" -y @playwright/mcp@0.0.68 --user-data-dir "$HOME/.playwright-profiles/instance-$i"
        ok "MCP configured: $name"
    fi
done

# Granola MCP
if claude mcp list 2>/dev/null | grep -q "^granola:"; then
    ok "MCP already configured: granola"
else
    claude mcp add -s user --transport http granola https://mcp.granola.ai/mcp
    ok "MCP configured: granola"
fi

# Claude settings.json — merge, not replace
info "Merging Claude settings.json..."
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
CLAUDE_SETTINGS="$CLAUDE_SETTINGS" python3 -c "
import json, os

settings_path = os.environ['CLAUDE_SETTINGS']

# Load existing or start fresh
if os.path.exists(settings_path):
    with open(settings_path) as f:
        settings = json.load(f)
else:
    settings = {}

# Merge env
env = settings.setdefault('env', {})
env['CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS'] = '1'

# Merge top-level settings
settings['voiceEnabled'] = True
settings['alwaysThinkingEnabled'] = True
settings['effortLevel'] = 'medium'

# Merge notification bell hook
hooks = settings.setdefault('hooks', {})
notif = hooks.setdefault('Notification', [])
bell_rule = {
    'matcher': '.*',
    'hooks': [{'type': 'command', 'command': \"printf '\\\\a'\"}]
}
# Only add if not already present
if not any(
    r.get('matcher') == '.*' and
    any(h.get('command') == \"printf '\\\\a'\" for h in r.get('hooks', []))
    for r in notif
):
    notif.append(bell_rule)

with open(settings_path, 'w') as f:
    json.dump(settings, f, indent=2)
    f.write('\n')
"
ok "Claude settings.json merged"

# Plugins
info "Installing Claude Code plugins..."
PLUGINS=(
    "commit-commands"
    "feature-dev"
    "pr-review-toolkit"
    "code-simplifier"
    "frontend-design"
    "figma"
    "plugin-dev"
    "Notion"
    "vercel"
)
for plugin in "${PLUGINS[@]}"; do
    err=$(claude plugin install "$plugin" 2>&1) && ok "Plugin: $plugin" || {
        if echo "$err" | grep -qi "already"; then
            ok "Plugin already installed: $plugin"
        else
            fail "Plugin $plugin: $err"
        fi
    }
done

# =============================================================================
# PHASE 4: Verification
# =============================================================================
info "Phase 4: Verification"

check "brew" command -v brew
check "ghostty" brew list --cask ghostty
check "oh-my-zsh" test -d "$HOME/.oh-my-zsh"
check "ghostty config" test -f "$HOME/.config/ghostty/config"
check ".zshrc" test -f "$HOME/.zshrc"
check ".zprofile" test -f "$HOME/.zprofile"
check ".zshenv" test -f "$HOME/.zshenv"
check "npx-wrapper" test -x "$HOME/bin/npx-wrapper"
check "playwright profiles" test -d "$HOME/.playwright-profiles/instance-3"
check "claude settings" test -f "$HOME/.claude/settings.json"

log ""
log "========================================="
log "  Domain Expansion complete."
log "  Passed: $PASS  |  Failed: $FAIL"
log "========================================="
info "Finished at $(date)"
info "Full log: $LOG_FILE"

if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
