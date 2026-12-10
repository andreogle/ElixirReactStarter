import assert from 'node:assert/strict';
import test, { afterEach, mock } from 'node:test';
import type { AxeResults } from 'axe-core';
import { startA11yAudit } from './a11y-audit.ts';

type RouterEvent = 'start' | 'finish';

function createFakeRouter() {
  const listeners = new Map<RouterEvent, Set<() => void>>();
  return {
    on(event: RouterEvent, callback: () => void) {
      const set = listeners.get(event) ?? new Set();
      set.add(callback);
      listeners.set(event, set);
      return () => {
        set.delete(callback);
      };
    },
    emit(event: RouterEvent) {
      for (const callback of listeners.get(event) ?? []) {
        callback();
      }
    },
  };
}

function setupFakeDom(initialOverlay = false) {
  let hasOverlay = initialOverlay;
  const location = { pathname: '/dashboard' };
  const fakeOverlay = { tagName: 'DIV' } as unknown as Element;

  Object.defineProperty(globalThis, 'location', { configurable: true, value: location });
  Object.defineProperty(globalThis, 'document', {
    configurable: true,
    value: {
      documentElement: { dataset: { hydrated: 'true' } },
      body: {},
      querySelector: (selector: string) => (selector !== '#app' && hasOverlay ? fakeOverlay : null),
    },
  });

  return {
    setOverlay(open: boolean) {
      hasOverlay = open;
    },
    setPathname(pathname: string) {
      location.pathname = pathname;
    },
  };
}

function fakeViolationResult(): AxeResults {
  return {
    violations: [
      {
        id: 'color-contrast',
        impact: 'serious',
        help: 'Elements must meet minimum color contrast ratio thresholds',
        helpUrl: 'https://dequeuniversity.com/rules/axe/4.10/color-contrast',
        nodes: [{ target: ['button'] }],
      },
    ],
  } as unknown as AxeResults;
}

function createDeferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((res) => {
    resolve = res;
  });
  return { promise, resolve };
}

function wait(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

afterEach(() => {
  mock.restoreAll();
  Reflect.deleteProperty(globalThis, 'document');
  Reflect.deleteProperty(globalThis, 'location');
});

test('cancels a pending scan when a new navigation starts', async () => {
  setupFakeDom();
  const router = createFakeRouter();
  const runAxe = mock.fn(() => Promise.resolve(fakeViolationResult()));
  const warn = mock.method(console, 'warn', () => undefined);

  const stop = startA11yAudit({ delayMs: 25, router, runAxe });
  try {
    await wait(5);
    router.emit('start');
    await wait(40);
    assert.equal(runAxe.mock.callCount(), 0);
    assert.equal(warn.mock.callCount(), 0);
  } finally {
    stop();
  }
});

test('discards stale scan results when navigation starts mid-scan', async () => {
  setupFakeDom();
  const router = createFakeRouter();
  const deferred = createDeferred<AxeResults>();
  const runAxe = mock.fn(() => deferred.promise);
  const warn = mock.method(console, 'warn', () => undefined);

  const stop = startA11yAudit({ delayMs: 10, router, runAxe });
  try {
    await wait(25);
    assert.equal(runAxe.mock.callCount(), 1);
    router.emit('start');
    deferred.resolve(fakeViolationResult());
    await wait(10);
    assert.equal(warn.mock.callCount(), 0);
  } finally {
    stop();
  }
});

test('discards stale scan results when a modal overlay opens mid-scan', async () => {
  const dom = setupFakeDom(false);
  const router = createFakeRouter();
  const deferred = createDeferred<AxeResults>();
  const runAxe = mock.fn(() => deferred.promise);
  const warn = mock.method(console, 'warn', () => undefined);

  const stop = startA11yAudit({ delayMs: 10, router, runAxe });
  try {
    await wait(25);
    assert.equal(runAxe.mock.callCount(), 1);
    dom.setOverlay(true);
    deferred.resolve(fakeViolationResult());
    await wait(10);
    assert.equal(warn.mock.callCount(), 0);
  } finally {
    stop();
  }
});

test('logs violations when the DOM stays stable across a scan', async () => {
  setupFakeDom(false);
  const router = createFakeRouter();
  const runAxe = mock.fn(() => Promise.resolve(fakeViolationResult()));
  const warn = mock.method(console, 'warn', () => undefined);

  const stop = startA11yAudit({ delayMs: 10, router, runAxe });
  try {
    await wait(30);
    assert.equal(runAxe.mock.callCount(), 1);
    assert.equal(warn.mock.callCount(), 2);
  } finally {
    stop();
  }
});
