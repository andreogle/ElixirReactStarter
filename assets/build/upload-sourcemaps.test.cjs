// biome-ignore-all lint/style/noDoneCallback: node:test passes a TestContext, not a done callback.
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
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

function respondToFakeSentryRequest(req, res, port, failAssemble) {
  res.setHeader('content-type', 'application/json');

  if (req.method === 'GET' && req.url?.endsWith('/chunk-upload/')) {
    res.end(
      JSON.stringify({
        url: `http://127.0.0.1:${port}/api/0/organizations/test-org/chunk-upload/`,
        chunkSize: 8_388_608,
        chunksPerRequest: 64,
        maxFileSize: 2_147_483_648,
        maxRequestSize: 33_554_432,
        concurrency: 1,
        hashAlgorithm: 'sha1',
        compression: ['gzip'],
        accept: ['debug_files', 'release_files', 'artifact_bundles'],
      })
    );
    return;
  }

  if (req.method === 'POST' && req.url?.endsWith('/chunk-upload/')) {
    res.end(JSON.stringify({}));
    return;
  }

  if (req.method === 'POST' && req.url?.endsWith('/artifactbundle/assemble/')) {
    res.statusCode = failAssemble ? 403 : 200;
    res.end(JSON.stringify(failAssemble ? { detail: 'forbidden' } : { state: 'ok', missingChunks: [] }));
    return;
  }

  res.statusCode = 404;
  res.end(JSON.stringify({ detail: 'not found' }));
}

async function startFakeSentryServer(t, { failAssemble = false } = {}) {
  const requests = [];
  const server = http.createServer((req, res) => {
    const bodyChunks = [];
    req.on('data', (chunk) => bodyChunks.push(chunk));
    req.on('end', () => {
      const body = Buffer.concat(bodyChunks).toString('utf8');
      requests.push({ method: req.method, url: req.url, body });
      respondToFakeSentryRequest(req, res, server.address().port, failAssemble);
    });
  });

  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => server.close());
  const { port } = server.address();
  return { url: `http://127.0.0.1:${port}`, requests };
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

test('injects debug IDs, reaches org-level assemble endpoint, and removes .map files', async (t) => {
  const assetsDir = makeAssetsDir(t);
  const { url, requests } = await startFakeSentryServer(t);
  const stdout = captureStream();
  const stderr = captureStream();

  await main({
    assetsDir,
    env: {
      SENTRY_AUTH_TOKEN: 'sntrys_test_token',
      SENTRY_ORG: 'test-org',
      SENTRY_PROJECT: 'test-project',
      SENTRY_URL: url,
      RENDER_GIT_COMMIT: 'abc1234',
    },
    stdout,
    stderr,
  });

  const assemble = requests.find(
    (r) => r.method === 'POST' && r.url === '/api/0/organizations/test-org/artifactbundle/assemble/'
  );
  assert.ok(assemble, 'expected POST to org-level artifactbundle/assemble endpoint');
  const payload = JSON.parse(assemble.body);
  assert.equal(payload.version, 'abc1234');
  assert.deepEqual(payload.projects, ['test-project']);

  assert.match(fs.readFileSync(path.join(assetsDir, 'app.js'), 'utf8'), /\/\/# debugId=/u);
  assert.match(fs.readFileSync(path.join(assetsDir, 'chunks', 'chunk.js'), 'utf8'), /\/\/# debugId=/u);
  assert.equal(fs.existsSync(path.join(assetsDir, 'app.js.map')), false);
  assert.equal(fs.existsSync(path.join(assetsDir, 'chunks', 'chunk.js.map')), false);
  assert.match(stdout.output(), /uploaded source maps/u);
  assert.equal(stderr.output(), '');
});

test('still removes .map files and does not throw when upload fails', async (t) => {
  const assetsDir = makeAssetsDir(t);
  const { url } = await startFakeSentryServer(t, { failAssemble: true });
  const stdout = captureStream();
  const stderr = captureStream();

  await main({
    assetsDir,
    env: {
      SENTRY_AUTH_TOKEN: 'sntrys_test_token',
      SENTRY_ORG: 'test-org',
      SENTRY_PROJECT: 'test-project',
      SENTRY_URL: url,
    },
    stdout,
    stderr,
  });

  assert.match(stderr.output(), /source map upload failed \(continuing\):/u);
  assert.match(stdout.output(), /removed 2 \.map file\(s\)/u);
  assert.equal(fs.existsSync(path.join(assetsDir, 'app.js.map')), false);
  assert.equal(fs.existsSync(path.join(assetsDir, 'chunks', 'chunk.js.map')), false);
});
