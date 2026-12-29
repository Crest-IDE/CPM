# commands/upgrade.sh - `cpm upgrade` argument parsing + dispatch.

cmd_upgrade_usage() {
    cat <<'EOF'
Upgrade installed packages (wraps xbps-install -u)

Usage: cpm upgrade [OPTIONS]

Options:
  -s, --simulate  Simulate upgrade without making changes
  -y, --yes       Automatic yes to prompts
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_upgrade() {
    PKG_SIMULATE=false
    _yes=false
    _after_dd=0
    _total=$#; _i=0
    while [ "$_i" -lt "$_total" ]; do
        _a=$1; shift; _i=$((_i + 1))
        if [ "$_after_dd" = 1 ]; then
            printf "error: unexpected argument '%s' found\n\nUsage: cpm upgrade [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
            return 2
        fi
        case "$_a" in
            --) _after_dd=1 ;;
            --no-banner) NO_BANNER=1 ;;
            -h|--help) cmd_upgrade_usage; return 0 ;;
            --simulate) PKG_SIMULATE=true ;;
            --yes) _yes=true ;;
            --simulate=*|--yes=*|--no-banner=*)
                printf 'error: unexpected value for option %s\n\nUsage: cpm upgrade [OPTIONS]\n' "${_a%%=*}" >&2
                return 2 ;;
            --*)
                printf "error: unrecognized option '%s'\n\nUsage: cpm upgrade [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2 ;;
            -?*)
                _rest=${_a#-}
                while [ -n "$_rest" ]; do
                    _tail=${_rest#?}
                    if [ "$_tail" = "$_rest" ]; then _ch=$_rest; else _ch=${_rest%"$_tail"}; fi
                    case "$_ch" in
                        s) PKG_SIMULATE=true ;;
                        y) _yes=true ;;
                        h) cmd_upgrade_usage; return 0 ;;
                        *)
                            printf "error: unrecognized option '-%s' for 'cpm upgrade'\n\nUsage: cpm upgrade [OPTIONS]\n\nFor more information, try '--help'.\n" "$_ch" >&2
                            return 2 ;;
                    esac
                    _rest=$_tail
                done
                ;;
            *)
                printf "error: unexpected argument '%s' found\n\nUsage: cpm upgrade [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2 ;;
        esac
    done
    if [ "$_yes" = true ] || [ "$CFG_AUTO_YES" = true ]; then
        PKG_AUTO_YES=true
    else
        PKG_AUTO_YES=false
    fi
    pkg_upgrade
    return $?
}
