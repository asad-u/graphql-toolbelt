# Examples

Self-contained, zero-database examples you can run directly from this repository.

## 1. Pure-Ruby Demo (Zero External Adapters)

Runs schema validation, `Auditor` token-cost & safety checks, discovery + execution authorization, Anthropic JSON Schema compilation, and GraphQL execution:

```bash
bundle exec ruby examples/basic_ruby.rb
```

## 2. Local Stdio MCP Server (Claude Desktop / Claude Code)

Requires the official `mcp` Ruby gem (`gem install mcp`):

```bash
bundle exec ruby examples/mcp_stdio_demo.rb
```

To register it in Claude Desktop or Claude Code (`mcpServers`):

```json
{
  "mcpServers": {
    "store-demo": {
      "command": "bundle",
      "args": ["exec", "ruby", "/path/to/graphql-toolbelt/examples/mcp_stdio_demo.rb"]
    }
  }
}
```
