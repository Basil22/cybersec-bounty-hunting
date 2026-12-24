# Monitor Report — Anthropic
Last legacy monitor run: 2026-06-21-1601
State migrated to new layout: 2026-12-24

## Latest Legacy Run Results (2026-06-21)
- CT check: no changes detected on final pass at 16:01 UTC; earlier run discovered new subdomains and updated the baseline.
- DNS check: no changes (legacy DNS state empty in WSL environment).
- High CVEs alerted at 2026-06-21T08:01:53Z:
  - CVE-2026-0621 — Anthropic MCP TypeScript SDK ReDoS (CVSS 7.5)
  - CVE-2026-21852 — Claude Code project-load vulnerability (CVSS 7.5)
  - CVE-2026-22561 — Claude for Windows installer uncontrolled search path (CVSS 7.8)
  - CVE-2026-44246 — nnU-Net segmentation framework (CVSS 7.2)
  - CVE-2026-31942 — LibreChat injection vulnerability (CVSS 7.1)

## Migrated State (`state/`)
- `known_subdomains.txt` — 118 normalized subdomains from legacy `subdomain_state.json`
- `seen_cves.json` — 13 already-seen CVEs from legacy `cve_state.json`
- `dns_state.json` — created on first run of the new monitor

## Notes
- New monitor script uses `state/` for baselines and writes run summaries to `monitor/summary-<timestamp>.md`.
- Legacy state auto-import still exists as a fallback when `state/` is empty.
