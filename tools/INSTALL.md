# Bug Bounty Tools — Installation & Setup Guide
# WSL (Ubuntu) Environment

## Installed Tools

### Go-Based (compiled from source)
| Tool | Version | Location | Purpose |
|------|---------|----------|---------|
| Go | 1.24.3 | ~/go/bin/go | Compiler for Go tools |
| subfinder | v2.14.0 | ~/go/bin/subfinder | Subdomain enumeration |
| httpx | v1.6.10 | ~/go/bin/httpx | HTTP probing |
| nuclei | v3.8.0 | ~/go/bin/nuclei | Vulnerability scanning |
| gau | v2.2.4 | ~/go/bin/gau | URL discovery (wayback) |
| waybackurls | v0.1.0 | ~/go/bin/waybackurls | Historical URLs |
| ffuf | v2.1.0-dev | ~/go/bin/ffuf | Web fuzzing |

### System Tools
| Tool | Version | Location | Purpose |
|------|---------|----------|---------|
| nmap | 7.98 | /usr/bin/nmap | Port scanning |
| whatweb | 0.0.8 | ~/bugbounty/tools/whatweb | Tech detection |
| Python | 3.14.4 | /usr/bin/python3 | Scripting |
| uv | latest | ~/.local/bin/uv | Python package manager |

## PATH Setup
Source this file before running any tools:
```bash
source ~/bugbounty/tools/path.sh
```

Or make it permanent:
```bash
echo 'source ~/bugbounty/tools/path.sh' >> ~/.bashrc
```

The `run-*.sh` pipeline scripts source `path.sh` automatically when it exists at
`~/bugbounty/tools/path.sh` and also add `~/go/bin` and `~/bugbounty/tools` to `PATH`.
Set `BUGBOUNTY_TOOLS_DIR` if the tools directory lives elsewhere.

## Pipeline Output Locations (canonical: `~/bugbounty/targets/<target>/`)
- Shared scope: `scope-domains.txt` allowlist + `scope-guard.sh` helper sourced
  by all runner scripts; requests are validated/filtered to allowlisted roots
  (`anthropic.com`, `claude.ai`) before any scan. Override with `SCOPE_DOMAINS_FILE`.
- Recon writes `recon/<date>/` with `live_hosts.txt` (rich httpx output) and
  `live_urls.txt` (plain URLs consumed by analyzer). `--passive` runs subfinder +
  crt.sh for every allowlisted root and skips active tools; default/full mode
  (httpx/whatweb/gau/waybackurls/nmap) requires user approval.
- Analyzer writes `scan/<date>/` with normalized, scope-filtered `hosts.txt`,
  nuclei output, `manual_checks.txt`, `redirects.txt`, `missing_headers.txt`, and
  `summary.md`. Active — requires approval.
- Monitor writes `monitor/` summaries/alerts and `state/` baselines
  (`known_subdomains.txt`, `seen_cves.json`, `dns_state.json`); passive CT/NVD/DNS.
- Reporter writes `reports/bug-bounty-report-<date>.md` (internal triage draft)
  and reads structured `vulns/vulns-*.json` first, falling back to raw `scan/` output.
  Never submits to platforms.
- Override the output target directory with `BUGBOUNTY_TARGET_DIR`.
- Run `bash tests/run-tests.sh` for offline checks with mocked tools.

## Agent Setup (OpenCode V2 + Hermes)

Canonical role prompts live in `skills/bugbounty/`:
`MAIN_AGENT.md` (Lead), `SCANNER.md`, `ANALYZER.md`, `VALIDATOR.md`, `MONITOR.md`,
`REPORTER.md`, plus `templates/`. Regenerate OpenCode agents and install copies:

```bash
bash tools/sync-agents.sh
```

- OpenCode agents in `.opencode/agents/*.md` (also installed to
  `~/.config/opencode/agents/`); default agent is `bounty-lead` from
  `.opencode/opencode.jsonc`. Project instructions: `AGENTS.md`.
- Hermes role prompts installed to `~/.hermes/skills/bugbounty/`; preload the
  Lead interactively with `hermes -s bugbounty/MAIN_AGENT`. Never use
  `-z`/`--oneshot` or `--yolo` for active scans or PoC work (they bypass approvals).
- Passive recon/monitor/report drafting can run automatically; active recon,
  analyzer, and validator PoC probes require approval. Agents never submit.

Legacy layout directories under `~/bugbounty/{recon,scan,monitor,reports,state}` and
`~/bugbounty/anthropic/` are historical/deprecated. The monitor auto-imports legacy
baselines from `~/bugbounty/anthropic/monitor/` on first run when new state is empty.

## Updating Tools
```bash
# Update Go tools
go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
go install github.com/projectdiscovery/httpx/cmd/httpx@v1.6.10
go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest
go install github.com/lc/gau/v2/cmd/gau@latest
go install github.com/tomnomnom/waybackurls@latest
go install github.com/ffuf/ffuf/v2@latest

# Update nuclei templates
nuclei -update-templates

# Update whatweb
cd /tmp && source whatweb-env/bin/activate && uv pip install --upgrade whatweb
```
