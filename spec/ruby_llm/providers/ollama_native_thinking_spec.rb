# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Providers::OllamaNative do
  describe 'thinking off control (validation fix D1)' do
    it 'returns the disabled control for any model id' do
      expect(described_class.thinking_off_control('gemma4:12b-mlx')).to eq({ enabled: false })
    end

    it 'resolves Thinking::Config.disabled for an ollama_native model without raising' do
      model = RubyLLM::Model.new(id: 'gemma4:12b-mlx', name: 'gemma4:12b-mlx', provider: :ollama_native)

      resolved = RubyLLM::Thinking::Config.disabled.resolve(model)

      expect(resolved).to be_disabled
      expect(resolved.enabled).to be(false)
    end

    it 'renders think: false for a disabled thinking config' do
      config = RubyLLM::Configuration.new.tap do |provider_config|
        provider_config.ollama_native_api_base = 'http://127.0.0.1:11434'
      end
      provider = described_class.new(config)
      protocol = described_class::Native.new(provider)
      model = RubyLLM::Model.new(id: 'gemma4:12b-mlx', name: 'gemma4:12b-mlx', provider: :ollama_native)
      thinking = RubyLLM::Thinking::Config.disabled.resolve(model)
      message = RubyLLM::Message.new(role: :user, content: "What's 2 + 2?")

      payload = protocol.render_payload([message], tools: {}, temperature: nil, model: model,
                                                   thinking: thinking)

      expect(payload[:think]).to be(false)
    end
  end

  describe 'live thinking control (validation fix D1)', :live do
    include_context 'with configured RubyLLM'

    it 'ollama_native/gemma4:12b-mlx answers with thinking off via with_thinking(false)' do
      response = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
                        .with_temperature(0).with_thinking(false).ask("What's 3 + 3?")

      expect(response.content).to include('6')
      expect(response.thinking).to be_nil
      expect(response.tokens.input.to_i).to be_positive
      expect(response.tokens.output.to_i).to be_positive
    end

    it 'ollama_native/gemma4:12b-mlx answers a plain ask with fresh live evidence' do
      response = RubyLLM.chat(model: 'gemma4:12b-mlx', provider: :ollama_native, assume_model_exists: true)
                        .with_temperature(0).ask('What is 4 + 4?')

      expect(response.content).to include('8')
      expect(response.role).to eq(:assistant)
      expect(response.finish_reason).to eq(:stop)
      expect(response.tokens.input.to_i).to be_positive
      expect(response.tokens.output.to_i).to be_positive
    end
  end
end
