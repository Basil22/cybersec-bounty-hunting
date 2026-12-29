# Shopify Hunt — Cross-Session Handoff

Last updated: 2026-12-29 (UTC)
Target: Shopify HackerOne (`basil022`)
Repo: `cybersec-bounty-hunting` (branch `main`)
Runtime: `~/bugbounty/targets/shopify/`

## How to Use This File
- Every new session starts by reading this file and `targets/shopify/INDEX.md`.
- Lead/coordinator owns approvals, scope gating, and this file. Only the Lead
  delegates to subagents (`recon-scout`, `vuln-analyzer`, `finding-validator`,
  `monitor-watcher`, `report-writer`). Subagents do not launch other subagents.
- Read targeted summary/artifact files instead of pasting raw logs into chat.
- At the end of each task, update Status / Next Actions / Session Log, then
  commit and push (non-sensitive content only).
- Never put cookies, passwords, session tokens, or raw secret-bearing bodies in
  this file, chat, or git.

## Hard Scope & Safety Rules
- Authoritative allowlist: `targets/shopify/scope-domains.txt`, enforced by
  `scope-guard.sh`. Never edit/broaden it without explicit human confirmation.
- Program rules: `targets/shopify/scope.md`. Snapshot 2026-11-11.
- **Own dev store only:** `=basil022-research.myshopify.com` (created with
  `basil022@wearehackerone.com`). Never touch live merchants or other
  `*.myshopify.com` stores. Never add `*.myshopify.com` broadly.
- **Curated active roots only** (13): `www.shopify.com`, `admin.shopify.com`,
  `accounts.shopify.com`, `partners.shopify.com`, `api.shopify.com`,
  `checkout.shopify.com`, `help.shopify.com`, `developers.shopify.com`,
  `shop.app`, `shop.com`, `shopify.plus`, `help.shop.app`, `shopifyinbox.com`.
  Never run broad active scans over `*.shopify.com` (legacy merchant storefronts
  such as `www.<store>.shopify.com` exist there).
- **Exclude dev/staging/preview hosts from scans** unless explicitly confirmed
  eligible: 12 `*.staging.admin.shopify.com` hosts, `alpha.help.shopify.com`,
  `internal.help.shopify.com`, `preview.admin.shopify.com`.
- **Never request archived third-party org paths** found under `shopify.plus`
  (`regima-*`, `culture-kings-usa-inc`, `tf-apparel-pty-ltd-1`, user/store IDs).
  Any authenticated `shopify.plus` check is limited to the owner's own org.
- Never replay archived flow tokens from `accounts.shopify.com` (`lookup`,
  `select`, `session-service/login` states).
- Forbidden: DoS, destructive actions, persistence, credential exfiltration,
  brute force, support/chatbot contact, automated platform submission.
- Active work requires fresh explicit user approval each step (full recon,
  analyzer, any authenticated/PoC probe, JS fetching, new external requests).
  Approval must state exact action, scope, data sent, rate limits, stop
  conditions. Passive recon/monitor and internal reporting are auto-allowed.
- HackerOne submission is human-only. Programs require manual validation and a
  working PoC; AI/auto-scanner-only reports are rejected.
- Secret files (local only, mode 600, never committed or printed):
  `~/.config/bugbounty/shopify.env` (store login) and
  `~/.config/bugbounty/shopify-cookies.txt` (admin cookie jar). The exported
  cookie session expired `2026-12-27T20:12:03Z`; a fresh local export is needed
  before further authenticated browser/curl work. Never paste cookies in chat.

## Current Status (2026-12-29)
Stage: recon + baseline complete; **awaiting explicit approval for the
production-only analyzer pass**. No confirmed findings; no `vulns/vulns-*.json`
exists yet; lifecycle `lead → validated → poc_ready → reported` none reached.

### Completed
- Repo `main` pushed through `27f7d5b`; offline tests: 228 passed, 0 failed
  (`bash tests/run-tests.sh`).
- Passive baseline recon 2026-12-25: 25,398 in-scope subdomains; passive
  monitor baseline stored in runtime `monitor/`/`state/`.
- Dev store baseline 2026-12-27:
  - Unauth requests to 6 storefront paths → `403` with `cf-mitigated: challenge`
    (Cloudflare), no application response.
  - Single authed curl to `https://admin.shopify.com/store/basil022-research`
    → `200` admin shell.
  - Stage 2A browser baseline (local headless Chromium/Playwright, approved)
    → authenticated Home `200`, `basil022-research · Home · Shopify Plus`, no
    challenge; unauth control redirected toward `/login` and was blocked by
    scope lock. No vulnerability candidate. Evidence:
    runtime `scan/2026-12-27/store-authenticated/admin-browser-results.json`
    and screenshots (mode 600, not committed).
- Active recon 2026-12-27 (approved, 13 curated roots; limited threads):
  - 28 in-scope subdomains (0 new), 24 live hosts (12 staging 403 + 12
    production), 3,446 raw URL lines → 3,413 in-scope after scope filter
    (dropped 32 apex `shopify.com`, 1 `www.shopifyinbox.com`).
  - Ports: only 80/443 open on live hosts (nmap top 10, `-T2`).
  - No vulnerability candidates. Runtime output:
    `recon/2026-12-27/` (`summary.md`, `live_urls.txt`, `all_subdomains.txt`,
    `endpoints.txt`, `gau_urls.txt`).
- Analyzer hardening (commits `39b1225`, `5d8aba9`, `27f7d5b`), runtime copies
  synced:
  - Manually follows redirects hop-by-hop **only in scope**; logs blocked ones
    to `scope_blocked_redirects.txt`; skips header finding for blocked hosts.
  - Nuclei uses `-dr` (disable redirects) and `-rl "$NUCLEI_RATE_LIMIT"`.
  - Optional `MANUAL_CHECK_DELAY` seconds between manual curl probes.
- Repo summaries:
  - `targets/shopify/recon/latest-summary.md` (passive + active recon)
  - `targets/shopify/scan/latest-scan-summary.md` (store baseline + Stage 2A)

### Blocked / Not Done
- Analyzer pass: not run yet; requires user approval (see below).
- Authenticated admin follow-up (read-only page walk / permission boundaries):
  blocked on fresh cookie export and explicit new approval; limited-permission
  staff test account not created yet.
- Any PoC/validation: none; no `vulns/` candidates.
- Optional passive monitor refresh: auto-allowed, not yet run since 2026-12-25.

## Next Action (Approval Required)
Prepared persistent production-only analyzer workspace (no network sent):
`~/bugbounty/targets/shopify/state/analyzer-prod-workspace/target/`
- Scope files copied unchanged from repo/runtime: `scope-domains.txt`,
  `scope-guard.sh`, `run-analyzer.sh`.
- `recon/2026-12-27/live_urls.txt`: 12 production live hosts only (staging
  removed): `accounts.shopify.com`, `beta.help.shopify.com`,
  `beta-help.shopify.com`, `checkout.shopify.com`, `classic-help.shopify.com`,
  `developers.shopify.com`, `help.shop.app`, `help.shopify.com`,
  `newhelp.shopify.com`, `partners.shopify.com`, `shop.app`,
  `www.shopify.com`.
- `recon/2026-12-27/all_subdomains.txt`: 13 production subdomains only
  (staging/alpha/internal/preview removed).

Exact command to request approval for:
```bash
cd ~/bugbounty/targets/shopify/state/analyzer-prod-workspace/target
BUG_BOUNTY_DATE=2026-12-29 NUCLEI_RATE_LIMIT=5 MANUAL_CHECK_DELAY=0.5 \
  bash run-analyzer.sh \
  www.shopify.com accounts.shopify.com beta.help.shopify.com \
  beta-help.shopify.com checkout.shopify.com classic-help.shopify.com \
  developers.shopify.com help.shop.app help.shopify.com \
  newhelp.shopify.com partners.shopify.com shop.app
```
- Data sent: standard nuclei GET/HEAD templates (`cves/`, `exposures/`,
  `misconfiguration/`, `takeovers/`) at ≤5 req/s with redirects disabled; ~23
  sequential GET probes per host (~276) at ~0.5s spacing; header GETs.
- Not sent: no cookies/auth, no POSTs, no custom exploit payloads, no staging/dev
  hosts, no third-party org paths.
- Stop conditions: abort on persistent 429/Cloudflare challenge, 5xx/network
  spike; never follow out-of-scope redirects; do not retry storms.
- After approved run: copy scan outputs from workspace
  `target/scan/2026-12-29/` into runtime `~/bugbounty/targets/shopify/scan/2026-12-29/`
  (do not overwrite existing `scan/2026-12-27/`), review output, create candidate
  entries only in `vulns/vulns-<date>.json` with `status: "lead"`,
  `verified: false`, update repo scan summary + this handoff.
- Delegation: Lead asks approval first, then delegates the run to
  `vuln-analyzer` subagent with the exact command/paths/stop conditions; only
  the Lead delegates.

## Queued Work After Analyzer
1. Review any analyzer hits manually; for each candidate, request approval for
   `finding-validator` reproduction/PoC. Never treat scanner output as verified.
2. Optional parallel auto-allowed task: `monitor-watcher` runs passive
   `bash run-monitor.sh` in runtime and reports CT/CVE/DNS diffs.
3. Authenticated admin track (separate session, user-blocked):
   - User creates a limited-permission staff account on `basil022-research` with
     a second controlled email (no Settings/payment/theme/PII permissions) and
     completes invite/OTP manually.
   - Save fresh session cookies locally to a new `600` file (e.g.
     `~/.config/bugbounty/shopify-staff-cookies.raw`); do not paste in chat.
   - Request new approval for a minimal read-only page walk limited to approved
     admin paths and own store.
4. If a validated finding emerges: ask approval for `finding-validator` safe PoC,
   then `report-writer` internal draft; human submits manually.

## Session Template for New Sessions
Use a fresh `bounty-lead` session with a short prompt:
> Read `targets/shopify/HANDOFF.md` and `targets/shopify/INDEX.md` first.
> Continue the Shopify hunt. Current task: `<one bounded task>`. Follow the
> scope/approval rules in `AGENTS.md` and the target scope files. Do not repeat
> completed recon. Update `HANDOFF.md` and artifacts when done.

## Session Log
- 2026-12-25: Passive recon + monitor baseline.
- 2026-12-27: Store baseline, Stage 2A browser baseline, active recon, analyzer
  scope-redirect/nuclei hardening, URL filtering fix.
- 2026-12-29: Created cross-session handoff + persistent production-only
  analyzer workspace; corrected staging host count in recon summary. No new
  external requests.
