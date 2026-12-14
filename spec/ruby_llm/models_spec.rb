# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Models do
  include_context 'with configured RubyLLM'

  it 'allows provider model ids that are missing from the registry' do
    expect(RubyLLM::Providers::OllamaNative.assume_models_exist?).to be(true)
  end
end
