# Changelog

## [0.3.0] - 2026-12-19

### Added
- **Dev-Time Stdio MCP Server (`exe/graphql-toolbelt-mcp`):** Zero-dependency stdio MCP server exposing `search_schema_fields`, `inspect_schema_type`, `scaffold_tool`, and `validate_and_audit_tools` for AI coding agents (Claude Code, Cursor, Antigravity, Codex), with stdout-safe Rails booting.
- **Runnable Examples (`examples/`):** Zero-database pure-Ruby demo (`examples/basic_ruby.rb`) and stdio MCP server example (`examples/mcp_stdio_demo.rb`).
- **Expanded CI & Automated Releases:** Added Ruby `4.0`, `GraphQL 2.0 + Rails 7.2`, and real `mcp` / `ruby_llm` adapter integration jobs to GitHub Actions, plus a RubyGems Trusted Publishing workflow (`.github/workflows/release.yml`).

## [0.2.0] - 2026-12-17

### Added
- **Agent-Ready DX:** Added `llms.txt` at the repo root and bundled `skills/graphql-toolbelt/SKILL.md` with `rails g graphql_toolbelt:skill` (`--target=agents|claude|both`) for Claude Code, Cursor, Antigravity, and Codex.
- **`GraphQL::Toolbelt::Auditor` & `rake graphql_toolbelt:audit`:** Estimates per-tool and total prompt token budgets and flags sensitive/PII fields, heavy `*Json`/`*Html` blobs, unbounded connections, dangerous pagination-bypass arguments, and missing descriptions/titles.
- **Machine-readable `FORMAT=json` Rake output** for both `graphql_toolbelt:validate` and `graphql_toolbelt:audit` (`STRICT=true` exits non-zero on audit warnings).
- **Actionable runtime truncation hints:** `Result#to_llm_text` now tells runtime LLMs which operation variables to narrow when a payload is truncated.

## [0.1.0] - 2026-12-17

### Added
- Pure-Ruby core for `GraphQL::Toolbelt`: `.graphql` operation `Loader` (with `@name`, `@title`, `@param`, `@meta`, and MCP annotation comment tags), static `Validator`, `SchemaCompiler` (with nested/recursive `InputObject` cycle protection), `Executor`, `Result`, and `Toolset`.
- First-class `authorize` hook (enforced at both discovery time and execution time), `mcp_context_adapter`, and `around_execute` middleware hook.
- Zero-dependency Anthropic & OpenAI tool exporters plus optional `RubyLLM::Tool` and official `MCP` (`mcp` gem) adapters.
- `OperationGenerator` and Rails generators (`rails g graphql_toolbelt:install`, `rails g graphql_toolbelt:tool <field>`).
- Optional Rails `Engine` (stateless Streamable HTTP `/mcp` endpoint) and `Railtie` (`rake graphql_toolbelt:validate` + dev hot-reloading).
- RSpec matcher (`have_valid_toolbelt_operations`) for CI schema-drift detection.
- GitHub Actions CI workflow (RSpec matrix across Ruby 3.2–3.4 + RuboCop).
