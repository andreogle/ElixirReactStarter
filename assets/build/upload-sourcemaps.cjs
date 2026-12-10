'use strict';
// Uploads the built browser source maps to Sentry, then deletes every
// `.map` file so they're never digested by `phx.digest` or served by
// Plug.Static (publishing them would leak source). `sourcemaps inject`
// stamps a debug ID into each .js and its .map, so Sentry pairs minified
// frames with the original source regardless of the later phx.digest rename.
//
// Runs inside `mix assets.deploy`, after the minified esbuild build and
// before `phx.digest`.
//
// Resilience: the upload is best-effort. If credentials are missing it's
// skipped, and if the upload errors it warns but does NOT fail the build —
// a source-map hiccup shouldn't block a deploy (the app ships fine, you
// just get minified stack traces). Either way the `.map` files are removed
// so they never reach the served bundle.

const fs = require('node:fs');
const path = require('node:path');
const { createSentrySDK } = require('@sentry/cli');

const DEFAULT_ASSETS_DIR = path.join(__dirname, '..', '..', 'priv', 'static', 'assets');

async function uploadSourceMaps({ assetsDir, authToken, org, project, release, env }) {
  // Given an org and project, the SDK limits its session to that one project
  // and refuses org-level endpoints itself, before any request leaves. The
  // upload assembles its bundle at organizations/:org/artifactbundle/assemble/,
  // so the limit has to be off. The token's own scopes still apply.
  const sentry = createSentrySDK({ token: authToken, org, project, limitToTarget: false, env });

  // Inject must run before upload: it stamps a debug ID into each .js and
  // its .map so Sentry can pair minified frames with the original source.
  await sentry.sourcemap.inject({ directory: assetsDir });

  const uploadParams = release ? { directory: assetsDir, release } : { directory: assetsDir };
  await sentry.sourcemap.upload(uploadParams);
}

function deleteSourceMaps(dir) {
  let deleted = 0;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      deleted += deleteSourceMaps(full);
    } else if (entry.name.endsWith('.map')) {
      fs.rmSync(full);
      deleted += 1;
    }
  }
  return deleted;
}

async function main(options = {}) {
  const env = options.env || process.env;
  const assetsDir = options.assetsDir || DEFAULT_ASSETS_DIR;
  const authToken = env.SENTRY_AUTH_TOKEN;
  const org = env.SENTRY_ORG;
  const project = env.SENTRY_PROJECT;
  // Tag the upload with the deploy's commit SHA (Render's RENDER_GIT_COMMIT)
  // so it matches the release runtime events report. Source maps still
  // resolve without it — the injected debug IDs are what Sentry matches on.
  const release = env.SENTRY_RELEASE || env.RENDER_GIT_COMMIT;
  const stdout = options.stdout || process.stdout;
  const stderr = options.stderr || process.stderr;

  if (authToken && org && project) {
    // Build scripts run outside the app's `go()` convention; a try/catch at
    // this top-level boundary keeps an upload failure from failing the build.
    try {
      await uploadSourceMaps({ assetsDir, authToken, org, project, release, env });
      stdout.write('sentry: uploaded source maps\n');
    } catch (error) {
      stderr.write(
        `sentry: source map upload failed (continuing): ${error instanceof Error ? error.message : String(error)}\n`
      );
    }
  } else {
    stdout.write('sentry: SENTRY_AUTH_TOKEN/ORG/PROJECT not set — skipping source map upload\n');
  }

  // Always remove the .map files so they're never digested or served,
  // whether the upload ran, was skipped, or failed.
  const deleted = deleteSourceMaps(assetsDir);
  stdout.write(`sentry: removed ${deleted} .map file(s) from the served bundle\n`);
}

if (require.main === module) {
  main();
}

module.exports = { deleteSourceMaps, main, uploadSourceMaps };
