# frozen_string_literal: true

module GraphQL
  module Toolbelt
    class Error < StandardError; end

    class ConfigurationError < Error; end

    class LoadError < Error; end

    class ValidationError < Error
      attr_reader :errors

      def initialize(message, errors: [])
        @errors = errors
        super(message)
      end
    end

    class UnknownToolError < Error; end

    class MutationNotAllowedError < Error; end

    class AdapterNotAvailableError < Error; end
  end
end
