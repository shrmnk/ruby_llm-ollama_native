# Examples — ruby_llm-ollama_native

Runnable sketches for the integrated gem, using fake prompts and the
locally pulled `gemma4:12b-mlx` model. Every example assumes the
configuration in the README (bare-origin base, local daemon). Examples
are labelled with the slice that owns the code they exercise. All five
slices have landed on the integration branch, the integrated suite is
green, and the D1-D4 validation fixes are merged, so every example
exercises code that exists on this branch. No example uses real data,
real keys, or any host beyond `localhost`.

```ruby
require 'ruby_llm/providers/ollama_native'

RubyLLM.configure do |config|
  config.ollama_native_api_base = ENV.fetch('OLLAMA_NATIVE_API_BASE', 'http://localhost:11434')
end
```

## Basic chat (Slice 1)

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
response = chat.ask("What's 2 + 2?")
response.content        # => "4"
response.role           # => :assistant
response.tokens.input   # => prompt_eval_count from the native body
response.tokens.output  # => eval_count (thinking tokens included; no separate thinking count)
response.raw.status     # => 200
```

Multi-turn: the same `chat` keeps the transcript; messages are sent in
input order with no reordering, grouping, or system-message hoisting.

```ruby
chat.ask('Who created the programming language Ruby?')
chat.ask('What year was Ruby first released?')
```

## Streaming (Slice 2)

```ruby
chunks = []
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
response = chat.ask('Count from 1 to 3') { |chunk| chunks << chunk }
chunks.first # => a RubyLLM::Chunk
# The accumulated response still carries the full content, thinking, and usage.
```

## Tools (Slice 3)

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
response = chat.ask("What's the weather in Berlin? Use 52.5200, 13.4050.")
chat.messages.any?(&:tool_call?) # => true
```

Tool-choice restrictions are rejected, not ignored: requesting a
non-`auto` tool choice or a single-call restriction through the chat's
tool-preference options raises `ArgumentError` with the frozen messages
in `CONTRACT.md` §3.6, because the native surface has no `tool_choice`
or `parallel_tool_calls` field.

## Thinking (Slice 2)

Thinking defaults on for `gemma4:12b-mlx`. Disable it per chat:

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native,
                    assume_model_exists: true).with_thinking(false)
response = chat.ask("What's 2 + 2?")
response.thinking # => nil when the daemon returns no thinking field
```

With thinking left on, reasoning arrives separately from content:

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
response = chat.ask("What's 2 + 2?")
response.thinking.text # => the model's reasoning text (Thinking object)
```

Effort levels are model-defined and discovered via `/api/show`;
`gemma4:12b-mlx` lists boolean values only, so a string effort must
not be assumed to work on it. A budget is never valid:

```ruby
# Raises ArgumentError, 'Ollama has no thinking budget; use effort:'
chat.with_thinking(budget: 100)
```

## Structured output (Slice 3)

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

## Images (Slice 5)

Images go to a vision-capable model as base64 in the message `images`
array. The rendering code and the end-to-end chat render path are both
implemented on this branch and proven live (1x1 red PNG -> "Red";
see docs/coverage.md probe record).

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
response = chat.ask(
  'What colour is the single pixel in the attached image? Answer with one word only.',
  with: 'path/to/fake-image.png'
)
response.content # => "Red" (for the 1x1 red PNG used in the Slice 5 live probe)
```

Text attachments are inlined after the prompt text, separated by a
blank line:

```ruby
chat.ask('Summarise the attached note.', with: 'path/to/fake-note.txt')
```

Audio, video, document, and PDF attachments are not rendered. Audio
in particular is excluded until a native audio shape is proven; pass
an audio file and the chat's unsupported-attachment handling applies
(drop/replace per configuration), never a guessed base64 field.

## Embeddings (Slice 4)

Shape unproven until Slice 4 probes a pulled embedding model. The
call shape below is the frozen one; do not run it against this branch
and expect vectors.

```ruby
embedding = RubyLLM.embed(
  "Ruby is a programmer's best friend",
  model: 'fake-embed-model', provider: :ollama_native, assume_model_exists: true
)
embedding.vectors # => [...]
```

`dimensions:` is passed through to the daemon (512 requested returned 512 floats); `task_type:` /
`title:` are rejected before the protocol runs.

## Model listing (Slice 4)

```ruby
provider = RubyLLM::Provider.resolve!(:ollama_native).new(RubyLLM.config)
models = provider.list_models # GET /api/tags + POST /api/show per model
models.map(&:id) # => e.g. ["gemma4:12b-mlx", ...] — only pulled models exist
```

## Provider options (Slices 1–2)

```ruby
chat = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
             .with_provider_options(
               options: { num_ctx: 4096, temperature: 0, num_predict: 64 },
               keep_alive: '5m'
             )
```

See `configuration.md` for the nesting rules and the unproven-effect
caveat on `options` keys.

## Handling unsupported operations (Slice 5)

Unsupported calls fail fast with `RubyLLM::Error` — rescue it, do not
retry against another dialect:

```ruby
begin
  RubyLLM::Provider.resolve!(:ollama_native).new(RubyLLM.config)
         .then { |provider| provider.create_batch([]) }
rescue RubyLLM::Error => e
  e.message # => "ollama_native doesn't support batch requests"
end

# Token counting: no endpoint exists; there is nothing to fall back to.
# Count tokens from a completed call's usage counters instead:
response.tokens.input # => prompt_eval_count, set only after a real call
```

## What not to do

- Do not point the base at a `/v1` URL. Configuration rejects it.
- Do not estimate tokens locally and present them as provider counts.
- Prefer `with_thinking` for thinking control; a `think:` passed via provider options is honoured by the base deep-merge but is not the documented API — do not combine the two.
- Do not expect speech, transcription, image/video generation,
  moderation, reranking, OCR, caching, batches, or file uploads from
  this provider. Use the `:ollama` provider (OpenAI-compatible dialect)
  where those operations live, or another provider entirely.
