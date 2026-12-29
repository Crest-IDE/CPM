# commands/ext.sh - `cpm ext <list|new|remove>` dispatch.
# Extension commands never require an XBPS backend (bug fix vs Rust,
# packed into the same CLI contract).

cmd_ext_usage() {
    cat <<'EOF'
Manage Crest-IDE extensions

Usage: cpm ext <COMMAND>

Commands:
  list    List installed Crest-IDE extensions
  new     Scaffold a new Crest-IDE extension template
  remove  Remove an installed Crest-IDE extension
  help    Print this message or the help of the given subcommand(s)

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_ext_list_usage() {
    cat <<'EOF'
List installed Crest-IDE extensions

Usage: cpm ext list [OPTIONS]

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_ext_new_usage() {
    cat <<'EOF'
Scaffold a new Crest-IDE extension template

Usage: cpm ext new [OPTIONS] <ID>

Arguments:
  <ID>  Extension unique identifier (e.g. my-theme, python-tools)

Options:
  -n, --name <NAME>  Optional friendly name
      --no-banner    Suppress banner output
  -h, --help         Print help
EOF
}

cmd_ext_remove_usage() {
    cat <<'EOF'
Remove an installed Crest-IDE extension

Usage: cpm ext remove [OPTIONS] <ID>

Arguments:
  <ID>  Extension identifier to remove

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_ext() {
    while [ $# -gt 0 ] && [ "$1" = "--no-banner" ]; do
        NO_BANNER=1; shift
    done
    if [ $# -eq 0 ]; then
        printf "error: 'cpm ext' requires a subcommand but one was not provided\n\nUsage: cpm ext <COMMAND>\n\nFor more information, try '--help'.\n" >&2
        return 2
    fi
    _sub=$1; shift
    case "$_sub" in
        list)
            _after_dd=0
            _total=$#; _i=0
            while [ "$_i" -lt "$_total" ]; do
                _a=$1; shift; _i=$((_i + 1))
                if [ "$_after_dd" = 1 ]; then
                    printf "error: unexpected argument '%s' found\n\nUsage: cpm ext list [OPTIONS]\n" "$_a" >&2; return 2
                fi
                case "$_a" in
                    --) _after_dd=1 ;;
                    --no-banner) NO_BANNER=1 ;;
                    -h|--help) cmd_ext_list_usage; return 0 ;;
                    -*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm ext list [OPTIONS]\n" "$_a" >&2; return 2 ;;
                    *)
                        printf "error: unexpected argument '%s' found\n\nUsage: cpm ext list [OPTIONS]\n" "$_a" >&2; return 2 ;;
                esac
            done
            ext_list
            return $?
            ;;
        new)
            _id=""; _have=0; _name=""; _after_dd=0
            _total=$#; _i=0
            while [ "$_i" -lt "$_total" ]; do
                _a=$1; shift; _i=$((_i + 1))
                if [ "$_after_dd" = 1 ]; then
                    if [ "$_have" = 1 ]; then
                        printf "error: unexpected argument '%s' found\n\nUsage: cpm ext new [OPTIONS] <ID>\n" "$_a" >&2; return 2
                    fi
                    _id=$_a; _have=1; continue
                fi
                case "$_a" in
                    --) _after_dd=1 ;;
                    --no-banner) NO_BANNER=1 ;;
                    -h|--help) cmd_ext_new_usage; return 0 ;;
                    --name=*) _name=${_a#*=} ;;
                    --name)
                        if [ $# -eq 0 ]; then
                            printf "error: a value is required for '--name <NAME>' but none was supplied\n\nUsage: cpm ext new [OPTIONS] <ID>\n" >&2; return 2
                        fi
                        _name=$1; shift; _i=$((_i + 1)) ;;
                    -n)
                        if [ $# -eq 0 ]; then
                            printf "error: a value is required for '-n <NAME>' but none was supplied\n\nUsage: cpm ext new [OPTIONS] <ID>\n" >&2; return 2
                        fi
                        _name=$1; shift; _i=$((_i + 1)) ;;
                    -n?*) _name=${_a#-n} ;;
                    --*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm ext new [OPTIONS] <ID>\n" "$_a" >&2; return 2 ;;
                    -*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm ext new [OPTIONS] <ID>\n" "$_a" >&2; return 2 ;;
                    *)
                        if [ "$_have" = 1 ]; then
                            printf "error: unexpected argument '%s' found\n\nUsage: cpm ext new [OPTIONS] <ID>\n" "$_a" >&2; return 2
                        fi
                        _id=$_a; _have=1 ;;
                esac
            done
            if [ "$_have" != 1 ]; then
                printf "error: the following required arguments were not provided:\n  <ID>\n\nUsage: cpm ext new [OPTIONS] <ID>\n" >&2
                return 2
            fi
            ext_new "$_id" "$_name"
            return $?
            ;;
        remove)
            _id=""; _have=0; _after_dd=0
            _total=$#; _i=0
            while [ "$_i" -lt "$_total" ]; do
                _a=$1; shift; _i=$((_i + 1))
                if [ "$_after_dd" = 1 ]; then
                    if [ "$_have" = 1 ]; then
                        printf "error: unexpected argument '%s' found\n\nUsage: cpm ext remove [OPTIONS] <ID>\n" "$_a" >&2; return 2
                    fi
                    _id=$_a; _have=1; continue
                fi
                case "$_a" in
                    --) _after_dd=1 ;;
                    --no-banner) NO_BANNER=1 ;;
                    -h|--help) cmd_ext_remove_usage; return 0 ;;
                    -*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm ext remove [OPTIONS] <ID>\n" "$_a" >&2; return 2 ;;
                    *)
                        if [ "$_have" = 1 ]; then
                            printf "error: unexpected argument '%s' found\n\nUsage: cpm ext remove [OPTIONS] <ID>\n" "$_a" >&2; return 2
                        fi
                        _id=$_a; _have=1 ;;
                esac
            done
            if [ "$_have" != 1 ]; then
                printf "error: the following required arguments were not provided:\n  <ID>\n\nUsage: cpm ext remove [OPTIONS] <ID>\n" >&2
                return 2
            fi
            ext_remove "$_id"
            return $?
            ;;
        help)
            if [ $# -eq 0 ]; then cmd_ext_usage; return 0; fi
            case "$1" in
                list) cmd_ext_list_usage ;;
                new) cmd_ext_new_usage ;;
                remove) cmd_ext_remove_usage ;;
                *) printf "error: unrecognized subcommand '%s'\n\nUsage: cpm ext <COMMAND>\n" "$1" >&2; return 2 ;;
            esac
            return 0
            ;;
        -h|--help)
            cmd_ext_usage
            return 0
            ;;
        *)
            printf "error: unrecognized subcommand '%s'\n\nUsage: cpm ext <COMMAND>\n\nFor more information, try '--help'.\n" "$_sub" >&2
            return 2
            ;;
    esac
}
