// biome-ignore lint/style/noRestrictedImports: this wrapper IS the sanctioned entrypoint; the rule forbids the import everywhere else.
import { Link as InertiaLink } from '@inertiajs/react';
import type { ComponentProps } from 'react';

type InertiaLinkProps = ComponentProps<typeof InertiaLink>;

/**
 * Project-wide wrapper around Inertia's `<Link>` that turns on
 * `prefetch="hover"` by default so navigations warm their target's
 * chunk + props cache on hover without firing eager requests on mount.
 * Opt out with `prefetch={false}` on links where prefetching is wasteful,
 * or pass `prefetch="click"` / `prefetch="mount"` where appropriate.
 *
 * All other props pass through unchanged. A Biome `noRestrictedImports`
 * rule blocks direct `Link` imports from `@inertiajs/react`, so new code
 * can't accidentally skip the default.
 */
export default function Link({ prefetch = 'hover', ...rest }: InertiaLinkProps) {
  return <InertiaLink prefetch={prefetch} {...rest} />;
}
