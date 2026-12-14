# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Chat, :live do
  include_context 'with configured RubyLLM'

  each_model(CHAT_MODELS) do |provider, model|
    it "#{provider}/#{model} supports streaming responses" do
      chunks = []
      chat = RubyLLM.chat(model: model, provider: provider, assume_model_exists: true)

      response = chat.ask('Count from 1 to 3') { |chunk| chunks << chunk }

      expect(chunks).not_to be_empty
      expect(chunks).to all(be_a(RubyLLM::Chunk))
      expect(chunks.first).to be_a(RubyLLM::Chunk)
      expect(response.content).to match(/3|Three/)
      expect(response.tokens.input).to be_a(Integer)
      expect(response.tokens.output).to be_a(Integer)
      expect(response.thinking).not_to be_nil
      expect(response.thinking.text).not_to be_empty
      expect(response.raw.status).to eq(200)
      expect(response.raw.headers).not_to be_empty
    end

    it "#{provider}/#{model} streams with an explicit thinking effort" do
      # Wire acceptance only: gemma4 accepts the String level without
      # error (probe 15 Dec 2026); whether the level changes behaviour
      # is unproven (CONTRACT.md section 6, question 7).
      chunks = []
      chat = RubyLLM.chat(model: model, provider: provider, assume_model_exists: true)
                    .with_thinking(effort: :high)

      response = chat.ask('Count from 1 to 3') { |chunk| chunks << chunk }

      expect(chunks).not_to be_empty
      expect(response.content).to match(/3|Three/)
      expect(response.thinking).not_to be_nil
      expect(response.thinking.text).not_to be_empty
    end

    it "#{provider}/#{model} delivers thinking fragments before content" do
      chunks = []
      chat = RubyLLM.chat(model: model, provider: provider, assume_model_exists: true)

      response = chat.ask('Count from 1 to 3') { |chunk| chunks << chunk }

      thinking_chunks = chunks.select { |chunk| chunk.thinking&.text }
      content_chunks = chunks.reject { |chunk| chunk.content.to_s.empty? }

      expect(thinking_chunks).not_to be_empty
      expect(content_chunks).not_to be_empty
      expect(chunks.any? { |chunk| chunk.thinking && chunk.content.to_s.empty? }).to be(true)
      expect(chunks.index(thinking_chunks.first)).to be < chunks.index(content_chunks.first)
      expect(response.thinking).not_to be_nil
      expect(response.thinking.text).not_to be_empty
      expect(response.content).not_to be_empty
    end
  end
end
