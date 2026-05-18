// ds-thinking-fix — claude-code-router (CCR) custom transformer.
//
// Fixes DeepSeek V4-Pro HTTP 400:
//   "The `reasoning_content` in the thinking mode must be passed back to the API."
//
// Root cause: CCR's anthropic→openai transformer puts the prior turn's
// thinking content on `message.thinking = { content, signature }` of
// assistant messages in the outbound request body. DeepSeek doesn't
// recognise that field — in thinking mode it requires a top-level
// `message.reasoning_content` string on each assistant turn instead.
// The bundled `deepseek` transformer caps max_tokens but does not bridge
// these two field names.
//
// This plugin must be listed AFTER `deepseek` in the chain. For each
// assistant message in the outgoing request, it copies
// `message.thinking.content` → `message.reasoning_content` (when the
// destination field is empty) and strips the `thinking` field that
// DeepSeek would otherwise ignore.
//
// CCR plugin contract (verified against claude-code-router 1.x):
//   - module.exports must be a class
//   - instance is created with `new T(options)` where options comes from
//     the `transformers[].options` field in config.json
//   - instance must have a `name` string property (used as the registry
//     key referenced from `transformer.use` arrays)
//   - optional `async transformRequestIn(req, ctx?)` runs on the OpenAI-
//     format request before it goes out to the provider
//   - optional `async transformResponseOut(res)` runs on the provider's
//     response on the way back

class DsThinkingFix {
  constructor(options) {
    this.name = "ds-thinking-fix";
    this.options = options || {};
  }

  async transformRequestIn(req) {
    if (Array.isArray(req?.messages)) {
      for (const m of req.messages) {
        if (m && m.role === "assistant" && m.thinking) {
          if (m.thinking.content && !m.reasoning_content) {
            m.reasoning_content = m.thinking.content;
          }
          delete m.thinking;
        }
      }
    }
    return req;
  }
}

module.exports = DsThinkingFix;
