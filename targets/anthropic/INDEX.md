# P5 — Anthropic Scan Results

Latest snapshot: 2026-06-21 (repo snapshots summarized below; raw runtime output lives under `~/bugbounty/targets/anthropic/`).
Canonical runtime base path: `~/bugbounty/targets/anthropic/`.
Legacy directories under `~/bugbounty/anthropic/` and `~/bugbounty/{recon,scan,monitor,reports,state}`
are historical/deprecated.

## File Index

Runner scripts and config in this directory:
- `run-recon.sh` — `--passive` (subfinder + crt.sh) or full active recon (approval required); default scans all allowlisted roots
- `run-analyzer.sh` — active nuclei + baseline-aware manual checks (approval required); scope-filtered
- `run-monitor.sh` — passive CT, NVD CVE, and DNS monitoring across all allowlisted roots
- `run-reporter.sh` — internal triage draft from `vulns/vulns-*.json` or raw fallback; never submits
- `scope-domains.txt` — automation allowlist (`anthropic.com`, `claude.ai`)
- `scope-guard.sh` — shared scope validation/filter helper sourced by runner scripts
- `monitor/cve_keywords.txt` — NVD keywords used by the monitor
- `scope.md` — Anthropic's in/out of scope from HackerOne + automation allowlist/lifecycle rules
- `recon-config.md` — Recon commands, configuration, and team/approval gating

Agent roles (canonical prompts in `skills/bugbounty/`, OpenCode agents in
`.opencode/agents/`, Hermes copies in `~/.hermes/skills/bugbounty/`):

| Role | Canonical prompt | OpenCode agent | Runner |
|------|------------------|----------------|--------|
| Bug Bounty Lead (main) | `MAIN_AGENT.md` | `bounty-lead` (primary) | orchestrates; never submits |
| Recon Scout | `SCANNER.md` | `recon-scout` | `run-recon.sh` |
| Vulnerability Analyzer | `ANALYZER.md` | `vuln-analyzer` | `run-analyzer.sh` |
| Finding Validator / PoC | `VALIDATOR.md` | `finding-validator` | approved manual probes/PoC |
| Monitor Watcher | `MONITOR.md` | `monitor-watcher` | `run-monitor.sh` |
| Report Writer | `REPORTER.md` | `report-writer` | `run-reporter.sh` |

Finding lifecycle: `lead → validated → poc_ready → reported` (`reported` = internal
triage draft, not submitted). Only humans submit to HackerOne; Anthropic requires
manual validation + a working PoC and rejects AI-generated/auto-scanner reports.

Sync agents/copies with `bash tools/sync-agents.sh` (regenerates `.opencode/agents/`
and installs copies in `~/.config/opencode/agents/` and `~/.hermes/skills/bugbounty/`).
OpenCode default agent is `bounty-lead` (`.opencode/opencode.jsonc`); Hermes
interactive sessions can preload the Lead with `hermes -s bugbounty/MAIN_AGENT`
(never use `-z`/`--oneshot` or `--yolo` for active work).

### 📡 RECON SCOUT OUTPUT (runtime `~/bugbounty/targets/anthropic/recon/<date>/`)
| File | What it contains |
|------|------------------|
| `subdomains.txt` | Subfinder results |
| `ct_subdomains.txt` | Subdomains parsed from crt.sh |
| `all_subdomains.txt` | Merged, deduplicated subdomains |
| `live_hosts.txt` | Rich httpx output: status codes, titles, technologies |
| `live_urls.txt` | Plain deduplicated live URLs (analyzer input) |
| `live_hostnames.txt` | Bare hostnames for nmap |
| `tech_stack.txt` | WhatWeb output per live URL |
| `endpoints.txt` | Deduplicated historical URLs from gau/waybackurls |
| `ports.nmap` | Open ports from nmap |
| `new_subdomains.txt` | New subdomains compared with the previous run |
| `summary.md` | Recon summary |

### 🔍 VULN ANALYZER OUTPUT (runtime `~/bugbounty/targets/anthropic/scan/<date>/`)
| File | What it contains |
|------|------------------|
| `hosts.txt` | Normalized live URLs (no ANSI, deduplicated) |
| `nuclei_cves.txt` | Nuclei CVE scan results |
| `nuclei_exposures.txt` | Nuclei exposure findings |
| `nuclei_misconfig.txt` | Nuclei misconfiguration findings |
| `nuclei_takeovers.txt` | Nuclei takeover findings |
| `manual_checks.txt` | Manual path check hits outside catch-all baseline |
| `redirects.txt` | Redirect responses (informational, excluded from totals) |
| `manual_checks_ignored.txt` | Responses matching the host's catch-all baseline |
| `missing_headers.txt` | Hosts missing recommended security headers |
| `summary.md` | Vuln assessment summary |

### 👁️ MONITOR WATCHER OUTPUT (runtime `~/bugbounty/targets/anthropic/monitor/` + `state/`)
| File | What it contains |
|------|------------------|
| `monitor/summary-<timestamp>.md` | Monitoring check results |
| `monitor/ct_latest.txt` | Current Certificate Transparency domains |
| `monitor/ct_new.txt` | New CT subdomains this run |
| `monitor/cve_latest.txt` | New high CVEs this run |
| `monitor/dns_latest.json` | Current DNS resolution sample |
| `monitor/dns_changes.txt` | DNS changes this run |
| `monitor/alert_history.txt` | Timestamped alert log |
| `monitor/cve_keywords.txt` | NVD keywords for this target |
| `state/known_subdomains.txt` | Known subdomains baseline |
| `state/seen_cves.json` | Already-alerted high CVE IDs |
| `state/dns_state.json` | Previous DNS resolution baseline |

### 📝 REPORTER OUTPUT (runtime `~/bugbounty/targets/anthropic/reports/` + `vulns/`)
| File | What it contains |
|------|------------------|
| `reports/bug-bounty-report-<date>.md` | Internal triage draft — manual validation and working PoC required before submission |
| `reports/findings-<date>.txt` | Raw scan fallback aggregation (when no structured JSON exists) |
| `vulns/vulns-*.json` | Structured findings input (preferred by reporter) |

> Anthropic's program rejects AI-generated/auto-scanner reports. The reporter output is an
> internal triage draft, not a submission-ready report.

### 📋 REPO SNAPSHOTS (curated outputs tracked in git)
| File | What it contains |
|------|------------------|
| `recon/latest-summary.md` | Latest recon summary snapshot (2026-06-21) |
| `scan/latest-scan-summary.md` | Latest scan summary snapshot (2026-06-21) |
| `monitor/latest-monitor.md` | Latest monitor summary snapshot |
| `reports/latest-findings.md` | Latest generated report snapshot (2026-06-21) |
| `vulns/vulns-2026-06-21.json` | Structured findings for the 2026-06-21 scan |
| `scope.md` | Anthropic's in/out of scope from HackerOne |
| `recon-config.md` | Recon commands and configuration |
