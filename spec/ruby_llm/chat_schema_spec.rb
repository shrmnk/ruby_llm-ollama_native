# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RubyLLM::Chat, :live do
  include_context 'with configured RubyLLM'

  let(:person_schema) do
    {
      type: 'object',
      properties: {
        name: { type: 'string' },
        age: { type: 'integer' }
      },
      required: %w[name age],
      additionalProperties: false
    }
  end

  each_model(STRUCTURED_OUTPUT_MODELS) do |provider, model|
    it "#{provider}/#{model} returns structured output" do
      response = RubyLLM.chat(model: model, provider: provider, assume_model_exists: true)
                        .with_schema(person_schema)
                        .ask('Generate a person named John who is 30 years old')

      expect(response.content).to be_a(String)
      expect(response.parsed).to include('name' => 'John', 'age' => 30)

      # The bare native format field (CONTRACT.md section 3.6) returns
      # JSON with exactly the schema's keys. Strictness is unproven
      # (CONTRACT.md section 6.5): this asserts one conforming sample
      # only, never that non-conforming output would be rejected.
      expect(response.parsed.keys).to contain_exactly('name', 'age')
      expect(response.parsed['age']).to be_a(Integer)
    end
  end
end
