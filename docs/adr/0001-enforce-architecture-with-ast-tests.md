# ADR 0001: Enforce architecture rules with AST-based tests

Status: accepted (2026-11-28)

## Context

The template documents its boundaries in `AGENTS.md`, but most of them are
checked only by review. Agents working in parallel reintroduce removed
patterns (a second redirect validator, a controller calling `Repo`) because
nothing fails when they do.

Options considered:

1. Custom Credo checks — idiomatic, but each rule needs a module with
   Credo's check API, and Credo runs on `lib/` with its own config surface.
2. `boundary` (hex library) — strong layering, but adds a compiler and a
   dependency for two layers.
3. One ExUnit file that parses source files and asserts rules over the AST.

## Decision

Option 3: `test/architecture_test.exs`. It runs in `mix test` (so in
`mix precommit` and CI) with no new dependency. Each rule is one test that
names its exceptions by path with the reason inline. Checks read the AST, so
comments and prose never trigger them.

Frontend rules use Biome (`assets/biome.jsonc`) where a lint rule exists, and
the node contract tests (`npm run test:unit`) where none does.

## Consequences

- Adding a rule is a few lines; removing an exception shows up in review.
- The checks are syntactic. They catch aliases and literals, not dynamic
  module references — acceptable, since the codebase never builds module
  names at runtime outside the `Context` macro.
