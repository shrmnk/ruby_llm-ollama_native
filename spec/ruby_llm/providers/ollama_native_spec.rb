# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Providers::OllamaNative do
  subject(:provider) { described_class.new(config) }

  let(:config) do
    RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://localhost:11434'
    end
  end

  let(:protocol) { described_class::Native.new(provider) }

  it 'is registered with RubyLLM' do
    expect(RubyLLM::Provider.resolve(:ollama_native)).to eq(described_class)
  end

  it 'registers :native as its only, default protocol' do
    expect(described_class.protocols).to eq(native: described_class::Native)
    expect(described_class.default_protocol).to eq(:native)
  end

  it 'declares provider configuration' do
    expect(described_class.configuration_options).to eq(%i[ollama_native_api_base ollama_native_api_key])
    expect(described_class.configuration_requirements).to eq(%i[ollama_native_api_base])
  end

  it 'requires an API base' do
    empty = RubyLLM::Configuration.new

    expect { described_class.new(empty) }.to raise_error(RubyLLM::ConfigurationError)
  end

  it 'uses the configured bare-origin base' do
    expect(provider.api_base).to eq('http://localhost:11434')
  end

  it 'rejects a base ending in /v1' do
    v1_config = RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://localhost:11434/v1'
    end

    expect { described_class.new(v1_config) }.to raise_error(RubyLLM::ConfigurationError)
  end

  it 'sends no auth header without an API key' do
    expect(provider.headers).to eq({})
  end

  it 'sends a Bearer header only when an API key is set' do
    keyed = RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://localhost:11434'
      provider_config.ollama_native_api_key = 'test-key'
    end

    expect(described_class.new(keyed).headers).to eq('Authorization' => 'Bearer test-key')
  end

  it 'is local and assumes models exist' do
    expect(described_class.local?).to be(true)
    expect(described_class.assume_models_exist?).to be(true)
    expect(provider.local?).to be(true)
    expect(provider.assume_models_exist?).to be(true)
  end

  it 'subclasses RubyLLM::Protocol directly, never a /v1 dialect' do
    expect(described_class::Native.superclass).to eq(RubyLLM::Protocol)
    expect(described_class::Native.ancestors).not_to include(RubyLLM::Protocols::ChatCompletions)
  end

  it 'leaves every chat seam unimplemented' do
    expect { protocol.completion_url }.to raise_error(NotImplementedError, /completion_url/)
    expect do
      protocol.render_payload([], tools: {}, temperature: nil, model: nil)
    end.to raise_error(NotImplementedError, /render_payload/)
    expect { protocol.parse_completion_body({}, raw: nil) }.to raise_error(NotImplementedError, /parse_completion_body/)
    expect { protocol.parse_completion_usage({}) }.to raise_error(NotImplementedError, /parse_completion_usage/)
    expect { protocol.normalize_finish_reason('stop') }.to raise_error(NotImplementedError, /normalize_finish_reason/)
  end

  it 'leaves every streaming and thinking seam unimplemented' do
    expect { protocol.stream_url }.to raise_error(NotImplementedError, /stream_url/)
    expect { protocol.build_chunk({}) }.to raise_error(NotImplementedError, /build_chunk/)
    expect { protocol.stream_events('api/chat', {}, {}) }.to raise_error(NotImplementedError, /stream_events/)
    expect { protocol.render_think(nil, model: nil) }.to raise_error(NotImplementedError, /render_think/)
  end

  it 'leaves every tool and structured-output seam unimplemented' do
    expect { protocol.tool_for(nil) }.to raise_error(NotImplementedError, /tool_for/)
    expect { protocol.render_tool_calls(nil) }.to raise_error(NotImplementedError, /render_tool_calls/)
    expect { protocol.parse_tool_calls(nil) }.to raise_error(NotImplementedError, /parse_tool_calls/)
    expect do
      protocol.parse_tool_call({}, parse_arguments: true, response: nil, finish_reason: nil)
    end.to raise_error(NotImplementedError, /parse_tool_call/)
    expect { protocol.build_tool_choice(:required) }.to raise_error(NotImplementedError, /build_tool_choice/)
    expect do
      protocol.render_tool_approval_response(nil, approved: true)
    end.to raise_error(NotImplementedError, /render_tool_approval_response/)
    expect { protocol.validate_tool_prefs!({}) }.to raise_error(NotImplementedError, /validate_tool_prefs!/)
    expect { protocol.render_schema(nil) }.to raise_error(NotImplementedError, /render_schema/)
  end

  it 'implements the model and embedding seams' do
    stub_request(:post, 'http://localhost:11434/api/show')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' },
                 body: JSON.generate('capabilities' => %w[completion vision audio tools thinking]))
    tags_response = instance_double(Faraday::Response, body: {
                                      'models' => [
                                        {
                                          'name' => 'gemma4:12b-mlx',
                                          'modified_at' => '2026-12-11T17:09:18.562012113+08:00',
                                          'size' => 1, 'digest' => 'fake', 'details' => {},
                                          'capabilities' => %w[completion vision audio tools thinking]
                                        }
                                      ]
                                    })
    embed_response = instance_double(Faraday::Response, body: {
                                       'embeddings' => [[0.1, 0.2]], 'prompt_eval_count' => 3
                                     })

    expect(protocol.models_url).to eq('api/tags')
    expect(protocol.show_model('gemma4:12b-mlx')).to eq(%w[completion vision audio tools thinking])
    models = protocol.parse_list_models_response(tags_response, :ollama_native)
    expect(models.map(&:id)).to eq(%w[gemma4:12b-mlx])
    expect(models.first.metadata[:context_length]).to be_nil
    expect(protocol.embedding_url(model: 'x')).to eq('api/embed')
    expect(protocol.render_embedding_payload('text', model: 'x', dimensions: nil))
      .to eq({ model: 'x', input: 'text' })
    expect do
      protocol.render_embedding_payload('text', model: 'x', dimensions: 512)
    end.to raise_error(ArgumentError, /dimensions/)
    embedding = protocol.parse_embedding_response(embed_response, model: 'x', text: 'text')
    expect(embedding.vectors).to eq([0.1, 0.2])
    expect(embedding.model).to eq('x')
    expect(protocol.media_embedding_input('text', [])).to eq({ text: 'text' })
  end

  it 'leaves every media, token-counting, and tokenization seam unimplemented' do
    expect { protocol.render_role(:user) }.to raise_error(NotImplementedError, /render_role/)
    expect { protocol.render_message(nil) }.to raise_error(NotImplementedError, /render_message/)
    expect { protocol.render_content(nil) }.to raise_error(NotImplementedError, /render_content/)
    expect { protocol.count_tokens_url }.to raise_error(NotImplementedError, /count_tokens_url/)
    expect do
      protocol.render_count_tokens_payload([], tools: {}, model: nil)
    end.to raise_error(NotImplementedError, /render_count_tokens_payload/)
    expect { protocol.parse_count_tokens_response(nil) }.to raise_error(
      NotImplementedError, /parse_count_tokens_response/
    )
    expect { protocol.tokenization_url }.to raise_error(NotImplementedError, /tokenization_url/)
    expect do
      protocol.render_tokenization_payload('text', model: 'x')
    end.to raise_error(NotImplementedError, /render_tokenization_payload/)
    expect do
      protocol.parse_tokenization_response(nil, model: 'x')
    end.to raise_error(NotImplementedError, /parse_tokenization_response/)
  end

  it 'reports unsupported operations as RubyLLM::Error, not NotImplementedError' do
    expect { protocol.count_tokens([], tools: {}) }.to raise_error(RubyLLM::Error, /doesn't support token counting/)
    expect { protocol.tokenize('text', model: 'x') }.to raise_error(RubyLLM::Error, /doesn't support text tokenization/)
    expect { protocol.compact([]) }.to raise_error(RubyLLM::Error, /doesn't support manual compaction/)
    expect { protocol.render([], tools: {}, temperature: nil) }.to raise_error(RubyLLM::Error, /doesn't support chat/)
    expect { protocol.complete([], tools: {}, temperature: nil) }.to raise_error(RubyLLM::Error, /doesn't support chat/)
  end

  it 'freezes the Step 0 predicates, capability map, and rejected options' do
    image = double(type: :image)
    text = double(type: :text)
    audio = double(type: :audio)

    expect(protocol.supported_attachment?(image)).to be(true)
    expect(protocol.supported_attachment?(text)).to be(true)
    expect(protocol.supported_attachment?(audio)).to be(false)
    expect(protocol.embedding_media?).to be(true)
    expect(protocol.model_capabilities).to eq(%w[streaming structured_output])
    expect(described_class::Native::Models::CAPABILITY_MAP).to eq(
      'tools' => 'function_calling', 'vision' => 'vision', 'thinking' => 'reasoning'
    )
    expect(protocol.rejected_options(:embed)).to eq(%i[task_type title])
    expect(protocol.rejected_options(:chat)).to eq([])
  end
end
