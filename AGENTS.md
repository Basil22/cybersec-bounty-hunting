# Project Instructions — Cybersec Bug Bounty Hunting

This repository configures a scope-guarded, multi-subagent bug bounty workflow
for OpenCode and Hermes. Canonical role prompts are in `skills/bugbounty/`;
generated OpenCode agents are in `.opencode/agents/`.

## Agent Team

Use the `bounty-lead` primary agent to orchestrate a **Lead + 5 subagents** team:

| Role | Canonical prompt | OpenCode agent | Hermes role file |
|------|------------------|----------------|------------------|
| Bug Bounty Lead (main) | `skills/bugbounty/MAIN_AGENT.md` | `bounty-lead` (primary) | `~/.hermes/skills/bugbounty/MAIN_AGENT.md` |
| Recon Scout | `skills/bugbounty/SCANNER.md` | `recon-scout` | `~/.hermes/skills/bugbounty/SCANNER.md` |
| Vulnerability Analyzer | `skills/bugbounty/ANALYZER.md` | `vuln-analyzer` | `~/.hermes/skills/bugbounty/ANALYZER.md` |
| Finding Validator / PoC | `skills/bugbounty/VALIDATOR.md` | `finding-validator` | `~/.hermes/skills/bugbounty/VALIDATOR.md` |
| Monitor Watcher | `skills/bugbounty/MONITOR.md` | `monitor-watcher` | `~/.hermes/skills/bugbounty/MONITOR.md` |
| Report Writer | `skills/bugbounty/REPORTER.md` | `report-writer` | `~/.hermes/skills/bugbounty/REPORTER.md` |

Only the Lead delegates; subagents do not launch other subagents. In Hermes use
`delegate_task` and load the matching role prompt; in OpenCode use the
`subagent` tool with the IDs above.

## Scope Gate

- Each target has its own workspace: `targets/<target>/` (repo) and
  `~/bugbounty/targets/<target>/` (runtime). Its `scope-domains.txt` is the
  authoritative automation allowlist; program rules live in `scope.md`.
- Current targets: `anthropic` (roots `anthropic.com`, `claude.ai`) and
  `shopify` (Shopify HackerOne scope snapshot 2026-11-11).
- Allowlist syntax (enforced by `scope-guard.sh`): plain `domain` = apex +
  subdomains; `*.domain` = subdomains only; `=host` = exact host only;
  `!pattern` = deny (takes precedence). URLs, wildcards passed as args, suffix
  tricks (`notexample.com`), and unlisted domains are rejected.
- Runner scripts load `scope-guard.sh` and reject out-of-scope targets/discovered
  assets. Never bypass it or broaden any `scope-domains.txt` without explicit
  user confirmation. Shopify store testing is limited to your own dev store
  created with your HackerOne `@wearehackerone.com` email; never touch live
  merchants, other stores, or `*.myshopify.com` broadly. `anthropic.atlassian.com`
  stays disabled until confirmed.

## Approval Policy

| Action | Policy |
|--------|--------|
| Local reads, plans, offline tests, internal report drafting (`run-reporter.sh`) | Auto-allowed |
| Passive recon (`bash run-recon.sh --passive`: subfinder + crt.sh) | Auto-allowed |
| Passive monitor (`bash run-monitor.sh`: CT + NVD CVEs + DNS) | Auto-allowed |
| Full/active recon (`bash run-recon.sh`: httpx/whatweb/gau/waybackurls/nmap) | Ask first |
| Analyzer (`bash run-analyzer.sh`: nuclei + manual curl checks) | Ask first |
| Validator probes / any PoC step (curl/manual requests) | Ask first per approved plan |
| JS fetching or any other external request | Ask first |
| HackerOne/Bugcrowd/Intigriti submission or report APIs | Never (human only) |
| Out-of-scope, destructive/DoS, persistence, credential exfiltration | Never |

Hermes `-z`/`--oneshot` and `--yolo` bypass approvals: use interactive Hermes
sessions for active or approval-gated work. Never use `-z` for scans/PoC.

## Finding Lifecycle

`lead → validated → poc_ready → reported`

- `lead`: unverified candidate from recon/analyzer/monitor (`verified: false`).
- `validated`: manually reproduced with approved requests (`verified: true`).
- `poc_ready`: approved minimal, non-destructive working PoC recorded.
- `reported`: internal triage draft generated; **not submitted**.
- Only humans submit. `platform_submitted` remains `null`. Anthropic requires
  manual validation + a working PoC and rejects AI-generated/auto-scanner reports.
- Use the schema in `skills/bugbounty/templates/finding.md` and store findings in
  `vulns/vulns-<date>.json`. Never fabricate evidence or mark unverified scanner
  output as confirmed.

## Canonical Runtime Paths

- Runtime roots: `~/bugbounty/targets/<target>/` (e.g. `anthropic`, `shopify`)
  - `scope-domains.txt`, `scope-guard.sh`, `scope.md`, `recon-config.md`
  - `recon/<date>/`, `scan/<date>/`, `vulns/`, `monitor/`, `state/`, `reports/`
- Repository copies/config: `targets/<target>/`
- Role prompts: `skills/bugbounty/` (source of truth)
- Templates: `skills/bugbounty/templates/`

## Common Commands

```bash
# Run offline mocked tests (no network)
bash tests/run-tests.sh

# Regenerate .opencode/agents from canonical prompts and install copies
bash tools/sync-agents.sh

# Passive recon / monitor (auto-allowed; replace <target> with active target)
cd ~/bugbounty/targets/<target>
bash run-recon.sh --passive
bash run-monitor.sh

# Active steps: ask the user first, then run from the runtime target directory
bash run-recon.sh
bash run-analyzer.sh
bash run-reporter.sh <target-domain>
```

OpenCode setup: `.opencode/opencode.jsonc` sets `default_agent` to `bounty-lead`;
`.opencode/agents/*.md` are generated by `tools/sync-agents.sh`. Hermes copies
live in `~/.hermes/skills/bugbounty/`; load the registered `bug-bounty-agents`
skill interactively with `hermes -s bug-bounty-agents`.

## Human-Only Steps

Manual validation judgment, PoC approval, final review, and platform submission
are human-only. Programs such as Anthropic and Shopify require manual
validation + a working PoC and reject AI-generated/auto-scanner reports; the
human must use an `@wearehackerone.com` email for account creation where
required and add `X-HackerOne-Handle: <handle>` to requests when required.
