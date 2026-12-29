# commands/config.sh - `cpm config <list|get|set|path|reset>` dispatch.
# Config commands never require an XBPS backend (same as Rust).

cmd_config_usage() {
    cat <<'EOF'
Manage CPM configuration settings

Usage: cpm config <COMMAND>

Commands:
  list   List all configuration settings
  get    Get value of a configuration setting
  set    Set a configuration setting (e.g. cpm config set show_banner false)
  path   Show the path to the configuration file
  reset  Reset configuration to default values
  help   Print this message or the help of the given subcommand(s)

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_config_list_usage() {
    cat <<'EOF'
List all configuration settings

Usage: cpm config list [OPTIONS]

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_config_get_usage() {
    cat <<'EOF'
Get value of a configuration setting

Usage: cpm config get [OPTIONS] [KEY]

Arguments:
  [KEY]  Configuration key (e.g. show_banner, auto_yes, color, show_hints)

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_config_set_usage() {
    cat <<'EOF'
Set a configuration setting (e.g. cpm config set show_banner false)

Usage: cpm config set [OPTIONS] <KEY> <VALUE>

Arguments:
  <KEY>    Configuration key (e.g. show_banner, auto_yes, color, show_hints)
  <VALUE>  Configuration value (e.g. true/false, yes/no, 1/0)

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_config_path_usage() {
    cat <<'EOF'
Show the path to the configuration file

Usage: cpm config path [OPTIONS]

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

cmd_config_reset_usage() {
    cat <<'EOF'
Reset configuration to default values

Usage: cpm config reset [OPTIONS]

Options:
      --no-banner Suppress banner output
  -h, --help      Print help
EOF
}

# _config_parse_noargs <usage-fn-name> <usage-line> <args...>
# Accepts only --no-banner / -h / --help (help already handled by the
# pre-scan in bin/cpm; kept here for direct robustness).
_config_parse_noargs() {
    _usage_fn=$1; _uline=$2; shift 2
    _after_dd=0
    _total=$#; _i=0
    while [ "$_i" -lt "$_total" ]; do
        _a=$1; shift; _i=$((_i + 1))
        if [ "$_after_dd" = 1 ]; then
            printf "error: unexpected argument '%s' found\n\nUsage: %s\n\nFor more information, try '--help'.\n" "$_a" "$_uline" >&2
            return 2
        fi
        case "$_a" in
            --) _after_dd=1 ;;
            --no-banner) NO_BANNER=1 ;;
            -h|--help) "$_usage_fn"; return 99 ;;
            -*)
                printf "error: unrecognized option '%s'\n\nUsage: %s\n\nFor more information, try '--help'.\n" "$_a" "$_uline" >&2
                return 2 ;;
            *)
                printf "error: unexpected argument '%s' found\n\nUsage: %s\n\nFor more information, try '--help'.\n" "$_a" "$_uline" >&2
                return 2 ;;
        esac
    done
    return 0
}

# _config_backup_if_toml : back up the active file before a save when it
# still holds legacy TOML (e.g. migration failed earlier).
_config_backup_if_toml() {
    config_file_path
    if [ -f "$CFG_PATH" ] && _config_looks_toml "$CFG_PATH"; then
        _config_backup "$CFG_PATH" || true
    fi
}

cmd_config() {
    # Strip leading --no-banner tokens (global flag may precede subcommand).
    while [ $# -gt 0 ] && [ "$1" = "--no-banner" ]; do
        NO_BANNER=1; shift
    done
    if [ $# -eq 0 ]; then
        printf "error: 'cpm config' requires a subcommand but one was not provided\n\nUsage: cpm config <COMMAND>\n\nFor more information, try '--help'.\n" >&2
        return 2
    fi
    _sub=$1; shift
    case "$_sub" in
        list)
            _config_parse_noargs cmd_config_list_usage "cpm config list [OPTIONS]" "$@"
            _rc=$?
            [ "$_rc" -eq 99 ] && return 0
            [ "$_rc" -eq 0 ] || return "$_rc"
            config_list
            return 0
            ;;
        path)
            _config_parse_noargs cmd_config_path_usage "cpm config path [OPTIONS]" "$@"
            _rc=$?
            [ "$_rc" -eq 99 ] && return 0
            [ "$_rc" -eq 0 ] || return "$_rc"
            config_file_path
            printf '%s\n' "$CFG_PATH"
            return 0
            ;;
        reset)
            _config_parse_noargs cmd_config_reset_usage "cpm config reset [OPTIONS]" "$@"
            _rc=$?
            [ "$_rc" -eq 99 ] && return 0
            [ "$_rc" -eq 0 ] || return "$_rc"
            _config_backup_if_toml
            config_set_defaults
            if ! config_save; then
                config_file_path
                print_error "Failed to write config file: $CFG_PATH"
                return 1
            fi
            print_success "Configuration reset to default settings."
            return 0
            ;;
        get)
            _key=""; _have=0; _after_dd=0
            _total=$#; _i=0
            while [ "$_i" -lt "$_total" ]; do
                _a=$1; shift; _i=$((_i + 1))
                if [ "$_after_dd" = 1 ]; then
                    if [ "$_have" = 1 ]; then
                        printf "error: unexpected argument '%s' found\n\nUsage: cpm config get [OPTIONS] [KEY]\n" "$_a" >&2; return 2
                    fi
                    _key=$_a; _have=1; continue
                fi
                case "$_a" in
                    --) _after_dd=1 ;;
                    --no-banner) NO_BANNER=1 ;;
                    -h|--help) cmd_config_get_usage; return 0 ;;
                    -*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm config get [OPTIONS] [KEY]\n" "$_a" >&2; return 2 ;;
                    *)
                        if [ "$_have" = 1 ]; then
                            printf "error: unexpected argument '%s' found\n\nUsage: cpm config get [OPTIONS] [KEY]\n" "$_a" >&2; return 2
                        fi
                        _key=$_a; _have=1 ;;
                esac
            done
            if [ "$_have" != 1 ]; then
                config_list
                return 0
            fi
            if ! config_normalize_key "$_key"; then
                print_error "Unknown configuration key '$_key'. Run 'cpm config list' to see available keys."
                return 1
            fi
            config_get_value_norm "$CFG_NORM_KEY"
            printf '%s: %s\n' "$_key" "$CFG_VALUE"
            return 0
            ;;
        set)
            _key=""; _val=""; _n=0; _after_dd=0
            _total=$#; _i=0
            while [ "$_i" -lt "$_total" ]; do
                _a=$1; shift; _i=$((_i + 1))
                if [ "$_after_dd" = 1 ]; then
                    _n=$((_n + 1))
                    if [ "$_n" = 1 ]; then _key=$_a
                    elif [ "$_n" = 2 ]; then _val=$_a
                    else printf "error: unexpected argument '%s' found\n\nUsage: cpm config set [OPTIONS] <KEY> <VALUE>\n" "$_a" >&2; return 2; fi
                    continue
                fi
                case "$_a" in
                    --) _after_dd=1 ;;
                    --no-banner) NO_BANNER=1 ;;
                    -h|--help) cmd_config_set_usage; return 0 ;;
                    -*)
                        printf "error: unrecognized option '%s'\n\nUsage: cpm config set [OPTIONS] <KEY> <VALUE>\n" "$_a" >&2; return 2 ;;
                    *)
                        _n=$((_n + 1))
                        if [ "$_n" = 1 ]; then _key=$_a
                        elif [ "$_n" = 2 ]; then _val=$_a
                        else printf "error: unexpected argument '%s' found\n\nUsage: cpm config set [OPTIONS] <KEY> <VALUE>\n" "$_a" >&2; return 2; fi ;;
                esac
            done
            if [ "$_n" -ne 2 ]; then
                printf "error: the following required arguments were not provided:\n  <KEY> <VALUE>\n\nUsage: cpm config set [OPTIONS] <KEY> <VALUE>\n" >&2
                return 2
            fi
            if ! util_parse_bool "$_val"; then
                print_error "Invalid boolean value '$_val'. Please use true/false, yes/no, or 1/0."
                return 1
            fi
            if ! config_normalize_key "$_key"; then
                print_error "Unknown configuration key '$_key'. Run 'cpm config list' to see available keys."
                return 1
            fi
            _config_backup_if_toml
            config_apply "$CFG_NORM_KEY" "$BOOL_RESULT"
            if ! config_save; then
                config_file_path
                print_error "Failed to write config file: $CFG_PATH"
                return 1
            fi
            print_success "Configuration updated: $_key = $_val"
            return 0
            ;;
        help)
            if [ $# -eq 0 ]; then cmd_config_usage; return 0; fi
            case "$1" in
                list) cmd_config_list_usage ;;
                get) cmd_config_get_usage ;;
                set) cmd_config_set_usage ;;
                path) cmd_config_path_usage ;;
                reset) cmd_config_reset_usage ;;
                *) printf "error: unrecognized subcommand '%s'\n\nUsage: cpm config <COMMAND>\n" "$1" >&2; return 2 ;;
            esac
            return 0
            ;;
        -h|--help)
            cmd_config_usage
            return 0
            ;;
        *)
            printf "error: unrecognized subcommand '%s'\n\nUsage: cpm config <COMMAND>\n\nFor more information, try '--help'.\n" "$_sub" >&2
            return 2
            ;;
    esac
}
