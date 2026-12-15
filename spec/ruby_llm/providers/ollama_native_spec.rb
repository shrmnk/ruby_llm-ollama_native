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

  it 'implements the chat seams' do
    model = double(id: 'gemma4:12b-mlx')
    body = {
      'model' => 'gemma4:12b-mlx',
      'message' => { 'role' => 'assistant', 'content' => '4', 'thinking' => 'Fake reasoning.' },
      'done' => true,
      'done_reason' => 'stop',
      'prompt_eval_count' => 38,
      'eval_count' => 49
    }

    expect(protocol.completion_url).to eq('api/chat')
    expect(protocol.render_role(:system)).to eq('system')
    expect(protocol.render_content(nil)).to eq('')
    expect(
      protocol.render_payload(
        [RubyLLM::Message.new(role: :user, content: "What's 2 + 2?")],
        tools: {}, temperature: nil, model: model
      )
    ).to eq(
      model: 'gemma4:12b-mlx',
      messages: [{ role: 'user', content: "What's 2 + 2?" }],
      stream: false
    )

    message = protocol.parse_completion_body(body, raw: nil)
    expect(message.role).to eq(:assistant)
    expect(message.content).to eq('4')
    expect(message.thinking.text).to eq('Fake reasoning.')
    expect(message.finish_reason).to eq(:stop)
    expect(message.tokens.input).to eq(38)
    expect(message.tokens.output).to eq(49)

    expect(protocol.parse_completion_usage(body)).to eq(
      input_tokens: 38,
      output_tokens: 49,
      cache_read_tokens: nil,
      cache_write_tokens: nil,
      thinking_tokens: nil,
      server_tool_use: {},
      reported_cost: nil
    )
    expect(protocol.normalize_finish_reason('stop')).to eq(:stop)
    expect(protocol.normalize_finish_reason(nil)).to be_nil
  end

  it 'streams through the completion URL' do
    allow(protocol).to receive(:completion_url).and_return('api/chat')

    expect(protocol.stream_url).to eq('api/chat')
  end

  it 'builds chunks from NDJSON lines' do
    allow(protocol).to receive_messages(
      parse_completion_usage: {
        input_tokens: nil, output_tokens: nil, cache_read_tokens: nil, cache_write_tokens: nil,
        thinking_tokens: nil, server_tool_use: {}, reported_cost: nil
      },
      normalize_finish_reason: nil
    )

    chunk = protocol.build_chunk(
      'model' => 'gemma4:12b-mlx',
      'message' => { 'content' => 'One', 'thinking' => 'reason' },
      'done' => false
    )

    expect(chunk).to be_a(RubyLLM::Chunk)
    expect(chunk.content).to eq('One')
    expect(chunk.thinking.text).to eq('reason')
  end

  it 'reads NDJSON lines as stream events' do
    stub_request(:post, 'http://localhost:11434/api/chat')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/x-ndjson' },
                 body: "{\"model\":\"gemma4:12b-mlx\",\"message\":{\"content\":\"One\"},\"done\":false}\n")

    events = []
    protocol.stream_events('api/chat', { 'model' => 'gemma4:12b-mlx' }) { |event| events << event }

    expect(events).to eq([{ 'model' => 'gemma4:12b-mlx', 'message' => { 'content' => 'One' }, 'done' => false }])
  end

  it 'maps thinking configs to the native think field' do
    expect(protocol.render_think(nil, model: nil)).to be_nil
    expect(protocol.render_think(RubyLLM::Thinking::Config.new(enabled: false), model: nil)).to be(false)
    expect(protocol.render_think(RubyLLM::Thinking::Config.new(effort: :high), model: nil)).to eq('high')
    expect do
      protocol.render_think(RubyLLM::Thinking::Config.new(budget: 100), model: nil)
    end.to raise_error(ArgumentError, 'Ollama has no thinking budget; use effort:')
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
    expect(protocol.render_embedding_payload('text', model: 'x', dimensions: 512))
      .to eq({ model: 'x', input: 'text', dimensions: 512 })
    embedding = protocol.parse_embedding_response(embed_response, model: 'x', text: 'text')
    expect(embedding.vectors).to eq([0.1, 0.2])
    expect(embedding.model).to eq('x')
    expect(protocol.media_embedding_input('text', [])).to eq({ text: 'text' })
  end

  it 'implements the media seams and leaves token counting/tokenization explicitly unsupported (Slice 5)' do
    message = RubyLLM::Message.new(role: :user, content: 'fake prompt')

    expect(protocol.render_role(:user)).to eq('user')
    expect(protocol.render_message(message)).to eq({ role: 'user', content: 'fake prompt' })
    expect(protocol.render_content(nil)).to eq('')
    expect { protocol.count_tokens_url }.to raise_error(
      RubyLLM::Error, /doesn't support token counting/
    )
    expect do
      protocol.render_count_tokens_payload([], tools: {}, model: nil)
    end.to raise_error(RubyLLM::Error, /doesn't support token counting/)
    expect { protocol.parse_count_tokens_response(nil) }.to raise_error(
      RubyLLM::Error, /doesn't support token counting/
    )
    expect { protocol.tokenization_url }.to raise_error(
      RubyLLM::Error, /doesn't support text tokenization/
    )
    expect do
      protocol.render_tokenization_payload('text', model: 'x')
    end.to raise_error(RubyLLM::Error, /doesn't support text tokenization/)
    expect do
      protocol.parse_tokenization_response(nil, model: 'x')
    end.to raise_error(RubyLLM::Error, /doesn't support text tokenization/)
  end

  it 'reports unsupported operations as RubyLLM::Error, not NotImplementedError' do
    expect { protocol.count_tokens([], tools: {}) }.to raise_error(RubyLLM::Error, /doesn't support token counting/)
    expect { protocol.tokenize('text', model: 'x') }.to raise_error(RubyLLM::Error, /doesn't support text tokenization/)
    expect { protocol.compact([]) }.to raise_error(RubyLLM::Error, /doesn't support manual compaction/)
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
