# P5 — Cybersecurity & Bug Bounty Agent Team

**Status:** Operational — runner scripts, offline test suite, and latest Anthropic scan snapshots are in place.
**Created:** May 29, 2026
**Updated:** December 24, 2026
**Goal:** Automated bug bounty support where agents handle recon, scanning, monitoring, and internal report drafting — Basil handles manual validation, creative exploitation, PoC writing, and submission.

## Deployment Strategy: Local Hermes (Not EC2)

**Decision:** Run Hermes and the bug bounty tooling on Basil's local machine (WSL Ubuntu),
NOT on EC2.

**Why:**
- EC2 t2.micro has only 916 MB RAM — too tight for running security tools + agents
- Local machine has full RAM/CPU for nuclei scans, subdomain enumeration, etc.
- No EC2 compute cost for scanning work
- EC2 continues running Hermes Gateway for Telegram, newsletter, etc.

**Architecture:**
```
Local Machine / WSL (Basil)              EC2
┌──────────────────────────┐           ┌──────────────────┐
│ Hermes Agent             │           │ Hermes Gateway    │
│ + bug bounty agents      │ ←Telegram→│ + Newsletter      │
│ + security tools         │           │ + Cron jobs       │
│ + local scanning         │           │ + Nginx           │
│ ~/bugbounty/             │           │ ~/newsletter/     │
└──────────────────────────┘           └──────────────────┘
```

**What runs locally:**
- Bug bounty agents (Recon Scout, Vulnerability Analyzer, Monitor Watcher, Report Writer)
- Security tool stack (`~/go/bin`, `~/bugbounty/tools`)
- Target workspaces (`~/bugbounty/targets/<target>/`)
- Report drafting (Markdown, optional PDF via fpdf2)

**What stays on EC2:**
- Hermes Gateway (Telegram connectivity)
- Newsletter pipeline
- Newsletter cron jobs, Nginx + SSL

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Agent Roles & Soul Files](#2-agent-roles--soul-files)
3. [Setup Guide](#3-setup-guide)
4. [Bug Bounty Platforms](#4-bug-bounty-platforms)
5. [Tool Stack](#5-tool-stack)
6. [Workflow: From Recon to Report](#6-workflow-from-recon-to-report)
7. [Income Expectations](#7-income-expectations)
8. [Security & Legal Notes](#8-security--legal-notes)
9. [Local Hermes Setup Guide](#local-hermes-setup-guide)
10. [Next Steps](#next-steps)

---

## 1. Architecture Overview

### Single Local Machine, Multiple Agent Roles

One Hermes installation runs all roles through:
- **Runner scripts** — `run-*.sh` implement the deterministic parts of each pipeline stage
- **Cron jobs** — scheduled recon, analysis, monitoring, and reporting
- **delegate_task** — parallel subagents for heavy or independent work
- **Skills directory** — each role has its own skill file (persona + instructions + rules)
- **Shared target workspace** — files pass findings between stages under `~/bugbounty/targets/<target>/`

```
┌──────────────────────────────────────────────────────────────┐
│                 Local Machine / WSL (Basil)                   │
│                                                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐   │
│  │ Recon Scout  │  │ Analyzer     │  │ Monitor Watcher  │   │
│  │ (run-recon)  │  │ (run-analyzer│  │ (run-monitor)    │   │
│  │ subdomain    │  │ nuclei +     │  │ CT logs, NVD     │   │
│  │ enum, httpx, │  │ manual curl  │  │ CVEs, DNS diffs  │   │
│  │ whatweb, nmap│  │ checks, diff │  │                  │   │
│  └──────┬───────┘  └──────┬───────┘  └────────┬─────────┘   │
│         │                 │                    │             │
│         ▼                 ▼                    ▼             │
│  ┌────────────────────────────────────────────────────────┐ │
│  │        ~/bugbounty/targets/<target>/                   │ │
│  │  recon/<date>/  scan/<date>/  vulns/                   │ │
│  │  monitor/       state/        reports/                 │ │
│  └────────────────────────────────────────────────────────┘ │
│         │                                                    │
│         ▼                                                    │
│  ┌──────────────────┐   ┌──────────────────────────────┐    │
│  │ Report Writer    │   │ Basil (Human)                │    │
│  │ (run-reporter)   │   │ manual validation, PoC,      │    │
│  │ internal triage  │   │ submission, triage           │    │
│  │ drafts           │   │                              │    │
│  └──────────────────┘   └──────────────────────────────┘    │
└──────────────────────────────────────────────────────────────┘
```

### Target Workspace Layout

```
~/bugbounty/
├── targets.txt                     # domain|program|platform|status|notes
├── tools/
│   ├── path.sh                     # PATH helper sourced by runner scripts
│   ├── INSTALL.md
│   └── whatweb
└── targets/<target>/
    ├── run-recon.sh                # Recon Scout runner
    ├── run-analyzer.sh             # Analyzer runner
    ├── run-monitor.sh              # Monitor runner
    ├── run-reporter.sh             # Reporter runner
    ├── INDEX.md                    # Output file index
    ├── scope.md                    # Program scope & rules
    ├── recon-config.md             # Target recon configuration
    ├── monitor/
    │   ├── cve_keywords.txt        # NVD keywords for CVE monitoring
    │   ├── summary-<timestamp>.md
    │   ├── ct_latest.txt / ct_new.txt
    │   ├── cve_latest.txt
    │   ├── dns_latest.json / dns_changes.txt
    │   └── alert_history.txt
    ├── state/
    │   ├── known_subdomains.txt    # CT baseline (union-updated)
    │   ├── seen_cves.json          # Already-alerted CVE IDs
    │   └── dns_state.json          # DNS baseline
    ├── recon/<date>/
    │   ├── subdomains.txt
    │   ├── ct_subdomains.txt
    │   ├── all_subdomains.txt
    │   ├── live_hosts.txt          # rich httpx output (human-readable)
    │   ├── live_urls.txt           # plain URLs for machine input
    │   ├── live_hostnames.txt
    │   ├── tech_stack.txt
    │   ├── endpoints.txt
    │   ├── ports.nmap
    │   ├── new_subdomains.txt
    │   └── summary.md
    ├── scan/<date>/
    │   ├── hosts.txt               # normalized live URLs (ANSI-free)
    │   ├── nuclei_cves.txt
    │   ├── nuclei_exposures.txt
    │   ├── nuclei_misconfig.txt
    │   ├── nuclei_takeovers.txt
    │   ├── manual_checks.txt
    │   ├── manual_checks_ignored.txt
    │   ├── redirects.txt
    │   ├── missing_headers.txt
    │   └── summary.md
    ├── vulns/
    │   └── vulns-<date>.json       # structured findings (reporter input)
    └── reports/
        ├── bug-bounty-report-<date>.md   # internal triage draft
        ├── findings-<date>.txt           # raw fallback aggregation
        └── YYYY-MM-DD-<slug>.md          # final per-finding draft
```

### How Multiple "Souls" Work

Canonical role definitions live in this repo under `skills/bugbounty/` and are copied to
`~/.hermes/skills/bugbounty/` for Hermes:

```
skills/bugbounty/
├── SCANNER.md        # Recon Scout
├── ANALYZER.md       # Vulnerability Analyzer
├── MONITOR.md        # Monitor Watcher
├── REPORTER.md       # Report Writer
└── templates/
    ├── report.md
    └── finding.md
```

When a cron job or delegate_task runs, it loads the appropriate skill file as its
instruction set. Same Hermes installation, different roles. Scripts implement the
repeatable automation; the skills define judgment, rules, and escalation.

---

## 2. Agent Roles & Soul Files

The canonical prompt for each role is maintained in `skills/bugbounty/<ROLE>.md`.
This section summarizes responsibilities; update the skill file as the source of truth.

### Agent 1: Recon Scout (`skills/bugbounty/SCANNER.md`)

**Role:** Map the attack surface — subdomain enumeration, live-host probing, technology detection, endpoint discovery, port scanning.
**Schedule:** Daily at 6:00 AM IST
**Runner:** `bash run-recon.sh <target>` (`BUGBOUNTY_TARGET_DIR`, `BUGBOUNTY_TOOLS_DIR`, `BUG_BOUNTY_DATE`, `NMAP_TOP_PORTS`, `MAX_URLS`)

**Workflow highlights:**
- `subfinder` + crt.sh (parsed/deduplicated) → merged `all_subdomains.txt`
- `httpx -silent -nc -status-code -title -tech-detect` → rich `live_hosts.txt`; derive plain `live_urls.txt` and `live_hostnames.txt`
- `whatweb` on `live_urls.txt` → `tech_stack.txt`
- `gau` + `waybackurls` → deduplicated `endpoints.txt`
- `nmap -Pn --top-ports 100 -T4 --open -iL live_hostnames.txt` → `ports.nmap`
- Diff against previous run → `new_subdomains.txt`; write `summary.md`
- Alert Basil on notable new attack surface

**Rules:** Only in-scope domains, rate-limit, no destructive scans, strip ANSI before downstream use, degrade gracefully when a tool is missing.

### Agent 2: Vulnerability Analyzer (`skills/bugbounty/ANALYZER.md`)

**Role:** Turn recon data into prioritized, verified observations.
**Schedule:** Daily at 8:00 AM IST (after recon)
**Runner:** `bash run-analyzer.sh <target>` (`BUGBOUNTY_TARGET_DIR`, `BUGBOUNTY_TOOLS_DIR`, `BUG_BOUNTY_DATE`, `NUCLEI_RATE_LIMIT`)

**Workflow highlights:**
- Normalize `live_urls.txt` (or ANSI-stripped `live_hosts.txt`) → `scan/<date>/hosts.txt`
- Rate-limited nuclei runs into `nuclei_{cves,exposures,misconfig,takeovers}.txt` (`-rl`, `-severity critical,high,medium` for CVEs)
- Manual checks for exposed files, debug endpoints, missing headers, default panels, and redirects
- Compare probes against a random catch-all baseline (`.bb-baseline-*`); matching responses go to `manual_checks_ignored.txt`; redirects go to `redirects.txt` and are excluded from finding totals
- Check all six security headers (HSTS, X-Frame-Options, X-Content-Type-Options, CSP, Referrer-Policy, Permissions-Policy) on the final response after redirects
- Manually reproduce every hit with curl before marking it verified
- Save structured findings to `vulns/vulns-<date>.json` (schema in `skills/bugbounty/templates/finding.md`); write `scan/<date>/summary.md`

**Rules:** Verify before reporting, never exploit beyond PoC, respect rate limits, mark unverified hits `verified: false`, remember unverified scanner hits are triage input only and never submission-ready.

### Agent 3: Monitor Watcher (`skills/bugbounty/MONITOR.md`)

**Role:** Continuous watch for new attack surface, relevant CVEs, DNS changes, and JS exposure.
**Schedule:** Every 2 hours
**Runner:** `bash run-monitor.sh <target>` (`CVE_KEYWORDS`, `CVE_LOOKBACK_DAYS`, `NVD_REQUEST_DELAY`, `DNS_MAX_SUBS`, date overrides)

**Workflow highlights:**
- **Certificate Transparency:** query crt.sh, compare against `state/known_subdomains.txt`; alert only on new subdomains; union-update baseline only when the response is valid (never alert-flood or wipe state on failure/empty output)
- **CVE monitoring:** search NVD using `monitor/cve_keywords.txt` (or `CVE_KEYWORDS`) over the lookback window, alert CVSS >= 7.0, dedupe via `state/seen_cves.json`, throttle requests (`NVD_REQUEST_DELAY`, default 6s)
- **DNS monitoring:** resolve subdomains with `dig` (capped by `DNS_MAX_SUBS`), diff against `state/dns_state.json`, skip state updates on empty resolution
- **JS analysis:** fetch and inspect JS for endpoints, secrets (redacted), internal URLs
- **Scope monitoring:** watch for new relevant programs
- Write `monitor/summary-<timestamp>.md`; append alerts to `monitor/alert_history.txt`
- On first run with empty `state/`, `run-monitor.sh` auto-imports legacy baselines from `~/bugbounty/anthropic/monitor/` when present

**Rules:** Don't re-alert within 24 hours, keep alerts concise (max 1 Telegram message per target per run), never interact with discovered services.

### Agent 4: Report Writer (`skills/bugbounty/REPORTER.md`)

**Role:** Compile verified/structured findings into internal triage drafts for manual validation.
**Schedule:** On-demand, or daily at 10:00 AM IST when unreported findings exist
**Runner:** `bash run-reporter.sh <target>` (`REPORTER_PROGRAM`, `REPORTER_PLATFORM`, `REPORTER_NAME`, `VULNS_FILE`, `BUG_BOUNTY_DATE`)

**Input priority:**
1. Structured findings from `vulns/vulns-*.json` (preferred)
2. Raw scan fallback from `scan/<date>/`

**Outputs:**
- `reports/bug-bounty-report-<date>.md` — internal triage draft
- `reports/findings-<date>.txt` — raw aggregation (scan fallback only)

**Structure per finding:** Title, Severity, CVSS + vector, CWE, URL, Description, Steps to Reproduce, Impact, Evidence, Recommendation, verification marker.

**Rules:** Never fabricate evidence or exaggerate impact; one distinct vulnerability per final report; include CWE/CVSS where known; unverified automated hits are `Info`/needs verification. **Never submit auto-generated output directly** — many programs (including Anthropic HackerOne) reject AI-generated or auto-scanner reports and require manual validation plus a working PoC.

---

## 3. Setup Guide

### Step 1: Create Directory Structure

```bash
mkdir -p ~/bugbounty/{tools,targets/anthropic}
```

Target layout is created automatically by the runner scripts on first run
(`recon/<date>/`, `scan/<date>/`, `state/`, `monitor/`, `vulns/`, `reports/`).

### Step 2: Install Security Tools

See `tools/INSTALL.md` for the installed tool versions and update commands. Summary for
Ubuntu/WSL:

```bash
# Go tools (env GOROOT/GOPATH ~/go)
go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
go install github.com/projectdiscovery/httpx/cmd/httpx@latest
go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest
nuclei -update-templates
go install github.com/lc/gau/v2/cmd/gau@latest
go install github.com/tomnomnom/waybackurls@latest
go install github.com/ffuf/ffuf/v2@latest

# System tools
sudo apt install nmap -y
# whatweb is kept in ~/bugbounty/tools (see tools/INSTALL.md)
```

### Step 3: Set Up PATH

```bash
echo 'source ~/bugbounty/tools/path.sh' >> ~/.bashrc
source ~/bugbounty/tools/path.sh
```

The runner scripts also source `path.sh` automatically and append `~/go/bin` and the tools
directory to `PATH` (override with `BUGBOUNTY_TOOLS_DIR`).

### Step 4: Install Skill Files

Copy the canonical role definitions from this repo into Hermes:

```bash
mkdir -p ~/.hermes/skills/bugbounty/templates
cp skills/bugbounty/*.md ~/.hermes/skills/bugbounty/
cp skills/bugbounty/templates/*.md ~/.hermes/skills/bugbounty/templates/
```

### Step 5: Configure Targets

```bash
# ~/bugbounty/targets.txt format: domain|program|platform|status|notes
cat > ~/bugbounty/targets.txt <<'EOF'
anthropic|Anthropic Bug Bounty|HackerOne|active|claude.ai, api.anthropic.com, console.anthropic.com
EOF
```

### Step 6: Run the Pipeline

```bash
cd ~/bugbounty/targets/anthropic
bash run-recon.sh anthropic.com
bash run-analyzer.sh anthropic.com
bash run-monitor.sh anthropic.com
bash run-reporter.sh anthropic.com
```

Scripts write to their own directory by default; set `BUGBOUNTY_TARGET_DIR` to override.
Run `bash tests/run-tests.sh` from the repo for offline mocked tests (no network access).

### Step 7: Set Up Cron Jobs

Call the runner scripts directly (more reliable) or ask Hermes to run the role skill:

```cron
# Recon — daily at 6:00 AM IST
0 6 * * * cd ~/bugbounty/targets/anthropic && bash run-recon.sh anthropic.com >> recon-cron.log 2>&1

# Analyzer — daily at 8:00 AM IST
0 8 * * * cd ~/bugbounty/targets/anthropic && bash run-analyzer.sh anthropic.com >> scan-cron.log 2>&1

# Monitor — every 2 hours
0 */2 * * * cd ~/bugbounty/targets/anthropic && bash run-monitor.sh anthropic.com >> monitor-cron.log 2>&1

# Reporter — daily at 10:00 AM IST
0 10 * * * cd ~/bugbounty/targets/anthropic && bash run-reporter.sh anthropic.com >> reports-cron.log 2>&1
```

Cron logs are written in the target workspace root (`recon-cron.log`, `scan-cron.log`,
`monitor-cron.log`, `reports-cron.log`).

Hermes-driven alternative:

```bash
hermes run --skill bugbounty/SCANNER --prompt "Run recon on targets in ~/bugbounty/targets.txt"
```

### Step 8: Configure Telegram Alerts

Agents send concise alerts via `send_message` to Basil's Telegram chat. Batch minor changes
into one summary per target per run and don't re-alert within 24 hours.

---

## 4. Bug Bounty Platforms

### HackerOne (Recommended for Beginners)
- **URL:** https://hackerone.com
- **How to join:** Sign up → Complete profile → Apply to programs
- **Payouts:** $50 - $50,000+ per bug
- **Tips:**
  - Start with public programs
  - Read program scope and disclosure rules carefully
  - Quality over quantity; never submit AI/auto-scanner reports
  - For Anthropic: use an `@wearehackerone.com` email for account creation, send
    `X-HackerOne-Handle: <handle>` on all requests, and include a working PoC

### Bugcrowd
- **URL:** https://bugcrowd.com
- **How to join:** Sign up → Pass entrance exam → Join programs
- **Payouts:** $50 - $25,000+ per bug
- **Tips:** Bugcrowd University has free training; VDPs are good practice.

### Intigriti
- **URL:** https://intigriti.com
- **How to join:** Sign up → Apply to programs
- **Payouts:** €50 - €10,000+ per bug
- **Best for:** European companies, responsive triagers

### OpenBugBounty
- **URL:** https://openbugbounty.org
- **How to join:** Sign up → Start hunting (no permission needed for web)
- **Payouts:** $0 (coordinated disclosure, reputation-based)

### YesWeHack
- **URL:** https://yeswehack.com
- **How to join:** Sign up → Join programs
- **Payouts:** €50 - €50,000+ per bug

---

## 5. Tool Stack

### Reconnaissance
| Tool | Purpose | Install |
|------|---------|---------|
| subfinder | Passive subdomain enum | `go install` |
| httpx | HTTP probing | `go install` |
| nmap | Port scanning | `sudo apt install nmap` |
| whatweb | Tech fingerprinting | `~/bugbounty/tools` wrapper (see `tools/INSTALL.md`) |
| waybackurls | Historical URLs | `go install` |
| gau | URL aggregation | `go install` |
| crt.sh | Certificate transparency | Web API (`curl`) |
| python3 | Parsing/normalization | System |

### Vulnerability Scanning
| Tool | Purpose | Install |
|------|---------|---------|
| nuclei | Template-based scanning | `go install` |
| nikto | Web server scanner | `sudo apt install nikto` |
| SQLmap | SQL injection testing | `sudo apt install sqlmap` or pip |
| XSStrike | XSS detection | Git clone |
| ffuf | Fuzzing | `go install` |

### Monitoring
| Tool | Purpose | Install |
|------|---------|---------|
| crt.sh | New certificate/subdomain discovery | Web API |
| NVD API | CVE database | Web API |
| dig | DNS lookups | `dnsutils` |
| certstream | Real-time cert monitoring | Optional Python library |

### Reporting
| Tool | Purpose | Install |
|------|---------|---------|
| python3 | Report generation | System |
| fpdf2 | PDF report generation | `pip install fpdf2` |
| Markdown | Report format | Built-in |

---

## 6. Workflow: From Recon to Report

```
Day 1: Recon Scout runs (run-recon.sh)
         → Discovers subdomains, live hosts, tech, endpoints, ports
         ↓
Day 1: Analyzer runs (run-analyzer.sh)
         → Nuclei scans + baseline-aware manual checks + header audit
         ↓
Day 1: Basil validates (manual)
         → Reproduces hits, confirms real impact, writes working PoC
         → Saves verified structured findings to vulns/vulns-<date>.json
         ↓
Day 1: Reporter runs (run-reporter.sh)
         → Internal triage draft from structured findings (or raw fallback)
         ↓
Day 1: Basil finalizes + submits (manual)
         → One clean report per distinct vulnerability with PoC evidence
         ↓
Day 1-30: Triage & bounty
         → Platform triages, asks for clarification, awards bounty if accepted
```

Continuous monitoring (`run-monitor.sh`) runs in parallel on its own schedule and writes
summaries/alerts under `monitor/` while maintaining dedupe baselines under `state/`.

### What Agents Do vs What You Do

| Task | Agent | You |
|------|-------|-----|
| Subdomain enumeration | ✅ | |
| Port scanning | ✅ | |
| Tech detection | ✅ | |
| Nuclei scanning | ✅ | |
| CVE matching | ✅ | |
| Manual check triage | ✅ | |
| Internal report draft | ✅ | |
| Manual validation & PoC | | ✅ |
| Creative exploitation | | ✅ |
| Business logic testing | | ✅ |
| Final report review | | ✅ |
| Platform submission | | ✅ |
| Communication with triage | | ✅ |

---

## 7. Income Expectations

### Realistic Timeline

| Period | Expected Income | Notes |
|--------|----------------|-------|
| Month 1-3 | $0 - $500 | Learning, first submissions rejected |
| Month 3-6 | $500 - $2,000/month | First accepted reports |
| Month 6-12 | $2,000 - $5,000/month | Consistent hunting, known targets |
| Year 1-2 | $5,000 - $15,000/month | Reputation, private programs |
| Top hunters | $50,000 - $500,000+/year | Full-time, specialized |

### Factors That Affect Income
- **Quality of targets** — Big tech pays more than small startups
- **Bug severity** — Critical RCE > Reflected XSS
- **Report quality** — Clear, professional reports get accepted faster
- **Speed** — First valid report gets the bounty
- **Specialization** — Pick 1-2 vuln types and master them

### Best Vulnerability Types for Beginners
1. **XSS (Cross-Site Scripting)** — Common, well-documented, good for learning
2. **IDOR (Insecure Direct Object Reference)** — Easy to find, high impact
3. **Information Disclosure** — Exposed files, debug info
4. **Missing Security Headers** — Easy wins, low hanging fruit
5. **Open Redirects** — Simple but valid

---

## 8. Security & Legal Notes

### Golden Rules
1. **Only test what's in scope** — Read program rules carefully
2. **Never go beyond proof of concept** — Don't exfiltrate data, don't DoS
3. **Use a VPN** — Protect your identity
4. **Document everything** — Screenshots, timestamps, commands
5. **Respect rate limits** — Don't overwhelm targets
6. **No automated exploitation** — Only identify, don't exploit
7. **Report responsibly** — Give time to fix before disclosing
8. **Follow program tooling rules** — Some programs reject AI-generated/scanner-only reports

### Legal Considerations
- **Written permission** — Only test programs you've joined
- **Safe harbor** — Most platforms offer legal protection for good-faith research
- **Never test without permission** — Unauthorized access is illegal (CFAA, IT Act)
- **Keep records** — Save all communications with platforms

### OPSEC (Operational Security)
- Use a dedicated email for bug bounty
- Use a VPN when scanning
- Don't share findings publicly before disclosure
- Use separate browser profiles for hunting
- Don't use your real name on platforms (use handle)
- Never commit credentials/tokens; keep auth in local credential stores

---

## Local Hermes Setup Guide

### Step 1: Install Hermes Locally

Follow the official Hermes Agent docs: https://hermes-agent.nousresearch.com/docs

```bash
# Clone the repo
git clone https://github.com/nousresearch/hermes-agent.git
cd hermes-agent

# Install dependencies
pip3 install -r requirements.txt

# Or use the CLI installer
curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash
```

### Step 2: Configure Hermes for Local Use

```bash
hermes setup
hermes config set provider openrouter
hermes config set model "nvidia/nemotron-3-super-120b-a12b:free"
# Or Google Gemini (free tier)
hermes config set provider google
hermes config set model "gemini-2.5-flash"
```

### Step 3: Set Up Telegram (Optional but Recommended)

```bash
hermes config set telegram.token "YOUR_BOT_TOKEN"
hermes config set telegram.chat_id "YOUR_CHAT_ID"
```

**Alternative:** Keep using EC2's Hermes Gateway for Telegram. Local agents can send alerts
via webhooks or sync curated findings to GitHub for EC2 to monitor.

### Step 4: Install Security Tools

See `tools/INSTALL.md`; the local WSL environment already has the Go tools under
`~/go/bin`, `nmap`, `python3`, `uv`, and `whatweb` under `~/bugbounty/tools`.

### Step 5: Set Up Target Workspaces

```bash
mkdir -p ~/bugbounty/tools ~/bugbounty/targets/anthropic
# Copy the target runner scripts/docs into ~/bugbounty/targets/anthropic/
# (or run them directly from the repo with BUGBOUNTY_TARGET_DIR set)
```

### Step 6: Install Skill Files

Copy the canonical role files from the repo, not from stale snippets:

```bash
mkdir -p ~/.hermes/skills/bugbounty/templates
cp skills/bugbounty/*.md ~/.hermes/skills/bugbounty/
cp skills/bugbounty/templates/*.md ~/.hermes/skills/bugbounty/templates/
```

### Step 7: Run Your First Scan

```bash
cd ~/bugbounty/targets/anthropic
bash run-recon.sh anthropic.com
bash run-analyzer.sh anthropic.com
bash run-monitor.sh anthropic.com
bash run-reporter.sh anthropic.com

# Or via Hermes
hermes run --skill bugbounty/SCANNER --prompt "Run recon on targets in ~/bugbounty/targets.txt"
```

### Step 8: Set Up Cron Jobs (Local)

Use the runner-script schedule in [Step 7](#step-7-set-up-cron-jobs) above, or invoke the
role skills via Hermes on the same schedule.

### Communication Between Local and EC2

```
Option A: Shared GitHub Repo (Recommended)
- Local agents push curated snapshots/reports to GitHub
- EC2 pulls and sends Telegram alerts
- Simple, reliable, no network config needed

Option B: Direct Telegram
- Local Hermes has its own bot token
- Alerts go directly to your Telegram

Option C: Webhook
- Local agents call EC2 webhook
- EC2 processes and alerts
```

### Repository Hygiene

- Track curated outputs: summaries, `vulns/vulns-*.json`, scripts, configs, docs
- Keep bulky/intermediate runtime files (`crt-raw.json`, `gau_urls.txt`, state baselines, raw scan outputs) ignored by git
- Run `bash tests/run-tests.sh` before commits
- Commit with clear messages and push to `origin/main`

---

## Next Steps

1. **Review the latest Anthropic snapshot** (`targets/anthropic/reports/latest-findings.md`, `scan/latest-scan-summary.md`) and validate the June 21 observations manually
2. **Run the updated monitor** from `~/bugbounty/targets/anthropic/` to establish the DNS baseline and confirm dedupe state works live
3. **Add verified structured findings** to `vulns/vulns-<date>.json` and regenerate the internal draft
4. **Write working PoCs** and submit clean reports manually through HackerOne
5. **Reuse for new targets** by creating `targets/<name>/` with the same runner scripts/config layout

---

## References

- HackerOne Hacktivity: https://hackerone.com/hacktivity
- Bugcrowd University: https://bugcrowd.com/university
- PortSwigger Web Security Academy: https://portswigger.net/web-security
- OWASP Testing Guide: https://owasp.org/www-project-web-security-testing-guide/
- Nuclei Templates: https://github.com/projectdiscovery/nuclei-templates
- Bug Bounty Playbook: https://github.com/devanshbatham/Awesome-Bugbounty-Resources
