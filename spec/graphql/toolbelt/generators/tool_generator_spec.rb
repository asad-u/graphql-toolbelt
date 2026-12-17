# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"
require "generators/graphql_toolbelt/tool_generator"

RSpec.describe GraphqlToolbelt::Generators::ToolGenerator do
  it "scaffolds a valid .graphql file into the configured tools directory" do
    Dir.mktmpdir do |tmp_root|
      tools_dir = File.join(tmp_root, "app/graphql/tools")
      FileUtils.mkdir_p(tools_dir)

      GraphQL::Toolbelt.configure do |config|
        config.schema = "DummyGraphQL::Schema"
        config.tools_path = tools_dir
      end

      generator = described_class.new(
        ["candidates"],
        { depth: 1 },
        destination_root: tmp_root,
        behavior: :invoke
      )
      allow(generator).to receive(:say)
      generator.invoke_all

      target_file = File.join(tools_dir, "candidates.graphql")
      expect(File.exist?(target_file)).to be(true)

      toolset = GraphQL::Toolbelt::Toolset.new(schema: DummyGraphQL::Schema, tools_path: tools_dir)
      expect(toolset).to be_valid
      expect(toolset.tool_names).to eq(["candidates"])
    end
  end
end
