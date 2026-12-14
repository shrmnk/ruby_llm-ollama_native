# frozen_string_literal: true

require 'time'

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Model catalog and embedding seams. Owned by Slice 4. See CONTRACT.md sections 2 and 3.
        # rubocop:disable Metrics/ModuleLength -- CONTRACT.md section 1 assigns every models/embedding seam to this one module
        module Models
          SHOW_URL = 'api/show'
          EMBEDDING_MEDIA_FIELDS = %i[image audio].freeze

          CAPABILITY_MAP = {
            'tools' => 'function_calling',
            'vision' => 'vision',
            'thinking' => 'reasoning'
          }.freeze

          def models_url
            'api/tags'
          end

          def list_models
            response = @connection.get(models_url)
            parse_list_models_response(response, @provider.slug, details: fetch_shows(response))
          end

          def parse_list_models_response(response, slug, details: {})
            Array(parsed_body(response)['models']).map do |entry|
              build_model(entry, slug, details)
            end
          end

          def show_model(id)
            Array(fetch_show(id)['capabilities'])
          end

          def fetch_show(id)
            body = @connection.post(SHOW_URL, { model: id }).body
            body.is_a?(Hash) ? body : {}
          rescue Error, Faraday::Error => e
            RubyLLM.logger.debug("OllamaNative did not report details for #{id} (#{e.message}).")
            {}
          end

          def model_capabilities
            %w[streaming structured_output]
          end

          # rubocop:disable-next Lint/UnusedMethodArgument -- frozen signature; the native embed URL does not vary by model
          def embedding_url(model:)
            'api/embed'
          end

          # rubocop:disable-next Metrics/ParameterLists -- frozen dialect signature, CONTRACT.md section 2.6
          def render_embedding_payload(text, model:, dimensions:, task_type: nil, title: nil, with: [],
                                       provider_options: {})
            # NOTE: probe, 15 Dec 2026: POST /api/embed on Ollama 0.40.21
            # with nomic-embed-text honoured `dimensions` (512 requested
            # returned 512-float vectors; 256 returned 256-float vectors),
            # contradicting the frozen model-fixed assumption in
            # CONTRACT.md section 3.10. The ArgumentError below is retained
            # per the frozen contract pending a coordinator amendment;
            # do not pass `dimensions` through without one.
            raise ArgumentError, 'dimensions is not supported by ollama_native embeddings (model-fixed)' if dimensions
            raise ArgumentError, 'task_type is not supported by ollama_native embeddings' if task_type
            raise ArgumentError, 'title is not supported by ollama_native embeddings' if title

            input = with.any? ? media_embedding_input(text, with) : text
            { model: model, input: input }.merge(provider_options)
          end

          def parse_embedding_response(response, model:, text:)
            data = parsed_body(response)
            embeddings = data['embeddings']
            raise Error, 'The provider returned no embeddings' unless embeddings.is_a?(Array)

            single = embeddings.length == 1 && !text.is_a?(Array)
            vectors = single ? embeddings.first : embeddings
            Embedding.new(vectors:, model:, input_tokens: data['prompt_eval_count'])
          end

          def embedding_media?
            true
          end

          def media_embedding_input(text, attachments)
            raise ArgumentError, 'embed one text at a time when embedding attachments' if text.is_a?(Array)

            input = text.to_s.empty? ? {} : { text: text }
            attachments.each do |attachment|
              unless EMBEDDING_MEDIA_FIELDS.include?(attachment.type)
                raise UnsupportedAttachmentError,
                      attachment.mime_type
              end
              raise ArgumentError, "Ollama embeds one #{attachment.type} per input" if input.key?(attachment.type)

              input[attachment.type] = attachment.encoded
            end
            input
          end

          private

          def build_capabilities(reported)
            return [] if reported.include?('embedding')
            return %w[judgment] if reported.include?('decision')

            derived = CAPABILITY_MAP.filter_map { |native, capability| capability if reported.include?(native) }
            model_capabilities + derived
          end

          def build_modalities(reported)
            return { input: %w[text], output: %w[embeddings] } if reported.include?('embedding')
            return { input: %w[text], output: %w[judgment] } if reported.include?('decision')

            input = %w[text]
            input << 'image' if reported.include?('vision')
            { input: input, output: %w[text] }
          end

          def build_model(entry, slug, details)
            show = show_body(details[entry['name']])
            reported = reported_capabilities(entry, show)
            Model.new(
              id: entry['name'],
              name: entry['name'],
              provider: slug,
              family: 'ollama',
              created_at: created_at_for(entry['modified_at']),
              modalities: build_modalities(reported),
              capabilities: build_capabilities(reported),
              pricing: {},
              metadata: model_metadata(entry, show)
            )
          end

          # One /api/show fetch per listed model. A failed fetch yields {},
          # never failing the whole listing (CONTRACT.md section 3.9).
          def fetch_shows(response)
            Array(parsed_body(response)['models']).to_h do |entry|
              [entry['name'], fetch_show(entry['name'])]
            end
          end

          # `details` carries one /api/show body per model id when the
          # list_models override supplies it. It also accepts the
          # capabilities-Array form the Ollama precedent used, so the base
          # two-argument call site and direct callers keep working.
          def show_body(detail)
            return detail if detail.is_a?(Hash)
            return { 'capabilities' => detail } if detail.is_a?(Array)

            {}
          end

          # /api/show capabilities win; a failed show ({}) falls back to
          # the tags entry's own capabilities so one failed POST does not
          # strip the catalog entry.
          def reported_capabilities(entry, show)
            capabilities = Array(show['capabilities'])
            capabilities = Array(entry['capabilities']) if capabilities.empty?
            capabilities
          end

          def model_metadata(entry, show)
            {
              size: entry['size'],
              digest: entry['digest'],
              details: entry['details'],
              thinking: show['thinking'],
              context_length: context_length_from(show['model_info'])
            }
          end

          # /api/show reports context length under a dotted key
          # (e.g. "gemma4_unified.context_length", "nomic-bert.context_length").
          # Accept a plain "context_length" key too.
          def context_length_from(model_info)
            return nil unless model_info.is_a?(Hash)

            value = model_info['context_length']
            value ||= model_info.each_pair.find { |key, _| key.to_s.end_with?('.context_length') }&.last
            value&.to_i
          end

          def created_at_for(modified_at)
            return nil if modified_at.nil? || modified_at.to_s.empty?

            Time.parse(modified_at.to_s)
          rescue ArgumentError
            nil
          end

          def parsed_body(response)
            body = response.respond_to?(:body) ? response.body : response
            body.is_a?(Hash) ? body : {}
          end
        end
      end
    end
  end
end

# rubocop:enable Metrics/ModuleLength
