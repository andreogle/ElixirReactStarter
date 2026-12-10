import { router } from '@inertiajs/react';
import axe, { type AxeResults, type ElementContext } from 'axe-core';
import { go } from './result.ts';

const OPEN_OVERLAY = ['dialog', 'alertdialog'].map((role) => `[role="${role}"][data-state="open"]`).join(', ');

interface RouterLike {
  on: (event: 'start' | 'finish', callback: () => void) => () => void;
}

interface AuditOptions {
  delayMs?: number;
  router?: RouterLike;
  runAxe?: (context: ElementContext) => Promise<AxeResults>;
}

function watchOverlayChanges(onChange: () => void): () => void {
  if (typeof MutationObserver === 'undefined') {
    return () => undefined;
  }
  const observer = new MutationObserver(onChange);
  if (document.body) {
    observer.observe(document.body, { childList: true });
  }
  const appRoot = document.querySelector('#app');
  if (appRoot) {
    observer.observe(appRoot, { attributes: true, attributeFilter: ['aria-hidden'] });
  }
  return () => observer.disconnect();
}

function logViolations(violations: AxeResults['violations']): void {
  console.warn(`[a11y] ${violations.length} issue(s) on ${globalThis.location.pathname}`);
  for (const v of violations) {
    console.warn(
      `  [${v.impact ?? 'n/a'}] ${v.id}: ${v.help}\n  ${v.helpUrl}`,
      v.nodes.map((node) => node.target)
    );
  }
}

/**
 * Development-only accessibility auditing with axe-core.
 *
 * Scans the rendered DOM on first paint and after every Inertia
 * navigation, logging WCAG violations to the browser console. This
 * catches issues static analysis (Biome's `a11y` rules) cannot see:
 * colour contrast, the computed ARIA tree, focus order, duplicate ids,
 * and label/control association across components.
 *
 * Pending timers are cancelled when a new navigation starts, and
 * in-flight background scans are discarded if a navigation or modal
 * overlay change occurs mid-scan so transient states (like a dialog
 * backdrop appearing over underlying controls) never emit stale warnings.
 *
 * This module is only ever imported from the `process.env.NODE_ENV !==
 * 'production'` branch in `app.tsx`. esbuild replaces that define and
 * dead-code-eliminates the branch in the production build, so neither
 * this module nor axe-core ships in prod.
 */
export function startA11yAudit(options: AuditOptions = {}): () => void {
  const delayMs = options.delayMs ?? 500;
  const auditRouter = options.router ?? (router as unknown as RouterLike);
  const runAxe = options.runAxe ?? ((context: ElementContext) => axe.run(context));

  let generation = 0;
  let queue: Promise<void> = Promise.resolve();
  let timer: ReturnType<typeof setTimeout> | undefined;

  const cancelPending = () => {
    if (timer !== undefined) {
      clearTimeout(timer);
      timer = undefined;
    }
  };

  const runScan = async (startGeneration: number): Promise<void> => {
    if (generation !== startGeneration) {
      return;
    }
    if (document.documentElement.dataset.hydrated !== 'true') {
      return;
    }

    const openOverlay = document.querySelector(OPEN_OVERLAY);
    const hadOverlay = Boolean(openOverlay);
    const context: ElementContext = openOverlay ?? document;
    const pathBefore = globalThis.location.pathname;
    let overlayChanged = false;
    const stopWatching = watchOverlayChanges(() => {
      overlayChanged = true;
    });

    const [error, result] = await go(() => runAxe(context));
    stopWatching();
    if (error) {
      console.error('[a11y] axe scan failed:', error);
      return;
    }

    // Discard stale results if a navigation started or a modal overlay
    // opened/closed while axe was running asynchronously.
    const isStale =
      generation !== startGeneration ||
      overlayChanged ||
      globalThis.location.pathname !== pathBefore ||
      Boolean(document.querySelector(OPEN_OVERLAY)) !== hadOverlay;
    if (isStale || result.violations.length === 0) {
      return;
    }

    logViolations(result.violations);
  };

  const enqueueScan = () => {
    const startGeneration = generation;
    queue = queue.then(() => runScan(startGeneration));
  };

  const schedule = () => {
    cancelPending();
    timer = setTimeout(() => {
      timer = undefined;
      enqueueScan();
    }, delayMs);
  };

  const offStart = auditRouter.on('start', () => {
    cancelPending();
    generation += 1;
  });
  const offFinish = auditRouter.on('finish', schedule);
  schedule();

  return () => {
    cancelPending();
    generation += 1;
    offStart();
    offFinish();
  };
}
