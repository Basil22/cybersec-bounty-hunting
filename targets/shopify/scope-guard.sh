#!/usr/bin/env bash
# Shared target scope allowlist guard for bug bounty runner scripts.
#
# Source this file, load the allowlist, and resolve roots before any scan:
#   SCOPE_FILE="${SCOPE_DOMAINS_FILE:-$OUTPUT_DIR/scope-domains.txt}"
#   scope_load_allowlist "$SCOPE_FILE" || exit 1
#   scope_resolve_roots "$@" || exit $?
#   ROOTS=("${RESOLVED_ROOTS[@]}")
#
# Allowlist file syntax, one entry per line (`#` starts a comment):
#   example.com       allow example.com and all of its subdomains
#   *.example.com     allow subdomains of example.com only (not the apex)
#   =www.example.com  allow exactly www.example.com
#   !pattern          deny matching host(s); may be combined with = or *.
#                     e.g. `!cdn.example.com` or `!*.email.example.com`
#
# Deny rules take precedence over allow rules. Plain root entries retain the
# original behaviour: a target equals an allowed root or is a subdomain of one
# (never a suffix trick such as `notexample.com`).

SCOPE_DOMAIN_RE='^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$'

SCOPE_ALLOW=()
SCOPE_DENY=()
SCOPE_ROOTS=()
SCOPE_PATTERN_KIND=""
SCOPE_PATTERN_DOMAIN=""

scope_normalize_domain() {
    printf '%s' "${1:-}" | tr -d '\r' | tr '[:upper:]' '[:lower:]' \
        | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/\.$//'
}

scope_trim() {
    printf '%s' "${1:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'
}

scope_array_add_unique() {
    local array_name="$1" value="$2" item
    local -n target_array="$array_name"
    for item in "${target_array[@]}"; do
        if [ "$item" = "$value" ]; then
            return 0
        fi
    done
    target_array+=("$value")
}

# Sets SCOPE_PATTERN_KIND (root|wild|exact) and SCOPE_PATTERN_DOMAIN.
scope_parse_pattern() {
    local raw kind domain
    raw="$(scope_trim "${1:-}")"
    raw="${raw%$'\r'}"
    case "$raw" in
        '='*) kind="exact"; domain="${raw#=}" ;;
        '*.'*) kind="wild"; domain="${raw#*.}" ;;
        *) kind="root"; domain="$raw" ;;
    esac
    domain="$(scope_normalize_domain "$domain")"
    if [[ ! "$domain" =~ $SCOPE_DOMAIN_RE ]]; then
        return 1
    fi
    SCOPE_PATTERN_KIND="$kind"
    SCOPE_PATTERN_DOMAIN="$domain"
    return 0
}

scope_pattern_matches() {
    local kind="$1" base="$2" domain="$3"
    case "$kind" in
        root)
            [ "$domain" = "$base" ] || [[ "$domain" == *."$base" ]]
            ;;
        wild)
            [[ "$domain" == *."$base" ]]
            ;;
        exact)
            [ "$domain" = "$base" ]
            ;;
        *)
            return 1
            ;;
    esac
}

# Populates SCOPE_ALLOW, SCOPE_DENY, and SCOPE_ROOTS from an allowlist file.
scope_load_allowlist() {
    local scope_file="${1:-}" line raw is_deny entry_key kind domain
    SCOPE_ALLOW=()
    SCOPE_DENY=()
    SCOPE_ROOTS=()

    if [ -z "$scope_file" ] || [ ! -f "$scope_file" ]; then
        echo "ERROR: scope allowlist not found: ${scope_file:-<empty>}" >&2
        echo "       Create it with allowed root domains (one per line) before running." >&2
        return 1
    fi

    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%%#*}"
        line="${line%$'\r'}"
        raw="$(scope_trim "$line")"
        [ -z "$raw" ] && continue

        is_deny=0
        if [[ "$raw" == '!'* ]]; then
            is_deny=1
            raw="$(scope_trim "${raw#!}")"
        fi
        if [ -z "$raw" ] || ! scope_parse_pattern "$raw"; then
            echo "ERROR: invalid scope pattern '$line' in $scope_file" >&2
            return 1
        fi

        kind="$SCOPE_PATTERN_KIND"
        domain="$SCOPE_PATTERN_DOMAIN"
        entry_key="$kind:$domain"
        if [ "$is_deny" -eq 1 ]; then
            scope_array_add_unique SCOPE_DENY "$entry_key"
        else
            scope_array_add_unique SCOPE_ALLOW "$entry_key"
            scope_array_add_unique SCOPE_ROOTS "$domain"
        fi
    done < "$scope_file"

    if [ "${#SCOPE_ALLOW[@]}" -eq 0 ]; then
        echo "ERROR: scope allowlist is empty: $scope_file" >&2
        return 1
    fi
    return 0
}

# Returns 0 when a domain is allowed by an allow pattern and not denied.
scope_domain_in_scope() {
    local domain entry kind base matched=0
    domain="$(scope_normalize_domain "${1:-}")"
    [[ "$domain" =~ $SCOPE_DOMAIN_RE ]] || return 1
    if [ "${#SCOPE_ALLOW[@]}" -eq 0 ]; then
        return 1
    fi

    for entry in "${SCOPE_ALLOW[@]}"; do
        kind="${entry%%:*}"
        base="${entry#*:}"
        if scope_pattern_matches "$kind" "$base" "$domain"; then
            matched=1
            break
        fi
    done
    [ "$matched" -eq 1 ] || return 1

    for entry in "${SCOPE_DENY[@]}"; do
        kind="${entry%%:*}"
        base="${entry#*:}"
        if scope_pattern_matches "$kind" "$base" "$domain"; then
            return 1
        fi
    done
    return 0
}

# Resolves optional requested roots (or all allowlist base roots when no args
# were given) into the global RESOLVED_ROOTS array. Rejects out-of-scope targets.
# A configured base root may be passed explicitly even when only its subdomains
# (via `*.domain`) are allowed; apex URLs/domains are still filtered out later.
scope_resolve_roots() {
    local -a requested=("$@") unique=()
    local root domain base existing dup in_scope configured_root
    RESOLVED_ROOTS=()

    if [ "${#requested[@]}" -eq 0 ]; then
        RESOLVED_ROOTS=("${SCOPE_ROOTS[@]}")
        return 0
    fi

    for root in "${requested[@]}"; do
        domain="$(scope_normalize_domain "$root")"
        in_scope=0
        if scope_domain_in_scope "$domain"; then
            in_scope=1
        else
            for base in "${SCOPE_ROOTS[@]}"; do
                if [ "$domain" = "$base" ]; then
                    in_scope=1
                    break
                fi
            done
        fi
        if [ "$in_scope" -ne 1 ]; then
            echo "ERROR: '$root' is out of scope (allowed patterns: ${SCOPE_ALLOW[*]}; see ${SCOPE_FILE:-scope allowlist})" >&2
            return 2
        fi
        dup=0
        for existing in "${unique[@]}"; do
            if [ "$existing" = "$domain" ]; then
                dup=1
                break
            fi
        done
        [ "$dup" -eq 0 ] && unique+=("$domain")
    done
    RESOLVED_ROOTS=("${unique[@]}")
    return 0
}

# Filters a line-oriented domain file to normalized, deduplicated in-scope names.
scope_filter_file_in_scope() {
    local input="$1" output="$2" line normalized
    : > "$output"
    [ -f "$input" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        normalized="$(scope_normalize_domain "$line")"
        [ -z "$normalized" ] && continue
        [[ "$normalized" =~ $SCOPE_DOMAIN_RE ]] || continue
        if scope_domain_in_scope "$normalized"; then
            printf '%s\n' "$normalized" >> "$output"
        fi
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
