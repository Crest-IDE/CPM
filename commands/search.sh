# commands/search.sh - `cpm search` argument parsing + dispatch.

cmd_search_usage() {
    cat <<'EOF'
Search for packages with pretty output (wraps xbps-query -Rs)

Usage: cpm search [OPTIONS] <QUERY>

Arguments:
  <QUERY>  Package name or keyword to search

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_search() {
    _query=""
    _have=0
    _after_dd=0
    _total=$#; _i=0
    while [ "$_i" -lt "$_total" ]; do
        _a=$1; shift; _i=$((_i + 1))
        if [ "$_after_dd" = 1 ]; then
            if [ "$_have" = 1 ]; then
                printf "error: unexpected argument '%s' found\n\nUsage: cpm search [OPTIONS] <QUERY>\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2
            fi
            _query=$_a; _have=1
            continue
        fi
        case "$_a" in
            --) _after_dd=1 ;;
            --no-banner) NO_BANNER=1 ;;
            -h|--help) cmd_search_usage; return 0 ;;
            -*)
                printf "error: unrecognized option '%s'\n\nUsage: cpm search [OPTIONS] <QUERY>\n\nFor more information, try '--help'.\n" "$_a" >&2
                return 2 ;;
            *)
                if [ "$_have" = 1 ]; then
                    printf "error: unexpected argument '%s' found\n\nUsage: cpm search [OPTIONS] <QUERY>\n\nFor more information, try '--help'.\n" "$_a" >&2
                    return 2
                fi
                _query=$_a; _have=1 ;;
        esac
    done
    if [ "$_have" != 1 ]; then
        printf "error: the following required arguments were not provided:\n  <QUERY>\n\nUsage: cpm search [OPTIONS] <QUERY>\n\nFor more information, try '--help'.\n" >&2
        return 2
    fi
    pkg_search "$_query"
    return $?
}
