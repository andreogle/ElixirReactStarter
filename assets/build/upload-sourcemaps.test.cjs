// biome-ignore-all lint/style/noDoneCallback: node:test passes a TestContext, not a done callback.
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { createSentrySDK } = require('@sentry/cli');
const { main } = require('./upload-sourcemaps.cjs');

function writeBundle(dir, name) {
  const jsFile = `${name}.js`;
  const mapFile = `${jsFile}.map`;
  fs.writeFileSync(path.join(dir, jsFile), `console.log('${name}');\n//# sourceMappingURL=${mapFile}\n`);
  fs.writeFileSync(
    path.join(dir, mapFile),
    JSON.stringify({ version: 3, file: jsFile, sources: [`${name}.ts`], names: [], mappings: 'AAAA' })
  );
}

function makeAssetsDir(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'sentry-sourcemaps-test-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const chunksDir = path.join(dir, 'chunks');
  fs.mkdirSync(chunksDir, { recursive: true });
  writeBundle(dir, 'app');
  writeBundle(chunksDir, 'chunk');
  return dir;
}

function captureStream() {
  const chunks = [];
  return {
    write(chunk) {
      chunks.push(chunk);
    },
    output() {
      return chunks.join('');
    },
  };
}

test('skips upload when credentials are missing and removes .map files', async (t) => {
  const assetsDir = makeAssetsDir(t);
  const stdout = captureStream();
  const stderr = captureStream();

  await main({ assetsDir, env: {}, stdout, stderr });

  assert.match(stdout.output(), /skipping source map upload/u);
  assert.match(stdout.output(), /removed 2 \.map file\(s\)/u);
  assert.equal(stderr.output(), '');
  assert.equal(fs.existsSync(path.join(assetsDir, 'app.js.map')), false);
  assert.equal(fs.existsSync(path.join(assetsDir, 'chunks', 'chunk.js.map')), false);
  assert.equal(fs.existsSync(path.join(assetsDir, 'app.js')), true);
});

test('injects debug IDs via @sentry/cli v4 SDK, uploads with release, and removes .map files', async (t) => {
  const assetsDir = makeAssetsDir(t);
  const stdout = captureStream();
  const stderr = captureStream();
  const calls = { sdkOptions: null, uploadParams: null };

  function createSdk(options) {
    calls.sdkOptions = options;
    const realSdk = createSentrySDK(options);
    assert.equal(typeof realSdk.sourcemap.inject, 'function');
    assert.equal(typeof realSdk.sourcemap.upload, 'function');
    return {
      sourcemap: {
        inject: (params) => realSdk.sourcemap.inject(params),
        upload(params) {
          calls.uploadParams = params;
          return Promise.resolve();
        },
      },
    };
  }

  await main({
    assetsDir,
    env: {
      SENTRY_AUTH_TOKEN: 'test-token',
      SENTRY_ORG: 'test-org',
      SENTRY_PROJECT: 'test-project',
      RENDER_GIT_COMMIT: 'abc1234',
    },
    createSdk,
    stdout,
    stderr,
  });

  assert.deepEqual(calls.sdkOptions, { token: 'test-token', org: 'test-org', project: 'test-project' });
  assert.deepEqual(calls.uploadParams, { directory: assetsDir, release: 'abc1234' });
  assert.match(fs.readFileSync(path.join(assetsDir, 'app.js'), 'utf8'), /\/\/# debugId=/u);
  assert.match(fs.readFileSync(path.join(assetsDir, 'chunks', 'chunk.js'), 'utf8'), /\/\/# debugId=/u);
  assert.equal(fs.existsSync(path.join(assetsDir, 'app.js.map')), false);
  assert.equal(fs.existsSync(path.join(assetsDir, 'chunks', 'chunk.js.map')), false);
  assert.match(stdout.output(), /uploaded source maps/u);
  assert.equal(stderr.output(), '');
});

test('still removes .map files and does not throw when upload fails', async (t) => {
  const assetsDir = makeAssetsDir(t);
  const stdout = captureStream();
  const stderr = captureStream();

  function createSdk() {
    return {
      sourcemap: {
        inject: () => Promise.resolve(),
        upload: () => Promise.reject(new Error('network down')),
      },
    };
  }

  await main({
    assetsDir,
    env: {
      SENTRY_AUTH_TOKEN: 'test-token',
      SENTRY_ORG: 'test-org',
      SENTRY_PROJECT: 'test-project',
    },
    createSdk,
    stdout,
    stderr,
  });

  assert.match(stderr.output(), /source map upload failed \(continuing\): network down/u);
  assert.match(stdout.output(), /removed 2 \.map file\(s\)/u);
  assert.equal(fs.existsSync(path.join(assetsDir, 'app.js.map')), false);
  assert.equal(fs.existsSync(path.join(assetsDir, 'chunks', 'chunk.js.map')), false);
});
