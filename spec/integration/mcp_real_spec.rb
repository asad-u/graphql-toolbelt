# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Real MCP Ruby SDK integration" do
  before do
    require "mcp"
  rescue LoadError
    skip "official `mcp` gem is not bundled in this Gemfile"
  end

  let(:operation) do
    <<~GRAPHQL
      # Fetch a single candidate by ID.
      # @title Get Candidate
      # @param id Candidate ID.
      # @meta ability read:Candidate
      query GetCandidate($id: ID!) {
        candidate(id: $id) {
          id
          fullName
          yearsOfExperience
        }
      }
    GRAPHQL
  end

  let(:toolset) do
    GraphQL::Toolbelt::Toolset.new(
      schema: DummyGraphQL::Schema,
      operations: [operation],
      mcp_context_adapter: ->(sc) { { role: sc[:role], abilities: sc[:abilities] } },
      authorize: ->(tool_def, ctx) { tool_def.meta_values("ability").all? { |r| Array(ctx[:abilities]).include?(r) } }
    )
  end

  it "completes initialize, notifications/initialized, tools/list, and tools/call against real MCP::Server" do
    server = toolset.mcp_server(
      name: "toolbelt_real_mcp_test",
      version: "1.0.0",
      server_context: { role: :admin, abilities: ["read:Candidate"] }
    )

    init_res = JSON.parse(server.handle_json(JSON.generate(
                                               jsonrpc: "2.0",
                                               id: 1,
                                               method: "initialize",
                                               params: {
                                                 protocolVersion: "2025-03-26",
                                                 capabilities: {},
                                                 clientInfo: { name: "rspec", version: "1.0.0" }
                                               }
                                             )))
    expect(init_res.dig("result", "serverInfo", "name")).to eq("toolbelt_real_mcp_test")

    notif_res = server.handle_json(JSON.generate(jsonrpc: "2.0", method: "notifications/initialized"))
    expect(notif_res).to be_nil

    list_res = JSON.parse(server.handle_json(JSON.generate(jsonrpc: "2.0", id: 2, method: "tools/list", params: {})))
    tool = list_res.dig("result", "tools", 0)
    expect(tool["name"]).to eq("get_candidate")
    expect(tool.dig("inputSchema", "properties", "id", "description")).to eq("Candidate ID.")
    expect(tool.dig("annotations", "readOnlyHint")).to be(true)

    call_res = JSON.parse(server.handle_json(JSON.generate(
                                               jsonrpc: "2.0",
                                               id: 3,
                                               method: "tools/call",
                                               params: { name: "get_candidate", arguments: { id: "1" } }
                                             )))
    expect(call_res.dig("result", "isError")).not_to be(true)
    payload = JSON.parse(call_res.dig("result", "content", 0, "text"))
    expect(payload.dig("data", "candidate", "fullName")).to eq("Asad Ullah")
  end

  it "hides unauthorized tools from tools/list on real MCP::Server" do
    server = toolset.mcp_server(name: "toolbelt_guest", version: "1.0.0", server_context: { abilities: [] })
    list_res = JSON.parse(server.handle_json(JSON.generate(jsonrpc: "2.0", id: 1, method: "tools/list", params: {})))
    expect(list_res.dig("result", "tools")).to be_empty
  end
end
