# Cybersec Bug Bounty Hunting

P5 — Automated bug bounty hunting support with Hermes agents.

## Structure
- `skills/bugbounty/` — Canonical agent role definitions (souls) and templates
- `docs/BUG_BOUNTY_AGENT_TEAM.md` — Architecture, roles, setup, and workflow guide
- `bugbounty/` — Legacy runtime directory layout (deprecated; use `targets/<name>/`)
- `targets/<name>/` — Per-target runner scripts, scope, config, and curated result snapshots
- `tests/` — Offline test suite using mocked security tools
- `tools/` — Tool installation notes and PATH setup

## Agent Roles
| Role | Canonical file | Runner script |
|------|----------------|---------------|
| Recon Scout | `skills/bugbounty/SCANNER.md` | `run-recon.sh` |
| Vulnerability Analyzer | `skills/bugbounty/ANALYZER.md` | `run-analyzer.sh` |
| Monitor Watcher | `skills/bugbounty/MONITOR.md` | `run-monitor.sh` |
| Report Writer | `skills/bugbounty/REPORTER.md` | `run-reporter.sh` |

## Runtime Layout

The live runtime is `~/bugbounty/` (WSL/Ubuntu on Basil's machine). Each target has its
own workspace where runner scripts live alongside scope/config and outputs:

```
~/bugbounty/
├── targets.txt                     # domain|program|platform|status|notes
├── tools/                          # path.sh, INSTALL.md, whatweb
└── targets/<target>/
    ├── run-recon.sh / run-analyzer.sh / run-monitor.sh / run-reporter.sh
    ├── recon/<date>/               # subdomains, live_hosts.txt, live_urls.txt, etc.
    ├── scan/<date>/                # hosts.txt, nuclei_*.txt, manual_checks.txt, etc.
    ├── vulns/vulns-<date>.json     # structured findings (reporter input)
    ├── state/                      # known_subdomains.txt, seen_cves.json, dns_state.json
    ├── monitor/                    # summaries, alerts, cve_keywords.txt
    └── reports/                    # internal triage drafts
```

Legacy directories under `~/bugbounty/{recon,scan,monitor,reports,state}` and
`~/bugbounty/anthropic/` are historical/deprecated; the runner scripts use
`~/bugbounty/targets/<target>/` and auto-import legacy monitor state when migrating.

## Pipeline Scripts

All four scripts in `targets/<name>/` are self-contained and safe to copy into a runtime
target directory (for example `~/bugbounty/targets/anthropic/`). They derive their output
directory from the script location by default.

Environment overrides:
- `BUGBOUNTY_TARGET_DIR` — output target directory (default: directory containing the script)
- `BUGBOUNTY_TOOLS_DIR` — tools directory with `path.sh` (default: `~/bugbounty/tools`)
- `BUG_BOUNTY_DATE` — run date/timestamp override (useful for repeatable runs)
- Script-specific overrides (`NMAP_TOP_PORTS`, `MAX_URLS`, `NUCLEI_RATE_LIMIT`,
  `CVE_KEYWORDS`, `CVE_LOOKBACK_DAYS`, `NVD_REQUEST_DELAY`, `DNS_MAX_SUBS`,
  `REPORTER_PROGRAM`, `REPORTER_PLATFORM`, `REPORTER_NAME`, `VULNS_FILE`)

Quick start in the runtime target directory:

```bash
cd ~/bugbounty/targets/anthropic
bash run-recon.sh anthropic.com
bash run-analyzer.sh anthropic.com
bash run-monitor.sh anthropic.com
bash run-reporter.sh anthropic.com
```

Key outputs:
- Recon: `recon/<date>/live_hosts.txt` (rich httpx output) and `live_urls.txt` (plain URLs used downstream)
- Analyzer: `scan/<date>/` (`hosts.txt`, nuclei output, `manual_checks.txt`, `redirects.txt`, `missing_headers.txt`, `summary.md`)
- Monitor: `state/` (`known_subdomains.txt`, `seen_cves.json`, `dns_state.json`) and `monitor/` summaries/alerts
- Reporter: `reports/bug-bounty-report-<date>.md`, preferring structured `vulns/vulns-*.json`

## Repo Snapshots vs Raw Output
Git tracks curated outputs: documentation, scripts/configs, latest summaries
(`latest-summary.md`, `latest-scan-summary.md`, `latest-monitor.md`, `latest-findings.md`),
and structured findings JSON (`vulns/vulns-*.json`). Bulky/intermediate runtime files
(`crt-raw.json`, `gau_urls.txt`, state baselines, raw per-date scan directories) stay
ignored locally.

> **Program rules:** The reporter produces an internal triage draft, not a submission-ready
> report. Many bug bounty programs (including Anthropic's) reject AI-generated or
> auto-scanner reports — manually validate every finding and include a working PoC before
> submitting.

## Testing

Run the offline test suite (mocked tools, no network access):

```bash
bash tests/run-tests.sh
```

## Documentation
- `docs/BUG_BOUNTY_AGENT_TEAM.md` — Full architecture, roles, setup, and workflow
- `targets/anthropic/INDEX.md` — Anthropic output file index
- `targets/anthropic/scope.md` / `recon-config.md` — Anthropic program scope & recon config
- `tools/INSTALL.md` — Installed tools and PATH setup

## License
Private.
