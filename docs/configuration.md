# Configuration — ruby_llm-ollama_native

How to point the `:ollama_native` provider at a local Ollama daemon, and
which settings exist. The frozen decisions behind this document are
`CONTRACT.md` sections 3.8 and 3.12. Fake values only; no real keys,
hosts, or client data appear anywhere in this gem.

## Settings

| Setting | Required? | Meaning |
|---|---|---|
| `ollama_native_api_base` | Yes | Bare Ollama origin, e.g. `http://localhost:11434`. No path suffix. |
| `ollama_native_api_key` | No | Sent as `Authorization: Bearer <key>` only when set. A local daemon needs none. |
| `ollama_native_protocol` | Synthetic | Created by `Provider.register`. Only `:native` is valid; any other value raises via `fetch_protocol`. |

```ruby
require 'ruby_llm/providers/ollama_native'

RubyLLM.configure do |config|
  config.ollama_native_api_base = ENV.fetch('OLLAMA_NATIVE_API_BASE', 'http://localhost:11434')
  config.ollama_native_api_key = ENV.fetch('OLLAMA_NATIVE_API_KEY', nil)
end
```

In specs, the shared `'with configured RubyLLM'` context reads the same
two environment variables with defaults `'http://localhost:11434'` and
the test key `'test'`, and disables retries. Those are test defaults,
not gem behaviour: production code should set the base explicitly and
leave the key unset for a local daemon.

## Base validation

`api_base` is built with `configured_api_base` (example
`http://localhost:11434`, rejected suffix `/v1`):

- An unset base raises `ConfigurationError` at provider construction.
  There is no implicit default.
- A value that does not start with `http://` or `https://` raises
  `ConfigurationError`.
- A value ending in `/v1` raises `ConfigurationError` naming the
  setting and the bare-origin example. The `/v1` base belongs to the
  separate `:ollama` provider and must never be silently reinterpreted
  as native (upstream issue #581: `:ollama` intentionally targets the
  OpenAI-compatible dialect).

## Headers

`headers` returns `{}` when no key is set, else
`{'Authorization' => "Bearer #{key}"}`. No other headers are set by the
provider. A local daemon needs no key.

## Provider identity

- Slug `:ollama_native`; class `RubyLLM::Providers::OllamaNative`;
  protocol `:native`, class `Native < RubyLLM::Protocol` directly. No
  other protocol is registered, and there is no `protocol_for` /
  `resolve_protocol` override: the single protocol is the default for
  every operation.
- `local?` is `true`; `assume_models_exist?` is `true`. The catalog is
  dynamic (Slice 4): only models pulled into the daemon exist, read
  live from `/api/tags` and `/api/show`. `models.json`, when generated
  by `bundle exec rake models`, is a snapshot, not a source of truth.
- No batch, file, cache, or judgment protocol is registered.
- Error handling needs no override: the base `parse_error` /
  `parse_error_body` / `error_part_message` already return the native
  String `error` verbatim (e.g. HTTP 404
  `{"error": "model 'no-such-model-xyz' not found"}`), and
  `parse_error_code` returns `nil` for it. `parse_unsupported_parameter`
  is not overridden.

## Provider options

Sampling, residency, and logging controls are **not** top-level
RubyLLM concepts here. Pass them through `with_provider_options`,
nested exactly as the native payload nests them; the base `render`
deep-merges them after `render_payload`. A top-level key with one of
these names lands at the top level of the payload and is caller error;
the protocol does not relocate it.

| Native field | Pass as | Notes |
|---|---|---|
| `options.temperature`, `options.num_predict` | Set by `temperature:` / `max_output_tokens:` on the chat call | The only sampling keys `render_payload` sets itself. |
| Any other `options` key (`num_ctx`, `top_p`, `top_k`, `seed`, `repeat_penalty`, `min_p`, `logprobs`, …) | `with_provider_options(options: { num_ctx: 4096 })` | Accepted without error in the spike probe; acceptance is **not** proof the value took effect — `num_ctx` has no echo field and its effect is unproven (open question, Slice 1/2). |
| `keep_alive` (top level) | `with_provider_options(keep_alive: '5m')` | No default is set by the gem. `"5m"` was accepted in the spike probe. Whether a default should exist is an open question (Slice 1), to be decided with a before/after latency measurement. |
| `think` | Prefer `with_thinking`; provider-options `think:` honoured by deep-merge, not the API | Thinking goes through `with_thinking` / `render_think`. A `think:` passed through provider options is honoured at the wire level by the base deep-merge; combining it with `thinking:` lets the deep-merged value win; that collision is caller error. |

`logprobs` is an `options`-nested key only; a top-level `logprobs`
provider option is misplaced and is not relocated. Nothing in the
current consumers reads logprobs.

## Rejected options

| Operation | `rejected_options` returns | Enforcement point |
|---|---|---|
| `:embed` | `%i[task_type title]` | `Provider#embed` via `reject_options` |
| `:chat` / `:complete` | `[]` | Tool-choice restrictions are enforced by `validate_tool_prefs!` in `render_payload` (Slice 3), not here |
| `:paint`, `:transcribe`, `:upload` | `[]` (base default) | Operations unsupported; the base `reject_options` call sites never reach a native implementation |
| All others | `[]` (base default) | — |

Embed `dimensions:` is passed through in `render_embedding_payload` (Slice 4, amendment I12),
not in `rejected_options`, because the provider never passes it to
`reject_options`. Do not add entries to `rejected_options` without a
contract amendment naming the enforcement call site.

## What is not configured here

- **Ollama Cloud.** Out of scope. Cloud models are served behind the
  OpenAI-compatible layer under the separate `:ollama_cloud` provider.
  This gem must not claim cloud coverage or special-case cloud ids.
- **Retries, timeouts, logging.** Global RubyLLM configuration, not
  provider settings; this gem adds none.
- **Model defaults.** None. Every call names its model (or relies on
  RubyLLM's own default-model machinery); the provider adds no default
  model id.
