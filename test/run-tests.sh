#!/usr/bin/env bash
set -euo pipefail

PASS=0
FAIL=0

assert() {
    local label="$1"
    shift
    if "$@" 2>/dev/null; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label"
        FAIL=$((FAIL + 1))
    fi
}

assert_contains() {
    local label="$1"
    local file="$2"
    local pattern="$3"
    if grep -q "$pattern" "$file" 2>/dev/null; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label (pattern '$pattern' not found in $file)"
        FAIL=$((FAIL + 1))
    fi
}

assert_not_contains() {
    local label="$1"
    local file="$2"
    local pattern="$3"
    if ! grep -q "$pattern" "$file" 2>/dev/null; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label (pattern '$pattern' should NOT be in $file)"
        FAIL=$((FAIL + 1))
    fi
}

SETUP_SCRIPT="$HOME/plugin/plugins/domain-expansion/scripts/setup.sh"

# =========================================================================
echo "=== TEST 1: Fresh install (first run) ==="
# =========================================================================
echo ""
bash "$SETUP_SCRIPT"
echo ""

echo "--- Verifying Phase 2: Shell Config ---"
assert "ghostty config exists" test -f "$HOME/.config/ghostty/config"
assert_contains "ghostty has Gotham theme" "$HOME/.config/ghostty/config" "Gotham"
assert ".zshrc exists" test -f "$HOME/.zshrc"
assert ".zprofile exists" test -f "$HOME/.zprofile"
assert ".zshenv exists" test -f "$HOME/.zshenv"
assert_contains ".zshrc has gnzh theme" "$HOME/.zshrc" 'ZSH_THEME="gnzh"'
assert_contains ".zshrc has lazy nvm" "$HOME/.zshrc" "NVM_DIR"
assert_contains ".zprofile has brew init" "$HOME/.zprofile" "brew shellenv"
assert_contains ".zshenv has CLAUDE_ENV_FILE" "$HOME/.zshenv" "CLAUDE_ENV_FILE"

echo ""
echo "--- Verifying Phase 2: No secrets leaked ---"
assert_not_contains "no honeycomb key in .zshrc" "$HOME/.zshrc" "hcaik_"
assert_not_contains "no supabase token in .zshrc" "$HOME/.zshrc" "sbp_"
assert_not_contains "no real API keys" "$HOME/.zshrc" "PLACEHOLDER"

echo ""
echo "--- Verifying Phase 3: Claude Code Setup ---"
assert "npx-wrapper exists" test -f "$HOME/bin/npx-wrapper"
assert "npx-wrapper is executable" test -x "$HOME/bin/npx-wrapper"
assert_contains "npx-wrapper uses brew prefix" "$HOME/bin/npx-wrapper" "/opt/homebrew/bin/npx"
assert "playwright profile 1" test -d "$HOME/.playwright-profiles/instance-1"
assert "playwright profile 2" test -d "$HOME/.playwright-profiles/instance-2"
assert "playwright profile 3" test -d "$HOME/.playwright-profiles/instance-3"
assert "playwright MCP registered" test -f "$HOME/.mock-claude/mcps/playwright"
assert "playwright-2 MCP registered" test -f "$HOME/.mock-claude/mcps/playwright-2"
assert "playwright-3 MCP registered" test -f "$HOME/.mock-claude/mcps/playwright-3"
assert "granola MCP registered" test -f "$HOME/.mock-claude/mcps/granola"

echo ""
echo "--- Verifying Phase 3: Settings merge ---"
assert "settings.json exists" test -f "$HOME/.claude/settings.json"
assert_contains "settings has agent teams" "$HOME/.claude/settings.json" "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS"
assert_contains "settings has voice" "$HOME/.claude/settings.json" "voiceEnabled"
assert_contains "settings has thinking" "$HOME/.claude/settings.json" "alwaysThinkingEnabled"
assert_contains "settings has effort" "$HOME/.claude/settings.json" "effortLevel"
assert_contains "settings has bell hook" "$HOME/.claude/settings.json" "printf"

echo ""
echo "--- Verifying Phase 3: Plugins ---"
assert "plugin: commit-commands" test -f "$HOME/.mock-claude/plugins/commit-commands"
assert "plugin: feature-dev" test -f "$HOME/.mock-claude/plugins/feature-dev"
assert "plugin: pr-review-toolkit" test -f "$HOME/.mock-claude/plugins/pr-review-toolkit"
assert "plugin: vercel" test -f "$HOME/.mock-claude/plugins/vercel"
assert "plugin: Notion" test -f "$HOME/.mock-claude/plugins/Notion"

echo ""
echo "--- Verifying Logging ---"
LOG_DIR="$HOME/.config/domain-expansion-logs"
assert "log directory exists" test -d "$LOG_DIR"
LOG_COUNT=$(ls -1 "$LOG_DIR"/*.log 2>/dev/null | wc -l)
assert "log file created" test "$LOG_COUNT" -ge 1

echo ""

# =========================================================================
echo "=== TEST 2: Idempotency (second run) ==="
# =========================================================================
echo ""

# Create a canary file to verify backups work
echo "canary-content" > "$HOME/.zshrc.canary"
cp "$HOME/.zshrc.canary" "$HOME/.zshrc"

# Sleep 1s so backup timestamp differs
sleep 1

bash "$SETUP_SCRIPT"
echo ""

echo "--- Verifying idempotency ---"
assert_contains ".zshrc restored (not canary)" "$HOME/.zshrc" "ZSH_THEME"
assert_not_contains ".zshrc not canary content" "$HOME/.zshrc" "canary-content"

BACKUP_COUNT=$(find "$HOME/.config/domain-expansion-backups" -name ".zshrc" 2>/dev/null | wc -l)
assert "backup created for .zshrc" test "$BACKUP_COUNT" -ge 1

# Check that settings.json wasn't corrupted (bell hook not duplicated)
BELL_COUNT=$(grep -c "printf" "$HOME/.claude/settings.json" || true)
assert "bell hook not duplicated ($BELL_COUNT occurrence)" test "$BELL_COUNT" -eq 1

# Check MCP idempotency — should say "already configured" on second run
MCP_COUNT=$(ls -1 "$HOME/.mock-claude/mcps/" | wc -l)
assert "still exactly 4 MCPs after second run" test "$MCP_COUNT" -eq 4

LOG_COUNT_AFTER=$(ls -1 "$LOG_DIR"/*.log 2>/dev/null | wc -l)
assert "second run created new log file" test "$LOG_COUNT_AFTER" -ge 2

echo ""

# =========================================================================
echo "=== TEST 3: Settings merge preserves existing config ==="
# =========================================================================
echo ""

# Write a settings.json with pre-existing custom config
cat > "$HOME/.claude/settings.json" << 'EOF'
{
  "customSetting": "user-value",
  "permissions": {"allow": ["Bash"]},
  "hooks": {
    "SessionStart": [{"hooks": [{"type": "command", "command": "echo hello"}]}]
  }
}
EOF

bash "$SETUP_SCRIPT"
echo ""

assert_contains "preserved customSetting" "$HOME/.claude/settings.json" "user-value"
assert_contains "preserved permissions" "$HOME/.claude/settings.json" "Bash"
assert_contains "preserved SessionStart hook" "$HOME/.claude/settings.json" "echo hello"
assert_contains "merged in agent teams" "$HOME/.claude/settings.json" "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS"
assert_contains "merged in voice" "$HOME/.claude/settings.json" "voiceEnabled"

echo ""

# =========================================================================
# RESULTS
# =========================================================================
TOTAL=$((PASS + FAIL))
echo "========================================="
echo "  Test Results"
echo "  Passed: $PASS / $TOTAL"
echo "  Failed: $FAIL"
echo "========================================="

if [ "$FAIL" -gt 0 ]; then
    echo ""
    echo "TESTS FAILED"
    exit 1
else
    echo ""
    echo "ALL TESTS PASSED"
    exit 0
fi
