# frozen_string_literal: true

require "spec_helper"
require "stringio"
require "tmpdir"

RSpec.describe GraphQL::Toolbelt::DevMCP::Server do
  let(:valid_dir) { File.expand_path("../../../support/fixtures/valid", __dir__) }

  def build_server(tools_path: valid_dir)
    tools = GraphQL::Toolbelt::DevMCP::Tools.new(
      schema: DummyGraphQL::Schema,
      tools_path: tools_path
    )
    described_class.new(tools: tools)
  end

  it "handles initialize, ping, notifications, tools/list, and JSON-RPC error cases over stdio" do
    server = build_server
    requests = [
      JSON.generate(jsonrpc: "2.0", id: 1, method: "initialize", params: {}),
      JSON.generate(jsonrpc: "2.0", method: "notifications/initialized"),
      JSON.generate(jsonrpc: "2.0", id: 2, method: "ping"),
      JSON.generate(jsonrpc: "2.0", id: 3, method: "tools/list"),
      JSON.generate(jsonrpc: "2.0", id: 4, method: "unknown/method"),
      "{bad-json"
    ].join("\n")

    input = StringIO.new("#{requests}\n")
    output = StringIO.new
    server.run_stdio(input: input, output: output)

    lines = output.string.lines.map { |line| JSON.parse(line) }
    expect(lines.size).to eq(5) # notification produces no response

    expect(lines[0].dig("result", "serverInfo", "name")).to eq("graphql-toolbelt-dev")
    expect(lines[1]["result"]).to eq({})
    expect(lines[2].dig("result", "tools").map { |t| t["name"] }).to eq(
      %w[search_schema_fields inspect_schema_type scaffold_tool validate_and_audit_tools]
    )
    expect(lines[3].dig("error", "code")).to eq(-32_601)
    expect(lines[4].dig("error", "code")).to eq(-32_700)
  end

  it "searches schema fields and inspects GraphQL types" do
    server = build_server

    search_res = JSON.parse(server.handle_json(JSON.generate(
                                                 jsonrpc: "2.0", id: 1, method: "tools/call",
                                                 params: { name: "search_schema_fields", arguments: { query: "cand" } }
                                               )))
    search_data = JSON.parse(search_res.dig("result", "content", 0, "text"))
    expect(search_data["fields"].map { |f| f["name"] }).to contain_exactly("candidate", "candidates")

    inspect_res = JSON.parse(server.handle_json(JSON.generate(
                                                  jsonrpc: "2.0", id: 2, method: "tools/call",
                                                  params: {
                                                    name: "inspect_schema_type",
                                                    arguments: { name: "CandidateFilterInput" }
                                                  }
                                                )))
    inspect_data = JSON.parse(inspect_res.dig("result", "content", 0, "text"))
    expect(inspect_data["kind"]).to eq("INPUT_OBJECT")
    expect(inspect_data["arguments"].map { |a| a["name"] }).to include("skill", "minYears", "statuses")
  end

  it "scaffolds a tool into tools_path and runs validate_and_audit_tools" do
    Dir.mktmpdir do |tmp_tools|
      server = build_server(tools_path: tmp_tools)

      scaffold_res = JSON.parse(server.handle_json(JSON.generate(
                                                     jsonrpc: "2.0", id: 1, method: "tools/call",
                                                     params: {
                                                       name: "scaffold_tool",
                                                       arguments: {
                                                         field_name: "candidates",
                                                         tool_name: "search_candidates",
                                                         write: true
                                                       }
                                                     }
                                                   )))
      scaffold_data = JSON.parse(scaffold_res.dig("result", "content", 0, "text"))
      expect(scaffold_res.dig("result", "isError")).to be(false)
      expect(File.exist?(scaffold_data["written_path"])).to be(true)

      audit_res = JSON.parse(server.handle_json(JSON.generate(
                                                  jsonrpc: "2.0", id: 2, method: "tools/call",
                                                  params: { name: "validate_and_audit_tools", arguments: {} }
                                                )))
      audit_data = JSON.parse(audit_res.dig("result", "content", 0, "text"))
      expect(audit_data["valid"]).to be(true)
      expect(audit_data.dig("audit", "tool_count")).to eq(1)
    end
  end

  it "returns isError true on unknown tools or missing types" do
    server = build_server
    res = JSON.parse(server.handle_json(JSON.generate(
                                          jsonrpc: "2.0", id: 1, method: "tools/call",
                                          params: { name: "inspect_schema_type", arguments: { name: "NopeType" } }
                                        )))
    expect(res.dig("result", "isError")).to be(true)
    expect(res.dig("result", "content", 0, "text")).to include("not found")
  end
end
