# frozen_string_literal: true

module GraphQL
  module Toolbelt
    class Configuration
      DEFAULT_MAX_RESULT_BYTES = 100_000

      attr_accessor :schema,
                    :tools_path,
                    :allow_mutations,
                    :allowed_mutations,
                    :max_depth,
                    :max_complexity,
                    :max_result_bytes,
                    :server_name,
                    :server_version,
                    :context_builder,
                    :mcp_context_adapter,
                    :authorize,
                    :around_execute,
                    :authenticate

      def initialize
        @schema = nil
        @tools_path = nil
        @allow_mutations = false
        @allowed_mutations = []
        @max_depth = nil
        @max_complexity = nil
        @max_result_bytes = DEFAULT_MAX_RESULT_BYTES
        @server_name = "graphql_toolbelt"
        @server_version = GraphQL::Toolbelt::VERSION
        @context_builder = nil
        @mcp_context_adapter = nil
        @authorize = nil
        @around_execute = nil
        @authenticate = nil
      end

      def resolved_schema
        case @schema
        when String, Symbol
          Object.const_get(@schema.to_s)
        when Proc
          @schema.call
        else
          @schema
        end
      end

      def mutation_allowed?(operation_name)
        return true if allow_mutations

        allowed_mutations.map(&:to_s).include?(operation_name.to_s)
      end
    end
  end
end
