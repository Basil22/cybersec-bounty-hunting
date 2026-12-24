# Anthropic Recon Configuration

## Target Summary
- Program: Anthropic Bug Bounty (HackerOne)
- Handle: anthropic
- Coverage: Critical severity eligible across all assets
- Runtime workspace: `~/bugbounty/targets/anthropic/`

## In-Scope Targets (Priority Order)

### Tier 1 — Core Web Targets
- claude.ai (and all subdomains)
- api.anthropic.com (and all subdomains)
- console.anthropic.com (and all subdomains)

### Tier 2 — Non-Core Web Targets
- support.anthropic.com
- docs.anthropic.com
- anthropic.atlassian.com

### Tier 3 — Source Code
- github.com/anthropics (active repos only, not archived/forks)
- github.com/anthropics/claude-code
- github.com/anthropics/claude-code-action

## Out of Scope (Don't Test)
- github.com/modelcontextprotocol (report to MCP maintainers)
- Third-party Claude extensions
- Archived/forked repos in anthropics
- Auto-accept-edits mode file modifications (intended behavior)

## Testing Requirements
1. Use `@wearehackerone.com` email for all account creation
2. Add `X-HackerOne-Handle: <your_handle>` header to ALL requests
3. API testing: use staging hostname (see docs.anthropic.com)
4. Manual validation required — no automated scanner/AI-generated reports
5. Working PoC required for every submission

## Runner Scripts

Run from `~/bugbounty/targets/anthropic/` (or set `BUGBOUNTY_TARGET_DIR`):

```bash
bash run-recon.sh anthropic.com
bash run-analyzer.sh anthropic.com
bash run-monitor.sh anthropic.com
bash run-reporter.sh anthropic.com
```

Scripts write to the directory containing them by default. `run-recon.sh` produces both
`live_hosts.txt` (rich httpx output) and `live_urls.txt` (plain URLs consumed by analyzer
and monitor). Outputs go under `recon/<date>/`, `scan/<date>/`, `vulns/`, `state/`, and
`monitor/`; reports go under `reports/`.

Optional env overrides: `BUGBOUNTY_TOOLS_DIR`, `BUG_BOUNTY_DATE`, `NMAP_TOP_PORTS`,
`MAX_URLS`, `NUCLEI_RATE_LIMIT`, `CVE_KEYWORDS`, `CVE_LOOKBACK_DAYS`,
`NVD_REQUEST_DELAY`, `DNS_MAX_SUBS`, `REPORTER_PROGRAM`, `REPORTER_PLATFORM`,
`REPORTER_NAME`, `VULNS_FILE`.

## Recon Commands

### Subdomain Enumeration
```bash
subfinder -d anthropic.com -silent -o subdomains.txt
subfinder -d claude.ai -silent -o claude_subs.txt
```

### Certificate Transparency
```bash
curl -fsS --get --data-urlencode "q=%.anthropic.com" --data-urlencode "output=json" \
  https://crt.sh/ -o crt-raw.json
# Parsed/deduplicated into ct_subdomains.txt, then merged with subfinder results
# into all_subdomains.txt by run-recon.sh.
```

### Live Host Probing
```bash
httpx -l all_subdomains.txt -silent -nc -status-code -title -tech-detect -o live_hosts.txt
# run-recon.sh derives live_urls.txt (plain URLs) and live_hostnames.txt from it.
```

### Endpoint Discovery
```bash
gau anthropic.com --threads 8 > gau_urls.txt
waybackurls < all_subdomains.txt >> gau_urls.txt
sort -u gau_urls.txt > endpoints.txt
```

### Technology Detection
```bash
whatweb claude.ai -v
whatweb api.anthropic.com -v
whatweb console.anthropic.com -v
```

### Port Scanning (Top 100 by default)
```bash
nmap -Pn --top-ports 100 -T4 --open -iL live_hostnames.txt -oN ports.nmap
```

### API Endpoint Discovery
```bash
# Check for common API paths
httpx -l live_urls.txt -path "/api/v1,/api/v2,/api/v3,/graphql,/swagger,/docs,/openapi.json" -silent -status-code
```

## High-Value Targets for Vuln Analyzer
1. claude.ai — XSS in chat, auth bypass, IDOR, file upload vulns
2. api.anthropic.com — API auth bypass, rate limit bypass, injection
3. console.anthropic.com — admin panel access, privilege escalation

## Claude Code Specific Checks
- Permission prompt bypasses
- File write outside working directory
- Tool parameter misrepresentation
- Invisible command execution
