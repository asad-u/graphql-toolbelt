# frozen_string_literal: true

require "fileutils"
require_relative "definitions"

module GraphQL
  module Toolbelt
    module DevMCP
      class Tools
        DEFAULT_SEARCH_LIMIT = 25

        def initialize(schema:, tools_path: nil, allow_mutations: false, allowed_mutations: [])
          @schema = resolve_schema(schema)
          raise ConfigurationError, "A GraphQL::Schema class must be provided" unless @schema

          @tools_path = tools_path&.to_s
          @allow_mutations = allow_mutations
          @allowed_mutations = allowed_mutations
        end

        def definitions
          Definitions.all(default_limit: DEFAULT_SEARCH_LIMIT)
        end

        def call(name, arguments = {})
          args = (arguments || {}).transform_keys(&:to_s)
          case name.to_s
          when "search_schema_fields" then search_schema_fields(args)
          when "inspect_schema_type" then inspect_schema_type(args)
          when "scaffold_tool" then scaffold_tool(args)
          when "validate_and_audit_tools" then validate_and_audit_tools
          else
            raise UnknownToolError, "Unknown dev MCP tool '#{name}'"
          end
        end

        private

        def search_schema_fields(args)
          op_type = (args["operation_type"] || "query").to_s.downcase
          root = op_type == "mutation" ? @schema.mutation : @schema.query
          return { "operation_type" => op_type, "fields" => [] } unless root

          matches = matching_fields(root, args["query"].to_s.strip.downcase)
          limit = (args["limit"] || DEFAULT_SEARCH_LIMIT).to_i.clamp(1, 100)

          {
            "operation_type" => op_type,
            "total_matches" => matches.size,
            "fields" => matches.first(limit).map { |field| summarize_field(field) }
          }
        end

        def matching_fields(root, needle)
          root.fields.values.reject(&:deprecation_reason).select do |field|
            needle.empty? ||
              field.graphql_name.downcase.include?(needle) ||
              field.description.to_s.downcase.include?(needle)
          end
        end

        def inspect_schema_type(args)
          type_name = args["name"].to_s.strip
          raise ArgumentError, "Argument 'name' is required" if type_name.empty?

          gql_type = @schema.get_type(type_name)
          raise UnknownToolError, "GraphQL type '#{type_name}' not found in #{@schema}" unless gql_type

          serialize_type(gql_type)
        end

        def scaffold_tool(args)
          field_name = args["field_name"].to_s.strip
          raise ArgumentError, "Argument 'field_name' is required" if field_name.empty?

          op_type = (args["operation_type"] || "query").to_s.downcase
          depth = (args["depth"] || 1).to_i.clamp(1, 4)
          content = OperationGenerator.new(@schema).generate(
            field_name,
            operation_type: op_type,
            operation_name: args["operation_name"],
            tool_name: args["tool_name"],
            depth: depth
          )

          written_path = write_scaffolded_file(field_name, args["tool_name"], content) if args["write"] == true
          { "field_name" => field_name, "operation_type" => op_type, "written_path" => written_path,
            "content" => content }
        end

        def validate_and_audit_tools
          raise ConfigurationError, "tools_path must be configured to validate and audit tools" unless @tools_path

          toolset = Toolset.new(
            schema: @schema,
            tools_path: @tools_path,
            allow_mutations: @allow_mutations,
            allowed_mutations: @allowed_mutations,
            validate: false
          )
          errors = toolset.validation_errors
          audit = errors.empty? ? toolset.audit.to_h : nil

          {
            "tools_path" => @tools_path,
            "valid" => errors.empty?,
            "validation_errors" => errors.map { |err| err.transform_keys(&:to_s) },
            "audit" => audit
          }
        end

        def write_scaffolded_file(field_name, custom_tool_name, content)
          raise ConfigurationError, "tools_path must be configured to write scaffolded files" unless @tools_path

          raw_name = (custom_tool_name || field_name).to_s
          safe_stem = underscore(raw_name).gsub(/[^a-z0-9_]/, "")
          raise ArgumentError, "Invalid tool file name '#{raw_name}'" if safe_stem.empty?

          FileUtils.mkdir_p(@tools_path)
          path = File.expand_path("#{safe_stem}.graphql", @tools_path)
          root = File.expand_path(@tools_path)
          raise ArgumentError, "Refusing to write outside tools_path" unless path.start_with?("#{root}/")

          File.write(path, content)
          path
        end

        def summarize_field(field)
          args = field.arguments.values.reject(&:deprecation_reason)
                      .map { |arg| "#{arg.graphql_name}: #{arg.type.to_type_signature}" }
          sig = args.empty? ? field.graphql_name : "#{field.graphql_name}(#{args.join(', ')})"
          { "name" => field.graphql_name, "signature" => "#{sig}: #{field.type.to_type_signature}",
            "description" => field.description }.compact
        end

        def serialize_type(gql_type)
          base = { "name" => gql_type.graphql_name, "kind" => gql_type.kind.name,
                   "description" => gql_type.description }.compact
          base.merge(type_details(gql_type))
        end

        def type_details(gql_type)
          if gql_type.kind.object? || gql_type.kind.interface?
            { "fields" => gql_type.fields.values.reject(&:deprecation_reason).map { |f| summarize_field(f) } }
          elsif gql_type.kind.input_object?
            { "arguments" => serialize_input_arguments(gql_type) }
          elsif gql_type.kind.enum?
            { "values" => gql_type.values.keys }
          elsif gql_type.kind.union?
            { "possible_types" => @schema.possible_types(gql_type).map(&:graphql_name) }
          else
            {}
          end
        end

        def serialize_input_arguments(gql_type)
          gql_type.arguments.values.map do |arg|
            { "name" => arg.graphql_name, "type" => arg.type.to_type_signature,
              "description" => arg.description }.compact
          end
        end

        def resolve_schema(schema)
          case schema
          when String, Symbol then Object.const_get(schema.to_s)
          when Proc then schema.call
          else schema
          end
        end

        def underscore(str)
          str.gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2')
             .gsub(/([a-z\d])([A-Z])/, '\1_\2')
             .tr("-", "_")
             .downcase
        end
      end
    end
  end
end
