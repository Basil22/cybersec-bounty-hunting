# Cybersec Bug Bounty Hunting

P5 — Automated bug bounty hunting with Hermes agents.

## Structure
- `skills/bugbounty/` — Agent skill files (souls)
- `skills/bugbounty/templates/` — Report and finding templates
- `docs/` — Project documentation
- `bugbounty/` — Legacy runtime directory layout (targets, findings, reports)
- `targets/<name>/` — Per-target runner scripts, scope, config, and result snapshots
- `tests/` — Offline test suite using mocked security tools
- `tools/` — Tool installation notes and PATH setup

## Agent Roles
1. **Recon Scout** (`SCANNER.md` / `run-recon.sh`) — Subdomain enum, tech detection, port scanning
2. **Vuln Analyzer** (`ANALYZER.md` / `run-analyzer.sh`) — Vulnerability scanning, CVE matching, manual checks
3. **Monitor** (`MONITOR.md` / `run-monitor.sh`) — CT log watching, CVE monitoring, DNS monitoring
4. **Reporter** (`REPORTER.md` / `run-reporter.sh`) — Internal report drafting from scan findings

## Pipeline Scripts

All four scripts in `targets/<name>/` are self-contained and safe to copy into a runtime
target directory (for example `~/bugbounty/targets/anthropic/`). They derive their output
directory from the script location by default.

Environment overrides:
- `BUGBOUNTY_TARGET_DIR` — output target directory (default: directory containing the script)
- `BUGBOUNTY_TOOLS_DIR` — tools directory with `path.sh` (default: `~/bugbounty/tools`)
- `BUG_BOUNTY_DATE` — run date/timestamp override (useful for repeatable runs)

Key outputs:
- Recon: `recon/<date>/live_hosts.txt` (rich httpx output) and `live_urls.txt` (plain URLs used downstream)
- Analyzer: `scan/<date>/` (`hosts.txt`, nuclei output, `manual_checks.txt`, `redirects.txt`, `missing_headers.txt`, `summary.md`)
- Monitor: `state/` (`known_subdomains.txt`, `seen_cves.json`, `dns_state.json`) and `monitor/` summaries/alerts
- Reporter: `reports/bug-bounty-report-<date>.md`, preferring structured `vulns/vulns-*.json`

> **Program rules:** The reporter produces an internal triage draft, not a submission-ready
> report. Many bug bounty programs (including Anthropic's) reject AI-generated or
> auto-scanner reports — manually validate every finding and include a working PoC before
> submitting.

## Testing

Run the offline test suite (mocked tools, no network access):

```bash
bash tests/run-tests.sh
```

## License
Private.
