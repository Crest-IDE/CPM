# config.sh - key=value config with safe TOML -> key=value migration.
#
# Active file:  $CPM_CONFIG if set, else ~/.config/cpm/config
# Legacy file:  $CPM_CONFIG if set (may hold TOML, migrated in place),
#               else ~/.config/cpm/config.toml (migrated to .../config)
#
# Migration rules:
#   * the original file is backed up first (<file>.bak, .bak.1, ...),
#   * the new content is written to a temp file in the same directory and
#     moved into place atomically,
#   * on any migration failure the original file is left untouched and the
#     parsed values are used in memory (with a warning on stderr).
# Unknown keys/comments in the file are dropped on save, exactly like the
# Rust version (serde struct + toml::to_string_pretty).

CFG_SHOW_BANNER=true
CFG_AUTO_YES=false
CFG_COLOR=true
CFG_SHOW_HINTS=true

config_file_path() {
    if [ -n "${CPM_CONFIG:-}" ]; then
        CFG_PATH=$CPM_CONFIG
    else
        cpm_home
        CFG_PATH="$CPM_HOME/.config/cpm/config"
    fi
}

config_legacy_path() {
    if [ -n "${CPM_CONFIG:-}" ]; then
        CFG_LEGACY_PATH=$CPM_CONFIG
    else
        cpm_home
        CFG_LEGACY_PATH="$CPM_HOME/.config/cpm/config.toml"
    fi
}

config_set_defaults() {
    CFG_SHOW_BANNER=true
    CFG_AUTO_YES=false
    CFG_COLOR=true
    CFG_SHOW_HINTS=true
}

# config_normalize_key <raw-key> -> CFG_NORM_KEY ; returns 1 if unknown.
# Lowercases and trims, then maps aliases (matches Rust get/set matching).
config_normalize_key() {
    util_trim_lower "$1"
    case "$TRIMMED_LOWER" in
        show_banner|banner) CFG_NORM_KEY=show_banner ;;
        auto_yes|yes) CFG_NORM_KEY=auto_yes ;;
        color|colors) CFG_NORM_KEY=color ;;
        show_hints|hints) CFG_NORM_KEY=show_hints ;;
        *) CFG_NORM_KEY=""; return 1 ;;
    esac
    return 0
}

# config_apply <norm-key> <true|false>
config_apply() {
    case "$1" in
        show_banner) CFG_SHOW_BANNER=$2 ;;
        auto_yes) CFG_AUTO_YES=$2 ;;
        color) CFG_COLOR=$2 ;;
        show_hints) CFG_SHOW_HINTS=$2 ;;
    esac
}

# config_get_value_norm <norm-key> -> CFG_VALUE
config_get_value_norm() {
    case "$1" in
        show_banner) CFG_VALUE=$CFG_SHOW_BANNER ;;
        auto_yes) CFG_VALUE=$CFG_AUTO_YES ;;
        color) CFG_VALUE=$CFG_COLOR ;;
        show_hints) CFG_VALUE=$CFG_SHOW_HINTS ;;
        *) CFG_VALUE="" ;;
    esac
}

# _config_parse_file <file> : overlay recognized keys onto current values.
# Accepts both TOML (`key = true`) and key=value (`key=true`), optional
# quotes around the value and trailing comments. Invalid values and
# unknown keys are ignored (Rust falls back to defaults on parse errors).
_config_parse_file() {
    [ -f "$1" ] || return 0
    while IFS= read -r _line || [ -n "$_line" ]; do
        _line=${_line%"${_line##*[![:space:]]}"}
        _line=$(printf '%s' "$_line" | sed -e 's/^[[:space:]]*//')
        case "$_line" in
            ""|\#*) continue ;;
            *=*) ;;
            *) continue ;;
        esac
        _key=${_line%%=*}
        _val=${_line#*=}
        util_trim "$_key"; _key=$TRIMMED
        util_trim "$_val"; _val=$TRIMMED
        _dq='"'
        _sq="'"
        # Strip a trailing comment from unquoted values (TOML style).
        case "$_val" in
            "$_dq"*|"$_sq"*) ;;
            *) _val=${_val%%#*}; util_trim "$_val"; _val=$TRIMMED ;;
        esac
        # Strip one pair of surrounding quotes.
        case "$_val" in
            "$_dq"*|"$_sq"*)
                _q=${_val%"${_val#?}"}
                case "$_q" in
                    "$_dq") _val=${_val#?}; _val=${_val%"$_dq"} ;;
                    "$_sq") _val=${_val#?}; _val=${_val%"$_sq"} ;;
                esac
                ;;
        esac
        if config_normalize_key "$_key"; then
            if util_parse_bool "$_val"; then
                config_apply "$CFG_NORM_KEY" "$BOOL_RESULT"
            fi
        fi
    done < "$1"
    return 0
}

# _config_looks_toml <file> : 0 if any recognized assignment uses the
# TOML layout (spaces around '=') as written by toml::to_string_pretty.
_config_looks_toml() {
    [ -f "$1" ] || return 1
    awk '
        /^[[:space:]]*(show_banner|auto_yes|color|show_hints|banner|yes|colors|hints)[[:space:]]=/ { found = 1; exit }
        /^[[:space:]]*(show_banner|auto_yes|color|show_hints|banner|yes|colors|hints)=[[:space:]]/ { found = 1; exit }
        END { exit(found ? 0 : 1) }
    ' "$1"
}

# _config_backup <file> : copy to <file>.bak (first free suffix).
_config_backup() {
    _bak="$1.bak"
    _n=1
    while [ -e "$_bak" ]; do
        _bak="$1.bak.$_n"
        _n=$((_n + 1))
    done
    cp -- "$1" "$_bak" 2>/dev/null
}

# config_save : write canonical key=value atomically to the active path.
# Returns 1 (and leaves any existing file intact) on failure.
config_save() {
    config_file_path
    _dir=$(dirname -- "$CFG_PATH")
    if ! mkdir -p -- "$_dir" 2>/dev/null; then
        return 1
    fi
    _tmp="$CFG_PATH.tmp.$$"
    {
        printf 'show_banner=%s\n' "$CFG_SHOW_BANNER"
        printf 'auto_yes=%s\n' "$CFG_AUTO_YES"
        printf 'color=%s\n' "$CFG_COLOR"
        printf 'show_hints=%s\n' "$CFG_SHOW_HINTS"
    } > "$_tmp" || { rm -f -- "$_tmp"; return 1; }
    if ! mv -f -- "$_tmp" "$CFG_PATH"; then
        rm -f -- "$_tmp"
        return 1
    fi
    return 0
}

# config_load : defaults + active file; migrates legacy TOML when needed.
config_load() {
    config_set_defaults
    config_file_path
    config_legacy_path
    if [ -n "${CPM_CONFIG:-}" ]; then
        _active=$CFG_PATH
        if [ -f "$_active" ]; then
            _config_parse_file "$_active"
            if _config_looks_toml "$_active"; then
                if _config_backup "$_active" && config_save; then
                    :
                else
                    print_warning "Warning: could not migrate legacy TOML config at $_active (original left unchanged)."
                fi
            fi
        fi
    else
        _active=$CFG_PATH
        _legacy=$CFG_LEGACY_PATH
        if [ -f "$_active" ]; then
            _config_parse_file "$_active"
        elif [ -f "$_legacy" ]; then
            _config_parse_file "$_legacy"
            if _config_backup "$_legacy" && config_save; then
                :
            else
                print_warning "Warning: could not migrate legacy TOML config at $_legacy (original left unchanged)."
            fi
        fi
    fi
}

# config_list : the `cpm config list` output (table + path footer).
config_list() {
    print_info "CONFIG" "Current CPM configuration settings:"
    printf '\n'
    _w1=11; _w2=5; _w3=7; _w4=52
    _rows="show_banner	$CFG_SHOW_BANNER	true	Display ASCII banner header on command execution
auto_yes	$CFG_AUTO_YES	false	Automatically answer Yes to interactive install/remove prompts
color	$CFG_COLOR	true	Enable colored terminal output
show_hints	$CFG_SHOW_HINTS	true	Show helpful hints and operational suggestions"
    # Widths: fixed header-aware widths (headers: Key Value Default Description).
    ui_cell "Key" "1;36" "$_w1" 0
    ui_cell "Value" "1;36" "$_w2" 0
    ui_cell "Default" "1;36" "$_w3" 0
    ui_cell "Description" "1;36" "$_w4" 1
    printf '\n'
    ui_table_sep "$_w1" "$_w2" "$_w3" "$_w4"
    printf '%s\n' "$_rows" | while IFS="$TAB" read -r _k _v _d _desc || [ -n "$_k" ]; do
        case "$_v" in
            true) _vc="32" ;;
            *) _vc="31" ;;
        esac
        ui_cell "$_k" "36" "$_w1" 0
        ui_cell "$_v" "$_vc" "$_w2" 0
        ui_cell "$_d" "90" "$_w3" 0
        ui_cell "$_desc" "" "$_w4" 1
        printf '\n'
    done
    config_file_path
    _cpm_color stdout "2" "Config file:"
    _lbl=$COLOR_TEXT
    _cpm_color stdout "36" "$CFG_PATH"
    _pth=$COLOR_TEXT
    printf '%s %s\n' "$_lbl" "$_pth"
}
