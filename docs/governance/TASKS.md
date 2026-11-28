# Governance Task Pool

Findings from the architecture scan, ranked by value. Status: `todo`,
`done` (with commit subject), `pending` (needs a product or architecture
decision — see the bottom section), `rejected` (with the reason).

## Backend

| # | Finding | Fix | Status |
| --- | --- | --- | --- |
| B1 | Three "safe redirect" implementations with different strictness: `UserAuth.local_path?/1` rejects `//`, `\`, tabs, newlines; `LocaleController.safe_referer/1` and `FallbackController.referer_path/1` only check for a leading `/` | One `ElixirReactStarterWeb.LocalPath` module; all three callers use it | done — `refactor: route every redirect check through LocalPath` |
| B2 | Locale concept spread over five modules: `:supported_locales` read by `User`, `UserAuth`, `LocaleController`; `"en"` fallback hardcoded in `SharedData`; `"locale"` cookie written by `LocaleController`, read by `UserAuth`; locale resolution lives inside the auth plug | `ElixirReactStarter.Locale` (list, default, guard) + `Plugs.Locale` (resolution, cookie) | done — `refactor: give the locale concept one owner per layer` |
| B3 | `SharedData.serialize_user/1` is an ad-hoc serializer, against the `*_json.ex` rule | `UserJSON.data/1` | done — `refactor: make UserAuth and UserJSON the only owners of session and user shape` |
| B4 | `SettingsController` writes the `"user_token"` session key itself; `UserAuth` owns it | `UserAuth.put_user_session/2`, used by `log_in_user/2`, `SettingsController`, `ConnCase` | done — same commit as B3 |
| B5 | Link-token contexts are free strings; a typo issues a token no verifier accepts. `UserToken` builds link tokens in two near-identical functions and repeats the hash 5 times | Guard contexts against a closed list; one link-token builder; one `hash/1` | done — `refactor: guard link-token contexts and build every link token one way` |
| B6 | Mail delivery: `Email.x(...) \|> Mailer.deliver()` inline in two controllers, with the "fire and forget" rule stated once in a private helper; `Email` logs "Sending …" at build time, before (and regardless of) delivery | `Email.deliver/1` wrapper owning delivery + logging | done — `refactor: send all mail through Email.deliver/1` |
| B7 | `AuthController` repeats the "invalid or expired reset link" redirect three times; `SettingsController` repeats the email-change failure redirect twice | One private helper per controller | done — same commit as B6 |
| B8 | `FallbackController` clauses for `:unauthorized`, `:bad_request`, `:not_found`, changeset have no producer in the app today | Keep: they pair with `Context`'s `*_ok` functions and are the template's documented extension point | rejected |

## Frontend

| # | Finding | Fix | Status |
| --- | --- | --- | --- |
| F1 | The label + input + error triad is hand-written 11 times across 6 pages. Errors are not linked to inputs (`aria-invalid`, `aria-describedby` missing), against the a11y rule | `components/TextField.tsx`; migrate every page; delete `components/ui.ts` | done — `refactor: build every form field with TextField` |
| F2 | `LocaleSelector` hand-rolls a `ChevronDown` SVG (lucide ships one, `AppLayout` uses it) and has an untranslated `aria-label="Change language"` | Use lucide `ChevronDown`; `t('common.changeLanguage')` | done — `refactor: translate the locale switcher and use lucide's chevron` |
| F3 | Frontend locale list exists twice: `i18n/index.ts` resources and `LocaleSelector`'s list | Leave: `i18n/index.ts` registers translations, `LocaleSelector` holds display names and flags — different data. A locale missing from either shows up at once in the UI, and `mix i18n.check` already catches locale-file drift | rejected |
| F4 | `components/syncLocale.ts` is not a component (rule: `components/` holds UI primitives) | Move to `i18n/syncLocale.ts` | done — same commit as F2 |

## Tooling / enforcement

| # | Finding | Fix | Status |
| --- | --- | --- | --- |
| T1 | Layering rules (domain never depends on web; controllers never touch `Repo`) are unwritten and unchecked | `test/architecture_test.exs` (AST-based), ADR 0001 | done — same commit as B1 |
| T2 | No machine check that pages use `TextField` instead of raw inputs | `assets/js/architecture.test.ts` | done — same commit as F1 |
| T4 | `build/watch-routes.cjs` and `build/watch-ssr-pages.cjs`: two 31-line copies of the same regenerate-on-change loop, run as two dev watcher processes | One `build/watch-generated.cjs` with a table of generators | done — `refactor: run one dev watcher for all generated frontend files` |
| T3 | No architecture map for agents to find owners of a concept | `docs/architecture.md` | done — committed with F1 |

## Pending confirmation (product / breaking decisions)

| # | Item | Why it waits |
| --- | --- | --- |
| P1 | Unused shipped code: `ElixirReactStarter.Timezones`, `components/TimezoneSelect.tsx`, `components/Select.tsx`, `components/Spinner.tsx`, `assets/js/dates.ts` have no callers | `AGENTS.md` lists `Select`/`Spinner` as shipped primitives of the template. Deleting is a product call: keep them as starter kit, or delete until a project needs them |
| P2 | SSR Sentry config (`ssr.tsx`) re-derives environment/release from env vars (`DEPLOY_ENV`, `SENTRY_RELEASE`, `RENDER_GIT_COMMIT`) with the same defaults as `config/runtime.exs` | Two runtimes (BEAM, Node) read the same env; unifying needs the Node pool to receive config from Elixir — a deploy-contract change |
| P4 | Mail sender (`{"ElixirReactStarter", "noreply@example.com"}`) is hardcoded in `Email` | Every deployment needs its own sender, and staging usually differs from prod. Moving it to config (and optionally a runtime env var) is a deploy-contract decision; `scripts/rename_project.sh` currently rewrites the name |
| P3 | `Accounts` context mixes six flows in one 340-line module | Fine at today's size. Split (e.g. `Accounts.Sessions`) only when a project adds flows; splitting now adds forwarding layers |
