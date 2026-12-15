# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Providers::OllamaNative do
  subject(:protocol) { described_class::Native.new(provider) }

  let(:provider) { described_class.new(config) }
  let(:config) do
    RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://127.0.0.1:11434'
    end
  end

  let(:weather_tool_class) do
    Class.new(RubyLLM::Tool) do
      description 'Gets fake weather for a town'
      parameter :town, description: 'Town name'

      def execute(town:)
        "Fake weather in #{town}: sunny, 27°C"
      end
    end
  end

  # Spike cell C shape: arguments as a parsed object, plus function.index.
  let(:cell_c_tool_calls) do
    [
      {
        'id' => 'call_dtle103z',
        'function' => {
          'index' => 0,
          'name' => 'get_fake_weather',
          'arguments' => { 'town' => 'Faketown' }
        }
      }
    ]
  end

  describe '#tool_for' do
    it 'uses the OpenAI function-definition shape' do
      tool = weather_tool_class.new

      expect(protocol.tool_for(tool)).to eq(
        type: 'function',
        function: {
          name: tool.name,
          description: 'Gets fake weather for a town',
          parameters: tool.parameters_schema
        }
      )
    end

    it 'passes a declared-parameters schema through unchanged' do
      tool = weather_tool_class.new
      parameters = protocol.tool_for(tool)[:function][:parameters]

      expect(parameters).to eq(tool.parameters_schema)
      expect(parameters['properties']).to eq('town' => { 'type' => 'string', 'description' => 'Town name' })
      expect(parameters['required']).to eq(['town'])
    end

    it 'emits the bare empty-parameters schema, with no additionalProperties or strict key' do
      tool = Class.new(RubyLLM::Tool) do
        description 'Takes no arguments'

        def execute
          'ok'
        end
      end.new

      expect(protocol.tool_for(tool)[:function][:parameters]).to eq(
        'type' => 'object', 'properties' => {}, 'required' => []
      )
    end

    it 'ignores tool provider_options instead of deep-merging them' do
      tool = Class.new(RubyLLM::Tool) do
        description 'With provider options'
        parameter :town, description: 'Town name'
        provider_options strict: true, extra_key: 'must-not-appear'

        def execute(town:)
          "ok #{town}"
        end
      end.new

      definition = protocol.tool_for(tool)

      expect(definition[:function].keys).to eq(%i[name description parameters])
      expect(definition).not_to include(:strict, :extra_key)
      expect(definition[:function]).not_to include(:strict, :extra_key)
    end

    it 'uses an explicitly declared parameters schema' do
      tool = Class.new(RubyLLM::Tool) do
        description 'Explicit schema'
        parameters({ type: 'object', properties: { town: { type: 'string' } }, required: ['town'] })

        def execute(town:)
          "ok #{town}"
        end
      end.new

      expect(protocol.tool_for(tool)[:function][:parameters]).to eq(tool.parameters_schema)
    end
  end

  describe '#render_tool_calls' do
    it 'returns nil when there are no calls' do
      expect(protocol.render_tool_calls(nil)).to be_nil
      expect(protocol.render_tool_calls([])).to be_nil
      expect(protocol.render_tool_calls(RubyLLM::ToolCall::Collection.new)).to be_nil
    end

    it 'replays calls with position indexes and Hash arguments, never a JSON string' do
      calls = [
        RubyLLM::ToolCall.new(name: 'get_fake_weather', provider_call_id: 'call_1',
                              arguments: { 'town' => 'Faketown' }),
        RubyLLM::ToolCall.new(name: 'get_fake_weather', provider_call_id: 'call_2',
                              arguments: { 'town' => 'Othertown' })
      ]

      expect(protocol.render_tool_calls(calls)).to eq(
        [
          { id: 'call_1', type: 'function',
            function: { index: 0, name: 'get_fake_weather', arguments: { 'town' => 'Faketown' } } },
          { id: 'call_2', type: 'function',
            function: { index: 1, name: 'get_fake_weather', arguments: { 'town' => 'Othertown' } } }
        ]
      )
    end

    it 'uses provider_call_id, not the local id, for the replay id' do
      call = RubyLLM::ToolCall.new(id: 'local-1', provider_call_id: 'call_abc',
                                   name: 'get_fake_weather', arguments: { 'town' => 'Faketown' })

      expect(protocol.render_tool_calls([call]).first[:id]).to eq('call_abc')
    end

    it 'accepts a Message tool_calls Collection in provider order' do
      message = RubyLLM::Message.new(
        role: :assistant,
        content: '',
        tool_calls: [
          RubyLLM::ToolCall.new(name: 'get_fake_weather', provider_call_id: 'call_1',
                                arguments: { 'town' => 'Faketown' }),
          RubyLLM::ToolCall.new(name: 'get_fake_weather', provider_call_id: 'call_2',
                                arguments: { 'town' => 'Othertown' })
        ]
      )

      rendered = protocol.render_tool_calls(message.tool_calls)

      expect(rendered.map { |call| call.dig(:function, :index) }).to eq([0, 1])
      expect(rendered.map { |call| call[:id] }).to eq(%w[call_1 call_2])
    end
  end

  describe '#parse_tool_calls and #parse_tool_call' do
    it 'returns nil when there are no calls' do
      expect(protocol.parse_tool_calls(nil)).to be_nil
      expect(protocol.parse_tool_calls([])).to be_nil
    end

    it 'passes Hash arguments through unchanged, without double-parsing (CONTRACT Appendix A.9)' do
      parsed = protocol.parse_tool_calls(cell_c_tool_calls)

      expect(parsed.keys).to eq(['call_dtle103z'])
      call = parsed['call_dtle103z']
      expect(call).to be_a(RubyLLM::ToolCall)
      expect(call.name).to eq('get_fake_weather')
      expect(call.provider_call_id).to eq('call_dtle103z')
      expect(call.arguments).to eq('town' => 'Faketown')
      expect(call.arguments).to be_a(Hash)
      expect(call.malformed_arguments?).to be(false)
    end

    it 'preserves nested Hash and Array arguments' do
      calls = [
        { 'id' => 'call_1',
          'function' => { 'index' => 0, 'name' => 'fake_tool',
                          'arguments' => { 'where' => { 'town' => 'Faketown' }, 'tags' => %w[a b] } } }
      ]

      expect(protocol.parse_tool_calls(calls)['call_1'].arguments).to eq(
        'where' => { 'town' => 'Faketown' }, 'tags' => %w[a b]
      )
    end

    it 'parses String arguments defensively' do
      calls = [
        { 'id' => 'call_1',
          'function' => { 'index' => 0, 'name' => 'get_fake_weather',
                          'arguments' => '{"town":"Faketown"}' } }
      ]

      expect(protocol.parse_tool_calls(calls)['call_1'].arguments).to eq('town' => 'Faketown')
    end

    it 'treats missing or empty arguments as an empty Hash' do
      missing = [{ 'id' => 'call_1', 'function' => { 'index' => 0, 'name' => 'fake_tool' } }]
      empty = [{ 'id' => 'call_2',
                 'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => '' } }]

      expect(protocol.parse_tool_calls(missing)['call_1'].arguments).to eq({})
      expect(protocol.parse_tool_calls(empty)['call_2'].arguments).to eq({})
    end

    it 'records malformed String arguments instead of raising' do
      calls = [
        { 'id' => 'call_1',
          'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => '{not json' } }
      ]

      call = protocol.parse_tool_calls(calls)['call_1']

      expect(call.malformed_arguments?).to be(true)
      expect(call.arguments).to eq({})
      expect(call.malformed_arguments).to eq('{not json')
    end

    it 'raises ToolCallTruncatedError for malformed arguments at the token limit' do
      calls = [
        { 'id' => 'call_1',
          'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => '{not json' } }
      ]

      expect do
        protocol.parse_tool_calls(calls, finish_reason: :max_tokens)
      end.to raise_error(RubyLLM::ToolCallTruncatedError)
    end

    it 'passes arguments through raw when parse_arguments is false' do
      calls = [
        { 'id' => 'call_1',
          'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => { 'town' => 'Faketown' } } }
      ]

      expect(protocol.parse_tool_calls(calls, parse_arguments: false)['call_1'].arguments).to eq(
        'town' => 'Faketown'
      )
    end

    it 'returns one ToolCall from parse_tool_call' do
      call = protocol.parse_tool_call(
        cell_c_tool_calls.first, parse_arguments: true, response: nil, finish_reason: nil
      )

      expect(call.name).to eq('get_fake_weather')
      expect(call.provider_call_id).to eq('call_dtle103z')
      expect(call.arguments).to eq('town' => 'Faketown')
    end

    it 'synthesizes distinct ids for id-less wire calls (validation fix D4)' do
      calls = [
        { 'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => { 'town' => 'Faketown' } } },
        { 'function' => { 'index' => 1, 'name' => 'fake_tool', 'arguments' => { 'town' => 'Othertown' } } }
      ]

      parsed = protocol.parse_tool_calls(calls)

      expect(parsed.keys).to eq(%w[ollama_native_tool_0 ollama_native_tool_1])
      expect(parsed['ollama_native_tool_0'].arguments).to eq('town' => 'Faketown')
      expect(parsed['ollama_native_tool_1'].arguments).to eq('town' => 'Othertown')
    end

    it 'synthesizes distinct ids for empty-string wire ids' do
      calls = [
        { 'id' => '', 'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => {} } },
        { 'id' => '', 'function' => { 'index' => 1, 'name' => 'fake_tool', 'arguments' => {} } }
      ]

      parsed = protocol.parse_tool_calls(calls)

      expect(parsed.keys).to eq(%w[ollama_native_tool_0 ollama_native_tool_1])
    end

    it 'falls back to the function index for a direct parse_tool_call without an id' do
      call = { 'function' => { 'index' => 2, 'name' => 'fake_tool', 'arguments' => {} } }

      parsed = protocol.parse_tool_call(call, parse_arguments: true, response: nil, finish_reason: nil)

      expect(parsed.provider_call_id).to eq('ollama_native_tool_2')
    end

    it 'raises on a duplicate provider call id in one response' do
      calls = [
        { 'id' => 'call_1', 'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => {} } },
        { 'id' => 'call_1', 'function' => { 'index' => 1, 'name' => 'fake_tool', 'arguments' => {} } }
      ]

      expect { protocol.parse_tool_calls(calls) }.to raise_error(RubyLLM::Error, /Duplicate tool call ID/)
    end

    it 'keys by function.index when stream_keys is true' do
      calls = [
        { 'id' => 'call_1',
          'function' => { 'index' => 0, 'name' => 'fake_tool', 'arguments' => { 'town' => 'A' } } },
        { 'id' => 'call_2',
          'function' => { 'index' => 1, 'name' => 'fake_tool', 'arguments' => { 'town' => 'B' } } }
      ]

      parsed = protocol.parse_tool_calls(calls, stream_keys: true)

      expect(parsed.keys).to eq([0, 1])
      expect(parsed[0].arguments).to eq('town' => 'A')
      expect(parsed[1].arguments).to eq('town' => 'B')
    end

    it 'falls back to a top-level index or id for stream keys' do
      top_level = [{ 'index' => 3, 'id' => 'call_1',
                     'function' => { 'name' => 'fake_tool', 'arguments' => {} } }]
      id_only = [{ 'id' => 'call_9', 'function' => { 'name' => 'fake_tool', 'arguments' => {} } }]

      expect(protocol.parse_tool_calls(top_level, stream_keys: true).keys).to eq([3])
      expect(protocol.parse_tool_calls(id_only, stream_keys: true).keys).to eq(['call_9'])
    end
  end

  describe '#build_tool_choice' do
    it 'returns nil for nil and :auto' do
      expect(protocol.build_tool_choice(nil)).to be_nil
      expect(protocol.build_tool_choice(:auto)).to be_nil
    end

    it 'raises the frozen ArgumentError for any other choice' do
      %i[none required].each do |choice|
        expect { protocol.build_tool_choice(choice) }.to raise_error(
          ArgumentError,
          "ollama_native does not support tool_choice: #{choice.inspect} " \
          '(native /api/chat has no tool_choice field)'
        )
      end
      expect { protocol.build_tool_choice('get_fake_weather') }.to raise_error(
        ArgumentError,
        'ollama_native does not support tool_choice: "get_fake_weather" ' \
        '(native /api/chat has no tool_choice field)'
      )
    end
  end

  describe '#validate_tool_prefs!' do
    it 'returns nil when no restriction is requested' do
      expect(protocol.validate_tool_prefs!(nil)).to be_nil
      expect(protocol.validate_tool_prefs!({})).to be_nil
      expect(protocol.validate_tool_prefs!({ choice: nil, calls: nil })).to be_nil
      expect(protocol.validate_tool_prefs!({ choice: :auto, calls: :many })).to be_nil
    end

    it 'raises the frozen ArgumentError for a non-auto choice' do
      [:none, :required, 'get_fake_weather'].each do |choice|
        expect { protocol.validate_tool_prefs!({ choice: choice }) }.to raise_error(
          ArgumentError,
          "ollama_native does not support tool_choice: #{choice.inspect} " \
          '(native /api/chat has no tool_choice field)'
        )
      end
    end

    it 'raises the frozen ArgumentError for a parallel-call restriction' do
      [:one, 1, 2].each do |calls|
        expect { protocol.validate_tool_prefs!({ calls: calls }) }.to raise_error(
          ArgumentError,
          "ollama_native does not support parallel_tool_calls restriction: #{calls.inspect} " \
          '(native /api/chat has no parallel_tool_calls field)'
        )
      end
    end

    it 'checks the choice before the calls restriction' do
      expect { protocol.validate_tool_prefs!({ choice: :none, calls: :one }) }.to raise_error(
        ArgumentError, /does not support tool_choice/
      )
    end
  end

  describe '#render_schema' do
    it 'returns nil when there is no schema' do
      expect(protocol.render_schema(nil)).to be_nil
    end

    it 'returns the bare schema object, ignoring name and strict (spike cell E)' do
      schema = {
        name: 'response',
        schema: {
          type: 'object',
          properties: { animal: { type: 'string' }, legs: { type: 'integer' } },
          required: %w[animal legs]
        },
        strict: true
      }

      expect(protocol.render_schema(schema)).to eq(schema[:schema])
    end

    it 'returns a String schema itself, for JSON mode' do
      expect(protocol.render_schema('json')).to eq('json')
    end

    it 'returns a bare schema Hash that carries no name/strict wrapper' do
      bare = { type: 'object', properties: { name: { type: 'string' } }, required: ['name'] }

      expect(protocol.render_schema(bare)).to eq(bare)
    end

    it 'reads a string-keyed schema wrapper' do
      schema = { 'name' => 'response', 'schema' => { 'type' => 'object' }, 'strict' => false }

      expect(protocol.render_schema(schema)).to eq('type' => 'object')
    end

    it 'never emits a json_schema wrapper, response_format envelope, or strict flag' do
      schema = {
        name: 'response',
        schema: { type: 'object', properties: {}, required: [] },
        strict: true
      }

      expect(protocol.render_schema(schema).keys).not_to include(:json_schema, :response_format, :strict)
    end
  end

  describe '#render_tool_approval_response' do
    let(:tool_call) do
      RubyLLM::ToolCall.new(name: 'get_fake_weather', provider_call_id: 'call_1',
                            arguments: { 'town' => 'Faketown' })
    end

    it 'returns a tool message approving the call' do
      expect(protocol.render_tool_approval_response(tool_call, approved: true)).to eq(
        role: 'tool', content: 'Approved'
      )
    end

    it 'returns a tool message with the decline note, or Denied by default' do
      expect(protocol.render_tool_approval_response(tool_call, approved: false)).to eq(
        role: 'tool', content: 'Denied'
      )
      expect(
        protocol.render_tool_approval_response(tool_call, approved: false, note: 'Not now')
      ).to eq(role: 'tool', content: 'Not now')
    end

    it 'ignores a note when approved' do
      expect(
        protocol.render_tool_approval_response(tool_call, approved: true, note: 'Not now')
      ).to eq(role: 'tool', content: 'Approved')
    end

    it 'carries no tool_call_id key' do
      expect(protocol.render_tool_approval_response(tool_call, approved: true).keys).to eq(
        %i[role content]
      )
    end
  end

  describe 'rejected options (CONTRACT.md section 3.11)' do
    it 'does not list tool-choice restrictions in rejected_options' do
      expect(protocol.rejected_options(:chat)).to eq([])
      expect(protocol.rejected_options(:complete)).to eq([])
    end

    it 'keeps the frozen embed rejections' do
      expect(protocol.rejected_options(:embed)).to eq(%i[task_type title])
    end
  end

  describe 'wire shapes' do
    it 'never emits a /v1 path in any tool or schema output' do
      tool = weather_tool_class.new
      outputs = [
        protocol.tool_for(tool),
        protocol.render_tool_calls(
          [RubyLLM::ToolCall.new(name: 'fake', provider_call_id: 'call_1', arguments: {})]
        ),
        protocol.render_schema({ name: 'x', schema: { type: 'object' }, strict: nil }),
        protocol.render_tool_approval_response(
          RubyLLM::ToolCall.new(name: 'fake', arguments: {}), approved: true
        )
      ]

      expect(JSON.generate(outputs)).not_to include('/v1')
    end
  end

  describe 'stubbed-HTTP tool parse (cross-slice seams faked, see note)' do
    # NOTE: Slice 1 owns completion_url/render_payload/parse_completion_body
    # and Slice 5 owns render_message; those three seams are faked here with
    # minimal stand-ins so the real transport and the real parse_tool_calls
    # can be exercised against stubbed HTTP. Only the fakes are stubbed.
    let(:http_protocol) { described_class::Native.new(provider) }

    before do
      allow(http_protocol).to receive_messages(
        completion_url: 'api/chat',
        render_payload: {
          'model' => 'gemma4:12b-mlx', 'messages' => [], 'stream' => false,
          'tools' => [protocol.tool_for(weather_tool_class.new)]
        }
      )
      allow(http_protocol).to receive(:parse_completion_body) do |data, raw:|
        RubyLLM::Message.new(
          role: :assistant,
          content: data.dig('message', 'content'),
          tool_calls: http_protocol.parse_tool_calls(data.dig('message', 'tool_calls'), response: raw),
          model: data['model'],
          raw: raw
        )
      end
    end

    it 'parses object arguments from a stubbed native chat response' do
      cell_c_body = {
        'model' => 'gemma4:12b-mlx',
        'created_at' => '2026-12-15T00:00:00Z',
        'message' => {
          'role' => 'assistant',
          'content' => '',
          'tool_calls' => cell_c_tool_calls
        },
        'done_reason' => 'stop',
        'done' => true,
        'prompt_eval_count' => 38,
        'eval_count' => 49
      }
      stub_request(:post, 'http://127.0.0.1:11434/api/chat')
        .to_return(status: 200, body: JSON.generate(cell_c_body),
                   headers: { 'Content-Type' => 'application/json' })

      message = http_protocol.complete([], tools: {}, temperature: nil)

      expect(message.tool_calls['call_dtle103z'].arguments).to eq('town' => 'Faketown')
      expect(message.tool_calls['call_dtle103z'].arguments).to be_a(Hash)
    end

    it 'surfaces a native error body as a RubyLLM::Error naming the model' do
      stub_request(:post, 'http://127.0.0.1:11434/api/chat')
        .to_return(status: 404, body: JSON.generate({ 'error' => "model 'no-such-model-xyz' not found" }),
                   headers: { 'Content-Type' => 'application/json' })

      expect { http_protocol.complete([], tools: {}, temperature: nil) }.to raise_error(
        RubyLLM::Error, /no-such-model-xyz/
      )
    end
  end
end
