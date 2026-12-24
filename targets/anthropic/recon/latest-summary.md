# Recon Summary — Anthropic
Date: 2026-06-21

## Stats
- Subdomains found: 217 unique (subfinder + crt.sh merged)
- Live hosts probed: 57
- 200 OK hosts: 7
- Errors observed: api.console.anthropic.com (525), api-backend-frontend.n.anthropic.com (502)

## Status Code Breakdown

| Code | Count |
|------|-------|
| 200 | 7 |
| 204 | 1 |
| 301 | 9 |
| 302 | 15 |
| 303 | 2 |
| 307 | 1 |
| 400 | 1 |
| 403 | 5 |
| 404 | 14 |
| 502 | 1 |
| 525 | 1 |

## New Live Hosts Since 2026-05-30
- website.anthropic.com (200)
- brand.anthropic.com (200)
- pivot.claude.ai (200)
- billing.anthropic.com (204)

## 200 OK Hosts
- a.claude.ai
- alignment.anthropic.com
- brand.anthropic.com
- pivot.claude.ai
- trust.anthropic.com
- website.anthropic.com
- www.anthropic.com

## Persistent Errors
- **api.console.anthropic.com** — Cloudflare 525 (SSL handshake error), persistent since 2026-05-30.
- **api-backend-frontend.n.anthropic.com** — 502 Bad Gateway, persistent since 2026-05-30.

## Raw Output Locations
- Live host probe output: `~/bugbounty/targets/anthropic/recon/2026-06-21/live_hosts.txt`
- Merged subdomain list: `~/bugbounty/targets/anthropic/recon/2026-06-21/all_subdomains.txt`
- crt.sh subdomains: `~/bugbounty/targets/anthropic/recon/2026-06-21/ct_subdomains.txt`
