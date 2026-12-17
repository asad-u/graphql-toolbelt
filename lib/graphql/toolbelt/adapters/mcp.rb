# frozen_string_literal: true

module GraphQL
  module Toolbelt
    module Adapters
      module MCP
        module_function

        def build_tools(toolset, tools: nil, context_adapter: nil)
          ensure_mcp!
          (tools || toolset.tools).map do |tool_def|
            build_tool(toolset, tool_def, context_adapter: context_adapter)
          end
        end

        def build_tool(toolset, tool_def, context_adapter: nil)
          ensure_mcp!

          schema_hash = symbolize_input_schema(tool_def.input_schema)
          annotations = tool_def.annotations

          if ::MCP::Tool.respond_to?(:define)
            define_mcp_tool(toolset, tool_def, schema_hash, annotations, context_adapter)
          else
            build_tool_subclass(toolset, tool_def, schema_hash, annotations, context_adapter: context_adapter)
          end
        end

        def define_mcp_tool(toolset, tool_def, schema_hash, annotations, context_adapter)
          define_kwargs = {
            name: tool_def.name,
            description: tool_def.description,
            input_schema: schema_hash,
            annotations: annotations
          }
          define_kwargs[:title] = tool_def.title if tool_def.title && supports_title_kwarg?

          ::MCP::Tool.define(**define_kwargs) do |*positional, server_context: nil, **kwargs|
            args = positional.first.is_a?(Hash) ? positional.first.merge(kwargs) : kwargs
            GraphQL::Toolbelt::Adapters::MCP.execute_mcp_call(
              toolset, tool_def, args, server_context, context_adapter: context_adapter
            )
          end
        end

        def supports_title_kwarg?
          params = ::MCP::Tool.method(:define).parameters
          params.any? { |type, param_name| type == :keyrest || param_name == :title }
        end

        def build_server(toolset, name:, version:, server_context: {}, tools: nil, context_adapter: nil)
          ensure_mcp!
          ::MCP::Server.new(
            name: name,
            version: version,
            tools: build_tools(toolset, tools: tools, context_adapter: context_adapter),
            server_context: server_context || {}
          )
        end

        def build_tool_subclass(toolset, tool_def, schema_hash, annotations, context_adapter: nil)
          Class.new(::MCP::Tool) do
            tool_name tool_def.name if respond_to?(:tool_name)
            title tool_def.title if tool_def.title && respond_to?(:title)
            description tool_def.description if respond_to?(:description)
            input_schema(**schema_hash) if respond_to?(:input_schema)
            annotations(**annotations) if respond_to?(:annotations)

            define_singleton_method(:call) do |*positional, server_context: nil, **kwargs|
              args = positional.first.is_a?(Hash) ? positional.first.merge(kwargs) : kwargs
              GraphQL::Toolbelt::Adapters::MCP.execute_mcp_call(
                toolset, tool_def, args, server_context, context_adapter: context_adapter
              )
            end
          end
        end

        def execute_mcp_call(toolset, tool_def, args, server_context, context_adapter: nil)
          raw_context = server_context || {}
          gql_context = context_adapter ? (context_adapter.call(raw_context) || {}) : raw_context
          result = toolset.call(tool_def.name, args, context: gql_context)
          text = result.to_llm_text(max_bytes: toolset.max_result_bytes)
          ::MCP::Tool::Response.new([{ type: "text", text: text }], error: result.error?)
        end

        def symbolize_input_schema(input_schema)
          hash = {
            properties: input_schema["properties"] || {}
          }
          hash[:required] = input_schema["required"] if input_schema["required"]
          hash
        end

        def ensure_mcp!
          return if defined?(::MCP::Server) && defined?(::MCP::Tool)

          require "mcp"
        rescue ::LoadError
          raise AdapterNotAvailableError,
                "The 'mcp' gem is required for the MCP adapter. Add `gem 'mcp'` to your Gemfile."
        end
      end
    end
  end
end
