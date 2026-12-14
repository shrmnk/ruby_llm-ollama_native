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
            'api/chat'
          end

          # rubocop:disable Lint/UnusedMethodArgument -- frozen dialect signature; citations/caching are accepted and ignored, CONTRACT.md sections 2.3/3.2
          # rubocop:disable-next Metrics/ParameterLists -- frozen dialect signature, CONTRACT.md section 2.3
          def render_payload(messages, tools:, temperature:, model:, stream: false, max_output_tokens: nil,
                             schema: nil, thinking: nil, citations: false, caching: nil, tool_prefs: nil)
            raise ArgumentError, 'Ollama has no thinking budget; use effort:' if thinking&.budget

            payload = {
              model: model.id,
              messages: messages.map { |message| render_message(message) },
              stream: stream
            }

            options = sampling_options(temperature, max_output_tokens)
            payload[:options] = options unless options.empty?
            apply_think(payload, thinking, model)
            apply_tools(payload, tools, tool_prefs)
            apply_format(payload, schema)
            payload
          end
          # rubocop:enable Lint/UnusedMethodArgument

          def parse_completion_body(data, raw:)
            finish_reason = normalize_finish_reason(data['done_reason'])
            wire_tool_calls = data.dig('message', 'tool_calls')

            Message.new(
              role: :assistant,
              content: data.dig('message', 'content'),
              thinking: Thinking.build(text: data.dig('message', 'thinking')),
              tool_calls: tool_calls_from(wire_tool_calls, raw: raw, finish_reason: finish_reason),
              finish_reason: finish_reason,
              model: data['model'],
              raw: raw,
              **parse_completion_usage(data)
            )
          end

          def parse_completion_usage(data)
            {
              input_tokens: data['prompt_eval_count'],
              output_tokens: data['eval_count'],
              cache_read_tokens: nil,
              cache_write_tokens: nil,
              thinking_tokens: nil,
              server_tool_use: {},
              reported_cost: nil
            }
          end

          def normalize_finish_reason(reason)
            return nil if reason.nil?

            FINISH_REASONS.fetch(reason.to_s) { reason.to_s.downcase.to_sym }
          end

          private

          def sampling_options(temperature, max_output_tokens)
            { temperature: temperature, num_predict: max_output_tokens }.compact
          end

          def apply_think(payload, thinking, model)
            return unless thinking

            think = render_think(thinking, model: model)
            payload[:think] = think unless think.nil?
          end

          def apply_tools(payload, tools, tool_prefs)
            return unless tools.any?

            validate_tool_prefs!(tool_prefs || {})
            payload[:tools] = tools.map { |_, tool| tool_for(tool) }
          end

          def apply_format(payload, schema)
            return unless schema

            format = render_schema(schema)
            payload[:format] = format unless format.nil?
          end

          # Slice 3 owns parse_tool_calls; its Step 0 stub raises for every
          # input, so delegate only when the body actually carries calls.
          # The 2.2.3 dialects return nil for parse_tool_calls(nil), which
          # is the value used here for the no-calls case.
          def tool_calls_from(wire_tool_calls, raw:, finish_reason:)
            return nil unless wire_tool_calls&.any?

            parse_tool_calls(wire_tool_calls, response: raw, finish_reason: finish_reason)
          end
        end
      end
    end
  end
end
