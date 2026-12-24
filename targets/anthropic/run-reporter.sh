#!/usr/bin/env bash
# Anthropic Bug Bounty — Report Writer Run Script
# Usage: bash run-reporter.sh [target]
# Example: bash run-reporter.sh anthropic.com
#
# Environment overrides:
#   BUGBOUNTY_TARGET_DIR  Output target directory (default: directory containing this script)
#   BUGBOUNTY_TOOLS_DIR   Tools directory containing path.sh (default: ~/bugbounty/tools)
#   BUG_BOUNTY_DATE       Report date, YYYY-MM-DD (default: today)
#   VULNS_FILE            Explicit path to a structured vulns JSON file
#   REPORTER_PROGRAM      Program name shown in the report (default: target)
#   REPORTER_PLATFORM     Platform name shown in the report (optional)
#   REPORTER_NAME         Reporter handle shown in the report (optional)
#
# Input priority:
#   1. Structured findings from $OUTPUT_DIR/vulns/vulns-*.json (latest by name)
#   2. Raw scan output from $OUTPUT_DIR/scan/<date or latest>/
# Outputs (under $OUTPUT_DIR/reports/):
#   bug-bounty-report-<date>.md (internal triage draft)
#   findings-<date>.txt (raw aggregation, only when using scan fallback)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${1:-anthropic.com}"
OUTPUT_DIR="${BUGBOUNTY_TARGET_DIR:-$SCRIPT_DIR}"
DATE="${BUG_BOUNTY_DATE:-$(date +%Y-%m-%d)}"
REPORT_DIR="$OUTPUT_DIR/reports"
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

need python3
mkdir -p "$REPORT_DIR"

PROGRAM="${REPORTER_PROGRAM:-$TARGET}"
PLATFORM="${REPORTER_PLATFORM:-}"
REPORTER_NAME="${REPORTER_NAME:-}"

echo "=== REPORT WRITER — $TARGET ==="
echo "Date: $DATE"
echo ""

# Locate scan directory for this date, or the latest available
SCAN_DIR="$OUTPUT_DIR/scan/$DATE"
if [ ! -d "$SCAN_DIR" ]; then
    SCAN_DIR=$(find "$OUTPUT_DIR/scan" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n 1 || true)
fi

# Locate structured findings JSON (latest by filename)
VULNS_FILE="${VULNS_FILE:-}"
if [ -z "$VULNS_FILE" ]; then
    VULNS_FILE=$(find "$OUTPUT_DIR/vulns" -maxdepth 1 -type f -name 'vulns-*.json' 2>/dev/null | sort | tail -n 1 || true)
fi

VALID_VULNS=0
if [ -n "$VULNS_FILE" ] && [ -f "$VULNS_FILE" ]; then
    if python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); assert isinstance(d, dict) and isinstance(d.get("findings", []), list)' "$VULNS_FILE" 2>/dev/null; then
        VALID_VULNS=1
    else
        echo "WARN: $VULNS_FILE is not valid structured findings JSON; falling back to raw scan output" >&2
    fi
fi

REPORT_FILE="$REPORT_DIR/bug-bounty-report-$DATE.md"

if [ "$VALID_VULNS" -eq 1 ]; then
    echo "Using structured findings: $VULNS_FILE"
    MODE="json"
    INPUT_PATH="$VULNS_FILE"
else
    if [ -z "$SCAN_DIR" ] || [ ! -d "$SCAN_DIR" ]; then
        echo "ERROR: No scan data found under $OUTPUT_DIR/scan and no valid vulns JSON. Run run-analyzer.sh first." >&2
        exit 1
    fi
    echo "No structured findings JSON found; aggregating raw scan output from $SCAN_DIR"
    FINDINGS_TXT="$REPORT_DIR/findings-$DATE.txt"
    {
        for f in "$SCAN_DIR"/nuclei_*.txt; do
            [ -f "$f" ] || continue
            [ -s "$f" ] || continue
            type=$(basename "$f" .txt | sed 's/^nuclei_//')
            echo "=== $type ==="
            cat "$f"
            echo ""
        done
        if [ -s "$SCAN_DIR/manual_checks.txt" ]; then
            echo "=== manual_checks ==="
            cat "$SCAN_DIR/manual_checks.txt"
            echo ""
        fi
        if [ -s "$SCAN_DIR/missing_headers.txt" ]; then
            echo "=== missing_headers ==="
            cat "$SCAN_DIR/missing_headers.txt"
            echo ""
        fi
        if [ -s "$SCAN_DIR/redirects.txt" ]; then
            echo "=== redirects (informational) ==="
            cat "$SCAN_DIR/redirects.txt"
            echo ""
        fi
    } > "$FINDINGS_TXT"
    echo "Findings aggregated: $FINDINGS_TXT"
    MODE="scan"
    INPUT_PATH="$SCAN_DIR"
fi

echo "Generating report..."

python3 - "$MODE" "$INPUT_PATH" "$TARGET" "$PROGRAM" "$PLATFORM" "$DATE" "$REPORTER_NAME" "$REPORT_FILE" "$SCAN_DIR" <<'PY' || { echo "ERROR: report generation failed" >&2; exit 1; }
import glob
import json
import os
import re
import sys

mode, input_path, target, program, platform, date, reporter, out_path, scan_dir = sys.argv[1:10]

SEV_ORDER = {
    "critical": 0,
    "high": 1,
    "medium": 2,
    "low": 3,
    "info": 4,
    "informational": 4,
}


def as_text(value):
    if value is None:
        return ""
    if isinstance(value, str):
        return value
    if isinstance(value, dict):
        return "\n".join(f"{k}: {as_text(v)}" for k, v in value.items())
    if isinstance(value, list):
        return "\n".join(f"- {as_text(v)}" for v in value)
    return str(value)


def code_fence(text):
    text = str(text).rstrip("\n")
    longest = max((len(m.group(0)) for m in re.finditer(r"`+", text)), default=0)
    fence = "`" * max(3, longest + 1)
    return f"{fence}text\n{text}\n{fence}"


def read_lines(directory, name):
    path = os.path.join(directory, name)
    if not os.path.isfile(path):
        return []
    with open(path, encoding="utf-8", errors="replace") as fh:
        return [line.rstrip("\n") for line in fh if line.strip()]


findings = []
info_notes = []

if mode == "json":
    with open(input_path, encoding="utf-8", errors="replace") as fh:
        data = json.load(fh)
    for idx, raw in enumerate(data.get("findings", []) or [], 1):
        if not isinstance(raw, dict):
            continue
        raw_status = raw.get("status")
        if not raw_status:
            raw_status = "validated" if raw.get("verified") is True else "lead"
        findings.append({
            "title": str(raw.get("title") or f"Finding {raw.get('id', idx)}"),
            "severity": str(raw.get("severity") or "Info"),
            "status": str(raw_status),
            "verified": raw.get("verified"),
            "poc": raw.get("poc") or "",
            "cvss": raw.get("cvss"),
            "cvss_vector": raw.get("cvss_vector") or "",
            "cwe": raw.get("cwe") or raw.get("cwe_id") or "",
            "url": raw.get("url") or raw.get("target") or "",
            "description": raw.get("description") or "No detailed description provided. Manual validation required.",
            "steps": raw.get("steps_to_reproduce") or raw.get("steps") or [],
            "impact": raw.get("impact") or "",
            "evidence": raw.get("evidence") or "",
            "recommendation": raw.get("recommendation") or "Investigate and remediate if confirmed.",
            "source": os.path.basename(input_path),
        })
else:
    for path in sorted(glob.glob(os.path.join(input_path, "nuclei_*.txt"))):
        kind = os.path.basename(path)[len("nuclei_"):-len(".txt")]
        for line in read_lines(input_path, os.path.basename(path)):
            tokens = re.findall(r"\[([^\]]+)\]", line)
            severity = "Unverified"
            for token in tokens:
                if token.strip().lower() in SEV_ORDER:
                    severity = token.strip().capitalize()
                    break
            title_token = tokens[0].strip() if tokens else kind
            url_match = re.search(r"https?://\S+", line)
            findings.append({
                "title": f"Nuclei observation ({kind}): {title_token}",
                "severity": severity,
                "cvss": None,
                "cvss_vector": "",
                "cwe": "",
                "url": url_match.group(0) if url_match else "",
                "description": "Automated nuclei scanner output. This is an unverified observation, not a confirmed vulnerability.",
                "steps": [],
                "impact": "",
                "evidence": line,
                "recommendation": "Manually reproduce and validate. Report only with a working PoC if confirmed.",
                "verified": False,
                "status": "lead",
                "source": os.path.basename(path),
            })
    for line in read_lines(input_path, "manual_checks.txt"):
        url_match = re.search(r"https?://\S+", line)
        findings.append({
            "title": f"Manual check hit: {url_match.group(0) if url_match else line[:80]}",
            "severity": "Info",
            "cvss": None,
            "cvss_vector": "",
            "cwe": "",
            "url": url_match.group(0) if url_match else "",
            "description": "Endpoint returned a response outside the catch-all baseline during automated probing. This is an observation, not a confirmed vulnerability.",
            "steps": [],
            "impact": "",
            "evidence": line,
            "recommendation": "Review the endpoint manually; treat as unconfirmed until validated.",
            "verified": False,
            "status": "lead",
            "source": "manual_checks.txt",
        })
    headers = read_lines(input_path, "missing_headers.txt")
    if headers:
        findings.append({
            "title": f"Missing security headers on {len(headers)} host(s)",
            "severity": "Low",
            "cvss": None,
            "cvss_vector": "",
            "cwe": "",
            "url": "Multiple hosts",
            "description": "Automated response-header check found missing recommended security headers.",
            "steps": [],
            "impact": "",
            "evidence": "\n".join(headers),
            "recommendation": "Add the recommended security headers (HSTS, X-Frame-Options, X-Content-Type-Options, CSP, Referrer-Policy, Permissions-Policy) to production hosts.",
            "verified": False,
            "status": "lead",
            "source": "missing_headers.txt",
        })
    redirects = read_lines(input_path, "redirects.txt")
    if redirects:
        info_notes.append(f"{len(redirects)} redirect response(s) were observed and excluded from findings (see `redirects.txt` in the scan directory).")

findings.sort(key=lambda item: (SEV_ORDER.get(str(item.get("severity", "")).lower(), 5), str(item.get("title", ""))))

lines = []
lines.append(f"# Bug Bounty Report — {target}")
lines.append("")
lines.append(f"**Target:** {target} (and subdomains)")
if program:
    lines.append(f"**Program:** {program}")
if platform:
    lines.append(f"**Platform:** {platform}")
lines.append(f"**Date:** {date}")
if reporter:
    lines.append(f"**Prepared by:** {reporter}")
lines.append("")
lines.append("> **Internal triage draft — not submission-ready.**")
lines.append("> Automated findings are unverified. Many programs (including Anthropic's) reject AI-generated")
lines.append("> or auto-scanner reports; manually validate every finding and include a working PoC before submitting.")
lines.append("")
lines.append("---")
lines.append("")
lines.append("## Summary")
lines.append("")

if findings:
    counts = {}
    for finding in findings:
        sev = str(finding.get("severity") or "Info").strip().capitalize() or "Info"
        counts[sev] = counts.get(sev, 0) + 1
    for sev in sorted(counts, key=lambda value: SEV_ORDER.get(value.lower(), 5)):
        lines.append(f"- **{sev}:** {counts[sev]}")
    if mode == "json":
        lines.append(f"- **Source:** `{os.path.basename(input_path)}`")
    else:
        lines.append(f"- **Source:** raw scan output in `{input_path}`")
    lines.append("")
else:
    lines.append("- No findings were recorded in the available scan data.")
    lines.append("")

for note in info_notes:
    lines.append(f"- {note}")
if info_notes:
    lines.append("")

if findings:
    lines.append("---")
    lines.append("")

for index, finding in enumerate(findings, 1):
    lines.append(f"## Finding {index}: {finding['title']}")
    lines.append("")
    lines.append(f"**Severity:** {finding.get('severity') or 'Info'}")
    cvss = finding.get("cvss")
    vector = finding.get("cvss_vector")
    if cvss not in (None, ""):
        cvss_text = f"{cvss}"
        if vector:
            cvss_text += f" ({vector})"
        lines.append(f"**CVSS:** {cvss_text}")
    elif vector:
        lines.append(f"**CVSS:** {vector}")
    if finding.get("cwe"):
        lines.append(f"**CWE:** {finding['cwe']}")
    if finding.get("url"):
        lines.append(f"**URL:** {finding['url']}")
    if finding.get("status"):
        lines.append(f"**Lifecycle status:** {finding['status']}")
    verified = finding.get("verified")
    if isinstance(verified, bool):
        lines.append(f"**Marked verified:** {'yes' if verified else 'no'}")
    lines.append("")

    description = as_text(finding.get("description"))
    if description:
        lines.append("### Description")
        lines.append("")
        lines.append(description)
        lines.append("")

    steps = finding.get("steps")
    if isinstance(steps, list) and steps:
        lines.append("### Steps to Reproduce")
        lines.append("")
        for step_num, step in enumerate(steps, 1):
            lines.append(f"{step_num}. {as_text(step)}")
        lines.append("")
    elif isinstance(steps, str) and steps.strip():
        lines.append("### Steps to Reproduce")
        lines.append("")
        lines.append(steps.strip())
        lines.append("")

    impact = as_text(finding.get("impact"))
    if impact:
        lines.append("### Impact")
        lines.append("")
        lines.append(impact)
        lines.append("")

    evidence = as_text(finding.get("evidence"))
    if evidence:
        lines.append("### Evidence")
        lines.append("")
        lines.append(code_fence(evidence))
        lines.append("")

    poc = as_text(finding.get("poc")).strip()
    if poc:
        lines.append("### Proof of Concept")
        lines.append("")
        lines.append(code_fence(poc))
        lines.append("")

    recommendation = as_text(finding.get("recommendation"))
    if recommendation:
        lines.append("### Recommendation")
        lines.append("")
        lines.append(recommendation)
        lines.append("")

    lines.append("---")
    lines.append("")

while lines and lines[-1] in ("", "---"):
    lines.pop()
lines.append("")

with open(out_path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(lines))

print(f"Findings documented: {len(findings)}")
PY
STATUS=$?
if [ "$STATUS" -ne 0 ] || [ ! -s "$REPORT_FILE" ]; then
    echo "ERROR: report generation failed" >&2
    exit 1
fi

echo ""
echo "=== REPORT COMPLETE ==="
echo "Report: $REPORT_FILE"
echo ""
echo "Next steps:"
echo "  1. Review the report manually (internal triage draft, not submission-ready)"
echo "  2. Verify each finding manually with curl/browser"
echo "  3. Write a working PoC for confirmed vulnerabilities"
echo "  4. Submit manually through the program's platform"
