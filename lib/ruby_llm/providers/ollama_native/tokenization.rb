# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Token-counting and tokenization seams. Owned by Slice 5.
        # See CONTRACT.md sections 2.7, 4, and 6 (question 1).
        #
        # DECISION: explicit non-support. No tokenize or token-count
        # endpoint exists on Ollama's native `/api` surface as probed
        # 15 Dec 2026 against the local daemon (Ollama 0.40.21,
        # gemma4:12b-mlx). Every candidate below returned HTTP 404 with
        # the plain body "404 page not found" (the Go router default,
        # not the native `{"error": ...}` envelope):
        #
        #   GET  /api/tokenize, POST /api/tokenize {model, prompt},
        #   POST /api/tokenize {model, messages},
        #   POST /api/tokenization {model, prompt},
        #   GET  /api/count_tokens, POST /api/count_tokens {model, prompt},
        #   POST /api/tokens {model, prompt}, GET /api/tokens,
        #   POST /api/encode {model, prompt}
        #
        # The six seams therefore raise RubyLLM::Error directly, using
        # the section 4 labels ("token counting" / "text tokenization")
        # so callers see the same failure the base
        # UnsupportedOperations conversion would produce, with the
        # probe evidence attached. No client-side estimate is ever
        # presented as a provider count, and `count_tokens` must never
        # be faked from a previous call's `prompt_eval_count`.
        # If a later Ollama release adds a native endpoint, this file
        # is where the endpoint implementation lands, by contract
        # amendment; until then the section 4 row stays as written.
        # rubocop:disable Lint/UnusedMethodArgument -- seam signatures are frozen (CONTRACT.md section 2.7)
        # and every seam raises by design; the arguments are part of the call-site contract, not the body.
        module Tokenization
          # rubocop:disable-next Metrics/ParameterLists -- frozen dialect signature, CONTRACT.md section 2.7
          def render_count_tokens_payload(messages, tools:, model:, tool_prefs: nil, thinking: nil, schema: nil,
                                          citations: false, caching: nil)
            raise token_counting_error
          end

          def count_tokens_url
            raise token_counting_error
          end

          def parse_count_tokens_response(response)
            raise token_counting_error
          end

          def render_tokenization_payload(text, model:)
            raise tokenization_error
          end

          def tokenization_url
            raise tokenization_error
          end

          def parse_tokenization_response(response, model:)
            raise tokenization_error
          end

          private

          def token_counting_error
            RubyLLM::Error.new(
              "#{@provider.name} doesn't support token counting: no token-count endpoint exists " \
              'on Ollama\'s native /api surface as probed against Ollama 0.40.21 ' \
              '(GET/POST /api/tokenize, /api/tokenization, /api/count_tokens, /api/tokens and ' \
              '/api/encode all returned HTTP 404).'
            )
          end

          def tokenization_error
            RubyLLM::Error.new(
              "#{@provider.name} doesn't support text tokenization: no tokenize endpoint exists " \
              'on Ollama\'s native /api surface as probed against Ollama 0.40.21 ' \
              '(GET/POST /api/tokenize, /api/tokenization, /api/count_tokens, /api/tokens and ' \
              '/api/encode all returned HTTP 404).'
            )
          end
        end
        # rubocop:enable Lint/UnusedMethodArgument
      end
    end
  end
end
