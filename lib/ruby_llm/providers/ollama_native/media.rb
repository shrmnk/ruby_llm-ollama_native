# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Message rendering and attachment seams. Owned by Slice 5.
        # See CONTRACT.md sections 2.7 and 3.7.
        #
        # Wire shape, probed 15 Dec 2026 against the local daemon
        # (Ollama 0.40.21, gemma4:12b-mlx): text is a plain String and
        # images are base64 Strings in an `images` array on the message.
        # The OpenAI content-part shape (`type: 'image_url'`) never
        # appears on this path. A 1x1 red PNG sent this way was read
        # live (the model answered "Red" to a one-word colour question).
        #
        # Audio attachments stay excluded from `supported_attachment?`:
        # a synthetic silent WAV sent in the `images` array was accepted
        # with HTTP 200 but not recognised as audio (the model asked for
        # the audio file), so no native audio shape is proven. See
        # CONTRACT.md section 6, question 2.
        module Media
          # Separator joining the message text to each inlined text
          # attachment, and text attachments to each other. Frozen by
          # this slice and recorded in the media unit specs.
          TEXT_ATTACHMENT_SEPARATOR = "\n\n"

          def render_role(role)
            role.to_s
          end

          def render_message(msg)
            return render_tool_message(msg) if msg.role.to_sym == :tool

            rendered = { role: render_role(msg.role), content: message_content(msg) }
            images = image_data(msg)
            rendered[:images] = images if images.any?
            rendered[:tool_calls] = render_tool_calls(msg.tool_calls) if msg.tool_call?
            rendered
          end

          def render_content(content, _attachments = [])
            return '' if content.nil?

            content.to_s
          end

          def supported_attachment?(attachment)
            %i[image text].include?(attachment.type)
          end

          private

          def message_content(msg)
            segments = [render_content(msg.content)]
            segments.concat(text_attachment_contents(msg))
            segments.reject(&:empty?).join(TEXT_ATTACHMENT_SEPARATOR)
          end

          def text_attachment_contents(msg)
            msg.attachments.select { |attachment| attachment.type == :text }.map(&:for_llm)
          end

          def image_data(msg)
            msg.attachments.select { |attachment| attachment.type == :image }.map(&:encoded)
          end

          def render_tool_message(msg)
            { role: render_role(msg.role), content: tool_result_content(msg.content) }
          end

          def tool_result_content(content)
            case content
            when Hash, Array then JSON.generate(content)
            when nil then ''
            else content.to_s
            end
          end
        end
      end
    end
  end
end
