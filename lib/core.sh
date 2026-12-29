# core.sh - paths, temp workspace and small POSIX string utilities.
# Sourced by bin/cpm. No bashisms: runs under dash, bash and other POSIX shells.

# Tab character for TSV handling (command substitution keeps it: only
# trailing newlines are stripped).
TAB=$(printf '\t')

_cpm_tmp_init() {
    if [ -n "${CPM_TMP_WORK:-}" ] && [ -d "$CPM_TMP_WORK" ]; then
        return 0
    fi
    CPM_TMP_WORK="${TMPDIR:-/tmp}/cpm.$$"
    if ! mkdir -p -- "$CPM_TMP_WORK" 2>/dev/null; then
        printf '%s\n' "cpm: cannot create temporary directory: $CPM_TMP_WORK" >&2
        return 1
    fi
    CPM_TMP_OUT="$CPM_TMP_WORK/out"
    CPM_TMP_ERR="$CPM_TMP_WORK/err"
    CPM_TMP_TSV="$CPM_TMP_WORK/rows.tsv"
}

_cpm_tmp_cleanup() {
    if [ -n "${CPM_TMP_WORK:-}" ] && [ -d "$CPM_TMP_WORK" ]; then
        rm -rf -- "$CPM_TMP_WORK"
    fi
}

# util_trim <string> -> TRIMMED (leading/trailing spaces and tabs removed)
util_trim() {
    TRIMMED=$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
}

# util_lower <string> -> LOWERED
util_lower() {
    LOWERED=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
}

# util_trim_lower <string> -> TRIMMED_LOWER (matches Rust trim().to_lowercase())
util_trim_lower() {
    util_lower "$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    TRIMMED_LOWER=$LOWERED
}

# util_parse_bool <string> -> BOOL_RESULT (true/false) ; returns 1 if invalid.
# Accepts the same values as the Rust implementation.
util_parse_bool() {
    util_trim_lower "$1"
    case "$TRIMMED_LOWER" in
        true|1|yes|on) BOOL_RESULT=true ;;
        false|0|no|off) BOOL_RESULT=false ;;
        *) BOOL_RESULT=""; return 1 ;;
    esac
    return 0
}

# util_file_nonspace <file> -> returns 0 if file has any non-whitespace byte.
util_file_nonspace() {
    [ -f "$1" ] || return 1
    awk '{ if ($0 ~ /[^[:space:]]/) found=1 } END { exit(found ? 0 : 1) }' "$1"
}

# util_file_trimmed <file> -> FILE_TRIMMED (whole content, trailing newlines
# removed by command substitution; leading/trailing newlines at the very
# edges are preserved except trailing ones).
util_file_trimmed() {
    if [ -f "$1" ]; then
        FILE_TRIMMED=$(cat -- "$1")
    else
        FILE_TRIMMED=""
    fi
}

# util_sanitize_field <string> -> SANITIZED (tabs/newlines become spaces,
# so the value is safe to embed in one TSV column / one output line).
util_sanitize_field() {
    SANITIZED=$(printf '%s' "$1" | tr '\t\r\n' '   ')
}

# json_escape <string> -> JSON_ESCAPED (contents only, quotes not included).
# Handles backslash, quote and the common control characters. Other control
# characters below 0x20 are passed through raw (documented limitation).
json_escape() {
    JSON_ESCAPED=$(printf '%s' "$1" | awk '
        {
            out = ""
            for (i = 1; i <= length($0); i++) {
                c = substr($0, i, 1)
                if (c == "\\") out = out "\\\\"
                else if (c == "\"") out = out "\\\""
                else if (c == "\n") out = out "\\n"
                else if (c == "\r") out = out "\\r"
                else if (c == "\t") out = out "\\t"
                else out = out c
            }
            printf "%s", out
        }')
}

# cpm_home -> CPM_HOME ($HOME, or /root when unset/empty; mirrors Rust).
cpm_home() {
    if [ -n "${HOME:-}" ]; then
        CPM_HOME=$HOME
    else
        CPM_HOME=/root
    fi
}
