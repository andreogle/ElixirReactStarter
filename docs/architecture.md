# Architecture Map

Which module owns each cross-cutting concept, and the boundaries the tests
enforce. Change a concept in its owner; don't add a second copy elsewhere.

## Enforced boundaries

`test/architecture_test.exs` (Elixir AST) and `assets/js/architecture.test.ts`
fail the build when any of these break:

- `ElixirReactStarter.*` never references `ElixirReactStarterWeb.*` (except
  `Gettext`; `Application` is the composition root).
- Web modules reach the database only through contexts (except the
  readiness probe in `HealthController`).
- Only `LocalPath` reads the `Referer` header.
- Only `ElixirReactStarter.Locale` reads `:supported_locales` / `:default_locale`.
- Only `Email.deliver/1` calls `Mailer`.
- No `serialize*` functions or `*Serializer` / `*Props` modules; wire shapes
  live in `*_json.ex`.
- Pages and layouts render form fields through `TextField`, never raw
  `<input>` / `<label>` / `<textarea>`.

## Owners

| Concept | Owner |
| --- | --- |
| Account flows (register, confirm, reset, change email/password, delete) | `Accounts` |
| Token shapes, hashing, expiry, allowed link-token contexts | `Accounts.UserToken` |
| Session cookie, log in/out, auth gates | `UserAuth` |
| Supported / default locales | `ElixirReactStarter.Locale` |
| Request-locale resolution, `locale` cookie | `Plugs.Locale` |
| Safe redirect targets | `LocalPath` |
| User wire shape | `UserJSON` |
| Email content, delivery, sender (`:mail_from` config) | `Email` |
| Form fields (label, error, ARIA wiring) | `components/TextField.tsx` |
