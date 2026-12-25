# Cybersec Bug Bounty Hunting

P5 — Scope-guarded, multi-subagent bug bounty support for **OpenCode V2** and **Hermes**.

## Team Shape: Lead + 5 Subagents

| Role | Canonical prompt | OpenCode agent | Responsibility |
|------|------------------|----------------|----------------|
| Bug Bounty Lead (main) | `skills/bugbounty/MAIN_AGENT.md` | `bounty-lead` (primary) | Scope gate, planning, delegation, approvals, finding lifecycle, escalation |
| Recon Scout | `skills/bugbounty/SCANNER.md` | `recon-scout` | Passive subdomain/CT enumeration; full active recon only after approval |
| Vulnerability Analyzer | `skills/bugbounty/ANALYZER.md` | `vuln-analyzer` | Nuclei + baseline-aware manual checks after approval; produces candidate `lead` findings |
| Finding Validator / PoC | `skills/bugbounty/VALIDATOR.md` | `finding-validator` | Approved manual reproduction and minimal safe PoC; sets `validated` / `poc_ready` |
| Monitor Watcher | `skills/bugbounty/MONITOR.md` | `monitor-watcher` | Passive CT, NVD CVE, and DNS monitoring across all allowlisted roots |
| Report Writer | `skills/bugbounty/REPORTER.md` | `report-writer` | Internal triage drafts only; never submits |

Only the Lead delegates; subagents never launch other subagents. In OpenCode the
Lead uses the `subagent` tool with the agent IDs above. In Hermes the Lead uses
`delegate_task` and loads the matching role prompt. Both harnesses share the
same canonical role prompts in `skills/bugbounty/`.

## Scope Gate

- Allowlists are per target: `targets/<target>/scope-domains.txt` (runtime
  `~/bugbounty/targets/<target>/scope-domains.txt`).
- Current targets:
  - `anthropic` — plain roots `anthropic.com`, `claude.ai`; subdomains are in
    scope. `anthropic.atlassian.com` is **not** enabled for automation until
    confirmed as an in-scope asset on HackerOne.
  - `shopify` — policy snapshot 2026-11-11: `*.shopify.com` (subdomains only,
    apex excluded), exact hosts (`shop.app`, `shop.com`, `shopify.plus`,
    `help.shop.app`, `shopifyinbox.com`), and wildcard assets
    (`*.shopifycs.com`, `*.pci.shopifyinc.com`, `*.shopifykloud.com`,
    `*.shopifycloud.com`, `*.shopifysvc.com`, `*.shopify.io`). Explicit denials
    exclude out-of-scope hosts such as `cdn`, `livechat`, `community`,
    `*.email.shopify.com`, `supplier-portal.shopifycloud.com`, and invoice hosts.
- Allowlist syntax: plain `domain` = apex + subdomains; `*.domain` = subdomains
  only; `=host` = exact host only; `!pattern` = deny (takes precedence over
  allow). URLs, wildcards passed as args, suffix tricks (`notexample.com`), and
  unlisted domains are rejected.
- Shopify store rule: only a dev store you created with your
  `@wearehackerone.com` email may be tested. Never probe live merchant stores,
  including legacy `<store>.shopify.com` / `www.<store>.shopify.com` hosts that
  appear in passive enumeration. Add only your own `=your-store.myshopify.com`
  after creation and human confirmation.
- Every runner script loads `targets/<target>/scope-guard.sh`, rejects
  out-of-scope root arguments before any network call, and filters discovered
  domains/URLs to the allowlist. Never bypass the guard or broaden the allowlist
  without explicit human confirmation.
- Set `SCOPE_DOMAINS_FILE` to override the allowlist file (used by offline tests).

## Autonomy & Approval Policy

| Action | Policy |
|--------|--------|
| Local reads, planning, offline tests, internal report drafting (`run-reporter.sh`) | **Allow automatically** |
| Passive recon: `bash run-recon.sh --passive` (subfinder + crt.sh only) | **Allow automatically** |
| Passive monitor: `bash run-monitor.sh` (crt.sh, NVD CVEs, DNS diffs) | **Allow automatically** |
| Full/active recon: `bash run-recon.sh` (httpx, whatweb, gau, waybackurls, nmap) | **Ask first** |
| Analyzer: `bash run-analyzer.sh` (nuclei + manual curl checks) | **Ask first** |
| Validator probes / any PoC step (manual curl requests, etc.) | **Ask first per approved plan** |
| JS file fetching or any other external request | **Ask first** |
| HackerOne / Bugcrowd / Intigriti submission or report APIs | **Never** (human only) |
| Out-of-scope targets, destructive/DoS, persistence, credential exfiltration | **Never** |

Hermes `-z`/`--oneshot` and `--yolo` bypass approval prompts. Use interactive
Hermes sessions (`hermes -s bugbounty/MAIN_AGENT`) for active or approval-gated
work; never use `-z` for scans or PoCs.

## Finding Lifecycle

```text
lead → validated → poc_ready → reported
```

- **`lead`** — unverified candidate from recon, analyzer, monitor, or user hint
  (`verified: false`).
- **`validated`** — manually reproduced with approved requests; evidence
  recorded (`verified: true`), no working PoC yet.
- **`poc_ready`** — approved minimal, non-destructive working PoC recorded.
- **`reported`** — internal triage draft generated for human review. **Not
  submitted.** `platform_submitted` stays `null` until a human submits manually.

Only the Finding Validator (after approved work) or a human may move a finding
from `lead` to `validated`/`poc_ready`. **No agent may submit to any platform.**
Anthropic and Shopify both reject AI-generated/auto-scanner reports and require
manual validation plus a working PoC; the human owns final validation judgment
and submission. Use an `@wearehackerone.com` email for account creation where
the program requires it (both programs), and add `X-HackerOne-Handle: <handle>`
to requests when required.

## Structure

- `skills/bugbounty/` — Canonical 6-role prompts and JSON/Markdown templates
- `.opencode/agents/*.md` — Generated OpenCode agents (frontmatter + canonical body)
- `.opencode/opencode.jsonc` — Sets `default_agent: "bounty-lead"`
- `AGENTS.md` — Project instructions for OpenCode/Hermes
- `tools/sync-agents.sh` — Regenerates `.opencode/agents/` and installs copies
  to `~/.config/opencode/agents/` and `~/.hermes/skills/bugbounty/`
- `docs/BUG_BOUNTY_AGENT_TEAM.md` — Architecture, roles, setup, and workflow
- `targets/anthropic/` — Anthropic workspace: runner scripts, scope guard, config
- `targets/shopify/` — Shopify workspace: runner scripts, scope guard, config
- `tests/` — Offline test suite using mocked security tools

## Runtime Layout

The live runtime is `~/bugbounty/` (WSL/Ubuntu). Each target has its own
workspace where runner scripts live alongside scope/config and outputs:

```text
~/bugbounty/
├── targets.txt                     # domain|program|platform|status|notes
├── tools/                          # path.sh, INSTALL.md, whatweb
└── targets/<target>/
    ├── scope-domains.txt           # automation allowlist (one root per line)
    ├── scope-guard.sh              # shared scope validation/source helper
    ├── run-recon.sh / run-analyzer.sh / run-monitor.sh / run-reporter.sh
    ├── recon/<date>/               # subdomains, live_hosts.txt, live_urls.txt, etc.
    ├── scan/<date>/                # hosts.txt, nuclei_*.txt, manual_checks.txt, etc.
    ├── vulns/vulns-<date>.json     # structured findings (reporter input)
    ├── state/                      # known_subdomains.txt, seen_cves.json, dns_state.json
    ├── monitor/                    # summaries, alerts, cve_keywords.txt
    └── reports/                    # internal triage drafts
```

Legacy directories under `~/bugbounty/{recon,scan,monitor,reports,state}` and
`~/bugbounty/anthropic/` are historical/deprecated; the monitor auto-imports
legacy baselines when migrating.

## Pipeline Scripts

All four scripts plus `scope-guard.sh` and `scope-domains.txt` are self-contained
and safe to copy into a runtime target directory.

```bash
# Passive (auto-allowed): scans all allowlisted roots unless roots are passed
bash run-recon.sh --passive

# Active/full recon (ask first): httpx, whatweb, gau, waybackurls, nmap
bash run-recon.sh

# Analyzer (ask first): nuclei + baseline-aware manual checks; scope-filtered
bash run-analyzer.sh

# Passive monitor (auto-allowed): CT + NVD CVEs + DNS across all roots
bash run-monitor.sh

# Internal report draft (auto-allowed): prefers vulns/vulns-*.json
bash run-reporter.sh <target-domain>
```

With no root arguments, `run-recon.sh`, `run-analyzer.sh`, and `run-monitor.sh`
use every root in `scope-domains.txt`, validating each root and filtering
discovered assets to the allowlist.

Environment overrides:
- `BUGBOUNTY_TARGET_DIR` — output target directory (default: directory containing the script)
- `BUGBOUNTY_TOOLS_DIR` — tools directory with `path.sh` (default: `~/bugbounty/tools`)
- `SCOPE_DOMAINS_FILE` — scope allowlist (default: `$OUTPUT_DIR/scope-domains.txt`)
- `BUG_BOUNTY_DATE` — run date/timestamp override (useful for repeatable runs)
- Script-specific overrides (`NMAP_TOP_PORTS`, `MAX_URLS`, `NUCLEI_RATE_LIMIT`,
  `CVE_KEYWORDS`, `CVE_LOOKBACK_DAYS`, `NVD_REQUEST_DELAY`, `DNS_MAX_SUBS`,
  `REPORTER_PROGRAM`, `REPORTER_PLATFORM`, `REPORTER_NAME`, `VULNS_FILE`)

Key outputs:
- Recon: `recon/<date>/live_hosts.txt` (rich httpx output) and `live_urls.txt` (plain URLs)
- Analyzer: `scan/<date>/` (`hosts.txt`, nuclei output, `manual_checks.txt`, `redirects.txt`, `missing_headers.txt`, `summary.md`)
- Monitor: `state/` (`known_subdomains.txt`, `seen_cves.json`, `dns_state.json`) and `monitor/` summaries/alerts
- Reporter: `reports/bug-bounty-report-<date>.md`, preferring structured `vulns/vulns-*.json`

## Agent Setup

```bash
# Regenerate repo .opencode/agents/ from canonical role prompts and install
# OpenCode agents + Hermes skill copies for this machine
bash tools/sync-agents.sh

# Repo only (no global install)
bash tools/sync-agents.sh --repo-only
```

OpenCode: open in a directory where the agents are discoverable (the repo itself,
or any project after the global install to `~/.config/opencode/agents/`), then
select `bounty-lead` (the configured default).

Hermes: start an interactive session with the Lead skill preloaded:

```bash
hermes -s bugbounty/MAIN_AGENT
```

## Repo Snapshots vs Raw Output

Git tracks curated outputs: documentation, scripts/configs, latest summaries
(`latest-summary.md`, `latest-scan-summary.md`, `latest-monitor.md`, `latest-findings.md`),
and structured findings JSON (`vulns/vulns-*.json`). Bulky/intermediate runtime files
(`crt-raw.json`, `gau_urls.txt`, state baselines, raw per-date scan directories) stay
ignored locally.

## Testing

Run the offline test suite (mocked tools, no network access):

```bash
bash tests/run-tests.sh
```

It covers scope rejection/allowlisting, multi-root passive recon, multi-root CT
monitor coverage and partial-failure baseline preservation, scope filtering in
the analyzer, reporter lifecycle rendering, and OpenCode/Hermes parity.

## Documentation

- `docs/BUG_BOUNTY_AGENT_TEAM.md` — Full architecture, roles, setup, and workflow
- `AGENTS.md` — Project instructions and approval policy
- `targets/anthropic/INDEX.md` — Anthropic output file index
- `targets/anthropic/scope.md` / `recon-config.md` — Anthropic program scope & recon config
- `targets/shopify/INDEX.md` — Shopify output file index
- `targets/shopify/scope.md` / `recon-config.md` — Shopify program scope & recon config
- `tools/INSTALL.md` — Installed tools and PATH setup

## License

Private.
