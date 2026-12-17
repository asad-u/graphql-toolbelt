# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"
require "generators/graphql_toolbelt/install_generator"

RSpec.describe GraphqlToolbelt::Generators::InstallGenerator do
  it "auto-detects the GraphQL schema and generates initializer, tools dir, and RSpec file" do
    Dir.mktmpdir do |tmp_root|
      FileUtils.mkdir_p(File.join(tmp_root, "app/graphql"))
      FileUtils.mkdir_p(File.join(tmp_root, "spec"))
      File.write(File.join(tmp_root, "app/graphql/storefront_schema.rb"), "class StorefrontSchema; end\n")

      generator = described_class.new([], {}, destination_root: tmp_root, behavior: :invoke)
      allow(generator).to receive(:say)
      generator.invoke_all

      initializer_path = File.join(tmp_root, "config/initializers/graphql_toolbelt.rb")
      keep_path = File.join(tmp_root, "app/graphql/tools/.keep")
      spec_path = File.join(tmp_root, "spec/graphql/toolbelt_spec.rb")

      expect(File.exist?(initializer_path)).to be(true)
      expect(File.read(initializer_path)).to include('config.schema = "StorefrontSchema"')
      expect(File.exist?(keep_path)).to be(true)
      expect(File.exist?(spec_path)).to be(true)
      expect(File.read(spec_path)).to include("RSpec.describe StorefrontSchema do")
    end
  end

  it "supports explicit --schema and --skip-spec options" do
    Dir.mktmpdir do |tmp_root|
      FileUtils.mkdir_p(File.join(tmp_root, "spec"))

      generator = described_class.new(
        [],
        { schema: "CustomApiSchema", skip_spec: true },
        destination_root: tmp_root,
        behavior: :invoke
      )
      allow(generator).to receive(:say)
      generator.invoke_all

      expect(File.read(File.join(tmp_root, "config/initializers/graphql_toolbelt.rb"))).to include(
        'config.schema = "CustomApiSchema"'
      )
      expect(File.exist?(File.join(tmp_root, "spec/graphql/toolbelt_spec.rb"))).to be(false)
    end
  end
end
