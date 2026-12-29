# commands/update.sh - `cpm update` argument parsing + dispatch.

cmd_update_usage() {
    cat <<'EOF'
Update package indexes (wraps xbps-install -S)

Usage: cpm update [OPTIONS]

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_update() {
    _after_dd=0
    _total=$#; _i=0
    while [ "$_i" -lt "$_total" ]; do
        _a=$1; shift; _i=$((_i + 1))
        if [ "$_after_dd" = 1 ]; then
            printf "error: unexpected argument '%s' found\n\nUsage: cpm update [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
            return 2
        fi
        case "$_a" in
            --) _after_dd=1 ;;
            --no-banner) NO_BANNER=1 ;;
            -h|--help) cmd_update_usage; return 0 ;;
            -*)
                printf "error: unrecognized option '%s'\n\nUsage: cpm update [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2 ;;
            *)
                printf "error: unexpected argument '%s' found\n\nUsage: cpm update [OPTIONS]\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2 ;;
        esac
    done
    pkg_update
    return $?
}
