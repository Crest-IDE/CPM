# commands/list.sh - `cpm list` argument parsing + dispatch.

cmd_list_usage() {
    cat <<'EOF'
List installed packages (wraps xbps-query -l)

Usage: cpm list [OPTIONS]

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_list() {
    _after_dd=0
    _total=$#; _i=0
    while [ "$_i" -lt "$_total" ]; do
        _a=$1; shift; _i=$((_i + 1))
        if [ "$_after_dd" = 1 ]; then
            printf "error: unexpected argument '%s' found\n\nUsage: cpm list [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
            return 2
        fi
        case "$_a" in
            --) _after_dd=1 ;;
            --no-banner) NO_BANNER=1 ;;
            -h|--help) cmd_list_usage; return 0 ;;
            -*)
                printf "error: unrecognized option '%s'\n\nUsage: cpm list [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2 ;;
            *)
                printf "error: unexpected argument '%s' found\n\nUsage: cpm list [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2 ;;
        esac
    done
    pkg_list
    return $?
}
