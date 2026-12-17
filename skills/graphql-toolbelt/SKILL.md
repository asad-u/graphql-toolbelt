---
name: graphql-toolbelt
description: >-
  Install, scaffold, harden, validate, and audit GraphQL-backed AI tools using
  the graphql-toolbelt Ruby/Rails gem for MCP, RubyLLM, Anthropic, and OpenAI.
  Use when exposing graphql-ruby queries or mutations to AI agents, wiring
  GraphQL::Toolbelt into an existing MCP::Server or Rails Engine, or fixing
  GraphQL tool schema drift and token-cost warnings.
---

# GraphQL::Toolbelt Agent Workflow

Follow this exact procedure whenever adding or updating AI tools backed by `graphql-ruby`.

## 1. Install & Configure (if not already set up)

1. Ensure `gem "graphql-toolbelt"` is in `Gemfile` and installed (`bundle install`).
2. Run the install generator (auto-detects the GraphQL schema class):
   ```bash
   bundle exec rails generate graphql_toolbelt:install
   ```
3. Inspect `config/initializers/graphql_toolbelt.rb`:
   - Keep `config.schema` as a **String** (e.g. `"MyAppSchema"`) or `Proc`—never reference an autoloaded schema constant directly in a Rails initializer (avoids Zeitwerk boot warnings).
   - Keep `config.allow_mutations = false` unless write tools are explicitly requested; prefer `config.allowed_mutations = ["SpecificMutation"]` over enabling all mutations globally.
   - If the app already has an `MCP::Server`, configure `config.mcp_context_adapter` to map `server_context` into the exact keys the app's `GraphqlController` passes to `Schema.execute(context:)`.
   - Configure `config.authorize` so authorization runs at **both** discovery time (`tools/list`, `ruby_llm_tools`, `to_anthropic(context:)`) and execution time (`tools/call`).

## 2. Scaffold Tools From the Live Schema

Do **not** hand-type `.graphql` files from scratch. Scaffold them directly from `QueryType` or `MutationType`:

```bash
bundle exec rails generate graphql_toolbelt:tool <field_name>
bundle exec rails generate graphql_toolbelt:tool <field_name> --depth=2
bundle exec rails generate graphql_toolbelt:tool <mutation_name> --type=mutation --tool-name=<custom_name>
```

## 3. Curate & Harden Each `.graphql` File

Immediately edit the scaffolded `.graphql` file before validating:

1. **Trim fields:** Remove sensitive/PII fields (`password*`, `*Token`, `private*`, `ssn`), internal fields, and heavy serialized blobs (`*Json`, `*Html`, `rawBody`) that bloat LLM context windows.
2. **Trim dangerous arguments:** Remove bypass flags like `$disablePagination`, `$withoutPagination`, or admin-only filters that AI agents should not control. Hardcode safe defaults (e.g. `$first: Int = 10`) on list/connection queries.
3. **Hand-pick nested InputObject fields when needed:** If a GraphQL `InputObject` has many internal fields, expose only safe scalar variables and pass a GraphQL input literal:
   ```graphql
   query SearchOrders($status: OrderStatus, $first: Int = 10) {
     orders(filters: { status: $status }, first: $first) { ... }
   }
   ```
4. **Add rich LLM & policy metadata in leading `#` comments:**
   - Clear 1–2 sentence description
   - `# @title Human-Friendly Title` (shown in MCP clients)
   - `# @param varName Concise description` for every top-level scalar variable
   - `# @meta resource ModelName` and `# @meta ability action:ModelName` (repeatable) if `config.authorize` checks policy metadata

## 4. Run the Self-Check Loop (Required)

Run both machine-readable JSON checks and resolve every error and warning:

```bash
FORMAT=json bundle exec rake graphql_toolbelt:validate
FORMAT=json bundle exec rake graphql_toolbelt:audit
```

- If `validate` reports errors (`"valid": false`), fix the `.graphql` operation and re-run until `"valid": true`.
- If `audit` reports warnings (`"clean": false`) — such as `sensitive_field`, `heavy_field`, `dangerous_argument`, `unbounded_connection`, or `tool_token_budget` — refine the `.graphql` file and re-run until clean (or intentionally justified).

## 5. Wire Into the App & Verify Specs

- **Existing `MCP::Server`:** Merge `GraphQL::Toolbelt.mcp_tools(server_context: server_context)` into `MCP::Server.new(tools: existing_tools + toolbelt_tools, ...)`.
- **Greenfield MCP server:** Mount `GraphQL::Toolbelt::Engine` in `config/routes.rb` (`mount GraphQL::Toolbelt::Engine, at: "/mcp"`).
- **In-app `RubyLLM` agent:** Pass `GraphQL::Toolbelt.ruby_llm_tools(context: ...)` to `.with_tools(...)`.
- **RSpec CI check:** Ensure `spec/graphql/toolbelt_spec.rb` passes (`expect(MyAppSchema).to have_valid_toolbelt_operations(...)`).
