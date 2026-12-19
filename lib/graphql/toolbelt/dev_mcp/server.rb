# frozen_string_literal: true

require "json"
require_relative "tools"

module GraphQL
  module Toolbelt
    module DevMCP
      class Server
        PROTOCOL_VERSION = "2025-03-26"
        SERVER_NAME = "graphql-toolbelt-dev"

        def initialize(tools:)
          @tools = tools
        end

        def self.from_configuration(config = GraphQL::Toolbelt.configuration)
          tools = Tools.new(
            schema: config.resolved_schema,
            tools_path: config.tools_path,
            allow_mutations: config.allow_mutations,
            allowed_mutations: config.allowed_mutations
          )
          new(tools: tools)
        end

        def run_stdio(input: $stdin, output: $stdout)
          output.sync = true
          input.each_line do |line|
            stripped = line.strip
            next if stripped.empty?

            response = handle_json(stripped)
            next if response.nil?

            output.puts(response)
          end
        end

        def handle_json(raw_json)
          payload = JSON.parse(raw_json)
          return nil unless payload.is_a?(Hash)

          response = dispatch(payload)
          response.nil? ? nil : JSON.generate(response)
        rescue JSON::ParserError
          JSON.generate(error_response(nil, -32_700, "Parse error: invalid JSON"))
        end

        private

        def dispatch(payload)
          id = payload["id"]
          method_name = payload["method"].to_s
          params = payload["params"] || {}

          return nil if notification?(payload)

          case method_name
          when "initialize" then initialize_response(id)
          when "ping" then ok_response(id, {})
          when "tools/list" then ok_response(id, { "tools" => @tools.definitions })
          when "tools/call" then handle_tool_call(id, params)
          else error_response(id, -32_601, "Method not found: #{method_name}")
          end
        end

        def notification?(payload)
          !payload.key?("id")
        end

        def initialize_response(id)
          ok_response(id, {
                        "protocolVersion" => PROTOCOL_VERSION,
                        "capabilities" => { "tools" => {} },
                        "serverInfo" => {
                          "name" => SERVER_NAME,
                          "version" => GraphQL::Toolbelt::VERSION
                        }
                      })
        end

        def handle_tool_call(id, params)
          tool_name = params["name"].to_s
          arguments = params["arguments"] || {}
          data = @tools.call(tool_name, arguments)

          ok_response(id, {
                        "content" => [{ "type" => "text", "text" => JSON.generate(data) }],
                        "isError" => false
                      })
        rescue StandardError => e
          ok_response(id, {
                        "content" => [{ "type" => "text", "text" => JSON.generate({ "error" => e.message }) }],
                        "isError" => true
                      })
        end

        def ok_response(id, result)
          { "jsonrpc" => "2.0", "id" => id, "result" => result }
        end

        def error_response(id, code, message)
          { "jsonrpc" => "2.0", "id" => id, "error" => { "code" => code, "message" => message } }
        end
      end
    end
  end
end
