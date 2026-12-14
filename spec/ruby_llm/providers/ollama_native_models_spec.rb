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

  let(:tags_body) do
    {
      'models' => [
        {
          'name' => 'gemma4:12b-mlx',
          'model' => 'gemma4:12b-mlx',
          'modified_at' => '2026-12-11T17:09:18.562012113+08:00',
          'size' => 7_714_091_504,
          'digest' => 'ded7a27350032202d9e9b2a6071e8aa89959ab156771b5228f30863c741c4970',
          'details' => {
            'format' => 'safetensors', 'family' => '', 'parameter_size' => '',
            'quantization_level' => '', 'runner' => 'mlx'
          },
          'capabilities' => %w[completion vision audio tools thinking]
        },
        {
          'name' => 'nomic-embed-text:latest',
          'model' => 'nomic-embed-text:latest',
          'modified_at' => '2026-12-15T06:17:17.8415261+08:00',
          'size' => 274_302_450,
          'digest' => '0a109f422b47',
          'details' => {
            'format' => 'gguf', 'family' => 'nomic-bert', 'parameter_size' => '137M',
            'quantization_level' => 'F16', 'runner' => 'ggml'
          },
          'capabilities' => %w[embedding]
        }
      ]
    }
  end

  let(:show_bodies) do
    {
      'gemma4:12b-mlx' => {
        'thinking' => { 'values' => [false, true], 'default' => true },
        'parameters' => "top_p 0.95\ntemperature 1",
        'template' => '{{ .Prompt }}',
        'model_info' => {
          'gemma4_unified.context_length' => 262_144,
          'gemma4_unified.embedding_length' => 3840,
          'general.architecture' => 'gemma4_unified'
        },
        'capabilities' => %w[completion vision audio tools thinking],
        'modified_at' => '2026-12-11T17:09:18.562012113+08:00',
        'requires' => '0.31.0'
      },
      'nomic-embed-text:latest' => {
        'model_info' => {
          'nomic-bert.context_length' => 2048,
          'nomic-bert.embedding_length' => 768,
          'general.architecture' => 'nomic-bert'
        },
        'capabilities' => %w[embedding],
        'modified_at' => '2026-12-15T06:17:17.8415261+08:00'
      }
    }
  end

  before do
    stub_request(:get, 'http://127.0.0.1:11434/api/tags')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' },
                 body: JSON.generate(tags_body))
    stub_request(:post, 'http://127.0.0.1:11434/api/show').to_return do |request|
      model = JSON.parse(request.body)['model']
      {
        status: 200, headers: { 'Content-Type' => 'application/json' },
        body: JSON.generate(show_bodies.fetch(model, {}))
      }
    end
  end

  describe '#models_url' do
    it 'points at the native tags endpoint, never /v1' do
      expect(protocol.models_url).to eq('api/tags')
    end
  end

  describe '#list_models' do
    it 'builds one model per pulled model from tags plus show' do
      models = protocol.list_models

      expect(models.map(&:id)).to eq(%w[gemma4:12b-mlx nomic-embed-text:latest])
      expect(models.map(&:name)).to eq(%w[gemma4:12b-mlx nomic-embed-text:latest])
      expect(models.map(&:provider)).to all(eq('ollama_native'))
      expect(models.map(&:family)).to all(eq('ollama'))
      expect(a_request(:post, 'http://127.0.0.1:11434/api/show')).to have_been_made.twice
    end

    it 'reads chat capabilities, thinking, and context length from /api/show' do
      gemma = protocol.list_models.first

      expect(gemma.created_at).to eq(Time.parse('2026-12-11T17:09:18.562012113+08:00').utc)
      expect(gemma.modalities.input).to eq(%w[text image])
      expect(gemma.modalities.output).to eq(%w[text])
      expect(gemma.capabilities).to include('streaming', 'structured_output', 'function_calling', 'vision',
                                            'reasoning')
      expect(gemma.metadata[:size]).to eq(7_714_091_504)
      expect(gemma.metadata[:digest])
        .to eq('ded7a27350032202d9e9b2a6071e8aa89959ab156771b5228f30863c741c4970')
      expect(gemma.metadata[:details]).to include('runner' => 'mlx')
      expect(gemma.metadata[:thinking]).to eq('values' => [false, true], 'default' => true)
      expect(gemma.metadata[:context_length]).to eq(262_144)
    end

    it 'reports an embedding model with no chat capabilities' do
      nomic = protocol.list_models.last

      expect(nomic.capabilities).to eq([])
      expect(nomic.modalities.input).to eq(%w[text])
      expect(nomic.modalities.output).to eq(%w[embeddings])
      expect(nomic.metadata[:thinking]).to be_nil
      expect(nomic.metadata[:context_length]).to eq(2048)
    end

    context 'when every /api/show fetch fails' do
      before do
        stub_request(:post, 'http://127.0.0.1:11434/api/show')
          .to_return(status: 404, headers: { 'Content-Type' => 'application/json' },
                     body: JSON.generate('error' => "model 'no-such-model-xyz' not found"))
      end

      it 'still lists every model, falling back to the tags capabilities' do
        models = protocol.list_models

        expect(models.map(&:id)).to eq(%w[gemma4:12b-mlx nomic-embed-text:latest])
        expect(models.first.capabilities).to include('function_calling', 'vision', 'reasoning')
        expect(models.first.metadata[:context_length]).to be_nil
        expect(models.last.capabilities).to eq([])
      end
    end
  end

  describe '#show_model' do
    it 'returns the native capability strings for a model' do
      expect(protocol.show_model('gemma4:12b-mlx')).to eq(%w[completion vision audio tools thinking])
    end

    it 'returns [] when the show fetch fails' do
      stub_request(:post, 'http://127.0.0.1:11434/api/show')
        .to_return(status: 404, headers: { 'Content-Type' => 'application/json' },
                   body: JSON.generate('error' => "model 'no-such-model-xyz' not found"))

      expect(protocol.show_model('no-such-model-xyz')).to eq([])
    end
  end

  describe '#fetch_show' do
    it 'returns the full /api/show body' do
      expect(protocol.fetch_show('gemma4:12b-mlx')).to eq(show_bodies['gemma4:12b-mlx'])
    end

    it 'returns {} when the show fetch fails' do
      stub_request(:post, 'http://127.0.0.1:11434/api/show')
        .to_return(status: 404, headers: { 'Content-Type' => 'application/json' },
                   body: JSON.generate('error' => "model 'no-such-model-xyz' not found"))

      expect(protocol.fetch_show('no-such-model-xyz')).to eq({})
    end
  end

  describe '#parse_list_models_response' do
    let(:response) { instance_double(Faraday::Response, body: tags_body) }

    it 'derives capabilities and metadata from /api/show bodies in details:' do
      models = protocol.parse_list_models_response(response, :ollama_native,
                                                   details: { 'gemma4:12b-mlx' => show_bodies['gemma4:12b-mlx'] })

      expect(models.first.capabilities).to include('function_calling', 'vision', 'reasoning')
      expect(models.first.metadata[:context_length]).to eq(262_144)
    end

    it 'accepts the capabilities-Array details form' do
      models = protocol.parse_list_models_response(response, :ollama_native,
                                                   details: { 'gemma4:12b-mlx' => %w[tools vision] })

      expect(models.first.capabilities).to include('function_calling', 'vision')
      expect(models.first.metadata[:thinking]).to be_nil
      expect(models.first.metadata[:context_length]).to be_nil
    end

    it 'falls back to the tags capabilities when no details are given' do
      models = protocol.parse_list_models_response(response, :ollama_native)

      expect(models.first.capabilities).to include('function_calling', 'vision', 'reasoning')
      expect(models.last.capabilities).to eq([])
    end

    it 'maps decision and embedding capabilities' do
      decision_tags = {
        'models' => [
          {
            'name' => 'fake-decision:latest', 'modified_at' => nil, 'size' => 1, 'digest' => 'fake',
            'details' => {}, 'capabilities' => %w[decision]
          }
        ]
      }
      decision_response = instance_double(Faraday::Response, body: decision_tags)

      model = protocol.parse_list_models_response(decision_response, :ollama_native).first

      expect(model.capabilities).to eq(%w[judgment])
      expect(model.modalities.input).to eq(%w[text])
      expect(model.modalities.output).to eq(%w[judgment])
      expect(model.created_at).to be_nil
    end
  end

  describe '#model_capabilities and CAPABILITY_MAP' do
    it 'reuses the Ollama capability mapping' do
      expect(protocol.model_capabilities).to eq(%w[streaming structured_output])
      expect(described_class::Native::Models::CAPABILITY_MAP).to eq(
        'tools' => 'function_calling', 'vision' => 'vision', 'thinking' => 'reasoning'
      )
    end
  end
end
