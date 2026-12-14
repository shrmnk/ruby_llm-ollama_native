# frozen_string_literal: true

require 'json'

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Per-stream NDJSON state: the partial line held across Faraday
        # on_data reads, and the body of a failed HTTP response.
        class NDJSONState
          attr_accessor :buffer, :error_buffer

          def initialize
            @buffer = +''
            @error_buffer = +''
          end

          def reset
            @buffer = +''
            @error_buffer = +''
          end
        end

        # The body/status pair for a mid-stream NDJSON error line, in the
        # shape Transport::ErrorMiddleware.parse_error reads.
        class StreamErrorResponse
          attr_reader :body, :status

          def initialize(body, status)
            @body = body
            @status = status
          end
        end

        # Streaming and thinking seams. Owned by Slice 2.
        # See CONTRACT.md sections 2.4, 3.2, 3.4, and 3.5.
        # rubocop:disable-next Metrics/ModuleLength -- Slice 2 owns this single file per CONTRACT.md section 1
        module Streaming
          def stream_url
            completion_url
          end

          def build_chunk(data)
            message = data['message'] || {}

            Chunk.new(
              role: :assistant,
              model: data['model'],
              content: message['content'],
              thinking: Thinking.build(text: message['thinking']),
              tool_calls: stream_tool_calls(message),
              finish_reason: normalize_finish_reason(data['done_reason']),
              **parse_completion_usage(data)
            )
          end

          def stream_events(url, payload, additional_headers = {}, &)
            progress = {}
            state = NDJSONState.new

            response = post_stream(
              url, payload,
              on_data: build_ndjson_on_data(state, progress, &),
              progress:,
              on_reset: state.method(:reset),
              on_failure: ->(env) { raise_ndjson_failure(state, env) }
            ) do |request|
              request.headers = additional_headers.merge(request.headers) unless additional_headers.empty?
            end

            flush_ndjson_buffer(state, progress, &)
            response
          end

          def render_think(thinking, model:)
            # model: is accepted so a later implementation can consult
            # per-model /api/show thinking values without changing this
            # signature (CONTRACT.md section 2.4). The first
            # implementation maps the effort alone, so it is unused here;
            # the unit specs assert the mapping ignores the model.
            _model = model
            return nil if thinking.nil?
            raise ArgumentError, 'Ollama has no thinking budget; use effort:' if thinking.budget
            return false if thinking.disabled?
            return thinking.effort.to_s if thinking.effort

            true
          end

          private

          def stream_tool_calls(message)
            tool_calls = message['tool_calls']
            return nil unless tool_calls&.any?

            parse_tool_calls(tool_calls, parse_arguments: true, stream_keys: false)
          end

          def build_ndjson_on_data(state, progress, &)
            RubyLLM::Protocol::Streaming::FaradayHandlers.build(
              faraday_v1: faraday_1?,
              on_chunk: ->(chunk, _env) { process_ndjson_chunk(chunk, state, progress, &) },
              on_failed_response: ->(chunk, env) { handle_ndjson_failed_response(chunk, env, state) }
            )
          end

          def process_ndjson_chunk(chunk, state, progress, &)
            log_stream_debug { "Received chunk: #{chunk}" }
            state.buffer << chunk.to_s
            feed_ndjson_lines(state, progress, &)
          end

          def feed_ndjson_lines(state, progress, &)
            while (newline = state.buffer.index("\n"))
              line = state.buffer.slice!(0..newline)
              deliver_ndjson_line(line, progress, &)
            end
          end

          def deliver_ndjson_line(line, progress, &)
            text = line.strip
            return if text.empty?

            parsed = parse_ndjson_line(text)
            return if parsed.nil?

            raise_ndjson_stream_error(parsed) if stream_error_line?(parsed)

            progress[:started] = true
            yield_to_handler(parsed, progress, &)
          end

          def yield_to_handler(parsed, progress, &)
            yield parsed
          rescue StandardError => e
            progress[:callback_error] = e
            raise
          end

          # A complete NDJSON line that is not a JSON object is not an
          # event: log it and skip it, mirroring the base SSE path, which
          # skips non-Hash events. An unparseable complete line is a
          # protocol failure and raises instead of silently dropping data.
          def parse_ndjson_line(text)
            parsed = JSON.parse(text)
            return parsed if parsed.is_a?(Hash)

            log_body_debug { "Ignoring non-object NDJSON line: #{text}" }
            nil
          rescue JSON::ParserError => e
            log_body_debug { "Failed to parse NDJSON line: #{e.message}" }
            raise Error, 'Ollama returned an unparseable NDJSON line'
          end

          def stream_error_line?(parsed)
            parsed.key?('error') && !parsed['error'].nil?
          end

          def raise_ndjson_stream_error(parsed)
            Transport::ErrorMiddleware.parse_error(
              provider: self,
              response: StreamErrorResponse.new(parsed, 500)
            )
          end

          # The final line may arrive without a trailing newline; parse it
          # once the stream ends instead of dropping it.
          def flush_ndjson_buffer(state, progress, &)
            return if state.buffer.strip.empty?

            line = state.buffer.dup
            state.buffer.clear
            deliver_ndjson_line(line, progress, &)
          end

          def handle_ndjson_failed_response(chunk, env, state)
            state.error_buffer << chunk.to_s
            parsed = JSON.parse(state.error_buffer)
            Transport::ErrorMiddleware.parse_error(provider: self, response: failed_stream_response(parsed, env))
          rescue JSON::ParserError
            log_stream_debug { "Accumulating stream error chunk: #{chunk}" }
          end

          def failed_stream_response(parsed, env)
            return env.merge(body: parsed) if env.respond_to?(:merge)

            StreamErrorResponse.new(parsed, failed_status(env))
          end

          def failed_status(env)
            status = env&.status
            status && status >= 400 ? status : 500
          end

          # Runs when the response completes, after the on_data path has
          # had every failed-status chunk: a complete error body that the
          # chunk path never raised (because no single chunk parsed) still
          # surfaces here instead of reaching the accumulator.
          def raise_ndjson_failure(state, env)
            return if state.error_buffer.strip.empty?

            parsed = JSON.parse(state.error_buffer)
            return unless stream_error_line?(parsed)

            Transport::ErrorMiddleware.parse_error(provider: self, response: failed_stream_response(parsed, env))
          rescue JSON::ParserError
            log_stream_debug { 'Stream ended with an unparseable error body' }
          end
        end
      end
    end
  end
end
