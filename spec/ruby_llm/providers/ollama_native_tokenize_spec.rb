# frozen_string_literal: true

# rubocop:disable RSpec/SpecFilePathFormat -- file name frozen by CONTRACT.md section 1;
# the generator's native*_spec.rb convention conflicts with the frozen name and is
# for the coordinator to reconcile at integration (rename files or amend config).
require 'spec_helper'

RSpec.describe RubyLLM::Providers::OllamaNative::Native do
  subject(:protocol) { described_class.new(provider) }

  let(:provider) do
    RubyLLM::Providers::OllamaNative.new(config)
  end

  let(:config) do
    RubyLLM::Configuration.new.tap do |provider_config|
      provider_config.ollama_native_api_base = 'http://localhost:11434'
    end
  end

  # Decision (CONTRACT.md section 6, question 1): explicit non-support.
  # Probed 15 Dec 2026 against Ollama 0.40.21: GET/POST /api/tokenize,
  # /api/tokenization, /api/count_tokens, /api/tokens and /api/encode
  # all returned HTTP 404 "404 page not found". No endpoint exists to
  # implement against, and no client-side estimate may stand in for a
  # provider count. Every seam raises RubyLLM::Error with the section 4
  # label, so no NotImplementedError and no HTTP request ever escapes.

  describe 'count_tokens seams' do
    it 'raises RubyLLM::Error from render_count_tokens_payload' do
      expect do
        protocol.render_count_tokens_payload([], tools: {}, model: nil)
      end.to raise_error(
        RubyLLM::Error,
        /OllamaNative doesn't support token counting.*HTTP 404/
      )
    end

    it 'raises RubyLLM::Error from count_tokens_url' do
      expect { protocol.count_tokens_url }.to raise_error(
        RubyLLM::Error, /OllamaNative doesn't support token counting/
      )
    end

    it 'raises RubyLLM::Error from parse_count_tokens_response' do
      expect { protocol.parse_count_tokens_response(nil) }.to raise_error(
        RubyLLM::Error, /OllamaNative doesn't support token counting/
      )
    end

    it 'fails count_tokens as RubyLLM::Error without making an HTTP request' do
      expect { protocol.count_tokens([], tools: {}) }.to raise_error(
        RubyLLM::Error, /OllamaNative doesn't support token counting/
      )
    end
  end

  describe 'tokenization seams' do
    it 'raises RubyLLM::Error from render_tokenization_payload' do
      expect do
        protocol.render_tokenization_payload('fake text', model: 'gemma4:12b-mlx')
      end.to raise_error(
        RubyLLM::Error,
        /OllamaNative doesn't support text tokenization.*HTTP 404/
      )
    end

    it 'raises RubyLLM::Error from tokenization_url' do
      expect { protocol.tokenization_url }.to raise_error(
        RubyLLM::Error, /OllamaNative doesn't support text tokenization/
      )
    end

    it 'raises RubyLLM::Error from parse_tokenization_response' do
      expect do
        protocol.parse_tokenization_response(nil, model: 'gemma4:12b-mlx')
      end.to raise_error(
        RubyLLM::Error, /OllamaNative doesn't support text tokenization/
      )
    end

    it 'fails tokenize as RubyLLM::Error without making an HTTP request' do
      expect { protocol.tokenize('fake text', model: 'gemma4:12b-mlx') }.to raise_error(
        RubyLLM::Error, /OllamaNative doesn't support text tokenization/
      )
    end
  end
end

# rubocop:enable RSpec/SpecFilePathFormat
