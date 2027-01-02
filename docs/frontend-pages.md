# Frontend Pages: SSR vs. Client

Every page component lives under `assets/js/pages/` in one of two strategy
directories:

| Directory | Rendering | Use for |
| --- | --- | --- |
| `pages/ssr/` | Server-rendered (Node), then hydrated | Public, no-auth, SEO / first-paint pages |
| `pages/client/` | Client-only (rendered in the browser) | Authenticated, interactive, heavy pages |

The strategy directory is **stripped** from the Inertia page name, so
`render_inertia(conn, "Dashboard", ssr: false)` resolves to
`pages/client/Dashboard.tsx`, and `render_inertia(conn, "Home")` resolves to
`pages/ssr/Home.tsx`.

## Why the split exists

The Inertia SSR server is a pool of Node.js workers (`Inertia.SSR`, started in
`application.ex`). Each worker loads the **entire** server bundle into its own
V8 heap. Without a split, that bundle contains every page — including
authenticated, interactive ones that drag in heavy client-only dependencies
(rich editors, charting, drag-and-drop, realtime widgets). Multiply that by the
worker count and the Node side dominates memory on a small instance, for pages
that don't even benefit from server rendering.

Server rendering earns its cost only on pages where first paint and SEO matter —
i.e. **public pages a logged-out visitor or crawler hits**. Authenticated pages
sit behind a login, aren't indexed, and are typically interactive, so rendering
them on the client is both cheaper and simpler. Hence the rule:

- **Public (no auth) page → `pages/ssr/`.** Server-rendered for fast first paint
  and crawlable HTML.
- **Authenticated page → `pages/client/`.** Kept out of the SSR bundle and
  rendered with `ssr: false` so Elixir skips the Node.js worker pool completely.

This keeps the SSR bundle small (only public pages and their dependencies),
which is the single biggest lever on the Node workers' memory footprint. The two
other levers are env vars: `SSR_POOL_SIZE` (worker count, default `2`) and
`NODE_OPTIONS=--max-old-space-size=160` (per-worker heap cap, set in the
Dockerfile).

## How it works under the hood

`build/generate-ssr-pages.cjs` scans both directories and emits two registries
(both gitignored — never edit them by hand):

- **`_pages.ts`** — the **client** manifest. Every page (ssr *and* client) as a
  lazy `() => import()` loader keyed by Inertia page name. Lazy imports let
  esbuild code-split one chunk per page, so the browser only downloads the page
  it navigates to. `app.tsx` resolves pages through this.
- **`_ssr_pages.ts`** — the **SSR** manifest. Static imports for `ssr/` pages
  only (the CJS server bundle can't do dynamic `import()`). `ssr.tsx` resolves
  server-rendered pages through this and raises on any unknown name (client-only
  controllers pass `ssr: false`, so they never invoke `ssr.tsx`).

The generator runs before both esbuild bundles in `mix assets.build` /
`assets.deploy` (the client bundle imports `_pages.ts`, the SSR bundle imports
`_ssr_pages.ts`), and a dev watcher (`build/watch-generated.cjs`) regenerates
them whenever a page file is added or removed.

The browser hydrates whenever the root container carries `data-server-rendered`
(added only when SSR actually ran). Client-only pages (`ssr: false`) and
production SSR fallbacks send an empty container with the page JSON, so the
browser mounts them fresh with `createRoot`.

## Persistent layouts

`createInertiaApp({ layout: resolveLayout })` keeps `AppLayout` and
`AuthLayout` mounted across navigations instead of remounting chrome on every
visit (`Home` uses no layout). Pages pass static or translated layout props via
`Page.layout = () => ({ title: (t) => t('...') })` — or dynamically at runtime
with `setLayoutProps(...)` — rather than wrapping their JSX in `<AppLayout>` or
`<AuthLayout>`.

## Lazy, shared, and once props

Wrap database reads, storage reads, and expensive computations in zero-argument
functions so partial reloads only run the work for requested props:

```elixir
conn
|> assign_prop(:items, fn -> Catalog.list_items(user) end)
|> render_inertia("Items", ssr: false)
```

Keep access checks outside these callbacks: a partial reload must still verify
who is asking and what they may see. Global props in `Plugs.SharedData` use
`assign_shared_prop/3` (emitting `sharedProps` metadata for Inertia v3 instant
visits), and `socket_token` is wrapped in `inertia_once/2` keyed to the active
session so it isn't re-signed on every navigation. The adapter requires Inertia
3.4 or newer; `partial_reload_test.exs` and `shared_data_test.exs` guard this
behavior. Flash is top-level `page.flash` and need not be requested as a prop.

## Adding a page

1. Decide: is it reachable without logging in? → `pages/ssr/`. Otherwise →
   `pages/client/`.
2. Drop the `.tsx` file in that directory (subfolders are fine, e.g.
   `pages/ssr/Auth/Login.tsx` → page name `Auth/Login`).
3. Render it from a controller — `render_inertia(conn, "Auth/Login")` for
   `pages/ssr/` pages, or `render_inertia(conn, "Dashboard", ssr: false)` for
   `pages/client/` pages. The strategy dir is not part of the name.

The registries regenerate automatically; you never touch `_pages.ts` or
`_ssr_pages.ts`.

## Typed routes

Use the generated `routes` helper for internal URLs. `mix routes.gen` derives
builder names from every path segment, including parameter names, so `/items`
and `/items/:id` become `routes.items()` and `routes.itemsId({ id })`. Dashes,
underscores, and dots separate words; `/calendar.ics` becomes `routes.calendarIcs()`.
Every builder accepts an optional query object.

The build and dev watcher regenerate `assets/js/routes.ts`. Run `mix routes.gen`
after changing routes, and update callers if a path's builder name changed.
`mix routes.gen --check` checks for drift without changing the file.

## Static assets in production

`mix assets.deploy` generates gzip and Brotli siblings. The endpoint serves
Brotli when the browser accepts it, with gzip and uncompressed fallbacks.
Root-level static files also need an `only_matching` prefix in the endpoint
so their digested filenames are reachable; the template includes `favicon-`
and `robots-`. Assets inside an allowed directory keep the same first path
segment and need no extra prefix.
