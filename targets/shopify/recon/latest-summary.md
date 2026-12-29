# Recon Summary — Shopify (Passive Baseline)
Date: 2026-12-25
Mode: passive (subfinder + crt.sh; no requests to Shopify hosts)
Scope: `targets/shopify/scope-domains.txt` (Shopify HackerOne, snapshot 2026-11-11)
Runtime output: `~/bugbounty/targets/shopify/recon/2026-12-25/`

## Stats
- Total unique in-scope subdomains: **25,398**
  - subfinder: 24,808
  - crt.sh: 694 (partial; see caveats)
- Live hosts probed: 0 (passive mode)
- Endpoints discovered: 0 (passive mode)
- New subdomains: N/A (first run)

## Subdomains by Root
| Root | Count |
|------|------:|
| `shopifysvc.com` | 15,143 |
| `shopifycloud.com` | 6,900 |
| `shopify.com` | 1,288 |
| `shopify.io` | 1,283 |
| `shopifykloud.com` | 707 |
| `shopifycs.com` | 62 |
| `pci.shopifyinc.com` | 11 |
| `help.shop.app` | 1 |
| `shop.app` | 1 |
| `shop.com` | 1 |
| `shopifyinbox.com` | 1 |

## Passive Surface Highlights
- Core first-party hosts present: `www.shopify.com`, `admin.shopify.com`,
  `accounts.shopify.com`, `partners.shopify.com`, `api.shopify.com`,
  `checkout.shopify.com`, `help.shopify.com`, `developers.shopify.com`,
  `shop.shopify.com`, `mcp.shopify.com`, `store.shopify.com`,
  `themes.shopify.com`, `pay.shopify.com`, `plus.shopify.com`,
  `money.shopify.com`, `app.shopify.com`, `apps.shopify.com`.
- Admin/help staging and preview names: 11 `*.staging.admin.shopify.com` hosts,
  `preview.admin.shopify.com`, `alpha.help.shopify.com`, `beta.help.shopify.com`,
  `internal.help.shopify.com`.
- Sidekick-related subdomains: `sidekick.shopify.com`, `sidekick-server.shopify.com`,
  `sidekick-staging-1..40.shopify.com`, `sidekick-evals.shopify.com`,
  `sidekick-canary-zero.shopify.com`.
- Cloud wildcard roots contain large generated app-platform namespaces
  (`*.shopifysvc.com`, `*.shopifycloud.com`, `*.shopifykloud.com`); many may be
  dev/test or third-party apps that Shopify excludes. Host-by-host review is
  required before any active testing.

## Caveats / Safety Notes
- **Merchant storefronts found under `*.shopify.com`:** e.g.
  `www.amesfarm.shopify.com`, `www.bluarch.shopify.com`,
  `www.brightgatejewelry.shopify.com`, `www.everythinguts.shopify.com` and many
  legacy `<store>.shopify.com` hosts. They match the wildcard syntactically but
  are **not to be probed**: HackerOne program rules forbid testing stores we did
  not create. Active recon must use curated first-party host roots, never the
  broad `shopify.com` root / wildcard list.
- **CT incomplete:** crt.sh failed (rate limit / HTTP error) for `shopify.com`,
  `shopify.plus`, `help.shop.app`, `shopifycloud.com`, `shopifysvc.com`, and
  `shopify.io`; retry later.
- **Wildcard exclusions:** policy excludes dev/test and third-party apps under
  cloud wildcards (e.g. `devdegree.shopifycloud.com`,
  `vendorvoice.shopifycloud.com`, `nsolid-test-console.shopifycloud.com`). Review
  each candidate before testing.
- No active requests were made to Shopify hosts in this run.

## Active Recon (curated first-party roots) — 2026-12-27
Approval: explicit user approval for full/active recon against 13 curated
first-party roots only (no broad `*.shopify.com` target list).
Runtime output: `~/bugbounty/targets/shopify/recon/2026-12-27/`
Runner: `HTTPX_THREADS=3 NMAP_TIMING=2 NMAP_TOP_PORTS=10 MAX_URLS=2000 GAU_THREADS=2`
Roots: `www.shopify.com admin.shopify.com accounts.shopify.com partners.shopify.com api.shopify.com checkout.shopify.com help.shopify.com developers.shopify.com shop.app shop.com shopify.plus help.shop.app shopifyinbox.com`

### Stats
- In-scope subdomains: **28** (0 new vs passive baseline)
- Live hosts (httpx): **24**
- URL discovery: **3,413 in-scope URLs** after post-run scope filtering
  (3,446 raw lines; dropped 33 out-of-scope lines: 32 apex `shopify.com`,
  1 `www.shopifyinbox.com`)
- Open ports (nmap `-T2 --top-ports 10`): only 80/443 on live hosts
- CT (crt.sh): partial; failed for `admin.shopify.com`, `api.shopify.com`,
  `shop.com`, `shopify.plus`, `help.shop.app`

### Notable live observations (no vulnerability candidates yet)
- `www.shopify.com` — 200 (marketing site)
- `help.shopify.com` — 302; `beta.help.shopify.com` — 301; `help.shop.app`,
  `accounts.shopify.com` — 403 Cloudflare challenge
- `developers.shopify.com` — 301 (redirect likely leaves scope; analyzer now
  refuses out-of-scope redirects)
- `partners.shopify.com`, `shop.app`, `newhelp.shopify.com` — 301
- `checkout.shopify.com`, `beta-help.shopify.com`, `classic-help.shopify.com`
  — 404 "Store unavailable"
- 12 `*.staging.admin.shopify.com` hosts — 403/access denied (staging/dev;
  excluded from analyzer)
- URL buckets: `help.shop.app` 2,000; `developers.shopify.com` 785;
  `shopify.plus` 284; `accounts.shopify.com` 95; `api.shopify.com` 150
  (incl. HTTP :80); `www.shopify.com` 77; `shopifyinbox.com` 15;
  `admin.shopify.com` 1

### Safety notes
- Archived `shopify.plus` URLs reference third-party organizations
  (`regima-*`, `culture-kings-usa-inc`, `tf-apparel-pty-ltd-1`, user/store IDs)
  — never request those paths; any authenticated `shopify.plus` check is limited
  to the owner's own organization.
- Archived `accounts.shopify.com` URLs contain stale flow tokens
  (`lookup`, `select`, `session-service/login` states) — not findings; do not
  replay them.
- Staging admin hosts were only fingerprinted (403); no brute force or further
  probing.
- Active recon did not run nuclei/analyzer yet; no `vulns/` entries created.

## Passive Monitor Refresh — 2026-12-29
- Mode: auto-allowed passive `bash run-monitor.sh`; baseline `2026-12-29-0522`.
- CT diff: **879 new subdomains** recorded only (819 `shopifycloud.com`,
  58 `shopifycs.com`, 2 `pci.shopifyinc.com`; many staging/dev/test-style
  names — not probed).
- CVEs: 0 new high CVEs.
- DNS: first baseline saved (24 records), no changes.
- Partial coverage: crt.sh HTTP 502 skipped 8 roots without disturbing their
  baselines (`shopify.plus`, `shop.app`, `shop.com`, `help.shop.app`,
  `shopifyinbox.com`, `basil022-research.myshopify.com`, `shopifysvc.com`,
  `shopify.io`).
- Runtime outputs: `monitor/summary-2026-12-29-0522.md`,
  `monitor/ct_new.txt`, `state/known_subdomains.txt`, `state/dns_state.json`.
