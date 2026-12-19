# frozen_string_literal: true

module GraphQL
  module Toolbelt
    module DevMCP
      module Definitions
        module_function

        def all(default_limit: 25)
          [
            search_schema_fields(default_limit),
            inspect_schema_type,
            scaffold_tool,
            validate_and_audit_tools
          ]
        end

        def search_schema_fields(default_limit)
          {
            "name" => "search_schema_fields",
            "description" => "Search GraphQL QueryType or MutationType fields by name or description.",
            "inputSchema" => {
              "type" => "object",
              "properties" => {
                "query" => { "type" => "string", "description" => "Substring filter (empty returns all up to limit)." },
                "operation_type" => { "type" => "string", "enum" => %w[query mutation], "default" => "query" },
                "limit" => { "type" => "integer", "default" => default_limit }
              }
            }
          }
        end

        def inspect_schema_type
          {
            "name" => "inspect_schema_type",
            "description" => "Inspect a GraphQL Object, InputObject, Enum, Union, Interface, or Scalar type.",
            "inputSchema" => {
              "type" => "object",
              "properties" => {
                "name" => { "type" => "string", "description" => "Exact GraphQL type name (e.g. OrderFilter)." }
              },
              "required" => ["name"]
            }
          }
        end

        def scaffold_tool
          {
            "name" => "scaffold_tool",
            "description" => "Generate a curated .graphql tool file from a root GraphQL query or mutation field.",
            "inputSchema" => {
              "type" => "object",
              "properties" => {
                "field_name" => { "type" => "string", "description" => "Root field name (camelCase or snake_case)." },
                "operation_type" => { "type" => "string", "enum" => %w[query mutation], "default" => "query" },
                "depth" => { "type" => "integer", "default" => 1, "description" => "Nested object depth (1..4)." },
                "tool_name" => { "type" => "string", "description" => "Optional # @name override." },
                "operation_name" => { "type" => "string", "description" => "Optional PascalCase operation name." },
                "write" => { "type" => "boolean", "default" => false, "description" => "Write file to tools_path." }
              },
              "required" => ["field_name"]
            }
          }
        end

        def validate_and_audit_tools
          {
            "name" => "validate_and_audit_tools",
            "description" => "Validate all .graphql tools against the schema and run token/PII/pagination audit.",
            "inputSchema" => { "type" => "object", "properties" => {} }
          }
        end
      end
    end
  end
end
