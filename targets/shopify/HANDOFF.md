# Shopify Hunt — Cross-Session Handoff

Last updated: 2026-12-31 (UTC)
Target: Shopify HackerOne (`basil022`)
Repo: `cybersec-bounty-hunting` (branch `main`)
Runtime: `~/bugbounty/targets/shopify/`

## How to Use This File
- Every new session starts by reading this file and `targets/shopify/INDEX.md`.
- Lead/coordinator owns approvals, scope gating, and this file. Only the Lead
  delegates to subagents (`recon-scout`, `vuln-analyzer`, `finding-validator`,
  `monitor-watcher`, `report-writer`). Subagents do not launch other subagents.
- Read targeted summary/artifact files instead of pasting raw logs into chat.
- At the end of each task, update Status / Next Actions / Session Log, then
  commit and push (non-sensitive content only).
- Never put cookies, passwords, session tokens, or raw secret-bearing bodies in
  this file, chat, or git.

## Hard Scope & Safety Rules
- Authoritative allowlist: `targets/shopify/scope-domains.txt`, enforced by
  `scope-guard.sh`. Never edit/broaden it without explicit human confirmation.
- Program rules: `targets/shopify/scope.md`. Snapshot 2026-11-11.
- **Own dev store only:** `=basil022-research.myshopify.com` (created with
  `basil022@wearehackerone.com`). Never touch live merchants or other
  `*.myshopify.com` stores. Never add `*.myshopify.com` broadly.
- **Curated active roots only** (13): `www.shopify.com`, `admin.shopify.com`,
  `accounts.shopify.com`, `partners.shopify.com`, `api.shopify.com`,
  `checkout.shopify.com`, `help.shopify.com`, `developers.shopify.com`,
  `shop.app`, `shop.com`, `shopify.plus`, `help.shop.app`, `shopifyinbox.com`.
  Never run broad active scans over `*.shopify.com` (legacy merchant storefronts
  such as `www.<store>.shopify.com` exist there).
- **Exclude dev/staging/preview hosts from scans** unless explicitly confirmed
  eligible: 12 `*.staging.admin.shopify.com` hosts, `alpha.help.shopify.com`,
  `internal.help.shopify.com`, `preview.admin.shopify.com`.
- **Never request archived third-party org paths** found under `shopify.plus`
  (`regima-*`, `culture-kings-usa-inc`, `tf-apparel-pty-ltd-1`, user/store IDs).
  Any authenticated `shopify.plus` check is limited to the owner's own org.
- Never replay archived flow tokens from `accounts.shopify.com` (`lookup`,
  `select`, `session-service/login` states).
- Forbidden: DoS, destructive actions, persistence, credential exfiltration,
  brute force, support/chatbot contact, automated platform submission.
- Active work requires fresh explicit user approval each step (full recon,
  analyzer, any authenticated/PoC probe, JS fetching, new external requests).
  Approval must state exact action, scope, data sent, rate limits, stop
  conditions. Passive recon/monitor and internal reporting are auto-allowed.
- HackerOne submission is human-only. Programs require manual validation and a
  working PoC; AI/auto-scanner-only reports are rejected.
- Secret files (local only, mode 600, never committed or printed):
  `~/.config/bugbounty/shopify.env` (store login) and
  `~/.config/bugbounty/shopify-cookies.txt` (admin cookie jar). The exported
  cookie session expired `2026-12-27T20:12:03Z`; a fresh local export is needed
  before further authenticated browser/curl work. Never paste cookies in chat.

## Current Status (2026-12-31)
Stage: automated coverage complete for the 12 curated production hosts:
baseline manual checks (0 hits), critical/high nuclei per-host batches
(0 hits, ~4h38m), and header recheck (best-practice header observations only,
no impact). Passive monitor refreshed 2026-12-29. Next manual endpoint batch
deferred to a fresh session and still requires explicit approval there. **The
4-item read-only GET/HEAD batch (6 requests total) is now closed: 5 of 6
requests attempted, 4 HTTP responses, 0 candidates. Req 01
(`developers.shopify.com`) → 301 to out-of-scope `https://shopify.dev/`;
req 02–03 `api.shopify.com/graphql` GET+HEAD → 404 generic "Store unavailable";
req 04 help.shop.app article stats → 403 Cloudflare challenge
(`cf-mitigated: challenge`); req 05
`shopifyinbox.com/.well-known/openid-configuration` → `curl` exit 60 TLS
hostname mismatch (no HTTP response); req 06 (`/.well-known/security.txt`) not
sent. Follow-up TLS/DNS characterization of `shopifyinbox.com` completed
2026-12-31 (6/6 ops, no abort trigger, 0 candidates): resolves to
`185.38.109.200`; TLS presents self-signed cert `O=comhostnew-proxy,
CN=localhost` (notBefore 2026-08-14; SANs localhost/127.0.0.1/::1); HTTP and
HTTPS `301` redirect to out-of-scope `http://meadh-nxo.info/shopifyinbox.com?...`
(not followed). CT history shows Shopify-era GTS certs last expired
2026-05-04. Assessment: consistent with decommissioning/third-party parking;
no security impact demonstrated.**
No confirmed findings; no `vulns/vulns-*.json` exists yet; lifecycle
`lead → validated → poc_ready → reported` none reached.

### Completed
- Repo `main` pushed through `27f7d5b`; offline tests: 228 passed, 0 failed
  (`bash tests/run-tests.sh`).
- Passive baseline recon 2026-12-25: 25,398 in-scope subdomains; passive
  monitor baseline stored in runtime `monitor/`/`state/`.
- Dev store baseline 2026-12-27:
  - Unauth requests to 6 storefront paths → `403` with `cf-mitigated: challenge`
    (Cloudflare), no application response.
  - Single authed curl to `https://admin.shopify.com/store/basil022-research`
    → `200` admin shell.
  - Stage 2A browser baseline (local headless Chromium/Playwright, approved)
    → authenticated Home `200`, `basil022-research · Home · Shopify Plus`, no
    challenge; unauth control redirected toward `/login` and was blocked by
    scope lock. No vulnerability candidate. Evidence:
    runtime `scan/2026-12-27/store-authenticated/admin-browser-results.json`
    and screenshots (mode 600, not committed).
- Active recon 2026-12-27 (approved, 13 curated roots; limited threads):
  - 28 in-scope subdomains (0 new), 24 live hosts (12 staging 403 + 12
    production), 3,446 raw URL lines → 3,413 in-scope after scope filter
    (dropped 32 apex `shopify.com`, 1 `www.shopifyinbox.com`).
  - Ports: only 80/443 open on live hosts (nmap top 10, `-T2`).
  - No vulnerability candidates. Runtime output:
    `recon/2026-12-27/` (`summary.md`, `live_urls.txt`, `all_subdomains.txt`,
    `endpoints.txt`, `gau_urls.txt`).
- Analyzer hardening (commits `39b1225`, `5d8aba9`, `27f7d5b`), runtime copies
  synced:
  - Manually follows redirects hop-by-hop **only in scope**; logs blocked ones
    to `scope_blocked_redirects.txt`; skips header finding for blocked hosts.
  - Nuclei uses `-dr` (disable redirects) and `-rl "$NUCLEI_RATE_LIMIT"`.
  - Optional `MANUAL_CHECK_DELAY` seconds between manual curl probes.
- Approved production-only analyzer pass 2026-12-29 (explicit user approval;
  12 production hosts; `NUCLEI_RATE_LIMIT=5`, `MANUAL_CHECK_DELAY=0.5`):
  - Nuclei counts 0 CVE/exposure/misconfig/takeover but **no nuclei coverage**:
    all four runs aborted with `no templates provided for scan` because
    `nuclei-templates` v10 keeps categories under `http/` (`cves/` bare path
    resolves to nothing).
  - Manual baseline-aware checks: 0 hits; 88 informational redirects
    (62×301, 26×302) on 5 hosts; 0 out-of-scope redirects followed.
  - Header check **inconclusive**: no final headers captured for all 12 hosts
    (likely curl timeout); empty `missing_headers.txt` is not a clean result.
  - Outputs copied to runtime `scan/2026-12-29/` (identical to workspace);
    `scan/2026-12-27/` untouched. No candidates; no `vulns/` file.
- Template-path fix (2026-12-29): analyzer now uses
  `http/{cves,exposures,misconfiguration,takeovers}/` in
  `targets/shopify/run-analyzer.sh`, runtime, workspace, and `ANALYZER.md`;
  agents re-synced; offline tests 228 passed, 0 failed.
- Passive monitor refresh 2026-12-29 (auto-allowed, baseline `2026-12-29-0522`):
  - CT diff: 879 new subdomains recorded only (819 `shopifycloud.com`, 58
    `shopifycs.com`, 2 `pci.shopifyinc.com`); no probing.
  - CVEs: 0 new high; DNS: first baseline (24 records), no changes.
  - `crt.sh` HTTP 502 skipped 8 roots without disturbing baselines
    (`shopify.plus`, `shop.app`, `shop.com`, `help.shop.app`, `shopifyinbox.com`,
    `basil022-research.myshopify.com`, `shopifysvc.com`, `shopify.io`).
  - Outputs runtime `monitor/summary-2026-12-29-0522.md`, `monitor/ct_new.txt`.
- Approved critical/high nuclei per-host + header recheck 2026-12-29 (explicit
  user approval, non-destructive; 12 production hosts; `NUCLEI_SEVERITY=critical,high`,
  `NUCLEI_RATE_LIMIT=5`, redirects disabled, no auth/POST/manual re-probes):
  - Header recheck `runtime scan/2026-12-29-hdr/`: 11/12 hosts missing at least
    one best-practice header (CSP/XFO/XCTO/Referrer-Policy/Permissions-Policy/HSTS);
    `developers.shopify.com` redirected out of scope to `https://shopify.dev`
    and was blocked/not followed; no curl errors. Intermittent response variation
    between runs (accounts.shopify.com, help.shopify.com, beta.help.shopify.com
    403↔200). Header observations only — no impact, not candidates.
  - Critical/high nuclei batches `runtime scan/2026-12-29-n01..n12/` (one host
    each, sequential; total ~4h38m, mean ~23m9s/host): **0** CVE / exposure /
    misconfiguration / takeover hits; takeover template ran once on the 13
    production subdomains (0 hits); no stop conditions; all stderr files empty;
    each `hosts.txt` had exactly 1 in-scope host.
  - Script extended with env `NUCLEI_SEVERITY`, `SKIP_NUCLEI`,
    `SKIP_MANUAL_CHECKS` and `header_check_status.txt` diagnostics; offline
    tests 228 pass; runtime/workspace copies synced.
  - Outputs copied to runtime `scan/2026-12-29-hdr` and `scan/2026-12-29-n01..n12`
    (diff-verified); earlier dirs untouched. No candidates; no `vulns/` file.
- Approved manual endpoint batch 2026-12-29 (partial, 1 of 6 requests sent):
  `vuln-analyzer` PASSed local `scope-guard.sh` checks for all 4 hosts, then
  sent only item 1 — `GET https://developers.shopify.com/services/find_subdomain.json`
  → `301`, `Location: https://shopify.dev/` (out-of-scope; not followed;
  generic Cloudflare 301 body, 167 bytes; no sensitive data, no 429/5xx).
  Per the approved stop condition the batch stopped immediately with no
  retries; remaining 5 requests (api.shopify.com `/graphql` GET+HEAD,
  help.shop.app stats/view.json, shopifyinbox.com 2× `.well-known`) NOT sent.
  0 candidates; no `vulns/` file. Outputs runtime
  `scan/2026-12-29-endpoints/` (`scope_check.txt`, `requests.txt`, `raw/`,
  `summary.md`; mode 600).
- Resume of approved manual endpoint batch 2026-12-31 (3 of 5 resume requests
  sent; 4 of 6 overall): local scope re-check PASS for the 3 hosts;
  `GET` and `HEAD https://api.shopify.com/graphql` → `404` generic Shopify
  "Store unavailable" HTML (no redirect; normal `_shopify_essential` set-cookie
  in raw headers only; no sensitive data in summary); `GET
  https://help.shop.app/api/v2/help_center/en-us/articles/360057799931/stats/view.json`
  → `403` Cloudflare challenge (`cf-mitigated: challenge`, "Verifying your
  connection..." page), which triggered the approved batch-abort stop
  condition. No retries; last 2 requests (`shopifyinbox.com/.well-known/
  openid-configuration`, `/.well-known/security.txt`) NOT sent. 0 candidates;
  no `vulns/` file. Artifacts updated in runtime
  `scan/2026-12-29-endpoints/` (mode 600).
- Final endpoint batch segment 2026-12-31 (req 05 of 6 attempted): scope check
  PASS for `shopifyinbox.com`; `GET https://shopifyinbox.com/.well-known/openid-configuration`
  failed during TLS validation — `curl` exit 60, `SSL: no alternative
  certificate subject name matches target hostname 'shopifyinbox.com'`, HTTP
  status 000 (no response), empty raw headers/body files retained. Approved
  batch-abort stop condition (timeout/network error) fired; no retry; req 06
  (`/.well-known/security.txt`) NOT sent. Overall batch: 5 of 6 attempted, 4
  HTTP responses (req 01–04), 1 TLS failure (req 05), 1 not attempted (req 06);
  0 candidates; no `vulns/` file. Local passive CT review: `shopifyinbox.com`
  has 208 CT entries; latest issued 2026-02-03 (GTS WE1/WR1; SAN
  `shopifyinbox.com` / `www.shopifyinbox.com`), expired 2026-05-04; older
  certs used CN `inbox.shopify.com` / `inbox-web-client-host.shopifycloud.com`.
  Host was not live in 2026-12-27 recon. Observation only — not a candidate.
- Local recon endpoint review (passive, no network) noted future
  approval-gated manual endpoints: `developers.shopify.com/services/find_subdomain.json`,
  `api.shopify.com/graphql` + `/auth/*` scope URLs, `help.shopify.com` /
  `help.shop.app` API paths (help.shop.app appears Zendesk-backed), and
  `shopifyinbox.com/.well-known/*`. Archived accounts tokens not replayed;
  `shopify.plus` third-party org paths untouched.
- Repo summaries:
  - `targets/shopify/recon/latest-summary.md` (passive + active recon + monitor)
  - `targets/shopify/scan/latest-scan-summary.md` (store baseline + Stage 2A +
    production analyzer pass + critical/high nuclei/header follow-up)

### Blocked / Not Done
- High-signal manual follow-up: automated surface on the 12 curated hosts is
  exhausted with 0 hits; any targeted endpoint probes require fresh explicit
  approval (see Next Action).
- `shopifyinbox.com`: TLS/DNS characterization (2026-12-31) indicates a
  decommissioned / third-party parked domain (self-signed `CN=localhost` cert,
  HTTP(S) 301 to out-of-scope parking URL; last CT cert expired 2026-05-04);
  0 candidates. Human-only follow-up: confirm ownership / stale scope with the
  program if still listed as Eligible. No further agent testing planned.
- Authenticated admin follow-up (read-only page walk / permission boundaries):
  **unblocked 2026-12-31** — user created a custom Store role with only the
  `Home` permission and a staff Admin user on `basil022-research` (second
  controlled email, invite accepted in a separate browser profile). Staff
  cookie jar saved locally at `~/.config/bugbounty/shopify-staff-cookies.txt`
  (mode 600; Netscape format converted locally from browser table export; 4
  `.shopify.com` cookies: `_merchant_analytics`, `_merchant_essential`,
  `_shopify_s`, `_shopify_y`; values never printed/committed). Staff-session
  verification GET succeeded 2026-12-31: `200` authenticated admin shell for
  `basil022-research`, store handle present, staff/non-owner identity
  (`isShopifyStaff:false`), no Settings nav markers in static HTML; 0
  candidates. Artifacts runtime `scan/2026-12-31-staff-admin/` (mode 600).
  `_shopify_s` expires 2026-12-31T08:26:04Z — fresh staff cookie export needed
  before the next authenticated batch.
- Any PoC/validation: none; no `vulns/` candidates.
- Optional passive monitor retry for the 8 roots skipped by crt.sh 502
  (auto-allowed).

## Next Action (Approval Required — High-Signal Manual Follow-up)
Automated coverage of the 12 curated hosts is complete with zero hits; the next
step is a narrowly scoped manual review, not more broad scanning. Workspace
remains `~/bugbounty/targets/shopify/state/analyzer-prod-workspace/target/`;
outputs are in runtime `scan/2026-12-29-hdr` and `scan/2026-12-29-n01..n12`.

**Status (2026-12-31): BATCH CLOSED AS APPROVED — 5 of 6 requests attempted,
4 HTTP responses, 0 candidates.** Req 01 (`developers.shopify.com` → `301`
out-of-scope `https://shopify.dev/`, not followed); req 02–03
`api.shopify.com/graphql` GET+HEAD → `404` "Store unavailable" HTML; req 04
help.shop.app article stats → `403` Cloudflare challenge; req 05
`shopifyinbox.com/.well-known/openid-configuration` → `curl` exit 60 TLS
hostname mismatch (`SSL: no alternative certificate subject name matches
target hostname 'shopifyinbox.com'`), no HTTP response, stop condition fired;
req 06 (`security.txt`) NOT sent. Results in runtime
`scan/2026-12-29-endpoints/`. **Follow-up: `shopifyinbox.com` TLS/DNS
characterization completed 2026-12-31 (6/6 ops, 0 candidates; see below).
Authenticated admin track unblocked 2026-12-31: limited staff account (`Home`
custom role only) created and staff cookie jar saved locally (mode 600).
Staff-session verification GET succeeded 2026-12-31 (`200` authenticated
admin shell for `basil022-research`, staff/non-owner identity; 0 candidates;
runtime `scan/2026-12-31-staff-admin/`). First permission-boundary page walk
(9 pages, 2026-12-31) completed: all `200` admin shell, 0 blocked requests,
0 stop triggers, 0 candidates — but content areas were still loading at the
~2s capture (settings/payments/themes/domains/orders/products blank;
`/settings/users` 404; `/customers` requesting an `ineligible404` asset).
The longer-settle re-run completed: Settings opened Organization > Users
showing only the signed-in staff account; human confirmed this is expected
UI behavior — `FIND-2026-12-31-001` closed as expected (not a vulnerability);
0 open candidates. Expanded route sweep 2027-01-02 (1 discovery + 20 routes):
all 20 restricted admin routes returned explicit permission-denied pages; 0 new
candidates. Settings-section sweep (≤16 routes: general/plan/billing/checkout/
customer_accounts/shipping/taxes/locations/markets/apps/notifications/policies
+ rollouts/analytics) approved 2027-01-02 and delegated; result pending.**
Exact batch = 6 requests (5 GET + 1 HEAD) on 4 allowlisted hosts:
`developers.shopify.com` and `help.shop.app` (2 of the 12 live production
hosts) plus `api.shopify.com` and `shopifyinbox.com` (2 curated allowlisted
roots not live in the 2026-12-27 active recon). All hosts re-verified against
`scope-domains.txt`. **Resume amendment (approved): an item's out-of-scope
redirect is recorded, not followed, and the batch continues to the next
approved item; batch-abort stays 429/challenge/5xx/timeout/sensitive data.**

Proposed first approval batch (≤10–15 read-only unauthenticated GET/HEAD
requests total, ~1 req/s, no cookies/auth, no POST, no custom payloads, stop on
429/challenge/5xx; never follow out-of-scope redirects):
1. `GET https://developers.shopify.com/services/find_subdomain.json` — DONE
   2026-12-29: `301`, `Location: https://shopify.dev/` (out-of-scope, not
   followed; generic Cloudflare 301 page). No candidate.
2. `GET/HEAD https://api.shopify.com/graphql` — DONE 2026-12-31: both returned
   `404` with a generic Shopify "Store unavailable" HTML page (no redirect, no
   sensitive data). No candidate; no POST/introspection attempted.
3. `GET https://help.shop.app/api/v2/help_center/en-us/articles/360057799931/stats/view.json`
   — DONE 2026-12-31: `403` Cloudflare challenge (`cf-mitigated: challenge`,
   "Verifying your connection..." page; no application response). Batch-abort
   stop condition triggered here; no candidate. help.shop.app appears
   Zendesk-backed (still listed in policy scope; confirm third-party-backed
   eligibility before reporting).
4. `GET https://shopifyinbox.com/.well-known/openid-configuration` and
   `/.well-known/security.txt` — PARTIAL 2026-12-31: first request → `curl`
   exit 60 TLS hostname mismatch (no HTTP response); batch aborted; second
   request (`/.well-known/security.txt`) NOT sent. Follow-up TLS/DNS
   characterization completed 2026-12-31 (below): resolves to `185.38.109.200`,
   self-signed `CN=localhost` cert, HTTP(S) `301` to out-of-scope parking
   redirect; assessed decommissioned/parked — 0 candidates. Two requests,
   non-core medium scope. (`shopifyinbox.com` was not live in 2026-12-27
   recon.)
- Not in first batch: archived `accounts.shopify.com` state/verify tokens,
  `shopify.plus` third-party org paths, authenticated store/admin requests,
  staging/dev hosts.
- Stop conditions: abort on persistent 429/Cloudflare challenge, 5xx/network
  spike; never follow out-of-scope redirects; do not retry storms.
- Delegation: Lead asks approval first, then delegates to `finding-validator`
  (or `vuln-analyzer` for pure probing) with exact URLs/method/limits; only the
  Lead delegates. Any candidate stays `lead`, `verified: false` until approved
  validation.

### COMPLETED 2026-12-31 — `shopifyinbox.com` TLS/DNS characterization (read-only; 0 candidates)
Status: 6 of 6 approved ops performed, no abort trigger; scope check PASS
(`=shopifyinbox.com`, 13 allow / 10 deny, no deny match). Artifacts in runtime
`scan/2026-12-31-shopifyinbox-tls/` (mode 600: `scope_check.txt`, `dns.txt`,
`tls.txt`, `http_plain.headers/.body`, `https_head.headers`, `operations.txt`,
`summary.md`). `dig` unavailable — per-record lookups used `resolvectl query`
(A/AAAA/CNAME; `--cname=no` caveat noted in summary).
Results:
- DNS tooling: `resolvectl` returned no A/AAAA/CNAME RR (exit 1), yet ops 4–6
  resolved `shopifyinbox.com` to `185.38.109.200` (raw DNS record type not
  captured; no further DNS queries approved).
- TLS (op 4): connected `185.38.109.200`; TLSv1.3; self-signed cert,
  verification error 18; subject/issuer `O=comhostnew-proxy, CN=localhost`;
  serial `833098ED22291A5B8EA4C3576CDD9EC5`; notBefore 2026-08-14 19:07:07Z,
  notAfter 2036-08-14; SANs `DNS:localhost`, `IP:127.0.0.1`, `IP:::1`; not in CT.
- HTTP (op 5) and HTTPS HEAD `-k` (op 6): both `301` to
  `http://meadh-nxo.info/shopifyinbox.com?adTagId=2e358950-a8f0-11eb-9027-0a0e703b78cf&fallbackUrl=https%3A%2F%2F4943999.com`
  (out-of-scope; NOT followed); no `Server` header; plain-HTTP body 160 B.
- CT comparison (local, 208 rows): last publicly trusted certs 2026-02-03 →
  2026-05-04 (GTS WE1/WR1, `shopifyinbox.com` / `www.shopifyinbox.com`); no
  entries after 2026-05-01; current self-signed serial absent. No local
  references to `shopifyinbox.com` from other hosts (GAU/recon) and no other
  known subdomains beyond the apex.
Assessment: most consistent with a decommissioned/third-party parked domain
(parking-style redirect with adTagId/fallbackUrl). No Shopify trust
relationship, auth flow, user data, or exploitable impact demonstrated —
**candidate lead: NO**; no `vulns/` file created. Human follow-up only: if the
program still lists `shopifyinbox.com` as Eligible, the human may confirm with
the program whether the domain is intentionally decommissioned / flag stale
scope. No further agent requests on `shopifyinbox.com` without new approval.

## Queued Work After Analyzer
1. Automated analyzer coverage on the 12 production hosts is complete (manual
   baseline pass, critical/high nuclei per-host batches, header recheck):
   0 candidates. Follow-up manual endpoint batch closed 2026-12-31: 5 of 6
   requests attempted, 4 HTTP responses, 0 candidates; stopped on approved
   redirect/challenge/TLS-error stop conditions. `shopifyinbox.com` TLS/DNS
   characterization completed 2026-12-31: 6/6 ops, no abort; self-signed
   `CN=localhost` cert, resolved `185.38.109.200`, HTTP(S) 301 to out-of-scope
   parking URL (not followed); assessed decommissioning/parking — 0 candidates.
   If a candidate emerges, request `finding-validator` reproduction/PoC
   approval. Never treat scanner output as verified.
2. Passive monitor refresh completed 2026-12-29 (879 new subdomains recorded,
   0 high CVEs, DNS baseline). Optional passive retry of the 8 roots skipped by
   crt.sh HTTP 502 is auto-allowed.
3. Authenticated admin track (staff session proven; follow-up approval needed):
   - DONE 2026-12-31: custom Store role with only `Home` permission + staff
     Admin user on `basil022-research` (second controlled email, invite/OTP
     in a separate browser profile).
   - Staff cookie jar `~/.config/bugbounty/shopify-staff-cookies.txt` (mode
     600; refreshed 2026-12-31 08:33Z, 3 `.shopify.com` cookies:
     `_merchant_analytics`, `_merchant_essential`, `_shopify_y`; none
     expired; `_shopify_s` not present/not needed; values never printed).
   - DONE 2026-12-31: verification GET → `200` admin shell, staff/non-owner
     identity; artifacts runtime `scan/2026-12-31-staff-admin/` (mode 600).
   - DONE 2026-12-31: first permission-boundary page walk (9 pages) → all
     `200` admin shell, 0 blocked requests, 0 stop triggers, 0 candidates;
     content areas still loading at ~2s capture (`/settings/users` 404;
     `/customers` requesting an `ineligible404` illustration asset).
     Artifacts runtime `scan/2026-12-31-staff-permwalk/` (mode 600/700).
     Inconclusive on the permission boundary.
   - DONE 2026-12-31: longer-settle re-run completed 9/9. Settings opened
     Organization > Users showing only the signed-in staff account; human
     confirmed 2027-01-01 this is expected UI behavior. `FIND-2026-12-31-001`
     closed as expected behavior (`triage_disposition: closed_expected_behavior`
     in runtime `vulns/vulns-2026-12-31.json`); do not submit.
   - DONE 2027-01-02: expanded route sweep (1 discovery load + 20 selected
     discovered routes, sequential, long settle) — all 20 restricted top-level
     admin routes returned explicit permission-denied pages; no data rendered,
     0 blocked requests, no stop triggers, 0 new candidates. Discovery
     re-corroborated the own-account Users page only (existing closed lead).
     Artifacts runtime `scan/2027-01-01-staff-route-sweep/` (mode 600/700).
     5 discovered routes not selected (cap): `/rollouts`, `/analytics`,
     `/analytics/reports`, `/analytics/live`, `/settings/organization-account/<id>`.
     Settings section links (General/Plan/Billing/Checkout/Customer accounts/
     Shipping/Taxes/Locations/Markets/Apps/Sales channels) were not `<a href>`
     anchors and were not tested.
   - IN PROGRESS (approved 2027-01-02, delegated to `vuln-analyzer`):
     Settings-section sweep — Step A discovery load to read settings-nav route
     attributes; Step B direct-load ≤16 routes (`/settings/general`, `/plan`,
     `/billing`, `/checkout`, `/customer_accounts`, `/shipping`, `/taxes`,
     `/locations`, `/markets`, `/apps`, `/notifications`, `/policies`,
     `/rollouts`, `/analytics`, `/analytics/reports`, `/analytics/live`) with
     long settle and same guardrails; candidate if any renders real data.
     Output runtime `scan/2027-01-02-settings-sweep/` (mode 600/700). Still
     open: Themes retry needs explicit scope OK for
     `online-store-web.shopifyapps.com`; Sidekick probe queued.
4. If a validated finding emerges: ask approval for `finding-validator` safe PoC,
   then `report-writer` internal draft; human submits manually.

## Session Template for New Sessions
Use a fresh `bounty-lead` session with a short prompt:
> Read `targets/shopify/HANDOFF.md` and `targets/shopify/INDEX.md` first.
> Continue the Shopify hunt. Current task: `<one bounded task>`. Follow the
> scope/approval rules in `AGENTS.md` and the target scope files. Do not repeat
> completed recon. Update `HANDOFF.md` and artifacts when done.

## Session Log
- 2026-12-25: Passive recon + monitor baseline.
- 2026-12-27: Store baseline, Stage 2A browser baseline, active recon, analyzer
  scope-redirect/nuclei hardening, URL filtering fix.
- 2026-12-29: Created cross-session handoff + persistent production-only
  analyzer workspace; corrected staging host count in recon summary.
- 2026-12-29 (later): Approved production-only analyzer pass on 12 hosts
  (0 manual hits, 88 informational redirects; nuclei aborted on template paths,
  header check inconclusive); fixed template paths to `http/...` + re-synced
  agents/tests (228 pass); passive monitor refresh (879 CT additions, 8 crt.sh
  502 roots skipped). No confirmed findings; no `vulns/` file.
- 2026-12-29 (follow-up): Approved critical/high nuclei per-host batches
  (`n01`–`n12`) + header recheck (`hdr`) on 12 production hosts; 0 nuclei hits
  (~4h38m total at 5 req/s, no stop events/errors); header observations only
  (11/12 missing best-practice headers; developers.shopify.com out-of-scope
  redirect blocked); script gained `NUCLEI_SEVERITY`/`SKIP_NUCLEI`/
  `SKIP_MANUAL_CHECKS` + header diagnostics; new runtime scan dirs copied
  (diff-verified). No candidates; local passive review noted manual-follow-up
  endpoints for future approval.
- 2026-12-29 (end): User asked to continue the proposed manual endpoint batch
  in a new session; no active requests were run in this session. Fresh session
  must obtain explicit approval for the 4-item GET/HEAD batch in Next Action.
- 2026-12-29 (approval request): Fresh session presented the pending 4-item
  read-only GET/HEAD manual endpoint batch (6 requests total, 4 hosts:
  `developers.shopify.com`, `api.shopify.com`, `help.shop.app`,
  `shopifyinbox.com`) to the user after re-verifying the hosts against
  `scope-domains.txt` and prior recon/scan outputs (all 5 URLs already in
  passive `recon/2026-12-27/endpoints.txt`; none probed in prior analyzer runs).
  Awaiting explicit user approval before any active request or delegation. No
  requests sent; no new scan artifacts; no `vulns/` file.
- 2026-12-29 (approved): User replied "proceed" — explicit approval for the
  exact 6-request (5 GET + 1 HEAD) 4-host batch. Lead delegated the bounded
  batch to `vuln-analyzer` with scope verification, >=1s spacing, no redirect
  following, no retries, and stop conditions; results pending in runtime
  `scan/2026-12-29-endpoints/`.
- 2026-12-29 (batch partial): `vuln-analyzer` confirmed scope check PASS for all
  4 hosts and sent 1 of 6 requests — `GET https://developers.shopify.com/services/find_subdomain.json`
  → `301` `Location: https://shopify.dev/` (out-of-scope; not followed; generic
  301 page; no sensitive data/429/5xx). Approved out-of-scope-redirect stop
  condition fired; batch stopped with no retries; remaining 5 requests (items
  2–4) NOT sent; 0 candidates; no `vulns/` file. Artifacts runtime
  `scan/2026-12-29-endpoints/` (mode 600). Resuming items 2–4 needs fresh
  explicit user approval.
- 2026-12-31 (resume approved): User replied "Go ahead and continue" —
  explicit approval to resume the remaining 5 requests (items 2–4) with
  per-item out-of-scope redirect handling (record, don't follow, continue;
  batch-abort unchanged). Lead delegated the bounded resume to `vuln-analyzer`
  in the same session; results pending in runtime `scan/2026-12-29-endpoints/`.
- 2026-12-31 (resume partial): `vuln-analyzer` scope re-check PASS and sent 3
  of 5 resume requests: `api.shopify.com/graphql` GET+HEAD → `404` generic
  Shopify "Store unavailable" page (no redirect); `help.shop.app` article
  stats → `403` Cloudflare challenge (`cf-mitigated: challenge`), triggering
  the approved batch-abort stop condition (no retries). Overall 4 of 6 sent;
  last 2 (`shopifyinbox.com` `.well-known/openid-configuration` and
  `/.well-known/security.txt`) NOT sent and need fresh explicit approval.
  0 candidates; no `vulns/` file. Artifacts updated in runtime
  `scan/2026-12-29-endpoints/` (mode 600).
- 2026-12-31 (final 2 approved): User replied "Continue. Go for it." —
  explicit approval for the final 2 requests (`shopifyinbox.com`
  `.well-known/openid-configuration` + `.well-known/security.txt`). Lead
  delegated them to `vuln-analyzer` in the same session with the same limits
  and stop conditions; results pending in runtime `scan/2026-12-29-endpoints/`.
- 2026-12-31 (final segment): `vuln-analyzer` scope check PASS for
  `shopifyinbox.com`; req 05 `GET /.well-known/openid-configuration` failed at
  TLS validation (`curl` exit 60, no SAN matching `shopifyinbox.com`, HTTP 000,
  empty raw files). Batch-abort stop condition fired; no retry; req 06
  `/.well-known/security.txt` NOT sent. Batch closed: 5 of 6 attempted, 4 HTTP
  responses, 0 candidates, no `vulns/` file. Local passive CT review: 208 CT
  entries, latest certs 2026-02-03→2026-05-04. Proposed TLS/DNS
  characterization of `shopifyinbox.com` awaits fresh approval.
- 2026-12-31 (TLS/DNS characterization approved): User replied "Continue. Go
  for it." — explicit approval for the bounded read-only `shopifyinbox.com`
  characterization (≤6 network ops: dig A/AAAA/CNAME, one `openssl s_client`
  cert capture, one plain-HTTP GET, one HTTPS `HEAD` with `-k`; exact host
  only, no subdomains, no POST, no redirects, ~1/s, abort on
  429/challenge/5xx/timeout/sensitive data). Lead delegated to
  `vuln-analyzer` in the same session; outputs expected in runtime
  `scan/2026-12-31-shopifyinbox-tls/`.
- 2026-12-31 (TLS/DNS characterization completed): `vuln-analyzer` performed
  6/6 approved ops on `shopifyinbox.com` (scope PASS; no abort trigger; 0
  candidates). Resolved `185.38.109.200`; TLS self-signed
  `O=comhostnew-proxy, CN=localhost` cert (serial 833098…9EC5, valid
  2026-08-14→2036-08-14, SANs localhost/127.0.0.1/::1); HTTP and HTTPS HEAD
  both `301` to out-of-scope
  `http://meadh-nxo.info/shopifyinbox.com?...&fallbackUrl=https%3A%2F%2F4943999.com`
  (not followed). CT: last GTS certs expired 2026-05-04; current serial absent.
  Assessment: decommissioned/third-party parked domain; no security impact
  demonstrated; no `vulns/` file. Artifacts runtime
  `scan/2026-12-31-shopifyinbox-tls/` (mode 600). Human follow-up only:
  confirm ownership/stale scope with program if still listed.
- 2026-12-31 (staff verification approved): User replied "Go for it!" —
  explicit approval for exactly one read-only `GET
  https://admin.shopify.com/store/basil022-research` with the local staff
  cookie jar (no redirect follow, no retries, 20s timeout, stop on
  429/challenge/5xx/timeout/sensitive data). Lead delegated to
  `vuln-analyzer`; outputs runtime `scan/2026-12-31-staff-admin/` (mode 600).
- 2026-12-31 (staff verification result): `vuln-analyzer` scope check PASS for
  `admin.shopify.com`; cookie metadata PASS (4 `.shopify.com` cookies, mode
  600, pre-expiry check PASS at 08:01:58Z; values never read into output).
  Sent exactly 1 request at 08:02:18Z: `GET
  https://admin.shopify.com/store/basil022-research` → curl exit 0, HTTP `200`
  `text/html` 35,042 B, no redirect, no `cf-mitigated`, server `envoy`.
  Local body analysis: authenticated admin bootstrap shell true, login page
  false, store handle present, identity email differs from owner reference,
  `isShopifyStaff:false`; no Settings nav/permission markers in static HTML
  (SPA caveat; no JS/API fetched). No stop trigger; 0 candidates; no `vulns/`
  file. Artifacts runtime `scan/2026-12-31-staff-admin/` (mode 600).
- 2026-12-31 (fresh staff cookies + permission-boundary walk approved):
  User re-exported staff cookies to Downloads (3 `.shopify.com` cookies:
  `_merchant_analytics`, `_merchant_essential` fresh values, `_shopify_y`
  same as prior, none expired); Lead converted/secured to
  `~/.config/bugbounty/shopify-staff-cookies.txt` (mode 600, Downloads copy
  removed). User approved ("Continue with the next step. GO!") a bounded
  read-only permission-boundary page walk via Playwright headless Chromium:
  9 direct page loads on `admin.shopify.com/store/basil022-research` (home,
  settings, settings/payments, online_store/themes, settings/domains,
  settings/users, customers, orders, products), sequential, >=2s apart, 25s
  timeout, no clicks/typing/state changes; main-frame locked to the store
  path; subrequests allowed only to admin.shopify.com / *.shopify.com /
  *.shopifycdn.com / *.shopifysvc.com / *.shopifycloud.com; stop on
  429/challenge/5xx/timeout/sensitive data. Delegated to `vuln-analyzer`;
  raw artifacts runtime `scan/2026-12-31-staff-permwalk/` (mode 600/700).
  Result pending.
- 2026-12-31 (first permission-boundary page walk result): `vuln-analyzer`
  completed 9/9 pages sequential (>=2s apart, no clicks/typing/forms) via
  Playwright headless Chromium; scope + cookie pre-flight PASS (fresh jar,
  3 cookies, none expired): all 9 main documents HTTP `200` on
  `admin.shopify.com/store/basil022-research`, 0 redirects, 0 blocked
  subrequests/origins (4,359 first-party requests allowed), 0 stop triggers,
  admin shell + identity bootstrap present on all pages, no login pages, no
  permission-denied phrases, no PII/currency/table rows. Content areas were
  still loading at ~2s capture: settings/payments/themes/domains/orders/
  products blank; `/settings/users` 404 not-found; `/customers` had requested
  an `ineligible404Illustration` asset (permission gate likely rendering).
  0 candidates; no `vulns/` file. Artifacts runtime
  `scan/2026-12-31-staff-permwalk/` (mode 600, dir 700): `results.json`,
  `summary.md`, `operations.txt`, `run_batch.js`, 9 PNGs, 9 visible-text
  files, headings files. Result is inconclusive on the permission boundary;
  next is a longer-settle re-run of the same 9 pages pending approval.
- 2026-12-31 (longer-settle re-run approved): User replied "Go" — explicit
  approval for a longer-settle re-run of the same 9 approved pages on
  `admin.shopify.com/store/basil022-research` via Playwright headless
  Chromium. Only changes: wait up to ~20s per page for content to settle
  (rendered content / network idle, stable ~1.5s) before capture; sequential,
  >=3s between pages; 25s navigation timeout. Same guardrails (main frame
  locked to the store path; subrequests only Shopify first-party hosts;
  no clicks/typing/forms/API calls; stop on 429/challenge/5xx/nav error/
  login redirect/unexpected sensitive data). Delegated to `vuln-analyzer`;
  output runtime `scan/2026-12-31-staff-permwalk-long/` (mode 600/700).
  Completed 9/9. Payments, Domains, Customers, Orders, and Products showed
  permission-denied messages. Themes remained blank with two subrequests
  blocked; the direct Users path showed an in-app 404. Settings opened the
  Organization Users view with one row matching the authenticated account.
  No other user's data, buyer PII, or elevated capability was demonstrated.
- 2027-01-01 (lead closed; next deep dive proposed): User confirmed the
  Organization Users page (self-only row) is expected UI behavior.
  `FIND-2026-12-31-001` marked `triage_disposition: closed_expected_behavior`
  in runtime `vulns/vulns-2026-12-31.json`; 0 open candidates. Proposed next:
  expanded Home-only staff permission-boundary sweep of the remaining Settings
  and admin routes (discover exact same-store nav hrefs from the rendered
  Settings page, then direct-load up to 20 routes sequentially with the same
  long-settle/guardrail/stop rules). Awaiting explicit approval.
- 2027-01-02 (expanded route sweep result): `vuln-analyzer` completed 21/21
  pages (1 discovery + 20 routes), sequential with >=3s spacing and long
  settle; scope + cookie pre-flight PASS; no stop triggers (no 429/challenge/
  5xx/timeout/login redirect). Discovery on `/settings/organization-account`
  extracted 36 anchors -> 25 eligible same-store paths -> 20 loaded (cap).
  All 20 restricted routes (draft_orders, checkouts, collections,
  products/inventory, purchase_orders, transfers, gift_cards,
  customers/segments, companies, growth, growth/attribution, growth/autopilot,
  growth/campaigns, discounts, content/files, content/metaobjects,
  content/menus, content/articles, markets, catalogs) returned HTTP 200 with
  explicit permission-denied content ("You need permission to view this
  feature" / "doesn't have access to this page"); no restricted data, 0
  blocked requests, 0 new candidates. Discovery page re-rendered the
  own-account Users row only (existing closed lead; no new evidence of
  disclosure). 5 discovered routes not loaded: /rollouts, /analytics,
  /analytics/reports, /analytics/live, /settings/organization-account/<id>.
  Settings section links were not anchors and remain untested. Artifacts
  runtime `scan/2027-01-01-staff-route-sweep/` (mode 600/700). Next: approval
  for Settings-section sweep + 4 unselected routes; Themes retry needs scope
  OK for online-store-web.shopifyapps.com; Sidekick probe queued.
- 2027-01-02 (Settings-section sweep approved + delegated): User replied
  "Continue" — explicit approval for the Settings-section sweep: Step A
  discovery load on `/settings/organization-account` to extract settings-nav
  labels + route-valued attributes (no clicks); Step B direct-load <=16 routes
  (`/settings/general`, `/plan`, `/billing`, `/checkout`, `/customer_accounts`,
  `/shipping`, `/taxes`, `/locations`, `/markets`, `/apps`, `/notifications`,
  `/policies`, `/rollouts`, `/analytics`, `/analytics/reports`,
  `/analytics/live`), sequential, >=3s apart, 25s nav timeout, <=20s settle;
  same store-path lock and Shopify-first-party subresource guardrails; no
  clicks/typing/forms/API calls; stop on 429/challenge/5xx/nav error/login
  redirect/unexpected sensitive data. Delegated to `vuln-analyzer`; output
  runtime `scan/2027-01-02-settings-sweep/`. Result pending. User also asked
  whether any money-making findings exist — answered: none yet (0 confirmed,
  0 open leads).
