// Frontend architecture rules that Biome has no lint rule for. Each test pins
// one convention from docs/architecture.md so it can't quietly regress.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';

const jsDir = import.meta.dirname;

function sources(dir: string): string[] {
  return readdirSync(join(jsDir, dir), { recursive: true, encoding: 'utf8' })
    .filter((file) => file.endsWith('.tsx'))
    .map((file) => join(dir, file));
}

test('pages and layouts build form fields with TextField, not raw inputs', () => {
  const offenders = [...sources('pages'), ...sources('layouts')].filter((file) =>
    /<(?:input|label|textarea)\b/u.test(readFileSync(join(jsDir, file), 'utf8'))
  );

  assert.deepEqual(offenders, [], 'use components/TextField (label, error and ARIA wiring included)');
});
