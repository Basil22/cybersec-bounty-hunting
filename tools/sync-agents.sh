#!/usr/bin/env bash
# Generate OpenCode Markdown agents from canonical role prompts and install
# copies for OpenCode and Hermes.
#
# Usage:
#   bash tools/sync-agents.sh              # generate repo agents + install copies
#   bash tools/sync-agents.sh --repo-only  # only regenerate .opencode/agents/*.md
#
# Environment overrides:
#   OPENCODE_AGENTS_DIR  Global OpenCode agents dir (default: ~/.config/opencode/agents)
#   HERMES_SKILLS_DIR    Hermes bugbounty skills dir (default: ~/.hermes/skills/bugbounty)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CANON="$ROOT/skills/bugbounty"
REPO_AGENTS="$ROOT/.opencode/agents"
OPENCODE_AGENTS_DIR="${OPENCODE_AGENTS_DIR:-$HOME/.config/opencode/agents}"
HERMES_SKILLS_DIR="${HERMES_SKILLS_DIR:-$HOME/.hermes/skills/bugbounty}"

INSTALL=1
if [ "${1:-}" = "--repo-only" ]; then
    INSTALL=0
elif [ $# -gt 0 ]; then
    echo "Usage: bash tools/sync-agents.sh [--repo-only]" >&2
    exit 2
fi

mkdir -p "$REPO_AGENTS"

write_agent() {
    local name="$1" role="$2" description="$3" mode="$4" color="$5"
    local role_file="$CANON/$role"
    local out="$REPO_AGENTS/$name.md"
    if [ ! -f "$role_file" ]; then
        echo "ERROR: canonical role prompt not found: $role_file" >&2
        exit 1
    fi
    {
        printf -- '---\n'
        printf 'description: "%s"\n' "$description"
        printf 'mode: "%s"\n' "$mode"
        printf 'color: "%s"\n' "$color"
        printf 'permissions:\n'
        cat
        printf -- '---\n'
        cat "$role_file"
    } > "$out"
}

write_agent bounty-lead MAIN_AGENT.md \
    "Lead bug bounty orchestrator: scope gate, delegation, approvals, and finding lifecycle. Never submits." \
    primary "#e11d48" <<'YAML'
  - action: "*"
    resource: "*"
    effect: deny
  - action: read
    resource: "*"
    effect: allow
  - action: read
    resource: "*.env"
    effect: ask
  - action: read
    resource: "*.env.*"
    effect: ask
  - action: read
    resource: "*.env.example"
    effect: allow
  - action: glob
    resource: "*"
    effect: allow
  - action: grep
    resource: "*"
    effect: allow
  - action: question
    resource: "*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/**"
    effect: allow
  - action: subagent
    resource: "*"
    effect: deny
  - action: subagent
    resource: "recon-scout"
    effect: allow
  - action: subagent
    resource: "vuln-analyzer"
    effect: allow
  - action: subagent
    resource: "finding-validator"
    effect: allow
  - action: subagent
    resource: "monitor-watcher"
    effect: allow
  - action: subagent
    resource: "report-writer"
    effect: allow
  - action: edit
    resource: "*"
    effect: ask
  - action: shell
    resource: "*"
    effect: ask
  - action: shell
    resource: "*hackerone*"
    effect: deny
  - action: shell
    resource: "*rm -rf*"
    effect: deny
YAML

write_agent recon-scout SCANNER.md \
    "Recon Scout: passive subdomain/CT enumeration (auto); full active recon after approval. Scope-guarded." \
    subagent "#0ea5e9" <<'YAML'
  - action: "*"
    resource: "*"
    effect: deny
  - action: read
    resource: "*"
    effect: allow
  - action: read
    resource: "*.env"
    effect: ask
  - action: read
    resource: "*.env.*"
    effect: ask
  - action: read
    resource: "*.env.example"
    effect: allow
  - action: glob
    resource: "*"
    effect: allow
  - action: grep
    resource: "*"
    effect: allow
  - action: question
    resource: "*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/**"
    effect: allow
  - action: subagent
    resource: "*"
    effect: deny
  - action: edit
    resource: "*"
    effect: deny
  - action: shell
    resource: "*"
    effect: ask
  - action: shell
    resource: "*run-recon.sh --passive*"
    effect: allow
  - action: shell
    resource: "*hackerone*"
    effect: deny
  - action: shell
    resource: "*rm -rf*"
    effect: deny
YAML

write_agent vuln-analyzer ANALYZER.md \
    "Vulnerability Analyzer: nuclei and baseline-aware manual checks after approval; produces unverified candidate leads." \
    subagent "#f59e0b" <<'YAML'
  - action: "*"
    resource: "*"
    effect: deny
  - action: read
    resource: "*"
    effect: allow
  - action: read
    resource: "*.env"
    effect: ask
  - action: read
    resource: "*.env.*"
    effect: ask
  - action: read
    resource: "*.env.example"
    effect: allow
  - action: glob
    resource: "*"
    effect: allow
  - action: grep
    resource: "*"
    effect: allow
  - action: question
    resource: "*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/**"
    effect: allow
  - action: subagent
    resource: "*"
    effect: deny
  - action: edit
    resource: "*"
    effect: deny
  - action: edit
    resource: "vulns/*"
    effect: allow
  - action: edit
    resource: "targets/anthropic/vulns/*"
    effect: allow
  - action: edit
    resource: "~/bugbounty/targets/anthropic/vulns/*"
    effect: allow
  - action: edit
    resource: "~/bugbounty/targets/anthropic/vulns/**"
    effect: allow
  - action: shell
    resource: "*"
    effect: ask
  - action: shell
    resource: "*hackerone*"
    effect: deny
  - action: shell
    resource: "*rm -rf*"
    effect: deny
YAML

write_agent finding-validator VALIDATOR.md \
    "Finding Validator / PoC: approved manual reproduction and minimal safe PoC; records evidence in vulns only. Never submits." \
    subagent "#8b5cf6" <<'YAML'
  - action: "*"
    resource: "*"
    effect: deny
  - action: read
    resource: "*"
    effect: allow
  - action: read
    resource: "*.env"
    effect: ask
  - action: read
    resource: "*.env.*"
    effect: ask
  - action: read
    resource: "*.env.example"
    effect: allow
  - action: glob
    resource: "*"
    effect: allow
  - action: grep
    resource: "*"
    effect: allow
  - action: question
    resource: "*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/**"
    effect: allow
  - action: subagent
    resource: "*"
    effect: deny
  - action: edit
    resource: "*"
    effect: deny
  - action: edit
    resource: "vulns/*"
    effect: allow
  - action: edit
    resource: "targets/anthropic/vulns/*"
    effect: allow
  - action: edit
    resource: "~/bugbounty/targets/anthropic/vulns/*"
    effect: allow
  - action: edit
    resource: "~/bugbounty/targets/anthropic/vulns/**"
    effect: allow
  - action: shell
    resource: "*"
    effect: ask
  - action: shell
    resource: "*hackerone*"
    effect: deny
  - action: shell
    resource: "*rm -rf*"
    effect: deny
YAML

write_agent monitor-watcher MONITOR.md \
    "Monitor Watcher: passive CT, NVD CVE, and DNS monitoring across all scope roots; alerts and state dedupe." \
    subagent "#10b981" <<'YAML'
  - action: "*"
    resource: "*"
    effect: deny
  - action: read
    resource: "*"
    effect: allow
  - action: read
    resource: "*.env"
    effect: ask
  - action: read
    resource: "*.env.*"
    effect: ask
  - action: read
    resource: "*.env.example"
    effect: allow
  - action: glob
    resource: "*"
    effect: allow
  - action: grep
    resource: "*"
    effect: allow
  - action: question
    resource: "*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/**"
    effect: allow
  - action: subagent
    resource: "*"
    effect: deny
  - action: edit
    resource: "*"
    effect: deny
  - action: shell
    resource: "*"
    effect: ask
  - action: shell
    resource: "*run-monitor.sh*"
    effect: allow
  - action: shell
    resource: "*hackerone*"
    effect: deny
  - action: shell
    resource: "*rm -rf*"
    effect: deny
YAML

write_agent report-writer REPORTER.md \
    "Report Writer: internal triage drafts from structured findings; edits reports only, no network or submission." \
    subagent "#64748b" <<'YAML'
  - action: "*"
    resource: "*"
    effect: deny
  - action: read
    resource: "*"
    effect: allow
  - action: read
    resource: "*.env"
    effect: ask
  - action: read
    resource: "*.env.*"
    effect: ask
  - action: read
    resource: "*.env.example"
    effect: allow
  - action: glob
    resource: "*"
    effect: allow
  - action: grep
    resource: "*"
    effect: allow
  - action: question
    resource: "*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/*"
    effect: allow
  - action: external_directory
    resource: "~/bugbounty/targets/anthropic/**"
    effect: allow
  - action: subagent
    resource: "*"
    effect: deny
  - action: edit
    resource: "*"
    effect: deny
  - action: edit
    resource: "reports/*"
    effect: allow
  - action: edit
    resource: "targets/anthropic/reports/*"
    effect: allow
  - action: edit
    resource: "~/bugbounty/targets/anthropic/reports/*"
    effect: allow
  - action: edit
    resource: "~/bugbounty/targets/anthropic/reports/**"
    effect: allow
  - action: shell
    resource: "*"
    effect: ask
  - action: shell
    resource: "*run-reporter.sh*"
    effect: allow
  - action: shell
    resource: "*curl *"
    effect: deny
  - action: shell
    resource: "*wget *"
    effect: deny
  - action: shell
    resource: "*hackerone*"
    effect: deny
  - action: shell
    resource: "*rm -rf*"
    effect: deny
YAML

echo "Generated OpenCode agents in $REPO_AGENTS"

if [ "$INSTALL" -eq 1 ]; then
    mkdir -p "$OPENCODE_AGENTS_DIR" "$HERMES_SKILLS_DIR/templates"
    cp "$REPO_AGENTS"/*.md "$OPENCODE_AGENTS_DIR/"
    cp "$CANON"/*.md "$HERMES_SKILLS_DIR/"
    cp "$CANON"/templates/*.md "$HERMES_SKILLS_DIR/templates/"
    echo "Installed OpenCode agents in $OPENCODE_AGENTS_DIR"
    echo "Synced Hermes role prompts/templates in $HERMES_SKILLS_DIR"
fi
