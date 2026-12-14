# frozen_string_literal: true

# rubocop:disable RSpec/SpecFilePathFormat -- file name frozen by CONTRACT.md section 1;
# the generator's native*_spec.rb convention conflicts with the frozen name and is
# for the coordinator to reconcile at integration (rename files or amend config).
require 'spec_helper'
require 'stringio'

RSpec.describe RubyLLM::Providers::OllamaNative::Native do
  subject(:protocol) { described_class.new(provider) }

  let(:provider) do
    RubyLLM::Providers::OllamaNative.new(config)
  end

  let(:config) do
    RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://localhost:11434'
    end
  end

  # A 1x1 PNG. Rendering only base64-encodes attachment bytes; the live
  # image probe (see docs/coverage.md) used a generated PNG of the same
  # shape against the local daemon.
  let(:png_base64) do
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='
  end

  def attachment_for(content, filename:, mime_type:)
    RubyLLM::Attachment.new(StringIO.new(content), filename: filename, mime_type: mime_type)
  end

  def image_attachment
    attachment_for(Base64.decode64(png_base64), filename: 'pixel.png', mime_type: 'image/png')
  end

  def text_attachment(content = 'fake text file')
    attachment_for(content, filename: 'note.txt', mime_type: 'text/plain')
  end

  def message_for(role:, content:, attachments: [], **options)
    RubyLLM::Message.new(role: role, content: content, attachments: attachments, **options)
  end

  describe '#render_role' do
    it 'returns the role name unchanged for every role' do
      expect(protocol.render_role(:system)).to eq('system')
      expect(protocol.render_role(:user)).to eq('user')
      expect(protocol.render_role(:assistant)).to eq('assistant')
      expect(protocol.render_role(:tool)).to eq('tool')
    end

    it 'does not map system to developer' do
      expect(protocol.render_role(:system)).not_to eq('developer')
    end
  end

  describe '#render_content' do
    it 'returns the text unchanged' do
      expect(protocol.render_content('fake prompt')).to eq('fake prompt')
    end

    it 'returns an empty string for nil content' do
      expect(protocol.render_content(nil)).to eq('')
    end

    it 'ignores attachments: render_message extracts image data itself' do
      expect(protocol.render_content('fake prompt', [image_attachment])).to eq('fake prompt')
    end
  end

  describe '#supported_attachment?' do
    it 'supports images and text only' do
      expect(protocol.supported_attachment?(image_attachment)).to be(true)
      expect(protocol.supported_attachment?(text_attachment)).to be(true)
    end

    it 'excludes audio until the native audio shape is proven (CONTRACT.md section 6, question 2)' do
      audio = attachment_for('fake wav bytes', filename: 'fake.wav', mime_type: 'audio/wav')

      expect(audio.type).to eq(:audio)
      expect(protocol.supported_attachment?(audio)).to be(false)
    end

    it 'excludes video, documents, and unknown kinds' do
      video = attachment_for('fake mp4 bytes', filename: 'fake.mp4', mime_type: 'video/mp4')
      pdf = attachment_for('fake pdf bytes', filename: 'fake.pdf', mime_type: 'application/pdf')
      document = attachment_for('fake doc bytes', filename: 'fake.doc', mime_type: 'application/msword')
      unknown = double(type: :unknown)

      expect(protocol.supported_attachment?(video)).to be(false)
      expect(protocol.supported_attachment?(pdf)).to be(false)
      expect(protocol.supported_attachment?(document)).to be(false)
      expect(protocol.supported_attachment?(unknown)).to be(false)
    end
  end

  describe '#render_message' do
    it 'renders a plain user message with symbol keys and no images key' do
      rendered = protocol.render_message(message_for(role: :user, content: 'fake prompt'))

      expect(rendered).to eq({ role: 'user', content: 'fake prompt' })
    end

    it 'renders a system message with the system role inline' do
      rendered = protocol.render_message(message_for(role: :system, content: 'fake instructions'))

      expect(rendered).to eq({ role: 'system', content: 'fake instructions' })
    end

    it 'renders text plus one image as a plain string with an images array of base64' do
      rendered = protocol.render_message(
        message_for(role: :user, content: 'fake prompt', attachments: [image_attachment])
      )

      expect(rendered).to eq({ role: 'user', content: 'fake prompt', images: [png_base64] })
    end

    it 'renders an image-only message with empty content' do
      rendered = protocol.render_message(
        message_for(role: :user, content: nil, attachments: [image_attachment])
      )

      expect(rendered).to eq({ role: 'user', content: '', images: [png_base64] })
    end

    it 'preserves image order and never uses the content-part image_url shape' do
      second = attachment_for('second fake image', filename: 'second.png', mime_type: 'image/png')
      rendered = protocol.render_message(
        message_for(role: :user, content: 'fake prompt', attachments: [image_attachment, second])
      )

      expect(rendered[:images]).to eq([png_base64, Base64.strict_encode64('second fake image')])
      expect(JSON.generate(rendered)).not_to include('image_url')
    end

    it 'inlines text attachments after the message text, separated by a blank line' do
      rendered = protocol.render_message(
        message_for(role: :user, content: 'fake prompt', attachments: [text_attachment])
      )

      expect(rendered).to eq(
        {
          role: 'user',
          content: "fake prompt\n\n<file name='note.txt' mime_type='text/plain'>fake text file</file>"
        }
      )
    end

    it 'inlines text attachments in order, with no leading separator when there is no message text' do
      other = attachment_for('second fake text', filename: 'other.txt', mime_type: 'text/plain')
      rendered = protocol.render_message(
        message_for(role: :user, content: nil, attachments: [text_attachment, other])
      )

      expect(rendered[:content]).to eq(
        "<file name='note.txt' mime_type='text/plain'>fake text file</file>\n\n" \
        "<file name='other.txt' mime_type='text/plain'>second fake text</file>"
      )
      expect(rendered).not_to have_key(:images)
    end

    it 'renders an assistant message with no thinking key on replay' do
      rendered = protocol.render_message(
        message_for(role: :assistant, content: 'fake answer', thinking: 'fake thinking')
      )

      expect(rendered).to eq({ role: 'assistant', content: 'fake answer' })
    end

    it 'delegates tool-call rendering to render_tool_calls (Slice 3) and adds no thinking key' do
      # render_tool_calls is Slice 3's seam and still a stub on this
      # branch, so exercise Media's delegation through a stand-in that
      # includes only the Media module plus a canned seam. This keeps
      # the spec independent of Slice 3's implementation and avoids
      # stubbing the subject under test.
      renderer = Class.new do
        include RubyLLM::Providers::OllamaNative::Native::Media

        def render_tool_calls(_calls)
          [{ id: 'call_1', type: 'function' }]
        end
      end.new
      tool_call = RubyLLM::ToolCall.new(
        id: 'call_1', name: 'fake_tool', arguments: { 'town' => 'Faketown' }
      )

      rendered = renderer.render_message(
        message_for(role: :assistant, content: '', tool_calls: [tool_call], thinking: 'fake thinking')
      )

      expect(rendered[:tool_calls]).to eq([{ id: 'call_1', type: 'function' }])
      expect(rendered).not_to have_key(:thinking)
    end

    it 'renders a tool result as role and string content only, with no tool_call_id or images' do
      rendered = protocol.render_message(
        message_for(role: :tool, content: 'fake result', tool_call_id: 'call_1',
                    attachments: [image_attachment])
      )

      expect(rendered).to eq({ role: 'tool', content: 'fake result' })
    end

    it 'JSON-generates a Hash tool result and stringifies other tool content' do
      hash_message = message_for(role: :tool, content: 'fake result', tool_call_id: 'call_1')
      hash_message.instance_variable_set(:@content, { 'weather' => 'sunny' })

      expect(protocol.render_message(hash_message)).to eq(
        { role: 'tool', content: '{"weather":"sunny"}' }
      )

      nil_message = message_for(role: :tool, content: nil, tool_call_id: 'call_1')

      expect(protocol.render_message(nil_message)).to eq({ role: 'tool', content: '' })
    end

    it 'ignores unsupported attachments in the rendered message: preprocessing owns them' do
      audio = attachment_for('fake wav bytes', filename: 'fake.wav', mime_type: 'audio/wav')
      rendered = protocol.render_message(
        message_for(role: :user, content: 'fake prompt', attachments: [audio])
      )

      expect(rendered).to eq({ role: 'user', content: 'fake prompt' })
    end
  end
end

# rubocop:enable RSpec/SpecFilePathFormat
