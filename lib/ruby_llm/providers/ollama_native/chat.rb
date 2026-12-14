# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Core chat seams. Owned by Slice 1. See CONTRACT.md sections 2 and 3.
        module Chat
          FINISH_REASONS = {
            'stop' => :stop
          }.freeze

          def completion_url
            raise NotImplementedError, "#{self.class} must implement #completion_url"
          end

          # rubocop:disable-next Metrics/ParameterLists -- frozen dialect signature, CONTRACT.md section 2.3
          def render_payload(messages, tools:, temperature:, model:, stream: false, max_output_tokens: nil,
                             schema: nil, thinking: nil, citations: false, caching: nil, tool_prefs: nil)
            raise NotImplementedError, "#{self.class} must implement #render_payload"
          end

          def parse_completion_body(data, raw:)
            raise NotImplementedError, "#{self.class} must implement #parse_completion_body"
          end

          def parse_completion_usage(data)
            raise NotImplementedError, "#{self.class} must implement #parse_completion_usage"
          end

          def normalize_finish_reason(reason)
            raise NotImplementedError, "#{self.class} must implement #normalize_finish_reason"
          end
        end
      end
    end
  end
end
