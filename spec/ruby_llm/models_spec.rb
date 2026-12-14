# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Models do
  include_context 'with configured RubyLLM'

  it 'allows provider model ids that are missing from the registry' do
    expect(RubyLLM::Providers::OllamaNative.assume_models_exist?).to be(true)
  end

  it 'lists pulled models from the local daemon', :live do
    models = RubyLLM::Providers::OllamaNative.new(RubyLLM.config).list_models
    ids = models.map(&:id)

    expect(ids).to include('gemma4:12b-mlx')
    expect(ids).to include('nomic-embed-text:latest')

    gemma = models.find { |model| model.id == 'gemma4:12b-mlx' }
    expect(gemma.metadata[:context_length]).to eq(262_144)
    expect(gemma.capabilities).to include('function_calling', 'vision', 'reasoning')

    nomic = models.find { |model| model.id == 'nomic-embed-text:latest' }
    expect(nomic.capabilities).to eq([])
    expect(nomic.modalities.output).to eq(%w[embeddings])
  end
end
