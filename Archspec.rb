# frozen_string_literal: true

source 'lib/**/*.rb'

component :provider,
          in: %w[
            lib/ruby_llm/providers/ollama_native.rb
            lib/ruby_llm/providers/ollama_native/**/*.rb
          ],
          namespace: 'RubyLLM::Providers::OllamaNative'

provider.cannot_reference_constants 'RSpec', 'WebMock', 'VCR'

preset :ruby_conventions
