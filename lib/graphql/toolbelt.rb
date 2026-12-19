# frozen_string_literal: true

require "graphql"

require_relative "toolbelt/version"
require_relative "toolbelt/errors"
require_relative "toolbelt/configuration"
require_relative "toolbelt/tool_definition"
require_relative "toolbelt/loader"
require_relative "toolbelt/validator"
require_relative "toolbelt/schema_compiler"
require_relative "toolbelt/result"
require_relative "toolbelt/executor"
require_relative "toolbelt/operation_generator"
require_relative "toolbelt/auditor"
require_relative "toolbelt/dev_mcp/server"
require_relative "toolbelt/adapters/json_schema"
require_relative "toolbelt/adapters/ruby_llm"
require_relative "toolbelt/adapters/mcp"
require_relative "toolbelt/toolset"

require_relative "toolbelt/rails/railtie" if defined?(Rails::Railtie)
require_relative "toolbelt/rails/engine" if defined?(Rails::Engine)

module GraphQL
  module Toolbelt
    class << self
      def configuration
        @configuration ||= Configuration.new
      end

      def configure
        yield(configuration)
        reset_toolset!
        configuration
      end

      def reset_configuration!
        @configuration = Configuration.new
        reset_toolset!
      end

      def reset_toolset!
        @toolset = nil
      end

      def toolset
        @toolset ||= Toolset.from_configuration(configuration)
      end

      def call(tool_name, variables = {}, context: {})
        toolset.call(tool_name, variables, context: context)
      end

      def to_anthropic(context: nil)
        toolset.to_anthropic(context: context)
      end

      def to_openai(context: nil)
        toolset.to_openai(context: context)
      end

      def ruby_llm_tools(context: {})
        toolset.ruby_llm_tools(context: context)
      end

      def mcp_tools(**)
        toolset.mcp_tools(**)
      end

      def mcp_server(**)
        toolset.mcp_server(**)
      end

      def audit(**)
        toolset.audit(**)
      end
    end
  end
end
