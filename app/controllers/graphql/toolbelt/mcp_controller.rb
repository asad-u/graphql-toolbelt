# frozen_string_literal: true

require "json"
require "action_controller/api"

module GraphQL
  module Toolbelt
    class McpController < ::ActionController::API
      before_action :authenticate_request!

      def create
        raw_body = request.raw_post.to_s
        return render_parse_error unless valid_json?(raw_body)

        context = build_graphql_context
        server = GraphQL::Toolbelt.mcp_server(server_context: context)
        response_payload = server.handle_json(raw_body)

        if response_payload.nil? || response_payload.to_s.strip.empty?
          head :accepted
        elsif response_payload.is_a?(String)
          render plain: response_payload, content_type: "application/json", status: :ok
        else
          render json: response_payload, status: :ok
        end
      end

      def method_not_allowed
        response.set_header("Allow", "POST, DELETE")
        render json: {
          jsonrpc: "2.0",
          id: nil,
          error: { code: -32_000, message: "Method Not Allowed: use POST for stateless MCP JSON-RPC requests" }
        }, status: :method_not_allowed
      end

      def session_ended
        head :no_content
      end

      private

      def authenticate_request!
        authenticator = GraphQL::Toolbelt.configuration.authenticate
        return unless authenticator

        return if authenticator.call(request)

        render json: { error: "Unauthorized" }, status: :unauthorized
      end

      def build_graphql_context
        builder = GraphQL::Toolbelt.configuration.context_builder
        builder ? (builder.call(request) || {}) : {}
      end

      def valid_json?(raw_body)
        return false if raw_body.strip.empty?

        JSON.parse(raw_body)
        true
      rescue JSON::ParserError
        false
      end

      def render_parse_error
        render json: {
          jsonrpc: "2.0",
          id: nil,
          error: { code: -32_700, message: "Parse error: request body must be valid JSON" }
        }, status: :bad_request
      end
    end
  end
end
