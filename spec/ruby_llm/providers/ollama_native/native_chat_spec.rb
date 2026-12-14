# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Providers::OllamaNative::Native do
  let(:provider) do
    config = RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://127.0.0.1:11434'
      provider_config.max_retries = 0
    end
    RubyLLM::Providers::OllamaNative.new(config)
  end
  let(:chat_model) do
    RubyLLM::Model.new(id: 'gemma4:12b-mlx', name: 'gemma4:12b-mlx', provider: :ollama_native)
  end
  let(:protocol) { described_class.new(provider, chat_model) }

  let(:user_message) { RubyLLM::Message.new(role: :user, content: "What's 2 + 2?") }

  # Spike-shaped fake fixture: spike cell A (content "4", flat counters,
  # done_reason "stop", thinking present, no choices/usage objects).
  let(:cell_a_body) do
    {
      'model' => 'gemma4:12b-mlx',
      'created_at' => '2026-12-15T00:00:00Z',
      'message' => {
        'role' => 'assistant',
        'content' => '4',
        'thinking' => 'Fake reasoning: two plus two is four.'
      },
      'done' => true,
      'done_reason' => 'stop',
      'total_duration' => 6_000_000_000,
      'load_duration' => 5_630_000_000,
      'prompt_eval_count' => 38,
      'prompt_eval_cached_count' => 0,
      'prompt_eval_duration' => 100_000_000,
      'eval_count' => 49,
      'eval_duration' => 200_000_000
    }
  end

  describe '#completion_url' do
    it 'names the native chat endpoint, with no leading slash and no /v1' do
      expect(protocol.completion_url).to eq('api/chat')
    end
  end

  describe '#render_payload' do
    before do
      allow(protocol).to receive_messages(
        render_think: true,
        validate_tool_prefs!: nil,
        tool_for: { type: 'function', function: { name: 'fake_tool', parameters: {} } },
        render_schema: { 'type' => 'object' }
      )
    end

    def payload_for(messages, **kwargs)
      protocol.render_payload(messages, tools: {}, temperature: nil, model: chat_model, **kwargs)
    end

    it 'renders a plain user message with model, messages, and stream only' do
      payload = payload_for([user_message])

      expect(payload).to eq(
        model: 'gemma4:12b-mlx',
        messages: [{ role: 'user', content: "What's 2 + 2?" }],
        stream: false
      )
    end

    it 'keeps messages in input order with system inline, never hoisted' do
      messages = [
        RubyLLM::Message.new(role: :user, content: 'Hello'),
        RubyLLM::Message.new(role: :system, content: 'Be brief.'),
        RubyLLM::Message.new(role: :user, content: 'Again?')
      ]

      payload = payload_for(messages)

      expect(payload[:messages]).to eq(
        [
          { role: 'user', content: 'Hello' },
          { role: 'system', content: 'Be brief.' },
          { role: 'user', content: 'Again?' }
        ]
      )
    end

    it 'omits options when temperature and max_output_tokens are both nil' do
      expect(payload_for([user_message])).not_to have_key(:options)
    end

    it 'nests temperature in options, never at the top level' do
      payload = payload_for([user_message], temperature: 0)

      expect(payload[:options]).to eq(temperature: 0)
      expect(payload).not_to have_key(:temperature)
    end

    it 'maps max_output_tokens to options num_predict, never max_tokens' do
      payload = payload_for([user_message], max_output_tokens: 64)

      expect(payload[:options]).to eq(num_predict: 64)
      expect(payload).not_to have_key(:max_tokens)
      expect(payload).not_to have_key(:max_completion_tokens)
    end

    it 'combines temperature and num_predict in one options hash' do
      payload = payload_for([user_message], temperature: 0.5, max_output_tokens: 32)

      expect(payload[:options]).to eq(temperature: 0.5, num_predict: 32)
    end

    it 'passes the stream flag through' do
      payload = payload_for([user_message], stream: true)

      expect(payload[:stream]).to be(true)
    end

    it 'accepts and ignores citations and caching, never emitting them' do
      payload = payload_for([user_message], citations: true, caching: { key: 'fake' })

      expect(payload).not_to have_key(:citations)
      expect(payload).not_to have_key(:caching)
    end

    it 'never sets keep_alive itself' do
      expect(payload_for([user_message])).not_to have_key(:keep_alive)
    end

    it 'does not call render_think when thinking is nil' do
      allow(protocol).to receive(:render_think).and_raise('render_think must not be called without thinking')

      payload = payload_for([user_message], thinking: nil)

      expect(payload).not_to have_key(:think)
    end

    it 'delegates the think flag to render_think when thinking is set' do
      thinking = RubyLLM::Thinking::Config.new(enabled: true)

      payload = payload_for([user_message], thinking: thinking)

      expect(payload[:think]).to be(true)
      expect(protocol).to have_received(:render_think).with(thinking, model: chat_model)
    end

    it 'omits think when render_think returns nil' do
      allow(protocol).to receive(:render_think).and_return(nil)
      thinking = RubyLLM::Thinking::Config.new(enabled: true)

      payload = payload_for([user_message], thinking: thinking)

      expect(payload).not_to have_key(:think)
    end

    it 'passes a String think level through verbatim' do
      allow(protocol).to receive(:render_think).and_return('low')
      thinking = RubyLLM::Thinking::Config.new(effort: :low)

      payload = payload_for([user_message], thinking: thinking)

      expect(payload[:think]).to eq('low')
    end

    it 'raises the frozen ArgumentError for a thinking budget, before rendering' do
      thinking = RubyLLM::Thinking::Config.new(budget: 100)

      expect { payload_for([user_message], thinking: thinking) }
        .to raise_error(ArgumentError, 'Ollama has no thinking budget; use effort:')
      expect(protocol).not_to have_received(:render_think)
    end

    it 'omits tools when the tools hash is empty and never calls the tool seams' do
      allow(protocol).to receive(:validate_tool_prefs!).and_raise('must not be called without tools')
      allow(protocol).to receive(:tool_for).and_raise('must not be called without tools')

      payload = payload_for([user_message], tools: {})

      expect(payload).not_to have_key(:tools)
    end

    it 'validates tool prefs and renders tools only when tools are present' do
      fake_tool = double(name: 'fake_tool')
      tool_prefs = { choice: :auto, calls: :many }

      payload = payload_for([user_message], tools: { fake_tool: fake_tool }, tool_prefs: tool_prefs)

      expect(payload[:tools]).to eq([{ type: 'function', function: { name: 'fake_tool', parameters: {} } }])
      expect(protocol).to have_received(:validate_tool_prefs!).with(tool_prefs)
      expect(protocol).to have_received(:tool_for).with(fake_tool)
    end

    it 'normalises a nil tool_prefs to an empty hash for validation' do
      fake_tool = double(name: 'fake_tool')

      payload_for([user_message], tools: { fake_tool: fake_tool }, tool_prefs: nil)

      expect(protocol).to have_received(:validate_tool_prefs!).with({})
    end

    it 'never emits a tool_choice or parallel_tool_calls key' do
      fake_tool = double(name: 'fake_tool')

      payload = payload_for([user_message], tools: { fake_tool: fake_tool }, tool_prefs: { choice: :auto })

      expect(payload).not_to have_key(:tool_choice)
      expect(payload).not_to have_key(:parallel_tool_calls)
    end

    it 'renders format from render_schema only when a schema is present' do
      schema = { name: 'fake', schema: { 'type' => 'object' }, strict: false }

      payload = payload_for([user_message], schema: schema)

      expect(payload[:format]).to eq({ 'type' => 'object' })
      expect(protocol).to have_received(:render_schema).with(schema)
    end

    it 'omits format when render_schema returns nil' do
      allow(protocol).to receive(:render_schema).and_return(nil)
      schema = { name: 'fake', schema: { 'type' => 'object' }, strict: false }

      payload = payload_for([user_message], schema: schema)

      expect(payload).not_to have_key(:format)
    end

    it 'does not call render_schema when no schema is given' do
      allow(protocol).to receive(:render_schema).and_raise('must not be called without a schema')

      payload = payload_for([user_message], schema: nil)

      expect(payload).not_to have_key(:format)
    end
  end

  describe '#parse_completion_body' do
    it 'builds the assistant message from the flat native body' do
      message = protocol.parse_completion_body(cell_a_body, raw: nil)

      expect(message).to be_a(RubyLLM::Message)
      expect(message.role).to eq(:assistant)
      expect(message.content).to eq('4')
      expect(message.thinking.text).to eq('Fake reasoning: two plus two is four.')
      expect(message.thinking.signature).to be_nil
      expect(message.raw_reasoning).to be_nil
      expect(message.finish_reason).to eq(:stop)
      expect(message.model).to eq('gemma4:12b-mlx')
      expect(message.tool_calls).to be_empty
    end

    it 'maps usage from the flat counters, with thinking included in output' do
      message = protocol.parse_completion_body(cell_a_body, raw: nil)

      expect(message.tokens.input).to eq(38)
      expect(message.tokens.output).to eq(49)
      expect(message.tokens.cache_read).to be_nil
      expect(message.tokens.cache_write).to be_nil
      expect(message.tokens.thinking).to be_nil
      # Tokens normalises an empty server_tool_use hash to nil.
      expect(message.tokens.server_tool_use).to be_nil
      expect(message.tokens.reported_cost).to be_nil
    end

    it 'ignores prompt_eval_cached_count and the nanosecond durations' do
      body = cell_a_body.merge('prompt_eval_cached_count' => 6)

      message = protocol.parse_completion_body(body, raw: nil)

      expect(message.tokens.cache_read).to be_nil
      expect(message.tokens.cache_write).to be_nil
    end

    it 'parses thinking unconditionally whenever message.thinking is present' do
      body = cell_a_body.merge('message' => { 'role' => 'assistant', 'content' => '4', 'thinking' => 'Some thought.' })

      message = protocol.parse_completion_body(body, raw: nil)

      expect(message.thinking.text).to eq('Some thought.')
    end

    it 'leaves thinking nil when the body carries no thinking field' do
      body = cell_a_body.merge('message' => { 'role' => 'assistant', 'content' => '4' })

      message = protocol.parse_completion_body(body, raw: nil)

      expect(message.thinking).to be_nil
    end

    it 'passes content through as-is when it is nil' do
      body = cell_a_body.merge('message' => { 'role' => 'assistant', 'content' => nil })

      message = protocol.parse_completion_body(body, raw: nil)

      expect(message.content).to be_nil
    end

    it 'treats a body with done: false or no done key as a normal body' do
      without_done = protocol.parse_completion_body(cell_a_body.except('done'), raw: nil)
      unfinished = protocol.parse_completion_body(cell_a_body.merge('done' => false), raw: nil)

      expect(without_done.content).to eq('4')
      expect(unfinished.content).to eq('4')
      expect(unfinished.finish_reason).to eq(:stop)
    end

    it 'does not inspect an error key on the body' do
      body = cell_a_body.merge('error' => 'should be ignored by the parser')

      message = protocol.parse_completion_body(body, raw: nil)

      expect(message.content).to eq('4')
    end
  end

  describe '#parse_completion_usage' do
    it 'returns the frozen usage kwargs from the whole body' do
      expect(protocol.parse_completion_usage(cell_a_body)).to eq(
        input_tokens: 38,
        output_tokens: 49,
        cache_read_tokens: nil,
        cache_write_tokens: nil,
        thinking_tokens: nil,
        server_tool_use: {},
        reported_cost: nil
      )
    end

    it 'returns nil counters when the body carries none' do
      expect(protocol.parse_completion_usage({})).to eq(
        input_tokens: nil,
        output_tokens: nil,
        cache_read_tokens: nil,
        cache_write_tokens: nil,
        thinking_tokens: nil,
        server_tool_use: {},
        reported_cost: nil
      )
    end
  end

  describe '#normalize_finish_reason' do
    it "maps the only proven done_reason, 'stop'" do
      expect(protocol.normalize_finish_reason('stop')).to eq(:stop)
    end

    it 'returns nil for a nil reason' do
      expect(protocol.normalize_finish_reason(nil)).to be_nil
    end

    it 'falls through to the downcased symbol for unobserved reasons without inventing a mapping' do
      expect(protocol.normalize_finish_reason('Length')).to eq(:length)
      expect(protocol.normalize_finish_reason('weird_reason')).to eq(:weird_reason)
    end

    it 'keeps the frozen FINISH_REASONS constant to the single proven mapping' do
      expect(described_class::Chat::FINISH_REASONS).to eq({ 'stop' => :stop })
    end
  end

  describe 'plain-text message rendering' do
    it 'renders every role as its own string, including system' do
      expect(protocol.render_role(:system)).to eq('system')
      expect(protocol.render_role(:user)).to eq('user')
      expect(protocol.render_role(:assistant)).to eq('assistant')
      expect(protocol.render_role(:tool)).to eq('tool')
    end

    it 'renders content as a plain string and ignores attachments in render_content' do
      expect(protocol.render_content(nil)).to eq('')
      expect(protocol.render_content('hello')).to eq('hello')
      expect(protocol.render_content('hello', [double(type: :image)])).to eq('hello')
    end

    it 'renders system and user messages as role plus plain-string content' do
      system = RubyLLM::Message.new(role: :system, content: 'Be brief.')
      user = RubyLLM::Message.new(role: :user, content: 'Hi')

      expect(protocol.render_message(system)).to eq({ role: 'system', content: 'Be brief.' })
      expect(protocol.render_message(user)).to eq({ role: 'user', content: 'Hi' })
    end

    it 'renders an assistant message with no thinking key on replay' do
      thinking = RubyLLM::Thinking.build(text: 'Earlier thought.')
      assistant = RubyLLM::Message.new(role: :assistant, content: 'Done.', thinking: thinking)

      expect(protocol.render_message(assistant)).to eq({ role: 'assistant', content: 'Done.' })
    end

    it 'renders a tool result as role tool with string content only' do
      result = RubyLLM::Message.new(role: :tool, content: '{"town":"Faketown"}', tool_call_id: 'call_1')

      expect(protocol.render_message(result)).to eq({ role: 'tool', content: '{"town":"Faketown"}' })
    end

    it 'puts image attachments as base64 strings in an images array' do
      image = double(type: :image, encoded: 'ZmFrZS1pbWFnZQ==')
      user = double(role: :user, content: 'Look', attachments: [image], tool_result?: false, tool_call?: false)

      expect(protocol.render_message(user)).to eq(
        { role: 'user', content: 'Look', images: ['ZmFrZS1pbWFnZQ=='] }
      )
    end

    it 'inlines text attachments after the message text, in order' do
      first = double(type: :text, content: 'First file.', for_llm: 'First file.')
      second = double(type: :text, content: 'Second file.', for_llm: 'Second file.')
      user = double(role: :user, content: 'Read these:', attachments: [first, second],
                    tool_result?: false, tool_call?: false)

      expect(protocol.render_message(user)).to eq(
        { role: 'user', content: "Read these:\n\nFirst file.\n\nSecond file." }
      )
    end

    it 'uses an empty string for a message with no text but with images' do
      image = double(type: :image, encoded: 'ZmFrZS1pbWFnZQ==')
      user = double(role: :user, content: nil, attachments: [image], tool_result?: false, tool_call?: false)

      expect(protocol.render_message(user)).to eq({ role: 'user', content: '', images: ['ZmFrZS1pbWFnZQ=='] })
    end
  end

  describe 'plain chat over stubbed HTTP' do
    before do
      stub_request(:post, 'http://127.0.0.1:11434/api/chat')
        .to_return(status: 200, body: JSON.generate(cell_a_body),
                   headers: { 'Content-Type' => 'application/json' })
    end

    it 'posts POST api/chat with stream false and parses the flat response' do
      response = protocol.complete([user_message], tools: {}, temperature: nil)

      expect(response).to be_a(RubyLLM::Message)
      expect(response.role).to eq(:assistant)
      expect(response.content).to eq('4')
      expect(response.thinking.text).to eq('Fake reasoning: two plus two is four.')
      expect(response.finish_reason).to eq(:stop)
      expect(response.model).to eq('gemma4:12b-mlx')
      expect(response.tokens.input).to eq(38)
      expect(response.tokens.output).to eq(49)
      expect(response.raw.status).to eq(200)
      expect(
        a_request(:post, 'http://127.0.0.1:11434/api/chat').with(
          body: JSON.generate(
            'model' => 'gemma4:12b-mlx',
            'messages' => [{ 'role' => 'user', 'content' => "What's 2 + 2?" }],
            'stream' => false
          )
        )
      ).to have_been_made.once
    end

    it 'sends temperature 0 as options temperature' do
      protocol.complete([user_message], tools: {}, temperature: 0)

      expect(
        a_request(:post, 'http://127.0.0.1:11434/api/chat').with(
          body: JSON.generate(
            'model' => 'gemma4:12b-mlx',
            'messages' => [{ 'role' => 'user', 'content' => "What's 2 + 2?" }],
            'stream' => false,
            'options' => { 'temperature' => 0 }
          )
        )
      ).to have_been_made.once
    end
  end

  describe 'native error envelope' do
    def error_body_json
      JSON.generate('error' => "model 'no-such-model-xyz' not found")
    end

    it 'surfaces the 404 string envelope as a RubyLLM::Error naming the model, with no override' do
      stub_request(:post, 'http://127.0.0.1:11434/api/chat')
        .to_return(status: 404, body: error_body_json, headers: { 'Content-Type' => 'application/json' })

      expect { protocol.complete([user_message], tools: {}, temperature: nil) }
        .to raise_error(RubyLLM::Error, /model 'no-such-model-xyz' not found/)
    end

    it 'returns the native string error verbatim through the base parse_error' do
      response = double(body: error_body_json)

      expect(provider.parse_error(response)).to eq("model 'no-such-model-xyz' not found")
    end

    it 'yields no error code for the native string envelope' do
      response = double(body: error_body_json)

      expect(provider.parse_error_code(response)).to be_nil
    end

    it 'reports the 404 response status on the raised error' do
      stub_request(:post, 'http://127.0.0.1:11434/api/chat')
        .to_return(status: 404, body: error_body_json, headers: { 'Content-Type' => 'application/json' })

      raised = nil
      begin
        protocol.complete([user_message], tools: {}, temperature: nil)
      rescue RubyLLM::Error => e
        raised = e
      end

      expect(raised).not_to be_nil
      expect(raised.response.status).to eq(404)
      expect(raised.provider_message).to eq("model 'no-such-model-xyz' not found")
    end
  end
end
