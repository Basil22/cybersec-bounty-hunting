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

## Production-Only Analyzer Pass — 2026-12-29
- **Approval:** explicit user approval (`Approved — run the production analyzer pass`).
- **Command:** from prepared workspace
  `~/bugbounty/targets/shopify/state/analyzer-prod-workspace/target/`:
  `BUG_BOUNTY_DATE=2026-12-29 NUCLEI_RATE_LIMIT=5 MANUAL_CHECK_DELAY=0.5 bash run-analyzer.sh`
  with the 12 curated production roots.
- **Scope (12 production hosts only):** `www.shopify.com`, `accounts.shopify.com`,
  `beta.help.shopify.com`, `beta-help.shopify.com`, `checkout.shopify.com`,
  `classic-help.shopify.com`, `developers.shopify.com`, `help.shop.app`,
  `help.shopify.com`, `newhelp.shopify.com`, `partners.shopify.com`, `shop.app`.
  Takeover list: 13 production subdomains. No staging/dev/preview or third-party
  org paths.
- **Runtime output:** `~/bugbounty/targets/shopify/scan/2026-12-29/`
  (identical to workspace output; `scan/2026-12-27/` untouched).

### Results
- **Manual baseline-aware checks:** 0 hits; 88 informational redirects
  (62× HTTP 301, 26× HTTP 302; `newhelp` 20, `developers` 20, `beta.help` 20,
  `help.shopify.com` 19, `help.shop.app` 9); 0 out-of-scope redirects followed.
- **Nuclei:** reported 0 CVE/exposure/misconfiguration/takeover hits but **no
  nuclei coverage** — all four runs aborted with `no templates provided for
  scan`. Installed nuclei-templates v10 layout requires `http/cves/` etc.;
  script fixed afterwards (repo/runtime/workspace) to use `http/...` paths.
- **Security header check:** **inconclusive** — no final response headers were
  captured for any of the 12 hosts (empty `missing_headers.txt` is not a clean
  result; likely curl timeout after the manual probe sequence).
- **Stop conditions:** none triggered in observed output.

### Outcome
- No vulnerability candidates; no `vulns/vulns-*.json` created.
- Coverage follow-up requires fresh explicit approval for a narrowed nuclei
  (critical/high or batched) run and a header-check rerun; see `HANDOFF.md`.

## Critical/High Nuclei Per-Host Batches + Header Recheck — 2026-12-29
- **Approval:** explicit user approval for critical/high nuclei per-host batches
  and header recheck on the same 12 production hosts (non-destructive; no
  auth/POST/manual re-probes).
- **Script changes:** added env `NUCLEI_SEVERITY`, `SKIP_NUCLEI`,
  `SKIP_MANUAL_CHECKS`, and `header_check_status.txt` diagnostics; offline tests
  228 passed, 0 failed; runtime/workspace copies synced.
- **Runtime outputs:**
  - `~/bugbounty/targets/shopify/scan/2026-12-29-hdr/` (header recheck)
  - `~/bugbounty/targets/shopify/scan/2026-12-29-n01` … `2026-12-29-n12`
    (one host per sequential nuclei batch; diff-verified copies)
  - `2026-12-27/` and `2026-12-29/` untouched.

### Header recheck (`2026-12-29-hdr`)
- 12 hosts scanned; 11 recorded best-practice missing-header observations
  (CSP/XFO/XCTO/Referrer-Policy/Permissions-Policy/HSTS variations).
- `developers.shopify.com` redirected to out-of-scope `https://shopify.dev`;
  redirect was blocked/not followed, so no header finding.
- No curl errors; `header_check_status.txt` has final status/URL per host.
- Intermittent WAF/response variation observed between runs
  (accounts.shopify.com, help.shopify.com, beta.help.shopify.com 403↔200).
- Missing security headers alone have no demonstrated impact → observations
  only, not vulnerability candidates.

### Nuclei critical/high per-host batches (`n01`–`n12`)
- `NUCLEI_SEVERITY=critical,high`, `NUCLEI_RATE_LIMIT=5`, redirects disabled,
  manual probes skipped; each `hosts.txt` contained exactly one in-scope host.
- All 12 batches exited 0 (~4h38m total; mean ~23m9s/host).
- **0 hits** across CVE / exposure / misconfiguration / takeover templates; all
  `nuclei_*.err` files empty; no 429/5xx/scope-guard stop events.
- Takeover templates ran once (n01) against the 13 production subdomains: 0 hits.

### Outcome
- No vulnerability candidates; no `vulns/vulns-*.json` created.
- Automated coverage of the 12 curated production hosts is now exhausted with
  0 hits; next step is an approval-gated manual endpoint batch (see
  `HANDOFF.md`).

## Approved Manual Endpoint Batch — 2026-12-29 / Resume 2026-12-31
- **Approval:** explicit user approval for a bounded 4-item read-only
  unauthenticated GET/HEAD batch (6 requests max: 5 GET + 1 HEAD; ~1 req/s; no
  cookies/auth, no POST/introspection/payloads; never follow out-of-scope
  redirects). 2026-12-31 resume approved with per-item redirect handling
  (record, don't follow, continue); batch-abort stays 429/challenge/5xx/
  timeout/sensitive data.
- **Scope check:** `scope-guard.sh` allowlist verification PASS for all 4 hosts
  (`developers.shopify.com`, `api.shopify.com`, `help.shop.app`,
  `shopifyinbox.com`).
- **Runtime output:** `~/bugbounty/targets/shopify/scan/2026-12-29-endpoints/`
  (`scope_check.txt`, `requests.txt`, `raw/`, `summary.md`; mode 600).

### Results (5 of 6 requests attempted; 4 HTTP responses)
- Item 1 (2026-12-29): `GET https://developers.shopify.com/services/find_subdomain.json`
  → `301` `Location: https://shopify.dev/` (out-of-scope; recorded, not
  followed; initial run stopped on the approved out-of-scope-redirect stop
  condition).
- Item 2 (2026-12-31): `GET` + `HEAD https://api.shopify.com/graphql` → both
  `404` with a generic Shopify "Store unavailable" HTML page; no redirect.
- Item 3 (2026-12-31): `GET https://help.shop.app/api/v2/help_center/en-us/articles/360057799931/stats/view.json`
  → `403` Cloudflare challenge (`cf-mitigated: challenge`; generic "Verifying
  your connection..." page, no application response). Batch-abort stop
  condition triggered; no retries.
- Item 4 (2026-12-31, partial): `GET https://shopifyinbox.com/.well-known/openid-configuration`
  → `curl` exit 60, TLS hostname mismatch (`SSL: no alternative certificate
  subject name matches target hostname 'shopifyinbox.com'`), no HTTP response
  (empty raw files); batch-abort stop condition fired; `GET
  /.well-known/security.txt` NOT sent. Local passive CT history:
  `shopifyinbox.com` has 208 entries; latest certs issued 2026-02-03, expired
  2026-05-04 (GTS WE1/WR1; older CNs `inbox.shopify.com` /
  `inbox-web-client-host.shopifycloud.com`). Observation only — not a
  candidate; TLS/DNS characterization proposed in `HANDOFF.md`.

### Outcome
- No vulnerability candidates; no `vulns/vulns-*.json` created.
- No 429/5xx/timeout/sensitive data observed; no redirects followed.
- Batch closed 2026-12-31: 6 requests approved (4 items), 5 attempted, 4 HTTP
  responses, 1 TLS failure (item 4 first request), 1 not attempted (item 4
  second request). `shopifyinbox.com` TLS mismatch recorded for follow-up.

## Follow-up — `shopifyinbox.com` TLS/DNS Characterization (2026-12-31)

- **Approval:** user approved the exact 6-op read-only plan 2026-12-31; scope
  check PASS (`=shopifyinbox.com`, 13 allow / 10 deny, no deny match).
- **Executed:** 6 of 6 operations, no abort trigger; `dig` unavailable so
  per-record lookups used `resolvectl query` (A/AAAA/CNAME); TLS handshake via
  `openssl s_client`; plain-HTTP GET and HTTPS `HEAD -k` via `curl` (no
  redirect following, no retries).
- **Results:**
  - `resolvectl` A/AAAA/CNAME queries returned no RR (exit 1; `--cname=no`
    caveat noted), but ops 4–6 resolved `shopifyinbox.com` to `185.38.109.200`.
  - TLS: connected `185.38.109.200`; TLSv1.3; **self-signed** cert
    `O=comhostnew-proxy, CN=localhost` (serial `833098ED22291A5B8EA4C3576CDD9EC5`,
    valid 2026-08-14 → 2036-08-14, SANs `localhost`/`127.0.0.1`/`::1`); not in CT.
  - HTTP GET and HTTPS HEAD both `301` to out-of-scope
    `http://meadh-nxo.info/shopifyinbox.com?adTagId=...&fallbackUrl=https%3A%2F%2F4943999.com`
    (recorded, NOT followed); no `Server` header.
  - Local CT comparison (208 rows): last publicly trusted GTS certs for
    `shopifyinbox.com`/`www.shopifyinbox.com` issued 2026-02-03, expired
    2026-05-04; no entries after 2026-05-01.
- **Assessment:** most consistent with a decommissioned / third-party parked
  domain. No Shopify trust relationship, auth flow, user data, or exploitable
  impact demonstrated. **Candidate lead: NO**; no `vulns/vulns-*.json` created.
  Human-only follow-up: confirm ownership / flag stale scope with the program
  if `shopifyinbox.com` is still listed as Eligible.
- **Runtime output:** `~/bugbounty/targets/shopify/scan/2026-12-31-shopifyinbox-tls/`
  (`scope_check.txt`, `dns.txt`, `tls.txt`, `http_plain.headers/.body`,
  `https_head.headers`, `operations.txt`, `summary.md`; mode 600).

## Authenticated Staff-Session Verification (2026-12-31)

- **Setup:** user created a custom **Store** role with only the `Home`
  permission and a staff Admin user on `basil022-research` (second controlled
  email, invite/OTP in a separate browser profile). Staff cookie jar saved
  locally at `~/.config/bugbounty/shopify-staff-cookies.txt` (mode 600,
  Netscape format, 4 `.shopify.com` cookies: `_merchant_analytics`,
  `_merchant_essential`, `_shopify_s`, `_shopify_y`; values never printed).
- **Approval:** one read-only verification GET, no redirects/retries,
  `--max-time 20`, stop on 429/challenge/5xx/timeout/sensitive data.
- **Result:** scope PASS (`admin.shopify.com`); 1 request sent at
  `2026-12-31T08:02:18Z` → curl exit 0, HTTP `200` `text/html` 35,042 B, no
  redirect, no `cf-mitigated`, server `envoy`. Body (local analysis only):
  authenticated admin bootstrap shell, store handle `basil022-research`
  present, staff identity (email differs from owner, `isShopifyStaff:false`),
  no Settings nav/permission markers in static HTML (SPA-rendered; no JS/API
  fetched). No stop trigger; **0 candidates**; no `vulns/` file.
- **Next:** refresh staff cookies (`_shopify_s` expired 08:26:04Z) before an
  approval-gated, bounded read-only permission-boundary walk on own store.
- **Runtime output:** `~/bugbounty/targets/shopify/scan/2026-12-31-staff-admin/`
  (`scope_check.txt`, `cookie_check.txt`, `verify.headers`, `verify.body.html`,
  `verify.meta`, `operations.txt`, `summary.md`; mode 600).

## Authenticated Staff Permission-Boundary Page Walk (2026-12-31)

- **Staff account:** custom Store role with only `Home` permission; staff
  Admin user on `basil022-research` (second controlled email, separate browser
  profile). Staff cookie jar at `~/.config/bugbounty/shopify-staff-cookies.txt`
  (mode 600; refreshed 2026-12-31 08:33Z; 3 `.shopify.com` cookies
  `_merchant_analytics`, `_merchant_essential`, `_shopify_y`; none expired;
  values never printed).
- **Approval:** 9 direct page loads via Playwright headless Chromium,
  sequential, >=2s apart, 25s timeout, no clicks/typing/forms; main frame
  locked to `admin.shopify.com/store/basil022-research`; subrequests allowed
  only to Shopify first-party hosts; stop on 429/challenge/5xx/timeout/
  sensitive data.
- **Result:** 9/9 pages HTTP `200`, admin shell present, 0 redirects, 0
  blocked requests (4,359 allowed first-party), 0 stop triggers. Content
  areas still loading at ~2s capture: `settings`, `settings/payments`,
  `online_store/themes`, `settings/domains`, `orders`, `products` blank;
  `settings/users` 404 not-found; `customers` requested an `ineligible404`
  illustration asset (gate likely rendering). No permission-denied phrases,
  no PII/data rendered, no sensitive-area 2xx API data observed.
  **0 candidates**; no `vulns/` file. Capture limitation recorded; batch is
  inconclusive on the permission boundary (SPA data still pending).
- **Follow-up:** the longer-settle re-run completed 9/9. Payments, Domains,
  Customers, Orders, and Products explicitly denied access. Themes remained
  blank with two subrequests blocked; the direct Users path showed an in-app
  404. Settings opened Organization Users and displayed only the signed-in
  staff account. HTTP 200 responses did not establish disclosure because
  response bodies were not captured. `FIND-2026-12-31-001` closed 2027-01-01 as
  expected UI behavior (human-confirmed); not a vulnerability, not
  submission-ready, 0 open candidates. Follow-up evidence is in runtime
  `scan/2026-12-31-staff-permwalk-long/`. Next: expanded permission-boundary
  sweep of remaining Settings/admin routes (approval pending).
- **Runtime output:** `~/bugbounty/targets/shopify/scan/2026-12-31-staff-permwalk/`
  (mode 600; dir 700).

## Authenticated Staff Expanded Route Sweep (2027-01-01 batch; executed 2027-01-02)

- **Approval:** route discovery load (1 page) at `/settings/organization-account`
  + up to 20 discovered same-store admin routes, sequential, >=3s apart,
  long settle (≤20s), same guardrails (main frame locked to
  `admin.shopify.com/store/basil022-research`; Shopify first-party subrequests
  only; no clicks/typing/forms/API calls).
- **Result:** 21/21 pages completed; no stop triggers; 0 blocked requests.
  Discovery found 25 eligible same-store paths, 20 loaded (cap). **All 20
  restricted routes returned HTTP 200 with explicit permission-denied content**
  ("You need permission to view this feature" / "doesn't have access to this
  page"): draft orders, checkouts, collections, inventory, purchase orders,
  transfers, gift cards, customer segments, companies, growth (+attribution/
  autopilot/campaigns), discounts, content files/metaobjects/menus/articles,
  markets, catalogs. No restricted data, rows, or sensitive-area data
  endpoints; 0 new candidates (no `vulns-2027-01-01.json`). Discovery page
  re-rendered the own-account Organization Users row only (existing closed
  lead).
- **Not tested:** Settings section links (General, Plan, Billing, Checkout,
  Customer accounts, Shipping, Taxes, Locations, Markets, Apps, Sales
  channels; sidebar items were not `<a href>` anchors) and 5 unselected
  discovered routes (`/rollouts`, `/analytics`, `/analytics/reports`,
  `/analytics/live`, `/settings/organization-account/<id>`).
- **Next:** approval for Settings-section sweep + 4 unselected routes; Themes
  retry needs explicit scope OK for `online-store-web.shopifyapps.com`;
  Sidekick probe queued.
- **Runtime output:** `~/bugbounty/targets/shopify/scan/2027-01-01-staff-route-sweep/`
  (mode 600; dir 700).
