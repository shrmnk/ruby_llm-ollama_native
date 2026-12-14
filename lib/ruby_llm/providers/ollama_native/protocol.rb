# frozen_string_literal: true

require_relative 'chat'
require_relative 'streaming'
require_relative 'tools'
require_relative 'models'
require_relative 'media'
require_relative 'tokenization'

module RubyLLM
  module Providers
    class OllamaNative < Provider
      # The native Ollama wire format. Subclasses RubyLLM::Protocol directly;
      # it never inherits Protocols::ChatCompletions or any /v1 dialect.
      # Seams live in the slice modules included here; this file owns only
      # the assembly and the cross-slice rejected_options list. See CONTRACT.md.
      class Native < RubyLLM::Protocol
        include Chat
        include Streaming
        include Tools
        include Models
        include Media
        include Tokenization

        def rejected_options(operation)
          case operation
          when :embed
            %i[task_type title]
          else
            super
          end
        end
      end
    end
  end
end
