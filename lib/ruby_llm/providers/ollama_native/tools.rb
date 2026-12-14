# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Tool and structured-output seams. Owned by Slice 3. See CONTRACT.md sections 2 and 3.
        module Tools
          def tool_for(tool)
            raise NotImplementedError, "#{self.class} must implement #tool_for"
          end

          def render_tool_calls(tool_calls)
            raise NotImplementedError, "#{self.class} must implement #render_tool_calls"
          end

          def parse_tool_calls(tool_calls, parse_arguments: true, response: nil, finish_reason: nil,
                               stream_keys: false)
            raise NotImplementedError, "#{self.class} must implement #parse_tool_calls"
          end

          def parse_tool_call(call, parse_arguments:, response:, finish_reason:)
            raise NotImplementedError, "#{self.class} must implement #parse_tool_call"
          end

          def build_tool_choice(tool_choice)
            raise NotImplementedError, "#{self.class} must implement #build_tool_choice"
          end

          def render_tool_approval_response(tool_call, approved:, note: nil)
            raise NotImplementedError, "#{self.class} must implement #render_tool_approval_response"
          end

          def validate_tool_prefs!(tool_prefs)
            raise NotImplementedError, "#{self.class} must implement #validate_tool_prefs!"
          end

          def render_schema(schema)
            raise NotImplementedError, "#{self.class} must implement #render_schema"
          end
        end
      end
    end
  end
end
