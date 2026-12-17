# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Adapters::MCP do
  let(:valid_dir) { File.expand_path("../../../support/fixtures/valid", __dir__) }
  let(:toolset) { GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, tools_path: valid_dir) }

  it "raises AdapterNotAvailableError when mcp is not installed" do
    expect { toolset.mcp_tools }.to raise_error(
      GraphQL::Toolbelt::AdapterNotAvailableError,
      /'mcp' gem is required/
    )
  end

  context "when the official MCP SDK is available" do
    let(:fake_response_class) do
      Struct.new(:content, :error) do
        def initialize(content, error: false)
          super(content, error)
        end
      end
    end

    let(:fake_tool_class) do
      Class.new do
        def self.define(name:, description:, input_schema:, annotations:, title: nil, &block)
          klass = Class.new
          klass.define_singleton_method(:call, &block)
          {
            name: name,
            title: title,
            description: description,
            input_schema: input_schema,
            annotations: annotations,
            handler: klass.method(:call)
          }
        end
      end
    end

    let(:fake_server_class) do
      Class.new do
        attr_reader :name, :version, :tools, :server_context

        def initialize(name:, version:, tools:, server_context:)
          @name = name
          @version = version
          @tools = tools
          @server_context = server_context
        end
      end
    end

    before do
      stub_const("MCP::Tool", fake_tool_class)
      stub_const("MCP::Tool::Response", fake_response_class)
      stub_const("MCP::Server", fake_server_class)
    end

    it "builds MCP tools with annotations and executes them with server_context" do
      server = toolset.mcp_server(name: "test_app", version: "1.0.0", server_context: { role: :admin })

      expect(server.name).to eq("test_app")
      expect(server.tools.size).to eq(2)

      get_tool = server.tools.find { |t| t[:name] == "fetch_candidate_by_id" }
      expect(get_tool[:annotations][:read_only_hint]).to be(true)
      expect(get_tool[:input_schema][:required]).to eq(["id"])

      response = get_tool[:handler].call(id: "2", server_context: { role: :admin })
      expect(response.error).to be(false)
      expect(JSON.parse(response.content.first[:text]).dig("data", "candidate", "fullName")).to eq("Sara Khan")

      # Newer official MCP Ruby SDK style: positional args hash + server_context keyword
      positional_response = get_tool[:handler].call({ "id" => "1" }, server_context: { role: :admin })
      expect(positional_response.error).to be(false)
      positional_body = JSON.parse(positional_response.content.first[:text])
      expect(positional_body.dig("data", "candidate", "fullName")).to eq("Asad Ullah")
    end

    it "supports context_adapter, around_execute, and filter hooks for existing MCP servers" do
      audited = []
      custom_toolset = GraphQL::Toolbelt::Toolset.new(
        schema: DummyGraphQL::Schema,
        tools_path: valid_dir,
        mcp_context_adapter: ->(ctx) { { role: ctx[:auth_role] } },
        around_execute: lambda { |tool_def, _vars, _ctx, &run|
          result = run.call
          audited << [tool_def.name, result.success?]
          result
        }
      )

      filtered_tools = custom_toolset.mcp_tools(filter: ->(t) { t.name == "fetch_candidate_by_id" })
      expect(filtered_tools.map { |t| t[:name] }).to eq(["fetch_candidate_by_id"])

      response = filtered_tools.first[:handler].call({ "id" => "1" }, server_context: { auth_role: :admin })
      expect(response.error).to be(false)
      expect(audited).to eq([["fetch_candidate_by_id", true]])
    end

    it "passes title and enforces authorize on mcp_tools(server_context:)" do
      titled_op = <<~GRAPHQL
        # Admin lookup.
        # @title Candidate Detail
        # @meta ability admin:read
        query AdminDetail($id: ID!) {
          candidate(id: $id) { id fullName }
        }
      GRAPHQL

      auth_toolset = GraphQL::Toolbelt::Toolset.new(
        schema: DummyGraphQL::Schema,
        operations: [titled_op],
        mcp_context_adapter: ->(sc) { { role: sc[:role] } },
        authorize: ->(tool_def, ctx) { tool_def.meta_values("ability").include?("admin:read") && ctx[:role] == :admin }
      )

      expect(auth_toolset.mcp_tools(server_context: { role: :guest })).to be_empty

      admin_tools = auth_toolset.mcp_tools(server_context: { role: :admin })
      expect(admin_tools.size).to eq(1)
      expect(admin_tools.first[:title]).to eq("Candidate Detail")
    end
  end
end
