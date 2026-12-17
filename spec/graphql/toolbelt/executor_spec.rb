# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Executor do
  let(:valid_dir) { File.expand_path("../../support/fixtures/valid", __dir__) }
  let(:mutations_dir) { File.expand_path("../../support/fixtures/mutations", __dir__) }

  it "executes queries with symbol or string variable keys and returns structured results" do
    toolset = GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, tools_path: valid_dir)

    result = toolset.call("search_candidates", { filter: { skill: "Ruby", minYears: 5 } })

    expect(result).to be_success
    expect(result.data["candidates"].size).to eq(1)
    expect(result.data["candidates"].first["fullName"]).to eq("Asad Ullah")
  end

  it "preserves GraphQL authorization context and formats execution errors cleanly" do
    query = <<~GRAPHQL
      # Fetches private notes (admin only).
      query GetPrivateNotes($id: ID!) {
        candidate(id: $id) {
          id
          privateNotes
        }
      }
    GRAPHQL

    toolset = GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, operations: [query])

    unauthorized = toolset.call("get_private_notes", { id: "1" }, context: { role: :guest })
    expect(unauthorized).to be_error
    expect(unauthorized.errors.first["message"]).to eq("Unauthorized to view private notes")

    authorized = toolset.call("get_private_notes", { id: "1" }, context: { role: :admin })
    expect(authorized).to be_success
    expect(authorized.data["candidate"]["privateNotes"]).to eq("Strong Backend Lead")
  end

  it "marks oversized results as truncated and trims #to_llm_text cleanly" do
    toolset = GraphQL::Toolbelt::Toolset.new(
      schema: DummyGraphQL::Schema,
      tools_path: valid_dir,
      max_result_bytes: 80
    )

    result = toolset.call("search_candidates", {})
    expect(result).to be_truncated

    text = result.to_llm_text(max_bytes: 120)
    expect(text).to include("[truncated:")
    expect(text).to include("filter, limit")
  end

  it "executes allowed mutations and enforces runtime mutation guards" do
    toolset = GraphQL::Toolbelt::Toolset.new(
      schema: DummyGraphQL::Schema,
      tools_path: mutations_dir,
      allow_mutations: true
    )

    result = toolset.call(
      "update_candidate_status",
      { id: "1", status: "INTERVIEWING" },
      context: { role: :admin }
    )
    expect(result).to be_success
    expect(result.data["updateCandidateStatus"]["candidate"]["status"]).to eq("INTERVIEWING")

    strict_executor = described_class.new(schema: DummyGraphQL::Schema, allow_mutations: false)
    mutation_tool = toolset.fetch("update_candidate_status")
    expect { strict_executor.execute(mutation_tool, variables: { id: "1", status: "ACTIVE" }) }.to raise_error(
      GraphQL::Toolbelt::MutationNotAllowedError
    )
  end
end
