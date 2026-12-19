# frozen_string_literal: true

require_relative "lib/graphql/toolbelt/version"

Gem::Specification.new do |spec|
  spec.name = "graphql-toolbelt"
  spec.version = GraphQL::Toolbelt::VERSION
  spec.authors = ["Asad Ullah"]
  spec.email = ["mail.asadullah11@gmail.com"]

  spec.summary = "Expose curated GraphQL-Ruby operations as safe AI tools for MCP, RubyLLM, Anthropic, and OpenAI."
  spec.description = <<~DESC.strip
    GraphQL::Toolbelt turns committed .graphql operation files into schema-validated,
    strictly typed AI tools for Rails and Ruby apps. Export the same operations as an
    MCP server endpoint, RubyLLM::Tool classes, or Anthropic/OpenAI tool schemas while
    preserving GraphQL authorization, selection sets, and complexity limits.
  DESC
  spec.homepage = "https://github.com/asad-u/graphql-toolbelt"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    Dir[
      "app/**/*", "config/routes.rb", "exe/**/*", "lib/**/*", "skills/**/*",
      "CHANGELOG.md", "LICENSE.txt", "README.md", "llms.txt"
    ]
  end
  spec.bindir = "exe"
  spec.executables = ["graphql-toolbelt-mcp"]
  spec.require_paths = ["lib"]

  spec.add_dependency "graphql", ">= 2.0", "< 3.0"
end
