# Architecture Map

Which module owns each cross-cutting concept, and the boundaries the tests
enforce. Change a concept in its owner; don't add a second copy elsewhere.

## Enforced boundaries

Each rule fails the build when broken.

`test/architecture_test.exs` (Elixir source AST):

- `ElixirReactStarter.*` never references `ElixirReactStarterWeb.*` (except
  `Gettext`; `Application` is the composition root).
- Web modules reach the database only through contexts (except the
  readiness probe in `HealthController`).
- Only `LocalPath` reads the `Referer` header.
- Only `ElixirReactStarter.Locale` reads `:supported_locales` / `:default_locale`.
- Only `Email.deliver/1` calls `Mailer`.
- No `serialize*` functions or `*Serializer` / `*Props` modules; wire shapes
  live in `*_json.ex`.

`assets/biome.jsonc`:

- Pages and layouts render form fields through `TextField`, never raw
  `<input>` / `<label>` / `<textarea>` (`noRestrictedElements`).
- No `@heroicons/react` or `@radix-ui/themes`; `Link` comes from
  `components/Link` (`noRestrictedImports`).

`assets/js/architecture.test.ts` (rules Biome can't express):

- No raw `try`/`.catch(` outside `result.ts`; use `go()` / `goSync()`.
- No string-literal internal URLs in `href`, `action`, router or `fetch`
  calls; use `routes.ts`.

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
