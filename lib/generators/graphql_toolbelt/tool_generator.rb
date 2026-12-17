# frozen_string_literal: true

require "rails/generators"

module GraphqlToolbelt
  module Generators
    class ToolGenerator < ::Rails::Generators::NamedBase
      desc "Scaffolds a curated .graphql AI tool file by introspecting your configured GraphQL schema."

      class_option :type,
                   type: :string,
                   default: "query",
                   desc: "GraphQL root operation type: query or mutation"

      class_option :depth,
                   type: :numeric,
                   default: 1,
                   desc: "Nested object selection depth (1 = scalars/enums, 2 = include 1 level of child objects)"

      class_option :operation_name,
                   type: :string,
                   default: nil,
                   desc: "Custom GraphQL operation name (defaults to PascalCase field name)"

      class_option :tool_name,
                   type: :string,
                   default: nil,
                   desc: "Custom AI tool name override (# @name ...)"

      def generate_tool_file
        schema = GraphQL::Toolbelt.configuration.resolved_schema
        if schema.nil?
          raise GraphQL::Toolbelt::ConfigurationError,
                "GraphQL::Toolbelt.configuration.schema is not set. Run `rails g graphql_toolbelt:install` first."
        end

        generator = GraphQL::Toolbelt::OperationGenerator.new(schema)
        content = generator.generate(
          name,
          operation_type: options[:type],
          operation_name: options[:operation_name],
          tool_name: options[:tool_name],
          depth: options[:depth].to_i
        )

        target_path = File.join(relative_tools_dir, "#{file_name}.graphql")
        create_file target_path, content
      end

      private

      def relative_tools_dir
        configured = GraphQL::Toolbelt.configuration.tools_path
        return "app/graphql/tools" unless configured

        configured_str = configured.to_s
        root_prefix = "#{destination_root}/"
        configured_str.start_with?(root_prefix) ? configured_str.delete_prefix(root_prefix) : configured_str
      end
    end
  end
end
