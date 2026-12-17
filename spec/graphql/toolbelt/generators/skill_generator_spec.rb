# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"
require "generators/graphql_toolbelt/skill_generator"

RSpec.describe GraphqlToolbelt::Generators::SkillGenerator do
  it "installs SKILL.md into .agents/skills by default" do
    Dir.mktmpdir do |tmp_root|
      generator = described_class.new([], {}, destination_root: tmp_root, behavior: :invoke)
      allow(generator).to receive(:say)
      generator.invoke_all

      skill_path = File.join(tmp_root, ".agents/skills/graphql-toolbelt/SKILL.md")
      expect(File.exist?(skill_path)).to be(true)
      expect(File.read(skill_path)).to include("name: graphql-toolbelt")
      expect(File.read(skill_path)).to include("FORMAT=json bundle exec rake graphql_toolbelt:audit")
    end
  end

  it "supports --target=both to install into .agents/skills and .claude/skills" do
    Dir.mktmpdir do |tmp_root|
      generator = described_class.new([], { target: "both" }, destination_root: tmp_root, behavior: :invoke)
      allow(generator).to receive(:say)
      generator.invoke_all

      expect(File.exist?(File.join(tmp_root, ".agents/skills/graphql-toolbelt/SKILL.md"))).to be(true)
      expect(File.exist?(File.join(tmp_root, ".claude/skills/graphql-toolbelt/SKILL.md"))).to be(true)
    end
  end

  it "raises ArgumentError for unknown targets" do
    Dir.mktmpdir do |tmp_root|
      generator = described_class.new([], { target: "unknown" }, destination_root: tmp_root, behavior: :invoke)
      expect { generator.invoke_all }.to raise_error(ArgumentError, /Invalid --target/)
    end
  end
end
