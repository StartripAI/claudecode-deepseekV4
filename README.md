<h1 align="center">claudecode-deepseekV4</h1>

<p align="center">
  <b>用 Claude Code CLI 跑 DeepSeek V4-Pro</b><br>
  <i>Run Claude Code CLI with DeepSeek V4-Pro as the backend</i><br>
  thinking mode ✓ &nbsp;·&nbsp; hooks / LSP / plugins / MCP / CLAUDE.md 全保留 ✓
</p>

<p align="center">
  <a href="#中文">中文</a> ·
  <a href="#english">English</a> ·
  <a href="docs/troubleshooting.md">Troubleshooting</a> ·
  <a href="https://github.com/StartripAI/claudecode-deepseekV4/issues">Issues</a>
</p>

---

## 一句话装好 / One-line install

```bash
curl -sSL https://raw.githubusercontent.com/StartripAI/claudecode-deepseekV4/main/install.sh | sh
```

> 装完打开**新终端**敲 `claude` 就行。脚本会问你要 `DEEPSEEK_API_KEY` (或预设 env var)。
> Open a **new terminal** after install and type `claude`. The script will
> prompt for `DEEPSEEK_API_KEY` (or read it from env).

---

<a id="中文"></a>
## 中文

### 这是什么

让官方 `claude` 命令(Claude Code CLI)**直接用 DeepSeek V4-Pro 当后端模型**,
并修好 thinking 模式的 round-trip。其他 Claude Code 的能力(hooks / plugins / LSP /
MCP / skills / slash 命令 / CLAUDE.md 自动发现)**全部保留**。

界面? 就是 CC 自己的交互界面 —— 我们不另造 TUI。只是底下换了模型。

```
你在终端敲 `claude`
   ↓ shell 函数注入环境变量 + --settings
官方 Claude Code CLI (npm: @anthropic-ai/claude-code)
   ↓ HTTP 到本地 127.0.0.1:3456
claude-code-router (CCR) + ds-thinking-fix.js (本仓库的 plugin)
   ↓
api.deepseek.com → deepseek-v4-pro (含 thinking)
```

### 为什么需要这个 plugin

DeepSeek V4-Pro 在 thinking 模式下要求 assistant 消息的 `reasoning_content`
**逐轮 round-trip**。CCR 的官方 deepseek transformer 没做这个字段转换,导致
第二轮 400 报错:

```
The reasoning_content in the thinking mode must be passed back to the API.
```

我们的 `ds-thinking-fix.js`(50 行 JS,在 `plugins/` 下)在 CCR 链上跟在
官方 deepseek transformer 后面,把每条 assistant 消息的 `thinking.content`
重命名为 `reasoning_content`,问题就解了。

### 装好以后

```bash
claude                    # 进入交互模式 (CC 的 TUI),后端是 DS V4-Pro
claude "重构 src/api.rs"  # 一次性
claude --print "解释..."  # 管道
```

工具(Bash/Read/Write/Edit/Glob/Grep/...)、`/think`、`/clear`、`@path` 文件提及、
LSP 错误注入、MCP 服务、skills、自定义 hooks —— 都还在。

### 装的时候到底改了你机器哪些地方

| 路径 | 干啥 | 备份策略 |
|---|---|---|
| `~/.claude-code-router/plugins/ds-thinking-fix.js` | 我们的 plugin | 直接覆盖 (内容稳定) |
| `~/.claude-code-router/cc-ds.settings.json` | CC `--settings` 文件 (apiKeyHelper + base_url) | 直接覆盖 |
| `~/.claude-code-router/config.json` | CCR 主配置,**含你的 DS API key** | 已存在则备份为 `.bak.<时间戳>` |
| `~/.zshrc` 或 `~/.bashrc` | 加一段 `claude()` shell 函数 | 已存在则备份 + 替换 marker 之间内容 |
| 全局 npm 包 | `@musistudio/claude-code-router` 和 `@anthropic-ai/claude-code` | 已装则跳过 |

API key 只存在本地 `config.json`(权限 `600`),不上传也不上传不传任何第三方。

### 用 / 不用

* ✅ **从 Terminal.app(或 iTerm/Warp/Ghostty 等终端)启动** → 走 DS V4-Pro
* ❌ **Mac 桌面快捷方式 / Spotlight 双击 Claude.app** → 仍直连 Anthropic
  (桌面 host 强制覆盖 env,我们拦不住)

### 工作原理图

```
                     ┌──────────────────────────────┐
                     │   你的 `claude` 命令          │
                     │ (zsh function in ~/.zshrc)    │
                     └───────────────┬──────────────┘
                  注入 ANTHROPIC_BASE_URL=http://127.0.0.1:3456
                  注入 ANTHROPIC_API_KEY=ds-via-ccr (占位符)
                  追加 --settings ~/.claude-code-router/cc-ds.settings.json
                                     │
                                     ▼
                     ┌──────────────────────────────┐
                     │  官方 Claude Code CLI         │
                     │  (与官方完全一致,功能齐全)   │
                     └───────────────┬──────────────┘
                                Anthropic Messages format
                                     │
                                     ▼
                     ┌──────────────────────────────┐
                     │  claude-code-router (CCR)    │
                     │  transformer 链:             │
                     │    1. anthropic → openai      │
                     │    2. deepseek (max_tokens)   │
                     │    3. ds-thinking-fix ⭐     │  ← 我们的 plugin
                     │       thinking.content        │
                     │       → reasoning_content     │
                     └───────────────┬──────────────┘
                                OpenAI-compatible w/ reasoning_content
                                     │
                                     ▼
                     ┌──────────────────────────────┐
                     │ api.deepseek.com (V4-Pro)    │
                     │  thinking mode 开            │
                     └──────────────────────────────┘
```

### 卸载

```bash
curl -sSL https://raw.githubusercontent.com/StartripAI/claudecode-deepseekV4/main/uninstall.sh | sh
```

加 `--purge` 还会删 `~/.claude-code-router/config.json`(默认保留,因为可能有
你自己加的别的 provider)。

### 常见问题

| 症状 | 原因 / 解 |
|---|---|
| `claude` 还显示 Anthropic 模型名 | 状态行写的是 CC settings 里的 `"model": "opus[..]"` 名,**实际后端**已被 CCR 路由到 DS,不影响 |
| HTTP 400 `reasoning_content...` | plugin 没装上。看 `ls ~/.claude-code-router/plugins/` 是否有 `ds-thinking-fix.js`,再 `ccr restart` |
| 双击桌面 Claude.app,后端仍是 Anthropic | 设计如此 — 桌面 launcher 覆盖 env。从 Terminal.app 启动 |
| `ccr` 命令找不到 | `npm install -g @musistudio/claude-code-router`,然后 `ccr restart` |
| 第一次响应很慢 | DS 第一轮无 cache,正常。后续轮命中 prefix cache 后会快很多 |
| 怎么切回 Anthropic | `command claude ...`(`command` 前缀绕过 shell 函数)或 unset 我们装的 shell 函数 |

更多见 [docs/troubleshooting.md](docs/troubleshooting.md)。

### License

MIT. 见 [LICENSE](LICENSE)。

---

<a id="english"></a>
## English

### What is this

Makes the official `claude` command (Claude Code CLI) use **DeepSeek V4-Pro as
the actual backing model**, with thinking-mode round-trip fixed. **All other
Claude Code capabilities are preserved**: hooks, plugins, LSP, MCP, skills,
slash commands, CLAUDE.md auto-discovery.

UI? It's CC's own interactive interface — we don't build a new TUI. Only the
backend model changes.

```
you type `claude` in a terminal
   ↓ shell function injects env vars + --settings
official Claude Code CLI (npm: @anthropic-ai/claude-code)
   ↓ HTTP to local 127.0.0.1:3456
claude-code-router (CCR) + ds-thinking-fix.js (this repo's plugin)
   ↓
api.deepseek.com → deepseek-v4-pro (thinking enabled)
```

### Why the plugin is needed

In thinking mode DeepSeek V4-Pro requires the assistant message's
`reasoning_content` to be **round-tripped on every turn**. CCR's built-in
`deepseek` transformer doesn't do this conversion, causing a turn-2 400:

```
The reasoning_content in the thinking mode must be passed back to the API.
```

Our `ds-thinking-fix.js` (50 lines of JS, under `plugins/`) sits after the
official `deepseek` transformer in the chain and renames `thinking.content` →
`reasoning_content` on each outgoing assistant message. Problem solved.

### After install

```bash
claude                    # interactive (CC's TUI, backend = DS V4-Pro)
claude "refactor src/api.rs"
claude --print "explain..."
```

Tools (Bash/Read/Write/Edit/Glob/Grep/...), `/think`, `/clear`, `@path`
file mentions, LSP diagnostics, MCP, skills, custom hooks — all still there.

### What the installer touches

| Path | Purpose | Backup policy |
|---|---|---|
| `~/.claude-code-router/plugins/ds-thinking-fix.js` | Our plugin | overwrite (content is stable) |
| `~/.claude-code-router/cc-ds.settings.json` | CC `--settings` (apiKeyHelper + base_url) | overwrite |
| `~/.claude-code-router/config.json` | CCR main config, **contains your DS API key** | backup as `.bak.<ts>` if present |
| `~/.zshrc` or `~/.bashrc` | adds a `claude()` shell function block | backup + replace between markers |
| Global npm | `@musistudio/claude-code-router` + `@anthropic-ai/claude-code` | skipped if already installed |

API key lives only in local `config.json` (mode `600`). Not sent anywhere
except DeepSeek's API.

### Works / doesn't work

* ✅ Launched from **Terminal.app (or iTerm/Warp/Ghostty…)** → DS V4-Pro
* ❌ Mac desktop launcher / Spotlight double-click of Claude.app → still direct
  to Anthropic. The desktop host forces env overrides; we can't intercept it.

### Uninstall

```bash
curl -sSL https://raw.githubusercontent.com/StartripAI/claudecode-deepseekV4/main/uninstall.sh | sh
```

Add `--purge` to also delete `~/.claude-code-router/config.json` (kept by
default in case you've added other providers).

### FAQ

| Symptom | Cause / fix |
|---|---|
| `claude` still shows an Anthropic model name in the status line | That's CC's settings model alias; actual backend is DS via CCR routing — harmless |
| HTTP 400 `reasoning_content…` | Plugin not loaded. Check `ls ~/.claude-code-router/plugins/`; `ccr restart` |
| Double-clicking Claude.app keeps using Anthropic | By design — desktop launcher bypasses env. Use Terminal.app |
| `ccr: command not found` | `npm install -g @musistudio/claude-code-router`, then `ccr restart` |
| First response slow | DS cache cold on turn 1; subsequent turns hit prefix cache |
| Switch back to Anthropic temporarily | `command claude …` (the `command` prefix bypasses our shell function) |

More in [docs/troubleshooting.md](docs/troubleshooting.md).

### License

MIT. See [LICENSE](LICENSE).

---

### Acknowledgements / 致谢

- [`@anthropic-ai/claude-code`](https://github.com/anthropics/claude-code) — Anthropic
- [`@musistudio/claude-code-router`](https://github.com/musistudio/claude-code-router) — musistudio
- DeepSeek V4-Pro API — DeepSeek

### Contributing

Issues / PRs welcome. Keep things small — this repo is a thin glue layer,
not a framework.
