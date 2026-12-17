# frozen_string_literal: true

module GraphQL
  module Toolbelt
    module Adapters
      module RubyLLM
        module_function

        def build_tools(toolset, context: {}, tools: nil)
          ensure_ruby_llm!
          (tools || toolset.authorized_tools(context: context)).map do |tool_def|
            build_tool(toolset, tool_def, context: context)
          end
        end

        def build_tool(toolset, tool_def, context: {})
          ensure_ruby_llm!

          klass = Class.new(::RubyLLM::Tool) do
            description tool_def.description

            if respond_to?(:params)
              params tool_def.input_schema
            elsif respond_to?(:param)
              required_keys = Array(tool_def.input_schema["required"])
              (tool_def.input_schema["properties"] || {}).each do |prop_name, prop_schema|
                param(
                  prop_name.to_sym,
                  type: (prop_schema["type"] || "string").to_sym,
                  desc: prop_schema["description"],
                  required: required_keys.include?(prop_name)
                )
              end
            end

            define_method(:name) { tool_def.name }

            define_method(:execute) do |**args|
              result = toolset.call(tool_def.name, args, context: context)
              result.to_llm_text(max_bytes: toolset.max_result_bytes)
            end
          end

          klass.new
        end

        def ensure_ruby_llm!
          return if defined?(::RubyLLM::Tool)

          require "ruby_llm"
        rescue ::LoadError
          raise AdapterNotAvailableError,
                "The 'ruby_llm' gem is required for RubyLLM adapter. Add `gem 'ruby_llm'` to your Gemfile."
        end
      end
    end
  end
end
