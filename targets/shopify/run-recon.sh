#!/usr/bin/env bash
# Shopify Bug Bounty — Recon Scout Run Script
# Usage: bash run-recon.sh [--passive|--full] [root_domain ...]
# Examples:
#   bash run-recon.sh --passive            # all roots from scope-domains.txt (passive only)
#   bash run-recon.sh                      # full recon for all scope roots (active — approve first)
#   bash run-recon.sh www.shopify.com      # full recon for one explicitly allowed root
#
# Modes:
#   --passive  subfinder + crt.sh only (no httpx/whatweb/gau/waybackurls/nmap)
#   --full     default; also probes live hosts, URLs, tech, and ports (active — approve first)
#
# Scope:
#   Roots must be allowed by $OUTPUT_DIR/scope-domains.txt (a listed root or a
#   subdomain of one; override the file with SCOPE_DOMAINS_FILE).
#   With no root arguments, all roots in the scope file are scanned.
#
# Environment overrides:
#   BUGBOUNTY_TARGET_DIR  Output target directory (default: directory containing this script)
#   BUGBOUNTY_TOOLS_DIR   Tools directory containing path.sh (default: ~/bugbounty/tools)
#   BUG_BOUNTY_DATE       Run date, YYYY-MM-DD (default: today)
#   SCOPE_DOMAINS_FILE    Scope allowlist file (default: $OUTPUT_DIR/scope-domains.txt)
#   HTTPX_THREADS         httpx concurrent threads (default: 50)
#   NMAP_TOP_PORTS        Ports scanned by nmap (default: 100)
#   NMAP_TIMING           nmap timing template 0-5 (default: 4)
#   MAX_URLS              Max URLs kept per URL source (default: 50000)
#   GAU_THREADS           gau worker threads (default: 8)
#
# Outputs (under $OUTPUT_DIR/recon/<date>/):
#   subdomains.txt, ct_subdomains.txt, all_subdomains.txt
#   crt-raw.json (single root) or crt-raw-<root>.json (multiple roots)
#   Full mode only: live_hosts.txt (rich httpx output + color), live_urls.txt (plain URLs)
#   live_hostnames.txt, tech_stack.txt, endpoints.txt, ports.nmap, gau_urls.txt
#   new_subdomains.txt, summary.md

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="${BUGBOUNTY_TARGET_DIR:-$SCRIPT_DIR}"
DATE="${BUG_BOUNTY_DATE:-$(date +%Y-%m-%d)}"
RECON_DIR="$OUTPUT_DIR/recon/$DATE"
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
extract_hosts() {
    extract_urls | sed -E 's#^https?://##; s#/.*$##; s#:[0-9]+$##' | awk 'NF && !seen[$0]++'
}

usage() {
    sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'
}

PASSIVE=0
ROOTS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --passive) PASSIVE=1 ;;
        --full) PASSIVE=0 ;;
        -h|--help) usage; exit 0 ;;
        --) shift; while [ $# -gt 0 ]; do ROOTS+=("$1"); shift; done; break ;;
        -*) echo "ERROR: unknown option: $1" >&2; exit 2 ;;
        *) ROOTS+=("$1") ;;
    esac
    shift
done

SCOPE_FILE="${SCOPE_DOMAINS_FILE:-$OUTPUT_DIR/scope-domains.txt}"
scope_load_allowlist "$SCOPE_FILE" || exit 1
scope_resolve_roots "${ROOTS[@]}" || exit $?
ROOTS=("${RESOLVED_ROOTS[@]}")

TARGET_DISPLAY="${ROOTS[0]}"
for r in "${ROOTS[@]:1}"; do
    TARGET_DISPLAY="$TARGET_DISPLAY, $r"
done

MODE="full"
[ "$PASSIVE" -eq 1 ] && MODE="passive"

need subfinder
need curl
need python3
if [ "$PASSIVE" -eq 0 ]; then
    need httpx
    have whatweb || echo "WARN: whatweb not found; technology detection will be skipped" >&2
    have gau || echo "WARN: gau not found; historical URL discovery will be partial" >&2
    have waybackurls || echo "WARN: waybackurls not found; historical URL discovery will be partial" >&2
    have nmap || echo "WARN: nmap not found; port scanning will be skipped" >&2
fi

mkdir -p "$RECON_DIR"

echo "=== RECON SCOUT — $TARGET_DISPLAY ==="
echo "Date: $DATE"
echo "Mode: $MODE"
echo "Roots: ${ROOTS[*]}"
echo "Scope: $SCOPE_FILE"
echo "Output: $RECON_DIR"
echo ""

# Step 1: Subdomain Enumeration (per root)
echo "[1/6] Running subfinder for ${#ROOTS[@]} root(s)..."
: > "$RECON_DIR/subdomains.txt"
for root in "${ROOTS[@]}"; do
    tmp_sub=$(mktemp)
    if ! subfinder -d "$root" -silent -o "$tmp_sub" 2>"$RECON_DIR/subfinder-$root.err"; then
        echo "  WARN: subfinder exited non-zero for $root; see $RECON_DIR/subfinder-$root.err" >&2
    fi
    if [ -s "$tmp_sub" ]; then
        cat "$tmp_sub" >> "$RECON_DIR/subdomains.txt"
    fi
    rm -f "$tmp_sub"
done
if [ -s "$RECON_DIR/subdomains.txt" ]; then
    SCOPED_SUBS="$RECON_DIR/.subdomains.scoped"
    scope_filter_file_in_scope "$RECON_DIR/subdomains.txt" "$SCOPED_SUBS"
    sort -u "$SCOPED_SUBS" > "$RECON_DIR/.subdomains.tmp"
    mv "$RECON_DIR/.subdomains.tmp" "$RECON_DIR/subdomains.txt"
    rm -f "$SCOPED_SUBS"
fi
SUBS=$(count_lines "$RECON_DIR/subdomains.txt")
echo "  Found: $SUBS in-scope subdomains"
echo ""

# Step 2: Certificate Transparency (per root)
echo "[2/6] Checking Certificate Transparency (crt.sh)..."
: > "$RECON_DIR/ct_subdomains.txt"
for root in "${ROOTS[@]}"; do
    if [ "${#ROOTS[@]}" -eq 1 ]; then
        CT_JSON="$RECON_DIR/crt-raw.json"
    else
        CT_JSON="$RECON_DIR/crt-raw-$root.json"
    fi
    CT_RAW_PARSED=$(mktemp)
    CT_SCOPED=$(mktemp)
    if curl -fsS --max-time 90 --get \
        --data-urlencode "q=%.$root" \
        --data-urlencode "output=json" \
        "https://crt.sh/" -o "$CT_JSON" 2>"$RECON_DIR/crt-$root.err"; then
        if python3 - "$CT_JSON" > "$CT_RAW_PARSED" <<'PY'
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
            scope_filter_file_in_scope "$CT_RAW_PARSED" "$CT_SCOPED"
            if [ -s "$CT_SCOPED" ]; then
                cat "$CT_SCOPED" >> "$RECON_DIR/ct_subdomains.txt"
            fi
        else
            echo "  WARN: crt.sh response for $root could not be parsed; skipping CT subdomains for that root" >&2
        fi
    else
        echo "  WARN: crt.sh request failed for $root; skipping CT subdomains for that root" >&2
    fi
    rm -f "$CT_RAW_PARSED" "$CT_SCOPED"
done
if [ -s "$RECON_DIR/ct_subdomains.txt" ]; then
    sort -u "$RECON_DIR/ct_subdomains.txt" > "$RECON_DIR/.ct.tmp" \
        && mv "$RECON_DIR/.ct.tmp" "$RECON_DIR/ct_subdomains.txt"
fi

CT_COUNT=$(count_lines "$RECON_DIR/ct_subdomains.txt")
echo "  Found: $CT_COUNT in-scope domains from CT logs"

# Merge and deduplicate all in-scope subdomains
{
    tr -d '\r' < "$RECON_DIR/subdomains.txt"
    tr -d '\r' < "$RECON_DIR/ct_subdomains.txt"
} | awk 'NF && !seen[$0]++' | sort -u > "$RECON_DIR/all_subdomains.txt" || true
TOTAL=$(count_lines "$RECON_DIR/all_subdomains.txt")
echo "  Total unique subdomains: $TOTAL"
echo ""

# Install empty outputs so downstream steps see a consistent file layout
: > "$RECON_DIR/live_hosts.txt"
: > "$RECON_DIR/live_urls.txt"
: > "$RECON_DIR/live_hostnames.txt"
: > "$RECON_DIR/tech_stack.txt"
: > "$RECON_DIR/gau_urls.txt"
: > "$RECON_DIR/endpoints.txt"
: > "$RECON_DIR/ports.nmap"
LIVE=0
ENDPOINTS=0

if [ "$PASSIVE" -eq 1 ]; then
    echo "[3-6/6] Passive mode — skipping live probing, tech detection, URL discovery, and port scanning"
    echo "  (Run without --passive after approval for active recon.)"
    echo ""
else
    # Step 3: Live Host Probing
    echo "[3/6] Probing live hosts with httpx..."
    if [ -s "$RECON_DIR/all_subdomains.txt" ]; then
        if ! httpx -l "$RECON_DIR/all_subdomains.txt" -silent -nc -threads "${HTTPX_THREADS:-50}" -status-code -title -tech-detect \
            -o "$RECON_DIR/live_hosts.txt" 2>"$RECON_DIR/httpx.err"; then
            echo "  WARN: httpx exited non-zero; see $RECON_DIR/httpx.err" >&2
        fi
    else
        echo "  WARN: no subdomains discovered; skipping live host probing" >&2
    fi
    RAW_LIVE_URLS=$(mktemp)
    extract_urls < "$RECON_DIR/live_hosts.txt" > "$RAW_LIVE_URLS" || true
    scope_filter_urls_in_scope "$RAW_LIVE_URLS" "$RECON_DIR/live_urls.txt"
    rm -f "$RAW_LIVE_URLS"
    LIVE=$(count_lines "$RECON_DIR/live_urls.txt")
    echo "  Live hosts: $LIVE"
    echo ""

    # Step 4: Technology Detection
    echo "[4/6] Detecting technologies..."
    if have whatweb && [ -s "$RECON_DIR/live_urls.txt" ]; then
        while IFS= read -r url; do
            [ -z "$url" ] && continue
            {
                echo "--- $url ---"
                whatweb "$url" -v 2>/dev/null | head -n 5
            } >> "$RECON_DIR/tech_stack.txt"
        done < "$RECON_DIR/live_urls.txt"
    else
        echo "  WARN: whatweb unavailable or no live hosts; skipping tech detection" >&2
    fi
    echo "  Tech detection complete"
    echo ""

    # Step 5: URL Discovery
    echo "[5/6] Discovering URLs (gau + waybackurls)..."
    MAX_URLS="${MAX_URLS:-50000}"
    if have gau; then
        GAU_TMP=$(mktemp)
        for root in "${ROOTS[@]}"; do
            if timeout 300 gau "$root" --threads "${GAU_THREADS:-8}" > "$GAU_TMP" 2>"$RECON_DIR/gau-$root.err"; then
                head -n "$MAX_URLS" "$GAU_TMP" >> "$RECON_DIR/gau_urls.txt"
            else
                echo "  WARN: gau failed or timed out for $root; keeping partial output (see gau-$root.err)" >&2
                head -n "$MAX_URLS" "$GAU_TMP" >> "$RECON_DIR/gau_urls.txt" || true
            fi
        done
        rm -f "$GAU_TMP"
    fi
    if have waybackurls && [ -s "$RECON_DIR/all_subdomains.txt" ]; then
        WB_TMP=$(mktemp)
        if timeout 300 waybackurls < "$RECON_DIR/all_subdomains.txt" > "$WB_TMP" 2>"$RECON_DIR/waybackurls.err"; then
            head -n "$MAX_URLS" "$WB_TMP" >> "$RECON_DIR/gau_urls.txt"
        else
            echo "  WARN: waybackurls failed or timed out; keeping partial output" >&2
            head -n "$MAX_URLS" "$WB_TMP" >> "$RECON_DIR/gau_urls.txt" || true
        fi
        rm -f "$WB_TMP"
    fi
    RAW_ENDPOINTS=$(mktemp)
    tr -d '\r' < "$RECON_DIR/gau_urls.txt" | awk 'NF' | sort -u > "$RAW_ENDPOINTS" || true
    scope_filter_urls_in_scope "$RAW_ENDPOINTS" "$RECON_DIR/endpoints.txt"
    cp "$RECON_DIR/endpoints.txt" "$RECON_DIR/gau_urls.txt"
    rm -f "$RAW_ENDPOINTS"
    ENDPOINTS=$(count_lines "$RECON_DIR/endpoints.txt")
    echo "  Discovered: $ENDPOINTS endpoints"
    echo ""

    # Step 6: Port Scanning
    echo "[6/6] Scanning ports (top ${NMAP_TOP_PORTS:-100})..."
    extract_hosts < "$RECON_DIR/live_urls.txt" > "$RECON_DIR/live_hostnames.txt" || true
    if have nmap && [ -s "$RECON_DIR/live_hostnames.txt" ]; then
        NMAP_TIMING="${NMAP_TIMING:-4}"
        NMAP_TIMING="${NMAP_TIMING#-}"
        NMAP_TIMING="${NMAP_TIMING#T}"
        if ! nmap -Pn --top-ports "${NMAP_TOP_PORTS:-100}" -T"$NMAP_TIMING" --open \
            -iL "$RECON_DIR/live_hostnames.txt" -oN "$RECON_DIR/ports.nmap" 2>"$RECON_DIR/nmap.err"; then
            echo "  WARN: nmap exited non-zero; see $RECON_DIR/nmap.err" >&2
        fi
    else
        echo "  WARN: nmap unavailable or no live hosts; skipping port scan" >&2
    fi
    echo "  Port scan complete"
    echo ""
fi

# Compare with previous run
echo "=== COMPARISON WITH PREVIOUS RUN ==="
PREV_DIR=""
while IFS= read -r d; do
    [ -n "$d" ] || continue
    d="${d%/}"
    [ "$d" = "$RECON_DIR" ] && continue
    PREV_DIR="$d"
done < <(find "$OUTPUT_DIR/recon" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort)

NEW_SUBS="N/A (first run)"
: > "$RECON_DIR/new_subdomains.txt"
if [ -n "$PREV_DIR" ] && [ -f "$PREV_DIR/all_subdomains.txt" ]; then
    comm -13 <(sort -u "$PREV_DIR/all_subdomains.txt") <(sort -u "$RECON_DIR/all_subdomains.txt") \
        > "$RECON_DIR/new_subdomains.txt"
    NEW_SUBS=$(count_lines "$RECON_DIR/new_subdomains.txt")
    echo "  Previous subdomains: $(count_lines "$PREV_DIR/all_subdomains.txt")"
    echo "  Current subdomains: $TOTAL"
    echo "  New subdomains: $NEW_SUBS"
    if [ "$NEW_SUBS" -gt 0 ]; then
        echo ""
        echo "  NEW SUBDOMAINS:"
        head -n 20 "$RECON_DIR/new_subdomains.txt"
    fi
else
    echo "  No previous run found (first run)"
fi

# Write summary
cat > "$RECON_DIR/summary.md" << EOF
# Recon Summary — $TARGET_DISPLAY
Date: $DATE
Mode: $MODE
Roots: ${ROOTS[*]}
Scope: $SCOPE_FILE

## Stats
- Subdomains found: $TOTAL
- Live hosts: $LIVE
- Endpoints discovered: $ENDPOINTS
- New subdomains: $NEW_SUBS

## Live Hosts
$(head -n 20 "$RECON_DIR/live_hosts.txt" 2>/dev/null || true)

## Technology Hints
$(head -n 20 "$RECON_DIR/tech_stack.txt" 2>/dev/null || true)

## Open Ports Summary
$(grep -E "open" "$RECON_DIR/ports.nmap" 2>/dev/null | head -n 20 || true)
EOF

echo ""
echo "=== RECON COMPLETE ($MODE) ==="
echo "Subdomains: $TOTAL | Live hosts: $LIVE | Endpoints: $ENDPOINTS"
echo "Summary: $RECON_DIR/summary.md"
echo "All files in: $RECON_DIR"
