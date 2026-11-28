# Governance Progress Log

Branch: `andre/architecture-governance`. One entry per round. Each round
ends with `mix precommit` green and its own commit.

## Baseline (2026-11-28)

- `mix precommit`: green. 250 ExUnit tests (15 doctests), 11 node unit tests,
  Biome strict, tsc, credo strict + ExSlop, `i18n.check`, `routes.gen --check`.
- Scan covered: every module under `lib/`, `assets/js/`, `assets/build/`,
  config, CI workflow, scripts, test support. Findings in `TASKS.md`.
- Overall: low entropy. The template already enforces most rules (Biome
  `preset: all`, credo strict, generated routes and page registries, i18n
  parity). Remaining entropy is concentrated in cross-cutting concepts that
  are spread over several modules (locale, safe redirects, session key) and
  in repeated form markup on the frontend.
