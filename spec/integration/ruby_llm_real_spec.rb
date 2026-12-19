# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Real RubyLLM gem integration" do
  before do
    require "ruby_llm"
  rescue LoadError
    skip "`ruby_llm` gem is not bundled in this Gemfile"
  end

  let(:operation) do
    <<~GRAPHQL
      # Fetch a single candidate by ID.
      # @param id Candidate ID.
      query GetCandidate($id: ID!) {
        candidate(id: $id) {
          id
          fullName
          yearsOfExperience
        }
      }
    GRAPHQL
  end

  it "builds real RubyLLM::Tool instances and executes GraphQL queries" do
    toolset = GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, operations: [operation])
    tools = toolset.ruby_llm_tools(context: { role: :admin })

    expect(tools.size).to eq(1)
    tool = tools.first
    expect(tool).to be_a(RubyLLM::Tool)
    expect(tool.name).to eq("get_candidate")

    raw_response = tool.execute(id: "2")
    parsed = JSON.parse(raw_response)
    expect(parsed.dig("data", "candidate", "fullName")).to eq("Sara Khan")
  end
end
