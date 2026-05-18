# Troubleshooting / 排错

Bilingual quick reference. zh first, en below.

## 中文

### A. CC 启动了但走的还是 Anthropic

**症状:** 问 `claude` "你是什么模型" 它说 Opus / Sonnet,但 `~/.claude-code-router/logs/` 是空的或没新增。

**1. 你启动的是桌面 Claude.app?**
桌面 launcher 会强制把 `ANTHROPIC_BASE_URL=https://api.anthropic.com`
注进来,我们的 shell 函数被覆盖。**从 Terminal.app(或 iTerm 等)启动**。

**2. shell 函数没生效?**
```bash
type claude          # 应该看到 "claude is a shell function from ..."
                     # 看不到 → source ~/.zshrc 或开新终端
```

**3. CC 没用 `--settings`?**
通过 `which claude` 看到的是 npm 全局装的 `claude` 二进制(`/opt/homebrew/bin/claude`
或类似),而不是桌面 app 那个 ~200MB 大文件。

**4. 你在嵌套 CC 会话里?**
当前父 CC 进程会设 `CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST=1`,子进程继承。
解:在子终端里 `unset CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST`,或重新开一个干净的 Terminal.app 窗口。

### B. HTTP 400 `reasoning_content` 报错

```
The reasoning_content in the thinking mode must be passed back to the API.
```

我们的 plugin 没装上或没被加载。

```bash
ls ~/.claude-code-router/plugins/        # 应有 ds-thinking-fix.js
cat ~/.claude-code-router/config.json | grep -A2 transformers   # 应见到 path
ccr restart && tail -50 ~/.claude-code-router/logs/*.log | grep -i ds-thinking
                                          # 应见到 "register transformer: ds-thinking-fix"
```

如缺,重跑 install.sh。

### C. `ccr: command not found`

```bash
npm install -g @musistudio/claude-code-router
ccr start
```

### D. 第一次响应特别慢

DS 第一轮没 cache。后面会快,prefix cache 命中率会显示在 CCR 日志的 `cache_read_input_tokens`。

### E. 限流 / 429 / 5xx

CCR 默认 1-2-4-8 秒指数退避。短时高并发会偶尔遇到,正常。

### F. 我想看具体的请求/响应

```bash
# 编辑 config.json 把 "LOG": false 改 true
sed -i.tmp 's/"LOG": false/"LOG": true/' ~/.claude-code-router/config.json
ccr restart
tail -f ~/.claude-code-router/logs/*.log
```

调完 **改回 false**,日志会爆磁盘。

### G. CCR 升级以后

```bash
npm update -g @musistudio/claude-code-router
# plugin 在 ~/.claude-code-router/plugins/ 不在 node_modules,升级不会丢
ccr restart
claude --print "1+1"   # 验证
```

如果升级后 plugin 注册不上,重跑 install.sh。

---

## English

### A. CC starts but still uses Anthropic

**Symptom:** ask `claude` "what model are you", it says Opus/Sonnet, and
`~/.claude-code-router/logs/` is empty.

**1. Did you launch via the desktop Claude.app?**
The desktop launcher force-sets `ANTHROPIC_BASE_URL=https://api.anthropic.com`,
overriding our shell function. **Launch from Terminal.app (or iTerm, etc.).**

**2. Shell function not active?**
```bash
type claude   # should show "claude is a shell function ..."
              # If not: source ~/.zshrc, or open a fresh terminal
```

**3. Wrong `claude` binary?**
`which claude` should resolve to the npm-installed binary
(`/opt/homebrew/bin/claude` or similar), **not** the ~200MB desktop bundle.

**4. Are you in a nested CC session?**
The outer CC sets `CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST=1`, which inner
processes inherit. Fix: `unset CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST` in the
child shell, or open a fresh Terminal.app window.

### B. HTTP 400 `reasoning_content`

```
The reasoning_content in the thinking mode must be passed back to the API.
```

The plugin isn't loaded.

```bash
ls ~/.claude-code-router/plugins/        # expect ds-thinking-fix.js
ccr restart
# Verify registration in the log:
tail -50 ~/.claude-code-router/logs/*.log | grep -i ds-thinking
```

If missing, re-run install.sh.

### C. `ccr: command not found`

```bash
npm install -g @musistudio/claude-code-router
ccr start
```

### D. First request is slow

DS cache is cold on turn 1. Subsequent turns hit the prefix cache — watch
`cache_read_input_tokens` in CCR's logs.

### E. Rate limit / 429 / 5xx

CCR backs off 1-2-4-8s. Brief bursts may hit limits — wait and retry.

### F. Inspect requests/responses

```bash
sed -i.tmp 's/"LOG": false/"LOG": true/' ~/.claude-code-router/config.json
ccr restart
tail -f ~/.claude-code-router/logs/*.log
```

Revert to `false` after debugging; logs grow fast.

### G. After CCR upgrade

```bash
npm update -g @musistudio/claude-code-router
# Our plugin lives in ~/.claude-code-router/plugins/, outside node_modules.
ccr restart
claude --print "1+1"
```

If the plugin no longer registers post-upgrade, re-run install.sh.
