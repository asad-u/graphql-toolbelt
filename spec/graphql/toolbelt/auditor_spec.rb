# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Auditor do
  it "reports a clean audit with token estimates for well-curated tools" do
    clean_query = <<~GRAPHQL
      # Fetch a candidate by ID.
      # @title Get Candidate
      # @param id Candidate ID.
      query GetCandidate($id: ID!) {
        candidate(id: $id) {
          id
          fullName
          yearsOfExperience
        }
      }
    GRAPHQL

    toolset = GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, operations: [clean_query])
    report = toolset.audit

    expect(report).to be_clean
    expect(report.warnings).to be_empty
    expect(report.infos).to be_empty
    expect(report.total_estimated_tokens).to be > 0
    expect(JSON.parse(report.to_json)["clean"]).to be(true)
    expect(report.to_text).to include("1 tool(s)")
  end

  it "flags sensitive fields, missing descriptions, undocumented params, and token budget overruns" do
    risky_query = <<~GRAPHQL
      query RiskyCandidate($id: ID!) {
        candidate(id: $id) {
          id
          privateNotes
        }
      }
    GRAPHQL

    toolset = GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, operations: [risky_query])
    report = toolset.audit(max_tool_tokens: 10, max_total_tokens: 10)

    codes = report.findings.map { |f| f[:code] }
    expect(report).not_to be_clean
    expect(codes).to include("sensitive_field", "missing_description", "missing_title", "undocumented_param")
    expect(codes).to include("tool_token_budget", "total_token_budget")
  end

  it "flags dangerous pagination-bypass variables and heavy blob fields" do
    loader = GraphQL::Toolbelt::Loader.new
    query = <<~GRAPHQL
      # Search items.
      # @title Search Items
      query SearchItems($disablePagination: Boolean) {
        items(disablePagination: $disablePagination) {
          nodes { id descriptionJson }
          pageInfo { hasNextPage endCursor }
        }
      }
    GRAPHQL

    op = loader.load_string(query).first
    tool_def = GraphQL::Toolbelt::ToolDefinition.new(
      name: op.tool_name,
      title: op.title,
      operation_name: op.operation_name,
      operation_type: op.operation_type,
      description: op.description,
      document: op.document,
      query_string: op.query_string,
      input_schema: {
        "type" => "object",
        "properties" => { "disablePagination" => { "type" => "boolean" } }
      }
    )

    report = described_class.new.audit([tool_def])
    codes = report.warnings.map { |f| f[:code] }
    expect(codes).to include("dangerous_argument", "unbounded_connection", "heavy_field")
  end
end
