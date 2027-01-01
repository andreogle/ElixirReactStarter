import AppLayout from './AppLayout';
import AuthLayout from './AuthLayout';

/**
 * Default persistent layout resolver for `createInertiaApp({ layout })`.
 *
 * Keeps `AppLayout` and `AuthLayout` mounted across navigations within the
 * same area instead of remounting chrome on every page visit. Individual
 * pages supply `title`/`subtitle` via `Page.layout = () => ({ ... })` or
 * dynamically via `setLayoutProps(...)`.
 */
export function resolveLayout(name: string) {
  if (name === 'Home') {
    return null;
  }
  if (name.startsWith('Auth/')) {
    return AuthLayout;
  }
  return AppLayout;
}
