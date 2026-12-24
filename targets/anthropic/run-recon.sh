#!/usr/bin/env bash
# Anthropic Bug Bounty — Recon Scout Run Script
# Usage: bash run-recon.sh [target_domain]
# Example: bash run-recon.sh anthropic.com
#
# Environment overrides:
#   BUGBOUNTY_TARGET_DIR  Output target directory (default: directory containing this script)
#   BUGBOUNTY_TOOLS_DIR   Tools directory containing path.sh (default: ~/bugbounty/tools)
#   BUG_BOUNTY_DATE       Run date, YYYY-MM-DD (default: today)
#   NMAP_TOP_PORTS        Ports scanned by nmap (default: 100)
#   MAX_URLS              Max URLs kept from each URL source (default: 50000)
#
# Outputs (under $OUTPUT_DIR/recon/<date>/):
#   subdomains.txt, crt-raw.json, ct_subdomains.txt, all_subdomains.txt
#   live_hosts.txt (rich httpx output, no color), live_urls.txt (plain URLs)
#   live_hostnames.txt, tech_stack.txt, endpoints.txt, ports.nmap
#   new_subdomains.txt, summary.md

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${1:-anthropic.com}"
OUTPUT_DIR="${BUGBOUNTY_TARGET_DIR:-$SCRIPT_DIR}"
DATE="${BUG_BOUNTY_DATE:-$(date +%Y-%m-%d)}"
RECON_DIR="$OUTPUT_DIR/recon/$DATE"
TOOLS_DIR="${BUGBOUNTY_TOOLS_DIR:-$HOME/bugbounty/tools}"

if [ -f "$TOOLS_DIR/path.sh" ]; then
    # shellcheck disable=SC1091
    source "$TOOLS_DIR/path.sh" >/dev/null 2>&1 || true
fi
export PATH="$PATH:$HOME/go/bin:$TOOLS_DIR"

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

need subfinder
need httpx
need curl
need python3
have whatweb || echo "WARN: whatweb not found; technology detection will be skipped" >&2
have gau || echo "WARN: gau not found; historical URL discovery will be partial" >&2
have waybackurls || echo "WARN: waybackurls not found; historical URL discovery will be partial" >&2
have nmap || echo "WARN: nmap not found; port scanning will be skipped" >&2

mkdir -p "$RECON_DIR"

echo "=== RECON SCOUT — $TARGET ==="
echo "Date: $DATE"
echo "Output: $RECON_DIR"
echo ""

# Step 1: Subdomain Enumeration
echo "[1/6] Running subfinder..."
: > "$RECON_DIR/subdomains.txt"
if ! subfinder -d "$TARGET" -silent -o "$RECON_DIR/subdomains.txt" 2>"$RECON_DIR/subfinder.err"; then
    echo "  WARN: subfinder exited non-zero; see $RECON_DIR/subfinder.err" >&2
fi
SUBS=$(count_lines "$RECON_DIR/subdomains.txt")
echo "  Found: $SUBS subdomains"

# Step 2: Certificate Transparency
echo "[2/6] Checking Certificate Transparency (crt.sh)..."
CT_JSON="$RECON_DIR/crt-raw.json"
: > "$RECON_DIR/ct_subdomains.txt"
if curl -fsS --max-time 90 --get \
    --data-urlencode "q=%.$TARGET" \
    --data-urlencode "output=json" \
    "https://crt.sh/" -o "$CT_JSON" 2>"$RECON_DIR/crt.err"; then
    if ! python3 - "$CT_JSON" > "$RECON_DIR/ct_subdomains.txt" <<'PY'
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
        echo "  WARN: crt.sh response could not be parsed; skipping CT subdomains" >&2
        : > "$RECON_DIR/ct_subdomains.txt"
    fi
else
    echo "  WARN: crt.sh request failed; skipping CT subdomains" >&2
fi

CT_COUNT=$(count_lines "$RECON_DIR/ct_subdomains.txt")
echo "  Found: $CT_COUNT domains from CT logs"

# Merge and deduplicate all subdomains
{
    tr -d '\r' < "$RECON_DIR/subdomains.txt"
    tr -d '\r' < "$RECON_DIR/ct_subdomains.txt"
} | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' \
    | grep -Ev '^($|#)' | sort -u > "$RECON_DIR/all_subdomains.txt" || true
TOTAL=$(count_lines "$RECON_DIR/all_subdomains.txt")
echo "  Total unique subdomains: $TOTAL"
echo ""

# Step 3: Live Host Probing
echo "[3/6] Probing live hosts with httpx..."
: > "$RECON_DIR/live_hosts.txt"
if [ -s "$RECON_DIR/all_subdomains.txt" ]; then
    if ! httpx -l "$RECON_DIR/all_subdomains.txt" -silent -nc -status-code -title -tech-detect \
        -o "$RECON_DIR/live_hosts.txt" 2>"$RECON_DIR/httpx.err"; then
        echo "  WARN: httpx exited non-zero; see $RECON_DIR/httpx.err" >&2
    fi
else
    echo "  WARN: no subdomains discovered; skipping live host probing" >&2
fi
extract_urls < "$RECON_DIR/live_hosts.txt" > "$RECON_DIR/live_urls.txt" || true
LIVE=$(count_lines "$RECON_DIR/live_urls.txt")
echo "  Live hosts: $LIVE"
echo ""

# Step 4: Technology Detection
echo "[4/6] Detecting technologies..."
: > "$RECON_DIR/tech_stack.txt"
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
: > "$RECON_DIR/gau_urls.txt"
MAX_URLS="${MAX_URLS:-50000}"
if have gau; then
    GAU_TMP=$(mktemp)
    if timeout 300 gau "$TARGET" --threads "${GAU_THREADS:-8}" > "$GAU_TMP" 2>"$RECON_DIR/gau.err"; then
        head -n "$MAX_URLS" "$GAU_TMP" >> "$RECON_DIR/gau_urls.txt"
    else
        echo "  WARN: gau failed or timed out; keeping partial output (see gau.err)" >&2
        head -n "$MAX_URLS" "$GAU_TMP" >> "$RECON_DIR/gau_urls.txt" || true
    fi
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
tr -d '\r' < "$RECON_DIR/gau_urls.txt" | awk 'NF' | sort -u > "$RECON_DIR/endpoints.txt" || true
ENDPOINTS=$(count_lines "$RECON_DIR/endpoints.txt")
echo "  Discovered: $ENDPOINTS endpoints"
echo ""

# Step 6: Port Scanning
echo "[6/6] Scanning ports (top ${NMAP_TOP_PORTS:-100})..."
: > "$RECON_DIR/ports.nmap"
extract_hosts < "$RECON_DIR/live_urls.txt" > "$RECON_DIR/live_hostnames.txt" || true
if have nmap && [ -s "$RECON_DIR/live_hostnames.txt" ]; then
    if ! nmap -Pn --top-ports "${NMAP_TOP_PORTS:-100}" -T4 --open \
        -iL "$RECON_DIR/live_hostnames.txt" -oN "$RECON_DIR/ports.nmap" 2>"$RECON_DIR/nmap.err"; then
        echo "  WARN: nmap exited non-zero; see $RECON_DIR/nmap.err" >&2
    fi
else
    echo "  WARN: nmap unavailable or no live hosts; skipping port scan" >&2
fi
echo "  Port scan complete"
echo ""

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
# Recon Summary — $TARGET
Date: $DATE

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
echo "=== RECON COMPLETE ==="
echo "Subdomains: $TOTAL | Live hosts: $LIVE | Endpoints: $ENDPOINTS"
echo "Summary: $RECON_DIR/summary.md"
echo "All files in: $RECON_DIR"
