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

## Round 1 — safe redirects (B1, T1)

- Added `ElixirReactStarterWeb.LocalPath` (`local?/1`, `referer/1`). Migrated
  `UserAuth`, `LocaleController`, `FallbackController`; deleted their three
  private validators.
- Behaviour change (security fix): the two referer-based redirects used to
  accept `//host/...` paths, which made Phoenix raise (500). They now fall
  back to `/` like any other non-local referer.
- Added `test/architecture_test.exs` with three rules: domain never
  references web (except Gettext), web never touches `Repo` (except the
  readiness probe), only `LocalPath` reads `Referer`. ADR 0001.
- Verified: rules fail when their exceptions are removed. `mix precommit` green.
