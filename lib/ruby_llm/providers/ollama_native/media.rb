# frozen_string_literal: true

require 'json'

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Message rendering and attachment seams. Slice 5 owns the full
        # media scope; Slice 1 implements the plain-text subset only, so
        # plain chat can render, following CONTRACT.md sections 2.7 and
        # 3.7. Slice 5 owns audio/document handling and may amend the
        # text-attachment separator chosen below.
        module Media
          def render_role(role)
            role.to_s
          end

          def render_message(msg)
            return { role: 'tool', content: tool_result_content(msg.content) } if msg.tool_result?

            wire = {
              role: render_role(msg.role),
              content: message_text(msg)
            }
            images = image_data(msg.attachments)
            wire[:images] = images if images.any?
            wire[:tool_calls] = render_tool_calls(msg.tool_calls) if msg.tool_call?
            wire
          end

          def render_content(content, attachments = []) # rubocop:disable Lint/UnusedMethodArgument -- frozen signature; attachments are accepted and ignored here, CONTRACT.md section 2.7
            content.to_s
          end # rubocop:enable Lint/UnusedMethodArgument

          def supported_attachment?(attachment)
            %i[image text].include?(attachment.type)
          end

          private

          # Text attachments are inlined after the message text, in
          # attachment order. Separator: a blank line between parts.
          def message_text(msg)
            parts = [render_content(msg.content, msg.attachments)]
            parts.concat(msg.attachments.select { |attachment| attachment.type == :text }
                                     .map { |attachment| attachment.content.to_s })
            parts.reject(&:empty?).join("\n\n")
          end

          def image_data(attachments)
            attachments.select { |attachment| attachment.type == :image }.map(&:encoded)
          end

          def tool_result_content(content)
            case content
            when Hash, Array then JSON.generate(content)
            else content.to_s
            end
          end
        end
      end
    end
  end
end
