# frozen_string_literal: true

RSpec.shared_context 'with configured RubyLLM' do
  before do
    RubyLLM.configure do |config|
      config.ollama_native_api_key = ENV.fetch('OLLAMA_NATIVE_API_KEY', 'test')
      config.ollama_native_api_base = ENV.fetch('OLLAMA_NATIVE_API_BASE', 'http://localhost:11434')
      config.max_retries = 0
      config.retry_backoff_factor = 0
      config.retry_interval = 0
      config.retry_interval_randomness = 0
    end
  end
end
