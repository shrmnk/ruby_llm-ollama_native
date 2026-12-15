# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Providers::OllamaNative do
  subject(:protocol) { described_class::Native.new(provider) }

  let(:provider) do
    described_class.new(config)
  end

  let(:config) do
    RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://127.0.0.1:11434'
    end
  end

  let(:embed_url) { 'http://127.0.0.1:11434/api/embed' }
  let(:model_id) { 'nomic-embed-text' }

  describe '#embedding_url' do
    it 'points at the native embed endpoint, never /v1' do
      expect(protocol.embedding_url(model: model_id)).to eq('api/embed')
    end
  end

  describe '#render_embedding_payload' do
    it 'renders a string input' do
      payload = protocol.render_embedding_payload('fake text', model: model_id, dimensions: nil)

      expect(payload).to eq({ model: model_id, input: 'fake text' })
    end

    it 'renders an array input unchanged' do
      payload = protocol.render_embedding_payload(%w[fake one], model: model_id, dimensions: nil)

      expect(payload).to eq({ model: model_id, input: %w[fake one] })
    end

    it 'merges provider options into the payload' do
      payload = protocol.render_embedding_payload('fake text', model: model_id, dimensions: nil,
                                                               provider_options: { keep_alive: '5m' })

      expect(payload).to eq({ model: model_id, input: 'fake text', keep_alive: '5m' })
    end

    it 'passes dimensions through in the payload (validation fix D2)' do
      payload = protocol.render_embedding_payload('fake text', model: model_id, dimensions: 512)

      expect(payload).to eq({ model: model_id, input: 'fake text', dimensions: 512 })
    end

    it 'rejects task_type and title when called directly' do
      expect do
        protocol.render_embedding_payload('fake text', model: model_id, dimensions: nil,
                                                       task_type: 'RETRIEVAL_QUERY')
      end.to raise_error(ArgumentError, /task_type/)
      expect do
        protocol.render_embedding_payload('fake text', model: model_id, dimensions: nil, title: 'Fake title')
      end.to raise_error(ArgumentError, /title/)
    end

    it 'renders media input when attachments are given' do
      image = double(type: :image, encoded: 'ZmFrZSBpbWFnZQ==', mime_type: 'image/png')

      payload = protocol.render_embedding_payload('fake text', model: model_id, dimensions: nil, with: [image])

      expect(payload).to eq({ model: model_id, input: { text: 'fake text', image: 'ZmFrZSBpbWFnZQ==' } })
    end
  end

  describe '#media_embedding_input' do
    it 'builds a text-plus-image media object' do
      image = double(type: :image, encoded: 'ZmFrZSBpbWFnZQ==', mime_type: 'image/png')

      expect(protocol.media_embedding_input('fake text', [image]))
        .to eq({ text: 'fake text', image: 'ZmFrZSBpbWFnZQ==' })
    end

    it 'builds an image-only object for empty text' do
      image = double(type: :image, encoded: 'ZmFrZSBpbWFnZQ==', mime_type: 'image/png')

      expect(protocol.media_embedding_input('', [image])).to eq({ image: 'ZmFrZSBpbWFnZQ==' })
    end

    it 'builds a text-plus-audio object' do
      audio = double(type: :audio, encoded: 'ZmFrZSBhdWRpbw==', mime_type: 'audio/wav')

      expect(protocol.media_embedding_input('fake text', [audio]))
        .to eq({ text: 'fake text', audio: 'ZmFrZSBhdWRpbw==' })
    end

    it 'raises when embedding several texts with attachments' do
      image = double(type: :image, encoded: 'ZmFrZSBpbWFnZQ==', mime_type: 'image/png')

      expect do
        protocol.media_embedding_input(%w[fake one], [image])
      end.to raise_error(ArgumentError, 'embed one text at a time when embedding attachments')
    end

    it 'raises for a second attachment of the same media type' do
      first = double(type: :image, encoded: 'Zm9v', mime_type: 'image/png')
      second = double(type: :image, encoded: 'YmFy', mime_type: 'image/png')

      expect do
        protocol.media_embedding_input('fake text', [first, second])
      end.to raise_error(ArgumentError, 'Ollama embeds one image per input')
    end

    it 'raises UnsupportedAttachmentError for other attachment types' do
      pdf = double(type: :pdf, encoded: 'Zm9v', mime_type: 'application/pdf')

      expect do
        protocol.media_embedding_input('fake text', [pdf])
      end.to raise_error(RubyLLM::UnsupportedAttachmentError, %r{application/pdf})
    end
  end

  describe '#parse_embedding_response through #embed' do
    before do
      stub_request(:post, embed_url).to_return(
        status: 200, headers: { 'Content-Type' => 'application/json' },
        body: JSON.generate(
          'model' => model_id,
          'embeddings' => [[0.1, 0.2, 0.3], [0.4, 0.5, 0.6], [0.7, 0.8, 0.9]],
          'total_duration' => 100, 'load_duration' => 50, 'prompt_eval_count' => 15
        )
      )
    end

    it 'returns one flat vector for a single string, in response order' do
      stub_request(:post, embed_url).to_return(
        status: 200, headers: { 'Content-Type' => 'application/json' },
        body: JSON.generate(
          'model' => model_id, 'embeddings' => [[0.1, 0.2, 0.3]],
          'total_duration' => 100, 'load_duration' => 50, 'prompt_eval_count' => 5
        )
      )

      embedding = protocol.embed('fake text', model: model_id, dimensions: nil)

      expect(embedding).to be_a(RubyLLM::Embedding)
      expect(embedding.vectors).to eq([0.1, 0.2, 0.3])
      expect(embedding.vector).to eq([0.1, 0.2, 0.3])
      expect(embedding.model).to eq(model_id)
      expect(embedding.tokens.input).to eq(5)
    end

    it 'returns one vector per text for an array input' do
      embedding = protocol.embed(%w[fake one two], model: model_id, dimensions: nil)

      expect(embedding.vectors).to eq([[0.1, 0.2, 0.3], [0.4, 0.5, 0.6], [0.7, 0.8, 0.9]])
      expect(embedding.tokens.input).to eq(15)
    end

    it 'raises when the response carries no embeddings' do
      stub_request(:post, embed_url).to_return(
        status: 200, headers: { 'Content-Type' => 'application/json' },
        body: JSON.generate('model' => model_id)
      )

      expect do
        protocol.embed('fake text', model: model_id, dimensions: nil)
      end.to raise_error(RubyLLM::Error, 'The provider returned no embeddings')
    end

    it 'surfaces a missing-model error naming the model' do
      stub_request(:post, embed_url).to_return(
        status: 404, headers: { 'Content-Type' => 'application/json' },
        body: JSON.generate('error' => "model 'no-such-model-xyz' not found")
      )

      expect do
        protocol.embed('fake text', model: 'no-such-model-xyz', dimensions: nil)
      end.to raise_error(RubyLLM::Error, /no-such-model-xyz/)
    end

    it 'sends dimensions to the daemon (validation fix D2)' do
      embedding = protocol.embed('fake text', model: model_id, dimensions: 512)

      expect(embedding).to be_a(RubyLLM::Embedding)
      expect(a_request(:post, embed_url).with do |request|
        JSON.parse(request.body)['dimensions'] == 512
      end).to have_been_made
    end
  end

  describe 'provider-level embed rejection' do
    it 'rejects task_type and title before the protocol runs' do
      expect do
        provider.embed('fake text', model: model_id, dimensions: nil, task_type: 'RETRIEVAL_QUERY')
      end.to raise_error(ArgumentError, /does not accept task_type/)
      expect do
        provider.embed('fake text', model: model_id, dimensions: nil, title: 'Fake title')
      end.to raise_error(ArgumentError, /does not accept title/)
    end
  end

  describe '#embedding_media?' do
    it 'is true' do
      expect(protocol.embedding_media?).to be(true)
    end
  end

  describe 'live dimensions passthrough (validation fix D2)', :live do
    include_context 'with configured RubyLLM'

    it 'ollama_native/nomic-embed-text returns 512-float vectors when dimensions is 512' do
      embedding = RubyLLM.embed(
        'fake probe text', model: 'nomic-embed-text', provider: :ollama_native,
                           assume_model_exists: true, dimensions: 512
      )

      expect(embedding.vectors.length).to eq(512)
    end
  end
end
