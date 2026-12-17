# frozen_string_literal: true

require "graphql"

module GraphQL
  module Toolbelt
    class OperationGenerator
      DEFAULT_DEPTH = 1

      def initialize(schema)
        @schema = resolve_schema(schema)
        raise ConfigurationError, "A GraphQL::Schema class must be provided" unless @schema
      end

      def generate(field_name, operation_type: :query, operation_name: nil, tool_name: nil, depth: DEFAULT_DEPTH)
        op_type = normalize_operation_type(operation_type)
        field = find_root_field(field_name, op_type)
        op_name = operation_name || camelize(field.graphql_name)

        lines = build_header_comments(field, op_type, tool_name)
        lines << build_operation_signature(op_type, op_name, field)
        lines.concat(build_root_field_call(field, depth))
        lines << "}"
        "#{lines.join("\n")}\n"
      end

      private

      def resolve_schema(schema)
        case schema
        when String, Symbol then Object.const_get(schema.to_s)
        when Proc then schema.call
        else schema
        end
      end

      def normalize_operation_type(operation_type)
        normalized = operation_type.to_s.downcase
        return normalized if %w[query mutation].include?(normalized)

        raise ArgumentError, "Unsupported operation_type '#{operation_type}' (expected :query or :mutation)"
      end

      def find_root_field(field_name, op_type)
        root_type = op_type == "mutation" ? @schema.mutation : @schema.query
        raise LoadError, "Schema #{@schema} does not define a #{op_type} root type" unless root_type

        target = field_name.to_s
        field = root_type.fields[target] || root_type.fields[lower_camelize(target)]
        return field if field

        raise UnknownToolError,
              "Field '#{field_name}' not found on #{root_type.graphql_name}. " \
              "Check camelCase/snake_case spelling or --type=#{op_type}."
      end

      def build_header_comments(field, op_type, tool_name)
        comments = []
        desc = field.description&.strip
        if desc && !desc.empty?
          desc.each_line { |line| comments << "# #{line.rstrip}" }
        else
          comments << "# Scaffolded #{op_type} tool for #{field.graphql_name}. Trim fields as needed."
        end
        comments << "# @name #{tool_name}" if tool_name && !tool_name.to_s.strip.empty?
        comments
      end

      def build_operation_signature(op_type, op_name, field)
        args = active_arguments(field)
        return "#{op_type} #{op_name} {" if args.empty?

        var_defs = args.map { |arg| format_variable_definition(arg) }
        return "#{op_type} #{op_name}(#{var_defs.join(', ')}) {" if var_defs.join(", ").length <= 72

        "#{op_type} #{op_name}(\n#{var_defs.map { |d| "  #{d}" }.join("\n")}\n) {"
      end

      def format_variable_definition(arg)
        base = "$#{arg.graphql_name}: #{arg.type.to_type_signature}"
        if arg.graphql_name == "first" && arg.type.unwrap.graphql_name == "Int" && !arg.default_value?
          "#{base} = 10"
        else
          base
        end
      end

      def build_root_field_call(field, depth)
        args = active_arguments(field)
        pairs = args.map { |a| "#{a.graphql_name}: $#{a.graphql_name}" }.join(", ")
        call_prefix = args.empty? ? "  #{field.graphql_name}" : "  #{field.graphql_name}(#{pairs})"

        return_type = field.type.unwrap
        return [call_prefix] if leaf_type?(return_type)

        ["#{call_prefix} {"] + build_selection_lines(return_type, depth: depth, indent: 4, visited: Set.new) + ["  }"]
      end

      def build_selection_lines(gql_type, depth:, indent:, visited:)
        if connection_type?(gql_type)
          build_connection_lines(gql_type, depth: depth, indent: indent, visited: visited)
        elsif abstract_type?(gql_type)
          build_abstract_lines(gql_type, depth: depth, indent: indent, visited: visited)
        else
          build_object_lines(gql_type, depth: depth, indent: indent, visited: visited)
        end
      end

      def build_connection_lines(conn_type, depth:, indent:, visited:)
        pad = " " * indent
        lines = build_connection_items(conn_type, depth: depth, indent: indent, visited: visited)
        if conn_type.fields.key?("pageInfo")
          lines.push("#{pad}pageInfo {", "#{pad}  hasNextPage", "#{pad}  endCursor", "#{pad}}")
        end
        lines
      end

      def build_connection_items(conn_type, depth:, indent:, visited:)
        pad = " " * indent
        if (nodes_field = conn_type.fields["nodes"])
          sub = build_selection_lines(nodes_field.type.unwrap, depth: depth, indent: indent + 2, visited: visited)
          ["#{pad}nodes {"] + sub + ["#{pad}}"]
        elsif (edges_field = conn_type.fields["edges"])
          build_edges_lines(edges_field.type.unwrap, depth: depth, indent: indent, visited: visited)
        else
          []
        end
      end

      def build_edges_lines(edge_type, depth:, indent:, visited:)
        pad = " " * indent
        lines = ["#{pad}edges {"]
        lines << "#{pad}  cursor" if edge_type.fields.key?("cursor")
        if (node_field = edge_type.fields["node"])
          sub = build_selection_lines(node_field.type.unwrap, depth: depth, indent: indent + 4, visited: visited)
          lines.concat(["#{pad}  node {"] + sub + ["#{pad}  }"])
        end
        lines << "#{pad}}"
      end

      def build_abstract_lines(abstract_type, depth:, indent:, visited:)
        pad = " " * indent
        lines = ["#{pad}__typename"]
        return lines if depth <= 0

        @schema.possible_types(abstract_type).each do |concrete|
          next if visited.include?(concrete.graphql_name)

          sub = build_object_lines(concrete, depth: depth, indent: indent + 2, visited: visited)
          lines.concat(["#{pad}... on #{concrete.graphql_name} {"] + sub + ["#{pad}}"]) unless sub.empty?
        end
        lines
      end

      def build_object_lines(obj_type, depth:, indent:, visited:)
        pad = " " * indent
        next_visited = visited + [obj_type.graphql_name]
        leaf_fields, composite_fields = selectable_fields(obj_type).partition { |f| leaf_type?(f.type.unwrap) }
        lines = leaf_fields.map { |f| "#{pad}#{f.graphql_name}" }

        if depth > 1
          composite_fields.each do |field|
            child_type = field.type.unwrap
            next if next_visited.include?(child_type.graphql_name)

            sub = build_selection_lines(child_type, depth: depth - 1, indent: indent + 2, visited: next_visited)
            lines.concat(["#{pad}#{field.graphql_name} {"] + sub + ["#{pad}}"]) unless sub.empty?
          end
        end

        lines << "#{pad}__typename" if lines.empty?
        lines
      end

      def active_arguments(field) = field.arguments.values.reject(&:deprecation_reason)

      def selectable_fields(obj_type)
        obj_type.fields.values.reject do |f|
          f.deprecation_reason || f.graphql_name.start_with?("__") || requires_arguments?(f)
        end
      end

      def requires_arguments?(field)
        field.arguments.values.any? { |arg| arg.type.kind.non_null? && !arg.default_value? }
      end

      def connection_type?(gql_type)
        gql_type.kind.object? && gql_type.fields.key?("pageInfo") &&
          (gql_type.fields.key?("nodes") || gql_type.fields.key?("edges"))
      end

      def abstract_type?(gql_type) = gql_type.kind.union? || gql_type.kind.interface?
      def leaf_type?(gql_type) = gql_type.kind.scalar? || gql_type.kind.enum?

      def camelize(str)
        str.to_s.split("_").map { |p| p.empty? ? "" : "#{p[0].upcase}#{p[1..]}" }.join
      end

      def lower_camelize(str)
        camel = camelize(str)
        camel.empty? ? "" : "#{camel[0].downcase}#{camel[1..]}"
      end
    end
  end
end
