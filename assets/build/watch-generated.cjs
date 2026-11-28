'use strict';
// Dev watcher for the generated frontend files. Regenerates each one when its
// source changes, so neither can go stale while the dev server runs:
//
//   * js/_pages.ts + js/_ssr_pages.ts  ← js/pages/**/*.tsx  (generate-ssr-pages.cjs)
//   * js/routes.ts                      ← the Phoenix router (`mix routes.gen`)
//
// Both run the exact generator that assets.build and precommit use, so each
// generated file keeps one source of truth. Router edits are rare, so booting
// a second BEAM for `mix routes.gen` on change is an acceptable cost.

const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');

const ROOT = path.join(__dirname, '..', '..');

const generators = [
  {
    watch: path.join(__dirname, '..', 'js', 'pages'),
    recursive: true,
    relevant: (filename) => filename?.endsWith('.tsx'),
    run: () => execFileSync(process.execPath, [path.join(__dirname, 'generate-ssr-pages.cjs')], { stdio: 'inherit' }),
  },
  {
    watch: path.join(ROOT, 'lib', 'elixir_react_starter_web', 'router.ex'),
    recursive: false,
    relevant: () => true,
    run: () => execFileSync('mix', ['routes.gen'], { cwd: ROOT, stdio: 'inherit' }),
  },
];

function regenerate(generator) {
  try {
    generator.run();
  } catch {
    // The generator already printed its error; keep watching.
  }
}

for (const generator of generators) {
  regenerate(generator);
  fs.watch(generator.watch, { recursive: generator.recursive }, (_event, filename) => {
    if (generator.relevant(filename)) {
      regenerate(generator);
    }
  });
}

// Keep the process alive for as long as Phoenix runs the watcher.
process.stdin.resume();
