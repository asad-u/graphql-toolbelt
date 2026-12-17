# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::OperationGenerator do
  subject(:generator) { described_class.new(DummyGraphQL::Schema) }

  it "generates a valid .graphql query from a schema field that passes Validator" do
    content = generator.generate("candidates")

    expect(content).to include("query Candidates($filter: CandidateFilterInput, $limit: Int)")
    expect(content).to include("candidates(filter: $filter, limit: $limit)")
    expect(content).to include("fullName")
    expect(content).to include("yearsOfExperience")

    toolset = GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, operations: [content])
    expect(toolset).to be_valid
    expect(toolset.call("candidates", { limit: 1 }).data["candidates"].size).to eq(1)
  end

  it "supports snake_case mutation names, custom @name, and depth expansion" do
    content = generator.generate(
      "update_candidate_status",
      operation_type: :mutation,
      tool_name: "set_candidate_status",
      depth: 2
    )

    expect(content).to include("# @name set_candidate_status")
    expect(content).to include("mutation UpdateCandidateStatus($id: ID!, $status: CandidateStatusEnum!)")
    expect(content).to include("candidate {")
    expect(content).to include("fullName")
    expect(content).to include("errors")

    toolset = GraphQL::Toolbelt::Toolset.new(
      schema: DummyGraphQL::Schema,
      operations: [content],
      allow_mutations: true
    )
    expect(toolset).to be_valid
    expect(toolset.tool_names).to eq(["set_candidate_status"])
  end

  it "raises UnknownToolError for missing fields" do
    expect { generator.generate("non_existent") }.to raise_error(
      GraphQL::Toolbelt::UnknownToolError,
      /Field 'non_existent' not found/
    )
  end
end
