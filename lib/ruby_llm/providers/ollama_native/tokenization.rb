# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Token-counting and tokenization seams. Owned by Slice 5. See CONTRACT.md sections 2, 4, and 6.
        module Tokenization
          # rubocop:disable-next Metrics/ParameterLists -- frozen dialect signature, CONTRACT.md section 2.7
          def render_count_tokens_payload(messages, tools:, model:, tool_prefs: nil, thinking: nil, schema: nil,
                                          citations: false, caching: nil)
            raise NotImplementedError, "#{self.class} must implement #render_count_tokens_payload"
          end

          def count_tokens_url
            raise NotImplementedError, "#{self.class} must implement #count_tokens_url"
          end

          def parse_count_tokens_response(response)
            raise NotImplementedError, "#{self.class} must implement #parse_count_tokens_response"
          end

          def render_tokenization_payload(text, model:)
            raise NotImplementedError, "#{self.class} must implement #render_tokenization_payload"
          end

          def tokenization_url
            raise NotImplementedError, "#{self.class} must implement #tokenization_url"
          end

          def parse_tokenization_response(response, model:)
            raise NotImplementedError, "#{self.class} must implement #parse_tokenization_response"
          end
        end
      end
    end
  end
end
