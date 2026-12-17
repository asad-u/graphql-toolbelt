# frozen_string_literal: true

require "spec_helper"
require "rack/test"
require "rails"
require "action_controller/railtie"
require "graphql/toolbelt/rails/engine"
require File.expand_path("../../../../config/routes", __dir__)

RSpec.describe GraphQL::Toolbelt::Engine do
  include Rack::Test::Methods

  let(:valid_dir) { File.expand_path("../../../support/fixtures/valid", __dir__) }

  let(:fake_mcp_server_class) do
    Class.new do
      attr_reader :name, :version, :tools, :server_context

      def initialize(name:, version:, tools:, server_context:)
        @name = name
        @version = version
        @tools = tools
        @server_context = server_context
      end

      def handle_json(raw_json)
        payload = JSON.parse(raw_json)
        return nil unless payload.key?("id")

        case payload["method"]
        when "tools/list"
          JSON.generate(
            jsonrpc: "2.0",
            id: payload["id"],
            result: { tools: @tools.map { |tool| { name: tool[:name], description: tool[:description] } } }
          )
        when "tools/call"
          params = payload["params"]
          tool = @tools.find { |item| item[:name] == params["name"] }
          tool_response = tool[:handler].call(params["arguments"] || {}, server_context: @server_context)
          JSON.generate(
            jsonrpc: "2.0",
            id: payload["id"],
            result: { content: tool_response.content, isError: tool_response.error }
          )
        end
      end
    end
  end

  let(:fake_mcp_tool_class) do
    Class.new do
      def self.define(name:, description:, input_schema:, annotations:, &block)
        {
          name: name,
          description: description,
          input_schema: input_schema,
          annotations: annotations,
          handler: block
        }
      end
    end
  end

  let(:fake_mcp_response_class) do
    Struct.new(:content, :error) do
      def initialize(content, error: false)
        super(content, error)
      end
    end
  end

  let(:app) do
    routes = ActionDispatch::Routing::RouteSet.new
    routes.draw do
      mount GraphQL::Toolbelt::Engine, at: "/mcp"
    end
    routes
  end

  before do
    stub_const("MCP::Tool", fake_mcp_tool_class)
    stub_const("MCP::Tool::Response", fake_mcp_response_class)
    stub_const("MCP::Server", fake_mcp_server_class)

    GraphQL::Toolbelt.configure do |config|
      config.schema = "DummyGraphQL::Schema"
      config.tools_path = valid_dir
      config.authenticate = ->(request) { request.headers["Authorization"] == "Bearer secret" }
      config.context_builder = ->(request) { { role: request.headers["X-Role"]&.to_sym } }
    end
  end

  it "rejects unauthenticated requests with 401" do
    post "/mcp", JSON.generate(jsonrpc: "2.0", id: 1, method: "tools/list"), "CONTENT_TYPE" => "application/json"

    expect(last_response.status).to eq(401)
    expect(JSON.parse(last_response.body)["error"]).to eq("Unauthorized")
  end

  it "handles tools/list and tools/call over POST /mcp with request context" do
    headers = {
      "CONTENT_TYPE" => "application/json",
      "HTTP_AUTHORIZATION" => "Bearer secret",
      "HTTP_X_ROLE" => "admin"
    }

    post "/mcp", JSON.generate(
      jsonrpc: "2.0",
      id: 2,
      method: "tools/call",
      params: { name: "fetch_candidate_by_id", arguments: { id: "1" } }
    ), headers

    expect(last_response.status).to eq(200)
    body = JSON.parse(last_response.body)
    text = body.dig("result", "content", 0, "text")
    expect(JSON.parse(text).dig("data", "candidate", "fullName")).to eq("Asad Ullah")
  end

  it "returns 202 Accepted for JSON-RPC notifications (no id)" do
    headers = { "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => "Bearer secret" }

    post "/mcp", JSON.generate(jsonrpc: "2.0", method: "notifications/initialized"), headers

    expect(last_response.status).to eq(202)
  end

  it "returns 400 with JSON-RPC parse error for invalid JSON bodies" do
    headers = { "CONTENT_TYPE" => "application/json", "HTTP_AUTHORIZATION" => "Bearer secret" }

    post "/mcp", "{not-json", headers

    expect(last_response.status).to eq(400)
    expect(JSON.parse(last_response.body).dig("error", "code")).to eq(-32_700)
  end

  it "returns 405 on GET /mcp and 204 on DELETE /mcp" do
    headers = { "HTTP_AUTHORIZATION" => "Bearer secret" }

    get "/mcp", {}, headers
    expect(last_response.status).to eq(405)
    expect(last_response.headers["Allow"]).to eq("POST, DELETE")

    delete "/mcp", {}, headers
    expect(last_response.status).to eq(204)
  end
end
