# P5 — Cybersecurity & Bug Bounty Agent Team

**Status:** Operational — 6-role team (Lead + 5 subagents), scope-guarded multi-root runner scripts, OpenCode V2 + Hermes support, offline test suite, and Anthropic/Shopify target workspaces with passive snapshots in place.
**Created:** May 29, 2026
**Updated:** December 24, 2026
**Goal:** Automated bug bounty support where agents handle passive recon, monitoring, internal report drafting, and approval-gated active scanning/validation — Basil owns approval decisions, final validation judgment, submission, and bounty triage.

## Deployment Strategy: Local Machine (Not EC2)

**Decision:** Run OpenCode/Hermes and the bug bounty tooling on Basil's local machine (WSL Ubuntu), NOT on EC2.

**Why:**
- EC2 t2.micro has only 916 MB RAM — too tight for running security tools + agents
- Local machine has full RAM/CPU for nuclei scans, subdomain enumeration, etc.
- No EC2 compute cost for scanning work
- EC2 continues running Hermes Gateway for Telegram, newsletter, etc.

**Architecture:**
```
Local Machine / WSL (Basil)              EC2
┌──────────────────────────┐           ┌──────────────────┐
│ OpenCode V2 / Hermes     │           │ Hermes Gateway    │
│ Lead + 5 subagents       │ ←Telegram→│ + Newsletter      │
│ + security tools         │           │ + Cron jobs       │
│ + approval-gated scans   │           │ + Nginx           │
│ ~/bugbounty/             │           │ ~/newsletter/     │
└──────────────────────────┘           └──────────────────┘
```

**What runs locally:**
- Agent team: Bug Bounty Lead + Recon Scout, Vulnerability Analyzer, Finding Validator/PoC, Monitor Watcher, Report Writer
- Security tool stack (`~/go/bin`, `~/bugbounty/tools`)
- Target workspaces (`~/bugbounty/targets/<target>/`) with scope allowlist/guard
- Internal report drafting (Markdown, optional PDF via fpdf2)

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

### Single Local Machine, Lead + 5 Subagents

One local installation runs the team through **OpenCode V2** and/or **Hermes**:

- **Bug Bounty Lead (primary agent)** — owns scope gating, planning, delegation,
  approvals, finding lifecycle, and escalation. Only the Lead delegates.
- **Five subagents** — Recon Scout, Vulnerability Analyzer, Finding Validator/PoC,
  Monitor Watcher, Report Writer. Subagents never launch other subagents.
- **Runner scripts** — `run-*.sh` implement the deterministic pipeline stages and
  source the shared `scope-guard.sh` allowlist guard.
- **Canonical role prompts** — `skills/bugbounty/*.md` are the single source of
  truth for both harnesses. `tools/sync-agents.sh` generates `.opencode/agents/`
  from them and installs Hermes copies.
- **Shared target workspace** — scope, config, state, and outputs live under
  `~/bugbounty/targets/<target>/`.

```
┌────────────────────────────────────────────────────────────────────┐
│                    Local Machine / WSL (Basil)                     │
│                                                                    │
│  ┌──────────────────────── Bug Bounty Lead ─────────────────────┐  │
│  │  scope gate · plans · explicit approvals · lifecycle ·      │  │
│  │  delegate_task / subagent orchestration · NEVER submits      │  │
│  └───────┬───────────────┬───────────────┬──────────────┬───────┘  │
│          ▼               ▼               ▼              ▼          │
│   Recon Scout    Vuln Analyzer   Finding Validator  Monitor Watcher │
│   (run-recon)    (run-analyzer)  (approved PoC)     (run-monitor)  │
│   passive/active  nuclei+manual   manual repro+PoC  CT/CVE/DNS     │
│          │               │               │              │          │
│          └───────────────┴───────┬───────┴──────────────┘          │
│                                  ▼                                 │
│  ┌──────────────────────────────────────────────────────────────┐  │
│  │ ~/bugbounty/targets/<target>/                                │  │
│  │ scope-domains.txt · scope-guard.sh · recon/ · scan/ · vulns/ │  │
│  │ monitor/ · state/ · reports/                                 │  │
│  └──────────────────────────────────────────────────────────────┘  │
│                                  │                                 │
│                    ┌─────────────┴──────────────┐                  │
│                    ▼                            ▼                  │
│            Report Writer               Basil (Human)                │
│            (run-reporter)              approvals · final judgment  │
│            internal triage draft       working PoC · submission    │
└────────────────────────────────────────────────────────────────────┘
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
    ├── scope-domains.txt           # automation allowlist (one root per line)
    ├── scope-guard.sh              # shared scope validation/filter helper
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

### How Multiple Roles Work Across Harnesses

Canonical role definitions live in this repo under `skills/bugbounty/`:

```
skills/bugbounty/
├── MAIN_AGENT.md     # Bug Bounty Lead (primary)
├── SCANNER.md        # Recon Scout
├── ANALYZER.md       # Vulnerability Analyzer
├── VALIDATOR.md      # Finding Validator / PoC
├── MONITOR.md        # Monitor Watcher
├── REPORTER.md       # Report Writer
└── templates/
    ├── report.md
    └── finding.md
```

`tools/sync-agents.sh` generates the OpenCode V2 agents in `.opencode/agents/`
(frontmatter with mode + ordered permissions, followed by the canonical prompt
body) and copies the same role prompts/templates to
`~/.hermes/skills/bugbounty/`.

| Role | OpenCode agent | Hermes skill identifier |
|------|----------------|-------------------------|
| Bug Bounty Lead | `bounty-lead` (primary, default) | `bugbounty/MAIN_AGENT` |
| Recon Scout | `recon-scout` (subagent) | `bugbounty/SCANNER` |
| Vulnerability Analyzer | `vuln-analyzer` (subagent) | `bugbounty/ANALYZER` |
| Finding Validator / PoC | `finding-validator` (subagent) | `bugbounty/VALIDATOR` |
| Monitor Watcher | `monitor-watcher` (subagent) | `bugbounty/MONITOR` |
| Report Writer | `report-writer` (subagent) | `bugbounty/REPORTER` |

OpenCode V2 permissions on the agents allow passive recon/monitor and internal
reporting, require approval for active recon/analyzer/validator shells, deny
platform submission commands, and restrict only the Lead to the five bounty
subagents. Hermes does not have per-agent frontmatter permissions, so approval
gating comes from the canonical prompts + Hermes dangerous-command prompts; use
interactive sessions (never `-z`/`--oneshot` or `--yolo`) for active work.

---

## 2. Agent Roles & Canonical Prompts

The canonical prompt for each role is maintained in `skills/bugbounty/<ROLE>.md`.
This section summarizes responsibilities; update the skill file as the source of truth.

### Agent 0: Bug Bounty Lead (`skills/bugbounty/MAIN_AGENT.md`)

**Role:** Primary agent that owns scope gating, planning, delegation, approval
handling, finding lifecycle, and escalation.
**OpenCode agent:** `bounty-lead` (`mode: primary`, default agent)
**Hermes:** `hermes -s bugbounty/MAIN_AGENT`
**OpenCode/Hermes delegation:** `subagent` tool / `delegate_task` — only the Lead
delegates; subagents never launch other subagents.

**Workflow highlights:**
- Read scope allowlist (`scope-domains.txt`) + `scope.md`; reject out-of-scope
  targets immediately.
- Run/delegate passive recon and monitoring freely; present a scoped plan and
  obtain explicit approval before full recon, analyzer scans, or validator probes.
- Pass target roots, scope file, approval state, input/output paths, and stop
  conditions to each subagent.
- Route analyzer candidate findings to the Finding Validator; never let an
  unverified observation jump straight to a report as verified.
- Ask the Report Writer for internal triage drafts; present findings by lifecycle
  state and flag human-only decisions.
- Never submit to HackerOne or any platform.

**Scope gate:** Runner scripts load `scope-guard.sh`; each target has its own
`scope-domains.txt` under `~/bugbounty/targets/<target>/`. Allowlist syntax:
plain `domain` (apex + subdomains), `*.domain` (subdomains only), `=host`
(exact host), `!pattern` (deny, takes precedence). URLs, wildcards passed as
args, suffix tricks (`notexample.com`), and unlisted domains are rejected.
Current targets are `anthropic` (`anthropic.com`, `claude.ai`) and `shopify`
(policy snapshot 2026-11-11; only own dev stores for store testing).

### Agent 1: Recon Scout (`skills/bugbounty/SCANNER.md`, OpenCode `recon-scout`)

**Role:** Map the attack surface — passive enumeration by default; active probing
only after approval.
**Schedule:** Passive recon can run automatically (e.g. daily); full active recon
requires explicit human approval.
**Runner:** `bash run-recon.sh [--passive|--full] [root ...]`
(`SCOPE_DOMAINS_FILE`, `BUGBOUNTY_TARGET_DIR`, `BUGBOUNTY_TOOLS_DIR`,
`BUG_BOUNTY_DATE`, `NMAP_TOP_PORTS`, `MAX_URLS`)

**Workflow highlights:**
- **Passive mode (`--passive`, auto-allowed):** `subfinder` per root + crt.sh per
  root (parsed, scope-filtered, deduplicated) → merged `all_subdomains.txt`; no
  active probing tools are called. Active outputs remain empty placeholders.
- **Full/active mode (ask first):**
  - `httpx -silent -nc -status-code -title -tech-detect` → rich `live_hosts.txt`;
    derive in-scope plain `live_urls.txt` and `live_hostnames.txt`
  - `whatweb` on `live_urls.txt` → `tech_stack.txt`
  - `gau` per root + `waybackurls < all_subdomains.txt` → deduplicated `endpoints.txt`
  - `nmap -Pn --top-ports 100 -T4 --open -iL live_hostnames.txt` → `ports.nmap`
- Compare `all_subdomains.txt` with the previous run → `new_subdomains.txt`; write
  `summary.md`.
- With no root arguments, scan every allowlisted root and merge results. Raw CT
  files are `crt-raw.json` (single root) or `crt-raw-<root>.json` (multiple roots).

**Rules:** Only allowlisted roots/domains, respect rate limits, no destructive
scans, strip ANSI before downstream use, degrade gracefully when a tool is missing,
never bypass `scope-guard.sh`.

### Agent 2: Vulnerability Analyzer (`skills/bugbounty/ANALYZER.md`, OpenCode `vuln-analyzer`)

**Role:** Turn recon data into prioritized, **unverified candidate leads** for the
Finding Validator.
**Schedule:** Active — run only after explicit human approval.
**Runner:** `bash run-analyzer.sh [root ...]` (`SCOPE_DOMAINS_FILE`,
`BUGBOUNTY_TARGET_DIR`, `BUGBOUNTY_TOOLS_DIR`, `BUG_BOUNTY_DATE`,
`NUCLEI_RATE_LIMIT`)

**Workflow highlights:**
- Validate roots via `scope-guard.sh`; normalize and scope-filter `live_urls.txt`
  (or ANSI-stripped `live_hosts.txt`) → `scan/<date>/hosts.txt`; filter subdomain
  lists before takeover checks.
- Rate-limited nuclei runs into `nuclei_{cves,exposures,misconfig,takeovers}.txt`
  (`-rl`, `-severity critical,high,medium` for CVEs).
- Baseline-aware manual checks for exposed files, debug endpoints, missing
  headers, default panels, and redirects (running `run-analyzer.sh` requires
  approval).
- Compare probes against a random catch-all baseline (`.bb-baseline-*`); matching
  responses go to `manual_checks_ignored.txt`; redirects go to `redirects.txt` and
  are excluded from finding totals.
- Check all six security headers (HSTS, X-Frame-Options, X-Content-Type-Options,
  CSP, Referrer-Policy, Permissions-Policy) on the final response after redirects.
- Save structured candidate findings to `vulns/vulns-<date>.json` with
  `status: "lead"` and `verified: false` (schema in
  `skills/bugbounty/templates/finding.md`); write `scan/<date>/summary.md`.
- Hand candidates to the Lead / Finding Validator for approval-gated manual
  validation and PoC. The Analyzer never marks findings `validated` or `poc_ready`.

**Rules:** Never scan out-of-scope assets, never exploit beyond an approved safe
PoC, respect rate limits, never fabricate evidence, and always label candidate
leads unverified (`lead` / `verified: false`).

### Agent 3: Finding Validator / PoC (`skills/bugbounty/VALIDATOR.md`, OpenCode `finding-validator`)

**Role:** Take candidate leads and determine whether they are real, reproducible
issues with a minimal safe Proof of Concept.
**Schedule:** On-demand after candidate findings exist; every active probe/PoC
step requires explicit human approval.
**OpenCode agent:** `finding-validator` (subagent)

**Workflow highlights:**
- Confirm the target URL/host is allowed by `scope-domains.txt`; reject
  out-of-scope candidates.
- Review existing local evidence first (saved scan output, headers, responses).
- Draft a validation plan with finding ID, target, exact proposed request(s),
  purpose, expected evidence, stop conditions, and request/rate limits; request
  approval before sending any active request.
- Reproduce only the claimed behavior with the smallest number of safe requests.
  No data exfiltration, state modification, other users' data, brute force, or DoS.
  Redact secrets/tokens.
- Update only the relevant finding in `vulns/vulns-<date>.json`:
  - reproduced, no working PoC yet → `status: validated`, `verified: true`, record
    `validator`, `validated_at`, evidence, steps to reproduce, environment;
  - reproduced with approved minimal working PoC → `status: poc_ready`,
    `verified: true`, record `poc` summary, steps, evidence, `approved_by`;
  - not reproducible/false positive → keep/return `status: lead`,
    `verified: false`, document why.
- Never mark a finding `reported` and never submit. `platform_submitted` stays
  `null`. Hand evidence and status back to the Lead.

**Rules:** Approval per plan/step; no exploitation frameworks or brute force; no
destructive/persistence/DoS actions; respect Anthropic/Shopify manual validation
+ working PoC requirements; never fabricate reproduction.

### Agent 4: Monitor Watcher (`skills/bugbounty/MONITOR.md`, OpenCode `monitor-watcher`)

**Role:** Continuous passive watch for new attack surface, relevant CVEs, DNS
changes, and (with approval) JS exposure.
**Schedule:** Passive monitoring can run automatically (e.g. every 2 hours).
**Runner:** `bash run-monitor.sh [root ...]` (`SCOPE_DOMAINS_FILE`, `CVE_KEYWORDS`,
`CVE_LOOKBACK_DAYS`, `NVD_REQUEST_DELAY`, `DNS_MAX_SUBS`, date overrides)

**Workflow highlights:**
- **Certificate Transparency:** query crt.sh for **every configured root**, parse
  multi-SAN values, strip `*.`, filter to scope, merge results, compare against
  `state/known_subdomains.txt`; alert only on genuinely new subdomains; union-update
  the baseline only for roots whose response returned valid data (never alert-flood
  or wipe state on failure/empty output; partial failures noted in summary).
- **CVE monitoring:** search NVD using `monitor/cve_keywords.txt` (or
  `CVE_KEYWORDS`) over the lookback window, alert CVSS >= 7.0, dedupe via
  `state/seen_cves.json`, throttle requests (`NVD_REQUEST_DELAY`, default 6s).
- **DNS monitoring:** resolve in-scope subdomains with `dig` (capped by
  `DNS_MAX_SUBS`), diff against `state/dns_state.json`, skip state updates on
  empty resolution.
- **JS analysis:** ask/approval first — fetching target HTML/JS is active work.
- **Scope monitoring:** manually/approved review for new relevant programs.
- Write `monitor/summary-<timestamp>.md`; append alerts to
  `monitor/alert_history.txt`.
- On first run with empty `state/`, `run-monitor.sh` auto-imports legacy baselines
  from `~/bugbounty/anthropic/monitor/` when present.

**Rules:** Don't re-alert within 24 hours, keep alerts concise (max 1 Telegram
message per target per run), never interact with discovered services, never bypass
the scope guard.

### Agent 5: Report Writer (`skills/bugbounty/REPORTER.md`, OpenCode `report-writer`)

**Role:** Compile structured findings into **internal triage drafts** for human
review. Never submit.
**Schedule:** On-demand, or after validation, when an internal draft is needed.
**Runner:** `bash run-reporter.sh <target>` (`REPORTER_PROGRAM`,
`REPORTER_PLATFORM`, `REPORTER_NAME`, `VULNS_FILE`, `BUG_BOUNTY_DATE`)

**Input priority:**
1. Structured findings from `vulns/vulns-*.json` (preferred)
2. Raw scan fallback from `scan/<date>/`

**Outputs:**
- `reports/bug-bounty-report-<date>.md` — internal triage draft
- `reports/findings-<date>.txt` — raw aggregation (scan fallback only)

**Finding lifecycle:** `lead → validated → poc_ready → reported`. The reporter
shows lifecycle status and verification markers; `reported` means an internal
draft exists (not submitted), and `platform_submitted` remains `null`.

**Structure per finding:** Title, Severity, CVSS + vector, CWE, URL, lifecycle
status, verification marker, Description, Steps to Reproduce, Impact, Evidence,
optional approved PoC, Recommendation.

**Rules:** Never fabricate evidence, PoC steps, or exaggerate impact; one distinct
vulnerability per final report; include CWE/CVSS where known; unverified findings
are shown as `lead` / unverified. **Never submit auto-generated output directly**
— Anthropic and Shopify both reject AI-generated/auto-scanner reports and
require manual validation plus a working PoC; the human handles final review and
submission.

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

### Step 4: Install Skills, OpenCode Agents, and Scope Files

Regenerate OpenCode agents from the canonical prompts and install copies for both harnesses:

```bash
bash tools/sync-agents.sh
```

This writes `.opencode/agents/*.md` in the repo, installs the same agents into
`~/.config/opencode/agents/`, and copies canonical role prompts/templates into
`~/.hermes/skills/bugbounty/`. Manual equivalents:

```bash
mkdir -p ~/.hermes/skills/bugbounty/templates
cp skills/bugbounty/*.md ~/.hermes/skills/bugbounty/
cp skills/bugbounty/templates/*.md ~/.hermes/skills/bugbounty/templates/
cp .opencode/agents/*.md ~/.config/opencode/agents/
```

Copy the runner scripts, scope allowlist, guard, and docs to the runtime target:

```bash
mkdir -p ~/bugbounty/targets/anthropic
cp targets/anthropic/{run-*.sh,scope-guard.sh,scope-domains.txt,INDEX.md,scope.md,recon-config.md} \
  ~/bugbounty/targets/anthropic/
```

### Step 5: Configure Targets

```bash
# ~/bugbounty/targets.txt format: domain|program|platform|status|notes
cat > ~/bugbounty/targets.txt <<'EOF'
anthropic|Anthropic Bug Bounty|HackerOne|active|anthropic.com, claude.ai
EOF

# Automation allowlist — one root per line. Currently only anthropic.com and
# claude.ai are enabled; edit only after confirming the asset is in scope.
cat ~/bugbounty/targets/anthropic/scope-domains.txt
```

### Step 6: Run the Pipeline

```bash
cd ~/bugbounty/targets/anthropic

# Passive (auto-allowed) — all allowlisted roots
bash run-recon.sh --passive
bash run-monitor.sh

# Active (ask first) — full recon, analyzer, and validator probes
bash run-recon.sh
bash run-analyzer.sh
bash run-reporter.sh anthropic.com
```

With no root arguments, scripts use every root in `scope-domains.txt` and merge
results. Pass explicit allowed roots to limit a run (e.g. `bash run-monitor.sh
claude.ai`); out-of-scope/URL/wildcard arguments are rejected before any network
call. Scripts write to their own directory by default; set `BUGBOUNTY_TARGET_DIR`
to override.

Run `bash tests/run-tests.sh` from the repo for offline mocked tests (no network access).

### Step 7: Set Up Cron Jobs

Unattended/cron runs must stay within auto-allowed passive actions. Do **not**
schedule active analyzer/full-recon/validator work in cron unless a human approves
each run and supervises it.

```cron
# Passive recon — daily at 6:00 AM IST (auto-allowed, all scope roots)
0 6 * * * cd ~/bugbounty/targets/anthropic && bash run-recon.sh --passive >> recon-cron.log 2>&1

# Monitor — every 2 hours (passive CT/CVE/DNS, auto-allowed)
0 */2 * * * cd ~/bugbounty/targets/anthropic && bash run-monitor.sh >> monitor-cron.log 2>&1

# Internal report draft — daily at 10:00 AM IST (local files only)
0 10 * * * cd ~/bugbounty/targets/anthropic && bash run-reporter.sh anthropic.com >> reports-cron.log 2>&1
```

Cron logs are written in the target workspace root (`recon-cron.log`,
`monitor-cron.log`, `reports-cron.log`).

Interactive Hermes/OpenCode alternatives for approval-gated work:

```bash
# Hermes — interactive session with Lead skill preloaded
hermes -s bugbounty/MAIN_AGENT

# OpenCode — select/project default agent bounty-lead (loads AGENTS.md + .opencode/agents)
```

Never use Hermes `-z`/`--oneshot` or `--yolo` for active scans or PoC work; those
bypass approval prompts.

### Step 8: Configure Telegram Alerts

Passive monitor/report runs can send concise alerts via `send_message` to Basil's
Telegram chat. Batch minor changes into one summary per target per run and don't
re-alert within 24 hours.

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
Lead: scope gate + plan
         │
         ├─ Passive (auto-allowed): Recon Scout run-recon.sh --passive
         │                          Monitor Watcher run-monitor.sh
         │
         ├─ Active (explicit approval):
         │    Recon Scout run-recon.sh → live hosts, tech, endpoints, ports
         │    Analyzer run-analyzer.sh → nuclei + manual checks → candidate leads
         │         (vulns/vulns-<date>.json, status: lead, verified: false)
         │
         ├─ Finding Validator (approval per probe/PoC plan):
         │    reproduces manually → status: validated (verified: true)
         │    approved minimal working PoC → status: poc_ready
         │    false positive → back to status: lead with notes
         │
         ├─ Report Writer run-reporter.sh:
         │    internal triage draft (status: reported; NOT submitted)
         │
         └─ Basil (human only):
              final validation judgment, working PoC review, manual submission,
              communication with triage, bounty handling
```

Continuous passive monitoring (`run-monitor.sh`) runs in parallel on its own schedule
across every allowlisted root and writes summaries/alerts under `monitor/` while
maintaining dedupe baselines under `state/`.

Finding lifecycle: **`lead → validated → poc_ready → reported`**. No agent sets
`platform_submitted`; it stays `null` until a human submits manually. Anthropic's
program rejects AI-generated/auto-scanner reports and requires manual validation
plus a working PoC.

### What Agents Do vs What You Do

| Task | Agent | You |
|------|-------|-----|
| Scope gate / reject out-of-scope targets | ✅ (guard + scripts) | ✅ (approve allowlist changes) |
| Passive subdomain/CT enumeration | ✅ auto | |
| Full active recon (httpx/whatweb/gau/nmap) | ✅ after approval | ✅ approve |
| Port scanning / tech detection | ✅ after approval | ✅ approve |
| Nuclei scanning + manual checks | ✅ after approval | ✅ approve |
| CVE / CT / DNS monitoring | ✅ passive auto | |
| Candidate finding triage (`lead`) | ✅ | |
| Manual reproduction + minimal PoC (`validated`/`poc_ready`) | ✅ after per-step approval | ✅ approve |
| Internal report draft (`reported` draft) | ✅ | ✅ review |
| Final validation judgment & working PoC ownership | | ✅ |
| Creative exploitation / business logic testing | | ✅ |
| Platform submission & triage communication | | ✅ |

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
1. **Only test what's in scope** — Read program rules carefully; runner scripts enforce `scope-domains.txt` via `scope-guard.sh`
2. **Never go beyond proof of concept** — Don't exfiltrate data, don't DoS, don't persist access
3. **Use a VPN** — Protect your identity
4. **Document everything** — Screenshots, timestamps, commands, approved plans
5. **Respect rate limits** — Don't overwhelm targets
6. **No automated exploitation** — Active scans and any PoC/validator probe require explicit human approval
7. **Report responsibly** — Give time to fix before disclosing
8. **Follow program tooling rules** — Some programs reject AI-generated/scanner-only reports
9. **No agent submission** — Only a human submits to HackerOne/bug bounty platforms
10. **Anthropic manual rules** — Use an `@wearehackerone.com` email for account creation, add `X-HackerOne-Handle: <handle>` to requests, and require manual validation + a working PoC for every report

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
cp targets/anthropic/{run-*.sh,scope-guard.sh,scope-domains.txt,INDEX.md,scope.md,recon-config.md} \
  ~/bugbounty/targets/anthropic/
# or run scripts directly from the repo with BUGBOUNTY_TARGET_DIR set
```

### Step 6: Install Skill Files, OpenCode Agents, and Hermes Copies

Run the sync tool so all harness copies match the canonical prompts:

```bash
bash tools/sync-agents.sh
```

That generates `.opencode/agents/*.md`, installs agents into
`~/.config/opencode/agents/`, and copies canonical role files/templates into
`~/.hermes/skills/bugbounty/`.

### Step 7: Run Your First Scan

```bash
cd ~/bugbounty/targets/anthropic

# Passive / auto-allowed (all allowlisted roots)
bash run-recon.sh --passive
bash run-monitor.sh
bash run-reporter.sh anthropic.com

# Active / approval-gated
bash run-recon.sh
bash run-analyzer.sh

# Hermes interactive session with the Lead skill preloaded
hermes -s bugbounty/MAIN_AGENT

# OpenCode: open the repo (or any project after global install) and use
# the bounty-lead primary agent (default in .opencode/opencode.jsonc)
```

Do not use Hermes `-z`/`--oneshot` or `--yolo` for active scans/PoC work because
they bypass approval prompts.

### Step 8: Set Up Cron Jobs (Local)

Use the passive runner-script schedule in [Step 7](#step-7-set-up-cron-jobs) above
(`run-recon.sh --passive`, `run-monitor.sh`, `run-reporter.sh`). Do not schedule
approval-gated active work unattended.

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

### OpenCode V2 Setup

- Agents are generated from the canonical prompts by `bash tools/sync-agents.sh`
  into `.opencode/agents/` and installed to `~/.config/opencode/agents/`.
- `.opencode/opencode.jsonc` sets `default_agent: "bounty-lead"` (the Lead).
- Project instructions live in `AGENTS.md`; the Lead delegates to `recon-scout`,
  `vuln-analyzer`, `finding-validator`, `monitor-watcher`, and `report-writer`
  via OpenCode's `subagent` tool.
- Permission rules allow passive recon/monitor, internal report drafting, and
  runtime target access; ask for full recon/analyzer/validator shells and edits;
  deny platform submissions, destructive commands, and extra subagents.
- OpenCode loads project agents when the workspace is the repo; global copies in
  `~/.config/opencode/agents/` keep them available from parent/other folders.

---

## Next Steps

1. **Review the latest Anthropic snapshot** (`targets/anthropic/reports/latest-findings.md`, `scan/latest-scan-summary.md`) and validate the June 21 observations manually
2. **Run the updated passive monitor** from `~/bugbounty/targets/anthropic/` to confirm multi-root CT baseline/dedupe behavior live
3. **Have the Finding Validator reproduce candidate leads** with approval per plan, updating `vulns/vulns-<date>.json` to `validated`/`poc_ready` with evidence
4. **Write working PoCs** and submit clean reports manually through HackerOne (human only)
5. **Reuse for new targets** by creating `targets/<name>/` with the same runner scripts, `scope-domains.txt`, and `scope-guard.sh` layout

---

## References

- HackerOne Hacktivity: https://hackerone.com/hacktivity
- Bugcrowd University: https://bugcrowd.com/university
- PortSwigger Web Security Academy: https://portswigger.net/web-security
- OWASP Testing Guide: https://owasp.org/www-project-web-security-testing-guide/
- Nuclei Templates: https://github.com/projectdiscovery/nuclei-templates
- Bug Bounty Playbook: https://github.com/devanshbatham/Awesome-Bugbounty-Resources
