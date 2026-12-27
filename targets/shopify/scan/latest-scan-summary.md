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
