# frozen_string_literal: true

require "rails/engine"
require_relative "../../../../app/controllers/graphql/toolbelt/mcp_controller"

module GraphQL
  module Toolbelt
    class Engine < ::Rails::Engine
      engine_name "graphql_toolbelt"
      isolate_namespace GraphQL::Toolbelt
    end
  end
end
