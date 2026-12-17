# frozen_string_literal: true

require "json"

module GraphQL
  module Toolbelt
    class Executor
      def initialize(
        schema:,
        allow_mutations: false,
        allowed_mutations: [],
        max_depth: nil,
        max_complexity: nil,
        max_result_bytes: Configuration::DEFAULT_MAX_RESULT_BYTES,
        authorize: nil,
        around_execute: nil
      )
        @schema = schema
        @allow_mutations = allow_mutations
        @allowed_mutations = allowed_mutations.map(&:to_s)
        @max_depth = max_depth
        @max_complexity = max_complexity
        @max_result_bytes = max_result_bytes
        @authorize = authorize
        @around_execute = around_execute
      end

      def execute(tool_definition, variables: {}, context: {})
        enforce_mutation_policy!(tool_definition)

        normalized_vars = normalize_variables(variables)
        normalized_ctx = context || {}
        return unauthorized_result(tool_definition) if @authorize && !@authorize.call(tool_definition, normalized_ctx)

        runner = -> { perform_execution(tool_definition, normalized_vars, normalized_ctx) }

        if @around_execute
          @around_execute.call(tool_definition, normalized_vars, normalized_ctx, &runner)
        else
          runner.call
        end
      end

      private

      def unauthorized_result(tool_definition)
        Result.new(
          tool_name: tool_definition.name,
          errors: [{ "message" => "Unauthorized", "extensions" => { "code" => "UNAUTHORIZED" } }]
        )
      end

      def perform_execution(tool_definition, normalized_vars, normalized_ctx)
        exec_kwargs = {
          document: tool_definition.document,
          operation_name: tool_definition.operation_name,
          variables: normalized_vars,
          context: normalized_ctx
        }
        exec_kwargs[:max_depth] = @max_depth if @max_depth
        exec_kwargs[:max_complexity] = @max_complexity if @max_complexity

        raw_result = @schema.execute(**exec_kwargs)
        build_result(tool_definition, raw_result.to_h)
      rescue GraphQL::ExecutionError => e
        Result.new(
          tool_name: tool_definition.name,
          errors: [{ "message" => e.message }]
        )
      end

      def enforce_mutation_policy!(tool_definition)
        return unless tool_definition.mutation?
        return if @allow_mutations
        return if @allowed_mutations.include?(tool_definition.operation_name) ||
                  @allowed_mutations.include?(tool_definition.name)

        raise MutationNotAllowedError,
              "Mutation tool '#{tool_definition.name}' is disabled. Enable allow_mutations or allowlist it."
      end

      def build_result(tool_definition, raw_hash)
        data = raw_hash["data"]
        errors = normalize_errors(raw_hash["errors"])
        truncated = exceeds_byte_limit?(data)

        Result.new(
          tool_name: tool_definition.name,
          data: data,
          errors: errors,
          truncated: truncated,
          available_variables: (tool_definition.input_schema["properties"] || {}).keys
        )
      end

      def normalize_errors(raw_errors)
        return [] if raw_errors.nil? || raw_errors.empty?

        raw_errors.map do |err|
          normalized = { "message" => err["message"].to_s }
          normalized["path"] = err["path"] if err["path"]
          normalized["extensions"] = err["extensions"] if err["extensions"]
          normalized
        end
      end

      def normalize_variables(value)
        case value
        when Hash
          value.each_with_object({}) do |(k, v), acc|
            acc[k.to_s] = normalize_variables(v)
          end
        when Array
          value.map { |item| normalize_variables(item) }
        else
          value
        end
      end

      def exceeds_byte_limit?(data)
        return false if @max_result_bytes.nil? || data.nil?

        JSON.generate(data).bytesize > @max_result_bytes
      end
    end
  end
end
