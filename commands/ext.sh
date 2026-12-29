# commands/ext.sh - `cpm ext <list|new|remove>` dispatch.
# Extension commands never require an XBPS backend (bug fix vs Rust,
# packed into the same CLI contract).

cmd_ext_usage() {
    cat <<'EOF'
Manage Crest-IDE extensions

Usage: cpm ext <COMMAND>

Commands:
  list     List installed Crest-IDE extensions
  new      Scaffold a new Crest-IDE extension template
  remove   Remove an installed Crest-IDE extension
  package  Build a deterministic .cpm package from an extension directory
  publish  Build the registry payload and (optionally) submit it via IssueOps
  help     Print this message or the help of the given subcommand(s)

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

cmd_ext_package_usage() {
    cat <<'EOF'
Build a deterministic .cpm package from an extension directory

Usage: cpm ext package [OPTIONS] [DIR]

Arguments:
  [DIR]  Extension directory (or installed extension id; default: .)

Options:
  -o, --out <FILE>  Output .cpm path (default: <id>-<version>.cpm)
      --no-banner   Suppress banner output
  -h, --help        Print help
EOF
}

cmd_ext_publish_usage() {
    cat <<'EOF'
Build the registry payload and (optionally) submit it via IssueOps

Usage: cpm ext publish [OPTIONS] [DIR]

Arguments:
  [DIR]  Extension directory (or installed extension id; default: .)

Options:
      --license <SPDX>       Extension license, e.g. MIT (or .crest-registry.json)
      --repo-url <URL>       https://github.com/<owner>/<repo> hosting releases
      --description <TEXT>   Description (default: manifest/.crest-registry.json)
      --category <CAT>       extension|theme|language|lsp (default: extension)
      --tags <a,b>           Comma-separated tags
      --publisher <NAME>     Publisher id (default: manifest/sidecar/id prefix)
      --homepage <URL>       Homepage URL (default: none)
      --min-crest-version <V> Minimum Crest version (default: 0.2.0)
  -o, --out <FILE>           Built .cpm path (default: <id>-<version>.cpm)
      --dry-run              Print the sentinel payload only (default)
      --submit               Create the [publish] issue via gh
      --watch                Submit and wait for the validation bot comment
      --no-banner            Suppress banner output
  -h, --help                 Print help

Requires python3. --submit additionally requires an authenticated gh CLI.
A maintainer must dispatch publishing after the bot validates; submitting
an issue never publishes anything by itself.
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
        package)
            _dir="."; _have=0; _out=""; _after_dd=0
            while [ $# -gt 0 ]; do
                _a=$1; shift
                if [ "$_after_dd" = 1 ]; then
                    if [ "$_have" = 1 ]; then
                        printf "error: unexpected argument '%s' found\n\nUsage: cpm ext package [OPTIONS] [DIR]\n" "$_a" >&2; return 2
                    fi
                    _dir=$_a; _have=1; continue
                fi
                case "$_a" in
                    --) _after_dd=1 ;;
                    --no-banner) NO_BANNER=1 ;;
                    -h|--help) cmd_ext_package_usage; return 0 ;;
                    --out=*) _out=${_a#--out=} ;;
                    --out|-o)
                        if [ $# -eq 0 ]; then
                            printf "error: a value is required for '%s <FILE>' but none was supplied\n\nUsage: cpm ext package [OPTIONS] [DIR]\n" "$_a" >&2; return 2
                        fi
                        _out=$1; shift ;;
                    -o?*) _out=${_a#-o} ;;
                    -*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm ext package [OPTIONS] [DIR]\n" "$_a" >&2; return 2 ;;
                    *)
                        if [ "$_have" = 1 ]; then
                            printf "error: unexpected argument '%s' found\n\nUsage: cpm ext package [OPTIONS] [DIR]\n" "$_a" >&2; return 2
                        fi
                        _dir=$_a; _have=1 ;;
                esac
            done
            ext_package "$_dir" "$_out"
            return $?
            ;;
        publish)
            _dir="."; _have=0; _out=""; _after_dd=0
            PUB_LICENSE=""; PUB_REPO_URL=""; PUB_DESCRIPTION=""; PUB_CATEGORY=""
            PUB_TAGS=""; PUB_PUBLISHER=""; PUB_HOMEPAGE=""; PUB_MINCREST=""
            PUB_MODE="dry"
            while [ $# -gt 0 ]; do
                _a=$1; shift
                if [ "$_after_dd" = 1 ]; then
                    if [ "$_have" = 1 ]; then
                        printf "error: unexpected argument '%s' found\n\nUsage: cpm ext publish [OPTIONS] [DIR]\n" "$_a" >&2; return 2
                    fi
                    _dir=$_a; _have=1; continue
                fi
                case "$_a" in
                    --) _after_dd=1 ;;
                    --no-banner) NO_BANNER=1 ;;
                    -h|--help) cmd_ext_publish_usage; return 0 ;;
                    --dry-run) PUB_MODE="dry" ;;
                    --submit) PUB_MODE="submit" ;;
                    --watch) PUB_MODE="watch" ;;
                    --license=*) PUB_LICENSE=${_a#--license=} ;;
                    --repo-url=*|--repository=*) PUB_REPO_URL=${_a#*=} ;;
                    --description=*) PUB_DESCRIPTION=${_a#--description=} ;;
                    --category=*) PUB_CATEGORY=${_a#--category=} ;;
                    --tags=*) PUB_TAGS=${_a#--tags=} ;;
                    --publisher=*) PUB_PUBLISHER=${_a#--publisher=} ;;
                    --homepage=*) PUB_HOMEPAGE=${_a#--homepage=} ;;
                    --min-crest-version=*|--min-crest=*) PUB_MINCREST=${_a#*=} ;;
                    --out=*) _out=${_a#--out=} ;;
                    --license|--repo-url|--repository|--description|--category|--tags|--publisher|--homepage|--min-crest-version|--min-crest)
                        if [ $# -eq 0 ]; then
                            printf "error: a value is required for '%s <VALUE>' but none was supplied\n\nUsage: cpm ext publish [OPTIONS] [DIR]\n" "$_a" >&2; return 2
                        fi
                        case "$_a" in
                            --license) PUB_LICENSE=$1 ;;
                            --repo-url|--repository) PUB_REPO_URL=$1 ;;
                            --description) PUB_DESCRIPTION=$1 ;;
                            --category) PUB_CATEGORY=$1 ;;
                            --tags) PUB_TAGS=$1 ;;
                            --publisher) PUB_PUBLISHER=$1 ;;
                            --homepage) PUB_HOMEPAGE=$1 ;;
                            --min-crest-version|--min-crest) PUB_MINCREST=$1 ;;
                        esac
                        shift ;;
                    --out|-o)
                        if [ $# -eq 0 ]; then
                            printf "error: a value is required for '%s <FILE>' but none was supplied\n\nUsage: cpm ext publish [OPTIONS] [DIR]\n" "$_a" >&2; return 2
                        fi
                        _out=$1; shift ;;
                    -o?*) _out=${_a#-o} ;;
                    -*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm ext publish [OPTIONS] [DIR]\n" "$_a" >&2; return 2 ;;
                    *)
                        if [ "$_have" = 1 ]; then
                            printf "error: unexpected argument '%s' found\n\nUsage: cpm ext publish [OPTIONS] [DIR]\n" "$_a" >&2; return 2
                        fi
                        _dir=$_a; _have=1 ;;
                esac
            done
            ext_publish "$_dir" "$_out"
            return $?
            ;;
        help)
            if [ $# -eq 0 ]; then cmd_ext_usage; return 0; fi
            case "$1" in
                list) cmd_ext_list_usage ;;
                new) cmd_ext_new_usage ;;
                remove) cmd_ext_remove_usage ;;
                package) cmd_ext_package_usage ;;
                publish) cmd_ext_publish_usage ;;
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
