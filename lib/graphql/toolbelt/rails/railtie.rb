# frozen_string_literal: true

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
          desc "Validate all GraphQL::Toolbelt .graphql operations against the configured schema"
          task validate: :environment do
            toolset = GraphQL::Toolbelt::Toolset.from_configuration(
              GraphQL::Toolbelt.configuration,
              validate: false
            )
            errors = toolset.validation_errors
            if errors.empty?
              puts "GraphQL::Toolbelt: #{toolset.tools.size} operation(s) valid."
            else
              warn "GraphQL::Toolbelt validation failed:"
              errors.each do |err|
                location = err[:source_path] ? " (#{err[:source_path]})" : ""
                warn "  - #{err[:tool]}#{location}: #{err[:message]}"
              end
              exit 1
            end
          end
        end
      end
    end
  end
end
