# frozen_string_literal: true

require "rails/generators"

module GraphqlToolbelt
  module Generators
    class InstallGenerator < ::Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)

      desc "Creates a GraphQL::Toolbelt initializer, app/graphql/tools directory, and optional RSpec check."

      class_option :schema,
                   type: :string,
                   default: nil,
                   desc: "GraphQL schema class name (auto-detected from app/graphql/*_schema.rb if omitted)"

      class_option :skip_spec,
                   type: :boolean,
                   default: false,
                   desc: "Skip generating spec/graphql/toolbelt_spec.rb"

      def create_initializer
        template "initializer.rb.tt", "config/initializers/graphql_toolbelt.rb"
      end

      def create_tools_directory
        create_file "app/graphql/tools/.keep", ""
      end

      def create_rspec_validation_spec
        return if options[:skip_spec]
        return unless File.directory?(File.join(destination_root, "spec"))

        template "toolbelt_spec.rb.tt", "spec/graphql/toolbelt_spec.rb"
      end

      def show_post_install_message
        say ""
        say "GraphQL::Toolbelt installed!", :green
        say "  1. Check config/initializers/graphql_toolbelt.rb (schema: #{schema_class_name})"
        say "  2. Drop curated .graphql query files into app/graphql/tools/"
        say "  3. Validate with: bundle exec rake graphql_toolbelt:validate"
        say "  4. (Optional) Mount MCP endpoint in config/routes.rb:"
        say '     mount GraphQL::Toolbelt::Engine, at: "/mcp"'
        say ""
      end

      private

      def schema_class_name
        @schema_class_name ||= options[:schema] || detect_schema_class_name || "ApplicationSchema"
      end

      def detect_schema_class_name
        pattern = File.join(destination_root, "app", "graphql", "*_schema.rb")
        candidate = Dir.glob(pattern).first
        return nil unless candidate

        base = File.basename(candidate, ".rb")
        base.split("_").map(&:capitalize).join
      end
    end
  end
end
