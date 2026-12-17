# frozen_string_literal: true

require "spec_helper"

RSpec.describe GraphQL::Toolbelt::Adapters::RubyLLM do
  let(:valid_dir) { File.expand_path("../../../support/fixtures/valid", __dir__) }
  let(:toolset) { GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, tools_path: valid_dir) }

  it "raises AdapterNotAvailableError when ruby_llm is not installed" do
    expect { toolset.ruby_llm_tools }.to raise_error(
      GraphQL::Toolbelt::AdapterNotAvailableError,
      /ruby_llm/
    )
  end

  context "when RubyLLM::Tool is available" do
    let(:fake_base_tool) do
      Class.new do
        class << self
          attr_reader :stored_description, :stored_params

          def description(text)
            @stored_description = text
          end

          def params(schema)
            @stored_params = schema
          end
        end
      end
    end

    before do
      stub_const("RubyLLM::Tool", fake_base_tool)
    end

    it "builds executable RubyLLM::Tool instances bound to the provided GraphQL context" do
      tools = toolset.ruby_llm_tools(context: { role: :admin })
      fetch_tool = tools.find { |t| t.name == "fetch_candidate_by_id" }

      expect(fetch_tool.class.stored_description).to eq("Fetch a single candidate by ID.")
      expect(fetch_tool.class.stored_params["required"]).to eq(["id"])

      json_response = fetch_tool.execute(id: "1")
      parsed = JSON.parse(json_response)
      expect(parsed.dig("data", "candidate", "fullName")).to eq("Asad Ullah")
    end
  end
end
