# Shopify Target Workspace — Index

Program: Shopify Bug Bounty (HackerOne) — https://hackerone.com/shopify
Policy: https://bugbounty.shopify.com/policy.md (scope snapshot 2026-11-11)

## Files in This Directory
- `HANDOFF.md` — cross-session state: current stage, approvals, blockers, next
  actions, artifact paths (read this first in every new session)
- `run-recon.sh` — `--passive` (subfinder + crt.sh) or full active recon
  (approval required); default scans all configured roots
- `run-analyzer.sh` — active nuclei + baseline-aware manual checks (approval
  required); scope-filtered
- `run-monitor.sh` — passive CT, NVD CVE, and DNS monitoring across configured
  roots
- `run-reporter.sh` — internal triage draft from `vulns/vulns-*.json` or raw
  scan fallback; never submits
- `scope-domains.txt` — automation allowlist (wildcards, exact hosts, denies)
- `scope-guard.sh` — shared scope validation/filter helper sourced by runner
  scripts
- `monitor/cve_keywords.txt` — NVD keywords used by the monitor (`shopify`,
  `myshopify`)
- `scope.md` — Shopify scope, rules, exclusions, submission requirements
- `recon-config.md` — recon workflow, approval gating, output layout

## Current Scope State
- In scope for automation: `*.shopify.com` (subdomains only), `=shopify.plus`,
  `=shop.app`, `=shop.com`, `=help.shop.app`, `=shopifyinbox.com`,
  `*.shopifycs.com`, `*.pci.shopifyinc.com`, `*.shopifykloud.com`,
  `*.shopifycloud.com`, `*.shopifysvc.com`, `*.shopify.io`
- Out-of-scope exclusions enforced: livechat/community/cdn/email under
  shopify.com; supplier-portal/invoices/factures; dev/test cloud examples
- Passive recon found legacy merchant storefront-looking hosts under
  `*.shopify.com` (`<store>.shopify.com`, `www.<store>.shopify.com`). Never
  probe them or run broad active scans against the `shopify.com` root; active
  work must use curated first-party hosts only.
- **Own dev store allowlisted:** `=basil022-research.myshopify.com` (created
  via `partners.shopify.com` with `basil022@wearehackerone.com`; confirmed by
  owner 2026-12-27). Still pending: authenticated test account/session and
  explicit approval of the store test plan. Never add other merchants,
  subdomains of the store, or `*.myshopify.com`.
- GitHub `https://github.com/Shopify/*` public repos, mobile apps, Sidekick,
  Shop Minis, Shopify-developed apps are in scope for manual work (not covered
  by DNS scripts).

## Finding Lifecycle
`lead → validated → poc_ready → reported`

- `lead`: unverified observation from recon/analyzer/monitor (`verified: false`)
- `validated`: manually reproduced with approved requests (`verified: true`)
- `poc_ready`: validated with approved minimal safe working PoC
- `reported`: internal triage draft generated; **not submitted**
- `platform_submitted` stays `null`. Only a human submits to HackerOne.

## Agent Roles
Canonical prompts in `skills/bugbounty/`; OpenCode agents in `.opencode/agents/`;
Hermes copies in `~/.hermes/skills/bugbounty/`.
- Lead `bounty-lead` (`MAIN_AGENT.md`) — scope gate, plan, delegate, approvals
- Recon Scout `recon-scout` (`SCANNER.md`) — passive/active recon
- Vulnerability Analyzer `vuln-analyzer` (`ANALYZER.md`) — approved scans/leads
- Finding Validator `finding-validator` (`VALIDATOR.md`) — approved repro/PoC
- Monitor Watcher `monitor-watcher` (`MONITOR.md`) — CT/CVE/DNS monitoring
- Report Writer `report-writer` (`REPORTER.md`) — internal triage drafts

## Run Commands (from `~/bugbounty/targets/shopify/`)

```bash
# Passive / auto-allowed
bash run-recon.sh --passive
bash run-monitor.sh

# Active / ask first
bash run-recon.sh
bash run-analyzer.sh

# Internal draft only
bash run-reporter.sh shopify.com
```

With no roots, scripts cover all configured roots and merge results. Use
`SCOPE_DOMAINS_FILE` to override allowlist for offline tests. Run
`bash tests/run-tests.sh` from the repo for offline checks (no network).
