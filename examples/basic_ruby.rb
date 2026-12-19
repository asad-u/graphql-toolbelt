#!/usr/bin/env ruby
# frozen_string_literal: true

require "bundler/setup"
require "json"
require "graphql/toolbelt"

# 1. Define a minimal in-memory GraphQL schema (no database required)
module StoreDemo
  ORDERS = [
    {
      id: "42", number: "ORD-1042", status: "SHIPPED",
      total_cents: 12_500, customer: { id: "7", name: "Ada Lovelace" }
    },
    {
      id: "43", number: "ORD-1043", status: "PENDING",
      total_cents: 4_900, customer: { id: "8", name: "Grace Hopper" }
    }
  ].freeze

  class OrderStatusEnum < GraphQL::Schema::Enum
    value "PENDING"
    value "SHIPPED"
    value "CANCELLED"
  end

  class CustomerType < GraphQL::Schema::Object
    field :id, GraphQL::Types::ID, null: false
    field :name, String, null: false
  end

  class OrderType < GraphQL::Schema::Object
    field :id, GraphQL::Types::ID, null: false
    field :number, String, null: false
    field :status, OrderStatusEnum, null: false
    field :total_cents, Integer, null: false
    field :customer, CustomerType, null: false
  end

  class QueryType < GraphQL::Schema::Object
    field :order, OrderType, null: true do
      argument :id, GraphQL::Types::ID, required: true
    end

    field :orders, [OrderType], null: false do
      argument :status, OrderStatusEnum, required: false
      argument :limit, Integer, required: false, default_value: 10
    end

    def order(id:)
      ORDERS.find { |item| item[:id] == id.to_s }
    end

    def orders(status: nil, limit: 10)
      list = status ? ORDERS.select { |item| item[:status] == status } : ORDERS
      list.first(limit)
    end
  end

  class Schema < GraphQL::Schema
    query QueryType
  end
end

# 2. Define curated .graphql operations (normally stored in app/graphql/tools/*.graphql)
get_order_op = <<~GRAPHQL
  # Fetch a single order and its customer by ID.
  # @title Get Order
  # @param id Order ID.
  # @meta ability read:Order
  query GetOrder($id: ID!) {
    order(id: $id) {
      id
      number
      status
      totalCents
      customer { id name }
    }
  }
GRAPHQL

list_orders_op = <<~GRAPHQL
  # List orders, optionally filtered by status.
  # @title List Orders
  # @param status Optional order status filter.
  # @param limit Maximum number of orders to return.
  # @meta ability read:Order
  query ListOrders($status: OrderStatusEnum, $limit: Int = 10) {
    orders(status: $status, limit: $limit) {
      id
      number
      status
      totalCents
    }
  }
GRAPHQL

# 3. Build a validated Toolset with discovery + execution authorization
toolset = GraphQL::Toolbelt::Toolset.new(
  schema: StoreDemo::Schema,
  operations: [get_order_op, list_orders_op],
  authorize: ->(tool_def, ctx) { tool_def.meta_values("ability").all? { |rule| Array(ctx[:abilities]).include?(rule) } }
)

puts "=== 1. Audit Report (Token Cost & Safety) ==="
puts toolset.audit.to_text

puts "\n=== 2. Discovery-Time Authorization ==="
guest_tools = toolset.to_anthropic(context: { abilities: [] })
staff_tools = toolset.to_anthropic(context: { abilities: ["read:Order"] })
puts "Guest sees #{guest_tools.size} tool(s)"
puts "Staff sees #{staff_tools.size} tool(s): #{staff_tools.map { |t| t['name'] }.join(', ')}"

puts "\n=== 3. Compiled Anthropic Tool Schema (list_orders) ==="
puts JSON.pretty_generate(staff_tools.find { |t| t["name"] == "list_orders" })

puts "\n=== 4. Execute Tool With Authorization Context ==="
result = toolset.call("get_order", { "id" => "42" }, context: { abilities: ["read:Order"] })
puts "Authorized call (success?=#{result.success?}): #{result.to_llm_text}"

denied = toolset.call("get_order", { "id" => "42" }, context: { abilities: [] })
puts "Unauthorized call (success?=#{denied.success?}): #{denied.to_llm_text}"
