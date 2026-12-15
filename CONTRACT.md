# CONTRACT.md — ruby_llm-ollama_native

Status: FROZEN at Step 0 (15 Dec 2026). This contract is the single source of
truth for the five build slices. A slice must not change a frozen decision in
this file, a shared file, or another slice's file without coordinator
approval recorded as an amendment here. If implementation evidence
contradicts a frozen decision, stop, record the evidence, and ask the
coordinator — do not silently improvise the slug, the base URL, the protocol
superclass, or any wire shape.

Scope: a community provider gem for RubyLLM `~> 2.2` that speaks Ollama's
native `/api` surface only. Slug `:ollama_native`, protocol `:native`,
class `RubyLLM::Providers::OllamaNative::Native`, subclassing
`RubyLLM::Protocol` directly. It never speaks the OpenAI-compatible `/v1`
dialect, never falls back to `/v1` for any operation, and never contacts
Ollama Cloud. No push, publish, pull request, issue, or maintainer contact
is authorised by Step 0. No real client data and no secrets are used
anywhere in this gem; fake data only.

## Sources and how line numbers are cited

Two sources are authoritative, and they are not the same revision:

1. The spike report `SPIKE-OLLAMA-NATIVE.md` (420 lines, spike clone branch
   `spike/ollama-native-recon` @ `4cfdbb2b5b64141010579cba8c55e6cae6c1a779`,
   Ollama 0.40.21, model `gemma4:12b-mlx`). It is the evidence for every wire
   shape in section 3. Its architecture line numbers are for the clone HEAD
   (`provider.rb` 907 lines, `protocol.rb` 893 lines) and are NOT used here.
2. The installed gem `ruby_llm 2.2.3` at
   `/Users/sherm/.rbenv/versions/3.3.9/lib/ruby/gems/3.3.0/gems/ruby_llm-2.2.3`
   (`provider.rb` 882 lines, `protocol.rb` 862 lines). Every seam signature
   in section 2 cites a 2.2.3 file and line number. The gem source is
   read-only: never modify it, and never execute code from it beyond the
   provider-gem generator.

Where the spike report and 2.2.3 disagree, section 2 and the appendix record
the disagreement and the frozen resolution. The spike's claim that
`parse_tool_calls(parse_arguments: true)` would double-parse a Hash argument
is one such case: in 2.2.3 `ToolCall.parse_arguments` already passes a Hash
through unchanged (`lib/ruby_llm/tool_call.rb:57`), so Slice 3 must verify
behaviour in a unit spec rather than assume a double-parse failure.

## 1. File-ownership matrix

No file is owned by two slices. A slice creates only the files listed for
it, edits only its own files, and never edits a shared or coordinator-owned
file without coordinator approval. New files outside
`lib/ruby_llm/providers/ollama_native*` need coordinator approval first: the
Archspec component (`Archspec.rb`) covers exactly
`lib/ruby_llm/providers/ollama_native.rb` and
`lib/ruby_llm/providers/ollama_native/**/*.rb` under namespace
`RubyLLM::Providers::OllamaNative`, and the require chain starts at
`lib/ruby_llm/providers/ollama_native.rb` (the generator's `require_path`).

### Slice 1 — Core (chat payload, response parsing, provider, assembly)

- `lib/ruby_llm/providers/ollama_native.rb` — provider class, `protocol
  :native`, `api_base`, `headers`, configuration, `local?`,
  `assume_models_exist?`, `Provider.register`.
- `lib/ruby_llm/providers/ollama_native/protocol.rb` — `Native` class,
  the `include` assembly (order frozen: Chat, Streaming, Tools, Models,
  Media, Tokenization), and `rejected_options`. No other slice edits this
  file; the includes are already wired in Step 0.
- `lib/ruby_llm/providers/ollama_native/chat.rb` — `completion_url`,
  `render_payload`, `parse_completion_body`, `parse_completion_usage`,
  `normalize_finish_reason`, `FINISH_REASONS`.
- `spec/ruby_llm/providers/ollama_native_spec.rb` — the Step 0 smoke spec.
  Slice 1 owns its registration and configuration examples. Other slices
  may update ONLY the examples asserting their own seams, in the same
  change that implements those seams, after this contract is amended.
- `spec/ruby_llm/chat_spec.rb` — scaffold live chat spec (matrix empty in
  Step 0; Slice 1 populates `CHAT_MODELS` when chat lands).
- `spec/support/rubyllm_configuration.rb`, `spec/support/vcr_configuration.rb`
  — shared RSpec configuration for all slices.

### Slice 2 — Streaming + thinking

- `lib/ruby_llm/providers/ollama_native/streaming.rb` — `stream_url`,
  `build_chunk`, `stream_events` (NDJSON reader), `render_think`.
- `spec/ruby_llm/providers/ollama_native_streaming_spec.rb` — does not
  exist in Step 0; Slice 2 creates it (stubbed-HTTP unit specs).
- `spec/ruby_llm/chat_streaming_spec.rb` — scaffold live streaming spec
  (matrix empty in Step 0; Slice 2 populates it when streaming lands).

### Slice 3 — Tools + structured output

- `lib/ruby_llm/providers/ollama_native/tools.rb` — `tool_for`,
  `render_tool_calls`, `parse_tool_calls`, `parse_tool_call`,
  `build_tool_choice`, `render_tool_approval_response`,
  `validate_tool_prefs!`, `render_schema`.
- `spec/ruby_llm/providers/ollama_native_tools_spec.rb` — does not exist
  in Step 0; Slice 3 creates it.
- `spec/ruby_llm/chat_tools_spec.rb`, `spec/ruby_llm/chat_schema_spec.rb`
  — scaffold live specs (matrices empty in Step 0; Slice 3 populates them).

### Slice 4 — Models + embeddings

- `lib/ruby_llm/providers/ollama_native/models.rb` — `models_url`,
  `parse_list_models_response`, `show_model`, `fetch_show` (see section 3),
  `model_capabilities`, `CAPABILITY_MAP`, `embedding_url`,
  `render_embedding_payload`, `parse_embedding_response`,
  `embedding_media?`, `media_embedding_input`, plus the `list_models`
  override when it lands (no `list_models` stub exists in Step 0; the base
  orchestration reports it unsupported until then).
- `spec/support/models.rb` — operation matrices (`CHAT_MODELS`,
  `EMBEDDING_MODELS`, and the rest). Slice 4 owns the file; other slices
  populate only their own operation's matrix, in the change that lands
  that operation.
- `spec/ruby_llm/models_spec.rb` — scaffold spec (dynamic-models
  assertion; Slice 4 extends it when the catalog lands).
- `spec/ruby_llm/embedding_spec.rb` — scaffold live embedding spec
  (matrix empty in Step 0; Slice 4 populates it after the section 6 embed
  probe).
- `spec/ruby_llm/providers/ollama_native_models_spec.rb`,
  `spec/ruby_llm/providers/ollama_native_embedding_spec.rb` — do not exist
  in Step 0; Slice 4 creates them.
- `models.json` — generated only, by `bundle exec rake models`, after
  `list_models` lands. Never hand-write it.

### Slice 5 — Media + tokenize + unsupported + docs

- `lib/ruby_llm/providers/ollama_native/media.rb` — `render_role`,
  `render_message`, `render_content`, `supported_attachment?`.
- `lib/ruby_llm/providers/ollama_native/tokenization.rb` —
  `render_count_tokens_payload`, `count_tokens_url`,
  `parse_count_tokens_response`, `render_tokenization_payload`,
  `tokenization_url`, `parse_tokenization_response`.
- `spec/ruby_llm/providers/ollama_native_media_spec.rb`,
  `spec/ruby_llm/providers/ollama_native_tokenize_spec.rb` — do not exist
  in Step 0; Slice 5 creates them.
- `spec/ruby_llm/image_spec.rb`, `spec/ruby_llm/speech_spec.rb`,
  `spec/ruby_llm/video_spec.rb`, `spec/ruby_llm/moderation_spec.rb`,
  `spec/ruby_llm/rerank_spec.rb` — scaffold live specs for operations with
  no native endpoint. Slice 5 deletes them (and their matrices in
  `spec/support/models.rb`) in one coordinator-approved change, rather
  than leaving empty-matrix files that imply support.
- `README.md`, `CHANGELOG.md` — Slice 5 owns later updates. Step 0 wrote
  stubs pointing at this contract.

### Shared files (coordinator approval required for any edit)

- `CONTRACT.md` itself.
- `spec/spec_helper.rb` (generator's RSpec/VCR/WebMock setup).
- The gemspec `ruby_llm-ollama_native.gemspec`, including the version:
  version `0.1.0`, dependency `ruby_llm ~> 2.2`. There is no separate
  version file in Step 0; do not introduce one without coordinator
  approval. The gemspec `files` list must keep `CONTRACT.md` and
  `CHANGELOG.md` in the shipped gem.

### Coordinator-owned scaffold files (slices do not edit)

`Gemfile`, `Gemfile.lock`, `Rakefile`, `.rubocop.yml`, `.rspec`,
`.gitignore`, `.overcommit.yml`, `.flayignore`, `Archspec.rb`,
`bin/setup`, `bin/console`, `LICENSE`, `.github/workflows/*.yml`.
The generator's `.env` (an `op read` placeholder, no secret) was removed
in Step 0; `spec_helper.rb` loads dotenv only if a `.env` exists. The
`Gemfile.lock` produced by the generator's `bundle install` is committed;
do not hand-edit it.

### Skeleton stub rule

In Step 0 every seam in section 2 raises
`NotImplementedError, "#{self.class} must implement #<name>"`, matching the
base class's abstract message format (`protocol.rb:64-68`). The only
implemented code in the skeleton is pure frozen data and predicates:
`FINISH_REASONS`, `CAPABILITY_MAP`, `model_capabilities`,
`embedding_media?`, `supported_attachment?`, and `rejected_options`.
When a slice implements a seam it replaces the whole stub with the real
method; it must not leave a stub that swallows arguments or returns a
placeholder value. Operation-level methods (`embed`, `count_tokens`,
`tokenize`, `compact`, `list_models`, `render`, `complete`) are NOT
overridden in the skeleton: the base orchestration plus
`UnsupportedOperations` converts their seam failures into
`RubyLLM::Error` (section 4), which is also the final behaviour for
operations that stay unsupported.

## 2. Frozen seam signatures (ruby_llm 2.2.3)

Signatures are copied from the 2.2.3 sources named. "Returns" is the
contract type the implementing slice must honour. The base class's
`abstract` declarations (`protocol.rb:64-88`) define each seam with a
wildcard (`*_args, **_opts`); the wildcard is NOT the frozen signature.
The frozen signature for each seam is the concrete signature used by the
dialect examples below. A slice must not change a signature, add a
required parameter, or change a return type without a contract amendment.

### 2.1 Protocol base — `lib/ruby_llm/protocol.rb` (862 lines)

Abstract seams declared at lines 72-88. The subset this gem implements is
listed in sections 2.3-2.6; the rest stay abstract and therefore
unsupported (section 4). The abstract list, for reference:

- Line 72: `render_payload`, `completion_url`, `parse_completion_body`
- Line 73: `render_tool_approval_response`
- Line 74: `models_url`, `parse_list_models_response`
- Line 75: `render_embedding_payload`, `embedding_url`, `parse_embedding_response`
- Line 76: `render_moderation_payload`, `moderation_url`, `parse_moderation_response`
- Line 77: `render_image_payload`, `images_url`, `parse_image_response`
- Line 78: `render_video_payload`, `video_url`, `parse_video_job`
- Line 79: `video_job_url`, `parse_video_job_status`, `download_video`
- Line 80: `render_speech_payload`, `speech_url`, `parse_speech_response`
- Line 81: `render_transcription_payload`, `transcription_url`, `parse_transcription_response`
- Line 82: `render_ocr_payload`, `ocr_url`, `parse_ocr_response`
- Line 83: `render_rerank_payload`, `rerank_url`, `parse_rerank_response`
- Line 84: `render_judgment_payload`, `judgment_url`, `parse_judgment_response`
- Line 85: `render_count_tokens_payload`, `count_tokens_url`, `parse_count_tokens_response`
- Line 86: `render_tokenization_payload`, `tokenization_url`, `parse_tokenization_response`
- Line 87: `render_compaction_payload`, `compaction_url`, `parse_compaction_response`
- Line 88: `render_cache_payload`, `render_cache_update_payload`, `caches_url`, `cache_url`, `parse_cache_response`

Base orchestration signatures a slice must call through, not replace:

- `initialize(provider, model = nil)` — line 90. The protocol borrows the
  provider's Faraday connection (`@connection`); subclasses never build
  HTTP clients themselves.
- `rejected_options(_operation)` — line 106. Returns `[]` by default.
  `reject_options(operation, **options)` — line 110 — raises
  `ArgumentError, "#{@provider.name} #{operation} does not accept
  #{rejected.join(', ')}"` for the intersection with the given keys.
- `tool_approval_response(tool_call, approved:, note: nil)` — line 117.
  Returns a `Message`; calls `render_tool_approval_response(tool_call,
  approved:, note:)` (Slice 3).
- `complete(messages, tools:, temperature:, provider_options: {}, headers: {},
  schema: nil, thinking: nil, max_output_tokens: nil, citations: false,
  caching: nil, tool_prefs: nil, before_request: [], usage_recorder: nil,
  progress_recorder: nil, provider_tools: [], compaction: nil, end_user: nil, &)`
  — line 123. Returns a `Message`, or streams `Chunk`s to the block.
  `complete_request(payload, headers, usage_recorder: nil, **)` — line 138
  — rescues `NotImplementedError` into
  `Error, "#{@provider.name} doesn't support chat"` (lines 159-165).
- `render(messages, tools:, temperature:, provider_options: {}, schema: nil,
  thinking: nil, max_output_tokens: nil, citations: false, caching: nil,
  tool_prefs: nil, before_request: [], stream: false, provider_tools: [],
  compaction: nil, end_user: nil)` — line 172. Returns a payload `Hash`.
  It calls `render_payload(messages, tools:, tool_prefs:, temperature:,
  max_output_tokens:, model:, stream:, schema:, thinking:, citations:,
  caching:)` (lines 179-188), then `apply_end_user` / `apply_compaction`
  (base defaults drop with a debug log, lines 234/253), then deep-merges
  `provider_options`, applies provider tools / tool search / before-request
  hooks. Slices implement `render_payload`; they never reimplement `render`.
- `count_tokens(messages, tools:, tool_prefs: nil, thinking: nil, schema: nil,
  citations: false, caching: nil)` — line 274. Calls
  `render_count_tokens_payload(messages, tools:, tool_prefs:, model:,
  schema:, thinking:, citations:, caching:)` and
  `parse_count_tokens_response`.
- `list_models` — line 291, no arguments. Calls `models_url` and
  `parse_list_models_response(response, @provider.slug)`.
- `tokenize(text, model:)` — line 296. Calls
  `render_tokenization_payload(text, model:)`, `tokenization_url`,
  `parse_tokenization_response(response, model:)`.
- `compact(messages, headers: {}, before_request: [], usage_recorder: nil)`
  — line 302.
- `embed(text, model:, dimensions:, task_type: nil, title: nil, with: nil,
  provider_options: {})` — line 315. Raises `UnsupportedAttachmentError`
  for attachments when `embedding_media?` is false; otherwise calls
  `render_embedding_payload` / `embedding_url(model:)` /
  `parse_embedding_response(response, model:, text:)`.
  `render_embedding(text, model:, dimensions: nil, task_type: nil, title: nil,
  provider_options: {})` — line 331.
- `parse_error(response)` — line 553, delegates to the provider.
  `parse_error_code(response)` — line 561, delegates to the provider.
- `sync_response(payload, additional_headers = {})` — line 843.
  `parse_completion_response(response)` — line 850; raises `Error` on an
  empty body or a missing message, and calls
  `parse_completion_body(body, raw: response)`.
- Unsupported-operation conversion —
  `lib/ruby_llm/protocol/unsupported_operations.rb:9-38`: `render`,
  `count_tokens`, `tokenize`, `compact`, `list_models`, `embed`, `moderate`,
  `paint`, `animate_later`, `find_video_job`, `refresh_video_job`, `speak`,
  `transcribe`, `ocr`, `rerank`, `judge`, `cache_content`, `find_cache`,
  `delete_cache`, `extend_cache` rescue `NotImplementedError` into
  `Error, "#{@provider.name} doesn't support #{label}"`. Labels:
  `render`/`complete` path: "chat"; `count_tokens`: "token counting";
  `tokenize`: "text tokenization"; `compact`: "manual compaction";
  `list_models`: "model listing"; `embed`: "embeddings";
  `moderate`: "moderation"; `paint`: "image generation";
  `animate_later`/`find_video_job`/`refresh_video_job`: "video generation";
  `speak`: "speech generation"; `transcribe`: "transcription";
  `ocr`: "OCR"; `rerank`: "reranking"; `judge`: "judgments";
  cache operations: "explicit content caching".
- Streaming orchestration —
  `lib/ruby_llm/protocol/streaming.rb`: `stream_response(payload,
  additional_headers = {}, &block)` — line 58 — uses `StreamAccumulator`,
  calls `stream_events(stream_url, payload, additional_headers)`, calls
  `build_chunk(data)` per event, yields each `Chunk`, and returns the
  accumulated `Message`. `stream_events(url, payload, additional_headers
  = {}, &handler)` — line 88 — posts with `on_data` and parses SSE events
  via `Transport::EventStreamParser`. The base `stream_response` is
  inherited unchanged; Slice 2 overrides only `stream_events`,
  `stream_url`, and `build_chunk`. `stream_url` and `build_chunk` are NOT
  defined in the base class at all: every dialect defines them, and this
  gem must too (section 2.4).

### 2.2 Provider base — `lib/ruby_llm/provider.rb` (882 lines)

- `initialize(config)` — line 52; calls `ensure_configured!` and builds
  `Transport::Connection`.
- `api_base` — line 66; base raises `NotImplementedError`. This gem
  implements it with `configured_api_base` (section 3.12).
- `headers` — line 77; base returns `{}`.
- `slug` — line 96; `protocol_for(_model, **)` — line 136, returns the
  default protocol; `complete(...)` — line 140; `compact(...)` — line 180;
  `render(...)` — line 186; `count_tokens(...)` — line 209;
  `list_models` — line 336; `tokenize(text, model:)` — line 340;
  `embed(text, model:, dimensions:, task_type: nil, title: nil, with: nil,
  provider_options: {})` — line 345 — calls
  `protocol.reject_options(:embed, task_type:, title:)` before delegating
  (lines 346-348); `moderate` — line 356; `paint` — line 371;
  `animate_later` — line 377; `speak` — line 389; `transcribe` — line 396;
  `ocr` — line 417; `rerank` — line 422; `judge` — line 427;
  `cache_content`/`find_cache`/`delete_cache`/`extend_cache` — lines 442-457.
  This gem overrides none of these except through its protocol; in
  particular it defines no `protocol_for` / `resolve_protocol` override.
- `parse_error(response)` — line 492: parses the body; a `Hash` body yields
  `error_part_message(body)`, an `Array` body joins its parts' messages,
  anything else is returned as-is.
- `parse_error_code(response)` — line 517: reads `code`/`status`/`type`
  under a `Hash` `error`, else top-level `code`/`type`, keeping only values
  matching `Error::ERROR_CODE`. A String `error` yields no code (`nil`).
- `parse_error_body(response)` — line 832: returns `nil` for a nil/empty
  body, else `try_parse_json(body)`.
- `error_part_message(part)` — lines 839-848: a non-`Hash` part is
  returned as a String; a `Hash` part returns `part['error']` directly
  when it is a String (the native envelope), else the first String among
  the `error`/`part`/`detail` `message` fields, else a validation-detail
  message.
- Class methods: `protocol(name, protocol_class, batches: nil)` — line 645
  (first registered protocol becomes the default); `register(name,
  provider_class, models: nil)` — line 685 (stamps the slug, registers
  configuration accessors for `configuration_options` plus
  `:"#{name}_protocol"`); `configuration_requirements` — line 596,
  returns `[]` by default; `configuration_options` — line 608, returns `[]`
  by default; `local?` — line 615, returns `false` by default;
  `assume_models_exist?` — line 625, returns `false` by default.
- `configured_api_base(setting, default = nil, example: default, endpoints: nil)`
  — line 810: returns the configured value (or `default`) when it starts
  with `http://` or `https://` and does not end in one of `endpoints`;
  otherwise raises `ConfigurationError` naming the setting and the example.

### 2.3 Slice 1 — chat

Modelled on `Protocols::ChatCompletions::Chat`
(`lib/ruby_llm/protocols/chat_completions/chat.rb`) and
`Protocols::Anthropic::Chat`
(`lib/ruby_llm/protocols/anthropic/chat.rb`). This gem subclasses neither.

- `completion_url` — no arguments, returns a `String` (relative path).
  ChatCompletions line 25, Anthropic line 35. Frozen value: `'api/chat'`
  (section 3.1). Skeleton stub raises; Slice 1 returns the frozen value.
- `render_payload(messages, tools:, temperature:, model:, stream: false,
  max_output_tokens: nil, schema: nil, thinking: nil, citations: false,
  caching: nil, tool_prefs: nil)` — returns a payload `Hash` with Symbol
  keys. ChatCompletions lines 88-89, Anthropic lines 39-40. `messages` is
  an `Array` of `RubyLLM::Message`; `tools` is the tools `Hash` passed by
  the base `render`/`complete` path; `model` is the `RubyLLM::Model`;
  `thinking` is a resolved `Thinking::Config` or `nil`; `schema` is the
  schema `Hash` (`{name:, schema:, strict:}`) or `nil`.
- `parse_completion_body(data, raw:)` — returns a `RubyLLM::Message`.
  ChatCompletions line 139, Anthropic line 271. `data` is the parsed
  response `Hash` with String keys; `raw` is the Faraday response.
- `parse_completion_usage(data)` — returns a `Hash` of `Message` usage
  kwargs: `{input_tokens:, output_tokens:, cache_read_tokens:,
  cache_write_tokens:, thinking_tokens:, server_tool_use:,
  reported_cost:}`. Modelled on ChatCompletions `parse_completion_usage`
  (line 168) and its helpers `input_tokens(usage)` (line 200),
  `output_tokens(usage)` (line 209), `cache_read_tokens(usage)`
  (line 228), `cache_write_tokens(usage)` (line 232),
  `thinking_tokens(usage)` (line 241). The native version takes the whole
  response body (`data`), not a nested `usage` object, because the native
  body has no `usage` object (section 3.3).
- `normalize_finish_reason(reason)` — takes a `String`/`nil` wire reason,
  returns a `Symbol`/`nil`. Modelled on ChatCompletions lines 55-58:
  `finish_reasons.fetch(reason.to_s) { reason.to_s.downcase.to_sym }`,
  returning `nil` for `nil`.
- `FINISH_REASONS` — frozen constant: `{'stop' => :stop}`. Only `'stop'`
  is proven by the spike (cells A/B/D/E, `done_reason: "stop"`). Other
  `done_reason` values fall through to the downcased-Symbol fallback;
  Slice 1 must not invent mappings for unobserved reasons.

### 2.4 Slice 2 — streaming and thinking

Modelled on `Protocols::ChatCompletions::Streaming`
(`lib/ruby_llm/protocols/chat_completions/streaming.rb`) and
`Protocols::Anthropic::Streaming`
(`lib/ruby_llm/protocols/anthropic/streaming.rb`).

- `stream_url` — no arguments, returns a `String`. ChatCompletions line 22
  (returns `completion_url`), Anthropic line 31. Frozen value: the same
  `'api/chat'` as `completion_url`, via `completion_url` (section 3.2).
- `build_chunk(data)` — one argument, a parsed NDJSON line `Hash` with
  String keys; returns a `RubyLLM::Chunk`. ChatCompletions line 31,
  Anthropic line 35. `Chunk` is a `Message` subclass
  (`lib/ruby_llm/chunk.rb:27`); its constructor takes the same options
  `Hash` as `Message` (`lib/ruby_llm/message.rb:132`), including
  `role:`, `content:`, `thinking:`, `tool_calls:`, `input_tokens:`,
  `output_tokens:`, `thinking_tokens:`, `finish_reason:`, `model:`,
  `raw:`.
- `stream_events(url, payload, additional_headers = {}, &handler)` —
  returns the Faraday response; yields each parsed NDJSON line `Hash` to
  `handler`. Base signature at `protocol/streaming.rb:88`. This override
  replaces only the SSE event parsing; it must still post through the
  borrowed `@connection` with the same `on_data` / progress / failure
  plumbing the base `stream_events` uses, so retries and error handling
  keep working. The base `stream_response` is inherited, not overridden.
- `render_think(thinking, model:)` — takes a resolved `Thinking::Config`
  or `nil` and the `RubyLLM::Model`; returns `true`, `false`, a `String`
  level, or `nil` (omit the field). This helper has no 2.2.3 precedent
  with this name; its signature is frozen here. `model:` is accepted so
  Slice 2 can later consult per-model `/api/show` thinking values without
  changing the signature; in the first implementation it may be unused
  only if the unit specs say so.

### 2.5 Slice 3 — tools and structured output

Modelled on `Protocols::ChatCompletions::Tools`
(`lib/ruby_llm/protocols/chat_completions/tools.rb`).

- `tool_for(tool)` — one `RubyLLM::Tool` argument, returns a `Hash`
  tool definition. Tools line 30.
- `render_tool_calls(tool_calls)` — one argument, an `Array` of
  `RubyLLM::ToolCall` or `nil`; returns an `Array` of wire `Hash`es or
  `nil`. Tools line 47. `ToolCall` readers (`lib/ruby_llm/tool_call.rb`):
  `id`, `name`, `arguments` (`Hash`), `provider_call_id`
  (`@provider_call_id || id`, line 95), `thought_signature`.
- `parse_tool_calls(tool_calls, parse_arguments: true, response: nil,
  finish_reason: nil, stream_keys: false)` — returns a `Hash` of
  `ToolCall`s indexed by `provider_call_id` (or, when `stream_keys:` is
  true, a `Hash` keyed by stream index). Tools line 71. `ToolCall.index`
  (`tool_call.rb:18`) raises `Error` on a duplicate provider call id.
- `parse_tool_call(call, parse_arguments:, response:, finish_reason:)` —
  returns one `ToolCall`. Tools line 83. `call` is one wire tool-call
  `Hash` with String keys.
- `build_tool_choice(tool_choice)` — one argument; returns `nil` or raises
  `ArgumentError` (section 3.6). Modelled on Tools line 90, with the
  native decision that no wire choice exists.
- `render_tool_approval_response(tool_call, approved:, note: nil)` —
  returns a wire `Hash` for a tool message. Signature from the base call
  site (`protocol.rb:117-121`).
- `validate_tool_prefs!(tool_prefs)` — one argument, a `Hash` with
  `:choice` and `:calls` keys (see `Chat::TOOL_CHOICE_MODES =
  %i[auto none required]`, `lib/ruby_llm/chat.rb:40`, and
  `normalize_calls` accepting `:many`/`:one`/Integer,
  `chat.rb:3104-3112`); returns `nil` or raises `ArgumentError` (section
  3.4). Frozen here; no 2.2.3 precedent with this name.
- `render_schema(schema)` — one argument, the schema `Hash`
  (`{name:, schema:, strict:}`) or `nil`; returns a `Hash` or `String`
  for the native `format` field, or `nil` to omit it. Frozen here.

### 2.6 Slice 4 — models and embeddings

Modelled on `Protocols::ChatCompletions::Models`
(`lib/ruby_llm/protocols/chat_completions/models.rb`),
`Protocols::ChatCompletions::Embeddings`
(`lib/ruby_llm/protocols/chat_completions/embeddings.rb`), and
`Providers::Ollama::Models` / `Ollama::Embeddings`
(`lib/ruby_llm/providers/ollama/models.rb`,
`lib/ruby_llm/providers/ollama/embeddings.rb`).

- `models_url` — no arguments, returns a `String`. ChatCompletions::Models
  line 10, Ollama::Models line 15. Frozen value: `'api/tags'`.
- `parse_list_models_response(response, slug, details: {})` — returns an
  `Array` of `RubyLLM::Model`. Ollama::Models line 28 (three-argument
  form with `details:`); the base `list_models` calls the two-argument
  form, so Slice 4's `list_models` override must pass `details:`. `slug`
  is the provider slug `Symbol`; `details` maps model id to an `Array` of
  capability `String`s from `/api/show`.
- `show_model(id)` — one model-id `String` argument; returns an `Array`
  of capability `String`s, `[]` on any fetch failure (with a debug log),
  mirroring Ollama::Models lines 53-58 (which rescues `Error` and
  `Faraday::Error`).
- `fetch_show(id)` — one model-id `String` argument; returns the full
  parsed `/api/show` body `Hash`, or `{}` on failure. Frozen here so
  `list_models` can read capabilities, thinking values, and
  `model_info` from one fetch; `show_model(id)` is defined as
  `Array(fetch_show(id)['capabilities'])`.
- `model_capabilities` — no arguments, returns
  `%w[streaming structured_output]`. Ollama::Models line 19.
- `CAPABILITY_MAP` — frozen constant, copied verbatim from
  Ollama::Models lines 9-13:
  `{'tools' => 'function_calling', 'vision' => 'vision', 'thinking' => 'reasoning'}`.
- `build_capabilities(reported)` / `build_modalities(reported)` — private
  helpers taking an `Array` of native capability `String`s, mirroring
  Ollama::Models lines 60-75 (embedding models, decision models, and the
  `CAPABILITY_MAP` derivation). Return an `Array` of capability `String`s
  and a modalities `Hash` respectively.
- `embedding_url(model:)` — returns a `String`. Modelled on
  ChatCompletions::Embeddings `embedding_url(...)` (line 14, variadic);
  the native signature is narrowed to the single keyword the base
  `embed` passes (`protocol.rb:330`). Frozen value: `'api/embed'`.
- `render_embedding_payload(text, model:, dimensions:, task_type: nil,
  title: nil, with: [], provider_options: {})` — returns a payload
  `Hash`. Ollama::Embeddings line 17. `text` is a `String` or
  `Array` of `String`s; `with:` is an `Array` of `Attachment`s
  (default `[]`).
- `parse_embedding_response(response, model:, text:)` — returns a
  `RubyLLM::Embedding`. ChatCompletions::Embeddings line 26.
- `embedding_media?` — no arguments, returns `true`. Ollama::Embeddings
  line 13. Implemented in the Step 0 skeleton.
- `media_embedding_input(text, attachments)` — returns the native embed
  `input` value (`String`, `Array`, or media `Hash`). Ollama::Embeddings
  lines 23-37, including its `ArgumentError`s and
  `UnsupportedAttachmentError` for non-image/audio attachments.

### 2.7 Slice 5 — media, token counting, tokenization

Modelled on `Protocols::ChatCompletions::Media`
(`lib/ruby_llm/protocols/chat_completions/media.rb`),
`Protocols::Anthropic::Media`
(`lib/ruby_llm/protocols/anthropic/media.rb`),
`Ollama::Media` (`lib/ruby_llm/providers/ollama/media.rb`), and
`Protocols::Anthropic::Chat` count-tokens seams.

- `render_role(role)` — one `Symbol` argument, returns a `String`.
  ChatCompletions line 451 (with an OpenAI system/developer mapping this
  gem must NOT copy). Frozen: `role.to_s`, no mapping.
- `render_message(msg)` — one `RubyLLM::Message` argument, returns a wire
  `Hash` with Symbol keys. Modelled on ChatCompletions
  `render_message(msg, caching: nil)` (line 388); the native signature
  drops the `caching:` keyword because the native surface has no
  prompt-cache parameters. `Message` readers Slice 5 relies on
  (`lib/ruby_llm/message.rb`): `role`, `content`, `attachments`,
  `tool_calls`, `tool_call_id`, `provider_call_id` (line 303),
  `tool_result?` (line 299), `tool_call?` (line 293), `thinking`.
- `render_content(content, attachments = [])` — returns a `String`
  (the message text). Modelled on ChatCompletions `render_content(content,
  attachments = [])` (line 447) and Anthropic::Media
  `render_content(content, attachments = [], citations: false)` (line 14);
  the native version takes no `citations:` keyword. Attachments are
  accepted and ignored here: `render_message` extracts image data from
  `msg.attachments` itself (section 3.7).
- `supported_attachment?(attachment)` — one `Attachment` argument,
  returns a `Boolean`. Base signature `protocol.rb:606`;
  Ollama::Media line 10 (`%i[image audio text]`). Frozen Step 0 value:
  `%i[image text]` only — audio is excluded until the section 6 probe
  (section 3.7). Implemented in the Step 0 skeleton.
- `render_count_tokens_payload(messages, tools:, model:, tool_prefs: nil,
  thinking: nil, schema: nil, citations: false, caching: nil)` — returns
  a payload `Hash`. Anthropic::Chat lines 57-58.
- `count_tokens_url` — no arguments, returns a `String`. Anthropic::Chat
  line 53. No URL is frozen: no native endpoint is known (section 6).
- `parse_count_tokens_response(response)` — one Faraday response
  argument, returns an `Integer` token count. Anthropic::Chat line 74.
- `render_tokenization_payload(text, model:)` — returns a payload `Hash`.
  Base call site `protocol.rb:297`.
- `tokenization_url` — no arguments, returns a `String`. No URL frozen
  (section 6).
- `parse_tokenization_response(response, model:)` — returns the
  tokenization result. Base call site `protocol.rb:298`.

## 3. Frozen wire decisions

Every decision below comes from the spike report's live proof (cells
quoted as §3A-§3G) or from a named 2.2.3 precedent. "Proven" means the
spike's throwaway driver observed it against Ollama 0.40.21 with
`gemma4:12b-mlx`; anything else is marked unproven and deferred to
section 6.

### 3.1 Endpoints (relative to the bare origin)

| Operation | Method and path | Frozen value / owner |
|---|---|---|
| Chat, sync and streaming | `POST api/chat` | `completion_url` = `'api/chat'`, `stream_url` = `completion_url` (Slice 1/2) |
| Model listing | `GET api/tags` | `models_url` = `'api/tags'` (Slice 4) |
| Model detail | `POST api/show` with `{model: id}` | URL `'api/show'`, Slice 4 helper (section 2.6) |
| Embeddings | `POST api/embed` | `embedding_url` = `'api/embed'` (Slice 4) |
| Token counting | none known | no URL frozen (Slice 5, section 6) |
| Tokenization | none known | no URL frozen (Slice 5, section 6) |
| Everything else | no native endpoint | unsupported (section 4) |

Paths are relative, with no leading slash and no `/v1` prefix, resolved
against `api_base` by the borrowed Faraday connection. The spike's
alternative (`'../api/chat'` against a `/v1` base, spike §1b) is
explicitly rejected: this gem's base is the bare origin, so the path is
`'api/chat'`. Streaming uses the same endpoint with `stream: true` in
the payload; `stream_url` defaults to `completion_url` only in the
ChatCompletions dialect — here Slice 2 defines it explicitly.

### 3.2 Chat payload (`render_payload`, Slice 1)

Payload `Hash` with Symbol keys, constructed in this order. Keys not
listed here must not appear.

- `model:` — `model.id` (`String`).
- `messages:` — `Array` of wire `Hash`es from `render_message` (Slice 5),
  in input order. No reordering, no grouping, no system-message hoisting:
  the native surface accepts a `system` role inline (spike §1b).
- `stream:` — `Boolean`, from the `stream:` argument.
- `options:` — a `Hash`, present only when it would be non-empty:
  `temperature:` (from the `temperature:` argument, when non-`nil`) and
  `num_predict:` (from `max_output_tokens:`, when non-`nil`). There is no
  top-level `temperature` and no `max_tokens`/`max_completion_tokens`
  key on the native surface (spike §1b, §3 cell A: `options:
  {temperature: 0, num_ctx: 4096, num_predict: 64}` accepted). Other
  `options` keys arrive only via `provider_options` nested under
  `options:` (section 3.8).
- `think:` — from `render_think` (Slice 2), present only when
  `thinking` is non-`nil` and `render_think` returns non-`nil`. Omitting
  it leaves the model default in force: for `gemma4:12b-mlx`,
  `/api/show` reports `thinking: {values: [false, true], default: true}`,
  and cell A returned a `thinking` field with no `think` flag sent.
- `tools:` — `Array` from `tool_for`, present only when `tools.any?`.
  No `tool_choice` key and no `parallel_tool_calls` key, ever
  (section 3.6).
- `format:` — from `render_schema` (Slice 3), present only when `schema`
  is non-`nil`. Bare schema object or `'json'` string; no
  `response_format` envelope, no `json_schema` wrapper, no `strict` flag
  (spike cell E).
- `keep_alive:` — never set by `render_payload`; present only when the
  caller passes it via `provider_options` (section 3.8). Cell A proved
  `keep_alive: "5m"` is accepted; no default is frozen.
- `citations:` — accepted, ignored, never emitted. The native surface
  has no citations field.
- `caching:` — accepted, ignored, never emitted. There are no native
  prompt-cache parameters; do not copy ChatCompletions'
  `apply_prompt_cache_params`.
- `end_user:` / `compaction:` — handled by the base defaults in
  `Protocol#render` (drop with a debug log, `protocol.rb:234/253`); the
  native protocol does not override `apply_end_user` or
  `apply_compaction`. A `with_compaction` hint is therefore dropped at
  render time, while an explicit `compact` call raises (section 4):
  those are different operations and must not be conflated.
- `provider_options:` — deep-merged by the base `render` AFTER
  `render_payload` (`protocol.rb:190`). Callers must not pass `think:`
  through `provider_options` as well as `thinking:`; if they do, the
  deep-merged value wins, and that collision is caller error, not
  something the protocol resolves.

`render_payload` must raise `ArgumentError, 'Ollama has no thinking
budget; use effort:'` when `thinking&.budget` is set, before rendering
anything else — copied from `Ollama::Chat` (`providers/ollama/chat.rb:12`).
It must call `validate_tool_prefs!` when `tools.any?` (section 3.6).

### 3.3 Response parsing and usage (Slice 1)

The native body has no `choices` array and no `usage` object (spike
§3 cell A). `parse_completion_body(data, raw:)` builds:

```ruby
Message.new(
  role: :assistant,
  content: data.dig('message', 'content'),
  thinking: Thinking.build(text: data.dig('message', 'thinking')),
  tool_calls: parse_tool_calls(data.dig('message', 'tool_calls'), response: raw, finish_reason: finish_reason),
  finish_reason: normalize_finish_reason(data['done_reason']),
  model: data['model'],
  raw: raw,
  **parse_completion_usage(data)
)
```

Frozen details:

- `content:` passes through as-is (`String` or `nil`). An empty or
  missing content with tool calls is a valid tool-call message.
- `thinking:` is `Thinking.build(text:, signature: nil)`. The native
  surface has no thinking signature. `raw_reasoning:` is `nil`: do not
  copy the thinking text into it, and do not split `<think>` tags
  (`think_tags.rb` is a `/v1`-dialect workaround and must not be used).
  Thinking is parsed unconditionally whenever `message.thinking` is
  present, including when the request sent `think: false` — whether the
  server still returns thinking in that case is unproven, and parsing
  must not hide it.
- `finish_reason:` is `normalize_finish_reason(data['done_reason'])`.
  `done_reason: "stop"` is the only proven value (cells A/B/D).
- `parse_completion_usage(data)` returns:
  `input_tokens: data['prompt_eval_count']`,
  `output_tokens: data['eval_count']`,
  `cache_read_tokens: nil`, `cache_write_tokens: nil`,
  `thinking_tokens: nil`, `server_tool_use: {}`, `reported_cost: nil`.
  Thinking tokens are INCLUDED in `eval_count` (spike §1b: a one-token
  answer `"4"` with ~48 tokens of thinking reported `eval_count: 49`),
  so there is no separate thinking count to report.
  `prompt_eval_cached_count` is ignored: `Tokens` has no cache split for
  this surface. `total_duration`, `load_duration`,
  `prompt_eval_duration`, and `eval_duration` are nanosecond timings
  and are ignored (observability only; no frozen mapping to `Tokens`).
- No error branch: `parse_completion_body` must not inspect an `error`
  key. Native errors arrive as an HTTP error with body
  `{"error": "<string>"}` (cell G) and are raised by the error middleware
  before parsing (section 3.12). Do not copy ChatCompletions'
  `data.dig('error', 'message')` check: the native `error` is a String,
  not a `Hash`.
- A non-streaming body with `done: false` or no `done` key is treated as
  a normal body; no special handling is frozen.

### 3.4 Streaming and NDJSON (Slice 2)

- Streaming is NDJSON, `Content-Type: application/x-ndjson`, one JSON
  object per line — not SSE `data:` lines, and there is no `[DONE]`
  sentinel (spike cell B: 63 lines, 57 leading `message.thinking`
  fragments, then content chunks `"One"`, `"\n"`, `"Two"`, `"\n"`,
  `"Three"`, final line `done: true` with full counters).
- `stream_events` owns a line buffer: split each Faraday `on_data`
  chunk on `"\n"`, hold a partial trailing line across reads, parse each
  complete line with `JSON.parse`, yield the resulting `Hash` to the
  handler, and parse a non-empty final partial line when the stream
  ends. It must reuse the base `stream_response` / `StreamAccumulator`
  contract: `build_chunk` per line, `accumulator.add`, yield the chunk,
  return `accumulator.to_message(response)`. Slice 2 must not reimplement
  accumulation, content/thinking concatenation, or tool-call merging.
- `build_chunk(data)` returns a `Chunk` with:
  `role: :assistant`, `model: data['model']`,
  `content: data.dig('message', 'content')`,
  `thinking: Thinking.build(text: data.dig('message', 'thinking'))`,
  `tool_calls:` from `parse_tool_calls` (section 3.6) when the line
  carries `tool_calls`, usage from `parse_completion_usage(data)` (all
  `nil` on non-final lines; the final `done: true` line carries the
  counters), and `finish_reason:
  normalize_finish_reason(data['done_reason'])` (only on the final
  line, else `nil`). A thinking-only line has empty/`nil` content and a
  thinking fragment: `build_chunk` passes both through exactly as the
  wire gives them, and must not treat a thinking-only chunk as an empty
  content delta or drop it. `build_chunk` must not special-case
  `'[DONE]'`.
- A mid-stream error line `{"error": "<string>"}` must surface as a
  `RubyLLM::Error` through the provider error mapping (section 3.12),
  not as a `Chunk`. The exact mechanism is Slice 2's to choose and to
  prove with a stubbed-HTTP unit spec; it must not be left to the SSE
  error-event path, which never sees NDJSON lines.
- Thinking fragments arrive BEFORE any content fragments (cell B).
  The accumulator concatenates `thinking` separately from `content`;
  Slice 2's unit specs must use the cell B fragment sequence as a
  fixture shape and assert the accumulated message has the full
  thinking text and content `"One\nTwo\nThree"`.

### 3.5 Thinking mapping (Slice 2, with Slice 1)

`render_think(thinking, model:)` maps a resolved `Thinking::Config`
(`lib/ruby_llm/thinking.rb:110-155`: readers `effort`, `budget`,
`display`, `enabled`; `resolve` returns a resolved config, `nil` for
`:already_on`, or raises in strict mode) to the native `think` field:

| Resolved config | `think` value |
|---|---|
| `thinking` is `nil` | omit the field (`render_think` returns `nil`) |
| `budget` set | `ArgumentError, 'Ollama has no thinking budget; use effort:'` |
| `disabled?` (`enabled == false` or `effort == :none`) | `false` |
| `effort` set | `effort.to_s` (a model-defined level `String`) |
| enabled, no effort | `true` |

`display:` is presentation-only and is ignored for the wire. A `String`
level is unproven on `gemma4:12b-mlx`, whose `/api/show` lists only
boolean thinking values (`[false, true]`); Slice 2's live specs must
assert boolean behaviour on that model and must not assert that a
String level works on it. Levels are model-defined and discoverable
only via `/api/show` (Slice 4's `fetch_show` metadata, section 3.9).

### 3.6 Tools and structured output (Slice 3)

- Tool definitions use the same function shape as OpenAI
  (`{type: "function", function: {name, description, parameters}}`,
  spike §1b). `tool_for` builds exactly that shape from
  `tool.parameters_schema` or `Tool::SchemaDefinition.from_parameters
  (tool.declared_parameters)`, following
  `ChatCompletions::Tools#parameters_schema_for` / `#tool_for`
  (`tools.rb:20-45`) EXCEPT: the empty-parameters schema is
  `{'type' => 'object', 'properties' => {}, 'required' => []}` with NO
  `additionalProperties` and NO `strict` key, and `tool.provider_options`
  are ignored (not deep-merged): no native per-tool option is proven,
  and emitting unknown keys risks a server rejection.
- Response tool calls carry `arguments` as a PARSED OBJECT, not a JSON
  string (spike cell C:
  `"arguments": {"town": "Faketown"}`, plus `function.index`).
  `parse_tool_call` reads `call['id']`, `call.dig('function', 'name')`,
  and `call.dig('function', 'arguments')`, and passes arguments through
  `ToolCall.parse_arguments`, which already returns a `Hash` unchanged
  (`tool_call.rb:57-66`); `String` arguments are parsed defensively by
  the same method, and malformed arguments follow its
  `malformed_arguments` / `ToolCallTruncatedError` behaviour. Slice 3's
  unit specs must cover both the `Hash` and `String` argument forms.
- `render_tool_calls` replays calls as
  `[{id: provider_call_id, type: 'function', function: {index: position,
  name:, arguments: <Hash>}}]`, where `position` is the call's index in
  the `tool_calls` array. Arguments are emitted as a `Hash`, never
  `JSON.generate`d (the ChatCompletions behaviour at `tools.rb:47-60`
  is explicitly rejected here). Returns `nil` when there are no calls.
- Tool-result messages are `{role: 'tool', content: <String>}` with NO
  `tool_call_id` key and no `tool_name` variant (spike cell C, leg 2:
  an assistant message replaying `tool_calls` plus a `role: "tool"`
  message with JSON-string content was consumed correctly). The
  `tool_name` field variant was not probed and must not be emitted.
  Assistant replay messages carry `tool_calls` and no `thinking` field
  (section 3.7).
- Tool preferences: the native surface has no `tool_choice` field and
  no `parallel_tool_calls` field. These are NOT enforced through
  `rejected_options` — in 2.2.3 `reject_options` is only consulted for
  `:embed`, `:paint`, `:transcribe`, and `:upload`
  (`provider.rb:347/373/399/438`) — so `render_payload` enforces them
  via `validate_tool_prefs!`, called only when `tools.any?`:
  - `choice:` must be `nil` or `:auto` (both mean "omit"); `:none`,
    `:required`, or a tool name raises
    `ArgumentError, "ollama_native does not support tool_choice:
    #{choice.inspect} (native /api/chat has no tool_choice field)"`.
  - `calls:` must be `nil` or `:many`; `:one` or an Integer cap raises
    `ArgumentError, "ollama_native does not support
    parallel_tool_calls restriction: #{calls.inspect} (native /api/chat
    has no parallel_tool_calls field)"`.
  - `build_tool_choice` returns `nil` for `nil`/` :auto` and raises the
    same choice `ArgumentError` otherwise. `render_payload` never emits
    a `tool_choice` key.
- Structured output: `render_schema(schema)` returns `schema[:schema]`
  (the bare JSON-Schema object) as the `format:` value, or the schema
  itself when it is a `String`. `schema[:name]` and `schema[:strict]`
  are ignored: there is no `json_schema` wrapper, no `strict` flag, and
  no `response_format` envelope (spike cell E: one conforming sample;
  enforcement strictness is unproven, section 6). The
  `schema_strict` / `strict_schema?` machinery in
  `ChatCompletions::Chat` (lines 64-88) does not apply and must not be
  copied.
- `render_tool_approval_response` returns a wire `Hash` for a tool
  message (`{role: 'tool', content: 'Approved'}` or the decline note),
  consistent with `render_message` for tool messages. Slice 3 agrees
  the exact content wording with Slice 5's tool-message rendering and
  records it in its unit specs.

### 3.7 Messages and media (Slice 5, with Slice 1)

- Wire messages are `Hash`es with Symbol keys. Content parts are NOT
  OpenAI content-part arrays: text is a plain `String`, images are
  base64 `String`s in an `images` array on the message, and tool
  results are `role: "tool"` messages with `String` content (spike §1b).
- `render_message(msg)`:
  - `system` / `user`: `{role:, content: <String>}` plus
    `images: <Array<String>>` only when image attachments exist.
    `content` is a `String`; `''` when the message has no text but has
    images or tool calls.
  - `assistant`: as above, plus `tool_calls:` from `render_tool_calls`
    when the message has tool calls. No `thinking` key on replay.
  - `tool` (tool result): `{role: 'tool', content: <String>}` only.
    Content is coerced to a `String` (`JSON.generate` for a `Hash`/
    `Array` result, `to_s` otherwise). No `tool_call_id`, no `images`
    key for tool attachments in Step 0: tool attachments follow the
    base preprocessing path and Slice 5 must record their handling in
    its unit specs before claiming support.
  - `render_role(role)` returns `role.to_s` for every role, including
    `:system` (no `system` -> `developer` mapping).
  - `render_content(content, attachments = [])` returns the text
    `String` (`content.to_s`, `''` for `nil`). Attachments are ignored
    by this method; `render_message` reads `msg.attachments` directly.
  - Text attachments are inlined into the message `content` `String`
    after the message text, in attachment order. The separator is
    Slice 5's to choose and to record in its unit specs; it must be
    deterministic and must not invent a content-part structure.
- Images: base64 via `Attachment#encoded` (the same reader
  `Ollama::Embeddings` uses, `embeddings.rb:34`). The `/v1` dialect's
  `image_url` part shape (`Ollama::Media`, `media.rb:29-37`) must not
  be used. A vision-capable model is required; the protocol does not
  check capability before sending.
- Audio attachments: NOT rendered in Step 0. `supported_attachment?`
  returns `false` for `:audio` until the section 6 probe records the
  native audio shape. The `audio` capability was listed by `/api/tags`
  for `gemma4:12b-mlx` but no audio attachment was probed (spike §3/§5).
- Documents/PDFs and video attachments: unsupported;
  `supported_attachment?` returns `false`, and base preprocessing
  (`Protocol#preprocess_message`, `protocol.rb:592`) handles them per
  the chat's `unsupported_attachment:` setting. Slice 5 must not add a
  document-rendering path without a contract amendment.
- `caching:` on a message (`cache_until_here?`) has no native effect:
  `render_message` takes no `caching:` argument and emits no cache
  breakpoint.

### 3.8 Sampling, residency, and provider options (Slices 1-2)

- `temperature:` and `max_output_tokens:` map into `options:`
  (section 3.2). They are the only sampling keys `render_payload`
  sets itself.
- `num_ctx`, `num_predict` (beyond the `max_output_tokens` mapping),
  `top_p`, `top_k`, `seed`, `repeat_penalty`, `min_p`, and any other
  Ollama `options` key are passed ONLY via `provider_options` nested
  under `options:`, e.g.
  `with_provider_options(options: {num_ctx: 4096})`, relying on the
  base deep-merge in `Protocol#render`. A top-level `provider_options`
  key with one of these names lands at the top level of the payload
  and is a caller error; the protocol does not relocate it. Acceptance
  in cell A proves `options` keys are accepted without error; it does
  NOT prove `num_ctx: 4096` took effect (no field echoes it) — see
  section 6.
- `keep_alive` is a top-level native field (cell A: `"5m"` accepted)
  and is passed ONLY via `provider_options` as a top-level key, e.g.
  `with_provider_options(keep_alive: "5m")`. No default is frozen.
- `logprobs` is an `options`-nested key only
  (`with_provider_options(options: {logprobs: true})`); a top-level
  `logprobs` provider option is misplaced and is not relocated.
  Nothing in the current consumers reads logprobs.
- `think` goes through `thinking:` / `render_think` only (section 3.5)
  as the documented API. A `think:` value passed via
  `provider_options` is honoured at the wire level by the base
  deep-merge after `render_payload` (section 3.2); combining it with
  `thinking:` is caller error. Do not document provider-options
  `think:` as the thinking API, and do not rely on it in specs except
  to record the deep-merge behaviour (amendment I14).

### 3.9 Model catalog (Slice 4)

- Listing is dynamic: only pulled models exist. `GET api/tags`
  returns `{models: [{name, model, modified_at, size, digest, details:
  {format, family, parameter_size, quantization_level, runner},
  capabilities}]}` (spike cell 0). `POST api/show` returns
  `capabilities`, `parameters`, `template`, `model_info` (including
  `context_length` and `embedding_length`), `thinking` values/default,
  `modified_at`, and `requires` (cell 0: `context_length: 262144`,
  `thinking: {values: [false, true], default: true}`, `requires:
  "0.31.0"` for `gemma4:12b-mlx`).
- `list_models` (Slice 4 override): `GET` tags, then one `POST
  api/show` per model via `fetch_show`; failures yield `{}` (and
  `show_model` yields `[]` with a debug log), never failing the whole
  listing. `Model.new` fields, mirroring `Ollama::Models`
  (`models.rb:28-45`) with native shapes: `id:` and `name:` from the
  tags `name` (the full tag, e.g. `gemma4:12b-mlx`), `provider:` the
  slug, `family: 'ollama'`, `created_at:` from `Time.parse(modified_at)`
  when present else `nil`, `modalities:` / `capabilities:` from
  `build_modalities` / `build_capabilities`, `pricing: {}`, and
  `metadata:` containing at least `size:`, `digest:`, `details:`,
  `thinking:` (the `/api/show` thinking `Hash` when present), and
  `context_length:` (from `model_info` when present). `parse_list_models_response`
  keeps the Ollama three-argument form `(response, slug, details: {})`
  so the base call site and the override agree.
- Capability derivation reuses `CAPABILITY_MAP` and
  `model_capabilities` exactly as in `Ollama::Models` (lines 60-75):
  a model reporting `embedding` gets modalities
  `{input: %w[text], output: %w[embeddings]}` and no chat capabilities;
  a model reporting `decision` gets the `judgment` capability; otherwise
  derived capabilities are `CAPABILITY_MAP` values for reported native
  capabilities plus `model_capabilities`.
- The provider declares dynamic models: `assume_models_exist?` is
  `true`, and no `models.json` registry entry is required for a local
  model. `models.json` in this gem, when generated by `rake models`,
  is a snapshot of the daemon at generation time, not a source of
  truth; the live listing always wins for `list_models`.
- Ollama Cloud is out of scope: cloud models are served behind the
  `/v1` layer under the separate `:ollama_cloud` provider. This gem
  must not claim cloud coverage and must not special-case cloud ids.

### 3.10 Embeddings (Slice 4)

- Endpoint `POST api/embed` with `{model:, input:}`. `input` is a
  `String`, an `Array` of `String`s, or a media object
  `{text:, image:, audio:}` from `media_embedding_input` (section 2.6).
  The success shape is UNPROVEN (spike cell F: the probe used
  `nomic-embed-text` with no such model pulled and got HTTP 404
  `{"error": "model 'nomic-embed-text' not found"}`). Slice 4 must
  probe it (section 6) and amend this contract with the observed
  shape before implementing `parse_embedding_response`. Until then the
  seam stays a stub and `embed` raises `RubyLLM::Error` (section 4).
- `dimensions:` is passed through to the daemon as a top-level field
  in `render_embedding_payload` (validation fix D2, amendment I12).
  Live probes (Ollama 0.40.21 + `nomic-embed-text`) returned
  512-float vectors for `dimensions: 512` and 256-float vectors for
  `dimensions: 256`; a live spec asserts the 512 case. No client-side
  validation is applied; the daemon is the authority on supported
  values. When `dimensions:` is `nil` it is omitted from the payload.
- `task_type:` / `title:` are rejected by the provider before the
  protocol runs: `rejected_options(:embed)` returns
  `%i[task_type title]` (ChatCompletions::Embeddings precedent,
  `embeddings.rb:8-10`), and `Provider#embed` calls
  `reject_options(:embed, task_type:, title:)` (`provider.rb:347`).
  `render_embedding_payload` must also raise `ArgumentError` if
  `task_type` or `title` is non-`nil` when called directly.
- `embedding_media?` is `true`. Media input follows
  `Ollama::Embeddings#media_embedding_input` exactly, including
  raising `ArgumentError, 'embed one text at a time when embedding
  attachments'` for array text with attachments,
  `ArgumentError, "Ollama embeds one #{type} per input"` for a
  duplicate media type, and `UnsupportedAttachmentError` for an
  attachment whose type is not `:image` or `:audio`. Audio media
  embedding input is subject to the same section 6 audio probe as chat
  audio: Slice 4 records the outcome before claiming it.

### 3.11 Rejected options (summary)

| Operation | `rejected_options` returns | Enforcement point |
|---|---|---|
| `:embed` | `%i[task_type title]` | `Provider#embed` (`provider.rb:347`) |
| `:chat` / `:complete` | `[]` — tool-choice restrictions are NOT here | `validate_tool_prefs!` in `render_payload` (section 3.6) |
| `:paint`, `:transcribe`, `:upload` | `[]` (base default) | operations unsupported (section 4); base `reject_options` call sites in `provider.rb` never reach a native implementation |
| all others | `[]` (base default) | — |

`dimensions` (embed) is passed through in `render_embedding_payload`,
not in `rejected_options`, because the provider never passes it to
`reject_options` (amendment I12). Slices must not add entries to
`rejected_options` without a contract amendment naming the enforcement
call site.

### 3.12 Provider configuration (Slice 1)

- Slug `:ollama_native`; class `RubyLLM::Providers::OllamaNative`;
  protocol `:native`, class `Native < RubyLLM::Protocol`.
- `configuration_options` returns, in this order,
  `%i[ollama_native_api_base ollama_native_api_key]`.
  `configuration_requirements` returns `%i[ollama_native_api_base]`.
  `Provider.register` (provider.rb:685) materialises
  `config.ollama_native_api_base`, `config.ollama_native_api_key`, and
  the synthetic `config.ollama_native_protocol` accessors. Only
  `:native` is registered, so any other `ollama_native_protocol`
  value raises via `fetch_protocol` (`provider.rb:792`).
- `api_base` is
  `configured_api_base(:ollama_native_api_base, example:
  'http://localhost:11434', endpoints: %r{/v1\z})`. There is no
  implicit default: an unset base raises `ConfigurationError` at
  provider construction (via `ensure_configured!` and the connection
  build). The bare origin `http://localhost:11434` is the documented
  value (README, spec shared context) and the example in the error
  message. A value ending in `/v1` raises `ConfigurationError`
  ("should look like http://localhost:11434 (without /v1)"): the
  `/v1` base belongs to the `:ollama` provider and must never be
  silently reinterpreted as native (spike §1a, issue #581).
- `headers` returns `{}` when `ollama_native_api_key` is unset, else
  `{'Authorization' => "Bearer #{key}"}` — mirroring `Ollama#headers`
  (`providers/ollama.rb:43-47`). A local daemon needs no key.
- `local?` returns `true`; `assume_models_exist?` returns `true`.
  No `protocol_for` / `resolve_protocol` override: the single protocol
  is the default for every operation. No batch, file, cache, or
  judgment protocol is registered.
- Error handling needs NO override: `Provider#parse_error`,
  `parse_error_body`, and `error_part_message` (`provider.rb:492/832/839`)
  already return the native String `error` verbatim, and
  `parse_error_code` returns `nil` for it (`provider.rb:517`). The
  HTTP status alone drives the `Error` subclass via the transport
  error middleware. `parse_unsupported_parameter` is NOT overridden
  (base returns `nil`, `protocol.rb:168`): the native String error
  carries no structured parameter fields, so
  `UnsupportedParameterError` conversion does not apply. Slice 1 must
  add a stubbed-HTTP unit spec asserting a 404
  `{"error": "model 'no-such-model-xyz' not found"}` (spike cell G
  shape) surfaces as a `RubyLLM::Error` whose message names the model;
  it must not assert a specific 404 subclass until Slice 1 has verified
  the error-middleware mapping in 2.2.3.

## 4. Explicitly unsupported operations and how each must fail

"Unsupported" means the native `/api` surface has no endpoint for the
operation (spike §4b). It must fail loudly and locally, never by
silently falling through to a `/v1` path, a different protocol, or a
client-side imitation with different semantics. The failure mechanism
is the base class's, unless stated otherwise; slices must not invent a
new error class for these cases.

| Operation | Call path | Must fail with |
|---|---|---|
| Manual compaction (`compact`) | `Protocol#compact` -> abstract compaction seams | `RubyLLM::Error, "OllamaNative doesn't support manual compaction"` via `UnsupportedOperations`. No `/v1/responses` protocol is registered for compaction, and no client-side chat summarisation may be substituted silently. |
| Judging / SystemOne (`judge`) | `Protocol#judge` -> abstract judgment seams | `RubyLLM::Error, "OllamaNative doesn't support judgments"`. Judging stays on the `/v1` dialect under `:ollama`; this gem does not offer it. |
| Speech (`speak`, streaming speech) | `Protocol#speak` -> abstract speech seams | `RubyLLM::Error, "OllamaNative doesn't support speech generation"`. No native TTS endpoint exists. |
| Transcription (`transcribe`) | `Protocol#transcribe` -> abstract transcription seams | `RubyLLM::Error, "OllamaNative doesn't support transcription"`. No native STT endpoint exists. |
| Image generation (`paint`) | `Protocol#paint` -> abstract image seams | `RubyLLM::Error, "OllamaNative doesn't support image generation"`. |
| Video generation (`animate_later`, `find_video_job`, `refresh_video_job`) | abstract video seams | `RubyLLM::Error, "OllamaNative doesn't support video generation"`. |
| Moderation (`moderate`) | abstract moderation seams | `RubyLLM::Error, "OllamaNative doesn't support moderation"`. |
| Reranking (`rerank`) | abstract rerank seams | `RubyLLM::Error, "OllamaNative doesn't support reranking"`. |
| OCR (`ocr`) | abstract OCR seams | `RubyLLM::Error, "OllamaNative doesn't support OCR"`. |
| Explicit content caching (`cache_content`, `find_cache`, `delete_cache`, `extend_cache`) | abstract cache seams | `RubyLLM::Error, "OllamaNative doesn't support explicit content caching"`. |
| Batches (`create_batch`, `find_batch`, `cancel_batch`, `batch_results`) | no batch protocol registered | `RubyLLM::Error, "<slug> doesn't support batch requests"` from `ensure_batches_supported!` (`provider.rb`, batch helpers). No native batch API exists. |
| File uploads (`upload_file`, provider files) | `files?` is `false` (base default) | `RubyLLM::Error, "<slug> doesn't support file uploads"` from `ensure_files_supported!`. No native file-upload endpoint is claimed. |
| Server / provider tools (`with_provider_tools`) | `server_tool_aliases` is `nil` (base default, `protocol.rb:270`) | `UnsupportedServerToolError` from the chat layer when provider tools are requested. No server-tool alias is defined. |
| Token counting / tokenization | abstract count/tokenization seams (Slice 5) | Until section 6 is decided: `RubyLLM::Error` via `UnsupportedOperations` ("token counting" / "text tokenization"). If Slice 5 implements an endpoint, this row is amended; if it decides explicit non-support, the row stays and Slice 5 adds unit specs asserting the `Error`. Either way, `count_tokens` must never be faked from `prompt_eval_count` of a previous call. |
| Embeddings (until the section 6 probe) | abstract embedding seams (Slice 4) | `RubyLLM::Error, "OllamaNative doesn't support embeddings"` until Slice 4 implements the probed shape. |
| Model listing (until Slice 4 lands) | base `list_models` -> `models_url` stub | `RubyLLM::Error, "OllamaNative doesn't support model listing"` until Slice 4's override lands. |
| Chat / render (until Slice 1 lands) | `render_payload` stub | `RubyLLM::Error, "OllamaNative doesn't support chat"` via `UnsupportedOperations` (`render`) / `complete_request`. |
| Thinking budget | `thinking.budget` set | `ArgumentError, 'Ollama has no thinking budget; use effort:'` (section 3.2), not a `RubyLLM::Error`. |
| Tool choice / single-call restriction | `tool_prefs` with `choice:` / `calls:` | `ArgumentError` with the frozen messages in section 3.6, not a `RubyLLM::Error`. |
| Embed `dimensions:` | `dimensions:` given | Passed through to the daemon (section 3.10, amendment I12); no `ArgumentError`. |
| Embed `task_type:` / `title:` | non-`nil` values | `ArgumentError` from `reject_options(:embed, ...)` (section 3.11). |
| Audio attachments (until the section 6 probe) | `supported_attachment?` returns `false` | Base preprocessing: the attachment is replaced/dropped per the chat's `unsupported_attachment:` setting. No silent base64 guess is sent. |

Provider-coverage note (spike §1d): the gem's coverage machinery
asserts that every provider implements the operations it claims. A
slice must not claim an operation in a capability list, a model
matrix, or documentation before its seams, unit specs, and live spec
all exist. Anything in the table above stays unclaimed until its row
is amended.

## 5. Spec conventions

### 5.1 What the scaffold provides

The generator (`ruby_llm provider-gem`, `--dialect ollama`,
`--dynamic-models`) scaffolded RSpec, VCR, and WebMock
(`spec/spec_helper.rb` requires `bundler/setup`, `dotenv/load`, `vcr`,
the provider file, and `webmock/rspec`; support files in
`spec/support/` are auto-required). Every scaffold spec is tagged
`:live` and runs inside a VCR cassette named from the example
description (`spec_helper.rb`: `VCR.use_cassette` in an `around(:each,
:live)` hook; a failing example deletes its cassette so the next local
run re-tests the live API). VCR records `:once` locally and `:none`
under `CI` (`spec/support/vcr_configuration.rb`), allows HTTP when no
cassette is present, and filters the API-key and API-base env values.
The shared context `'with configured RubyLLM'`
(`spec/support/rubyllm_configuration.rb`) configures the provider from
`OLLAMA_NATIVE_API_KEY` (default `'test'`) and `OLLAMA_NATIVE_API_BASE`
(default `'http://localhost:11434'`), with retries disabled. Operation
matrices live in `spec/support/models.rb`; every matrix is empty in
Step 0, so every scaffold live spec currently defines zero examples.
The default Rake task runs RuboCop, Flay, ArchSpec, and the specs
(`Rakefile`: `task default: %i[rubocop flay archspec spec]`).

### 5.2 Unit specs (stubbed HTTP, no network)

Each slice writes unit specs for its seams with stubbed HTTP. Stub at
the HTTP level (WebMock `stub_request` against the exact native URL,
e.g. `http://127.0.0.1:11434/api/chat`), never by stubbing the
protocol's own methods. Fixture bodies must use the spike's proven
shapes (section 3) with fake data only: the cell A body (content
`"4"`, `prompt_eval_count: 38`, `eval_count: 49`), the cell B NDJSON
fragment sequence, the cell C tool-call objects, the cell E schema
response, and the cell G error body. A unit spec must cover, at
minimum: the happy-path parse, the error body for its endpoint, and
every `ArgumentError` its seams are frozen to raise. Unit specs must
not set `OLLAMA_NATIVE_API_BASE` to a non-localhost value, must not
read any `.env` file, and must not depend on a running daemon:
WebMock must intercept every request they make. If a unit spec needs
a `Model`, use `assume_model_exists: true` / a double with `id` and
`supports?` as the 2.2.3 code requires; do not load the live registry.

### 5.3 Live specs (local Ollama only)

- Target only `http://127.0.0.1:11434`. No other host, no cloud, no
  network beyond localhost.
- Model: `gemma4:12b-mlx` only, already pulled. Pull NO models in any
  slice, including for the section 6 embed probe (see section 6 for
  the single authorised pull, which needs coordinator approval first).
- Prompts: fake only (the scaffold's `"What's 2 + 2?"` style). No real
  user data, no CRM data, no secrets. No real API keys: the shared
  context's `'test'` key is the only key live specs ever use, and it
  is never sent with a Bearer header expectation beyond the VCR
  filter (the local daemon needs no key).
- Live specs are the scaffold's `:live` examples, populated by adding
  real model ids to the operation matrices in `spec/support/models.rb`
  (Slice 4 owns the file; each slice populates its own matrix).
  Keep the scaffold's assertions (content, role, tokens, raw status)
  and add operation-specific assertions from section 3 (usage
  counters, thinking text, tool arguments as objects, bare `format`
  conformance). A live spec that fails deletes its cassette; do not
  commit a hand-edited cassette, and do not commit a cassette
  containing a real key, a real prompt, or a non-localhost host.
- Streaming live specs must assert the accumulated message (content,
  thinking, usage) as well as chunk delivery; tool live specs must
  assert the full round trip (call with object arguments, result
  consumed, final answer); thinking live specs must assert
  `think: false` returns no thinking field OR record the observed
  behaviour in section 6 if the server still returns one — never
  assert an unobserved behaviour.
- Before any slice is considered done, the coordinator runs the full
  suite locally (`bundle exec rake`, i.e. RuboCop + Flay + ArchSpec +
  specs) and the slice's live specs against the local daemon. A slice
  that leaves RuboCop offenses, Flay duplication above the scaffold
  threshold, or Archspec violations is not done.

### 5.4 The Step 0 smoke spec

`spec/ruby_llm/providers/ollama_native_spec.rb` is the one Step 0
spec file with real examples. It asserts provider registration, the
bare-origin base and `/v1` rejection, conditional Bearer headers,
local/dynamic-model declarations, direct `RubyLLM::Protocol`
superclassing, that every seam in section 2 raises
`NotImplementedError`, that unsupported operations raise
`RubyLLM::Error`, and the frozen predicates/maps/rejected options.
It makes no network calls. As seams land, the owning slice updates
only its own seams' examples (section 1) to assert real behaviour;
the registration/configuration examples stay. The scaffold's other
spec files (including `models_spec.rb`, whose dynamic-models example
passes in Step 0) stay as scaffolded until their owning slice acts.

## 6. Open questions left for slices

Each question states the spike evidence, the decision owed, and who
owes it. No slice may answer a question by assuming the convenient
outcome; each answer needs a recorded probe (stubbed-HTTP unit spec
and, where stated, a live probe) and a contract amendment.

1. **Token counting / tokenization (Slice 5).** Evidence: no native
   tokenize endpoint was probed or identified (spike §3/§4b/§5).
   Decision owed: implement against a discovered endpoint, or declare
   explicit non-support (section 4 row stays) with unit specs asserting
   the `RubyLLM::Error`. The decision must name the endpoint and
   request/response shapes if implemented, or state that none exists
   in Ollama 0.40.21's `/api` surface as probed. Do not estimate
   tokens client-side and present them as provider counts.
2. **Audio attachments (Slice 5, with Slice 4 for embed media).**
   Evidence: `/api/tags` lists the `audio` capability for
   `gemma4:12b-mlx`, but no audio attachment was probed; the native
   audio message shape is unproven (spike §1b/§5). Decision owed:
   the exact wire shape for an audio attachment on `/api/chat`
   (field name, encoding, MIME handling), or continued exclusion
   from `supported_attachment?`. Probe with a tiny fake audio file
   against the local daemon only.
3. **Embed success shape (Slice 4).** Evidence: cell F is blocked —
   no embedding model was pulled, so the success shape, dimensions
   behaviour, and media-embedding input are all unproven. Decision
   owed, in two steps: (a) coordinator approval to pull
   `nomic-embed-text` ONLY (no other model pull is authorised by Step
   0 or by this contract; record the pull, the model size, and the
   Ollama version in the amendment); (b) the observed
   `POST /api/embed` success body, the ordering rule for array
   input, whether any usage/cost fields are present, and whether
   media-object input works. Only then implement
   `parse_embedding_response`. The 404 cell F body stays the error
   fixture until the probe replaces it.
4. **`num_ctx` effect (Slice 1/2).** Evidence: `options.num_ctx:
   4096` was accepted without error in cell A, but no field echoes
   it, so its effect is unproven (spike §3/§5). Decision owed:
   whether the gem documents `num_ctx` as effective, effective-only-
   via-Modelfile, or accepted-but-unverified. No live spec may assert
   a context-window effect without a probe that distinguishes the
   values (e.g. a prompt that fits in one `num_ctx` and not the
   other, recorded in the amendment).
5. **Schema strictness (Slice 3).** Evidence: one conforming sample
   (cell E, `{"animal": "The Snazzle-Whiffle", "legs": 8}`).
   Decision owed: whether native `format` enforces the schema
   (extra/missing/wrong-typed fields rejected or coerced) or merely
   guides generation. Probe with at least one deliberately
   non-conforming schema and record the outcome; never document
   strict-mode equivalence with OpenAI unless the probe proves it.
6. **Streaming tool-call fragmentation (Slices 2 + 3 jointly).**
   Evidence: the streaming probe (cell B) contained no tool calls,
   so whether `tool_calls` arrive complete on the final line or
   fragmented across lines is unproven. Frozen default (section 3.4):
   treat each line's `tool_calls` as complete (`stream_keys: false`).
   Decision owed: a live streaming tool-call probe against the local
   daemon; if fragmentation is observed, amend sections 3.4/3.6 with
   the accumulation rule before either slice claims streaming tools.
7. **Thinking string levels (Slice 2).** Evidence: `gemma4:12b-mlx`
   lists only boolean thinking values. Decision owed: whether any
   model reachable from the local daemon exposes String levels via
   `/api/show`, and how `render_think` maps an `effort:` to a level
   for such a model. Do not assert String-level behaviour on gemma4.
8. **`done_reason` values beyond `"stop"` (Slice 1).** Evidence:
   only `"stop"` observed. Decision owed, when first observed: add
   the mapping to `FINISH_REASONS` by amendment (e.g. a length/stop
   reason), with the probe body recorded. Until then the downcased-
   Symbol fallback in section 2.3 stands.
9. **`keep_alive` default (Slice 1).** Evidence: `"5m"` accepted
   (cell A); cold-load latency (5.63 s `load_duration` on the first
   call) is the only measured residency signal. Decision owed:
   whether to set a default `keep_alive`, and if so what value, with
   a before/after latency measurement. No default is frozen in
   Step 0.
10. **Thinking returned when `think: false` (Slice 2).** Evidence:
    none — no probe sent `think: false`. Decision owed: record what
    the daemon returns for `think: false` on `gemma4:12b-mlx` (no
    `thinking` field vs. empty field vs. thinking anyway) and amend
    section 3.3's unconditional-parse rule only if the observation
    requires it.
11. **`prompt_eval_cached_count` and durations (Slice 1).** Frozen
    in Step 0 as ignored (section 3.3). Decision owed only if a
    consumer needs them: propose a mapping (e.g. cache-read tokens
    or a diagnostics field) by amendment, with a probe showing the
    values vary as expected. Do not surface them as token counts
    without that amendment.

## Appendix A. Generator contradictions and Step 0 deviations

The generator was run as
`ruby_llm provider-gem ollama_native --gem-name ruby_llm-ollama_native
--dialect ollama --api-base http://localhost:11434 --dynamic-models`
into a temp dir, then moved to `~/Code/ruby_llm-ollama_native`. The
following record what the generator actually produced versus what
Step 0 kept, so no later slice mistakes a scaffold default for a
frozen decision:

1. **Dialect.** `--dialect ollama` scaffolds the `/v1` Chat
   Completions dialect: protocol name `chat_completions`, class
   `ChatCompletions < Ollama::ChatCompletions`, `models_url`
   returning `'models'` (`scaffold.rb:74-98`; spike §1c). Step 0
   replaced the protocol entirely: protocol `:native`, class `Native
   < RubyLLM::Protocol`, in slice modules. Nothing of the `/v1`
   dialect remains.
2. **Configuration requirements.** The generator required the API
   key (`configuration_requirements: %i[ollama_native_api_key]`) and
   sent `Bearer` unconditionally. Step 0 requires the API base
   instead and sends `Bearer` only when a key is set (section 3.12):
   a local daemon needs no key.
3. **API base implementation.** The generator used
   `@config.ollama_native_api_base || 'http://localhost:11434'`.
   Step 0 uses `configured_api_base` with a `/v1` rejection
   (section 3.12), following the core Ollama precedent
   (`providers/ollama.rb:34-36` in 2.2.3). The bare origin is the
   documented value, not an implicit fallback.
4. **Gemspec dependency.** The generator wrote
   `ruby_llm >= 2.0.0.rc1`. Step 0 changed it to `ruby_llm ~> 2.2`
   (section 1, shared files) and added `CONTRACT.md` / `CHANGELOG.md`
   to `spec.files` so the contract ships with the gem.
5. **Generated `.env`.** The generator wrote an ignored `.env` with
   an `op read` placeholder (no secret value). Step 0 removed it;
   `spec_helper.rb`'s dotenv load is a no-op without it, and the
   `op: command not found` warning seen in the baseline scaffold run
   is gone.
6. **Authors/homepage placeholders.** The gemspec still carries the
   generator placeholders (`your-github-org`,
   `maintainers@example.com`, `github.com/your-github-org/...`).
   They are kept verbatim in Step 0 because no owner was specified
   and no publish is authorised. They must be replaced before any
   publish; replacing them is a shared-file (gemspec) edit needing
   coordinator approval.
7. **`models.json` absent.** The generator's `Provider.register`
   references `models.json`, which does not exist until `rake models`
   runs. Verified in Step 0: loading the provider and running the
   smoke suite works without it; final counts are in the Step 0
   report. Slice 4 generates it after `list_models` lands.
8. **Spike line numbers.** The spike cites clone-HEAD line numbers
   (e.g. `protocol_for` at `provider.rb:146`, error handling at
   `provider.rb:510/:864`). In 2.2.3 the corresponding code is at
   different lines (section 2). This contract cites 2.2.3 only.
9. **Tool-argument parsing.** The spike (§1b) says
   `parse_tool_calls(parse_arguments: true)` would double-parse a
   `Hash` and must be overridden. In 2.2.3
   `ToolCall.parse_arguments` returns a `Hash` unchanged, so the
   override need is about shape/indexing and streaming keys, not
   double-parsing (sections 2.5/3.6). Slice 3 verifies with unit
   specs.
10. **Protocol name.** The generator's protocol name was
    `:chat_completions`. Step 0 renamed it to `:native`. The
    synthetic config key is therefore `ollama_native_protocol`, and
    only `:native` is a valid value.

## Appendix B. Step 0 verification record

- PT time at start: Mon 14 Dec 2026, 13:58 PST (15 Dec 2026, 05:58
  SGT). The PT end time and the skeleton commit hash are recorded in
  the Step 0 report; no Ember run was used.
- Toolchain verified before generating: `ruby 3.3.9`, `ruby_llm
  2.2.3` installed; target directory did not exist before the move.
- Spike report read in full (420 lines) via read-only access to the
  spike clone; no file in the clone was modified, no bundle/rake/rspec
  was run inside it, and every git command there used
  `git -c core.hooksPath=/dev/null`. The spike clone's `.env` was
  never opened. `~/Code/local-crm` and every `local-crm*` directory
  were never touched. No model was pulled. No Ollama call was made
  in Step 0 (the suite uses stubbed/no-network specs only; the live
  scaffold specs define zero examples with empty matrices).
- Scaffold kept vs. replaced: kept verbatim — Gemfile, Rakefile,
  `.rubocop.yml`, `.rspec`, `.gitignore`, `.overcommit.yml`,
  `.flayignore`, `Archspec.rb`, `bin/*`, `LICENSE`,
  `.github/workflows/*`, `spec/spec_helper.rb`,
  `spec/support/*`, all scaffold live specs, `spec/fixtures/`,
  `Gemfile.lock`. Kept with Step 0 edits — provider file (protocol,
  config, headers), gemspec (section 1), `README.md` (stub),
  provider spec (rewritten as the smoke spec). Replaced — the
  generated `/v1` protocol class. Added — `CONTRACT.md`,
  `CHANGELOG.md`, and the six slice-module files under
  `lib/ruby_llm/providers/ollama_native/`.
- Git: `git init -b main` in the gem directory (the generator had
  already initialised it on `main` with no remote); verified
  `git remote -v` is empty before committing. One unsigned commit
  (`-c commit.gpgsign=false`) containing scaffold + contract +
  skeleton. No push anywhere. The final RSpec and RuboCop results,
  the PT end time, and the commit hash are in the Step 0 report.

## Integration amendments (coordinator, 15 Dec 2026, integration branch)

Frozen decisions above are unchanged except as recorded here. Nothing
below silently rewrites a frozen wire shape.

- **I1 — Media ownership split (Slice 1 / Slice 5).** Section 1 assigned
  `render_role`/`render_message`/`render_content` to Slice 5, but plain
  chat could not render without the plain-text subset, and the frozen
  include order (Chat before Media) shadows Chat-module definitions.
  Slice 1 implemented only the plain-text subset in `media.rb`; Slice 5
  owns the full file at integration (Slice 5's version, including
  `Attachment#for_llm` text inlining and the `nil` tool-result case).
  Slice 1's spec doubles were updated at integration to stub `for_llm`,
  matching the real `Attachment` API.
- **I2 — Dimensions contradiction (Slice 4 probe).** Section 3.10 froze
  "dimensions has no native parameter, model-fixed". Live probes on
  Ollama 0.40.21 + `nomic-embed-text` contradict it: `dimensions: 512`
  returned 512-float vectors, `dimensions: 256` returned 256-float
  vectors. `render_embedding_payload` still raises the frozen
  `ArgumentError` (with a `NOTE:` comment recording the probe), and no
  dimensions support is implemented or documented. Dimensions support
  needs a further amendment before it is built. **Resolved by I12
  below: dimensions is passed through and live-spec'd.**
- **I3 — Spec-file naming tension.** Section 1 froze flat spec names
  (`ollama_native_media_spec.rb`, etc.) but the generator's
  `RSpec/SpecFilePathFormat` expects nested paths for `Native`
  describes. The frozen names were kept with scoped, documented
  disables. Slice 1's spec uses the nested path. Do not rename without
  amending this section.
- **I4 — Stand-ins retained.** Slice 2's `install_slice1_standins` and
  Slice 3's stubbed-HTTP cross-slice fakes are retained, labelled, at
  integration. The real seams are proven by their own slices' specs and
  by the live specs; the stand-ins only isolate streaming/tool-parse
  plumbing in unit specs.
- **I5 — `with_thinking(false)` at the chat layer.** At the protocol /
  daemon level, `think: false` returns no thinking field (Slice 2 probe,
  Q10 answered there). At the chat layer, `with_thinking(false)` raises
  `ArgumentError` because the model registry has no off control for
  this provider/model (`thinking_off_control` is not implemented and is
  not in this contract). No live `with_thinking(false)` example is
  claimed. Fixing it needs a contract amendment (reasoning metadata
  from Slice 4 and/or a provider override). **Resolved by I11 below:
  the provider implements `thinking_off_control`; no reasoning
  metadata is shipped.**
- **I6 — Malformed NDJSON (Slice 2 choice, spec-covered).** A complete
  non-object JSON line is logged and skipped (mirrors base SSE
  handling); an unparseable complete line raises `RubyLLM::Error`.
- **I7 — Stream-key precedence (Slice 3 choice, spec-covered).** A
  tool call carrying both `function.index` and a top-level `index`
  resolves `function.index` first, then top-level `index`, then `id`.
- **I8 — Scaffold specs retained.** The scaffold image/speech/video/
  moderation/rerank live specs (0 examples, empty matrices) were NOT
  deleted at integration. They are harmless and deleting them is
  deferred; they must not be cited as coverage.
- **I9 — Provider-tools chat-level check unverified.** `server_tool_aliases`
  is `nil` (asserted). No spec exercises the chat layer requesting a
  server tool, so the chat-level raise is unproven. See
  `docs/coverage.md`.
- **I10 — Live-spec assertion scope.** Two live assertions were
  relaxed at integration because they asserted model wording, not wire
  format: the schema spec no longer asserts an exact `name` value, and
  the tools spec no longer asserts the model quotes the stub's exact
  temperature/coordinate types. The wire-format assertions (exact
  keys, integer type, tool-call Hash arguments, tool-result round
  trip) are unchanged and are the proof claimed.

- **I11 — Thinking off control implemented (validation fix D1).**
  `OllamaNative.thinking_off_control` returns `{ enabled: false }`
  for any model id, so `Thinking::Config.disabled.resolve` no longer
  raises at the chat layer and `with_thinking(false)` sends
  `think: false`, proven live on `gemma4:12b-mlx` (no `thinking` field
  returned; live spec in `ollama_native_thinking_spec.rb`). No
  `reasoning_options` are shipped in the catalog: the daemon control
  is the boolean `think` field, and `render_think` already mapped a
  disabled config to `false`. This also answers open question Q10:
  `think: false` returns no thinking field. Section 3.5 is unchanged.
- **I12 — Dimensions passed through (validation fix D2).** Section
  3.10 is amended: `render_embedding_payload` passes `dimensions:`
  through as a top-level field (omitted when `nil`); the daemon
  honours it (512 -> 512 floats, proven live). The frozen
  `ArgumentError` and its `NOTE:` comment are removed. `task_type:` /
  `title:` rejection is unchanged.
- **I13 — Id-less tool-call ids synthesized (validation fix D4).**
  `parse_tool_calls` passes each call's array position to
  `parse_tool_call`, which synthesizes `ollama_native_tool_<position>`
  (falling back to the wire `function.index`, then 0) only when the
  wire carries no usable `id`. Explicit wire ids are kept, so
  duplicate explicit ids still raise via `ToolCall.index`. Streaming
  multi-tool fragmentation remains unproven (open question Q6).
- **I14 — README and docs finalised for the integrated branch
  (validation fix D3).** The Slice-5 branch language in the README
  opening paragraph is replaced with the integrated-branch status;
  the Thinking section's `with_thinking(false)` instruction is now
  true (see I11) and is marked as proven live; the Embeddings section
  states the D2 passthrough; the provider-options guidance now
  prefers `with_thinking` while recording that a provider-options
  `think:` is honoured by the base deep-merge (section 3.2) and must
  not be combined with `thinking:`. A fresh live plain-ask example
  (`What is 4 + 4?`) is recorded in a new cassette as live evidence
  at fix time. The gemspec placeholders (D5) are left untouched as a
  pre-publish gate; the gem must not be described as publishable.
