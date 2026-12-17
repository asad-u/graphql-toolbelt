# frozen_string_literal: true

require "json"
require "rails/railtie"

module GraphQL
  module Toolbelt
    class Railtie < ::Rails::Railtie
      initializer "graphql_toolbelt.defaults" do |app|
        config = GraphQL::Toolbelt.configuration
        config.tools_path ||= app.root.join("app/graphql/tools")
      end

      config.to_prepare do
        GraphQL::Toolbelt.reset_toolset!
      end

      rake_tasks do
        namespace :graphql_toolbelt do
          desc "Validate all .graphql tools against the schema (FORMAT=json for machine-readable output)"
          task validate: :environment do
            GraphQL::Toolbelt::Railtie.run_validate_task
          end

          desc "Audit .graphql tools for token cost, PII/blob fields, and pagination safety (FORMAT=json, STRICT=true)"
          task audit: :environment do
            GraphQL::Toolbelt::Railtie.run_audit_task
          end
        end
      end

      class << self
        def run_validate_task
          toolset = GraphQL::Toolbelt::Toolset.from_configuration(GraphQL::Toolbelt.configuration, validate: false)
          errors = toolset.validation_errors

          if ENV["FORMAT"] == "json"
            puts JSON.generate(valid: errors.empty?, tool_count: errors.empty? ? toolset.tools.size : 0,
                               errors: errors.map { |e| e.transform_keys(&:to_s) })
          elsif errors.empty?
            puts "GraphQL::Toolbelt: #{toolset.tools.size} operation(s) valid."
          else
            print_validation_errors(errors)
          end

          exit 1 unless errors.empty?
        end

        def run_audit_task
          report = GraphQL::Toolbelt.audit
          puts(ENV["FORMAT"] == "json" ? report.to_json : report.to_text)
          exit 1 if ENV["STRICT"] == "true" && !report.clean?
        end

        private

        def print_validation_errors(errors)
          warn "GraphQL::Toolbelt validation failed:"
          errors.each do |err|
            location = err[:source_path] ? " (#{err[:source_path]})" : ""
            warn "  - #{err[:tool]}#{location}: #{err[:message]}"
          end
        end
      end
    end
  end
end
