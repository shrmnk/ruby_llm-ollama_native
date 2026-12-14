# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Model catalog and embedding seams. Owned by Slice 4. See CONTRACT.md sections 2 and 3.
        module Models
          CAPABILITY_MAP = {
            'tools' => 'function_calling',
            'vision' => 'vision',
            'thinking' => 'reasoning'
          }.freeze

          def models_url
            raise NotImplementedError, "#{self.class} must implement #models_url"
          end

          def parse_list_models_response(response, slug, details: {})
            raise NotImplementedError, "#{self.class} must implement #parse_list_models_response"
          end

          def show_model(id)
            raise NotImplementedError, "#{self.class} must implement #show_model"
          end

          def model_capabilities
            %w[streaming structured_output]
          end

          def embedding_url(model:)
            raise NotImplementedError, "#{self.class} must implement #embedding_url"
          end

          # rubocop:disable-next Metrics/ParameterLists -- frozen dialect signature, CONTRACT.md section 2.6
          def render_embedding_payload(text, model:, dimensions:, task_type: nil, title: nil, with: [],
                                       provider_options: {})
            raise NotImplementedError, "#{self.class} must implement #render_embedding_payload"
          end

          def parse_embedding_response(response, model:, text:)
            raise NotImplementedError, "#{self.class} must implement #parse_embedding_response"
          end

          def embedding_media?
            true
          end

          def media_embedding_input(text, attachments)
            raise NotImplementedError, "#{self.class} must implement #media_embedding_input"
          end
        end
      end
    end
  end
end
