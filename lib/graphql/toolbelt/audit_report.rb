# frozen_string_literal: true

require "json"

module GraphQL
  module Toolbelt
    class AuditReport
      attr_reader :tools, :findings, :total_estimated_tokens

      def initialize(tools:, findings:, total_estimated_tokens:)
        @tools = tools
        @findings = findings
        @total_estimated_tokens = total_estimated_tokens
      end

      def warnings
        findings.select { |f| f[:severity] == "warning" }
      end

      def infos
        findings.select { |f| f[:severity] == "info" }
      end

      def clean?
        warnings.empty?
      end

      def to_h
        {
          "clean" => clean?,
          "tool_count" => tools.size,
          "total_estimated_tokens" => total_estimated_tokens,
          "warning_count" => warnings.size,
          "info_count" => infos.size,
          "tools" => tools,
          "findings" => findings.map { |f| f.transform_keys(&:to_s) }
        }
      end

      def to_json(*)
        JSON.generate(to_h, *)
      end

      def to_text
        lines = [
          "GraphQL::Toolbelt Audit: #{tools.size} tool(s), " \
          "~#{total_estimated_tokens} prompt tokens, " \
          "#{warnings.size} warning(s), #{infos.size} info(s)"
        ]
        findings.each do |finding|
          loc = finding[:source_path] ? " (#{finding[:source_path]})" : ""
          lines << "  [#{finding[:severity].upcase}] #{finding[:tool]}#{loc} [#{finding[:code]}]: #{finding[:message]}"
          lines << "    suggestion: #{finding[:suggestion]}" if finding[:suggestion]
        end
        lines.join("\n")
      end
    end
  end
end
