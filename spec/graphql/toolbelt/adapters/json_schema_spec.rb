# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Adapters::JsonSchema do
  let(:valid_dir) { File.expand_path("../../../support/fixtures/valid", __dir__) }
  let(:toolset) { GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, tools_path: valid_dir) }

  describe ".to_anthropic" do
    it "exports Anthropic Claude tool definitions" do
      tools = toolset.to_anthropic

      expect(tools.size).to eq(2)
      get_tool = tools.find { |t| t["name"] == "fetch_candidate_by_id" }
      expect(get_tool["description"]).to eq("Fetch a single candidate by ID.")
      expect(get_tool["input_schema"]["required"]).to eq(["id"])
      expect(get_tool["input_schema"]["properties"]["id"]).to eq("type" => "string")
    end
  end

  describe ".to_openai" do
    it "exports OpenAI function tool definitions" do
      tools = toolset.to_openai

      expect(tools.size).to eq(2)
      get_tool = tools.find { |t| t.dig("function", "name") == "fetch_candidate_by_id" }
      expect(get_tool["type"]).to eq("function")
      expect(get_tool.dig("function", "description")).to eq("Fetch a single candidate by ID.")
      expect(get_tool.dig("function", "parameters", "required")).to eq(["id"])
    end
  end
end
