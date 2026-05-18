#!/usr/bin/env bash
# claudecode-deepseekV4 — uninstaller.
#
# Removes:
#   • plugins/ds-thinking-fix.js from ~/.claude-code-router/plugins/
#   • cc-ds.settings.json from ~/.claude-code-router/
#   • the claude() function block from ~/.zshrc or ~/.bashrc
#
# Leaves alone:
#   • CCR itself (uninstall with `npm uninstall -g @musistudio/claude-code-router`)
#   • Claude Code CLI (uninstall with `npm uninstall -g @anthropic-ai/claude-code`)
#   • ~/.claude-code-router/config.json — backed up but kept in case the user
#     has multi-provider setup. Removed only with --purge.
#
# Usage:
#   curl -sSL https://raw.githubusercontent.com/StartripAI/claudecode-deepseekV4/main/uninstall.sh | sh
#
#   # Also delete CCR config.json (keeps the .bak):
#   curl -sSL …/uninstall.sh | sh -s -- --purge
set -euo pipefail

PURGE=0
case "${1:-}" in
    --purge|-p) PURGE=1 ;;
esac

PREFIX="${CC_DS_PREFIX:-$HOME/.claude-code-router}"
PLUGIN_PATH="$PREFIX/plugins/ds-thinking-fix.js"
SETTINGS_PATH="$PREFIX/cc-ds.settings.json"
CONFIG_PATH="$PREFIX/config.json"
MARKER_BEGIN="# >>> claudecode-deepseekV4 >>>"
MARKER_END="# <<< claudecode-deepseekV4 <<<"
TS="$(date -u +%Y%m%d-%H%M%S)"

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_G=$'\033[1;32m'; C_Y=$'\033[1;33m'; C_B=$'\033[1;34m'; C_X=$'\033[0m'
else
    C_G=""; C_Y=""; C_B=""; C_X=""
fi
log()  { printf '%s▶%s %s\n' "$C_B" "$C_X" "$*"; }
ok()   { printf '%s✓%s %s\n' "$C_G" "$C_X" "$*"; }
warn() { printf '%s⚠%s %s\n' "$C_Y" "$C_X" "$*" >&2; }

# Plugin + settings.
[ -f "$PLUGIN_PATH" ]   && rm "$PLUGIN_PATH"   && ok "removed $PLUGIN_PATH"
[ -f "$SETTINGS_PATH" ] && rm "$SETTINGS_PATH" && ok "removed $SETTINGS_PATH"

# Config: keep by default, remove with --purge.
if [ "$PURGE" = "1" ] && [ -f "$CONFIG_PATH" ]; then
    cp "$CONFIG_PATH" "$CONFIG_PATH.bak.$TS"
    rm "$CONFIG_PATH"
    ok "removed $CONFIG_PATH (backup at $CONFIG_PATH.bak.$TS)"
elif [ -f "$CONFIG_PATH" ]; then
    warn "kept $CONFIG_PATH (may be shared with other CCR setups). --purge removes."
fi

# Shell rc cleanup — strip our marker block.
for RC_FILE in "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.bash_profile"; do
    [ -f "$RC_FILE" ] || continue
    if grep -qF "$MARKER_BEGIN" "$RC_FILE"; then
        cp "$RC_FILE" "$RC_FILE.bak.$TS"
        awk -v B="$MARKER_BEGIN" -v E="$MARKER_END" '
            $0 ~ B { skip=1; next }
            $0 ~ E { skip=0; next }
            !skip
        ' "$RC_FILE.bak.$TS" >"$RC_FILE"
        ok "stripped claude() block from $RC_FILE (backup at $RC_FILE.bak.$TS)"
    fi
done

cat <<EOF

${C_G}✓ uninstalled${C_X} — claudecode-deepseekV4

To finish:
  • Open a new terminal, or:  source ~/.zshrc
  • Optionally remove CCR + CC CLI:
        npm uninstall -g @musistudio/claude-code-router
        npm uninstall -g @anthropic-ai/claude-code
  • Optionally stop CCR:
        ccr stop

EOF
