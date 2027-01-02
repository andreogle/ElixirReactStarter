// Init Sentry first so its global error handlers are installed before any
// other module can throw. No-op unless a DSN was stamped into <head>.
import { identifyViewer } from './sentry';
import './i18n/index';
import { createInertiaApp, router } from '@inertiajs/react';
import i18n from 'i18next';
import { StrictMode, useEffect } from 'react';
import { createRoot, hydrateRoot } from 'react-dom/client';
import pages from './_pages';
import { AppProviders } from './app-providers';
import ErrorBoundary from './components/ErrorBoundary';
import Toaster from './components/Toaster';
import { toast } from './components/toast';
import { syncLocale } from './i18n/syncLocale';
import { resolveLayout } from './layouts/resolveLayout';
import { liveTransport } from './realtime/liveTransport';
import { go } from './result';
import { startThemeWatcher } from './theme';
import type { Flash } from './types';

function applyFlash(flash?: Flash) {
  if (!flash) {
    return;
  }
  if (flash.info) {
    toast.success(flash.info);
  }
  if (flash.error) {
    toast.error(flash.error);
  }
}

/**
 * Queues Inertia `flash` events that arrive before React finishes hydrating
 * (e.g. initial-load flash) so the toast store never mutates during hydration,
 * then flushes them once on mount and forwards subsequent `flash` events
 * immediately. Using a single listener avoids double-toasting when `router.init`
 * resolves history decryption asynchronously.
 */
function createFlashQueue(): () => void {
  let ready = false;
  const pending: Flash[] = [];

  router.on('flash', (event) => {
    if (ready) {
      applyFlash(event.detail.flash);
    } else {
      pending.push(event.detail.flash);
    }
  });

  return () => {
    if (ready) {
      return;
    }
    ready = true;
    for (const flash of pending.splice(0)) {
      applyFlash(flash);
    }
  };
}

function FlushOnMount({ flush }: { flush: () => void }) {
  useEffect(() => {
    flush();
  }, [flush]);

  return null;
}

const startApp = () => {
  return createInertiaApp({
    layout: resolveLayout,
    live: { transport: liveTransport },
    resolve: async (name) => {
      const loader = pages[name];
      if (!loader) {
        const error = new Error(`Page not found: ${name}`);
        console.error(error);
        throw error;
      }

      const [error, page] = await go(loader);
      if (error) {
        console.error(`Failed to load page "${name}":`, error);
        throw error;
      }
      return page.default;
    },
    setup({ App, el, props }) {
      syncLocale(props.initialPage.props);
      identifyViewer(props.initialPage.props);
      startThemeWatcher();

      // Dev-only accessibility auditing. The whole branch — and axe-core —
      // is tree-shaken from the production bundle via the NODE_ENV define.
      // biome-ignore lint/correctness/noProcessGlobal: esbuild define, not a runtime global.
      // biome-ignore lint/style/noProcessEnv: esbuild define, not a runtime global.
      if (process.env.NODE_ENV !== 'production') {
        void go(() => import('./a11y-audit.ts')).then(([error, audit]) => {
          if (error) {
            console.error('Failed to load the accessibility audit:', error);
            return;
          }
          audit.startA11yAudit();
        });
      }

      const flushFlash = createFlashQueue();

      router.on('success', (event) => {
        identifyViewer(event.detail.page.props);
      });

      // History restores do not fire `success`.
      router.on('navigate', (event) => {
        identifyViewer(event.detail.page.props);
      });

      let lastNetworkErrorAt = 0;

      router.on('networkError', () => {
        const now = Date.now();
        if (now - lastNetworkErrorAt < 5000) {
          return;
        }
        lastNetworkErrorAt = now;
        toast.error(i18n.t('common.networkError'));
      });

      const tree = (
        <StrictMode>
          {/* AppProviders lives INSIDE Inertia's <App> because the providers
            it wraps consume page context (usePage). Passing `renderPage` from
            App's children render prop keeps both AppProviders and persistent
            layouts mounted across page navigations, while ErrorBoundary
            resets any caught error via `resetKey` without remounting them. */}
          <App {...props}>
            {({ key, renderPage }) => (
              <AppProviders>
                <ErrorBoundary resetKey={key}>{renderPage()}</ErrorBoundary>
              </AppProviders>
            )}
          </App>
          <FlushOnMount flush={flushFlash} />
          <Toaster />
        </StrictMode>
      );

      // Hydrate when the server actually rendered markup (`pages/ssr/`);
      // plain-render client-only pages (`ssr: false`) and production SSR
      // fallbacks, which send an empty container without `data-server-rendered`.
      if (el.hasAttribute('data-server-rendered')) {
        hydrateRoot(el, tree);
      } else {
        createRoot(el).render(tree);
      }
    },
    http: {
      xsrfHeaderName: 'x-csrf-token',
    },
  });
};

void go(startApp).then(([error]) => {
  if (error) {
    console.error('Failed to start the application:', error);
  }
});
