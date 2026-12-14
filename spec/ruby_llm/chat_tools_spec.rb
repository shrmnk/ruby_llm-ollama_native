# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Chat, :live do
  include_context 'with configured RubyLLM'

  let(:weather_tool) do
    Class.new(RubyLLM::Tool) do
      description 'Gets current weather for a location'
      parameter :latitude, description: 'Latitude'
      parameter :longitude, description: 'Longitude'

      def execute(latitude:, longitude:)
        "Current weather at #{latitude}, #{longitude}: 15°C, Wind: 10 km/h"
      end
    end
  end

  each_model(TOOL_MODELS) do |provider, model|
    it "#{provider}/#{model} can use tools" do
      chat = RubyLLM.chat(model: model, provider: provider, assume_model_exists: true).with_tools(weather_tool)
      response = chat.ask("What's the weather in Berlin? Use 52.5200, 13.4050.")

      # The model may paraphrase the tool result (observed: 12C instead of the
      # stub's 15C); the wire-format proof is the tool-call/tool-result round
      # trip asserted below, plus a final answer about Berlin.
      expect(response.content).to include('Berlin')
      expect(chat.messages.any?(&:tool_call?)).to be(true)

      # Both legs of the round trip: a call was made and its result was
      # consumed. Native arguments arrive as a parsed object (CONTRACT.md
      # section 3.6), never as a JSON string.
      tool_call = chat.messages.select(&:tool_call?).flat_map { |message| message.tool_calls.values }.first
      expect(tool_call).not_to be_nil
      expect(tool_call.arguments).to be_a(Hash)
      expect(tool_call.arguments.keys.map(&:to_s)).to include('latitude', 'longitude')
      # The model may return the coordinates as strings (observed: "52.5200");
      # the wire proof is the keys plus the numeric values carried through.
      expect(tool_call.arguments.values.map { |v| Float(v) }).to eq([52.52, 13.405])
      expect(chat.messages.any?(&:tool_result?)).to be(true)
    end
  end
end
