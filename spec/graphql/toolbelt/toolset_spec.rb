# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Toolset do
  let(:valid_dir) { File.expand_path("../../support/fixtures/valid", __dir__) }

  it "loads, validates, and compiles tools from a directory" do
    toolset = described_class.new(schema: DummyGraphQL::Schema, tools_path: valid_dir)

    expect(toolset).to be_valid
    expect(toolset.tool_names).to eq(%w[fetch_candidate_by_id search_candidates])
    expect(toolset["fetch_candidate_by_id"].annotations[:read_only_hint]).to be(true)
    expect(toolset["fetch_candidate_by_id"].annotations[:open_world_hint]).to be(false)
  end

  it "raises UnknownToolError on unknown tool fetch/call" do
    toolset = described_class.new(schema: DummyGraphQL::Schema, tools_path: valid_dir)

    expect { toolset.call("missing_tool") }.to raise_error(
      GraphQL::Toolbelt::UnknownToolError,
      /Unknown GraphQL tool 'missing_tool'/
    )
  end

  it "supports global GraphQL::Toolbelt.configure convenience API" do
    GraphQL::Toolbelt.configure do |config|
      config.schema = DummyGraphQL::Schema
      config.tools_path = valid_dir
    end

    result = GraphQL::Toolbelt.call("fetch_candidate_by_id", { id: "2" })
    expect(result).to be_success
    expect(result.data["candidate"]["fullName"]).to eq("Sara Khan")
  end

  it "resolves schema lazily from a String or Proc for Zeitwerk safety" do
    string_toolset = described_class.new(schema: "DummyGraphQL::Schema", tools_path: valid_dir)
    proc_toolset = described_class.new(schema: -> { DummyGraphQL::Schema }, tools_path: valid_dir)

    expect(string_toolset.schema).to eq(DummyGraphQL::Schema)
    expect(proc_toolset.schema).to eq(DummyGraphQL::Schema)
    expect(string_toolset.call("fetch_candidate_by_id", { id: "1" }).data["candidate"]["fullName"]).to eq("Asad Ullah")
  end

  it "compiles @param descriptions and enforces authorize at both discovery and execution time" do
    admin_only_op = <<~GRAPHQL
      # Admin candidate lookup.
      # @title Admin Candidate Lookup
      # @param id Candidate ID to inspect.
      # @meta ability read:Candidate
      # @meta ability read:PrivateNotes
      query AdminCandidate($id: ID!) {
        candidate(id: $id) { id fullName }
      }
    GRAPHQL

    public_op = <<~GRAPHQL
      # Public candidate search.
      # @meta ability read:Candidate
      query PublicSearch($limit: Int = 5) {
        candidates(limit: $limit) { id fullName }
      }
    GRAPHQL

    auth_rule = lambda do |tool_def, ctx|
      granted = Array(ctx[:abilities])
      tool_def.meta_values("ability").all? { |req| granted.include?(req) }
    end

    toolset = described_class.new(
      schema: DummyGraphQL::Schema,
      operations: [admin_only_op, public_op],
      authorize: auth_rule
    )

    expect(toolset["admin_candidate"].title).to eq("Admin Candidate Lookup")
    expect(toolset["admin_candidate"].input_schema.dig("properties", "id", "description")).to eq(
      "Candidate ID to inspect."
    )

    # Discovery-time filtering
    basic_ctx = { abilities: ["read:Candidate"] }
    admin_ctx = { abilities: %w[read:Candidate read:PrivateNotes] }
    expect(toolset.to_anthropic(context: basic_ctx).map { |t| t["name"] }).to eq(["public_search"])
    expect(toolset.to_anthropic(context: admin_ctx).map { |t| t["name"] }).to eq(%w[admin_candidate public_search])

    # Execution-time defense in depth
    denied = toolset.call("admin_candidate", { id: "1" }, context: basic_ctx)
    expect(denied).to be_error
    expect(denied.errors.first.dig("extensions", "code")).to eq("UNAUTHORIZED")

    allowed = toolset.call("admin_candidate", { id: "1" }, context: admin_ctx)
    expect(allowed).to be_success
    expect(allowed.data.dig("candidate", "fullName")).to eq("Asad Ullah")
  end
end
