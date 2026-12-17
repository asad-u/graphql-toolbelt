# frozen_string_literal: true

require "graphql"

module GraphQL
  module Toolbelt
    class Loader
      LoadedOperation = Data.define(
        :tool_name,
        :title,
        :operation_name,
        :operation_type,
        :description,
        :param_descriptions,
        :meta,
        :annotations,
        :document,
        :operation_node,
        :query_string,
        :source_path
      )

      FILE_GLOB = "**/*.{graphql,gql}"
      ANNOTATION_TAGS = {
        "read_only" => :read_only_hint,
        "destructive" => :destructive_hint,
        "idempotent" => :idempotent_hint,
        "open_world" => :open_world_hint
      }.freeze

      def load_directory(path)
        dir = path.to_s
        raise LoadError, "Tools directory does not exist: #{dir}" unless Dir.exist?(dir)

        files = Dir.glob(File.join(dir, FILE_GLOB))
        files.flat_map { |file| load_file(file) }
      end

      def load_file(file_path)
        source = File.read(file_path)
        load_string(source, source_path: file_path)
      end

      def load_string(source, source_path: nil)
        document = parse_document(source, source_path)
        op_nodes = document.definitions.grep(GraphQL::Language::Nodes::OperationDefinition)
        raise LoadError, "No GraphQL operation found#{source_label(source_path)}" if op_nodes.empty?

        op_nodes.map { |op_node| build_loaded_operation(op_node, document, source, source_path) }
      end

      private

      def parse_document(source, source_path)
        GraphQL.parse(source)
      rescue GraphQL::ParseError => e
        raise LoadError, "GraphQL syntax error#{source_label(source_path)}: #{e.message}"
      end

      def build_loaded_operation(op_node, document, source, source_path)
        metadata = extract_leading_metadata(source, op_node.line)
        op_name = op_node.name
        tool_name = metadata[:name] || underscore(op_name.to_s)
        description = metadata[:description]

        LoadedOperation.new(
          tool_name: tool_name,
          title: metadata[:title],
          operation_name: op_name,
          operation_type: op_node.operation_type.to_s,
          description: description,
          param_descriptions: metadata[:param_descriptions],
          meta: metadata[:meta],
          annotations: metadata[:annotations],
          document: document,
          operation_node: op_node,
          query_string: source,
          source_path: source_path
        )
      end

      def extract_leading_metadata(source, operation_line)
        comment_lines = collect_comment_block(source.lines, operation_line)
        state = {
          name: nil,
          title: nil,
          description_lines: [],
          param_descriptions: {},
          meta: Hash.new { |h, k| h[k] = [] },
          annotations: {}
        }

        comment_lines.each { |line| parse_comment_line(line, state) }

        {
          name: state[:name],
          title: state[:title],
          description: state[:description_lines].join("\n").strip,
          param_descriptions: state[:param_descriptions],
          meta: state[:meta].transform_values(&:dup),
          annotations: state[:annotations]
        }
      end

      def parse_comment_line(line, state)
        stripped = line.sub(/\A\s*#\s?/, "").rstrip
        match = stripped.match(/\A@(\w+)\s+(.+)\z/)
        return state[:description_lines] << stripped unless match

        apply_metadata_tag(match[1].downcase, match[2].strip, state)
      end

      def apply_metadata_tag(tag, value, state)
        case tag
        when "name" then state[:name] = value
        when "title" then state[:title] = value
        when "param" then apply_param_tag(value, state)
        when "meta" then apply_meta_tag(value, state)
        else
          state[:annotations][ANNOTATION_TAGS[tag]] = truthy?(value) if ANNOTATION_TAGS.key?(tag)
        end
      end

      def apply_param_tag(value, state)
        match = value.match(/\A\$?(\w+)\s+(.+)\z/)
        return unless match

        state[:param_descriptions][match[1]] = match[2].strip
      end

      def apply_meta_tag(value, state)
        match = value.match(/\A([\w.-]+)\s+(.+)\z/)
        return unless match

        state[:meta][match[1]] << match[2].strip
      end

      def collect_comment_block(lines, operation_line)
        idx = operation_line - 2
        collected = []

        while idx >= 0
          line = lines[idx]
          break if line.nil?

          if line.match?(/\A\s*#/)
            collected.unshift(line)
          elsif line.strip.empty? && collected.empty?
            # Skip blank lines immediately between comments and operation keyword
          else
            break
          end
          idx -= 1
        end

        collected
      end

      def truthy?(value)
        %w[true 1 yes].include?(value.downcase)
      end

      def underscore(str)
        return "" if str.empty?

        str
          .gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2')
          .gsub(/([a-z\d])([A-Z])/, '\1_\2')
          .tr("-", "_")
          .downcase
      end

      def source_label(source_path)
        source_path ? " in #{source_path}" : ""
      end
    end
  end
end
