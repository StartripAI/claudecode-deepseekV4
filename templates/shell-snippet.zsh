# >>> claudecode-deepseekV4 >>> (managed by install.sh; do not edit between markers)
# Repo: https://github.com/StartripAI/claudecode-deepseekV4
# Routes `claude` (Claude Code CLI) through claude-code-router → DeepSeek V4-Pro.
# Override per-call: `command claude ...` skips routing.
claude() {
  # Auto-start claude-code-router if not already up
  if ! curl -sS -m 2 http://127.0.0.1:3456/health >/dev/null 2>&1 \
      && ! curl -sS -m 2 http://127.0.0.1:3456/  >/dev/null 2>&1; then
    echo "▶ starting claude-code-router (DS V4-Pro routing)..." >&2
    ccr start >/dev/null 2>&1 &
    sleep 2
  fi
  # CC ≥ 2.1.x ignores ANTHROPIC_BASE_URL when OAuth/keychain creds exist.
  # The --settings file's apiKeyHelper+anthropicBaseUrl bypasses keychain
  # without disabling hooks/LSP/plugins/CLAUDE.md (which --bare would).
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
