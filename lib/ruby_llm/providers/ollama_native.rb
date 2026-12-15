# frozen_string_literal: true

require 'ruby_llm'
require_relative 'ollama_native/protocol'

module RubyLLM
  module Providers
    # Ollama's native /api surface. This provider never speaks the
    # OpenAI-compatible /v1 dialect; see CONTRACT.md.
    class OllamaNative < Provider
      protocol :native, Native

      def api_base
        configured_api_base(:ollama_native_api_base, example: 'http://localhost:11434', endpoints: %r{/v1\z})
      end

      def headers
        return {} unless @config.ollama_native_api_key

        { 'Authorization' => "Bearer #{@config.ollama_native_api_key}" }
      end

      class << self
        # The native /api/chat `think` field accepts `false` for any
        # model: /api/show reports boolean thinking values for
        # gemma4:12b-mlx. Returning the disabled control lets
        # Thinking::Config#disable resolve instead of raising "no off
        # control" at the chat layer (validation defect D1, CONTRACT
        # amendment I11). No reasoning_options are shipped: the daemon
        # control is the boolean `think` field, not registry options.
        def thinking_off_control(_model_id) # :nodoc:
          { enabled: false }
        end

        def configuration_options
          %i[ollama_native_api_base ollama_native_api_key]
        end

        def configuration_requirements
          %i[ollama_native_api_base]
        end

        def local?
          true
        end

        def assume_models_exist?
          true
        end
      end
    end
  end
end

RubyLLM::Provider.register :ollama_native, RubyLLM::Providers::OllamaNative,
                           models: File.expand_path('../../../models.json', __dir__)
