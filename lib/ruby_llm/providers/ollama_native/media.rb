# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Message rendering and attachment seams. Owned by Slice 5. See CONTRACT.md sections 2 and 3.
        module Media
          def render_role(role)
            raise NotImplementedError, "#{self.class} must implement #render_role"
          end

          def render_message(msg)
            raise NotImplementedError, "#{self.class} must implement #render_message"
          end

          def render_content(content, attachments = [])
            raise NotImplementedError, "#{self.class} must implement #render_content"
          end

          def supported_attachment?(attachment)
            %i[image text].include?(attachment.type)
          end
        end
      end
    end
  end
end
