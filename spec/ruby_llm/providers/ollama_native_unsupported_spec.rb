# frozen_string_literal: true

# rubocop:disable RSpec/SpecFilePathFormat -- file name chosen by Slice 5 for the
# explicitly-unsupported declarations; the generator's native*_spec.rb
# convention is for the coordinator to reconcile at integration.
require 'spec_helper'
require 'stringio'

# Explicitly unsupported operations (CONTRACT.md section 4). The native
# `/api` surface has no endpoint for any of these, so each must fail
# loudly and locally as RubyLLM::Error through the base
# UnsupportedOperations path (or the provider-level batch/file guards),
# never by falling through to a `/v1` path or a client-side imitation.
# Operations owned by other slices that are merely pending (chat,
# model listing, embeddings) are deliberately NOT asserted here: their
# stubs raise the same Error today, but their rows are amended when
# those slices land.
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

  it 'fails manual compaction as RubyLLM::Error' do
    expect { protocol.compact([]) }.to raise_error(
      RubyLLM::Error, "OllamaNative doesn't support manual compaction"
    )
  end

  it 'fails judging (SystemOne) as RubyLLM::Error' do
    expect do
      protocol.judge('fake input', questions: ['fake question?'], model: 'gemma4:12b-mlx')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support judgments")
  end

  it 'fails speech generation as RubyLLM::Error' do
    expect do
      protocol.speak('fake text', model: 'gemma4:12b-mlx', voice: 'default', format: 'wav')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support speech generation")
  end

  it 'fails streaming speech as RubyLLM::Error' do
    expect { protocol.stream_speech(nil, nil, nil) }.to raise_error(
      RubyLLM::Error, /doesn't support streaming speech/
    )
  end

  it 'fails transcription as RubyLLM::Error' do
    audio = RubyLLM::Attachment.new(
      StringIO.new('fake wav bytes'), filename: 'fake.wav', mime_type: 'audio/wav'
    )

    expect do
      protocol.transcribe(audio, model: 'gemma4:12b-mlx', language: 'en')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support transcription")
  end

  it 'fails image generation as RubyLLM::Error' do
    expect do
      protocol.paint('fake prompt', model: 'gemma4:12b-mlx', size: '1024x1024')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support image generation")
  end

  it 'fails video generation (animate_later) as RubyLLM::Error' do
    expect do
      protocol.animate_later('fake prompt', model: 'gemma4:12b-mlx')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support video generation")
  end

  it 'fails video job lookup and refresh as RubyLLM::Error' do
    expect do
      protocol.find_video_job('fake-job', model: 'gemma4:12b-mlx')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support video generation")
    expect { protocol.refresh_video_job(double) }.to raise_error(
      RubyLLM::Error, "OllamaNative doesn't support video generation"
    )
  end

  it 'fails moderation as RubyLLM::Error' do
    expect { protocol.moderate('fake text', model: 'gemma4:12b-mlx') }.to raise_error(
      RubyLLM::Error, "OllamaNative doesn't support moderation"
    )
  end

  it 'fails reranking as RubyLLM::Error' do
    expect do
      protocol.rerank('fake query', ['fake document'], model: 'gemma4:12b-mlx')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support reranking")
  end

  it 'fails OCR as RubyLLM::Error' do
    expect { protocol.ocr('fake.pdf', model: 'gemma4:12b-mlx') }.to raise_error(
      RubyLLM::Error, "OllamaNative doesn't support OCR"
    )
  end

  it 'fails explicit content caching operations as RubyLLM::Error' do
    expect do
      protocol.cache_content('fake content', model: 'gemma4:12b-mlx')
    end.to raise_error(RubyLLM::Error, "OllamaNative doesn't support explicit content caching")
    expect { protocol.find_cache('fake-cache') }.to raise_error(
      RubyLLM::Error, "OllamaNative doesn't support explicit content caching"
    )
    expect { protocol.delete_cache('fake-cache') }.to raise_error(
      RubyLLM::Error, "OllamaNative doesn't support explicit content caching"
    )
    expect { protocol.extend_cache('fake-cache', ttl: 60) }.to raise_error(
      RubyLLM::Error, "OllamaNative doesn't support explicit content caching"
    )
  end

  it 'declares no provider-tool support: server_tool_aliases is nil' do
    # With no alias table, the chat layer raises UnsupportedServerToolError
    # when provider tools are requested; that chat-level failure is
    # verified at integration, once Slice 1's render path lands, because
    # render_payload is still a stub on this branch and would fail first.
    expect(protocol.server_tool_aliases).to be_nil
  end

  describe RubyLLM::Providers::OllamaNative do
    subject(:provider) { described_class.new(config) }

    let(:config) do
      RubyLLM::Configuration.new.tap do |provider_config|
        provider_config.ollama_native_api_base = 'http://localhost:11434'
      end
    end

    it 'declares no batch support and fails batch operations as RubyLLM::Error' do
      expect(provider.batches?).to be(false)
      expect { provider.create_batch([]) }.to raise_error(
        RubyLLM::Error, "ollama_native doesn't support batch requests"
      )
      expect { provider.find_batch('fake-batch') }.to raise_error(
        RubyLLM::Error, "ollama_native doesn't support batch requests"
      )
      expect { provider.cancel_batch('fake-batch') }.to raise_error(
        RubyLLM::Error, "ollama_native doesn't support batch requests"
      )
      expect { provider.batch_results('fake-batch') }.to raise_error(
        RubyLLM::Error, "ollama_native doesn't support batch requests"
      )
    end

    it 'declares no file-upload support and fails uploads as RubyLLM::Error' do
      expect(provider.files?).to be(false)
      expect do
        provider.upload_file(StringIO.new('fake file'), filename: 'fake.txt')
      end.to raise_error(RubyLLM::Error, "ollama_native doesn't support file uploads")
    end
  end
end

# rubocop:enable RSpec/SpecFilePathFormat
