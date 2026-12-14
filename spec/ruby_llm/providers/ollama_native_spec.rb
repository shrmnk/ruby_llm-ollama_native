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

  it 'implements every tool and structured-output seam' do
    tool = Class.new(RubyLLM::Tool) do
      description 'Gets fake weather'
      parameter :town, description: 'Town name'

      def execute(town:)
        "sunny in #{town}"
      end
    end.new
    call = RubyLLM::ToolCall.new(name: 'fake_tool', provider_call_id: 'call_1',
                                 arguments: { 'town' => 'Faketown' })
    wire_call = {
      'id' => 'call_1',
      'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => { 'town' => 'Faketown' } }
    }

    expect(protocol.tool_for(tool)[:function][:parameters]).to eq(tool.parameters_schema)
    expect(protocol.render_tool_calls([call]).first.dig(:function, :arguments)).to eq(
      'town' => 'Faketown'
    )
    expect(protocol.parse_tool_calls([wire_call])['call_1'].arguments).to eq('town' => 'Faketown')
    parsed = protocol.parse_tool_call(
      wire_call, parse_arguments: true, response: nil, finish_reason: nil
    )
    expect(parsed.name).to eq('fake_tool')
    expect(protocol.build_tool_choice(:auto)).to be_nil
    expect { protocol.build_tool_choice(:required) }.to raise_error(
      ArgumentError, /does not support tool_choice/
    )
    expect(protocol.render_tool_approval_response(call, approved: true)).to eq(
      role: 'tool', content: 'Approved'
    )
    expect(protocol.validate_tool_prefs!({ choice: :auto, calls: :many })).to be_nil
    expect { protocol.validate_tool_prefs!({ choice: :none }) }.to raise_error(
      ArgumentError, /does not support tool_choice/
    )
    expect(protocol.render_schema(nil)).to be_nil
    expect(protocol.render_schema({ name: 'r', schema: { type: 'object' }, strict: true })).to eq(
      type: 'object'
    )
  end

  it 'leaves every model and embedding seam unimplemented' do
    expect { protocol.models_url }.to raise_error(NotImplementedError, /models_url/)
    expect do
      protocol.parse_list_models_response(nil, :ollama_native)
    end.to raise_error(NotImplementedError, /parse_list_models_response/)
    expect { protocol.show_model('gemma4:12b-mlx') }.to raise_error(NotImplementedError, /show_model/)
    expect { protocol.embedding_url(model: 'x') }.to raise_error(NotImplementedError, /embedding_url/)
    expect do
      protocol.render_embedding_payload('text', model: 'x', dimensions: nil)
    end.to raise_error(NotImplementedError, /render_embedding_payload/)
    expect do
      protocol.parse_embedding_response(nil, model: 'x', text: 'text')
    end.to raise_error(NotImplementedError, /parse_embedding_response/)
    expect { protocol.media_embedding_input('text', []) }.to raise_error(NotImplementedError, /media_embedding_input/)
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
    expect { protocol.list_models }.to raise_error(RubyLLM::Error, /doesn't support model listing/)
    expect { protocol.embed('text', model: 'x', dimensions: nil) }.to raise_error(
      RubyLLM::Error, /doesn't support embeddings/
    )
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
