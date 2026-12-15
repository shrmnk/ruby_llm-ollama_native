# Coverage and limitations — ruby_llm-ollama_native

What this gem does, what it provably does not do, and what is still
unproven. Every claim names its evidence. "Proven" means observed
against Ollama 0.40.22 with `gemma4:12b-mlx` on the local daemon
(earlier integration probes ran on 0.40.21)
(`http://127.0.0.1:11434`) unless stated otherwise. Anything else is
marked unproven and is not claimed in the README, in capability lists,
or in model matrices. The frozen source of truth is `CONTRACT.md`;
this document was finalised at integration and updated with the
validation fixes — cross-slice rows are checked against the integrated
suite, which is green.

## Operation status

| Operation | Status on this branch | Evidence / owner |
|---|---|---|
| Chat (`complete` / `render`) | **Implemented + proven live (Slice 1, integrated)** | POST `api/chat`, flat-counter usage, string-error mapping with no override. Live: gemma4:12b-mlx, `prompt_eval_count: 25`, `eval_count: 38`, `done_reason: "stop"`. |
| Streaming + thinking | **Implemented + proven live (Slice 2, integrated)** | NDJSON reader via `stream_events`; thinking fragments before content; `think: false` returns no thinking field at all (Q10, answered at protocol and chat layers, live-spec'd). Live: 63 lines / 57 thinking fragments by default; 6 lines / 0 thinking with `think: false`. String `think` levels unproven (Q7). |
| Tools + structured output | **Implemented + proven live (Slice 3, integrated)** | Parsed-object arguments, index-as-position replay, no `tool_call_id`; bare `format` schema. Live tool round-trip both legs; structured output conforming once, strictness unproven. |
| Model listing | **Implemented + proven live (Slice 4, integrated)** | `GET /api/tags` + `POST /api/show` per model; dynamic catalog; `CAPABILITY_MAP` reuse; `context_length` in metadata (dotted `model_info` keys handled). |
| Embeddings | **Implemented + proven live (Slice 4, integrated)** | POST `api/embed` success shape proven with `nomic-embed-text` (768-float vectors, `prompt_eval_count` token total, input order preserved). `dimensions:` is passed through (512 requested -> 512 floats, live-spec'd; see CONTRACT amendments I2/I12). Media input: `{text:}` proven; image/audio inputs return HTTP 501 on this model. |
| Media: images in chat | **Implemented + probed live (Slice 5)** | See probe record below. Unit specs: `spec/ruby_llm/providers/ollama_native_media_spec.rb`. |
| Media: text attachments | **Implemented, unit-spec only (Slice 5)** | Inlined into message text (blank-line separator, `<file>` wrapper via `Attachment#for_llm`). No live probe run; rendering is encoding-only. |
| Media: audio attachments | **Excluded — shape unproven (Slice 5)** | See probe record below. `supported_attachment?` returns `false` for `:audio`. |
| Media: video / documents / PDFs | **Unsupported (Slice 5)** | `supported_attachment?` returns `false`; base preprocessing handles them per the chat's `unsupported_attachment:` setting. No rendering path exists. |
| Token counting (`count_tokens`) | **Explicitly unsupported (Slice 5)** | No endpoint: 9 candidates probed, all HTTP 404. Seams raise `RubyLLM::Error`. See probe record below. |
| Tokenization (`tokenize`) | **Explicitly unsupported (Slice 5)** | Same probe as token counting. Seams raise `RubyLLM::Error`. |
| Manual compaction | **Explicitly unsupported** | No native endpoint. `RubyLLM::Error, "OllamaNative doesn't support manual compaction"`. |
| Judging / SystemOne | **Explicitly unsupported** | No native endpoint. `RubyLLM::Error, "OllamaNative doesn't support judgments"`. Stays on the `/v1` dialect under `:ollama`. |
| Speech generation | **Explicitly unsupported** | No native TTS endpoint. `RubyLLM::Error, "OllamaNative doesn't support speech generation"` (+ streaming-speech variant). Stays on `/v1` under `:ollama`; it is not this slice's to move. |
| Transcription | **Explicitly unsupported** | No native STT endpoint. `RubyLLM::Error, "OllamaNative doesn't support transcription"`. |
| Image generation | **Explicitly unsupported** | `RubyLLM::Error, "OllamaNative doesn't support image generation"`. |
| Video generation | **Explicitly unsupported** | `RubyLLM::Error, "OllamaNative doesn't support video generation"` for `animate_later`, `find_video_job`, `refresh_video_job`. |
| Moderation | **Explicitly unsupported** | `RubyLLM::Error, "OllamaNative doesn't support moderation"`. |
| Reranking | **Explicitly unsupported** | `RubyLLM::Error, "OllamaNative doesn't support reranking"`. |
| OCR | **Explicitly unsupported** | `RubyLLM::Error, "OllamaNative doesn't support OCR"`. |
| Explicit content caching | **Explicitly unsupported** | `RubyLLM::Error, "OllamaNative doesn't support explicit content caching"` for all four cache operations. |
| Batches | **Explicitly unsupported** | No batch protocol registered. `RubyLLM::Error, "ollama_native doesn't support batch requests"`; `batches?` is `false`. |
| File uploads | **Explicitly unsupported** | `files?` is `false`. `RubyLLM::Error, "ollama_native doesn't support file uploads"`. |
| Provider (server) tools | **Explicitly unsupported** | `server_tool_aliases` is `nil` (asserted). Chat-level `UnsupportedServerToolError` raise was NOT verified at integration (no spec exercises the chat layer with a server tool); do not claim it until verified. |

Unsupported-operation specs live in
`spec/ruby_llm/providers/ollama_native_unsupported_spec.rb` — one
example per operation asserting the exact error class and message.
Pending operations (chat, model listing, embeddings) are deliberately
not asserted there: their stubs raise the same `Error` today, but
their rows change when their slices land.

## Slice 5 probe record (15/12/2026, local daemon only)

Probes ran against `http://127.0.0.1:11434`, Ollama 0.40.21
(`GET /api/version` → `{"version": "0.40.21"}`), model
`gemma4:12b-mlx` only (already pulled; nothing pulled). Fake prompts
and synthetic fixtures only. Probe scripts were throwaway files under
`/tmp` on the Mac mini, not part of the gem.

Daemon state observed: `GET /api/tags` listed two models —
`gemma4:12b-mlx` with capabilities
`[completion, vision, audio, tools, thinking]`, runner `mlx`, and an
`nomic-embed-text:latest` embedding model (present on the daemon at
probe time; Slice 4's embed probe is a separate matter).
`POST /api/show` for `gemma4:12b-mlx` returned the same capabilities
and `thinking: {values: [false, true], default: true}`.

### Tokenize / token-count candidates — all 404

| Candidate | Response |
|---|---|
| `GET /api/tokenize` | HTTP 404, body `404 page not found` |
| `POST /api/tokenize` `{model, prompt}` | HTTP 404, body `404 page not found` |
| `POST /api/tokenize` `{model, messages}` | HTTP 404, body `404 page not found` |
| `POST /api/tokenization` `{model, prompt}` | HTTP 404, body `404 page not found` |
| `GET /api/count_tokens` | HTTP 404, body `404 page not found` |
| `POST /api/count_tokens` `{model, prompt}` | HTTP 404, body `404 page not found` |
| `POST /api/tokens` `{model, prompt}` | HTTP 404, body `404 page not found` |
| `GET /api/tokens` | HTTP 404, body `404 page not found` |
| `POST /api/encode` `{model, prompt}` | HTTP 404, body `404 page not found` |

The body is the Go router's plain `404 page not found`, not the native
`{"error": "..."}` envelope — these paths do not exist on the server.
**Decision: explicit non-support** (`CONTRACT.md` §6, question 1;
§4 row stays). The six seams in
`lib/ruby_llm/providers/ollama_native/tokenization.rb` raise
`RubyLLM::Error` with the §4 labels and this probe evidence. If a later
Ollama release adds an endpoint, it lands by contract amendment.

### Image attachments — proven live

Fixture: a synthetic 1×1 red PNG (69 bytes: PNG signature, IHDR,
single red RGB scanline, IEND), base64 in the message `images` array,
`stream: false`, `think: false`, `options: {temperature: 0,
num_predict: 32}` (probe 1) / `num_predict: 16` (probe 2).

| Probe | Result |
|---|---|
| "Reply with the single word FAKEIMAGE and nothing else. What colour is the single pixel…?" | HTTP 200, content exactly `"FAKEIMAGE"`, `done_reason: "stop"`, `prompt_eval_count: 102`, `eval_count: 2` |
| "What colour is the single pixel in the attached image? Answer with one word only." | HTTP 200, content `"Red"`, `done_reason: "stop"`, `prompt_eval_count: 96`, `eval_count: 1` |

The model read the pixel (not merely accepted the field): the
text-only spike probe reported `prompt_eval_count: 38` for a plain ask,
while the image calls reported 96–102, and the colour answer was
correct. This proves the `{content:, images: [base64]}` shape end to
end at the raw-HTTP level. The RubyLLM-level live chat spec for images
still needs Slice 1's render path; do not claim it until the
integrated live suite proves it.

### Audio attachments — not recognised, stays excluded

Fixture: a synthetic silent WAV (1,644 bytes: 44-byte RIFF header,
8000 Hz mono 16-bit, 800 zero samples), base64 in the message `images`
array — the only shape the spike names for native media — same
request shape as the image probes. Result: HTTP 200,
`done_reason: "stop"`, content
`"Please provide the audio file you are referring to so that I can
describe it for you."` The server accepted the request without error
but the model did not recognise the WAV bytes as audio; the `audio`
capability listed by `/api/tags` does not, by itself, prove a wire
shape. **Decision: audio stays excluded** from
`supported_attachment?` (`CONTRACT.md` §6, question 2). No other
audio field was probed — inventing field names was out of scope — so
no audio shape is claimed anywhere in this gem. Slice 4's embed-media
audio input is subject to the same probe before it is claimed.

## Open questions (CONTRACT.md §6) — status

| # | Question | Status | Owner |
|---|---|---|---|
| 1 | Token counting / tokenization | **Answered: explicit non-support** (probe above) | Slice 5 |
| 2 | Audio attachments | **Answered for chat: excluded, shape unproven** (probe above). Embed-media audio still open | Slice 5 (+ Slice 4 for embed media) |
| 3 | Embed success shape | **Resolved: embed success shape proven live** with `nomic-embed-text` (768-float vectors; `dimensions:` passed through, 512 requested -> 512 floats, live-spec'd; see status table and CONTRACT amendments I2/I12) | Slice 4 |
| 4 | `num_ctx` effect | Open. Accepted without error; effect unproven (no echo field) | Slices 1/2 |
| 5 | Schema strictness | Open. One conforming sample only; probe with a deliberately non-conforming schema | Slice 3 |
| 6 | Streaming tool-call fragmentation | Open. Frozen default: each line's `tool_calls` complete (`stream_keys: false`); needs a live streaming tool-call probe | Slices 2 + 3 |
| 7 | Thinking string levels | Open. `gemma4:12b-mlx` lists boolean values only; do not assert string levels on it | Slice 2 |
| 8 | `done_reason` beyond `"stop"` | Open. Only `"stop"` observed; add mappings by amendment when observed | Slice 1 |
| 9 | `keep_alive` default | Open. `"5m"` accepted; no default frozen; needs before/after latency measurement | Slice 1 |
| 10 | Thinking returned when `think: false` | **Resolved: `think: false` returns no thinking field**, proven at protocol and chat layers and live-spec'd via `with_thinking(false)` (see status table and CONTRACT amendments I5/I11). String `think` levels remain open (Q7) | Slice 2 |
| 11 | `prompt_eval_cached_count` and durations | Frozen as ignored. Revisit only if a consumer needs them, by amendment with a probe | Slice 1 |

## Limitations that are decisions, not gaps

- **Never the OpenAI-compatible dialect.** No `/v1` fallback exists for
  any operation, including unsupported ones. The content-part
  `image_url` shape never appears on the native path.
- **Local daemon only.** No Ollama Cloud, no remote-host support is
  claimed; the base is validated as a bare origin and the provider
  declares itself local.
- **Dynamic catalog only.** Model ids are assumed to exist; an id the
  daemon does not have fails at request time with the native String
  `error` envelope, not at configuration time.
- **No client-side token arithmetic.** Usage comes only from the
  daemon's flat counters on completed calls. There is no local
  tokenizer, no estimate, and no reuse of a previous call's counters.
- **Thinking has no budget.** `thinking.budget` raises `ArgumentError`
  (Slice 1); effort levels are model-defined.
- **No prompt caching parameters.** `citations:` and `caching:` are
  accepted and ignored, never emitted; `render_message` takes no
  `caching:` argument.
- **Scaffold live specs for unsupported operations are still present.**
  `spec/ruby_llm/image_spec.rb`, `speech_spec.rb`, `video_spec.rb`,
  `moderation_spec.rb`, and `rerank_spec.rb` define zero examples
  (empty matrices) and imply nothing. Per `CONTRACT.md` §1, Slice 5
  deletes them — with their matrices in `spec/support/models.rb` — in
  one coordinator-approved change at integration; `models.rb` is
  Slice 4-owned, so Slice 5 did not edit it on its branch. Deletion is
  owed before release, not done here.
- **Spec-file naming tension.** `CONTRACT.md` §1 freezes unit-spec
  file names (`ollama_native_media_spec.rb`,
  `ollama_native_tokenize_spec.rb`) that trip the generator's
  `RSpec/SpecFilePathFormat` convention (which expects
  `ollama_native/native*_spec.rb`). Slice 5 kept the frozen names and
  scoped a documented RuboCop disable in each file. The coordinator
  reconciles this at integration (rename files by amendment, or amend
  the RuboCop configuration, which is coordinator-owned). The same
  tension will apply to Slices 2–4's spec files.
