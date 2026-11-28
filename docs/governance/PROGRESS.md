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

## Round 2 — locale (B2)

- `ElixirReactStarter.Locale`: the only reader of `:supported_locales` and
  `:default_locale` (`supported/0`, `default/0`, guard `is_supported/1`).
  `User`, `LocaleController`, `SharedData`, root layout migrated; three
  `compile_env` copies and two hardcoded `"en"` fallbacks deleted.
- `ElixirReactStarterWeb.Plugs.Locale`: request-locale resolution moved out of
  `UserAuth` (auth plug now only does auth + Sentry user context); owns the
  `locale` cookie name and lifetime (`put_cookie/2`). Router runs it right
  after `fetch_current_user`.
- Locale precedence tests moved from `user_auth_test` to `plugs/locale_test`
  (plus a no-supported-language case and a cookie-attributes case).
- New architecture rule: only `Locale` reads the locale config keys.

## Round 3 — session key and user wire shape (B3, B4)

- `UserAuth.put_user_session/2` (renew + new token). `log_in_user/2`,
  `SettingsController.update_password/2` and `ConnCase.log_in_user/2` use it;
  the `"user_token"` key no longer appears outside `UserAuth` in `lib/` or
  test support. Controller tests still assert the literal key on purpose: it
  is a persistence contract (renaming it signs everyone out).
- `UserJSON.data/1` replaces `SharedData.serialize_user/1`. Only `data/1`
  exists: no JSON endpoint renders users, so `index/1`/`show/1` would have no
  caller (add them with the first JSON API).
- New architecture rule: no `serialize*` functions or `*Serializer`/`*Props`
  modules in the web layer.

## Round 4 — link tokens (B5)

- `UserToken.build_link_token/3` (optional `sent_to`) replaces the
  near-duplicate `build_email_change_token/2`; one private `hash/1` replaces
  five inline `:crypto.hash(:sha3_256, …)` calls. Token format, hashing and
  stored context strings are unchanged, so existing tokens stay valid.
- Context strings are now a closed list. `UserToken` guards on all three;
  `Accounts.generate_user_link_token/2` / `verify_user_link_token/2` accept
  only the two emailed contexts. A misspelt context raises
  `FunctionClauseError` instead of minting a token nothing will verify
  (regression test added).

## Round 5 — mail delivery (B6, B7)

- `Email.deliver/1` is the single path to `Mailer`: sends, logs the outcome
  with the recipient redacted, always returns `:ok` (fire-and-forget is now a
  property of the function, not a comment in one caller).
- Fixes two observability defects: the builders logged "Sending …" whether
  or not anything was sent, and delivery errors were discarded with `_ =`
  (the old comment claimed "the mailer logs failures"; Swoosh does not).
  Failures now log at error level, which the Sentry logger handler captures.
- Repeated "invalid link" redirects collapsed into one private helper per
  controller (3 → 1 in `AuthController`, 2 → 1 in `SettingsController`).
- New architecture rule: only `Email` references `Mailer`.
- Not covered by a test: the error-log branch (the Swoosh test adapter cannot
  fail a delivery).

## Round 6 — form fields (F1, T2)

- `components/TextField.tsx`: label + input + error, with `aria-invalid` and
  `aria-describedby` linking the error to its input (previously missing on
  every form, against the a11y rule), and `hideLabel` for the delete-account
  dialog. Owns the input styling; `components/ui.ts` deleted.
- Migrated all 11 fields on 6 pages (Login, Register, ForgotPassword,
  ResendConfirmation, ResetPassword, Settings). Pages no longer call `useId`.
  Every field now shows its server error; Login's password and the two
  email-only forms used to drop theirs.
- `assets/js/architecture.test.ts` (runs in `npm run test:unit`, so in
  `mix lint`): pages and layouts may not render raw `<input>`/`<label>`/`<textarea>`.
- Verified in a browser: `scripts/e2e` for login, registration, email
  confirmation, resend confirmation, reset password, change email, change
  password, delete account — 14 specs, all passing.

## Round 7 — locale switcher (F2, F4; F3 rejected)

- `LocaleSelector`: deleted its hand-rolled chevron SVG for lucide's
  `ChevronDown` (the one `AppLayout` already uses); the trigger's
  `aria-label` was hardcoded English and is now `t('common.changeLanguage')`
  (en + es keys added).
- `syncLocale.ts` moved from `components/` (UI primitives) to `i18n/`, next
  to the i18next setup it drives.
- Verified: `scripts/e2e locale` passes; `mix i18n.check` green.

## Round 8 — second scan (T4)

- Rescanned realtime, Sentry (server + client), build scripts, brand strings.
- Merged the two dev watchers into `build/watch-generated.cjs` (one process,
  one loop, a table of generators). Same generators, same triggers.
- Recorded P4 (hardcoded mail sender) as pending.
- Rejected: brand name in 6 places (`scripts/rename_project.sh` owns renames);
  `sentry-config.ts` casting `current_user` to `{ id }` (narrower than
  `CurrentUser` on purpose — Sentry must only ever see the id).

## Round 9 — independent review follow-up

An independent review of the branch found no security, session, token
compatibility or enumeration regressions. Acted on its findings:

- Architecture tests: the serializer rule now sees guarded definitions
  (`def f(x) when …`), and every glob must match files, so a rule can't pass
  vacuously after a rename or from the wrong directory.
- `TextField` merges a caller's `aria-describedby` with the error id instead
  of letting either overwrite the other.
- `Email.deliver/1` test moved to its own non-async module, since it changes
  global Logger state.
- `AGENTS.md` JSON-view rule now matches practice: `data/1` (or `data/2` with
  a viewer); `index/1`/`show/1` arrive with the first JSON endpoint.
- Already covered, no change: the `//host` referer fix has a `LocalPath`
  test and is called out in its commit message.
- Dialyzer (`mix precommit.full`, CI only) caught an over-narrow `build_link_token/3` spec added in round 4; fixed. `mix dialyzer`: 0 errors.

## Round 10 — decisions from review of the pending list

- P1 keep unused primitives; P3 keep `Accounts` whole (both closed).
- P4: the mail sender is the `:mail_from` config value (`config/config.exs`),
  read at runtime by `Email`, so any environment's config can override it.
  Test asserts every email uses it. README deployment section updated.
- P2: kept both derivations; each now points to the other (comment only).
  Pending list is empty.
