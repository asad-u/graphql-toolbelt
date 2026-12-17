# frozen_string_literal: true

module GraphQL
  module Toolbelt
    class Toolset
      attr_reader :schema, :tools_path, :max_result_bytes

      def initialize(
        schema:,
        tools_path: nil,
        operations: nil,
        allow_mutations: false,
        allowed_mutations: [],
        max_depth: nil,
        max_complexity: nil,
        max_result_bytes: Configuration::DEFAULT_MAX_RESULT_BYTES,
        mcp_context_adapter: nil,
        authorize: nil,
        around_execute: nil,
        validate: true
      )
        @schema = resolve_schema(schema)
        raise ConfigurationError, "A GraphQL::Schema class must be provided" unless @schema

        @tools_path = tools_path
        @max_result_bytes = max_result_bytes
        @mcp_context_adapter = mcp_context_adapter
        @authorize = authorize
        build_components(allow_mutations, allowed_mutations, max_depth, max_complexity, around_execute)

        @loaded_operations = load_initial_operations(tools_path, operations)
        @tools_by_name = {}
        return unless validate

        validate!
        compile_all!
      end

      def self.from_configuration(config, validate: true)
        new(
          schema: config.resolved_schema,
          tools_path: config.tools_path,
          allow_mutations: config.allow_mutations,
          allowed_mutations: config.allowed_mutations,
          max_depth: config.max_depth,
          max_complexity: config.max_complexity,
          max_result_bytes: config.max_result_bytes,
          mcp_context_adapter: config.mcp_context_adapter,
          authorize: config.authorize,
          around_execute: config.around_execute,
          validate: validate
        )
      end

      def tools
        compile_all! if @tools_by_name.empty? && !@loaded_operations.empty?
        @tools_by_name.values
      end

      def authorized_tools(context: {})
        return tools unless @authorize

        normalized_ctx = context || {}
        tools.select { |tool_def| @authorize.call(tool_def, normalized_ctx) }
      end

      def tool_names = tools.map(&:name)
      def validation_errors = @validator.validate_all(@loaded_operations)
      def valid? = validation_errors.empty?
      def validate! = @validator.validate_all!(@loaded_operations)
      def audit(**) = Auditor.new(**).audit(tools)

      def find(name)
        tools
        @tools_by_name[name.to_s]
      end
      alias [] find

      def fetch(name)
        find(name) || raise(UnknownToolError, "Unknown GraphQL tool '#{name}'. Available: #{tool_names.join(', ')}")
      end

      def call(tool_name, variables = {}, context: {})
        tool = fetch(tool_name)
        @executor.execute(tool, variables: variables, context: context)
      end

      def to_anthropic(context: nil)
        Adapters::JsonSchema.to_anthropic(context.nil? ? tools : authorized_tools(context: context))
      end

      def to_openai(context: nil)
        Adapters::JsonSchema.to_openai(context.nil? ? tools : authorized_tools(context: context))
      end

      def ruby_llm_tools(context: {})
        Adapters::RubyLLM.build_tools(self, context: context, tools: authorized_tools(context: context))
      end

      def mcp_tools(only: nil, except: nil, filter: nil, context: nil, server_context: nil, context_adapter: nil)
        adapter = context_adapter || @mcp_context_adapter
        resolved_ctx = resolve_discovery_context(context, server_context, adapter)
        selected = select_tools(only: only, except: except, filter: filter, context: resolved_ctx)
        Adapters::MCP.build_tools(self, tools: selected, context_adapter: adapter)
      end

      def mcp_server(name: nil, version: nil, server_context: {}, only: nil, except: nil, filter: nil,
                     context_adapter: nil)
        adapter = context_adapter || @mcp_context_adapter
        resolved_ctx = resolve_discovery_context(nil, server_context, adapter)
        selected = select_tools(only: only, except: except, filter: filter, context: resolved_ctx)
        Adapters::MCP.build_server(
          self,
          tools: selected,
          name: name || GraphQL::Toolbelt.configuration.server_name,
          version: version || GraphQL::Toolbelt.configuration.server_version,
          server_context: server_context,
          context_adapter: adapter
        )
      end

      private

      def resolve_discovery_context(context, server_context, adapter)
        return context unless context.nil?
        return nil if server_context.nil?

        adapter ? (adapter.call(server_context) || {}) : server_context
      end

      def select_tools(only: nil, except: nil, filter: nil, context: nil)
        list = context.nil? ? tools : authorized_tools(context: context)
        list = filter_by_names(list, only, keep: true)
        list = filter_by_names(list, except, keep: false)
        filter ? list.select(&filter) : list
      end

      def filter_by_names(list, names, keep:)
        return list unless names

        set = Array(names).map(&:to_s)
        list.select { |t| (set.include?(t.name) || set.include?(t.operation_name)) == keep }
      end

      def build_components(allow_mutations, allowed_mutations, max_depth, max_complexity, around_execute)
        normalized_mutations = allowed_mutations.map(&:to_s)
        @loader = Loader.new
        @validator = Validator.new(
          schema: @schema, allow_mutations: allow_mutations, allowed_mutations: normalized_mutations
        )
        @compiler = SchemaCompiler.new(@schema)
        @executor = Executor.new(
          schema: @schema, allow_mutations: allow_mutations, allowed_mutations: normalized_mutations,
          max_depth: max_depth, max_complexity: max_complexity, max_result_bytes: @max_result_bytes,
          authorize: @authorize, around_execute: around_execute
        )
      end

      def resolve_schema(schema)
        case schema
        when String, Symbol then Object.const_get(schema.to_s)
        when Proc then schema.call
        else schema
        end
      end

      def load_initial_operations(tools_path, operations)
        loaded = []
        loaded.concat(@loader.load_directory(tools_path)) if tools_path
        Array(operations).each { |source| loaded.concat(@loader.load_string(source)) }
        loaded
      end

      def compile_all!
        @tools_by_name = @loaded_operations.each_with_object({}) do |op, acc|
          definition = ToolDefinition.new(
            name: op.tool_name, title: op.title, operation_name: op.operation_name,
            operation_type: op.operation_type, description: op.description,
            param_descriptions: op.param_descriptions, meta: op.meta,
            document: op.document, query_string: op.query_string,
            input_schema: @compiler.compile(op.operation_node, param_descriptions: op.param_descriptions),
            annotations: op.annotations, source_path: op.source_path
          )
          acc[definition.name] = definition
        end
      end
    end
  end
end
