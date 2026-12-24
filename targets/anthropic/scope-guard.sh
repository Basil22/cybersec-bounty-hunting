#!/usr/bin/env bash
# Shared target scope allowlist guard for bug bounty runner scripts.
#
# Source this file, load the allowlist, and resolve roots before any scan:
#   SCOPE_FILE="${SCOPE_DOMAINS_FILE:-$OUTPUT_DIR/scope-domains.txt}"
#   scope_load_allowlist "$SCOPE_FILE" || exit 1
#   scope_resolve_roots "$@" || exit $?
#   ROOTS=("${RESOLVED_ROOTS[@]}")
#
# The allowlist file has one root domain per line. Blank lines and `#` comments
# are ignored. A target is in scope when it equals an allowed root or is a
# subdomain of one (never a suffix trick such as `notexample.com`).

SCOPE_DOMAIN_RE='^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$'

scope_normalize_domain() {
    printf '%s' "${1:-}" | tr -d '\r' | tr '[:upper:]' '[:lower:]' \
        | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/\.$//'
}

# Populates the global SCOPE_ROOTS array from an allowlist file.
scope_load_allowlist() {
    local scope_file="${1:-}"
    local line normalized
    local -a unique=()
    local root existing dup

    SCOPE_ROOTS=()
    if [ -z "$scope_file" ] || [ ! -f "$scope_file" ]; then
        echo "ERROR: scope allowlist not found: ${scope_file:-<empty>}" >&2
        echo "       Create it with allowed root domains (one per line) before running." >&2
        return 1
    fi

    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%%#*}"
        normalized="$(scope_normalize_domain "$line")"
        [ -z "$normalized" ] && continue
        if [[ ! "$normalized" =~ $SCOPE_DOMAIN_RE ]]; then
            echo "ERROR: invalid domain '$normalized' in $scope_file" >&2
            return 1
        fi
        dup=0
        if [ "${#unique[@]}" -gt 0 ]; then
            for existing in "${unique[@]}"; do
                if [ "$existing" = "$normalized" ]; then
                    dup=1
                    break
                fi
            done
        fi
        [ "$dup" -eq 0 ] && unique+=("$normalized")
    done < "$scope_file"

    if [ "${#unique[@]}" -eq 0 ]; then
        echo "ERROR: scope allowlist is empty: $scope_file" >&2
        return 1
    fi
    SCOPE_ROOTS=("${unique[@]}")
}

# Returns 0 when a domain equals an allowed root or is a subdomain of one.
scope_domain_in_scope() {
    local domain root
    domain="$(scope_normalize_domain "${1:-}")"
    [[ "$domain" =~ $SCOPE_DOMAIN_RE ]] || return 1
    if [ "${#SCOPE_ROOTS[@]}" -eq 0 ]; then
        return 1
    fi
    for root in "${SCOPE_ROOTS[@]}"; do
        if [ "$domain" = "$root" ] || [[ "$domain" == *".$root" ]]; then
            return 0
        fi
    done
    return 1
}

# Resolves optional requested roots (or all allowlist roots when no args were
# given) into the global RESOLVED_ROOTS array. Rejects out-of-scope targets.
scope_resolve_roots() {
    local -a requested=("$@")
    local -a unique=()
    local root domain existing dup
    RESOLVED_ROOTS=()

    if [ "${#requested[@]}" -eq 0 ]; then
        RESOLVED_ROOTS=("${SCOPE_ROOTS[@]}")
        return 0
    fi

    for root in "${requested[@]}"; do
        domain="$(scope_normalize_domain "$root")"
        if ! scope_domain_in_scope "$domain"; then
            echo "ERROR: '$root' is out of scope (allowed roots: ${SCOPE_ROOTS[*]}; see ${SCOPE_FILE:-scope allowlist})" >&2
            return 2
        fi
        dup=0
        if [ "${#unique[@]}" -gt 0 ]; then
            for existing in "${unique[@]}"; do
                if [ "$existing" = "$domain" ]; then
                    dup=1
                    break
                fi
            done
        fi
        [ "$dup" -eq 0 ] && unique+=("$domain")
    done
    RESOLVED_ROOTS=("${unique[@]}")
}

# Filters a line-oriented domain file to normalized, deduplicated in-scope names.
scope_filter_file_in_scope() {
    local input="$1" output="$2" line normalized matched root
    : > "$output"
    [ -f "$input" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        normalized="$(scope_normalize_domain "$line")"
        [ -z "$normalized" ] && continue
        [[ "$normalized" =~ $SCOPE_DOMAIN_RE ]] || continue
        matched=0
        if [ "${#SCOPE_ROOTS[@]}" -gt 0 ]; then
            for root in "${SCOPE_ROOTS[@]}"; do
                if [ "$normalized" = "$root" ] || [[ "$normalized" == *".$root" ]]; then
                    matched=1
                    break
                fi
            done
        fi
        [ "$matched" -eq 1 ] && printf '%s\n' "$normalized" >> "$output"
    done < "$input"
}

scope_url_host() {
    printf '%s' "${1:-}" | tr -d '\r' | tr '[:upper:]' '[:lower:]' \
        | sed -E 's#^https?://##; s#^[^/@]*@##; s#[/?\#].*$##; s#:[0-9]+$##; s#\.$##'
}

# Filters a URL file (one URL per line) to hosts that pass the allowlist.
scope_filter_urls_in_scope() {
    local input="$1" output="$2" url host
    : > "$output"
    [ -f "$input" ] || return 0
    while IFS= read -r url || [ -n "$url" ]; do
        url="${url%$'\r'}"
        [ -z "$url" ] && continue
        case "$url" in
            http://*|https://*) ;;
            *) continue ;;
        esac
        host="$(scope_url_host "$url")"
        if scope_domain_in_scope "$host"; then
            printf '%s\n' "$url" >> "$output"
        fi
    done < "$input"
}
