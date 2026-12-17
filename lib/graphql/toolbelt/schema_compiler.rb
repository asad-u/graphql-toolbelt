# frozen_string_literal: true

require "graphql"

module GraphQL
  module Toolbelt
    class SchemaCompiler
      STANDARD_SCALARS = %w[String ID Int Float Boolean].freeze

      BUILTIN_SCALARS = {
        "String" => { "type" => "string" },
        "ID" => { "type" => "string" },
        "Int" => { "type" => "integer" },
        "Float" => { "type" => "number" },
        "Boolean" => { "type" => "boolean" },
        "ISO8601DateTime" => { "type" => "string", "format" => "date-time" },
        "ISO8601Date" => { "type" => "string", "format" => "date" },
        "BigInt" => { "type" => "integer" }
      }.freeze

      def initialize(schema)
        @schema = schema
      end

      def compile(operation_node, param_descriptions: {})
        properties = {}
        required = []

        operation_node.variables.each do |var_def|
          var_name = var_def.name
          non_null = var_def.type.is_a?(GraphQL::Language::Nodes::NonNullType)
          prop_schema = compile_ast_type(var_def.type, Set.new)

          prop_schema["default"] = extract_ast_value(var_def.default_value) unless var_def.default_value.nil?
          add_description(prop_schema, param_descriptions[var_name]) if param_descriptions[var_name]

          properties[var_name] = prop_schema
          required << var_name if non_null && var_def.default_value.nil?
        end

        schema = {
          "type" => "object",
          "properties" => properties,
          "additionalProperties" => false
        }
        schema["required"] = required unless required.empty?
        schema
      end

      private

      def compile_ast_type(ast_node, visited)
        case ast_node
        when GraphQL::Language::Nodes::NonNullType
          compile_ast_type(ast_node.of_type, visited)
        when GraphQL::Language::Nodes::ListType
          {
            "type" => "array",
            "items" => compile_ast_type(ast_node.of_type, visited)
          }
        when GraphQL::Language::Nodes::TypeName
          gql_type = @schema.get_type(ast_node.name)
          raise ValidationError, "Unknown GraphQL type '#{ast_node.name}'" unless gql_type

          compile_schema_type(gql_type, visited)
        else
          raise ValidationError, "Unsupported GraphQL AST type node: #{ast_node.class}"
        end
      end

      def compile_schema_type(gql_type, visited)
        if gql_type.kind.non_null?
          compile_schema_type(gql_type.of_type, visited)
        elsif gql_type.kind.list?
          {
            "type" => "array",
            "items" => compile_schema_type(gql_type.of_type, visited)
          }
        elsif gql_type.kind.enum?
          compile_enum(gql_type)
        elsif gql_type.kind.input_object?
          compile_input_object(gql_type, visited)
        elsif gql_type.kind.scalar?
          compile_scalar(gql_type)
        else
          raise ValidationError, "Unsupported GraphQL input type: #{gql_type.graphql_name} (#{gql_type.kind.name})"
        end
      end

      def compile_scalar(gql_type)
        name = gql_type.graphql_name
        schema = if name == "JSON"
                   {}
                 elsif BUILTIN_SCALARS.key?(name)
                   BUILTIN_SCALARS[name].dup
                 else
                   { "type" => "string" }
                 end

        add_description(schema, gql_type.description) unless STANDARD_SCALARS.include?(name)
        schema
      end

      def compile_enum(gql_type)
        schema = {
          "type" => "string",
          "enum" => gql_type.values.keys
        }
        add_description(schema, gql_type.description)
        schema
      end

      def compile_input_object(gql_type, visited)
        type_name = gql_type.graphql_name
        if visited.include?(type_name)
          schema = { "type" => "object" }
          add_description(schema, gql_type.description || "Recursive #{type_name} input object")
          return schema
        end

        next_visited = visited + [type_name]
        properties = {}
        required = []

        gql_type.arguments.each do |arg_name, arg_def|
          prop = compile_schema_type(arg_def.type, next_visited)
          add_description(prop, arg_def.description) if arg_def.description
          prop["default"] = arg_def.default_value if arg_def.default_value?

          properties[arg_name] = prop
          required << arg_name if arg_def.type.kind.non_null? && !arg_def.default_value?
        end

        schema = {
          "type" => "object",
          "properties" => properties,
          "additionalProperties" => false
        }
        schema["required"] = required unless required.empty?
        add_description(schema, gql_type.description)
        schema
      end

      def extract_ast_value(value)
        case value
        when GraphQL::Language::Nodes::Enum
          value.name
        when GraphQL::Language::Nodes::NullValue
          nil
        when GraphQL::Language::Nodes::InputObject
          value.arguments.to_h { |arg| [arg.name, extract_ast_value(arg.value)] }
        when Array
          value.map { |item| extract_ast_value(item) }
        else
          value
        end
      end

      def add_description(schema, description)
        return if description.nil? || description.strip.empty?

        schema["description"] = description.strip
      end
    end
  end
end
