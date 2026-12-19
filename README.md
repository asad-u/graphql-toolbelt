# GraphQL::Toolbelt

[![Gem Version](https://badge.fury.io/rb/graphql-toolbelt.svg)](https://rubygems.org/gems/graphql-toolbelt)
[![CI](https://github.com/asad-u/graphql-toolbelt/actions/workflows/ci.yml/badge.svg)](https://github.com/asad-u/graphql-toolbelt/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE.txt)

Turn curated `.graphql` operation files in your Ruby / Rails app into **schema-validated, strictly typed AI tools** for:

- **MCP servers** (via the official `mcp` Ruby SDK — drop into an existing `MCP::Server` or mount the built-in Rails Engine)
- **In-app AI agents** (via `ruby_llm`)
- **Direct LLM APIs** (Anthropic Claude & OpenAI tool JSON schemas — zero extra dependencies)

## Why `GraphQL::Toolbelt`?

| Approach | Selection sets & Relay connections | Auth & dataloaders | Maintenance & CI safety | Targets |
| :--- | :--- | :--- | :--- | :--- |
| **Raw schema auto-mapping** | Struggles with nested graphs, cycles, and token bloat | Coarse-grained; risks exposing heavy/internal fields | Silent runtime drift when schema changes | MCP only |
| **Hand-written MCP tools** | Manual serializers per resource | Re-implements scopes, filters, and pagination | High boilerplate across dozens of tools | MCP only |
| **`GraphQL::Toolbelt`** | Exact, bounded `.graphql` selection sets (scaffolded in 1 command) | Reuses your existing GraphQL resolvers + `config.authorize` at discovery & execution | `have_valid_toolbelt_operations` catches schema drift in CI | **MCP, `RubyLLM`, Anthropic & OpenAI** |

## Installation

Add to your `Gemfile`:

```ruby
gem "graphql-toolbelt"

# Optional adapters (add whichever you use):
# gem "ruby_llm"
# gem "mcp"
```

## Quick Start

### 1. Run the Rails install generator

Auto-detects your GraphQL schema class, creates a Zeitwerk-safe initializer, `app/graphql/tools/`, and an RSpec schema-drift spec:

```bash
bundle exec rails generate graphql_toolbelt:install
```

### 2. Scaffold a `.graphql` tool directly from your schema

Instead of hand-writing `.graphql` files, scaffold them from any query or mutation field and trim the fields you don't want exposed to AI:

```bash
bundle exec rails generate graphql_toolbelt:tool orders
bundle exec rails generate graphql_toolbelt:tool order --depth=2
bundle exec rails generate graphql_toolbelt:tool update_order_status --type=mutation
```

Or write `app/graphql/tools/get_order.graphql` directly:

```graphql
# Fetch a single order by ID.
# @title Get Order
# @name get_order
# @param id Order numeric ID or UUID.
# @meta resource Order
# @meta ability read:Order
query GetOrder($id: ID!) {
  order(id: $id) {
    id
    number
    status
    totalCents
  }
}
```

Supported leading `#` comment tags:
- `# @name custom_tool_name` — override the snake_cased tool name
- `# @title Human Title` — display title for MCP clients (Claude Desktop / Cursor)
- `# @param varName Description text` — adds a description to top-level GraphQL variables in the compiled JSON Schema
- `# @meta key value` — arbitrary metadata (repeatable, e.g. multiple `# @meta ability ...` lines) accessible via `tool_def.meta_value(key)` and `tool_def.meta_values(key)`
- `# @read_only true|false`, `# @destructive true|false`, `# @idempotent true|false`, `# @open_world true|false` — MCP tool annotation hints

### 3. Configure `GraphQL::Toolbelt` & Authorization

`config/initializers/graphql_toolbelt.rb` (pass a String or Proc for Zeitwerk safety during Rails boot):

```ruby
GraphQL::Toolbelt.configure do |config|
  config.schema = "MyAppSchema"
  config.tools_path = Rails.root.join("app/graphql/tools")
  config.allow_mutations = false # opt-in only, or use config.allowed_mutations = ["UpdateOrderStatus"]
  config.max_depth = 10
  config.max_complexity = 200
  config.max_result_bytes = 100_000

  # Translate an existing MCP server's server_context into GraphQL context:
  config.mcp_context_adapter = lambda do |server_context|
    user = server_context[:auth_context]&.acting_user
    { current_resource: user, auth_context: server_context[:auth_context], host: server_context[:host] }
  end

  # Runs at BOTH discovery time (tools/list, ruby_llm_tools) and execution time (tools/call):
  config.authorize = lambda do |tool_def, context|
    user = context[:current_resource]
    return false unless user

    tool_def.meta_values("ability").all? do |rule|
      action, resource_name = rule.split(":", 2)
      Ability.new(user).can?(action.to_sym, resource_name.constantize)
    end
  end

  # Optional around hook for audit logging, Current.set, transactions, or Sentry:
  # config.around_execute = ->(tool_def, variables, context, &run) { run.call }
end
```

### 4. Use the same tools anywhere

#### Option A: Drop into an existing `MCP::Server` (alongside hand-written `MCP::Tool`s)

```ruby
tools = existing_mcp_tools + GraphQL::Toolbelt.mcp_tools(server_context: server_context)
MCP::Server.new(name: "my_app", version: "1.0.0", tools: tools, server_context: server_context)
```

#### Option B: Mount the built-in Rails MCP Engine (`/mcp`)

```ruby
# config/routes.rb
Rails.application.routes.draw do
  mount GraphQL::Toolbelt::Engine, at: "/mcp"
end
```

#### Option C: In-app `RubyLLM` / Claude agent (no MCP server required)

```ruby
tools = GraphQL::Toolbelt.ruby_llm_tools(context: { current_resource: current_user })
response = RubyLLM.chat(model: "claude-sonnet-4-5")
                  .with_tools(*tools)
                  .ask("List our recent pending orders")
```

#### Option D: Direct Anthropic / OpenAI SDKs (zero extra gems)

```ruby
anthropic_tools = GraphQL::Toolbelt.to_anthropic(context: { current_resource: current_user })
openai_tools    = GraphQL::Toolbelt.to_openai(context: { current_resource: current_user })

result = GraphQL::Toolbelt.call(
  "get_order",
  { "id" => "42" },
  context: { current_resource: current_user }
)

result.success?     # => true
result.data         # => { "order" => { ... } }
result.to_llm_text  # => JSON string (respects max_result_bytes)
```

### 5. Catch schema drift in RSpec & CI

```ruby
# spec/graphql/toolbelt_spec.rb
require "graphql/toolbelt/rspec"

RSpec.describe MyAppSchema do
  it "keeps all AI GraphQL operations valid against the schema" do
    expect(described_class).to have_valid_toolbelt_operations(
      Rails.root.join("app/graphql/tools")
    )
  end
end
```

Or run the bundled Rake tasks (supports `FORMAT=json` for coding agents & CI):

```bash
bundle exec rake graphql_toolbelt:validate
FORMAT=json bundle exec rake graphql_toolbelt:validate

bundle exec rake graphql_toolbelt:audit
FORMAT=json STRICT=true bundle exec rake graphql_toolbelt:audit
```

## Built for AI Coding Agents

`graphql-toolbelt` ships ready for Claude Code, Cursor, Antigravity, and Codex:

- **`llms.txt`:** Point any coding agent at this repo so it understands the setup, `.graphql` comment tags, and validation loop immediately.
- **Bundled Agent Skill (`SKILL.md`):** Install directly into your Rails app so coding agents automatically scaffold tools, strip PII/blob fields, and run the JSON `validate` + `audit` loop until clean:
  ```bash
  bundle exec rails generate graphql_toolbelt:skill                # .agents/skills/graphql-toolbelt/SKILL.md
  bundle exec rails generate graphql_toolbelt:skill --target=claude # .claude/skills/graphql-toolbelt/SKILL.md
  bundle exec rails generate graphql_toolbelt:skill --target=both
  ```
- **Dev-Time Stdio MCP Server (`graphql-toolbelt-mcp`):** Zero-dependency stdio MCP server that lets Claude Code, Cursor, or Antigravity explore your GraphQL schema (`search_schema_fields`, `inspect_schema_type`), scaffold `.graphql` tools (`scaffold_tool`), and run validation + auditing (`validate_and_audit_tools`) without grepping through `app/graphql/`:
  ```json
  {
    "mcpServers": {
      "graphql-toolbelt": {
        "command": "bundle",
        "args": ["exec", "graphql-toolbelt-mcp"]
      }
    }
  }
  ```

## Examples

Try `graphql-toolbelt` in 10 seconds with zero database setup—see [examples/README.md](examples/README.md):

```bash
bundle exec ruby examples/basic_ruby.rb
```

## Development

```bash
bundle exec rspec
bundle exec rubocop
```

## License

MIT
