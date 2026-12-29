#!/usr/bin/env bash
# Shopify Bug Bounty — Vulnerability Analyzer Run Script
# Usage: bash run-analyzer.sh [root_domain ...]
# Example: bash run-analyzer.sh                    # all roots from scope-domains.txt
#          bash run-analyzer.sh shop.app shop.com
#
# Active scanning (nuclei + manual curl probes): request user approval before running.
#
# Environment overrides:
#   BUGBOUNTY_TARGET_DIR  Output target directory (default: directory containing this script)
#   BUGBOUNTY_TOOLS_DIR   Tools directory containing path.sh (default: ~/bugbounty/tools)
#   BUG_BOUNTY_DATE       Run date, YYYY-MM-DD (default: today)
#   SCOPE_DOMAINS_FILE    Scope allowlist file (default: $OUTPUT_DIR/scope-domains.txt)
#   NUCLEI_RATE_LIMIT     Nuclei requests per second (default: 50)
#   NUCLEI_SEVERITY       Optional severity filter for all nuclei scans (cves
#                         defaults to critical,high,medium; other classes
#                         default to unfiltered when unset)
#   SKIP_NUCLEI           Set 1 to skip nuclei scans (e.g. header-only recheck)
#   SKIP_MANUAL_CHECKS    Set 1 to skip the manual path probes
#   MANUAL_CHECK_DELAY    Seconds to sleep after each manual curl probe (default: 0)
#
# Inputs (from $OUTPUT_DIR/recon/<date or latest>/):
#   live_urls.txt (preferred) or live_hosts.txt (ANSI/status output is parsed)
# Outputs (under $OUTPUT_DIR/scan/<date>/):
#   hosts.txt, nuclei_*.txt, manual_checks.txt, redirects.txt,
#   manual_checks_ignored.txt, missing_headers.txt,
#   header_check_status.txt, scope_blocked_redirects.txt, summary.md

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="${BUGBOUNTY_TARGET_DIR:-$SCRIPT_DIR}"
DATE="${BUG_BOUNTY_DATE:-$(date +%Y-%m-%d)}"
SCAN_DIR="$OUTPUT_DIR/scan/$DATE"
TOOLS_DIR="${BUGBOUNTY_TOOLS_DIR:-$HOME/bugbounty/tools}"

if [ -f "$TOOLS_DIR/path.sh" ]; then
    # shellcheck disable=SC1091
    source "$TOOLS_DIR/path.sh" >/dev/null 2>&1 || true
fi
export PATH="$PATH:$HOME/go/bin:$TOOLS_DIR"

if [ ! -f "$SCRIPT_DIR/scope-guard.sh" ]; then
    echo "ERROR: shared scope helper not found: $SCRIPT_DIR/scope-guard.sh" >&2
    exit 1
fi
# shellcheck disable=SC1091
source "$SCRIPT_DIR/scope-guard.sh"

export LC_ALL=C

have() { command -v "$1" >/dev/null 2>&1; }
need() {
    if ! have "$1"; then
        echo "ERROR: required tool '$1' not found. See tools/INSTALL.md and source tools/path.sh." >&2
        exit 1
    fi
}
count_lines() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }
strip_ansi() { sed -E 's/\x1B\[[0-9;]*[A-Za-z]//g'; }
extract_urls() {
    strip_ansi | tr -d '\r' | awk '{print $1}' \
        | grep -E '^https?://[^[:space:]]+$' | awk '!seen[$0]++' || true
}

usage() {
    sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'
}

ROOT_ARGS=()
while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --) shift; while [ $# -gt 0 ]; do ROOT_ARGS+=("$1"); shift; done; break ;;
        -*) echo "ERROR: unknown option: $1" >&2; exit 2 ;;
        *) ROOT_ARGS+=("$1") ;;
    esac
    shift
done

SCOPE_FILE="${SCOPE_DOMAINS_FILE:-$OUTPUT_DIR/scope-domains.txt}"
scope_load_allowlist "$SCOPE_FILE" || exit 1
scope_resolve_roots "${ROOT_ARGS[@]}" || exit $?
ROOTS=("${RESOLVED_ROOTS[@]}")
TARGET="${ROOTS[0]}"
for r in "${ROOTS[@]:1}"; do
    TARGET="$TARGET, $r"
done

need curl
need python3
if ! have nuclei; then
    echo "WARN: nuclei not found; CVE/exposure scans will be skipped" >&2
fi

mkdir -p "$SCAN_DIR"

# Find recon data for this date, or fall back to the most recent run
RECON_DIR="$OUTPUT_DIR/recon/$DATE"
if [ ! -s "$RECON_DIR/live_urls.txt" ] && [ ! -s "$RECON_DIR/live_hosts.txt" ]; then
    LATEST_RECON=$(find "$OUTPUT_DIR/recon" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n 1 || true)
    if [ -n "$LATEST_RECON" ]; then
        RECON_DIR="$LATEST_RECON"
        echo "Using latest recon: $RECON_DIR"
    else
        echo "ERROR: No recon data found under $OUTPUT_DIR/recon. Run run-recon.sh first." >&2
        exit 1
    fi
fi

# Normalize the live host list to plain in-scope URLs
HOSTS_FILE="$SCAN_DIR/hosts.txt"
RAW_HOSTS=$(mktemp)
if [ -s "$RECON_DIR/live_urls.txt" ]; then
    tr -d '\r' < "$RECON_DIR/live_urls.txt" | awk 'NF {print $1}' \
        | grep -E '^https?://[^[:space:]]+$' | awk '!seen[$0]++' > "$RAW_HOSTS" || true
else
    extract_urls < "$RECON_DIR/live_hosts.txt" > "$RAW_HOSTS" || true
fi
scope_filter_urls_in_scope "$RAW_HOSTS" "$HOSTS_FILE"
rm -f "$RAW_HOSTS"
if [ -s "$HOSTS_FILE" ]; then
    awk '!seen[$0]++' "$HOSTS_FILE" > "$HOSTS_FILE.tmp" && mv "$HOSTS_FILE.tmp" "$HOSTS_FILE"
fi
if [ ! -s "$HOSTS_FILE" ]; then
    echo "ERROR: No usable in-scope live hosts found in $RECON_DIR." >&2
    exit 1
fi
HOST_COUNT=$(count_lines "$HOSTS_FILE")

echo "=== VULN ANALYZER — $TARGET ==="
echo "Date: $DATE"
echo "Recon: $RECON_DIR"
echo "Scope: $SCOPE_FILE"
echo "Targets: $HOST_COUNT in-scope live hosts"
echo ""

: > "$SCAN_DIR/nuclei_cves.txt"
: > "$SCAN_DIR/nuclei_exposures.txt"
: > "$SCAN_DIR/nuclei_misconfig.txt"
: > "$SCAN_DIR/nuclei_takeovers.txt"
NUCLEI_RATE="${NUCLEI_RATE_LIMIT:-50}"
MANUAL_DELAY="${MANUAL_CHECK_DELAY:-0}"
NUCLEI_SEVERITY="${NUCLEI_SEVERITY:-}"
NUCLEI_SEV_ARGS=()
if [ -n "$NUCLEI_SEVERITY" ]; then
    NUCLEI_SEV_ARGS=(-severity "$NUCLEI_SEVERITY")
fi

if [ "${SKIP_NUCLEI:-0}" = "1" ]; then
    echo "[1-4/5] Skipping nuclei scans (SKIP_NUCLEI=1)"
elif have nuclei; then
    echo "[1/5] Running nuclei CVE scans..."
    if ! nuclei -l "$HOSTS_FILE" -t http/cves/ -severity "${NUCLEI_SEVERITY:-critical,high,medium}" -dr -rl "$NUCLEI_RATE" \
        -silent -o "$SCAN_DIR/nuclei_cves.txt" 2>"$SCAN_DIR/nuclei_cves.err"; then
        echo "  WARN: nuclei CVE scan exited non-zero; see nuclei_cves.err" >&2
    fi

    echo "[2/5] Running nuclei exposure scans..."
    if ! nuclei -l "$HOSTS_FILE" -t http/exposures/ "${NUCLEI_SEV_ARGS[@]}" -dr -rl "$NUCLEI_RATE" \
        -silent -o "$SCAN_DIR/nuclei_exposures.txt" 2>"$SCAN_DIR/nuclei_exposures.err"; then
        echo "  WARN: nuclei exposure scan exited non-zero; see nuclei_exposures.err" >&2
    fi

    echo "[3/5] Running nuclei misconfiguration scans..."
    if ! nuclei -l "$HOSTS_FILE" -t http/misconfiguration/ "${NUCLEI_SEV_ARGS[@]}" -dr -rl "$NUCLEI_RATE" \
        -silent -o "$SCAN_DIR/nuclei_misconfig.txt" 2>"$SCAN_DIR/nuclei_misconfig.err"; then
        echo "  WARN: nuclei misconfiguration scan exited non-zero; see nuclei_misconfig.err" >&2
    fi

    echo "[4/5] Running nuclei subdomain takeover checks..."
    SUBS_FILE="$RECON_DIR/all_subdomains.txt"
    [ -s "$SUBS_FILE" ] || SUBS_FILE="$RECON_DIR/live_hostnames.txt"
    SCOPED_SUBS_FILE=$(mktemp)
    scope_filter_file_in_scope "$SUBS_FILE" "$SCOPED_SUBS_FILE"
    sort -u "$SCOPED_SUBS_FILE" -o "$SCOPED_SUBS_FILE" 2>/dev/null || true
    if [ -s "$SCOPED_SUBS_FILE" ]; then
        if ! nuclei -l "$SCOPED_SUBS_FILE" -t http/takeovers/ "${NUCLEI_SEV_ARGS[@]}" -dr -rl "$NUCLEI_RATE" \
            -silent -o "$SCAN_DIR/nuclei_takeovers.txt" 2>"$SCAN_DIR/nuclei_takeovers.err"; then
            echo "  WARN: nuclei takeover scan exited non-zero; see nuclei_takeovers.err" >&2
        fi
    else
        echo "  WARN: no in-scope subdomain list available; skipping takeover checks" >&2
    fi
    rm -f "$SCOPED_SUBS_FILE"
else
    echo "[1-4/5] Skipping nuclei scans (nuclei not installed)"
fi

CVE_COUNT=$(count_lines "$SCAN_DIR/nuclei_cves.txt")
EXP_COUNT=$(count_lines "$SCAN_DIR/nuclei_exposures.txt")
MIS_COUNT=$(count_lines "$SCAN_DIR/nuclei_misconfig.txt")
TO_COUNT=$(count_lines "$SCAN_DIR/nuclei_takeovers.txt")
echo "  CVE findings: $CVE_COUNT"
echo "  Exposure findings: $EXP_COUNT"
echo "  Misconfiguration findings: $MIS_COUNT"
echo "  Takeover findings: $TO_COUNT"
echo ""

# Manual checks: compare each path response against a random catch-all baseline
echo "[5/5] Running manual checks..."
: > "$SCAN_DIR/manual_checks.txt"
: > "$SCAN_DIR/redirects.txt"
: > "$SCAN_DIR/manual_checks_ignored.txt"
: > "$SCAN_DIR/missing_headers.txt"

COMMON_PATHS="/.env /.git/ /.svn/ /.DS_Store /.htaccess /.htpasswd /wp-config.php.bak /config.xml /debug /phpinfo.php /server-status /server-info /actuator /actuator/env /api/swagger /api/docs /graphql /console /admin /administrator"
BASELINE_TOKEN=".bb-baseline-$$-${RANDOM:-0}"

if [ "${SKIP_MANUAL_CHECKS:-0}" = "1" ]; then
    echo "[5/5] Skipping manual checks (SKIP_MANUAL_CHECKS=1)"
else
while IFS= read -r host; do
    [ -z "$host" ] && continue
    base="${host%/}"
    baseline_resp=$(curl -sS -o /dev/null -w '%{http_code} %{content_type} %{size_download}' \
        --max-time 5 "${base}/${BASELINE_TOKEN}" 2>/dev/null || true)
    baseline_code="${baseline_resp%% *}"

    for path in $COMMON_PATHS; do
        resp=$(curl -sS -o /dev/null -w '%{http_code} %{content_type} %{size_download}' \
            --max-time 5 "${base}${path}" 2>/dev/null || true)
        [ -n "$MANUAL_DELAY" ] && [ "$MANUAL_DELAY" != "0" ] && sleep "$MANUAL_DELAY"
        [ -z "$resp" ] && continue
        code="${resp%% *}"
        rest="${resp#* }"
        case "$code" in
            000|403|404|429)
                continue
                ;;
            3??)
                printf '%s -> HTTP %s (%s)\n' "${base}${path}" "$code" "$rest" >> "$SCAN_DIR/redirects.txt"
                ;;
            2??)
                if [ "$code" = "$baseline_code" ] && [ "$resp" = "$baseline_resp" ]; then
                    printf '%s -> HTTP %s (matches catch-all baseline)\n' "${base}${path}" "$code" \
                        >> "$SCAN_DIR/manual_checks_ignored.txt"
                else
                    printf '%s -> HTTP %s (%s)\n' "${base}${path}" "$code" "$rest" >> "$SCAN_DIR/manual_checks.txt"
                fi
                ;;
            *)
                printf '%s -> HTTP %s (%s)\n' "${base}${path}" "$code" "$rest" >> "$SCAN_DIR/manual_checks.txt"
                ;;
        esac
    done
done < "$HOSTS_FILE"
fi

MANUAL_COUNT=$(count_lines "$SCAN_DIR/manual_checks.txt")
REDIRECT_COUNT=$(count_lines "$SCAN_DIR/redirects.txt")
echo "  Manual check hits: $MANUAL_COUNT (redirects excluded: $REDIRECT_COUNT)"
echo ""

# Security header check against final in-scope response headers.
# Redirects are followed manually so an out-of-scope target (e.g.
# developers.shopify.com -> shopify.dev) is never requested.
echo "=== Security Header Check ==="
: > "$SCAN_DIR/scope_blocked_redirects.txt"
: > "$SCAN_DIR/header_check_status.txt"
while IFS= read -r host; do
    [ -z "$host" ] && continue
    current_url="$host"
    raw_headers=""
    final_block=""
    hop=0
    while :; do
        curl_err_file=$(mktemp)
        raw_headers=$(curl -sS -D - -o /dev/null --max-time 15 "$current_url" 2>"$curl_err_file")
        curl_rc=$?
        curl_err=$(tr '\r\n' ' ' < "$curl_err_file" | cut -c1-200)
        rm -f "$curl_err_file"
        if [ -z "$raw_headers" ]; then
            printf '%s -> no headers (curl exit %s%s)\n' "$current_url" "$curl_rc" \
                "${curl_err:+: $curl_err}" >> "$SCAN_DIR/header_check_status.txt"
            break
        fi
        final_block=$(printf '%s\n' "$raw_headers" | tr -d '\r' | awk '
            /^HTTP\// { block = $0 "\n"; next }
            { block = block $0 "\n" }
            END { printf "%s", block }
        ')
        status_code=$(printf '%s\n' "$final_block" | head -n 1 | awk '{print $2}')
        location=$(printf '%s\n' "$final_block" | sed -n 's/^[Ll][Oo][Cc][Aa][Tt][Ii][Oo][Nn]:[[:space:]]*//p' | head -n 1)
        case "$status_code" in
            301|302|303|307|308)
                if [ -n "$location" ]; then
                    next_url=$(python3 -c 'import sys; from urllib.parse import urljoin; print(urljoin(sys.argv[1], sys.argv[2]))' "$current_url" "$location")
                    next_host=$(scope_url_host "$next_url")
                    if ! scope_domain_in_scope "$next_host"; then
                        printf '%s -> %s (out-of-scope redirect not followed)\n' \
                            "$current_url" "$next_url" >> "$SCAN_DIR/scope_blocked_redirects.txt"
                        raw_headers=""
                        break
                    fi
                    if [ "$hop" -ge 5 ]; then
                        printf '%s -> %s (redirect limit reached; not followed)\n' \
                            "$current_url" "$next_url" >> "$SCAN_DIR/scope_blocked_redirects.txt"
                        raw_headers=""
                        break
                    fi
                    current_url="$next_url"
                    hop=$((hop + 1))
                    continue
                fi
                ;;
        esac
        break
    done
    if [ -z "$raw_headers" ]; then
        echo "  WARN: no final in-scope HTTP response headers from $host" >&2
        continue
    fi
    headers="$final_block"
    if [ -z "$headers" ]; then
        echo "  WARN: no HTTP response headers from $host" >&2
        continue
    fi
    printf '%s -> HTTP %s (final %s)\n' "$host" "$status_code" "$current_url" \
        >> "$SCAN_DIR/header_check_status.txt"
    missing=""
    printf '%s' "$headers" | grep -qiE '^strict-transport-security:' || missing="$missing HSTS"
    printf '%s' "$headers" | grep -qiE '^x-frame-options:' || missing="$missing X-Frame-Options"
    printf '%s' "$headers" | grep -qiE '^x-content-type-options:' || missing="$missing X-Content-Type-Options"
    printf '%s' "$headers" | grep -qiE '^content-security-policy:' || missing="$missing CSP"
    printf '%s' "$headers" | grep -qiE '^referrer-policy:' || missing="$missing Referrer-Policy"
    printf '%s' "$headers" | grep -qiE '^permissions-policy:' || missing="$missing Permissions-Policy"
    if [ -n "$missing" ]; then
        echo "$host missing:$missing" >> "$SCAN_DIR/missing_headers.txt"
    fi
done < "$HOSTS_FILE"
HEADER_ISSUES=$(count_lines "$SCAN_DIR/missing_headers.txt")
BLOCKED_REDIRECTS=$(count_lines "$SCAN_DIR/scope_blocked_redirects.txt")
echo "  Missing security headers: $HEADER_ISSUES hosts affected"
echo "  Out-of-scope redirects not followed: $BLOCKED_REDIRECTS"
echo ""

TOTAL=$((CVE_COUNT + EXP_COUNT + MIS_COUNT + TO_COUNT + MANUAL_COUNT))

cat > "$SCAN_DIR/summary.md" << EOF
# Vuln Scan Summary — $TARGET
Date: $DATE
Recon: $RECON_DIR
Hosts scanned: $HOST_COUNT

## Stats
- CVE findings: $CVE_COUNT
- Exposure findings: $EXP_COUNT
- Misconfiguration findings: $MIS_COUNT
- Takeover findings: $TO_COUNT
- Manual check hits: $MANUAL_COUNT
- Missing security headers: $HEADER_ISSUES hosts
- Redirects observed (excluded from totals): $REDIRECT_COUNT
- Out-of-scope redirects not followed: $BLOCKED_REDIRECTS
- **Total findings: $TOTAL**

## Critical/High Findings
$(grep -iE "critical|high" "$SCAN_DIR/nuclei_cves.txt" "$SCAN_DIR/nuclei_exposures.txt" "$SCAN_DIR/nuclei_misconfig.txt" 2>/dev/null | head -n 20 || true)

## Manual Check Hits
$(head -n 20 "$SCAN_DIR/manual_checks.txt" 2>/dev/null || true)

## Missing Security Headers
$(head -n 15 "$SCAN_DIR/missing_headers.txt" 2>/dev/null || true)

## Redirects Observed (informational)
$(head -n 10 "$SCAN_DIR/redirects.txt" 2>/dev/null || true)
EOF

echo "=== SCAN COMPLETE ==="
echo "Total findings: $TOTAL"
echo "Summary: $SCAN_DIR/summary.md"
echo "All files in: $SCAN_DIR"

if [ "$TOTAL" -gt 0 ]; then
    echo ""
    echo "⚠️  $TOTAL FINDINGS DETECTED — Review $SCAN_DIR/summary.md"
fi
