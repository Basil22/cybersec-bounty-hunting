#!/usr/bin/env bash
# Anthropic Bug Bounty — Monitor Watcher Run Script
# Usage: bash run-monitor.sh [root_domain ...]
# Example: bash run-monitor.sh                    # all roots from scope-domains.txt
#          bash run-monitor.sh anthropic.com claude.ai
#
# Passive monitoring only: Certificate Transparency, NVD CVEs, and DNS diffs.
# Roots are validated against $OUTPUT_DIR/scope-domains.txt before any request.
#
# Environment overrides:
#   BUGBOUNTY_TARGET_DIR  Output target directory (default: directory containing this script)
#   BUGBOUNTY_TOOLS_DIR   Tools directory containing path.sh (default: ~/bugbounty/tools)
#   BUG_BOUNTY_DATE       Run timestamp, YYYY-MM-DD-HHMM (default: now)
#   SCOPE_DOMAINS_FILE    Scope allowlist file (default: $OUTPUT_DIR/scope-domains.txt)
#   CVE_KEYWORDS          Space-separated NVD keywords (default: cve_keywords.txt or target label)
#   CVE_LOOKBACK_DAYS     NVD publication window in days (default: 30)
#   NVD_REQUEST_DELAY     Seconds between NVD keyword requests (default: 6; 0 disables)
#   DNS_MAX_SUBS          Max subdomains resolved per DNS check (default: 50)
#
# State (under $OUTPUT_DIR/state/):
#   known_subdomains.txt, seen_cves.json, dns_state.json
# Outputs (under $OUTPUT_DIR/monitor/):
#   ct_latest.txt, ct_new.txt, cve_latest.txt, dns_latest.json, dns_changes.txt,
#   alert_history.txt, summary-<date>.md

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="${BUGBOUNTY_TARGET_DIR:-$SCRIPT_DIR}"
DATE="${BUG_BOUNTY_DATE:-$(date +%Y-%m-%d-%H%M)}"
MONITOR_DIR="$OUTPUT_DIR/monitor"
STATE_DIR="$OUTPUT_DIR/state"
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

usage() {
    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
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

have() { command -v "$1" >/dev/null 2>&1; }
need() {
    if ! have "$1"; then
        echo "ERROR: required tool '$1' not found. See tools/INSTALL.md and source tools/path.sh." >&2
        exit 1
    fi
}
count_lines() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }

need curl
need python3
if ! have dig; then
    echo "WARN: dig not found; DNS monitoring will be skipped" >&2
fi

mkdir -p "$MONITOR_DIR" "$STATE_DIR"

ALERTS=0
NEW_CT=0
CVE_COUNT=0
DNS_CHANGE_COUNT=0
CT_OK=0
CT_FAILED_ROOTS=()
DNS_SKIPPED=0

echo "=== MONITOR WATCHER — $TARGET ==="
echo "Time: $DATE"
echo "Output: $MONITOR_DIR"
echo ""

# Import legacy state from the old Hermes monitor run (if present) so the first
# run after upgrading does not re-alert on every known item.
import_legacy_state() {
    local legacy_dir="" candidate
    for candidate in "$OUTPUT_DIR/../../anthropic/monitor" "$OUTPUT_DIR/../anthropic/monitor"; do
        if [ -f "$candidate/subdomain_state.json" ] || [ -f "$candidate/cve_state.json" ]; then
            legacy_dir="$candidate"
            break
        fi
    done
    [ -n "$legacy_dir" ] || return 0

    if [ ! -s "$STATE_DIR/known_subdomains.txt" ] && [ -f "$legacy_dir/subdomain_state.json" ]; then
        if python3 - "$legacy_dir/subdomain_state.json" > "$STATE_DIR/known_subdomains.txt" <<'PY'
import json
import re
import sys

try:
    with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
        data = json.load(fh)
except Exception:
    sys.exit(1)
if not isinstance(data, list):
    sys.exit(1)

domain_re = re.compile(r"^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$")
names = set()
for item in data:
    for part in str(item).splitlines():
        name = part.strip().lower()
        if name.startswith("*."):
            name = name[2:]
        if domain_re.fullmatch(name):
            names.add(name)
for name in sorted(names):
    print(name)
PY
        then
            echo "  Imported legacy subdomain baseline: $(count_lines "$STATE_DIR/known_subdomains.txt") names from $legacy_dir"
        else
            : > "$STATE_DIR/known_subdomains.txt"
        fi
    fi

    if [ ! -s "$STATE_DIR/seen_cves.json" ] && [ -f "$legacy_dir/cve_state.json" ]; then
        if python3 - "$legacy_dir/cve_state.json" "$STATE_DIR/seen_cves.json" <<'PY'
import json
import re
import sys

src, dst = sys.argv[1:3]
try:
    with open(src, encoding="utf-8", errors="replace") as fh:
        data = json.load(fh)
except Exception:
    data = []
ids = set()
if isinstance(data, list):
    for item in data:
        cid = str(item).strip()
        if re.fullmatch(r"CVE-\d{4}-\d{4,}", cid, re.IGNORECASE):
            ids.add(cid.upper())
with open(dst, "w", encoding="utf-8") as fh:
    json.dump(sorted(ids), fh, indent=2)
    fh.write("\n")
PY
        then
            echo "  Imported legacy CVE baseline: $(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "$STATE_DIR/seen_cves.json" 2>/dev/null || echo 0) CVEs from $legacy_dir"
        fi
    fi
}

import_legacy_state
[ -f "$STATE_DIR/seen_cves.json" ] || printf '[]\n' > "$STATE_DIR/seen_cves.json"

# Step 1: Certificate Transparency Monitoring (all configured roots)
echo "[1/5] Certificate Transparency check..."
CT_TEMP="$MONITOR_DIR/ct_latest.txt"
CT_FILE="$STATE_DIR/known_subdomains.txt"
CT_NEW="$MONITOR_DIR/ct_new.txt"
: > "$CT_TEMP"
: > "$CT_NEW"

CT_VALID_ROOTS=0
for root in "${ROOTS[@]}"; do
    if [ "${#ROOTS[@]}" -eq 1 ]; then
        CT_RAW="$MONITOR_DIR/crt-raw.json"
        CT_ERR="$MONITOR_DIR/crt.err"
    else
        CT_RAW="$MONITOR_DIR/crt-raw-$root.json"
        CT_ERR="$MONITOR_DIR/crt-$root.err"
    fi
    CT_ROOT_TMP=$(mktemp)
    if curl -fsS --max-time 90 --get \
        --data-urlencode "q=%.$root" \
        --data-urlencode "output=json" \
        "https://crt.sh/" -o "$CT_RAW" 2>"$CT_ERR"; then
        if python3 - "$CT_RAW" > "$CT_ROOT_TMP" <<'PY'
import json
import re
import sys

try:
    with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
        data = json.load(fh)
except Exception as exc:
    print(f"crt.sh parse failed: {exc}", file=sys.stderr)
    sys.exit(1)
if not isinstance(data, list):
    print("crt.sh returned unexpected JSON shape", file=sys.stderr)
    sys.exit(1)

domain_re = re.compile(r"^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$")
names = set()
for entry in data:
    if not isinstance(entry, dict):
        continue
    raw = entry.get("name_value", "") or ""
    for item in str(raw).splitlines():
        name = item.strip().lower()
        if name.startswith("*."):
            name = name[2:]
        if domain_re.fullmatch(name):
            names.add(name)
for name in sorted(names):
    print(name)
PY
        then
            scope_filter_file_in_scope "$CT_ROOT_TMP" "$CT_ROOT_TMP.scoped"
            if [ -s "$CT_ROOT_TMP.scoped" ]; then
                cat "$CT_ROOT_TMP.scoped" >> "$CT_TEMP"
                CT_VALID_ROOTS=$((CT_VALID_ROOTS + 1))
            else
                echo "  WARN: crt.sh returned no in-scope domains for $root; skipping that root" >&2
                CT_FAILED_ROOTS+=("$root")
            fi
        else
            echo "  WARN: crt.sh response for $root could not be parsed; skipping that root" >&2
            CT_FAILED_ROOTS+=("$root")
        fi
    else
        echo "  WARN: crt.sh request failed for $root; skipping that root" >&2
        CT_FAILED_ROOTS+=("$root")
    fi
    rm -f "$CT_ROOT_TMP" "$CT_ROOT_TMP.scoped"
done

if [ "$CT_VALID_ROOTS" -gt 0 ]; then
    sort -u "$CT_TEMP" -o "$CT_TEMP"
    CT_OK=1
else
    echo "  WARN: crt.sh failed or returned no in-scope data for all roots; skipping comparison" >&2
fi

if [ "$CT_OK" -eq 1 ]; then
    if [ -s "$CT_FILE" ]; then
        comm -13 <(sort -u "$CT_FILE") <(sort -u "$CT_TEMP") > "$CT_NEW" || true
        NEW_CT=$(count_lines "$CT_NEW")
        if [ "$NEW_CT" -gt 0 ]; then
            echo "  🚨 NEW CT SUBDOMAINS: $NEW_CT"
            cat "$CT_NEW"
            ALERTS=$((ALERTS + NEW_CT))
        else
            echo "  No new CT subdomains"
        fi
        sort -u "$CT_FILE" "$CT_TEMP" > "$STATE_DIR/.known_subdomains.tmp" \
            && mv "$STATE_DIR/.known_subdomains.tmp" "$CT_FILE"
    else
        sort -u "$CT_TEMP" > "$CT_FILE"
        echo "  First run — saved CT baseline ($(count_lines "$CT_FILE") subdomains)"
    fi
fi
echo ""

# Step 2: CVE Monitoring
echo "[2/5] CVE monitoring..."
CVE_TEMP="$MONITOR_DIR/cve_latest.txt"
SEEN_FILE="$STATE_DIR/seen_cves.json"
: > "$CVE_TEMP"

KEYWORDS="${CVE_KEYWORDS:-}"
if [ -z "$KEYWORDS" ] && [ -f "$MONITOR_DIR/cve_keywords.txt" ]; then
    KEYWORDS=$(grep -v '^[[:space:]]*#' "$MONITOR_DIR/cve_keywords.txt" 2>/dev/null | tr '\n' ' ' || true)
fi
if [ -z "$KEYWORDS" ]; then
    KEYWORDS="${ROOTS[0]%%.*}"
fi
KEYWORDS=$(printf '%s' "$KEYWORDS" | xargs 2>/dev/null || true)

if [ -z "$KEYWORDS" ]; then
    echo "  WARN: no CVE keywords configured; skipping CVE check" >&2
else
    LOOKBACK="${CVE_LOOKBACK_DAYS:-30}"
    START_DATE=$(date -u -d "$LOOKBACK days ago" +%Y-%m-%dT00:00:00.000Z 2>/dev/null || true)
    END_DATE=$(date -u +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || true)
    DELAY="${NVD_REQUEST_DELAY:-6}"
    first_kw=1
    for kw in $KEYWORDS; do
        if [ "$first_kw" -eq 0 ] && [ "$DELAY" != "0" ]; then
            sleep "$DELAY"
        fi
        first_kw=0
        resp_file=$(mktemp)
        if curl -fsS --max-time 30 --get \
            --data-urlencode "keywordSearch=$kw" \
            --data-urlencode "pubStartDate=$START_DATE" \
            --data-urlencode "pubEndDate=$END_DATE" \
            --data-urlencode "resultsPerPage=100" \
            "https://services.nvd.nist.gov/rest/json/cves/2.0" -o "$resp_file" 2>"$MONITOR_DIR/nvd.err"; then
            if ! python3 - "$resp_file" "$SEEN_FILE" "$CVE_TEMP" <<'PY'
import json
import sys

resp_path, seen_path, out_path = sys.argv[1:4]
try:
    with open(resp_path, encoding="utf-8", errors="replace") as fh:
        data = json.load(fh)
except Exception as exc:
    print(f"WARN: NVD parse error: {exc}", file=sys.stderr)
    sys.exit(2)
if not isinstance(data, dict):
    print("WARN: NVD returned unexpected JSON shape", file=sys.stderr)
    sys.exit(2)

try:
    with open(seen_path, encoding="utf-8", errors="replace") as fh:
        seen_data = json.load(fh)
    seen = {str(x) for x in seen_data} if isinstance(seen_data, list) else set()
except Exception:
    seen = set()

new_lines = []
for item in data.get("vulnerabilities", []) or []:
    if not isinstance(item, dict):
        continue
    cve = item.get("cve", {}) or {}
    cid = cve.get("id")
    if not cid or cid in seen:
        continue
    score = 0.0
    severity = "Unknown"
    metrics = cve.get("metrics", {}) or {}
    for key in ("cvssMetricV40", "cvssMetricV31", "cvssMetricV30", "cvssMetricV2"):
        for metric in metrics.get(key, []) or []:
            cvss_data = metric.get("cvssData", {}) or {}
            try:
                value = float(cvss_data.get("baseScore", 0) or 0)
            except (TypeError, ValueError):
                value = 0.0
            if value > score:
                score = value
                severity = cvss_data.get("baseSeverity") or metric.get("baseSeverity") or "Unknown"
    if score < 7.0:
        continue
    descriptions = cve.get("descriptions", []) or []
    desc = ""
    for entry in descriptions:
        if isinstance(entry, dict) and entry.get("lang") == "en":
            desc = entry.get("value", "")
            break
    if not desc and descriptions and isinstance(descriptions[0], dict):
        desc = descriptions[0].get("value", "")
    desc = " ".join(str(desc).split())[:160]
    new_lines.append(f"{cid} | {severity} | CVSS:{score:g} | {desc}")
    seen.add(cid)

if new_lines:
    with open(out_path, "a", encoding="utf-8") as fh:
        for line in new_lines:
            fh.write(line + "\n")
    with open(seen_path, "w", encoding="utf-8") as fh:
        json.dump(sorted(seen), fh, indent=2)
        fh.write("\n")
    for line in new_lines:
        print(line)
PY
            then
                echo "  WARN: NVD response for '$kw' could not be parsed" >&2
            fi
        else
            echo "  WARN: NVD request for '$kw' failed; see $MONITOR_DIR/nvd.err" >&2
        fi
        rm -f "$resp_file"
    done

    CVE_COUNT=$(count_lines "$CVE_TEMP")
    if [ "$CVE_COUNT" -gt 0 ]; then
        echo "  🚨 HIGH CVEs found: $CVE_COUNT"
        cat "$CVE_TEMP"
        ALERTS=$((ALERTS + CVE_COUNT))
    else
        echo "  No new high CVEs found"
    fi
fi
echo ""

# Step 3: DNS Monitoring
echo "[3/5] DNS monitoring..."
DNS_STATE="$STATE_DIR/dns_state.json"
DNS_TEMP_JSON="$MONITOR_DIR/dns_latest.json"
DNS_TSV="$MONITOR_DIR/.dns_latest.tsv"
DNS_CHANGES="$MONITOR_DIR/dns_changes.txt"
: > "$DNS_CHANGES"

if ! have dig; then
    DNS_SKIPPED=1
else
    SUBS_SOURCE=""
    LATEST_RECON_DIR=$(find "$OUTPUT_DIR/recon" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n 1 || true)
    if [ -n "$LATEST_RECON_DIR" ] && [ -s "$LATEST_RECON_DIR/all_subdomains.txt" ]; then
        SUBS_SOURCE="$LATEST_RECON_DIR/all_subdomains.txt"
    elif [ -s "$CT_FILE" ]; then
        SUBS_SOURCE="$CT_FILE"
    fi
    if [ -z "$SUBS_SOURCE" ]; then
        echo "  WARN: no subdomain list available; skipping DNS monitoring" >&2
        DNS_SKIPPED=1
    else
        : > "$DNS_TSV"
        SUBS_LIST=$(mktemp)
        sort -u "$SUBS_SOURCE" | head -n "${DNS_MAX_SUBS:-50}" > "$SUBS_LIST" || true
        while IFS= read -r sub; do
            [ -z "$sub" ] && continue
            ip_addr=$(dig +short +time=1 +tries=1 A "$sub" 2>/dev/null \
                | grep -E '^[0-9.]+$' | head -n 1 || true)
            if [ -n "$ip_addr" ]; then
                printf '%s\t%s\n' "$sub" "$ip_addr" >> "$DNS_TSV"
            fi
        done < "$SUBS_LIST"
        rm -f "$SUBS_LIST"

        if [ ! -s "$DNS_TSV" ]; then
            echo "  WARN: DNS resolution returned no A records; skipping state update" >&2
            DNS_SKIPPED=1
        else
            python3 - "$DNS_TSV" "$DNS_TEMP_JSON" <<'PY'
import json
import sys

tsv_path, out_path = sys.argv[1:3]
records = []
seen = set()
with open(tsv_path, encoding="utf-8", errors="replace") as fh:
    for line in fh:
        line = line.rstrip("\n")
        if not line or "\t" not in line:
            continue
        sub, ip = line.split("\t", 1)
        if not sub or not ip or sub in seen:
            continue
        seen.add(sub)
        records.append({"subdomain": sub, "ip": ip})
with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(records, fh, indent=2)
    fh.write("\n")
PY
            if [ -f "$DNS_STATE" ]; then
                DNS_DIFF=$(python3 - "$DNS_STATE" "$DNS_TEMP_JSON" <<'PY'
import json
import sys

old_path, new_path = sys.argv[1:3]

def load_old(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        raw = fh.read().strip()
    if not raw:
        raise ValueError("empty state")
    try:
        data = json.loads(raw)
    except Exception:
        data = [json.loads(line) for line in raw.splitlines() if line.strip()]
    if not isinstance(data, list):
        raise ValueError("unexpected state shape")
    return data

try:
    old_items = load_old(old_path)
    old = {
        str(item["subdomain"]): str(item["ip"])
        for item in old_items
        if isinstance(item, dict) and item.get("subdomain") and item.get("ip")
    }
except Exception:
    print("__FIRST_RUN__")
    sys.exit(0)

with open(new_path, encoding="utf-8", errors="replace") as fh:
    new_items = json.load(fh)
new = {
    str(item["subdomain"]): str(item["ip"])
    for item in new_items
    if isinstance(item, dict) and item.get("subdomain") and item.get("ip")
}
changes = []
for sub in sorted(new):
    if sub not in old:
        changes.append(f"{sub}: NEW -> {new[sub]}")
    elif old[sub] != new[sub]:
        changes.append(f"{sub}: {old[sub]} -> {new[sub]}")
for change in changes:
    print(change)
PY
)
                if [ "$DNS_DIFF" = "__FIRST_RUN__" ]; then
                    cp "$DNS_TEMP_JSON" "$DNS_STATE"
                    echo "  Previous DNS state unreadable — saved new baseline"
                elif [ -n "$DNS_DIFF" ]; then
                    printf '%s\n' "$DNS_DIFF" > "$DNS_CHANGES"
                    DNS_CHANGE_COUNT=$(count_lines "$DNS_CHANGES")
                    echo "  🚨 DNS CHANGES: $DNS_CHANGE_COUNT"
                    cat "$DNS_CHANGES"
                    ALERTS=$((ALERTS + DNS_CHANGE_COUNT))
                    cp "$DNS_TEMP_JSON" "$DNS_STATE"
                else
                    echo "  No DNS changes"
                    cp "$DNS_TEMP_JSON" "$DNS_STATE"
                fi
            else
                cp "$DNS_TEMP_JSON" "$DNS_STATE"
                DNS_COUNT=$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "$DNS_TEMP_JSON" 2>/dev/null || echo "?")
                echo "  First run — saved DNS baseline ($DNS_COUNT records)"
            fi
        fi
    fi
fi
echo ""

# Step 4: Alert history
echo "[4/5] Recording alerts..."
ALERT_LOG="$MONITOR_DIR/alert_history.txt"
touch "$ALERT_LOG"
TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
if [ "$NEW_CT" -gt 0 ] && [ -s "$CT_NEW" ]; then
    while IFS= read -r line; do
        [ -n "$line" ] && echo "$TS | CT | $line" >> "$ALERT_LOG"
    done < "$CT_NEW"
fi
if [ "$CVE_COUNT" -gt 0 ] && [ -s "$CVE_TEMP" ]; then
    while IFS= read -r line; do
        [ -n "$line" ] && echo "$TS | CVE | $line" >> "$ALERT_LOG"
    done < "$CVE_TEMP"
fi
if [ "$DNS_CHANGE_COUNT" -gt 0 ] && [ -s "$DNS_CHANGES" ]; then
    while IFS= read -r line; do
        [ -n "$line" ] && echo "$TS | DNS | $line" >> "$ALERT_LOG"
    done < "$DNS_CHANGES"
fi
echo ""

# Step 5: Summary
echo "[5/5] Monitor summary..."
CT_NOTE="ok"
if [ "$CT_OK" -ne 1 ]; then
    CT_NOTE="skipped (crt.sh failed or returned no data)"
elif [ "${#CT_FAILED_ROOTS[@]}" -gt 0 ]; then
    CT_NOTE="partial (crt.sh failed for: ${CT_FAILED_ROOTS[*]})"
fi
DNS_NOTE="ok"
[ "$DNS_SKIPPED" -eq 0 ] || DNS_NOTE="skipped (no DNS data)"

cat > "$MONITOR_DIR/summary-$DATE.md" << EOF
# Monitor Report — $TARGET
Time: $DATE
Roots: ${ROOTS[*]}

## Alerts This Run: $ALERTS
- New CT subdomains: $NEW_CT ($CT_NOTE)
- New high CVEs: $CVE_COUNT
- DNS changes: $DNS_CHANGE_COUNT ($DNS_NOTE)

## New Subdomains
$(if [ -s "$CT_NEW" ]; then cat "$CT_NEW"; else echo "None"; fi)

## Recent High CVEs
$(if [ -s "$CVE_TEMP" ]; then cat "$CVE_TEMP"; else echo "None"; fi)

## DNS Changes
$(if [ -s "$DNS_CHANGES" ]; then cat "$DNS_CHANGES"; else echo "None"; fi)
EOF

echo ""
echo "=== MONITOR COMPLETE ==="
echo "New alerts: $ALERTS"
echo "Summary: $MONITOR_DIR/summary-$DATE.md"

if [ "$ALERTS" -gt 0 ]; then
    echo ""
    echo "⚠️  ALERTS DETECTED — Review summary for details"
fi
