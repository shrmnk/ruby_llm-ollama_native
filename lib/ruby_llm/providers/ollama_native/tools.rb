# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Tool and structured-output seams. Owned by Slice 3. See CONTRACT.md sections 2 and 3.
        # rubocop:disable-next Metrics/ModuleLength -- Slice 3 owns this single file per CONTRACT.md section 1; I13 adds the id synthesis helper here
        module Tools
          # Empty-parameters schema: no additionalProperties, no strict key (CONTRACT.md 3.6).
          EMPTY_PARAMETERS_SCHEMA = { 'type' => 'object', 'properties' => {}, 'required' => [] }.freeze

          def tool_for(tool)
            schema = parameters_schema_for(tool)
            schema = EMPTY_PARAMETERS_SCHEMA if empty_parameters_schema?(schema)

            {
              type: 'function',
              function: {
                name: tool.name,
                description: tool.description,
                parameters: schema
              }
            }
          end

          def render_tool_calls(tool_calls)
            return nil unless tool_calls&.any?

            tool_calls.each_with_index.map do |tool_call, position|
              {
                id: tool_call.provider_call_id,
                type: 'function',
                function: {
                  index: position,
                  name: tool_call.name,
                  arguments: tool_call.arguments
                }
              }
            end
          end

          def parse_tool_calls(tool_calls, parse_arguments: true, response: nil, finish_reason: nil,
                               stream_keys: false)
            return nil unless tool_calls&.any?

            calls = tool_calls.each_with_index.map do |call, position|
              [stream_key_for(call),
               parse_tool_call(call, parse_arguments:, response:, finish_reason:, position:)]
            end
            return calls.to_h if stream_keys

            ToolCall.index(calls.map(&:last), by: :provider_call_id)
          end

          def parse_tool_call(call, parse_arguments:, response:, finish_reason:, position: nil)
            arguments = call.dig('function', 'arguments')
            parsed = { arguments: arguments }
            parsed = ToolCall.parse_arguments(arguments, response:, finish_reason:) if parse_arguments
            ToolCall.new(provider_call_id: call_id_for(call, position),
                         name: call.dig('function', 'name'), **parsed)
          end

          def build_tool_choice(tool_choice)
            return nil if tool_choice.nil? || choice_auto?(tool_choice)

            raise ArgumentError, tool_choice_message(tool_choice)
          end

          def render_tool_approval_response(tool_call, approved:, note: nil) # rubocop:disable Lint/UnusedMethodArgument -- frozen signature, CONTRACT.md section 2.5
            { role: 'tool', content: approved ? 'Approved' : (note || 'Denied') }
          end

          def validate_tool_prefs!(tool_prefs)
            return nil if tool_prefs.nil?

            validate_tool_choice!(tool_prefs[:choice] || tool_prefs['choice'])
            validate_tool_calls!(tool_prefs[:calls] || tool_prefs['calls'])
            nil
          end

          def render_schema(schema)
            return nil if schema.nil?
            return schema if schema.is_a?(String) || (!schema.key?(:schema) && !schema.key?('schema'))

            schema[:schema] || schema['schema']
          end

          private

          def parameters_schema_for(tool)
            tool.parameters_schema || schema_from_parameters(tool.declared_parameters)
          end

          def schema_from_parameters(parameters)
            definition = RubyLLM::Tool::SchemaDefinition.from_parameters(parameters)
            definition&.json_schema || EMPTY_PARAMETERS_SCHEMA
          end

          def empty_parameters_schema?(schema)
            return false unless schema.is_a?(Hash)

            properties = schema['properties'] || schema[:properties]
            required = schema['required'] || schema[:required]
            properties == {} && (required.nil? || required == [])
          end

          def stream_key_for(call)
            function = call['function']
            index = function['index'] if function.is_a?(Hash)
            index || call['index'] || call['id']
          end

          # The daemon normally supplies a wire `id` per call, but an
          # id-less wire call must not collapse with another id-less
          # call in ToolCall.index (validation defect D4, CONTRACT
          # amendment I13). Synthesize a position-based id only when
          # the wire carries none; an explicit wire id is always kept,
          # so duplicate explicit ids still raise.
          def call_id_for(call, position)
            id = call['id']
            return id if id && !(id.respond_to?(:empty?) && id.empty?)

            "ollama_native_tool_#{position || call.dig('function', 'index') || 0}"
          end

          def validate_tool_choice!(choice)
            raise ArgumentError, tool_choice_message(choice) unless choice.nil? || choice_auto?(choice)
          end

          def validate_tool_calls!(calls)
            raise ArgumentError, parallel_tool_calls_message(calls) unless calls.nil? || calls_many?(calls)
          end

          def choice_auto?(choice)
            choice == :auto || (choice.is_a?(String) && choice.to_sym == :auto)
          end

          def calls_many?(calls)
            calls == :many || (calls.is_a?(String) && calls.to_sym == :many)
          end

          def tool_choice_message(choice)
            "ollama_native does not support tool_choice: #{choice.inspect} " \
              '(native /api/chat has no tool_choice field)'
          end

          def parallel_tool_calls_message(calls)
            "ollama_native does not support parallel_tool_calls restriction: #{calls.inspect} " \
              '(native /api/chat has no parallel_tool_calls field)'
          end
        end
      end
    end
  end
end
