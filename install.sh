#!/usr/bin/env bash
# claudecode-deepseekV4 — one-line installer.
#
# Wires the official `claude` (Claude Code) CLI through claude-code-router
# (CCR) to DeepSeek V4-Pro, with thinking-mode round-trip fixed via a small
# CCR plugin. Idempotent: safe to re-run.
#
# Usage:
#   curl -sSL https://raw.githubusercontent.com/StartripAI/claudecode-deepseekV4/main/install.sh | sh
#
# Env vars honoured:
#   DEEPSEEK_API_KEY   — your DS key. Prompted interactively if not set.
#   CC_DS_PREFIX       — install prefix override. Defaults to $HOME/.claude-code-router.
#   CC_DS_REPO_RAW     — raw GitHub URL prefix. Defaults to upstream main branch.
#   CC_DS_NO_NPM       — set to 1 to skip npm installs of ccr/claude (offline).
#   CC_DS_NO_SHELL_RC  — set to 1 to skip ~/.zshrc / ~/.bashrc modification.
#   CC_DS_NO_SMOKE     — set to 1 to skip the live API smoke test.
#   CC_DS_QUIET        — set to 1 to suppress non-error output.
set -euo pipefail

REPO_RAW="${CC_DS_REPO_RAW:-https://raw.githubusercontent.com/StartripAI/claudecode-deepseekV4/main}"
PREFIX="${CC_DS_PREFIX:-$HOME/.claude-code-router}"
PLUGIN_DIR="$PREFIX/plugins"
CONFIG_PATH="$PREFIX/config.json"
SETTINGS_PATH="$PREFIX/cc-ds.settings.json"
PLUGIN_PATH="$PLUGIN_DIR/ds-thinking-fix.js"
MARKER_BEGIN="# >>> claudecode-deepseekV4 >>>"
MARKER_END="# <<< claudecode-deepseekV4 <<<"
TS="$(date -u +%Y%m%d-%H%M%S)"

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_R=$'\033[1;31m'; C_G=$'\033[1;32m'; C_Y=$'\033[1;33m'
    C_B=$'\033[1;34m'; C_X=$'\033[0m'
else
    C_R=""; C_G=""; C_Y=""; C_B=""; C_X=""
fi

log()  { [ "${CC_DS_QUIET:-0}" = "1" ] || printf '%s▶%s %s\n' "$C_B" "$C_X" "$*"; }
ok()   { [ "${CC_DS_QUIET:-0}" = "1" ] || printf '%s✓%s %s\n' "$C_G" "$C_X" "$*"; }
warn() { printf '%s⚠%s %s\n' "$C_Y" "$C_X" "$*" >&2; }
err()  { printf '%s✗%s %s\n' "$C_R" "$C_X" "$*" >&2; }
die()  { err "$*"; exit 1; }

# ---------------------------------------------------------------------------
# 1. Preflight
# ---------------------------------------------------------------------------
log "preflight checks"

case "$(uname -s)" in
    Darwin|Linux) ;;
    *) die "unsupported OS: $(uname -s). macOS and Linux only." ;;
esac

# Pick the user's shell rc file. Prefer zsh if it exists and the user runs zsh.
SHELL_NAME="$(basename "${SHELL:-/bin/zsh}")"
case "$SHELL_NAME" in
    zsh)  RC_FILE="$HOME/.zshrc" ;;
    bash) RC_FILE="$HOME/.bashrc"; [ -f "$HOME/.bash_profile" ] && RC_FILE="$HOME/.bash_profile" ;;
    *)
        warn "unknown shell '$SHELL_NAME'; will modify ~/.zshrc by default"
        RC_FILE="$HOME/.zshrc"
        ;;
esac
[ -f "$RC_FILE" ] || touch "$RC_FILE"

command -v curl >/dev/null 2>&1 || die "curl not found; please install it first."

if [ "${CC_DS_NO_NPM:-0}" != "1" ]; then
    command -v node >/dev/null 2>&1 \
        || die "node not found. Install Node.js ≥ 18 from https://nodejs.org first."
    NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
    if [ "$NODE_MAJOR" -lt 18 ] 2>/dev/null; then
        die "node ≥ 18 required (you have v$NODE_MAJOR)."
    fi
    command -v npm >/dev/null 2>&1 \
        || die "npm not found. Reinstall Node.js with npm bundled."
fi

ok "preflight OK — shell=$SHELL_NAME rc=$RC_FILE"

# ---------------------------------------------------------------------------
# 2. Install dependencies (CCR and Claude Code CLI) via npm if missing
# ---------------------------------------------------------------------------
if [ "${CC_DS_NO_NPM:-0}" = "1" ]; then
    log "CC_DS_NO_NPM=1 — skipping npm installs"
else
    if ! command -v ccr >/dev/null 2>&1; then
        log "installing claude-code-router globally via npm…"
        npm install -g @musistudio/claude-code-router
    else
        ok "claude-code-router already installed"
    fi
    if ! command -v claude >/dev/null 2>&1; then
        log "installing claude-code CLI globally via npm…"
        npm install -g @anthropic-ai/claude-code
    else
        ok "claude (Claude Code CLI) already installed"
    fi
fi

# ---------------------------------------------------------------------------
# 3. Lay down plugin + config + settings in $PREFIX
# ---------------------------------------------------------------------------
log "writing config files to $PREFIX"
mkdir -p "$PLUGIN_DIR"

# 3a. Plugin (idempotent overwrite — content is stable JS).
SCRIPT_DIR=""
if [ "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
fi

if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/plugins/ds-thinking-fix.js" ]; then
    # Local invocation (running `./install.sh` from a clone) — copy locally.
    cp "$SCRIPT_DIR/plugins/ds-thinking-fix.js" "$PLUGIN_PATH"
else
    # Remote invocation (curl|sh) — fetch from raw URL.
    if ! curl -fsSL "$REPO_RAW/plugins/ds-thinking-fix.js" -o "$PLUGIN_PATH"; then
        die "failed to download plugin from $REPO_RAW/plugins/ds-thinking-fix.js
            (network issue, or repo not yet published?)"
    fi
fi
ok "installed plugin → $PLUGIN_PATH"

# 3b. Settings file (static, no secrets).
cat >"$SETTINGS_PATH" <<EOF
{
  "apiKeyHelper": "echo ds-via-ccr",
  "anthropicBaseUrl": "http://127.0.0.1:3456"
}
EOF
chmod 600 "$SETTINGS_PATH"
ok "wrote $SETTINGS_PATH"

# 3c. CCR config (contains the DS API key).
# Back up any existing config first so user-customisation isn't lost.
if [ -f "$CONFIG_PATH" ]; then
    cp "$CONFIG_PATH" "$CONFIG_PATH.bak.$TS"
    ok "backed up existing config → $CONFIG_PATH.bak.$TS"
fi

# Prompt for DS API key if not already in env.
DS_KEY="${DEEPSEEK_API_KEY:-}"
if [ -z "$DS_KEY" ]; then
    if [ -t 0 ]; then
        printf '%sEnter your DEEPSEEK_API_KEY (input hidden):%s ' "$C_Y" "$C_X" >&2
        stty -echo 2>/dev/null
        read -r DS_KEY
        stty echo 2>/dev/null
        echo >&2
    else
        die "DEEPSEEK_API_KEY not set and not running in a TTY. Set it and re-run:
            DEEPSEEK_API_KEY=sk-… curl -sSL …/install.sh | sh"
    fi
fi
[ -z "$DS_KEY" ] && die "no DS API key provided."
case "$DS_KEY" in
    sk-*) ;;  # OK
    *)    warn "DS API key doesn't look like 'sk-…'; proceeding anyway." ;;
esac

cat >"$CONFIG_PATH" <<EOF
{
  "LOG": false,
  "HOST": "127.0.0.1",
  "PORT": 3456,
  "APIKEY": "",
  "transformers": [
    {
      "path": "$PLUGIN_PATH"
    }
  ],
  "Providers": [
    {
      "name": "deepseek",
      "api_base_url": "https://api.deepseek.com/chat/completions",
      "api_key": "$DS_KEY",
      "models": [
        "deepseek-v4-pro",
        "deepseek-v4-flash"
      ],
      "transformer": {
        "use": ["deepseek", "ds-thinking-fix"]
      }
    }
  ],
  "Router": {
    "default": "deepseek,deepseek-v4-pro",
    "background": "deepseek,deepseek-v4-flash",
    "think": "deepseek,deepseek-v4-pro",
    "longContext": "deepseek,deepseek-v4-pro",
    "longContextThreshold": 60000,
    "webSearch": "deepseek,deepseek-v4-pro"
  }
}
EOF
chmod 600 "$CONFIG_PATH"
ok "wrote $CONFIG_PATH (chmod 600)"

# ---------------------------------------------------------------------------
# 4. Patch shell rc: add claude() function between markers (idempotent)
# ---------------------------------------------------------------------------
if [ "${CC_DS_NO_SHELL_RC:-0}" = "1" ]; then
    log "CC_DS_NO_SHELL_RC=1 — skipping shell rc modification"
else
    if grep -qF "$MARKER_BEGIN" "$RC_FILE" 2>/dev/null; then
        # Update existing block in place using sed (BSD + GNU compatible).
        cp "$RC_FILE" "$RC_FILE.bak.$TS"
        ok "backed up rc → $RC_FILE.bak.$TS"
        # Delete old block (from begin marker to end marker, inclusive).
        # We use a portable awk filter to avoid sed in-place portability issues.
        awk -v B="$MARKER_BEGIN" -v E="$MARKER_END" '
            $0 ~ B { skip=1 }
            !skip  { print }
            $0 ~ E { skip=0 }
        ' "$RC_FILE.bak.$TS" >"$RC_FILE"
    fi

    # Append fresh block.
    cat >>"$RC_FILE" <<'EOF'

# >>> claudecode-deepseekV4 >>> (managed by install.sh; do not edit between markers)
# Repo: https://github.com/StartripAI/claudecode-deepseekV4
# Routes `claude` (Claude Code CLI) through claude-code-router → DeepSeek V4-Pro.
# Override per-call: `command claude ...` skips routing.
claude() {
  if ! curl -sS -m 2 http://127.0.0.1:3456/health >/dev/null 2>&1 \
      && ! curl -sS -m 2 http://127.0.0.1:3456/  >/dev/null 2>&1; then
    echo "▶ starting claude-code-router (DS V4-Pro routing)..." >&2
    ccr start >/dev/null 2>&1 &
    sleep 2
  fi
  # NB: do NOT also set ANTHROPIC_API_KEY here — CC warns "Auth conflict"
  # when both apiKeyHelper and ANTHROPIC_API_KEY are set, then falls back
  # to keychain/OAuth (which silently routes around CCR back to Anthropic).
  # --effort max forces highest thinking effort by default; remove if you
  # prefer adaptive (or pass --effort low/medium/high per-call to override).
  ANTHROPIC_BASE_URL="http://127.0.0.1:3456" \
  DISABLE_TELEMETRY=true \
  DISABLE_COST_WARNINGS=true \
  API_TIMEOUT_MS=600000 \
  NO_PROXY="127.0.0.1" \
  CLAUDE_EFFORT=max \
  command claude --effort max --settings "$HOME/.claude-code-router/cc-ds.settings.json" "$@"
}
# <<< claudecode-deepseekV4 <<<
EOF
    ok "appended claude() function to $RC_FILE"
fi

# ---------------------------------------------------------------------------
# 5. Start CCR if not already up
# ---------------------------------------------------------------------------
if curl -sS -m 2 http://127.0.0.1:3456/  >/dev/null 2>&1; then
    log "CCR already running on :3456; restarting to pick up new config"
    ccr restart >/dev/null 2>&1 || true
else
    log "starting CCR…"
    ccr start >/dev/null 2>&1 &
    sleep 2
fi

# Confirm CCR is up before smoke-testing.
for _ in 1 2 3 4 5; do
    if curl -sS -m 2 http://127.0.0.1:3456/ >/dev/null 2>&1; then
        break
    fi
    sleep 1
done
if ! curl -sS -m 2 http://127.0.0.1:3456/ >/dev/null 2>&1; then
    warn "CCR didn't come up on :3456 after 5s — run \`ccr start\` manually if smoke test fails"
fi

# ---------------------------------------------------------------------------
# 6. Smoke test
# ---------------------------------------------------------------------------
if [ "${CC_DS_NO_SMOKE:-0}" = "1" ]; then
    log "CC_DS_NO_SMOKE=1 — skipping smoke test"
else
    log "smoke testing: 1+1 via DS V4-Pro…"
    SMOKE_OUT="$(
        ANTHROPIC_BASE_URL="http://127.0.0.1:3456" \
        DISABLE_TELEMETRY=true \
        NO_PROXY="127.0.0.1" \
        command claude --settings "$SETTINGS_PATH" --print "回答一个字: 1+1=?" 2>&1 || true
    )"
    if printf '%s' "$SMOKE_OUT" | grep -qE '\b2\b|二|两|HTTP/[0-9.]+ 2'; then
        ok "smoke test passed"
    else
        warn "smoke test inconclusive — output below:"
        printf '%s\n' "$SMOKE_OUT" | head -10 >&2
        warn "you can debug by running:  ccr restart && claude --settings $SETTINGS_PATH --print test"
    fi
fi

# ---------------------------------------------------------------------------
# 7. Done.
# ---------------------------------------------------------------------------
cat <<EOF

${C_G}✓ installed${C_X} — claudecode-deepseekV4

Next steps:
  1) Open a ${C_B}new${C_X} terminal window  (or:  source $RC_FILE)
  2) Type:  ${C_B}claude${C_X}
  3) You'll get Claude Code's interactive UI, backed by DeepSeek V4-Pro.

Notes:
  • The macOS Claude.app desktop launcher ${C_Y}bypasses${C_X} this routing
    (host-managed env). Launch from Terminal.app to get DS V4-Pro.
  • To uninstall:
        curl -sSL $REPO_RAW/uninstall.sh | sh
  • Troubleshooting:
        https://github.com/StartripAI/claudecode-deepseekV4#troubleshooting

EOF
