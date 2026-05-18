#!/usr/bin/env bash
# tests/smoke.sh — non-live smoke test for the artefacts written by install.sh.
#
# Assumes install.sh has already run with `CC_DS_NO_SMOKE=1` and that
# CC_DS_PREFIX points at the test directory. Does NOT make any live DS API
# calls — that's left for the user's own first `claude` invocation.
set -euo pipefail

PREFIX="${CC_DS_PREFIX:-$HOME/.claude-code-router}"

fail=0
check() {
    local label="$1"; shift
    if "$@" >/dev/null 2>&1; then
        printf '  ✓ %s\n' "$label"
    else
        printf '  ✗ %s\n' "$label"
        fail=$((fail + 1))
    fi
}

echo "── artefact presence ──"
check "plugin file present"   test -f "$PREFIX/plugins/ds-thinking-fix.js"
check "settings file present" test -f "$PREFIX/cc-ds.settings.json"
check "CCR config present"    test -f "$PREFIX/config.json"

echo
echo "── plugin file syntax ──"
check "plugin is valid JS" node --check "$PREFIX/plugins/ds-thinking-fix.js"

echo
echo "── plugin behaviour: thinking → reasoning_content ──"
cat >/tmp/ds-thinking-fix-roundtrip-test.js <<JSEOF
"use strict";
const T = require("$PREFIX/plugins/ds-thinking-fix.js");
const inst = new T();

(async () => {
    // Case 1: assistant with thinking.content gets rewritten.
    let req = {
        messages: [
            { role: "user", content: "hi" },
            {
                role: "assistant",
                content: "hello",
                thinking: { content: "let me think...", signature: "sig" },
            },
        ],
    };
    await inst.transformRequestIn(req);
    const m = req.messages[1];
    if (m.thinking !== undefined) {
        console.error("FAIL: thinking field not stripped");
        process.exit(1);
    }
    if (m.reasoning_content !== "let me think...") {
        console.error("FAIL: reasoning_content not set, got:", m.reasoning_content);
        process.exit(1);
    }

    // Case 2: assistant WITHOUT thinking left alone.
    req = {
        messages: [{ role: "assistant", content: "hi", reasoning_content: "preserved" }],
    };
    await inst.transformRequestIn(req);
    if (req.messages[0].reasoning_content !== "preserved") {
        console.error("FAIL: existing reasoning_content was clobbered");
        process.exit(1);
    }

    // Case 3: user messages untouched.
    req = { messages: [{ role: "user", content: "hi", thinking: { content: "ignored" } }] };
    await inst.transformRequestIn(req);
    // Plugin only rewrites assistant — user.thinking stays (DS will ignore it anyway).
    if (req.messages[0].thinking === undefined) {
        console.error("FAIL: user.thinking was touched");
        process.exit(1);
    }

    console.log("ok: 3/3 plugin cases pass");
})();
JSEOF
check "plugin round-trips correctly" node /tmp/ds-thinking-fix-roundtrip-test.js
rm -f /tmp/ds-thinking-fix-roundtrip-test.js

echo
echo "── config sanity ──"
check "config references our plugin by name" \
    grep -q '"ds-thinking-fix"' "$PREFIX/config.json"
check "config lists deepseek-v4-pro" \
    grep -q '"deepseek-v4-pro"' "$PREFIX/config.json"
check "settings contains apiKeyHelper" \
    grep -q '"apiKeyHelper"' "$PREFIX/cc-ds.settings.json"
check "settings contains 127.0.0.1:3456" \
    grep -q '127.0.0.1:3456' "$PREFIX/cc-ds.settings.json"

echo
if [ "$fail" -eq 0 ]; then
    echo "✓ smoke OK"
    exit 0
else
    echo "✗ smoke failed: $fail check(s)"
    exit 1
fi
