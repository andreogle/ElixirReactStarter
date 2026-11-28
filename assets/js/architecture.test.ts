// Frontend rules from AGENTS.md that no Biome rule can express. Rules Biome
// can express live in biome.jsonc instead (restricted elements and imports).
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';

const jsDir = import.meta.dirname;

// Generated files, and the one module allowed to catch (it implements go/goSync).
const excluded = new Set(['routes.ts', '_pages.ts', '_ssr_pages.ts', 'result.ts']);

const sources = readdirSync(jsDir, { recursive: true, encoding: 'utf8' })
  .filter((file) => /\.tsx?$/u.test(file) && !file.endsWith('.test.ts') && !file.endsWith('.d.ts'))
  .filter((file) => !excluded.has(file))
  .map((file) => ({ file, code: stripComments(readFileSync(join(jsDir, file), 'utf8')) }));

function stripComments(source: string): string {
  return source.replace(/\/\*[\s\S]*?\*\//gu, '').replace(/(?<lead>^|\s)\/\/.*$/gmu, '$<lead>');
}

function offenders(pattern: RegExp): string[] {
  return sources.filter(({ code }) => pattern.test(code)).map(({ file }) => file);
}

test('the rules scan real source files', () => {
  assert.ok(sources.length > 10, `only ${sources.length} files found under ${jsDir}`);
});

test('async failures go through go()/goSync(), never a raw try/catch', () => {
  assert.deepEqual(offenders(/\btry\s*\{|\.catch\(/u), [], 'wrap the call in go() or goSync() from result.ts');
});

test('internal URLs come from the routes helper, never a string literal', () => {
  const literalPath = /\b(?:href|action)=\{?\s*['"`]\/|\b(?:visit|get|post|put|patch|delete|reload|fetch)\(\s*['"`]\//u;
  assert.deepEqual(offenders(literalPath), [], 'use routes.<name>() from routes.ts');
});
