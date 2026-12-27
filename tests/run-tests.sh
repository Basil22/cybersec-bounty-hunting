#!/usr/bin/env bash
# Offline test suite for the bug bounty pipeline scripts.
# Uses mocked binaries on PATH; makes no network requests.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPTS="$ROOT/targets/anthropic"
MOCKBIN="$ROOT/tests/mocks"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); echo "  ok: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1" >&2; }
check_contains() {
    local file="$1" pattern="$2" label="$3"
    if [ -f "$file" ] && grep -qF -- "$pattern" "$file"; then pass "$label"; else fail "$label (missing '$pattern' in $file)"; fi
}
check_not_contains() {
    local file="$1" pattern="$2" label="$3"
    if [ ! -f "$file" ] || ! grep -qF -- "$pattern" "$file"; then pass "$label"; else fail "$label (unexpected '$pattern' in $file)"; fi
}
check_line_count() {
    local file="$1" expected="$2" label="$3" actual
    actual=$(wc -l < "$file" | tr -d ' ')
    if [ "$actual" = "$expected" ]; then pass "$label"; else fail "$label (expected $expected lines, got $actual)"; fi
}

echo "== Static checks =="
for script in "$SCRIPTS"/run-*.sh "$SCRIPTS/scope-guard.sh" "$ROOT/tools/sync-agents.sh"; do
    name=$(basename "$script")
    if bash -n "$script"; then pass "bash -n $name"; else fail "bash -n $name"; fi
    if LC_ALL=C grep -q $'\r' "$script"; then fail "$name has CRLF line endings"; else pass "$name has LF line endings"; fi
done

for pair in \
    "bounty-lead:MAIN_AGENT.md" \
    "recon-scout:SCANNER.md" \
    "vuln-analyzer:ANALYZER.md" \
    "finding-validator:VALIDATOR.md" \
    "monitor-watcher:MONITOR.md" \
    "report-writer:REPORTER.md"; do
    agent="${pair%%:*}"
    role="${pair#*:}"
    if python3 - "$ROOT/.opencode/agents/$agent.md" "$ROOT/skills/bugbounty/$role" "$agent" <<'PY'
import pathlib
import sys

agent_path, role_path, agent_name = sys.argv[1:4]
text = pathlib.Path(agent_path).read_text(encoding="utf-8")
if not text.startswith("---\n"):
    raise SystemExit(1)
end = text.find("\n---\n", 4)
if end == -1:
    raise SystemExit(1)
frontmatter = text[:end]
expected_mode = "primary" if agent_name == "bounty-lead" else "subagent"
if f'mode: "{expected_mode}"' not in frontmatter:
    raise SystemExit(1)
if "permissions:" not in frontmatter:
    raise SystemExit(1)
if text[end + 5:] != pathlib.Path(role_path).read_text(encoding="utf-8"):
    raise SystemExit(1)
PY
    then pass "OpenCode agent $agent matches canonical $role"; else fail "OpenCode agent $agent parity/mode/permissions"; fi
done

if [ -f "$ROOT/AGENTS.md" ] && grep -q "bounty-lead" "$ROOT/AGENTS.md"; then pass "root AGENTS.md team instructions"; else fail "root AGENTS.md missing"; fi
if grep -q '"default_agent": "bounty-lead"' "$ROOT/.opencode/opencode.jsonc"; then pass "OpenCode default agent is bounty-lead"; else fail "OpenCode default agent missing"; fi
for role in MAIN_AGENT VALIDATOR SCANNER ANALYZER MONITOR REPORTER; do
    if [ -f "$ROOT/skills/bugbounty/$role.md" ]; then pass "canonical role $role.md present"; else fail "canonical role $role.md missing"; fi
done
if grep -q "anthropic.com" "$SCRIPTS/scope-domains.txt" && grep -q "claude.ai" "$SCRIPTS/scope-domains.txt"; then pass "scope allowlist contains anthropic.com and claude.ai"; else fail "scope allowlist missing roots"; fi

chmod +x "$MOCKBIN"/* 2>/dev/null || true
export PATH="$MOCKBIN:$PATH"
export BUGBOUNTY_TOOLS_DIR="$WORK/emptytools"
mkdir -p "$BUGBOUNTY_TOOLS_DIR"
export BUGBOUNTY_TARGET_DIR="$WORK/bugbounty/targets/anthropic"
OUT="$BUGBOUNTY_TARGET_DIR"
mkdir -p "$OUT" "$WORK/fixtures"

# ---------- Fixtures ----------
printf 'example.com\n' > "$WORK/fixtures/scope-domains.txt"
export SCOPE_DOMAINS_FILE="$WORK/fixtures/scope-domains.txt"
printf 'alpha.example.com\nbeta.example.com\ndocs.example.com\n' > "$WORK/fixtures/subfinder1.txt"
printf 'alpha.example.com\nbeta.example.com\ndocs.example.com\ndelta.example.com\n' > "$WORK/fixtures/subfinder2.txt"

cat > "$WORK/fixtures/crt1.json" <<'JSON'
[
  {"name_value": "*.alpha.example.com\ngamma.example.com"},
  {"name_value": "alpha.example.com"},
  {"name_value": "docs.example.com"},
  {"name_value": "bad name!"}
]
JSON

echo ""
echo "== Scope guard: rejects invalid/out-of-scope roots =="
for bad in example.net 'https://example.com' '*.example.com' notexample.com; do
    if BUG_BOUNTY_DATE=2026-01-01 bash "$SCRIPTS/run-recon.sh" --passive "$bad" > "$WORK/scope-bad.log" 2>&1; then
        fail "recon accepts invalid/out-of-scope root: $bad"
    else
        check_contains "$WORK/scope-bad.log" "out of scope" "recon rejects $bad"
    fi
done
if BUG_BOUNTY_DATE=2026-01-01 bash "$SCRIPTS/run-monitor.sh" example.net > "$WORK/scope-monitor-bad.log" 2>&1; then
    fail "monitor accepts out-of-scope root"
else
    check_contains "$WORK/scope-monitor-bad.log" "out of scope" "monitor rejects out-of-scope root"
fi
if BUG_BOUNTY_DATE=2026-01-01 bash "$SCRIPTS/run-analyzer.sh" example.net > "$WORK/scope-analyzer-bad.log" 2>&1; then
    fail "analyzer accepts out-of-scope root"
else
    check_contains "$WORK/scope-analyzer-bad.log" "out of scope" "analyzer rejects out-of-scope root"
fi
if SCOPE_DOMAINS_FILE="$WORK/fixtures/missing-scope.txt" BUG_BOUNTY_DATE=2026-01-01 \
    bash "$SCRIPTS/run-recon.sh" --passive example.com > "$WORK/scope-missing.log" 2>&1; then
    fail "recon runs without a scope allowlist"
else
    check_contains "$WORK/scope-missing.log" "scope allowlist not found" "missing scope allowlist fails loudly"
fi

echo ""
echo "== Recon: --passive multi-root merge (no active probing) =="
cat > "$WORK/fixtures/scope-multi.txt" <<'TXT'
example.com
example.org
TXT
mkdir -p "$WORK/fixtures/subfinder-multi" "$WORK/fixtures/crt-multi"
printf 'alpha.example.com\nbeta.example.com\n' > "$WORK/fixtures/subfinder-multi/example.com.txt"
printf 'www.example.org\napi.example.org\n' > "$WORK/fixtures/subfinder-multi/example.org.txt"
cat > "$WORK/fixtures/crt-multi/example.com.json" <<'JSON'
[
  {"name_value": "*.ct.example.com\nct.example.com"},
  {"name_value": "notexample.com\nevil.test"}
]
JSON
cat > "$WORK/fixtures/crt-multi/example.org.json" <<'JSON'
[
  {"name_value": "ct.example.org\nout.example.net"}
]
JSON
MULTI_OUT="$WORK/multi-recon"
MULTI_ENV=(
    SCOPE_DOMAINS_FILE="$WORK/fixtures/scope-multi.txt"
    BUGBOUNTY_TARGET_DIR="$MULTI_OUT"
    MOCK_SUBFINDER_DIR="$WORK/fixtures/subfinder-multi"
    MOCK_CRT_JSON_DIR="$WORK/fixtures/crt-multi"
    BUG_BOUNTY_DATE=2026-01-10
)
env "${MULTI_ENV[@]}" bash "$SCRIPTS/run-recon.sh" --passive > "$WORK/recon-multi.log" 2>&1
if [ $? -ne 0 ]; then fail "multi-root passive recon exited non-zero"; else pass "multi-root passive recon exited zero"; fi
MRECON="$MULTI_OUT/recon/2026-01-10"
check_line_count "$MRECON/subdomains.txt" 4 "multi-root subfinder results merged (4)"
check_line_count "$MRECON/ct_subdomains.txt" 2 "multi-root CT results merged and scope-filtered (2)"
check_line_count "$MRECON/all_subdomains.txt" 6 "multi-root all_subdomains merged (6)"
check_contains "$MRECON/all_subdomains.txt" "ct.example.org" "CT subdomain for second root included"
check_not_contains "$MRECON/all_subdomains.txt" "notexample.com" "suffix-trick CT entry filtered out"
check_not_contains "$MRECON/all_subdomains.txt" "out.example.net" "out-of-scope CT entry filtered out"
check_line_count "$MRECON/live_urls.txt" 0 "passive recon writes empty live_urls"
check_line_count "$MRECON/tech_stack.txt" 0 "passive recon skips whatweb"
check_line_count "$MRECON/ports.nmap" 0 "passive recon skips nmap"
check_contains "$MRECON/summary.md" "Mode: passive" "passive recon summary mode"
check_contains "$MRECON/summary.md" "Roots: example.com example.org" "passive recon summary roots"
check_contains "$WORK/recon-multi.log" "Passive mode — skipping live probing" "passive recon log notes skipped active steps"

echo ""
echo "== Recon: first run =="
MOCK_CRT_JSON="$WORK/fixtures/crt1.json" MOCK_SUBFINDER_FILE="$WORK/fixtures/subfinder1.txt" \
    BUG_BOUNTY_DATE=2026-01-02 bash "$SCRIPTS/run-recon.sh" example.com > "$WORK/recon1.log" 2>&1
if [ $? -ne 0 ]; then fail "recon first run exited non-zero"; else pass "recon first run exited zero"; fi
RECON1="$OUT/recon/2026-01-02"
check_line_count "$RECON1/all_subdomains.txt" 4 "all_subdomains has 4 unique domains"
check_contains "$RECON1/all_subdomains.txt" "gamma.example.com" "CT wildcard SAN parsed"
check_not_contains "$RECON1/all_subdomains.txt" "bad name" "invalid CT entry filtered"
check_line_count "$RECON1/live_urls.txt" 4 "live_urls has 4 plain URLs"
if LC_ALL=C grep -q $'\x1b' "$RECON1/live_urls.txt"; then fail "live_urls contains ANSI escapes"; else pass "live_urls has no ANSI escapes"; fi
if LC_ALL=C grep -q $'\x1b' "$RECON1/live_hosts.txt"; then pass "live_hosts retains rich ANSI output"; else fail "live_hosts should retain raw httpx output"; fi
check_contains "$RECON1/live_urls.txt" "https://alpha.example.com" "live_urls has alpha"
check_contains "$RECON1/live_urls.txt" "http://preview.example.com" "live_urls preserves URL scheme"
check_line_count "$RECON1/live_hostnames.txt" 4 "live_hostnames has 4 hosts"
check_contains "$RECON1/live_hostnames.txt" "preview.example.com" "hostname extracted from URL"
check_contains "$RECON1/tech_stack.txt" "WhatWeb result for https://alpha.example.com" "tech detection uses plain URLs"
check_contains "$RECON1/endpoints.txt" "https://alpha.example.com/app?x=1" "gau URLs collected"
check_contains "$RECON1/endpoints.txt" "http://alpha.example.com/legacy" "waybackurls URLs collected"
check_line_count "$RECON1/endpoints.txt" 3 "endpoints deduplicated"
check_not_contains "$RECON1/endpoints.txt" "evil.test" "out-of-scope gau URLs filtered"
check_not_contains "$RECON1/endpoints.txt" "notexample.com" "out-of-scope waybackurls URLs filtered"
check_not_contains "$RECON1/gau_urls.txt" "evil.test" "raw URL output filtered before writing"
check_not_contains "$RECON1/gau_urls.txt" "notexample.com" "raw wayback output filtered before writing"
check_contains "$RECON1/ports.nmap" "80/tcp open http" "nmap output saved"
check_contains "$RECON1/summary.md" "Subdomains found: 4" "recon summary total"
check_contains "$RECON1/summary.md" "New subdomains: N/A (first run)" "recon summary first run marker"
if [ -f "$RECON1/new_subdomains.txt" ] && [ ! -s "$RECON1/new_subdomains.txt" ]; then pass "first run new_subdomains empty"; else fail "first run new_subdomains should exist and be empty"; fi

echo ""
echo "== Recon: second run detects new subdomain =="
MOCK_CRT_JSON="$WORK/fixtures/crt1.json" MOCK_SUBFINDER_FILE="$WORK/fixtures/subfinder2.txt" \
    BUG_BOUNTY_DATE=2026-01-03 bash "$SCRIPTS/run-recon.sh" example.com > "$WORK/recon2.log" 2>&1
RECON2="$OUT/recon/2026-01-03"
check_line_count "$RECON2/all_subdomains.txt" 5 "second run has 5 subdomains"
check_line_count "$RECON2/new_subdomains.txt" 1 "new_subdomains has 1 entry"
check_contains "$RECON2/new_subdomains.txt" "delta.example.com" "new subdomain delta detected"
check_contains "$RECON2/summary.md" "New subdomains: 1" "second summary reports new subdomain count"

echo ""
echo "== Analyzer =="
BUG_BOUNTY_DATE=2026-01-03 NUCLEI_RATE_LIMIT=10 bash "$SCRIPTS/run-analyzer.sh" example.com > "$WORK/analyzer.log" 2>&1
if [ $? -ne 0 ]; then fail "analyzer exited non-zero"; else pass "analyzer exited zero"; fi
SCAN1="$OUT/scan/2026-01-03"
check_line_count "$SCAN1/hosts.txt" 4 "analyzer normalizes 4 hosts"
if LC_ALL=C grep -q $'\x1b' "$SCAN1/hosts.txt"; then fail "analyzer hosts.txt contains ANSI"; else pass "analyzer hosts.txt has no ANSI"; fi
check_contains "$SCAN1/manual_checks.txt" "https://beta.example.com/admin -> HTTP 401" "401 endpoint recorded as manual hit"
check_contains "$SCAN1/manual_checks.txt" "https://alpha.example.com/admin -> HTTP 401" "alpha manual hit recorded"
check_not_contains "$SCAN1/manual_checks.txt" "/.env" "403 .env excluded from hits"
if grep -q "/.git/" "$SCAN1/manual_checks.txt"; then fail ".git catch-all should not be a hit"; else pass ".git catch-all filtered from hits"; fi
check_contains "$SCAN1/manual_checks_ignored.txt" "https://alpha.example.com/.git/ -> HTTP 200 (matches catch-all baseline)" "catch-all match recorded as ignored"
check_line_count "$SCAN1/redirects.txt" 4 "redirect responses separated (4)"
check_not_contains "$SCAN1/manual_checks.txt" "/graphql" "redirects not counted as hits"
check_line_count "$SCAN1/manual_checks.txt" 4 "manual hits count 4 (one per host)"
check_line_count "$SCAN1/missing_headers.txt" 2 "missing headers on 2 hosts"
check_contains "$SCAN1/missing_headers.txt" "https://beta.example.com missing: HSTS X-Frame-Options X-Content-Type-Options CSP Referrer-Policy Permissions-Policy" "all six missing headers reported for beta"
check_contains "$SCAN1/missing_headers.txt" "https://docs.example.com missing: HSTS" "final redirect response headers used for docs"
if grep -q "^https://alpha.example.com missing" "$SCAN1/missing_headers.txt"; then fail "alpha should have all headers"; else pass "alpha not listed as missing headers"; fi
check_contains "$SCAN1/summary.md" "Manual check hits: 4" "analyzer summary manual count"
check_contains "$SCAN1/summary.md" "Total findings: 4" "analyzer summary total findings"
check_contains "$SCAN1/summary.md" "Redirects observed (excluded from totals): 4" "analyzer summary redirect count"

echo ""
echo "== Analyzer: fallback parsing of legacy live_hosts.txt =="
mkdir -p "$OUT/recon/2026-01-04"
cp "$RECON1/live_hosts.txt" "$OUT/recon/2026-01-04/live_hosts.txt"
cp "$RECON2/all_subdomains.txt" "$OUT/recon/2026-01-04/all_subdomains.txt"
BUG_BOUNTY_DATE=2026-01-04 bash "$SCRIPTS/run-analyzer.sh" example.com > "$WORK/analyzer-fallback.log" 2>&1
FALLBACK_STATUS=$?
SCAN2="$OUT/scan/2026-01-04"
if [ "$FALLBACK_STATUS" -ne 0 ]; then fail "analyzer fallback exited non-zero"; else pass "analyzer fallback exited zero"; fi
check_line_count "$SCAN2/hosts.txt" 4 "fallback extracts 4 URLs from rich httpx output"
if LC_ALL=C grep -q $'\x1b' "$SCAN2/hosts.txt"; then fail "fallback hosts.txt contains ANSI"; else pass "fallback hosts.txt has no ANSI"; fi

echo ""
echo "== Analyzer: filters out-of-scope live URLs =="
SCOPE_AN_OUT="$WORK/analyzer-scope"
mkdir -p "$SCOPE_AN_OUT/recon/2026-01-08"
cat > "$SCOPE_AN_OUT/recon/2026-01-08/live_urls.txt" <<'TXT'
https://alpha.example.com
https://evil.test
TXT
env BUG_BOUNTY_DATE=2026-01-08 BUGBOUNTY_TARGET_DIR="$SCOPE_AN_OUT" \
    SCOPE_DOMAINS_FILE="$WORK/fixtures/scope-domains.txt" \
    bash "$SCRIPTS/run-analyzer.sh" example.com > "$WORK/analyzer-scope.log" 2>&1
if [ $? -ne 0 ]; then fail "analyzer scope-filter run exited non-zero"; else pass "analyzer scope-filter run exited zero"; fi
check_line_count "$SCOPE_AN_OUT/scan/2026-01-08/hosts.txt" 1 "analyzer keeps only in-scope live host"
check_contains "$SCOPE_AN_OUT/scan/2026-01-08/hosts.txt" "https://alpha.example.com" "analyzer keeps allowed host"
check_not_contains "$SCOPE_AN_OUT/scan/2026-01-08/hosts.txt" "evil.test" "analyzer drops out-of-scope host"

echo ""
echo "== Analyzer: does not follow out-of-scope redirects =="
REDIR_AN_OUT="$WORK/analyzer-redirect"
mkdir -p "$REDIR_AN_OUT/recon/2026-01-09"
cat > "$REDIR_AN_OUT/recon/2026-01-09/live_urls.txt" <<'TXT'
https://outredirect.example.com
TXT
: > "$WORK/analyzer-redirect-curl.log"
env BUG_BOUNTY_DATE=2026-01-09 BUGBOUNTY_TARGET_DIR="$REDIR_AN_OUT" \
    SCOPE_DOMAINS_FILE="$WORK/fixtures/scope-domains.txt" \
    MOCK_CURL_LOG="$WORK/analyzer-redirect-curl.log" \
    bash "$SCRIPTS/run-analyzer.sh" example.com > "$WORK/analyzer-redirect.log" 2>&1
if [ $? -ne 0 ]; then fail "analyzer out-of-scope redirect run exited non-zero"; else pass "analyzer out-of-scope redirect run exited zero"; fi
REDIR_SCAN="$REDIR_AN_OUT/scan/2026-01-09"
check_contains "$REDIR_SCAN/scope_blocked_redirects.txt" "https://outredirect.example.com -> https://evil.test/escape (out-of-scope redirect not followed)" "out-of-scope redirect recorded"
if grep -q "evil.test" "$WORK/analyzer-redirect-curl.log"; then fail "mock curl was asked for out-of-scope redirect target"; else pass "out-of-scope redirect target never requested"; fi
if [ -s "$REDIR_SCAN/missing_headers.txt" ]; then fail "out-of-scope redirect host should not produce missing-headers finding"; else pass "out-of-scope redirect host skipped for header finding"; fi
check_contains "$REDIR_SCAN/summary.md" "Out-of-scope redirects not followed: 1" "analyzer summary blocked redirect count"

echo ""
echo "== Monitor: legacy import + first run =="
LEGACY="$WORK/bugbounty/anthropic/monitor"
mkdir -p "$LEGACY" "$OUT/monitor"
cp "$ROOT/targets/anthropic/monitor/cve_keywords.txt" "$OUT/monitor/cve_keywords.txt"

cat > "$LEGACY/subdomain_state.json" <<'JSON'
[
  "alpha.example.com",
  "beta.example.com",
  "docs.example.com",
  "gamma.example.com",
  "anthropic.com\nconsole.anthropic.com"
]
JSON
printf '["CVE-2020-0001"]\n' > "$LEGACY/cve_state.json"

cat > "$WORK/fixtures/crt-monitor.json" <<'JSON'
[
  {"name_value": "*.new.example.com\nalpha.example.com"},
  {"name_value": "alpha.example.com"},
  {"name_value": "beta.example.com\ndocs.example.com\ngamma.example.com"},
  {"name_value": "anthropic.com\nconsole.anthropic.com"}
]
JSON

cat > "$WORK/fixtures/nvd.json" <<'JSON'
{
  "vulnerabilities": [
    {"cve": {"id": "CVE-2026-9999", "descriptions": [{"lang": "en", "value": "Anthropic test critical issue with a long description that gets truncated for the report output."}], "metrics": {"cvssMetricV31": [{"cvssData": {"baseScore": 9.8, "baseSeverity": "HIGH"}}]}}},
    {"cve": {"id": "CVE-2026-8888", "descriptions": [{"lang": "en", "value": "Claude test high issue"}], "metrics": {"cvssMetricV31": [{"cvssData": {"baseScore": 7.5, "baseSeverity": "HIGH"}}]}}},
    {"cve": {"id": "CVE-2020-0001", "descriptions": [{"lang": "en", "value": "Previously seen issue"}], "metrics": {"cvssMetricV31": [{"cvssData": {"baseScore": 8.1, "baseSeverity": "HIGH"}}]}}},
    {"cve": {"id": "CVE-2026-0000", "descriptions": [{"lang": "en", "value": "Low scoring issue"}], "metrics": {"cvssMetricV31": [{"cvssData": {"baseScore": 5.0, "baseSeverity": "MEDIUM"}}]}}}
  ]
}
JSON

cat > "$WORK/fixtures/dns.txt" <<'TXT'
alpha.example.com 1.2.3.4
beta.example.com 1.2.3.5
docs.example.com 1.2.3.6
gamma.example.com 1.2.3.7
TXT

MON_ENV=(
    MOCK_CRT_JSON="$WORK/fixtures/crt-monitor.json"
    MOCK_NVD_JSON="$WORK/fixtures/nvd.json"
    MOCK_DNS_FILE="$WORK/fixtures/dns.txt"
    NVD_REQUEST_DELAY=0
)
env "${MON_ENV[@]}" BUG_BOUNTY_DATE=2026-01-05-1000 \
    bash "$SCRIPTS/run-monitor.sh" example.com > "$WORK/monitor1.log" 2>&1
if [ $? -ne 0 ]; then fail "monitor first run exited non-zero"; else pass "monitor first run exited zero"; fi
check_contains "$WORK/monitor1.log" "Imported legacy subdomain baseline" "legacy subdomain baseline imported"
check_contains "$WORK/monitor1.log" "Imported legacy CVE baseline" "legacy CVE baseline imported"
check_line_count "$OUT/state/known_subdomains.txt" 7 "known subdomains includes imported + new (7)"
check_contains "$OUT/state/known_subdomains.txt" "console.anthropic.com" "legacy combined entry flattened"
check_contains "$OUT/state/known_subdomains.txt" "new.example.com" "new subdomain added to baseline"
check_line_count "$OUT/monitor/ct_new.txt" 1 "one new CT subdomain detected"
check_contains "$OUT/monitor/ct_new.txt" "new.example.com" "ct_new contains new.example.com"
check_line_count "$OUT/monitor/cve_latest.txt" 2 "two new high CVEs detected (deduped across keywords)"
check_contains "$OUT/monitor/cve_latest.txt" "CVE-2026-9999 | HIGH | CVSS:9.8" "first CVE formatted"
check_contains "$OUT/monitor/cve_latest.txt" "CVE-2026-8888 | HIGH | CVSS:7.5" "second CVE formatted"
check_not_contains "$OUT/monitor/cve_latest.txt" "CVE-2020-0001" "previously seen CVE not re-alerted"
check_not_contains "$OUT/monitor/cve_latest.txt" "CVE-2026-0000" "below-threshold CVE ignored"
check_contains "$OUT/state/seen_cves.json" "CVE-2026-9999" "new CVE persisted in seen state"
check_contains "$OUT/state/seen_cves.json" "CVE-2020-0001" "legacy seen CVE preserved"
if [ -f "$OUT/state/dns_state.json" ]; then pass "DNS baseline state created"; else fail "DNS baseline state missing"; fi
check_contains "$OUT/state/dns_state.json" "1.2.3.4" "DNS baseline has alpha IP"
if [ -s "$OUT/monitor/dns_changes.txt" ]; then fail "first DNS run should report no changes"; else pass "first DNS run has no changes"; fi
check_contains "$OUT/monitor/summary-2026-01-05-1000.md" "## Alerts This Run: 3" "first monitor summary alerts = 3"
check_line_count "$OUT/monitor/alert_history.txt" 3 "alert history has 3 entries"
check_contains "$OUT/monitor/alert_history.txt" "| CT | new.example.com" "CT alert logged"
check_contains "$OUT/monitor/alert_history.txt" "| CVE | CVE-2026-9999" "CVE alert logged"

echo ""
echo "== Monitor: idempotent second run =="
env "${MON_ENV[@]}" BUG_BOUNTY_DATE=2026-01-05-1100 \
    bash "$SCRIPTS/run-monitor.sh" example.com > "$WORK/monitor2.log" 2>&1
if [ $? -ne 0 ]; then fail "monitor second run exited non-zero"; else pass "monitor second run exited zero"; fi
check_contains "$OUT/monitor/summary-2026-01-05-1100.md" "## Alerts This Run: 0" "second monitor run alerts = 0"
check_line_count "$OUT/monitor/ct_new.txt" 0 "no repeated CT alerts"
check_line_count "$OUT/monitor/cve_latest.txt" 0 "no repeated CVE alerts"
check_line_count "$OUT/monitor/alert_history.txt" 3 "alert history unchanged after second run"

echo ""
echo "== Monitor: DNS change detection =="
cat > "$WORK/fixtures/dns-changed.txt" <<'TXT'
alpha.example.com 1.2.3.9
beta.example.com 1.2.3.5
docs.example.com 1.2.3.6
gamma.example.com 1.2.3.7
TXT
env "${MON_ENV[@]}" MOCK_DNS_FILE="$WORK/fixtures/dns-changed.txt" BUG_BOUNTY_DATE=2026-01-05-1200 \
    bash "$SCRIPTS/run-monitor.sh" example.com > "$WORK/monitor3.log" 2>&1
check_contains "$OUT/monitor/summary-2026-01-05-1200.md" "## Alerts This Run: 1" "DNS change produces 1 alert"
check_contains "$OUT/monitor/dns_changes.txt" "alpha.example.com: 1.2.3.4 -> 1.2.3.9" "DNS change diff recorded"
check_line_count "$OUT/monitor/alert_history.txt" 4 "DNS alert appended to alert history"
check_contains "$OUT/state/dns_state.json" "1.2.3.9" "DNS state updated with new IP"

echo ""
echo "== Monitor: crt.sh failure does not flood or wipe state =="
env "${MON_ENV[@]}" MOCK_CRT_FAIL=1 MOCK_DNS_FILE="$WORK/fixtures/dns-changed.txt" BUG_BOUNTY_DATE=2026-01-05-1300 \
    bash "$SCRIPTS/run-monitor.sh" example.com > "$WORK/monitor4.log" 2>&1
if [ $? -ne 0 ]; then fail "monitor crt failure run exited non-zero"; else pass "monitor crt failure run exited zero"; fi
check_contains "$OUT/monitor/summary-2026-01-05-1300.md" "## Alerts This Run: 0" "crt failure produces no false alerts"
check_contains "$OUT/monitor/summary-2026-01-05-1300.md" "skipped (crt.sh failed or returned no data)" "crt failure noted in summary"
check_line_count "$OUT/state/known_subdomains.txt" 7 "CT baseline preserved after crt.sh failure"

echo ""
echo "== Monitor: multi-root CT coverage + partial failure safety =="
MULTI_MON_OUT="$WORK/multi-monitor"
mkdir -p "$WORK/fixtures/crt-monitor-multi" "$WORK/fixtures/crt-monitor-multi2" "$WORK/fixtures/crt-monitor-multi3"
cat > "$WORK/fixtures/nvd-empty.json" <<'JSON'
{"vulnerabilities": []}
JSON
cat > "$WORK/fixtures/crt-monitor-multi/example.com.json" <<'JSON'
[
  {"name_value": "alpha.example.com\nconsole.example.com"},
  {"name_value": "*.wild.example.com"}
]
JSON
cat > "$WORK/fixtures/crt-monitor-multi/example.org.json" <<'JSON'
[
  {"name_value": "www.example.org\napi.example.org"}
]
JSON
cat > "$WORK/fixtures/crt-monitor-multi2/example.com.json" <<'JSON'
[
  {"name_value": "alpha.example.com\nconsole.example.com\nnew.example.com"},
  {"name_value": "wild.example.com"}
]
JSON
cat > "$WORK/fixtures/crt-monitor-multi2/example.org.json" <<'JSON'
[
  {"name_value": "www.example.org\napi.example.org\nnew.example.org"}
]
JSON
cat > "$WORK/fixtures/crt-monitor-multi3/example.com.json" <<'JSON'
[
  {"name_value": "alpha.example.com\nconsole.example.com\nnew.example.com\nmissed.example.com"},
  {"name_value": "wild.example.com"}
]
JSON
cat > "$WORK/fixtures/crt-monitor-multi3/example.org.json" <<'JSON'
[
  {"name_value": "www.example.org\napi.example.org\nnew.example.org\nextra.example.org"}
]
JSON
env SCOPE_DOMAINS_FILE="$WORK/fixtures/scope-multi.txt" BUGBOUNTY_TARGET_DIR="$MULTI_MON_OUT" \
    MOCK_CRT_JSON_DIR="$WORK/fixtures/crt-monitor-multi" MOCK_NVD_JSON="$WORK/fixtures/nvd-empty.json" \
    NVD_REQUEST_DELAY=0 BUG_BOUNTY_DATE=2026-01-06-1000 \
    bash "$SCRIPTS/run-monitor.sh" > "$WORK/monitor-multi1.log" 2>&1
if [ $? -ne 0 ]; then fail "multi-root monitor first run exited non-zero"; else pass "multi-root monitor first run exited zero"; fi
check_line_count "$MULTI_MON_OUT/state/known_subdomains.txt" 5 "multi-root CT baseline merges both roots"
check_contains "$MULTI_MON_OUT/state/known_subdomains.txt" "alpha.example.com" "CT baseline has root 1 assets"
check_contains "$MULTI_MON_OUT/state/known_subdomains.txt" "www.example.org" "CT baseline has root 2 assets"
check_contains "$MULTI_MON_OUT/monitor/summary-2026-01-06-1000.md" "## Alerts This Run: 0" "first multi-root monitor has no alerts"
env SCOPE_DOMAINS_FILE="$WORK/fixtures/scope-multi.txt" BUGBOUNTY_TARGET_DIR="$MULTI_MON_OUT" \
    MOCK_CRT_JSON_DIR="$WORK/fixtures/crt-monitor-multi2" MOCK_NVD_JSON="$WORK/fixtures/nvd-empty.json" \
    NVD_REQUEST_DELAY=0 BUG_BOUNTY_DATE=2026-01-06-1100 \
    bash "$SCRIPTS/run-monitor.sh" > "$WORK/monitor-multi2.log" 2>&1
if [ $? -ne 0 ]; then fail "multi-root monitor second run exited non-zero"; else pass "multi-root monitor second run exited zero"; fi
check_line_count "$MULTI_MON_OUT/monitor/ct_new.txt" 2 "multi-root CT detects new names on both roots"
check_contains "$MULTI_MON_OUT/monitor/ct_new.txt" "new.example.com" "root 1 new CT subdomain alerted"
check_contains "$MULTI_MON_OUT/monitor/ct_new.txt" "new.example.org" "root 2 new CT subdomain alerted"
check_contains "$MULTI_MON_OUT/monitor/summary-2026-01-06-1100.md" "## Alerts This Run: 2" "second multi-root monitor alerts 2"
check_line_count "$MULTI_MON_OUT/state/known_subdomains.txt" 7 "multi-root baseline union-updated"
env SCOPE_DOMAINS_FILE="$WORK/fixtures/scope-multi.txt" BUGBOUNTY_TARGET_DIR="$MULTI_MON_OUT" \
    MOCK_CRT_JSON_DIR="$WORK/fixtures/crt-monitor-multi3" MOCK_CRT_FAIL_ROOT=example.com \
    MOCK_NVD_JSON="$WORK/fixtures/nvd-empty.json" NVD_REQUEST_DELAY=0 BUG_BOUNTY_DATE=2026-01-06-1200 \
    bash "$SCRIPTS/run-monitor.sh" > "$WORK/monitor-multi3.log" 2>&1
if [ $? -ne 0 ]; then fail "multi-root partial CT failure exited non-zero"; else pass "multi-root partial CT failure exited zero"; fi
check_line_count "$MULTI_MON_OUT/monitor/ct_new.txt" 1 "partial failure still alerts for healthy root"
check_contains "$MULTI_MON_OUT/monitor/ct_new.txt" "extra.example.org" "healthy root alert recorded"
check_not_contains "$MULTI_MON_OUT/monitor/ct_new.txt" "missed.example.com" "failed root not falsely alerted"
check_line_count "$MULTI_MON_OUT/state/known_subdomains.txt" 8 "failed root baseline preserved and healthy root added"
check_not_contains "$MULTI_MON_OUT/state/known_subdomains.txt" "missed.example.com" "data from failed root not committed"
check_contains "$MULTI_MON_OUT/monitor/summary-2026-01-06-1200.md" "partial (crt.sh failed for: example.com)" "partial CT failure noted in summary"

echo ""
echo "== Reporter: structured vulns JSON =="
mkdir -p "$OUT/vulns"
cat > "$OUT/vulns/vulns-2026-01-03.json" <<'JSON'
{
  "target": "example.com",
  "scan_date": "2026-01-03",
  "findings": [
    {
      "id": "001",
      "title": "Exposed admin panel",
      "severity": "High",
      "cvss": 7.5,
      "cvss_vector": "CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:N/A:N",
      "cwe": "CWE-284",
      "url": "https://beta.example.com/admin",
      "description": "Admin panel is reachable without authentication.",
      "evidence": {"curl_command": "curl -i https://beta.example.com/admin", "response": "HTTP/1.1 401 Unauthorized"},
      "recommendation": "Require authentication at the edge.",
      "steps_to_reproduce": ["Request https://beta.example.com/admin", "Observe the response"],
      "impact": "Unauthenticated access to administrative functionality.",
      "verified": false
    },
    {
      "id": "002",
      "title": "Missing security headers",
      "severity": "Low",
      "url": "https://beta.example.com",
      "evidence": "missing HSTS",
      "recommendation": "Add HSTS.",
      "verified": true
    }
  ]
}
JSON
env BUG_BOUNTY_DATE=2026-01-03 REPORTER_PROGRAM="Example Program" REPORTER_PLATFORM=HackerOne REPORTER_NAME=tester \
    bash "$SCRIPTS/run-reporter.sh" example.com > "$WORK/reporter1.log" 2>&1
if [ $? -ne 0 ]; then fail "reporter JSON run exited non-zero"; else pass "reporter JSON run exited zero"; fi
REPORT1="$OUT/reports/bug-bounty-report-2026-01-03.md"
check_contains "$REPORT1" "# Bug Bounty Report — example.com" "report title uses target"
check_contains "$REPORT1" "**Program:** Example Program" "report program dynamic"
check_contains "$REPORT1" "**Prepared by:** tester" "report reporter dynamic"
check_contains "$REPORT1" "Internal triage draft — not submission-ready." "internal draft notice present"
check_contains "$REPORT1" "- **High:** 1" "summary high count"
check_contains "$REPORT1" "- **Low:** 1" "summary low count"
check_contains "$REPORT1" "## Finding 1: Exposed admin panel" "high finding first"
check_contains "$REPORT1" "**CVSS:** 7.5 (CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:N/A:N)" "CVSS rendered"
check_contains "$REPORT1" "**CWE:** CWE-284" "CWE rendered"
check_contains "$REPORT1" "**Marked verified:** no" "unverified marker"
check_contains "$REPORT1" "**Lifecycle status:** lead" "unverified finding defaults to lead"
check_contains "$REPORT1" "**Marked verified:** yes" "verified marker"
check_contains "$REPORT1" "**Lifecycle status:** validated" "verified finding without status defaults to validated"
check_contains "$REPORT1" "1. Request https://beta.example.com/admin" "repro steps rendered"
check_contains "$REPORT1" "curl_command: curl -i https://beta.example.com/admin" "dict evidence rendered"
check_contains "$REPORT1" "## Finding 2: Missing security headers" "low finding second"
check_not_contains "$REPORT1" "Basil22" "no hardcoded handle"
check_not_contains "$REPORT1" "DATE_PLACEHOLDER" "no date placeholder"

echo ""
echo "== Reporter: raw scan fallback =="
FALLBACK="$WORK/fallback"
FSCAN="$FALLBACK/scan/2026-01-04"
mkdir -p "$FSCAN"
printf '[CVE-2026-1234] [high] https://beta.example.com/vuln\n' > "$FSCAN/nuclei_cves.txt"
: > "$FSCAN/nuclei_exposures.txt"
printf 'https://beta.example.com/admin -> HTTP 401 (text/html, 50)\n' > "$FSCAN/manual_checks.txt"
printf 'https://beta.example.com/graphql -> HTTP 302 (text/html, 0)\n' > "$FSCAN/redirects.txt"
printf 'beta.example.com missing: HSTS X-Frame-Options\n' > "$FSCAN/missing_headers.txt"
env BUGBOUNTY_TARGET_DIR="$FALLBACK" BUG_BOUNTY_DATE=2026-01-04 \
    bash "$SCRIPTS/run-reporter.sh" example.com > "$WORK/reporter2.log" 2>&1
if [ $? -ne 0 ]; then fail "reporter fallback exited non-zero"; else pass "reporter fallback exited zero"; fi
REPORT2="$FALLBACK/reports/bug-bounty-report-2026-01-04.md"
check_contains "$FALLBACK/reports/findings-2026-01-04.txt" "=== cves ===" "raw findings aggregated"
check_contains "$REPORT2" "Internal triage draft — not submission-ready." "fallback draft notice present"
check_contains "$REPORT2" "**Date:** 2026-01-04" "fallback date filled"
check_contains "$REPORT2" "**Severity:** High" "nuclei severity parsed as High"
check_contains "$REPORT2" "Nuclei observation (cves): CVE-2026-1234" "nuclei observation section"
check_contains "$REPORT2" "Manual check hit:" "manual check section present"
check_contains "$REPORT2" "**Severity:** Info" "manual check marked Info (not Medium)"
check_not_contains "$REPORT2" "**Severity:** Medium" "no misclassified Medium finding"
check_contains "$REPORT2" "Missing security headers on 1 host(s)" "missing headers finding aggregated"
check_contains "$REPORT2" "redirect response(s) were observed and excluded" "redirect note in summary"
check_not_contains "$REPORT2" "https://beta.example.com/graphql" "redirect not reported as finding"
check_not_contains "$REPORT2" "Basil22" "fallback has no hardcoded handle"

echo ""
echo "== Reporter: no data errors clearly =="
if BUGBOUNTY_TARGET_DIR="$WORK/nodata" bash "$SCRIPTS/run-reporter.sh" example.com > "$WORK/reporter3.log" 2>&1; then
    fail "reporter should fail without scan data"
else
    check_contains "$WORK/reporter3.log" "ERROR: No scan data found" "reporter missing-data error message"
fi

echo ""
echo "== Shopify target: static config and scope syntax =="
SHOP="$ROOT/targets/shopify"
for script in "$SHOP"/run-*.sh "$SHOP/scope-guard.sh"; do
    name="shopify-$(basename "$script")"
    if bash -n "$script"; then pass "bash -n $name"; else fail "bash -n $name"; fi
    if LC_ALL=C grep -q $'\r' "$script"; then fail "$name has CRLF line endings"; else pass "$name has LF line endings"; fi
done
for f in scope-domains.txt scope.md recon-config.md INDEX.md monitor/cve_keywords.txt; do
    if [ -f "$SHOP/$f" ]; then pass "shopify $f present"; else fail "shopify $f missing"; fi
done
check_contains "$SHOP/scope-domains.txt" "*.shopify.com" "shopify allowlist includes *.shopify.com"
check_contains "$SHOP/scope-domains.txt" "!cdn.shopify.com" "shopify allowlist denies cdn.shopify.com"
check_contains "$SHOP/scope-domains.txt" "!livechat.shopify.com" "shopify allowlist denies livechat.shopify.com"
check_not_contains "$SHOP/scope-domains.txt" $'^myshopify.com$' "shopify allowlist does not broadly allow myshopify.com"
if grep -q "shopify" "$ROOT/targets/targets.txt"; then pass "targets.txt lists shopify"; else fail "targets.txt missing shopify"; fi

SCOPE_SYNTAX_SCOPE="$WORK/fixtures/scope-syntax.txt"
cat > "$SCOPE_SYNTAX_SCOPE" <<'TXT'
*.example.com
=exact.test
!bad.example.com
TXT
syntax_ok=1
for d in www.example.com a.b.example.com exact.test; do
    bash -c 'source "$1"; scope_load_allowlist "$2" >/dev/null 2>&1 || exit 9; scope_domain_in_scope "$3"' _ "$SCRIPTS/scope-guard.sh" "$SCOPE_SYNTAX_SCOPE" "$d" || { fail "scope syntax wrongly rejects $d"; syntax_ok=0; }
done
[ "$syntax_ok" -eq 1 ] && pass "scope guard wildcard/exact allows expected hosts"
for d in example.com bad.example.com sub.exact.test notexample.com; do
    if bash -c 'source "$1"; scope_load_allowlist "$2" >/dev/null 2>&1 || exit 9; scope_domain_in_scope "$3"' _ "$SCRIPTS/scope-guard.sh" "$SCOPE_SYNTAX_SCOPE" "$d"; then
        fail "scope syntax wrongly allows $d"
    else
        pass "scope syntax denies $d"
    fi
done
if bash -c 'source "$1"; scope_load_allowlist "$2" >/dev/null 2>&1 || exit 9; scope_resolve_roots "example.com" >/dev/null 2>&1' _ "$SCRIPTS/scope-guard.sh" "$SCOPE_SYNTAX_SCOPE"; then
    pass "scope resolve accepts configured wildcard base root"
else
    fail "scope resolve rejects configured wildcard base root"
fi
if bash -c 'source "$1"; scope_load_allowlist "$2" >/dev/null 2>&1 || exit 9; scope_resolve_roots "bad.example.com" >/dev/null 2>&1' _ "$SCRIPTS/scope-guard.sh" "$SCOPE_SYNTAX_SCOPE"; then
    fail "scope resolve accepts denied host"
else
    pass "scope resolve rejects denied host"
fi

# Shopify allowlist checks using the actual repo allowlist
shop_ok=1
for d in www.shopify.com admin.shopify.com accounts.shopify.com shop.app help.shop.app shopify.plus arrive-server.shopifycloud.com a.pci.shopifyinc.com basil022-research.myshopify.com; do
    bash -c 'source "$1"; scope_load_allowlist "$2" >/dev/null 2>&1 || exit 9; scope_domain_in_scope "$3"' _ "$SHOP/scope-guard.sh" "$SHOP/scope-domains.txt" "$d" || { fail "shopify scope wrongly rejects $d"; shop_ok=0; }
done
[ "$shop_ok" -eq 1 ] && pass "shopify allowlist allows expected in-scope hosts"
for d in shopify.com cdn.shopify.com livechat.shopify.com community.shopify.com x.email.shopify.com supplier-portal.shopifycloud.com invoices.shopify.io evil.myshopify.com www.basil022-research.myshopify.com notshopify.com; do
    if bash -c 'source "$1"; scope_load_allowlist "$2" >/dev/null 2>&1 || exit 9; scope_domain_in_scope "$3"' _ "$SHOP/scope-guard.sh" "$SHOP/scope-domains.txt" "$d"; then
        fail "shopify scope wrongly allows $d"
    else
        pass "shopify scope denies $d"
    fi
done

echo ""
echo "========================================"
echo "Tests passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ]
