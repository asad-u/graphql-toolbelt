# frozen_string_literal: true

require "json"
require_relative "audit_report"

module GraphQL
  module Toolbelt
    class Auditor
      DEFAULT_MAX_TOOL_TOKENS = 800
      DEFAULT_MAX_TOTAL_TOKENS = 8_000
      DEFAULT_SENSITIVE_PATTERNS = [
        /password/i, /secret/i, /token\z/i, /api_?key/i, /\bssn\b/i,
        /\Aprivate/i, /encrypted/i, /credit_?card/i, /\bcvv\b/i
      ].freeze
      DEFAULT_HEAVY_FIELD_PATTERNS = [/Json\z/, /Html\z/, /\Araw(Body|Content|Payload)\z/i].freeze
      DANGEROUS_ARG_PATTERNS = [/disable_?pagination/i, /without_?pagination/i, /unlimited/i].freeze
      PAGINATION_ARG_NAMES = %w[first last limit perPage per_page pageSize page_size paginationInfo].freeze

      def initialize(
        max_tool_tokens: DEFAULT_MAX_TOOL_TOKENS,
        max_total_tokens: DEFAULT_MAX_TOTAL_TOKENS,
        sensitive_patterns: DEFAULT_SENSITIVE_PATTERNS,
        heavy_field_patterns: DEFAULT_HEAVY_FIELD_PATTERNS
      )
        @max_tool_tokens = max_tool_tokens
        @max_total_tokens = max_total_tokens
        @sensitive_patterns = sensitive_patterns
        @heavy_field_patterns = heavy_field_patterns
      end

      def audit(tool_definitions)
        findings = []
        summaries = tool_definitions.map do |tool_def|
          tokens = estimate_tokens(tool_def)
          findings.concat(audit_tool(tool_def, tokens))
          tool_summary(tool_def, tokens)
        end

        total_tokens = summaries.sum { |item| item["estimated_tokens"] }
        findings.concat(check_total_token_budget(total_tokens))
        AuditReport.new(tools: summaries, findings: findings, total_estimated_tokens: total_tokens)
      end

      private

      def tool_summary(tool_def, tokens)
        {
          "name" => tool_def.name,
          "operation_type" => tool_def.operation_type,
          "estimated_tokens" => tokens,
          "source_path" => tool_def.source_path
        }
      end

      def check_total_token_budget(total_tokens)
        return [] unless total_tokens > @max_total_tokens

        [build_finding(
          tool: "(toolset)", severity: "warning", code: "total_token_budget",
          message: "Total tool definitions (~#{total_tokens} tokens) exceed budget (#{@max_total_tokens} tokens)",
          suggestion: "Reduce exposed tools, trim verbose descriptions, or flatten deeply nested InputObjects."
        )]
      end

      def audit_tool(tool_def, tokens)
        check_token_budget(tool_def, tokens) +
          check_ergonomics(tool_def) +
          check_dangerous_variables(tool_def) +
          check_selected_fields(tool_def)
      end

      def check_token_budget(tool_def, tokens)
        return [] unless tokens > @max_tool_tokens

        [build_finding(
          tool: tool_def.name, source_path: tool_def.source_path, severity: "warning",
          code: "tool_token_budget", message: "Tool schema is ~#{tokens} tokens (threshold: #{@max_tool_tokens})",
          suggestion: "Expose only needed variables instead of large InputObjects to save prompt tokens."
        )]
      end

      def check_ergonomics(tool_def)
        findings = []
        if tool_def.description.empty?
          findings << build_finding(
            tool: tool_def.name, source_path: tool_def.source_path, severity: "warning",
            code: "missing_description", message: "Tool has no description",
            suggestion: "Add leading `#` comment lines above the GraphQL operation."
          )
        end
        if tool_def.title.nil? || tool_def.title.empty?
          findings << build_finding(
            tool: tool_def.name, source_path: tool_def.source_path, severity: "info",
            code: "missing_title", message: "Tool has no `# @title` display title for MCP clients",
            suggestion: "Add `# @title Human Friendly Name` above the operation."
          )
        end
        findings + check_undocumented_variables(tool_def)
      end

      def check_undocumented_variables(tool_def)
        (tool_def.input_schema["properties"] || {}).filter_map do |var_name, prop_schema|
          next if (prop_schema["description"] && !prop_schema["description"].empty?) || prop_schema["type"] == "object"

          build_finding(
            tool: tool_def.name, source_path: tool_def.source_path, severity: "info",
            code: "undocumented_param", message: "Variable '$#{var_name}' has no description",
            suggestion: "Add `# @param #{var_name} <clear description>` so LLMs pass accurate values."
          )
        end
      end

      def check_dangerous_variables(tool_def)
        var_names = (tool_def.input_schema["properties"] || {}).keys
        findings = var_names.filter_map do |var_name|
          next unless DANGEROUS_ARG_PATTERNS.any? { |pat| pat.match?(var_name) }

          build_finding(
            tool: tool_def.name, source_path: tool_def.source_path, severity: "warning",
            code: "dangerous_argument", message: "Exposes potentially unsafe variable '$#{var_name}' to AI agents",
            suggestion: "Remove `$#{var_name}` from the operation or hardcode a safe value."
          )
        end

        if selects_connection?(tool_def.document) && !var_names.intersect?(PAGINATION_ARG_NAMES)
          findings << build_finding(
            tool: tool_def.name, source_path: tool_def.source_path, severity: "warning",
            code: "unbounded_connection",
            message: "Selects a connection (nodes/edges) without a pagination limit variable",
            suggestion: "Add `$first: Int = 10` (or `$limit`) to prevent unbounded response payloads."
          )
        end
        findings
      end

      def check_selected_fields(tool_def)
        collect_field_names(tool_def.document).uniq.filter_map do |field_name|
          if @sensitive_patterns.any? { |pat| pat.match?(field_name) }
            build_finding(
              tool: tool_def.name, source_path: tool_def.source_path, severity: "warning",
              code: "sensitive_field", message: "Selects potentially sensitive field '#{field_name}'",
              suggestion: "Remove '#{field_name}' from the selection set unless AI agents truly need it."
            )
          elsif @heavy_field_patterns.any? { |pat| pat.match?(field_name) }
            build_finding(
              tool: tool_def.name, source_path: tool_def.source_path, severity: "warning",
              code: "heavy_field", message: "Selects potentially large blob field '#{field_name}'",
              suggestion: "Remove '#{field_name}' or prefer a concise plain-text field to save context tokens."
            )
          end
        end
      end

      def selects_connection?(document)
        names = collect_field_names(document)
        names.include?("pageInfo") && (names.include?("nodes") || names.include?("edges"))
      end

      def collect_field_names(node, acc = [])
        case node
        when GraphQL::Language::Nodes::Field
          acc << node.name
          node.selections.each { |child| collect_field_names(child, acc) }
        when GraphQL::Language::Nodes::Document
          node.definitions.each { |child| collect_field_names(child, acc) }
        when GraphQL::Language::Nodes::OperationDefinition,
             GraphQL::Language::Nodes::FragmentDefinition,
             GraphQL::Language::Nodes::InlineFragment
          node.selections.each { |child| collect_field_names(child, acc) }
        end
        acc
      end

      def estimate_tokens(tool_def)
        payload = {
          name: tool_def.name, title: tool_def.title,
          description: tool_def.description, input_schema: tool_def.input_schema
        }
        (JSON.generate(payload).bytesize / 4.0).ceil
      end

      def build_finding(tool:, severity:, code:, message:, suggestion: nil, source_path: nil)
        finding = { tool: tool, severity: severity, code: code, message: message }
        finding[:source_path] = source_path if source_path
        finding[:suggestion] = suggestion if suggestion
        finding
      end
    end
  end
end
