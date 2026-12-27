# Shopify Store Baseline — basil022-research.myshopify.com

Date: 2026-12-27 (UTC)
Approval: explicit user approval for the unauthenticated baseline on this exact
store host only.
Scope: `basil022-research.myshopify.com` (exact host allowlisted in
`scope-domains.txt`; confirmed owned dev store created via partners.shopify.com
with the HackerOne `basil022@wearehackerone.com` account).

## Requests Performed (low rate, no redirects followed, no mutations)
All requests were unauthenticated `GET` requests, ~1 request/second:

- `/`
- `/admin`
- `/cart`
- `/checkout`
- `/products.json`
- `/robots.txt`

Evidence: runtime `~/bugbounty/targets/shopify/scan/2026-12-27/store-baseline/headers.txt`

## Result
All six requests returned:

- `HTTP/2 403`
- `server: cloudflare`
- `cf-mitigated: challenge`
- same endpoint IP `23.227.38.74`
- Cloudflare challenge HTML (~12.5 KB), not application content

No application-layer behavior, storefront data, or admin redirect was observable
without resolving the Cloudflare challenge.

## Outcome
- No vulnerability candidate identified; no finding recorded.
- Direct curl/scripted requests are blocked by Cloudflare bot challenge.
- Next stage requires an authenticated browser session (or browser-based
  testing) and explicit approval before any authenticated store/admin requests.

## Authenticated Admin Follow-up (2026-12-27 ~20:00 UTC)
- User confirmed the store account email is `basil022@wearehackerone.com` and
  supplied browser cookies for `admin.shopify.com` / `.shopify.com`.
- Cookie values were saved only to a local `chmod 600` file outside git and are
  not recorded here.
- One read-only `GET https://admin.shopify.com/store/basil022-research` with
  those cookies returned `HTTP/2 200` with the authenticated admin shell
  (store handle present, user/session context present, `isShopifyStaff:false`),
  not a sign-in page.
- Response headers included HSTS, `x-frame-options: DENY`, and a CSP.
- No vulnerability identified. No state-changing requests were made.
- Raw response body/headers containing live session/CSRF tokens were deleted
  after extracting this non-sensitive summary.

## Approved Browser Baseline — Stage 2A (2026-12-27 20:11 UTC)
- **Approval:** user replied `approve admin browser baseline`.
- **Tool:** local headless Chromium (Playwright 1.64.1) seeded with the local
  cookie jar, no password/OTP entry.
- **Limits:** one authenticated load + one unauthenticated control load of
  `https://admin.shopify.com/store/basil022-research`, 5 seconds apart; main-frame
  navigation locked to that exact store path; non-Shopify hosts blocked; no
  clicks or form submissions.
- **Runtime evidence (mode 600, not committed):**
  `store-authenticated/admin-browser-results.json`,
  `store-authenticated/admin-browser-auth.png`,
  `store-authenticated/admin-browser-unauth-control.png`.

### Authenticated load
- `HTTP 200`, final URL unchanged, title
  `basil022-research · Home · Shopify Plus`.
- Rendered the store admin Home (sidebar for Orders/Products/Customers/Apps etc.,
  onboarding copy for `basil022-research`) with no Cloudflare challenge and no
  login/password prompt.
- Admin SPA load produced normal asset/API GETs and automatic first-party POSTs
  for telemetry/home instrumentation (`/api/collect`, monorail, OTLP,
  `AdminNotifications`-style operations, `HomeCardView`,
  `HomeFeedItemInteraction`, `ShopAccessUpdate/destinations`, and
  `/api/shopify/basil022-research`). No clicks or form submissions were made by
  the script; request bodies were not recorded.
- One image failed normally (`ERR_BLOCKED_BY_ORB`, gravatar via cdn.shopify.com).
- No vulnerability candidate identified; nothing added to `vulns/`.

### Unauthenticated control load
- Server initially returned `HTTP 200` for the shell HTML, then the SPA attempted
  to navigate to `https://admin.shopify.com/login?errorHint=no_cookie_session`.
- That out-of-approved-path navigation was blocked by the scope lock, so no
  login page was loaded. No admin data or store handle rendered without cookies;
  the app falls back to login. Expected behavior; no issue.

### Next-stage notes
- The browser session works reliably for future approved read-only checks.
- Observed high-signal surfaces in the authenticated shell to consider later:
  permission boundaries, Apps/OAuth, Agentic channel, Sidekick, and storefront.
- Any further authenticated probes require new explicit approval before running.
