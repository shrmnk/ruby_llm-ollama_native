# ruby_llm-ollama_native

RubyLLM provider gem for OllamaNative: Ollama's native `/api` surface, with
no `/v1` OpenAI-compatible dialect. Status: skeleton only. The native
protocol is unimplemented; every seam raises `NotImplementedError`. Do not
use this gem for chat, embeddings, or model listing yet.

The build contract — file ownership, frozen seam signatures, wire decisions,
unsupported operations, and open questions — is `CONTRACT.md`. Read it before
changing any protocol code.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'ruby_llm-ollama_native', require: 'ruby_llm/providers/ollama_native'
```

This gem targets RubyLLM `~> 2.2`.

## Configuration

```ruby
require 'ruby_llm/providers/ollama_native'

RubyLLM.configure do |config|
  config.ollama_native_api_base = ENV.fetch('OLLAMA_NATIVE_API_BASE', 'http://localhost:11434')
  # Optional. Sent as a Bearer token only when set; a local daemon needs none.
  config.ollama_native_api_key = ENV.fetch('OLLAMA_NATIVE_API_KEY', nil)
end
```

The base must be the bare Ollama origin, with no `/v1` suffix. A base ending
in `/v1` is rejected. The provider is local-only: it assumes model ids exist
(`assume_models_exist?` is `true`) because the catalog is dynamic, read from
the daemon's `/api/tags` and `/api/show` endpoints.

## Development

```sh
bundle install
bundle exec rspec
```

Live specs run against a local Ollama daemon only
(`http://127.0.0.1:11434`), with fake prompts and models already pulled.
Pull no models for this gem's specs, use no real keys, and make no network
calls beyond localhost. See `CONTRACT.md` section 5 for the spec conventions.
