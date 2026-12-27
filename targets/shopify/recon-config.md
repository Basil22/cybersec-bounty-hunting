# Shopify — Recon Config & Workflow

## Target
- Program: Shopify Bug Bounty (HackerOne) — https://hackerone.com/shopify
- Entry URL: https://www.shopify.com (in scope via `*.shopify.com`, non-core)
- Scope snapshot: 2026-11-11 from https://bugbounty.shopify.com/policy.md
- Automation allowlist: `scope-domains.txt` in this directory, enforced by
  `scope-guard.sh`

## Rule Highlight
Only test stores you created with your HackerOne
`YOURHANDLE@wearehackerone.com` email. Never interact with live merchants.
No DoS/DDoS, no support contact, no automated submission. See `scope.md`.

**Active-scan safety:** passive enumeration surfaced legacy merchant
storefronts under `*.shopify.com` (e.g. `<store>.shopify.com`,
`www.<store>.shopify.com`). They match the wildcard but rule 1 forbids probing
them. Never run broad active recon on the `shopify.com` root/wildcard list;
pass explicit curated first-party hosts and review any unknown host before
testing. Cloud wildcard roots also contain dev/test and third-party apps that
must be excluded host-by-host.

## Runner Scripts

Run from `~/bugbounty/targets/shopify/` (or set `BUGBOUNTY_TARGET_DIR`):

```bash
# Passive (auto-allowed) — no approval needed; public sources only
bash run-recon.sh --passive
bash run-monitor.sh

# Active (ask first; approval required before running)
bash run-recon.sh                        # httpx, whatweb, gau, waybackurls, nmap
bash run-analyzer.sh                     # nuclei + baseline curl checks
bash run-reporter.sh shopify.com         # local report drafting only
```

With no root arguments, recon/monitor/analyzer cover all base roots from
`scope-domains.txt` and merge results. To limit a run, pass allowed roots or
exact hosts explicitly (e.g. `bash run-recon.sh --passive shopify.com shop.app`
— a configured base root is accepted for enumeration; filtered results still
exclude the apex when only `*.domain` is allowed).

`scope-domains.txt` supports:
- `*.shopify.com` — subdomains of shopify.com, not apex
- `=shop.app` — exact host only
- `!cdn.shopify.com` — deny (precedence over allow)

Every runner script loads `scope-guard.sh`, rejects out-of-scope arguments
before any network call, and filters discovered domains/URLs to the allowlist.
Never bypass the guard or edit the allowlist without explicit human
confirmation.

## Manual / Non-DNS Targets
- `github.com/Shopify/*` public repos: in scope (non-core, medium); clone/audit
  locally with careful secret handling; do not commit secrets.
- Shopify Mobile Applications, Sidekick, Shop Minis, Shopify-developed apps:
  in scope (manual; requires app accounts/store).
- Your own dev store `basil022-research.myshopify.com` is allowlisted as an
  exact host (`=basil022-research.myshopify.com`) after owner confirmation on
  2026-12-27. Authenticated testing still needs an approved test plan and a
  test account/session.

## Output Layout

- `recon/<date>/` — passive: `subdomains.txt`, `ct_subdomains.txt`,
  `all_subdomains.txt`, `summary.md`; active adds `live_hosts.txt`,
  `live_urls.txt`, `tech_stack.txt`, `endpoints.txt`, `ports.nmap`
- `scan/<date>/` — `hosts.txt`, `nuclei_*.txt`, `manual_checks.txt`,
  `redirects.txt`, `manual_checks_ignored.txt`, `missing_headers.txt`,
  `summary.md` (active, approval required)
- `vulns/vulns-<date>.json` — structured findings (`lead → validated →
  poc_ready → reported`)
- `state/` — `known_subdomains.txt`, `seen_cves.json`, `dns_state.json`
- `monitor/` — `summary-<timestamp>.md`, `ct_latest.txt`, `ct_new.txt`,
  `cve_latest.txt`, `dns_latest.json`, `dns_changes.txt`,
  `alert_history.txt`, `cve_keywords.txt`
- `reports/` — internal triage drafts (`bug-bounty-report-<date>.md`)

## Environment Overrides

`BUGBOUNTY_TARGET_DIR`, `BUGBOUNTY_TOOLS_DIR`, `SCOPE_DOMAINS_FILE`,
`BUG_BOUNTY_DATE`, `NMAP_TOP_PORTS`, `MAX_URLS`, `NUCLEI_RATE_LIMIT`,
`CVE_KEYWORDS`, `CVE_LOOKBACK_DAYS`, `NVD_REQUEST_DELAY`, `DNS_MAX_SUBS`,
`REPORTER_PROGRAM`, `REPORTER_PLATFORM`, `REPORTER_NAME`, `VULNS_FILE`.

## Approval Policy (this workspace)

| Action | Policy |
|--------|--------|
| Local reads, plans, offline tests, local source review, report drafting | Auto-allowed |
| Passive recon (`run-recon.sh --passive`) / passive monitor (`run-monitor.sh`) | Auto-allowed |
| Full/active recon (`run-recon.sh`) | Ask first |
| Analyzer (`run-analyzer.sh`) | Ask first |
| Validator probes / any PoC or manual request to Shopify | Ask first per plan |
| Store/admin testing | Ask first; requires **your own** dev store created with your HackerOne email and explicit scope confirmation |
| Any DoS/availability test, destructive action, live merchant interaction | **Never** |
| HackerOne submission/report APIs | **Never** (human only) |

## Tools

Use `~/bugbounty/tools/path.sh`: subfinder, httpx, nuclei, gau, waybackurls,
nmap, whatweb (persistent venv wrapper), dig (user-space bind9 wrapper), curl,
python3. Run offline tests with `bash tests/run-tests.sh` from the repo.

## Workflow

1. Lead confirms scope and whether work is passive or active.
2. Recon Scout runs passive recon (subfinder + crt.sh) for allowlisted roots.
3. Monitor Watcher runs passive CT/NVD/DNS checks; state baselines live in
   `state/`.
4. For active work, Lead requests explicit approval with exact commands,
   roots, request volume, rate limits, and stop conditions.
5. Vuln Analyzer checks in-scope live hosts (approved) and writes candidate
   leads (`status: lead`, `verified: false`).
6. Finding Validator manually reproduces leads with approved minimal requests
   and records evidence/PoC; only then `validated`/`poc_ready`.
7. Report Writer drafts internal triage report; human reviews, manually
   validates/finalizes PoC, and submits through HackerOne.

## GitHub/Source Review (manual, in scope)
- Prefer public repos under https://github.com/Shopify/* that are active
  (not archived/forked).
- Focus on authz, tenant isolation, SSRF with concrete impact, secrets,
  business logic, OAuth/app scopes, dependency/supply-chain risks with a
  demonstrable impact.
- Never commit discovered secrets; redact evidence and report privately per
  program rules.
