# backend.sh - XBPS backend detection, execution wrappers and the single
# centralized parser for XBPS output (package-version split + dry-run).
#
# Detection order is identical to the Rust implementation:
#   1. native `xbps-install` in PATH
#   2. ~/login-void.sh (Termux -> Void rootfs wrapper, called as
#      `sh <script> -c "<tool> <args...>"` with safely escaped args)
#   3. `proot-distro login void -- <tool> <args...>`
# Arguments are always passed as separate words; no eval is used anywhere
# in this code (the login-void interface itself requires one escaped
# command string, which is built with shell_escape below).

BACKEND_KIND=""
BACKEND_SCRIPT=""

backend_detect() {
    if command -v xbps-install >/dev/null 2>&1; then
        BACKEND_KIND=native
        BACKEND_SCRIPT=""
        return 0
    fi
    if [ -n "${HOME:-}" ] && [ -f "$HOME/login-void.sh" ]; then
        BACKEND_KIND=login
        BACKEND_SCRIPT="$HOME/login-void.sh"
        return 0
    fi
    if command -v proot-distro >/dev/null 2>&1; then
        BACKEND_KIND=proot
        BACKEND_SCRIPT=void
        return 0
    fi
    print_error "Neither 'xbps-install', '~/login-void.sh', nor 'proot-distro' found! Ensure you are in Void Linux or have Void rootfs configured."
    return 1
}

# shell_escape <arg> -> SHELL_ESCAPED
# Identical rules to Rust: safe chars [A-Za-z0-9._/:+=-] pass through,
# everything else is single-quoted with '\'' escapes.
shell_escape() {
    case "$1" in
        "") SHELL_ESCAPED="''" ;;
        *[!A-Za-z0-9_./:+=-]*)
            _se_out=""
            _se_rest=$1
            while [ -n "$_se_rest" ]; do
                _se_tail=${_se_rest#?}
                if [ "$_se_tail" = "$_se_rest" ]; then
                    _se_ch=$_se_rest
                else
                    _se_ch=${_se_rest%"$_se_tail"}
                fi
                case "$_se_ch" in
                    "'") _se_out="$_se_out'\\''" ;;
                    *) _se_out="$_se_out$_se_ch" ;;
                esac
                _se_rest=$_se_tail
            done
            SHELL_ESCAPED="'$_se_out'"
            ;;
        *) SHELL_ESCAPED=$1 ;;
    esac
}

# _backend_login_cmd <tool> <args...> -> BACKEND_LOGIN_CMD (one string)
_backend_login_cmd() {
    _lc_tool=$1; shift
    BACKEND_LOGIN_CMD=$_lc_tool
    for _a in "$@"; do
        shell_escape "$_a"
        BACKEND_LOGIN_CMD="$BACKEND_LOGIN_CMD $SHELL_ESCAPED"
    done
}

# backend_run_output <tool> <out-file> <err-file> <args...>
# Captures stdout/stderr separately; stdin is /dev/null (like Rust
# Command::output). Returns the command exit status.
backend_run_output() {
    _tool=$1; _out=$2; _err=$3; shift 3
    case "$BACKEND_KIND" in
        native)
            "$_tool" "$@" >"$_out" 2>"$_err" </dev/null
            return $?
            ;;
        login)
            _backend_login_cmd "$_tool" "$@"
            sh "$BACKEND_SCRIPT" -c "$BACKEND_LOGIN_CMD" >"$_out" 2>"$_err" </dev/null
            return $?
            ;;
        proot)
            proot-distro login "$BACKEND_SCRIPT" -- "$_tool" "$@" >"$_out" 2>"$_err" </dev/null
            return $?
            ;;
        *)
            print_error "No XBPS backend detected."
            return 1
            ;;
    esac
}

# backend_run_interactive <tool> <args...>
# Inherits stdin/stdout/stderr. Returns the command exit status.
backend_run_interactive() {
    _tool=$1; shift
    case "$BACKEND_KIND" in
        native)
            "$_tool" "$@"
            return $?
            ;;
        login)
            _backend_login_cmd "$_tool" "$@"
            sh "$BACKEND_SCRIPT" -c "$BACKEND_LOGIN_CMD"
            return $?
            ;;
        proot)
            proot-distro login "$BACKEND_SCRIPT" -- "$_tool" "$@"
            return $?
            ;;
        *)
            print_error "No XBPS backend detected."
            return 1
            ;;
    esac
}

# split_pkg_version <pkgver> -> PKG_NAME, PKG_VERSION
# Same rule as Rust: split at the last '-' that is followed by a digit;
# otherwise (whole string, "unknown").
split_pkg_version() {
    _spv=$(printf '%s' "$1" | awk '
        {
            s = $0; n = length(s); name = s; ver = "unknown"
            for (i = n; i >= 2; i--) {
                if (substr(s, i - 1, 1) == "-" && substr(s, i, 1) ~ /[0-9]/) {
                    name = substr(s, 1, i - 2); ver = substr(s, i); break
                }
            }
            printf "%s\t%s", name, ver
        }')
    PKG_NAME=${_spv%%"$TAB"*}
    PKG_VERSION=${_spv#*"$TAB"}
}

# parse_xbps_dry_run <in-file> <out-tsv>
# Input lines:  <pkgver> <action> <arch> <repo> <installed> <download>
# Output TSV:   name <TAB> version <TAB> action <TAB> installed <TAB> download
# Non-numeric sizes become 0 (Rust: .parse::<u64>().unwrap_or(0)).
parse_xbps_dry_run() {
    awk '
        function splitpv(s,   n, i, nm, vr) {
            n = length(s); nm = s; vr = "unknown"
            for (i = n; i >= 2; i--) {
                if (substr(s, i - 1, 1) == "-" && substr(s, i, 1) ~ /[0-9]/) {
                    nm = substr(s, 1, i - 2); vr = substr(s, i); break
                }
            }
            _nm = nm; _vr = vr
        }
        NF >= 2 {
            splitpv($1)
            inst = ($5 ~ /^[0-9]+$/) ? $5 : 0
            dl = ($6 ~ /^[0-9]+$/) ? $6 : 0
            printf "%s\t%s\t%s\t%s\t%s\n", _nm, _vr, $2, inst, dl
        }
    ' "$1" > "$2"
}
