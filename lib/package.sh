# package.sh - XBPS package operations (install/remove/update/upgrade/
# search/list). Argument parsing lives in commands/*.sh; these functions
# receive already-parsed arguments and assume a backend was detected.
# Exit codes: 0 ok (including user abort), otherwise the XBPS status
# (or 1 for local errors). This intentionally differs from the Rust
# version, which returned 0 even when XBPS failed.

# pkg_count_nonempty <file> -> PKG_COUNT (lines with non-whitespace)
pkg_count_nonempty() {
    PKG_COUNT=$(awk '{ t = $0; sub(/^[[:space:]]+/, "", t); sub(/[[:space:]]+$/, "", t); if (length(t)) c++ } END { print c + 0 }' "$1")
}

# pkg_preview <mode:install|remove|upgrade> <heading> <tsv-file>
# Prints the planned-operations preview exactly like the Rust version and
# sets PKG_TOTAL_DL / PKG_TOTAL_INSTALLED.
pkg_preview() {
    _mode=$1; _heading=$2; _file=$3
    PKG_TOTAL_DL=0; PKG_TOTAL_INSTALLED=0; PKG_MAX_LEN=12
    _max=0
    while IFS="$TAB" read -r _n _v _a _i _d || [ -n "$_n" ]; do
        [ -n "$_n" ] || continue
        if [ "${#_n}" -gt "$_max" ]; then _max=${#_n}; fi
        PKG_TOTAL_DL=$((PKG_TOTAL_DL + _d))
        PKG_TOTAL_INSTALLED=$((PKG_TOTAL_INSTALLED + _i))
    done < "$_file"
    if [ "$_max" -gt 0 ]; then PKG_MAX_LEN=$_max; fi

    printf '\n'
    print_bold_line "$_heading"
    printf '\n'
    while IFS="$TAB" read -r _n _v _a _i _d || [ -n "$_n" ]; do
        [ -n "$_n" ] || continue
        case "$_mode" in
            remove) _sym="-"; _symcode="1;31" ;;
            upgrade) _sym="^"; _symcode="1;36" ;;
            *)
                if [ "$_a" = update ]; then _sym="^"; _symcode="1;36"
                else _sym="+"; _symcode="1;32"; fi
                ;;
        esac
        _cpm_color stdout "$_symcode" "$_sym"
        printf '  %s ' "$COLOR_TEXT"
        _cpm_color stdout "1;97" "$_n"
        printf '%s' "$COLOR_TEXT"
        ui_spaces $((PKG_MAX_LEN + 2 - ${#_n}))
        _cpm_color stdout "33" "$_v"
        printf '%s  %s\n' "$SPACES" "$COLOR_TEXT"
    done < "$_file"
}

# pkg_totals_line : "Download: X | Disk: +Y" (install/upgrade footer)
pkg_totals_line() {
    human_bytes "$PKG_TOTAL_DL"; _dl=$HUMAN_BYTES
    human_bytes "$PKG_TOTAL_INSTALLED"; _di=$HUMAN_BYTES
    _cpm_color stdout "1;96" "$_dl"; _dlc=$COLOR_TEXT
    _cpm_color stdout "1;95" "Disk: +$_di"; _dic=$COLOR_TEXT
    _cpm_color stdout "2" "Download:"; _l1=$COLOR_TEXT
    _cpm_color stdout "2" "|"; _l2=$COLOR_TEXT
    printf '%s %s %s %s\n' "$_l1" "$_dlc" "$_l2" "$_dic"
}

# pkg_confirm_gate <auto_yes:true|false> : returns 1 when user aborted.
pkg_confirm_gate() {
    if [ "$1" != true ]; then
        confirm_prompt "Do you want to continue?"
        if [ "$CONFIRM_RESULT" != 1 ]; then
            print_yellow_line "Operation aborted."
            return 1
        fi
    fi
    return 0
}

pkg_install() {
    # $@ = packages (non-empty, enforced by the parser)
    _cpm_tmp_init || return 1
    backend_run_output xbps-install "$CPM_TMP_OUT" "$CPM_TMP_ERR" -n "$@"
    _rc=$?
    if [ "$_rc" -ne 0 ]; then
        print_error "Unable to resolve package dependencies:"
        if [ -s "$CPM_TMP_ERR" ]; then cat -- "$CPM_TMP_ERR" >&2; else cat -- "$CPM_TMP_OUT" >&2; fi
        return "$_rc"
    fi
    parse_xbps_dry_run "$CPM_TMP_OUT" "$CPM_TMP_TSV"
    if [ ! -s "$CPM_TMP_TSV" ]; then
        print_info "INFO" "All requested packages are already installed and up to date."
        return 0
    fi
    pkg_preview install "The following packages will be INSTALLED / UPGRADED:" "$CPM_TMP_TSV"
    printf '\n'
    pkg_totals_line
    if [ "${PKG_SIMULATE:-false}" = true ]; then
        printf '\n'
        print_info "DRY-RUN" "Simulation complete. No changes were made."
        return 0
    fi
    pkg_confirm_gate "${PKG_AUTO_YES:-false}" || return 0
    printf '\n'
    print_info "INSTALL" "Applying changes..."
    backend_run_interactive xbps-install -y "$@"
    _rc=$?
    if [ "$_rc" -eq 0 ]; then
        printf '\n'
        print_success "Package(s) installed/upgraded successfully!"
        return 0
    fi
    print_error "Installation exited with status: exit status: $_rc"
    return "$_rc"
}

pkg_remove() {
    _cpm_tmp_init || return 1
    backend_run_output xbps-remove "$CPM_TMP_OUT" "$CPM_TMP_ERR" -n "$@"
    _rc=$?
    if [ "$_rc" -ne 0 ]; then
        print_error "Unable to resolve removal dependencies:"
        if [ -s "$CPM_TMP_ERR" ]; then cat -- "$CPM_TMP_ERR" >&2; else cat -- "$CPM_TMP_OUT" >&2; fi
        return "$_rc"
    fi
    parse_xbps_dry_run "$CPM_TMP_OUT" "$CPM_TMP_TSV"
    if [ ! -s "$CPM_TMP_TSV" ]; then
        print_info "INFO" "None of the specified packages are currently installed."
        return 0
    fi
    pkg_preview remove "The following packages will be REMOVED:" "$CPM_TMP_TSV"
    printf '\n'
    human_bytes "$PKG_TOTAL_INSTALLED"; _freed=$HUMAN_BYTES
    _cpm_color stdout "2" "Disk space to be freed:"; _l1=$COLOR_TEXT
    _cpm_color stdout "1;91" "$_freed"; _l2=$COLOR_TEXT
    printf '%s %s\n' "$_l1" "$_l2"
    if [ "${PKG_SIMULATE:-false}" = true ]; then
        printf '\n'
        print_info "DRY-RUN" "Simulation complete. No changes were made."
        return 0
    fi
    pkg_confirm_gate "${PKG_AUTO_YES:-false}" || return 0
    printf '\n'
    print_info "REMOVE" "Removing packages..."
    backend_run_interactive xbps-remove -y "$@"
    _rc=$?
    if [ "$_rc" -eq 0 ]; then
        printf '\n'
        print_success "Package(s) removed successfully!"
        return 0
    fi
    print_error "Removal exited with status: exit status: $_rc"
    return "$_rc"
}

pkg_upgrade() {
    _cpm_tmp_init || return 1
    print_info "UPGRADE" "Checking for system package updates..."
    backend_run_output xbps-install "$CPM_TMP_OUT" "$CPM_TMP_ERR" -nu
    _rc=$?
    if [ "$_rc" -ne 0 ]; then
        if util_file_nonspace "$CPM_TMP_ERR"; then util_file_trimmed "$CPM_TMP_ERR"
        else util_file_trimmed "$CPM_TMP_OUT"; fi
        print_error "Upgrade check failed: $FILE_TRIMMED"
        return "$_rc"
    fi
    parse_xbps_dry_run "$CPM_TMP_OUT" "$CPM_TMP_TSV"
    if [ ! -s "$CPM_TMP_TSV" ]; then
        print_bright_green_bold_line "All packages are up to date."
        return 0
    fi
    pkg_preview upgrade "The following packages will be UPGRADED:" "$CPM_TMP_TSV"
    printf '\n'
    pkg_totals_line
    if [ "${PKG_SIMULATE:-false}" = true ]; then
        printf '\n'
        print_info "DRY-RUN" "Simulation complete. No changes were made."
        return 0
    fi
    pkg_confirm_gate "${PKG_AUTO_YES:-false}" || return 0
    printf '\n'
    print_info "UPGRADE" "Applying system updates..."
    backend_run_interactive xbps-install -uy
    _rc=$?
    if [ "$_rc" -eq 0 ]; then
        printf '\n'
        print_success "System packages upgraded successfully!"
        return 0
    fi
    print_error "Upgrade failed with status: exit status: $_rc"
    return "$_rc"
}

pkg_update() {
    _cpm_tmp_init || return 1
    if [ -t 2 ]; then
        printf '%s\n' "Synchronizing XBPS package repositories..." >&2
    fi
    backend_run_output xbps-install "$CPM_TMP_OUT" "$CPM_TMP_ERR" -S
    _rc=$?
    if [ "$_rc" -ne 0 ]; then
        if util_file_nonspace "$CPM_TMP_ERR"; then util_file_trimmed "$CPM_TMP_ERR"
        else util_file_trimmed "$CPM_TMP_OUT"; fi
        print_error "Update failed: $FILE_TRIMMED"
        return "$_rc"
    fi
    backend_run_output xbps-query "$CPM_TMP_OUT" "$CPM_TMP_ERR" -L
    _rc=$?
    if [ "$_rc" -eq 0 ]; then
        _repos="$CPM_TMP_WORK/repos.tsv"
        awk '
            function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
            {
                t = trim($0); if (t == "") next
                sp = index(t, " "); tb = index(t, "\t"); sep = 0
                if (sp && tb) sep = (sp < tb ? sp : tb); else if (sp) sep = sp; else if (tb) sep = tb
                if (sep == 0) next
                printf "%s\t%s\n", substr(t, 1, sep - 1), trim(substr(t, sep + 1))
            }
        ' "$CPM_TMP_OUT" > "$_repos"
        if [ -s "$_repos" ]; then
            _w1=$(awk -F '\t' 'BEGIN { m = length("Packages") } { if (length($1) > m) m = length($1) } END { print m }' "$_repos")
            _w2=$(awk -F '\t' 'BEGIN { m = length("Repository") } { if (length($2) > m) m = length($2) } END { print m }' "$_repos")
            ui_cell "Packages" "1;36" "$_w1" 0
            ui_cell "Repository" "1;36" "$_w2" 1
            printf '\n'
            ui_table_sep "$_w1" "$_w2"
            while IFS="$TAB" read -r _c1 _c2 || [ -n "$_c1" ]; do
                [ -n "$_c1" ] || continue
                ui_cell "$_c1" "32" "$_w1" 0
                ui_cell "$_c2" "" "$_w2" 1
                printf '\n'
            done < "$_repos"
        fi
    fi
    print_success "Package database is up to date!"
    return 0
}

pkg_search() {
    # $1 = query
    _cpm_tmp_init || return 1
    _cpm_color stdout "93" "$1"; _q=$COLOR_TEXT
    print_info "SEARCH" "Searching for '$_q'..."
    backend_run_output xbps-query "$CPM_TMP_OUT" "$CPM_TMP_ERR" -Rs "$1"
    _rc=$?
    pkg_count_nonempty "$CPM_TMP_OUT"
    if [ "$_rc" -ne 0 ]; then
        if [ "$PKG_COUNT" -eq 0 ] && ! util_file_nonspace "$CPM_TMP_ERR"; then
            print_dimmed stdout "No packages found matching your query."
            return 0
        fi
        util_file_trimmed "$CPM_TMP_ERR"
        print_error "Search failed: $FILE_TRIMMED"
        return "$_rc"
    fi
    if [ "$PKG_COUNT" -eq 0 ]; then
        print_dimmed stdout "No packages found matching your query."
        return 0
    fi
    _rows="$CPM_TMP_WORK/search.tsv"
    awk '
        function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
        function firstsep(s,   sp, tb) {
            sp = index(s, " "); tb = index(s, "\t")
            if (sp && tb) return (sp < tb ? sp : tb)
            if (sp) return sp
            return tb
        }
        function splitpv(s,   n, i) {
            n = length(s); _nm = s; _vr = "unknown"
            for (i = n; i >= 2; i--) {
                if (substr(s, i - 1, 1) == "-" && substr(s, i, 1) ~ /[0-9]/) {
                    _nm = substr(s, 1, i - 2); _vr = substr(s, i); break
                }
            }
        }
        {
            line = trim($0); if (line == "") next
            sep = firstsep(line)
            if (sep == 0) { st = "[-]"; rest = line }
            else { st = substr(line, 1, sep - 1); rest = trim(substr(line, sep + 1)) }
            sep2 = firstsep(rest)
            if (sep2 == 0) { pv = rest; desc = "-" }
            else {
                pv = substr(rest, 1, sep2 - 1)
                desc = trim(substr(rest, sep2 + 1))
                if (desc == "") desc = "-"
            }
            gsub(/\t/, " ", desc)
            splitpv(pv)
            word = (st == "[*]") ? "installed" : "available"
            printf "%s\t%s\t%s\t%s\n", word, _nm, _vr, desc
        }
    ' "$CPM_TMP_OUT" > "$_rows"
    _widths=$(awk -F '\t' '
        BEGIN { w1 = length("Status"); w2 = length("Package"); w3 = length("Version"); w4 = length("Description") }
        { if (length($1) > w1) w1 = length($1); if (length($2) > w2) w2 = length($2);
          if (length($3) > w3) w3 = length($3); if (length($4) > w4) w4 = length($4) }
        END { printf "%d %d %d %d", w1, w2, w3, w4 }' "$_rows")
    # Word splitting of four numbers is intended (function args no longer needed).
    set -- $_widths
    _w1=${1:-0}; _w2=${2:-0}; _w3=${3:-0}; _w4=${4:-0}
    ui_cell "Status" "1;36" "$_w1" 0
    ui_cell "Package" "1;36" "$_w2" 0
    ui_cell "Version" "1;36" "$_w3" 0
    ui_cell "Description" "1;36" "$_w4" 1
    printf '\n'
    ui_table_sep "$_w1" "$_w2" "$_w3" "$_w4"
    while IFS="$TAB" read -r _st _nm _vr _desc || [ -n "$_st" ]; do
        [ -n "$_st" ] || continue
        if [ "$_st" = installed ]; then _sc="36"; else _sc="90"; fi
        ui_cell "$_st" "$_sc" "$_w1" 0
        ui_cell "$_nm" "32" "$_w2" 0
        ui_cell "$_vr" "33" "$_w3" 0
        ui_cell "$_desc" "" "$_w4" 1
        printf '\n'
    done < "$_rows"
    return 0
}

pkg_list() {
    _cpm_tmp_init || return 1
    print_info "LIST" "Fetching installed packages..."
    backend_run_output xbps-query "$CPM_TMP_OUT" "$CPM_TMP_ERR" -l
    _rc=$?
    if [ "$_rc" -ne 0 ]; then
        util_file_trimmed "$CPM_TMP_ERR"
        print_error "Failed to retrieve packages: $FILE_TRIMMED"
        return "$_rc"
    fi
    pkg_count_nonempty "$CPM_TMP_OUT"
    _total=$PKG_COUNT
    _rows="$CPM_TMP_WORK/list.tsv"
    awk '
        function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
        function firstsep(s,   sp, tb) {
            sp = index(s, " "); tb = index(s, "\t")
            if (sp && tb) return (sp < tb ? sp : tb)
            if (sp) return sp
            return tb
        }
        function splitpv(s,   n, i) {
            n = length(s); _nm = s; _vr = "unknown"
            for (i = n; i >= 2; i--) {
                if (substr(s, i - 1, 1) == "-" && substr(s, i, 1) ~ /[0-9]/) {
                    _nm = substr(s, 1, i - 2); _vr = substr(s, i); break
                }
            }
        }
        {
            line = trim($0); if (line == "") next
            sep = firstsep(line); if (sep == 0) next
            rest = trim(substr(line, sep + 1)); if (rest == "") next
            sep2 = firstsep(rest)
            pv = (sep2 == 0) ? rest : substr(rest, 1, sep2 - 1)
            splitpv(pv)
            printf "%s\t%s\n", _nm, _vr
        }
    ' "$CPM_TMP_OUT" > "$_rows"
    _w1=$(awk -F '\t' 'BEGIN { m = length("Package Name") } { if (length($1) > m) m = length($1) } END { print m }' "$_rows")
    _w2=$(awk -F '\t' 'BEGIN { m = length("Installed Version") } { if (length($2) > m) m = length($2) } END { print m }' "$_rows")
    ui_cell "Package Name" "1;36" "$_w1" 0
    ui_cell "Installed Version" "1;36" "$_w2" 1
    printf '\n'
    ui_table_sep "$_w1" "$_w2"
    while IFS="$TAB" read -r _nm _vr || [ -n "$_nm" ]; do
        [ -n "$_nm" ] || continue
        ui_cell "$_nm" "32" "$_w1" 0
        ui_cell "$_vr" "33" "$_w2" 1
        printf '\n'
    done < "$_rows"
    _cpm_color stdout "2" "Total installed packages:"; _l1=$COLOR_TEXT
    _cpm_color stdout "1;96" "$_total"; _l2=$COLOR_TEXT
    printf '%s %s\n' "$_l1" "$_l2"
    return 0
}
