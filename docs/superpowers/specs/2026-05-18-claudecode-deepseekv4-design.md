# claudecode-deepseekV4 — design

**Date:** 2026-05-18
**Status:** approved by user, executing in this session
**Repo:** github.com/StartripAI/claudecode-deepseekV4

## Goal

One-line installer that wires the official `claude` (Claude Code) CLI to
DeepSeek V4-Pro as the actual model, with **thinking mode working**, and
preserves CC's hooks / plugins / LSP / MCP / skills / slash commands /
CLAUDE.md auto-discovery.

User-visible experience: type `claude` in a terminal, get CC's normal
interactive TUI, but the backend model is `deepseek-v4-pro`.

## Non-goals

- **Not a new TUI / agent framework.** No Ratatui, no Bubble Tea, no Ink wrapper.
- **Not a fork of CC** or CCR. We ship a small plugin + config + shell helper.
- **Not a GUI launcher** for the Claude Desktop app. That app's host-managed env
  bypasses our routing.
- **Not related to `ds-code` (深码).** That's a separate Rust agent project.

## Architecture

```
user types `claude` in Terminal.app
    │
    ▼
zsh shell function `claude()` (sourced from ~/.zshrc by installer)
    │  injects: ANTHROPIC_BASE_URL=http://127.0.0.1:3456
    │           ANTHROPIC_API_KEY=ds-via-ccr
    │           --settings ~/.claude-code-router/cc-ds.settings.json
    ▼
official `claude` CLI (from npm @anthropic-ai/claude-code)
    │  POST anthropic-format request to local CCR
    ▼
claude-code-router (CCR) — JS HTTP proxy
    │  built-in `deepseek` transformer (converts shape, caps max_tokens)
    │  + our `ds-thinking-fix` plugin (converts message.thinking → reasoning_content
    │    for round-trip required by DS thinking mode)
    ▼
api.deepseek.com → deepseek-v4-pro (thinking enabled)
```

### Why the plugin is needed

CC sends conversation history that contains `thinking` blocks (Anthropic
format). CCR's built-in anthropic→openai transformer maps these onto
`message.thinking = {content, signature}`. DS API does not recognise that
field; in thinking mode it specifically requires `message.reasoning_content`
to be round-tripped, otherwise it returns HTTP 400:

> `The reasoning_content in the thinking mode must be passed back to the API.`

Our plugin (`plugins/ds-thinking-fix.js`) runs after the `deepseek`
transformer in the chain and performs the field rename on every assistant
message in the outgoing request.

### Why `--settings` is needed

CC ≥ 2.1.x reads OAuth/keychain credentials by default and **ignores
`ANTHROPIC_BASE_URL`** when those are present. The `--bare` flag disables
keychain reads, but also disables hooks, LSP, plugin sync, attribution,
auto-memory, background prefetches, and CLAUDE.md auto-discovery.

A settings file with `apiKeyHelper` + `anthropicBaseUrl` achieves the
same auth bypass **without** stripping the rest of CC's behaviour. The
installer writes this file and the shell function passes it via
`--settings`.

## Repo layout

```
claudecode-deepseekV4/
├── README.md                              # bilingual zh + en in one file
├── LICENSE                                # MIT
├── install.sh                             # one-line installer (curl|sh)
├── uninstall.sh                           # clean uninstall
├── plugins/
│   └── ds-thinking-fix.js                 # CCR transformer plugin (~50 lines)
├── templates/
│   ├── config.json.tmpl                   # CCR config (api key placeholder)
│   ├── cc-ds.settings.json.tmpl           # CC settings (apiKeyHelper + base_url)
│   └── shell-snippet.zsh                  # claude() function added to .zshrc
├── docs/
│   └── troubleshooting.md                 # common issues
├── tests/
│   └── smoke.sh                           # end-to-end smoke test
├── .github/workflows/
│   └── ci.yml                             # shellcheck + node syntax check
├── .gitignore
└── docs/superpowers/specs/
    └── 2026-05-18-claudecode-deepseekv4-design.md   # this file
```

## install.sh behaviour (idempotent)

1. Detect OS (`uname -s`), abort if not Darwin/Linux.
2. Detect shell rc (`~/.zshrc` for zsh, `~/.bashrc` for bash). If neither,
   abort with helpful message.
3. Check `node` ≥ 18 and `npm` are on PATH; if missing, instruct user to
   install Node.js and exit.
4. If `ccr` not on PATH or version is missing, run
   `npm install -g @musistudio/claude-code-router`.
5. If `claude` (CC CLI) not on PATH, run
   `npm install -g @anthropic-ai/claude-code`. Note: the **Mac desktop app**
   may still bypass our routing — installer prints a warning explaining
   the desktop launcher is unaffected.
6. `mkdir -p ~/.claude-code-router/plugins`.
7. Copy `plugins/ds-thinking-fix.js` → `~/.claude-code-router/plugins/`.
8. If `~/.claude-code-router/config.json` exists, backup with
   `.bak.<timestamp>` suffix. Then prompt for `DEEPSEEK_API_KEY` if not in
   env. Render `templates/config.json.tmpl` with the key + plugin path →
   `~/.claude-code-router/config.json`.
9. Render `templates/cc-ds.settings.json.tmpl` →
   `~/.claude-code-router/cc-ds.settings.json` (static contents, no secrets).
10. Append `templates/shell-snippet.zsh` to user's rc file **only if not
    already present** (search for marker comment to make idempotent).
11. Start CCR if not running.
12. Smoke test: `claude --print --settings ... "ok"` (with our env injected).
    If output non-empty and no `400`/`error`, report success.
13. Print "Open a new Terminal window and try `claude`" + GitHub URL.

### Safety

- API key is **only** stored in `~/.claude-code-router/config.json` (mode
  600). Installer never sends it anywhere except DS API.
- Installer never modifies system paths or `/etc`.
- The repo itself contains **no real API key**; only `__YOUR_DEEPSEEK_API_KEY__`
  placeholder.
- All overwrites of user-existing files create a `.bak.<timestamp>` copy.

## README structure (bilingual)

Both Chinese and English in the same file, stacked (zh first, en second),
with TOC + lang anchors at top. Sections per language:

1. What it is / One-line install
2. Prereqs (Node 18+, DS API key)
3. What gets installed (table of files and paths)
4. How to use (typical `claude` workflow)
5. How it works (architecture diagram + plugin role)
6. Troubleshooting (top 6 issues, link to docs/troubleshooting.md)
7. Uninstall
8. License / contributing / acknowledgements

## CI

`.github/workflows/ci.yml`:
- `shellcheck` on `install.sh` and `uninstall.sh`
- `node --check` on `plugins/ds-thinking-fix.js`
- Smoke `tests/smoke.sh` against a docker container (Linux Node base image)
  with a mocked DS API endpoint — verifies installer is idempotent and
  produces correct config/settings/shell-rc edits. (Real DS API call not
  done in CI to avoid leaking keys.)

## Release

- Tag `v0.1.0` on `main`.
- GitHub Release: short notes (this is v0.1.0 / one-line install / DS
  thinking works) + link to README.
- No binaries to upload (text repo only).

## Future versions (not in scope of v0.1)

- `apiKeyHelper` script that reads from macOS Keychain instead of plaintext config
- Brew tap for `brew install StartripAI/tap/claudecode-deepseekV4`
- Optional `dsc` (深码) binary as alternate, advertised in README as
  "if you want a fully native Rust agent w/o CC, see ds-code"
- Linux distro packages
- GUI launcher (would solve the desktop-app-bypass problem)

## Risks / known gotchas

- **Claude.app (desktop)**: when launched from Spotlight/Launchpad/Dock,
  the desktop binary ignores user shell rc and goes direct to Anthropic.
  README documents this clearly — DS routing only works from Terminal.app.
- **CCR upgrade**: our plugin lives in `~/.claude-code-router/plugins/`,
  outside of node_modules. CCR upgrades should preserve it. README notes
  to re-run installer if behaviour changes after major CCR upgrade.
- **DS API outages / rate limits**: not our problem, but error message
  passthrough is OK because CCR forwards DS errors verbatim.
- **Secret scanning** on the GitHub repo is enabled. Real key must NEVER
  be committed. Templates use placeholders, installer prompts for the
  real key at install time.
