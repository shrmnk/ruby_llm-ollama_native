# frozen_string_literal: true

module RubyLLM
  module Providers
    class OllamaNative < Provider
      class Native < RubyLLM::Protocol
        # Streaming and thinking seams. Owned by Slice 2. See CONTRACT.md sections 2 and 3.
        module Streaming
          def stream_url
            raise NotImplementedError, "#{self.class} must implement #stream_url"
          end

          def build_chunk(data)
            raise NotImplementedError, "#{self.class} must implement #build_chunk"
          end

          # rubocop:disable-next Naming/BlockForwarding -- frozen signature keeps the named handler, CONTRACT.md section 2.4
          def stream_events(url, payload, additional_headers = {}, &handler)
            raise NotImplementedError, "#{self.class} must implement #stream_events"
          end

          def render_think(thinking, model:)
            raise NotImplementedError, "#{self.class} must implement #render_think"
          end
        end
      end
    end
  end
end
