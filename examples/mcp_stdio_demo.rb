#!/usr/bin/env ruby
# frozen_string_literal: true

# Run a local stdio MCP server backed by GraphQL::Toolbelt and the official `mcp` gem.
#
# Prerequisites:
#   gem install mcp
#
# Usage:
#   bundle exec ruby examples/mcp_stdio_demo.rb

require "bundler/setup"
require "graphql/toolbelt"
require "mcp"

module McpStdioDemo
  ORDERS = [
    { id: "42", number: "ORD-1042", status: "SHIPPED", total_cents: 12_500 },
    { id: "43", number: "ORD-1043", status: "PENDING", total_cents: 4_900 }
  ].freeze

  class OrderType < GraphQL::Schema::Object
    field :id, GraphQL::Types::ID, null: false
    field :number, String, null: false
    field :status, String, null: false
    field :total_cents, Integer, null: false
  end

  class QueryType < GraphQL::Schema::Object
    field :order, OrderType, null: true do
      argument :id, GraphQL::Types::ID, required: true
    end

    def order(id:)
      ORDERS.find { |item| item[:id] == id.to_s }
    end
  end

  class Schema < GraphQL::Schema
    query QueryType
  end
end

get_order_op = <<~GRAPHQL
  # Fetch an order by ID.
  # @title Get Order
  # @param id Order ID (try "42" or "43").
  query GetOrder($id: ID!) {
    order(id: $id) {
      id
      number
      status
      totalCents
    }
  }
GRAPHQL

toolset = GraphQL::Toolbelt::Toolset.new(schema: McpStdioDemo::Schema, operations: [get_order_op])
server = toolset.mcp_server(name: "store_demo", version: "1.0.0")
transport = MCP::Server::Transports::StdioTransport.new(server)
transport.open
