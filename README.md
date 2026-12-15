# ruby_llm-ollama_native

A RubyLLM provider gem for Ollama's native `/api` surface — the bare-origin
HTTP API a local Ollama daemon serves — with no OpenAI-compatible dialect
and no fallback to one. It speaks only the native wire format: plain-string
message content, base64 images in a message `images` array, NDJSON streaming,
and flat usage counters. It never contacts Ollama Cloud.

Status: **in development, unreleased, on the integration branch.**
All five slices have landed and the integrated suite is green: chat,
streaming, tools, model listing, embeddings, media rendering, and the
explicitly-unsupported declarations are implemented. The build contract
in [`CONTRACT.md`](CONTRACT.md) records the frozen seam signatures and
wire decisions, including the validation-fix amendments I11-I14. See
[`docs/coverage.md`](docs/coverage.md) for exactly what is proven, what
is pending, and what is explicitly unsupported. The gem was independently re-validated MERGE-READY (local-only) at
13:33 SGT on 15 Dec 2026 on the validation-fix head `cf4e178`
(244 examples, 0 failures; D1-D4 live-probed). The code is published on GitHub at
https://github.com/shrmnk/ruby_llm-ollama_native; the gem itself
is not on RubyGems and is not wired into any application.
Benchmarks must be re-run on the fixed head before any performance
claim, and RubyGems publishing has not happened.

This gem targets RubyLLM `~> 2.2` and Ruby `>= 3.2`. It is a community
provider gem: it is not part of RubyLLM core, and no RubyGems publish or
pull request to RubyLLM core has happened. The gemspec now carries
the author name, the GitHub no-reply email, and the public repo
homepage.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'ruby_llm-ollama_native', require: 'ruby_llm/providers/ollama_native'
```

And then run:

```sh
bundle install
```

Or install it directly (only once published to RubyGems - not yet):

```sh
gem install ruby_llm-ollama_native
```

## Configuration

```ruby
require 'ruby_llm/providers/ollama_native'

RubyLLM.configure do |config|
  config.ollama_native_api_base = ENV.fetch('OLLAMA_NATIVE_API_BASE', 'http://localhost:11434')
  # Optional. Sent as a Bearer token only when set; a local daemon needs none.
  config.ollama_native_api_key = ENV.fetch('OLLAMA_NATIVE_API_KEY', nil)
end
```

The base must be the **bare Ollama origin** — no path suffix. A base ending
in `/v1` is rejected with a `ConfigurationError`: that base belongs to the
separate `:ollama` provider, and this gem never reinterprets it as native.
There is no implicit default base; an unset base raises at provider
construction. The provider is local-only (`local?` is `true`) and assumes
model ids exist (`assume_models_exist?` is `true`), because the catalog is
dynamic — only models pulled into the local daemon exist. Full detail,
including provider options, is in
[`docs/configuration.md`](docs/configuration.md).

## Usage

Registering the gem makes `:ollama_native` available as a provider slug
alongside RubyLLM's built-in providers. Pick it per chat (or per call):

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
response = chat.ask("What's 2 + 2?")
response.content # => "4"
```

All examples below use fake prompts and the locally pulled
`gemma4:12b-mlx` model. Slice notes below record which slice owns each
surface; all of them have landed on the integration branch.

### Chat

Slice 1. Plain text in, plain text out; usage comes from the native flat
counters (`prompt_eval_count` / `eval_count`).

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
chat.ask('Who created the programming language Ruby?')
chat.ask('What year was Ruby first released?')
```

### Streaming

Slice 2. Streaming is NDJSON, not server-sent events: one JSON object per
line, thinking fragments first, the final line carrying the usage
counters. The block receives a `RubyLLM::Chunk` per line and the call
still returns the accumulated message.

```ruby
chunks = []
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
response = chat.ask('Count from 1 to 3') { |chunk| chunks << chunk }
```

### Tools

Slice 3. Tool definitions use the function shape, and tool arguments
arrive as parsed objects, not JSON strings. Tool results are `role:
"tool"` messages with string content and no `tool_call_id`.

```ruby
class FakeWeather < RubyLLM::Tool
  description 'Gets current weather for a location'
  parameter :latitude, description: 'Latitude'
  parameter :longitude, description: 'Longitude'

  def execute(latitude:, longitude:)
    "Current weather at #{latitude}, #{longitude}: 15°C, Wind: 10 km/h"
  end
end

chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
             .with_tools(FakeWeather)
chat.ask("What's the weather in Berlin? Use 52.5200, 13.4050.")
```

There is no `tool_choice` field and no parallel-call restriction on the
native surface: asking for `choice: :none` / `:required` or `calls: :one`
raises `ArgumentError` instead of being silently ignored.

### Thinking

Slice 2. Thinking is a first-class native field (`think` on the request,
`message.thinking` on the response), not tag-splitting. For
`gemma4:12b-mlx` thinking defaults on; turn it off per chat with:

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
             .with_thinking(false)
```

Turning thinking off this way is proven live on `gemma4:12b-mlx`:
the response carries no `thinking` field (validation fix D1).

Effort levels are model-defined strings discovered via `/api/show`
(Slice 4); only boolean thinking values are proven for
`gemma4:12b-mlx`, so do not assume a string level works on it. A thinking
budget is not a native concept and raises
`ArgumentError, 'Ollama has no thinking budget; use effort:'`.

### Structured output

Slice 3. A schema becomes the native bare `format` field — no
`response_format` envelope, no `json_schema` wrapper, no `strict` flag.
Whether the daemon enforces the schema or merely guides generation is
unproven (one conforming sample); do not assume strict-mode equivalence
with OpenAI.

```ruby
person_schema = {
  type: 'object',
  properties: { name: { type: 'string' }, age: { type: 'integer' } },
  required: %w[name age],
  additionalProperties: false
}

response = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
                  .with_schema(person_schema)
                  .ask('Generate a person named John who is 30 years old')
response.parsed # => {"name" => "John", "age" => 30}
```

### Images

Slice 5. Images travel as base64 strings in the
message `images` array, on a vision-capable model. Attach with `with:`:

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
chat.ask('What colour is the single pixel in the attached image?', with: 'path/to/fake-image.png')
```

Text attachments are inlined into the message text after the prompt,
separated by a blank line. Audio attachments are **not** supported: the
native audio shape is unproven (see below), and `supported_attachment?`
returns `false` for `:audio`, so the chat's unsupported-attachment
handling applies. No video, document, or PDF rendering exists.

### Embeddings

Slice 4. Endpoint `POST api/embed` with `{model:, input:}`.
`dimensions:` is passed through to the daemon, which honours it
(512 requested returned 512-float vectors with `nomic-embed-text`;
768-float vectors without it), and `task_type:` / `title:` are
rejected before the protocol runs. The success shape is proven
live with `nomic-embed-text` (input order preserved).

```ruby
embedding = RubyLLM.embed(
  "Ruby is a programmer's best friend",
  model: 'fake-embed-model', provider: :ollama_native, assume_model_exists: true
)
embedding.vectors # => [...]
```

### Model listing

Slice 4. The catalog is read live from `GET api/tags` plus one
`POST api/show` per model; there is no registry file to consult first.
A `show` failure for one model yields no capabilities for that model
rather than failing the whole listing.

## Token counting and tokenization: explicitly unsupported

There is **no** tokenize or token-count endpoint on Ollama's native
`/api` surface. Slice 5 probed nine candidates against Ollama 0.40.21
(`GET`/`POST /api/tokenize`, `/api/tokenization`, `/api/count_tokens`,
`/api/tokens`, `/api/encode`) — every one returned HTTP 404
`404 page not found`. `count_tokens` and `tokenize` therefore raise
`RubyLLM::Error` (`OllamaNative doesn't support token counting` /
`... doesn't support text tokenization`) with the probe evidence in the
message. Token counts are never estimated client-side, and `count_tokens`
must never be faked from a previous call's `prompt_eval_count`. If a
later Ollama release adds a native endpoint, it lands by contract
amendment. See [`docs/coverage.md`](docs/coverage.md) for the full
probe record.

## Unsupported operations

The following have no native endpoint and fail loudly as
`RubyLLM::Error` (or `UnsupportedServerToolError` for provider tools),
never by falling back to another dialect:

manual compaction, judging (SystemOne), speech generation, transcription,
image generation, video generation, moderation, reranking, OCR, explicit
content caching, batches, and file uploads. Provider (server) tools are
not supported: `server_tool_aliases` is `nil`. The full list, with the
exact error for each call path, is in
[`docs/coverage.md`](docs/coverage.md). Operations that stay on the
OpenAI-compatible dialect under the separate `:ollama` provider —
compaction, judging, and speech — stay there; this gem does not offer
them.

## Provider options

Native sampling, residency, and logging controls travel through
`with_provider_options`, nested exactly as the native payload nests them
(see [`docs/configuration.md`](docs/configuration.md)):

```ruby
chat.with_provider_options(
  options: { num_ctx: 4096, temperature: 0, num_predict: 64 },
  keep_alive: '5m'
)
```

`options` keys are accepted by the daemon without error; acceptance is
not proof a key took effect — `num_ctx` in particular has no echo field
and its effect is unproven. Prefer `with_thinking` for thinking control
(it works, including `with_thinking(false)` — see Thinking above). A
`think:` value passed through provider options is honoured at the wire
level by the base deep-merge, but it is not the documented thinking
API and must not be combined with `with_thinking`: a collision is
caller error, and the deep-merged value wins (see CONTRACT.md
section 3.2).

## Development

```sh
bundle install
bundle exec rake # RuboCop, Flay, ArchSpec, specs
bundle exec rspec
```

Live specs run against a local Ollama daemon only
(`http://127.0.0.1:11434`), with fake prompts and models already pulled.
Pull no models for this gem's specs, use no real keys, and make no
network calls beyond localhost. See `CONTRACT.md` section 5 for the spec
conventions, and [`docs/coverage.md`](docs/coverage.md) for what each
slice still owes.

## Maintainer

The maintainer is Sherman K. Please report bugs, ask questions, and make
requests via GitHub Issues at
https://github.com/shrmnk/ruby_llm-ollama_native/issues. Do not email
the maintainer — the gemspec address (`shrmnk@users.noreply.github.com`)
cannot receive mail.

## License

MIT. See [`LICENSE`](LICENSE).
