# frozen_string_literal: true

require "rspec/expectations"
require "graphql/toolbelt"

RSpec::Matchers.define :have_valid_toolbelt_operations do |tools_path = nil, **options|
  match do |schema|
    resolved_path = tools_path || GraphQL::Toolbelt.configuration.tools_path
    @toolset = GraphQL::Toolbelt::Toolset.new(
      schema: schema,
      tools_path: resolved_path,
      allow_mutations: options.fetch(:allow_mutations, false),
      allowed_mutations: options.fetch(:allowed_mutations, []),
      validate: false
    )
    @errors = @toolset.validation_errors
    @errors.empty?
  end

  failure_message do |schema|
    formatted = @errors.map do |err|
      location = err[:source_path] ? " (#{err[:source_path]})" : ""
      "  - #{err[:tool]}#{location}: #{err[:message]}"
    end.join("\n")

    "expected #{schema} to have valid GraphQL::Toolbelt operations, but found #{@errors.size} error(s):\n#{formatted}"
  end
end
