# frozen_string_literal: true

# rubocop:disable RSpec/SpecFilePathFormat -- filename frozen by CONTRACT.md section 1
require 'spec_helper'

# Slice 2 unit specs: NDJSON streaming and thinking, stubbed HTTP only.
#
# Slice 1 stand-ins: build_chunk delegates usage and finish-reason mapping
# to Slice 1's parse_completion_usage / normalize_finish_reason (CONTRACT.md
# sections 2.3 and 3.3), which are still stubs in this worktree. The
# stand-ins below implement those two frozen mappings verbatim so the
# streaming plumbing can be proven in isolation. Slice 1 has landed
# at integration; the stand-ins are retained as labelled isolation
# aids (the real seams are proven by Slice 1's specs and the live
# streaming spec). Slice 3's parse_tool_calls is stubbed per example
# for the same reason.
RSpec.describe RubyLLM::Providers::OllamaNative::Native do
  let(:protocol) { described_class.new(provider) }

  let(:provider) do
    RubyLLM::Providers::OllamaNative.new(config)
  end

  let(:config) do
    RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://127.0.0.1:11434'
    end
  end

  def install_slice1_standins
    allow(protocol).to receive(:parse_completion_usage) do |data|
      {
        input_tokens: data['prompt_eval_count'],
        output_tokens: data['eval_count'],
        cache_read_tokens: nil,
        cache_write_tokens: nil,
        thinking_tokens: nil,
        server_tool_use: {},
        reported_cost: nil
      }
    end
    allow(protocol).to receive(:normalize_finish_reason) do |reason|
      next nil if reason.nil?

      reason.to_s == 'stop' ? :stop : reason.to_s.downcase.to_sym
    end
    allow(protocol).to receive(:completion_url).and_return('api/chat')
  end

  def stub_chat(body, status: 200)
    stub_request(:post, 'http://127.0.0.1:11434/api/chat')
      .to_return(status:, headers: { 'Content-Type' => 'application/x-ndjson' }, body:)
  end

  def ndjson(*lines)
    lines.map { |line| JSON.generate(line) }.join("\n")
  end

  describe '#render_think' do
    it 'omits the field when thinking is nil' do
      expect(protocol.render_think(nil, model: nil)).to be_nil
    end

    it 'raises for a thinking budget, before any other mapping' do
      expect do
        protocol.render_think(RubyLLM::Thinking::Config.new(budget: 1000), model: nil)
      end.to raise_error(ArgumentError, 'Ollama has no thinking budget; use effort:')
    end

    it 'raises for a budget even when the config is otherwise disabled' do
      config = RubyLLM::Thinking::Config.new(budget: 1000, effort: :none)

      expect do
        protocol.render_think(config, model: nil)
      end.to raise_error(ArgumentError, 'Ollama has no thinking budget; use effort:')
    end

    it 'maps disabled thinking to false' do
      expect(protocol.render_think(RubyLLM::Thinking::Config.new(enabled: false), model: nil)).to be(false)
      expect(protocol.render_think(RubyLLM::Thinking::Config.new(effort: :none), model: nil)).to be(false)
    end

    it 'maps an effort to its model-defined level String' do
      expect(protocol.render_think(RubyLLM::Thinking::Config.new(effort: :high), model: nil)).to eq('high')
      expect(protocol.render_think(RubyLLM::Thinking::Config.new(effort: 'low'), model: nil)).to eq('low')
    end

    it 'maps enabled thinking with no effort to true' do
      expect(protocol.render_think(RubyLLM::Thinking::Config.new(enabled: true), model: nil)).to be(true)
      expect(protocol.render_think(RubyLLM::Thinking::Config.new, model: nil)).to be(true)
    end

    it 'ignores display: for the wire value' do
      thinking = RubyLLM::Thinking::Config.new(effort: :low, display: :summarized)

      expect(protocol.render_think(thinking, model: nil)).to eq('low')
    end

    it 'ignores the model argument in the first implementation' do
      model = double(id: 'gemma4:12b-mlx')
      thinking = RubyLLM::Thinking::Config.new(effort: :high)

      expect(protocol.render_think(thinking, model:)).to eq('high')
      expect(protocol.render_think(thinking, model: nil)).to eq('high')
    end
  end

  describe '#stream_url' do
    it 'is the completion URL' do
      allow(protocol).to receive(:completion_url).and_return('api/chat')

      expect(protocol.stream_url).to eq('api/chat')
      expect(protocol).to have_received(:completion_url)
    end
  end

  describe '#build_chunk' do
    before { install_slice1_standins }

    let(:line) do
      {
        'model' => 'gemma4:12b-mlx',
        'created_at' => '2026-12-15T00:00:00Z',
        'message' => { 'role' => 'assistant', 'content' => 'One', 'thinking' => 'reason' },
        'done' => false
      }
    end

    it 'carries the message delta, model, and thinking separately from content' do
      chunk = protocol.build_chunk(line)

      expect(chunk).to be_a(RubyLLM::Chunk)
      expect(chunk.role).to eq(:assistant)
      expect(chunk.model).to eq('gemma4:12b-mlx')
      expect(chunk.content).to eq('One')
      expect(chunk.thinking.text).to eq('reason')
      expect(chunk.finish_reason).to be_nil
    end

    it 'passes a thinking-only line through as a thinking fragment, not an empty content delta' do
      thinking_line = line.merge(
        'message' => { 'role' => 'assistant', 'content' => '', 'thinking' => 'frag' }
      )

      chunk = protocol.build_chunk(thinking_line)

      expect(chunk.content).to eq('')
      expect(chunk.thinking.text).to eq('frag')
    end

    it 'keeps a missing content key as nil content with its thinking fragment' do
      thinking_line = line.merge('message' => { 'role' => 'assistant', 'thinking' => 'frag' })

      chunk = protocol.build_chunk(thinking_line)

      expect(chunk.content).to be_nil
      expect(chunk.thinking.text).to eq('frag')
    end

    it 'reports no thinking when the line carries none' do
      chunk = protocol.build_chunk(line.merge('message' => { 'role' => 'assistant', 'content' => 'One' }))

      expect(chunk.thinking).to be_nil
    end

    it 'maps the final done:true line to usage counters and a finish reason' do
      final_line = line.merge(
        'message' => { 'role' => 'assistant', 'content' => 'Three' },
        'done' => true,
        'done_reason' => 'stop',
        'prompt_eval_count' => 27,
        'eval_count' => 97
      )

      chunk = protocol.build_chunk(final_line)

      expect(chunk.tokens.input).to eq(27)
      expect(chunk.tokens.output).to eq(97)
      expect(chunk.finish_reason).to eq(:stop)
    end

    it 'leaves non-final lines with no usage counters' do
      chunk = protocol.build_chunk(line)

      expect(chunk.tokens.input).to be_nil
      expect(chunk.tokens.output).to be_nil
    end

    it 'delegates usage to parse_completion_usage with the whole line' do
      protocol.build_chunk(line)

      expect(protocol).to have_received(:parse_completion_usage).with(line)
    end

    it 'delegates the finish reason to normalize_finish_reason' do
      protocol.build_chunk(line.merge('done_reason' => 'stop'))

      expect(protocol).to have_received(:normalize_finish_reason).with('stop')
    end

    it 'does not split <think> tags: thinking comes only from the thinking field' do
      tagged = line.merge(
        'message' => { 'role' => 'assistant', 'content' => '<think>hidden</think>answer' }
      )

      chunk = protocol.build_chunk(tagged)

      expect(chunk.content).to eq('<think>hidden</think>answer')
      expect(chunk.thinking).to be_nil
    end

    it 'does not special-case a [DONE] content value' do
      done_line = line.merge('message' => { 'role' => 'assistant', 'content' => '[DONE]' })

      expect(protocol.build_chunk(done_line).content).to eq('[DONE]')
    end

    context 'when the line carries tool calls' do
      def tool_call
        RubyLLM::ToolCall.new(
          id: 'call_1', provider_call_id: 'call_1', name: 'get_fake_weather',
          arguments: { 'town' => 'Faketown' }
        )
      end

      def tool_line
        line.merge(
          'message' => {
            'role' => 'assistant', 'content' => '',
            'tool_calls' => [
              {
                'id' => 'call_1',
                'function' => {
                  'index' => 0, 'name' => 'get_fake_weather', 'arguments' => { 'town' => 'Faketown' }
                }
              }
            ]
          }
        )
      end

      it 'parses them with stream_keys: false and carries them on the chunk' do
        allow(protocol).to receive(:parse_tool_calls).and_return('call_1' => tool_call)

        chunk = protocol.build_chunk(tool_line)

        expect(protocol).to have_received(:parse_tool_calls).with(
          tool_line.dig('message', 'tool_calls'), parse_arguments: true, stream_keys: false
        )
        expect(chunk.tool_calls['call_1'].name).to eq('get_fake_weather')
        expect(chunk.tool_calls['call_1'].arguments).to eq('town' => 'Faketown')
      end
    end

    it 'does not call parse_tool_calls when the line carries no tool calls' do
      allow(protocol).to receive(:parse_tool_calls)

      chunk = protocol.build_chunk(line)

      expect(protocol).not_to have_received(:parse_tool_calls)
      expect(chunk.tool_calls).to be_empty
    end
  end

  describe '#stream_events' do
    let(:payload) do
      { model: 'gemma4:12b-mlx', messages: [{ role: 'user', content: 'Count from 1 to 3' }], stream: true }
    end

    def stream_line(content)
      {
        'model' => 'gemma4:12b-mlx',
        'message' => { 'role' => 'assistant', 'content' => content },
        'done' => false
      }
    end

    it 'yields each parsed NDJSON line Hash in order and returns the response' do
      stub_chat("#{ndjson(stream_line('One'), stream_line('Two'))}\n")

      events = []
      response = protocol.stream_events('api/chat', payload) { |event| events << event }

      expect(events).to eq([stream_line('One'), stream_line('Two')])
      expect(response.status).to eq(200)
    end

    it 'posts the payload to the NDJSON endpoint' do
      stub_chat("#{ndjson(stream_line('One'))}\n")

      events = []
      protocol.stream_events('api/chat', payload) { |event| events << event }

      expect(WebMock).to have_requested(:post, 'http://127.0.0.1:11434/api/chat').with(
        body: {
          'model' => 'gemma4:12b-mlx',
          'messages' => [{ 'role' => 'user', 'content' => 'Count from 1 to 3' }],
          'stream' => true
        }
      )
    end

    it 'merges additional headers into the request' do
      stub_chat("#{ndjson(stream_line('One'))}\n")

      events = []
      protocol.stream_events('api/chat', payload, 'X-Fake' => 'yes') { |event| events << event }

      expect(WebMock).to have_requested(:post, 'http://127.0.0.1:11434/api/chat').with(headers: { 'X-Fake' => 'yes' })
    end

    it 'yields a final line that arrives without a trailing newline' do
      stub_chat(ndjson(stream_line('One'), stream_line('Two')))

      events = []
      protocol.stream_events('api/chat', payload) { |event| events << event }

      expect(events).to eq([stream_line('One'), stream_line('Two')])
    end

    it 'skips blank lines' do
      stub_chat("\n#{ndjson(stream_line('One'))}\n\n")

      events = []
      protocol.stream_events('api/chat', payload) { |event| events << event }

      expect(events).to eq([stream_line('One')])
    end

    it 'skips a non-object JSON line instead of treating it as an event' do
      stub_chat("#{JSON.generate('[DONE]')}\n#{ndjson(stream_line('One'))}\n")

      events = []
      protocol.stream_events('api/chat', payload) { |event| events << event }

      expect(events).to eq([stream_line('One')])
    end

    it 'holds a partial line across reads until its newline arrives' do
      state = described_class::NDJSONState.new
      events = []
      handler = proc { |event| events << event }

      partial = '{"model":"gemma4:12b-mlx","message":{"role":"assistant","content":"On'
      protocol.send(:process_ndjson_chunk, partial, state, {}, &handler)
      expect(events).to be_empty

      protocol.send(:process_ndjson_chunk, "e\"},\"done\":false}\n", state, {}, &handler)

      expect(events).to eq([stream_line('One')])
      expect(state.buffer).to eq('')
    end

    it 'raises a RubyLLM::Error for a mid-stream error line, not a chunk' do
      error_line = { 'error' => 'model unavailable' }
      stub_chat("#{ndjson(stream_line('One'), error_line)}\n")

      events = []
      expect do
        protocol.stream_events('api/chat', payload) { |event| events << event }
      end.to raise_error(RubyLLM::Error, /model unavailable/)
      expect(events).to eq([stream_line('One')])
    end

    it 'raises a RubyLLM::Error naming the model for an HTTP error body' do
      stub_chat(JSON.generate('error' => "model 'no-such-model-xyz' not found"), status: 404)

      expect do
        events = []
        protocol.stream_events('api/chat', payload) { |event| events << event }
      end.to raise_error(RubyLLM::Error, /no-such-model-xyz/)
    end

    it 'raises a RubyLLM::Error for an unparseable NDJSON line' do
      stub_chat("{\"model\":\"gemma4:12b-mlx\",\n")

      expect do
        events = []
        protocol.stream_events('api/chat', payload) { |event| events << event }
      end.to raise_error(RubyLLM::Error, /unparseable NDJSON/)
    end
  end

  # stream_response is private in the base Streaming module (it runs via
  # complete_request in production), so these examples reach it via send.
  describe '#stream_response' do
    before { install_slice1_standins }

    let(:payload) do
      { model: 'gemma4:12b-mlx', messages: [{ role: 'user', content: 'Count from 1 to 3' }], stream: true }
    end

    # Cell B fragment shape: thinking fragments first, then content
    # fragments, then a final done:true line carrying the counters.
    let(:body) do
      lines = [
        {
          'model' => 'gemma4:12b-mlx',
          'message' => { 'role' => 'assistant', 'content' => '', 'thinking' => 'Reason' },
          'done' => false
        },
        {
          'model' => 'gemma4:12b-mlx',
          'message' => { 'role' => 'assistant', 'content' => '', 'thinking' => 'ing ' },
          'done' => false
        },
        {
          'model' => 'gemma4:12b-mlx',
          'message' => { 'role' => 'assistant', 'content' => '', 'thinking' => 'trace' },
          'done' => false
        },
        { 'model' => 'gemma4:12b-mlx', 'message' => { 'role' => 'assistant', 'content' => 'One' }, 'done' => false },
        { 'model' => 'gemma4:12b-mlx', 'message' => { 'role' => 'assistant', 'content' => "\n" }, 'done' => false },
        { 'model' => 'gemma4:12b-mlx', 'message' => { 'role' => 'assistant', 'content' => 'Two' }, 'done' => false },
        { 'model' => 'gemma4:12b-mlx', 'message' => { 'role' => 'assistant', 'content' => "\n" }, 'done' => false },
        { 'model' => 'gemma4:12b-mlx', 'message' => { 'role' => 'assistant', 'content' => 'Three' }, 'done' => false },
        { 'model' => 'gemma4:12b-mlx', 'message' => { 'role' => 'assistant', 'content' => '' },
          'done' => true, 'done_reason' => 'stop', 'prompt_eval_count' => 27, 'eval_count' => 97 }
      ]
      "#{ndjson(*lines)}\n"
    end

    it 'accumulates thinking separately from content, with thinking first' do
      stub_chat(body)
      chunks = []

      message = protocol.send(:stream_response, payload, {}) { |chunk| chunks << chunk }

      expect(message.role).to eq(:assistant)
      expect(message.content).to eq("One\nTwo\nThree")
      expect(message.thinking.text).to eq('Reasoning trace')
      expect(message.tokens.input).to eq(27)
      expect(message.tokens.output).to eq(97)
      expect(message.finish_reason).to eq(:stop)
      expect(message.model).to eq('gemma4:12b-mlx')
      expect(chunks.size).to eq(9)
    end

    it 'yields thinking-only chunks that are not empty content deltas' do
      stub_chat(body)
      chunks = []

      protocol.send(:stream_response, payload, {}) { |chunk| chunks << chunk }

      thinking_chunks = chunks.first(3)
      expect(thinking_chunks.map(&:content)).to all(eq(''))
      expect(thinking_chunks.map { |chunk| chunk.thinking.text }).to eq(['Reason', 'ing ', 'trace'])
      first_content_index = chunks.index { |chunk| chunk.content == 'One' }
      expect(chunks.index(thinking_chunks.first)).to be < first_content_index
    end

    it 'raises when the provider returns no stream events' do
      stub_chat('')

      expect do
        chunks = []
        protocol.send(:stream_response, payload, {}) { |chunk| chunks << chunk }
      end.to raise_error(RubyLLM::Error, /no stream events/)
    end
  end
end

# rubocop:enable RSpec/SpecFilePathFormat
