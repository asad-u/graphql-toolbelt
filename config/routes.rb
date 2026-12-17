# frozen_string_literal: true

GraphQL::Toolbelt::Engine.routes.draw do
  post "/", to: GraphQL::Toolbelt::McpController.action(:create)
  get "/", to: GraphQL::Toolbelt::McpController.action(:method_not_allowed)
  delete "/", to: GraphQL::Toolbelt::McpController.action(:session_ended)
end
