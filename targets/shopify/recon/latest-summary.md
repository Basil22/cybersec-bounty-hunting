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
