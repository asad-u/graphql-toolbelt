# frozen_string_literal: true

require "graphql"

module GraphQL
  module Toolbelt
    class Validator
      SUPPORTED_OPERATIONS = %w[query mutation].freeze

      def initialize(schema:, allow_mutations: false, allowed_mutations: [])
        @schema = schema
        @allow_mutations = allow_mutations
        @allowed_mutations = allowed_mutations.map(&:to_s)
      end

      def validate_all(operations)
        seen_names = {}
        operations.flat_map { |operation| validate_operation(operation, seen_names) }
      end

      def validate_all!(operations)
        errors = validate_all(operations)
        return true if errors.empty?

        summary = errors.map { |err| format_error(err) }.join("\n")
        raise ValidationError.new("Invalid GraphQL toolbelt operations:\n#{summary}", errors: errors)
      end

      private

      def validate_operation(operation, seen_names)
        structural = check_structure(operation)
        return structural unless structural.empty?

        errors = []
        errors.concat(check_mutation_policy(operation))
        errors.concat(check_duplicate_name(operation, seen_names))
        errors.concat(run_graphql_static_validation(operation))
        errors
      end

      def check_structure(operation)
        if operation.operation_name.nil? || operation.operation_name.empty?
          return [build_error(operation, "Operation must have a name (anonymous operations are not supported)")]
        end

        unless SUPPORTED_OPERATIONS.include?(operation.operation_type)
          msg = "Unsupported operation type '#{operation.operation_type}' (only query and mutation are supported)"
          return [build_error(operation, msg)]
        end

        []
      end

      def check_mutation_policy(operation)
        return [] unless operation.operation_type == "mutation" && !mutation_allowed?(operation)

        msg = "Mutation '#{operation.operation_name}' is not allowed " \
              "(enable allow_mutations or add it to allowed_mutations)"
        [build_error(operation, msg)]
      end

      def check_duplicate_name(operation, seen_names)
        if seen_names.key?(operation.tool_name)
          msg = "Duplicate tool name '#{operation.tool_name}' (already defined by #{seen_names[operation.tool_name]})"
          return [build_error(operation, msg)]
        end

        seen_names[operation.tool_name] = operation.source_path || operation.operation_name
        []
      end

      def run_graphql_static_validation(operation)
        query = GraphQL::Query.new(@schema, document: operation.document, operation_name: operation.operation_name)
        validator = GraphQL::StaticValidation::Validator.new(schema: @schema)
        result = validator.validate(query)

        result[:errors].map { |err| build_error(operation, err.message) }
      end

      def mutation_allowed?(operation)
        return true if @allow_mutations

        @allowed_mutations.include?(operation.operation_name) || @allowed_mutations.include?(operation.tool_name)
      end

      def build_error(operation, message)
        {
          tool: operation.tool_name.empty? ? "(anonymous)" : operation.tool_name,
          operation_name: operation.operation_name,
          source_path: operation.source_path,
          message: message
        }
      end

      def format_error(err)
        location = err[:source_path] ? " (#{err[:source_path]})" : ""
        "  - #{err[:tool]}#{location}: #{err[:message]}"
      end
    end
  end
end
