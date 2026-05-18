// ds-thinking-fix — claude-code-router (CCR) custom transformer.
//
// Fixes DeepSeek V4-Pro HTTP 400:
//   "The `reasoning_content` in the thinking mode must be passed back to the API."
//
// In thinking mode, DeepSeek requires every assistant message in the
// request history to carry its prior `reasoning_content` so the model can
// continue the chain. CCR converts thinking content into Anthropic-shaped
// blocks for CC, but on the way BACK out to DeepSeek it doesn't restore
// the `reasoning_content` field. This plugin does that conversion.
//
// Two shapes we have to handle (the order in which CCR transformer
// chain hands us the request varies by code path):
//
//   Shape A (post anthropic→openai conversion):
//     {
//       role: "assistant",
//       content: "<text only>",
//       thinking: { content: "<reasoning text>", signature: "<sig>" },
//       tool_calls: [...]
//     }
//
//   Shape B (Anthropic-native, content is a block array):
//     {
//       role: "assistant",
//       content: [
//         { type: "thinking", thinking: "<reasoning text>", signature: "..." },
//         { type: "text", text: "<spoken text>" },
//         { type: "tool_use", id: "...", name: "...", input: {...} }
//       ]
//     }
//
// In both cases we extract the reasoning string, set it as
// `m.reasoning_content`, and strip the thinking blocks so DeepSeek
// doesn't see an unknown field. Idempotent.

class DsThinkingFix {
  constructor(options) {
    this.name = "ds-thinking-fix";
    this.options = options || {};
  }

  static extractReasoning(m) {
    let parts = [];

    // Shape A: m.thinking = { content, signature }
    if (m.thinking) {
      if (m.thinking.content) parts.push(String(m.thinking.content));
      delete m.thinking;
    }

    // Shape B: thinking blocks inside m.content array
    if (Array.isArray(m.content)) {
      const keep = [];
      for (const block of m.content) {
        if (block && typeof block === "object" && block.type === "thinking") {
          const text = block.thinking || block.text || block.content || "";
          if (text) parts.push(String(text));
        } else {
          keep.push(block);
        }
      }
      if (keep.length !== m.content.length) {
        // Some thinking blocks were removed. Replace content.
        if (keep.length === 0) {
          // Empty content — DeepSeek prefers an empty string over null.
          m.content = "";
        } else if (keep.length === 1 && keep[0]?.type === "text") {
          // Collapse single text block back to a plain string for DeepSeek.
          m.content = keep[0].text || "";
        } else {
          m.content = keep;
        }
      }
    }

    return parts.join("\n\n");
  }

  async transformRequestIn(req) {
    if (!Array.isArray(req?.messages)) return req;

    for (const m of req.messages) {
      if (!m || m.role !== "assistant") continue;

      const reasoning = DsThinkingFix.extractReasoning(m);

      // Only set reasoning_content when it isn't already populated, so
      // we never clobber an existing value (e.g. round-trip from a prior
      // request that already had reasoning_content).
      if (reasoning && !m.reasoning_content) {
        m.reasoning_content = reasoning;
      }

      // Always-backfill: in thinking mode DS rejects assistant turns
      // without reasoning_content. The signals for "is this thinking
      // mode" (req.thinking, req.reasoning, req.enable_thinking) are
      // unreliable — observed: req.reasoning.enabled=false but DS still
      // demands the field. Setting an empty string is harmless when
      // thinking is off (DS ignores it) and required when it's on.
      if (!("reasoning_content" in m)) {
        m.reasoning_content = "";
      }
    }

    return req;
  }
}

module.exports = DsThinkingFix;
