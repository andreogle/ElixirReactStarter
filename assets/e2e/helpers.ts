import { type APIRequestContext, expect, type Page } from '@playwright/test';
import { trackEmail, waitForHydration } from './fixtures';

/**
 * Helpers shared across the Playwright suite.
 *
 * Tests run in parallel, so every helper that creates data must produce
 * unique identifiers per call — workers must never collide on the unique
 * email index. Anything that talks to the dev mailbox or the `/dev/e2e/*`
 * fixture endpoint lives here so specs read like scenarios, not glue.
 */

// =============================================================================
// Unique identifiers
// =============================================================================

/**
 * Build an email guaranteed to be unique within the run. The `e2e-test-`
 * prefix is the only pattern the `/dev/e2e` endpoints accept. The email is
 * recorded, so whatever account ends up behind it (provisioned, registered
 * through the UI, or changed to) is deleted when the test ends.
 */
export function uniqueEmail(label: string): string {
  const slug = label.toLowerCase().replace(/[^a-z0-9]+/gu, '-');
  const stamp = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`;
  const email = `e2e-test-${slug}-${stamp}@example.com`;
  trackEmail(email);
  return email;
}

// =============================================================================
// User provisioning — mints a confirmed user via the dev-only fixture
// endpoint. Use this when a test isn't about registration itself; the
// registration spec exercises the real sign-up path.
// =============================================================================

export interface ProvisionedUser {
  id: string;
  email: string;
  password: string;
}

export async function provisionUser(
  request: APIRequestContext,
  options: { label: string; password?: string; confirmed?: boolean }
): Promise<ProvisionedUser> {
  const email = uniqueEmail(options.label);
  const password = options.password ?? 'playwright-secret-1234';
  const data: Record<string, unknown> = { email, password };
  // Confirmed by default; pass `confirmed: false` for the resend flow.
  if (options.confirmed === false) {
    data.confirmed = false;
  }

  const response = await request.post('/dev/e2e/users', { data });
  expect(response.ok(), `POST /dev/e2e/users failed: ${response.status()} ${await response.text()}`).toBeTruthy();

  const body = (await response.json()) as { id: string };
  return { id: body.id, email, password };
}

// =============================================================================
// Auth flows
// =============================================================================

/**
 * Log in via the /login form. Asserts the redirect to /dashboard so callers
 * don't repeat it in every spec.
 */
export async function loginAs(page: Page, user: { email: string; password: string }): Promise<void> {
  await page.goto('/login');
  // The test's own `page.goto` already waits; this covers a second page.
  await waitForHydration(page);
  await page.getByLabel('Email').fill(user.email);
  await page.getByLabel('Password').fill(user.password);
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL('/dashboard');
}

/**
 * Open the authenticated header user menu and visit Settings, the way a
 * user would. Assumes a signed-in page (the menu only exists in AppLayout).
 */
export async function gotoSettingsViaMenu(page: Page): Promise<void> {
  await page.getByRole('button', { name: 'User menu' }).click();
  await page.getByRole('menuitem', { name: 'Settings' }).click();
  await expect(page).toHaveURL('/settings');
}

/**
 * Sign out through the header user menu and assert the landing on `/`.
 */
export async function logoutViaMenu(page: Page): Promise<void> {
  await page.getByRole('button', { name: 'User menu' }).click();
  await page.getByRole('menuitem', { name: 'Log out' }).click();
  await expect(page).toHaveURL('/');
}

// =============================================================================
// Mailbox — auth here is link-based, so flows fetch a single-click URL from
// the dev mailbox rather than a code.
// =============================================================================

interface MailboxEmail {
  subject?: string;
  text_body?: string | null;
  html_body?: string | null;
}

/**
 * Poll the dev mailbox for the newest link sent to `email` whose path
 * matches `route` (e.g. `/confirm-email` or `/reset-password`), returned as
 * a baseURL-relative path so `page.goto` stays environment-agnostic.
 */
export async function fetchEmailLink(
  request: APIRequestContext,
  email: string,
  route: '/confirm-email' | '/reset-password' | '/settings/email/apply-change',
  { timeoutMs = 5000, intervalMs = 250 }: { timeoutMs?: number; intervalMs?: number } = {}
): Promise<string> {
  const pattern = new RegExp(`${route}\\?token=[A-Za-z0-9_-]+`, 'u');
  const deadline = Date.now() + timeoutMs;

  while (Date.now() < deadline) {
    // biome-ignore lint/performance/noAwaitInLoops: sequential polling is the point.
    const resp = await request.get('/dev/mailbox/json');
    expect(resp.ok(), 'dev mailbox JSON endpoint must be reachable').toBeTruthy();

    const { data } = (await resp.json()) as { data: MailboxEmail[] };

    const links = data
      // Match by recipient without depending on Swoosh's exact `to` shape.
      .filter((mail) => JSON.stringify(mail).includes(email))
      .map((mail) => (mail.text_body ?? mail.html_body ?? '').match(pattern)?.[0])
      .filter((link): link is string => Boolean(link));

    // Newest link last — return the most recent.
    const newest = links.at(-1);
    if (newest !== undefined) {
      return newest;
    }
    await sleep(intervalMs);
  }

  throw new Error(`Timed out waiting for a ${route} link addressed to ${email}.`);
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
