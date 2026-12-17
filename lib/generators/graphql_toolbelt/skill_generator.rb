# frozen_string_literal: true

require "rails/generators"

module GraphqlToolbelt
  module Generators
    class SkillGenerator < ::Rails::Generators::Base
      source_root File.expand_path("../../../skills/graphql-toolbelt", __dir__)

      desc "Installs the bundled GraphQL::Toolbelt Agent SKILL.md for AI coding agents."

      TARGET_PATHS = {
        "agents" => [".agents/skills/graphql-toolbelt/SKILL.md"],
        "claude" => [".claude/skills/graphql-toolbelt/SKILL.md"],
        "both" => [
          ".agents/skills/graphql-toolbelt/SKILL.md",
          ".claude/skills/graphql-toolbelt/SKILL.md"
        ]
      }.freeze

      class_option :target,
                   type: :string,
                   default: "agents",
                   desc: "Skill destination: agents (.agents/skills), claude (.claude/skills), or both"

      def install_skill_files
        destinations = TARGET_PATHS[options[:target].to_s.downcase]
        unless destinations
          raise ArgumentError, "Invalid --target '#{options[:target]}' (expected: agents, claude, or both)"
        end

        destinations.each do |dest|
          copy_file "SKILL.md", dest
        end
      end
    end
  end
end
