# extension.sh - Crest-IDE extension lifecycle in ~/.crestcode/extensions.
# Storage format is unchanged from the Rust version:
#   <id>/extension.json  {"id","name","version","author","description"}
#   <id>/index.js        entry point stub
# Manifest reading uses jq when available, with a pure-awk fallback
# parser otherwise (the fallback handles standard JSON string fields;
# exotic escapes may differ slightly from a strict JSON parser).

extensions_dir() {
    cpm_home
    EXT_DIR="$CPM_HOME/.crestcode/extensions"
}

# ext_validate_id <id> : rejects empty ids and anything that could escape
# the extensions directory (path separators, "." and "..").
ext_validate_id() {
    case "$1" in
        ""|.|..|*/*) return 1 ;;
        *) return 0 ;;
    esac
}

# _ext_is_under_base <base> <path> : 0 when path is strictly inside base.
_ext_is_under_base() {
    case "$2" in
        "$1"/*) return 0 ;;
        *) return 1 ;;
    esac
}

# _manifest_parse_fallback <file> : awk extraction -> M_ID M_NAME M_VERSION
# M_DESC M_OK. Looks for `"key" : "value"` string fields in document order.
_manifest_parse_fallback() {
    _mf_out=$(awk '
        function unescape(s,   out, i, c, n) {
            out = ""; n = length(s)
            for (i = 1; i <= n; i++) {
                c = substr(s, i, 1)
                if (c == "\\" && i < n) {
                    i++; c = substr(s, i, 1)
                    if (c == "n") out = out " "
                    else if (c == "t") out = out " "
                    else if (c == "r") out = out " "
                    else out = out c
                } else out = out c
            }
            return out
        }
        function getline_val(key,    pat, pos, rest, i, c, raw) {
            pat = "\"" key "\""
            pos = index(buf, pat)
            if (pos == 0) return -1
            rest = substr(buf, pos + length(pat))
            sub(/^[[:space:]]*:[[:space:]]*/, "", rest)
            if (substr(rest, 1, 1) != "\"") return 0
            rest = substr(rest, 2)
            raw = ""
            for (i = 1; i <= length(rest); i++) {
                c = substr(rest, i, 1)
                if (c == "\\" && i < length(rest)) {
                    raw = raw c substr(rest, i + 1, 1); i++
                } else if (c == "\"") {
                    VAL = unescape(raw)
                    return 1
                } else raw = raw c
            }
            return -1
        }
        {
            buf = buf $0 "\n"
        }
        END {
            ok = 1
            r = getline_val("id");        if (r != 1) ok = 0; id = VAL
            r = getline_val("name");      if (r != 1) ok = 0; nm = VAL
            r = getline_val("version");   if (r != 1) ok = 0; vr = VAL
            r = getline_val("author")
            if (r == 0) ok = 0
            r = getline_val("description")
            if (r == 0) ok = 0
            if (r == 1) ds = VAL; else ds = "-"
            printf "%s\n%s\n%s\n%s\n%s\n", id, nm, vr, ds, (ok ? "OK" : "BAD")
        }
    ' "$1" 2>/dev/null)
    _mf_file="$CPM_TMP_WORK/manifest.txt"
    printf '%s\n' "$_mf_out" > "$_mf_file"
    M_ID=""; M_NAME=""; M_VERSION=""; M_DESC="-"; M_STATUS="BAD"
    {
        IFS= read -r M_ID || M_ID=""
        IFS= read -r M_NAME || M_NAME=""
        IFS= read -r M_VERSION || M_VERSION=""
        IFS= read -r M_DESC || M_DESC="-"
        IFS= read -r M_STATUS || M_STATUS="BAD"
    } < "$_mf_file"
    if [ "$M_STATUS" = OK ]; then M_OK=1; else M_OK=0; fi
}

# manifest_parse <file> -> M_ID M_NAME M_VERSION M_DESC M_OK
manifest_parse() {
    M_OK=0; M_ID=""; M_NAME=""; M_VERSION=""; M_DESC="-"
    [ -f "$1" ] || return 1
    if command -v jq >/dev/null 2>&1; then
        _mp_file="$CPM_TMP_WORK/manifest-jq.txt"
        if jq -r '
            if ((.id | type) == "string" and (.name | type) == "string"
                and (.version | type) == "string"
                and ((.author == null) or ((.author | type) == "string"))
                and ((.description == null) or ((.description | type) == "string")))
            then [.id, .name, .version, (.description // "-")] | @tsv
            else empty end
        ' "$1" 2>/dev/null | awk -F '\t' '{ print $1; print $2; print $3; print $4 }' > "$_mp_file" \
            && [ -s "$_mp_file" ]; then
            {
                IFS= read -r M_ID || M_ID=""
                IFS= read -r M_NAME || M_NAME=""
                IFS= read -r M_VERSION || M_VERSION=""
                IFS= read -r M_DESC || M_DESC="-"
            } < "$_mp_file"
            M_OK=1
            return 0
        fi
        return 1
    fi
    _manifest_parse_fallback "$1"
    return 0
}

ext_list() {
    _cpm_tmp_init || return 1
    extensions_dir
    print_info "CREST-EXT" "Listing installed Crest-IDE extensions..."
    if [ ! -d "$EXT_DIR" ]; then
        print_dimmed stdout "No extensions installed yet."
        return 0
    fi
    _rows="$CPM_TMP_WORK/extensions.tsv"
    : > "$_rows"
    _count=0
    for _d in "$EXT_DIR"/*; do
        [ -d "$_d" ] || continue
        [ -f "$_d/extension.json" ] || continue
        if manifest_parse "$_d/extension.json" && [ "$M_OK" = 1 ]; then
            util_sanitize_field "$M_ID"; _f1=$SANITIZED
            util_sanitize_field "$M_NAME"; _f2=$SANITIZED
            util_sanitize_field "$M_VERSION"; _f3=$SANITIZED
            util_sanitize_field "$M_DESC"; _f4=$SANITIZED
            printf '%s\t%s\t%s\t%s\n' "$_f1" "$_f2" "$_f3" "$_f4" >> "$_rows"
            _count=$((_count + 1))
        fi
    done
    if [ "$_count" -eq 0 ]; then
        print_dimmed stdout "No valid Crest-IDE extensions found in ~/.crestcode/extensions/"
        return 0
    fi
    _widths=$(awk -F '\t' '
        BEGIN { w1 = length("Extension ID"); w2 = length("Name"); w3 = length("Version"); w4 = length("Description") }
        { if (length($1) > w1) w1 = length($1); if (length($2) > w2) w2 = length($2);
          if (length($3) > w3) w3 = length($3); if (length($4) > w4) w4 = length($4) }
        END { printf "%d %d %d %d", w1, w2, w3, w4 }' "$_rows")
    set -- $_widths
    _w1=${1:-0}; _w2=${2:-0}; _w3=${3:-0}; _w4=${4:-0}
    ui_cell "Extension ID" "1;36" "$_w1" 0
    ui_cell "Name" "1;36" "$_w2" 0
    ui_cell "Version" "1;36" "$_w3" 0
    ui_cell "Description" "1;36" "$_w4" 1
    printf '\n'
    ui_table_sep "$_w1" "$_w2" "$_w3" "$_w4"
    while IFS="$TAB" read -r _f1 _f2 _f3 _f4 || [ -n "$_f1" ]; do
        [ -n "$_f1" ] || continue
        ui_cell "$_f1" "35" "$_w1" 0
        ui_cell "$_f2" "32" "$_w2" 0
        ui_cell "$_f3" "33" "$_w3" 0
        ui_cell "$_f4" "" "$_w4" 1
        printf '\n'
    done < "$_rows"
    _cpm_color stdout "2" "Total Crest-IDE extensions:"; _l1=$COLOR_TEXT
    _cpm_color stdout "1;95" "$_count"; _l2=$COLOR_TEXT
    printf '%s %s\n' "$_l1" "$_l2"
    return 0
}

ext_new() {
    # $1 = id, $2 = name (may be empty)
    _id=$1; _name=${2:-}
    extensions_dir
    if ! ext_validate_id "$_id"; then
        print_error "Invalid extension id '$_id'."
        return 1
    fi
    _dir="$EXT_DIR/$_id"
    if [ -e "$_dir" ]; then
        print_error "Extension '$_id' already exists at \"$_dir\""
        return 1
    fi
    if [ -z "$_name" ]; then _name=$_id; fi
    if ! mkdir -p -- "$_dir" 2>/dev/null; then
        print_error "Failed to create extension directory: $_dir"
        return 1
    fi
    json_escape "$_id"; _j_id=$JSON_ESCAPED
    json_escape "$_name"; _j_name=$JSON_ESCAPED
    json_escape "Crest-IDE extension for $_id"; _j_desc=$JSON_ESCAPED
    _mtmp="$_dir/.extension.json.tmp.$$"
    _itmp="$_dir/.index.js.tmp.$$"
    if ! {
        printf '{\n'
        printf '  "id": "%s",\n' "$_j_id"
        printf '  "name": "%s",\n' "$_j_name"
        printf '  "version": "0.1.0",\n'
        printf '  "author": "Crest-IDE Developer",\n'
        printf '  "description": "%s"\n' "$_j_desc"
        printf '}'
    } > "$_mtmp"; then
        rm -f -- "$_mtmp"
        rm -rf -- "$_dir"
        print_error "Failed to write extension manifest: $_dir/extension.json"
        return 1
    fi
    if ! {
        printf '%s\n' "// Crest-IDE Extension Entry Point"
        printf '%s\n' "export function activate(context) {"
        printf '%s\n' "    console.log('Extension activated!');"
        printf '%s\n' "}"
    } > "$_itmp"; then
        rm -f -- "$_mtmp" "$_itmp"
        rm -rf -- "$_dir"
        print_error "Failed to write extension entry point: $_dir/index.js"
        return 1
    fi
    if ! mv -f -- "$_mtmp" "$_dir/extension.json" || ! mv -f -- "$_itmp" "$_dir/index.js"; then
        rm -f -- "$_mtmp" "$_itmp"
        rm -rf -- "$_dir"
        print_error "Failed to install extension files: $_dir"
        return 1
    fi
    _cpm_color stdout "35" "$_id"; _ici=$COLOR_TEXT
    _cpm_color stdout "36" "$_dir"; _icd=$COLOR_TEXT
    # Success line (plain text preserved when colors are off):
    if [ "$UI_COLOR" = 1 ]; then
        _cpm_color stdout "1;32" "[✓]"; _ok=$COLOR_TEXT
        printf '%s Created new Crest-IDE extension %s at %s\n' "$_ok" "'$_ici'" "$_icd"
    else
        print_success "Created new Crest-IDE extension '$_id' at $_dir"
    fi
    return 0
}

ext_remove() {
    _id=$1
    extensions_dir
    if ! ext_validate_id "$_id"; then
        print_error "Invalid extension id '$_id'."
        return 1
    fi
    _dir="$EXT_DIR/$_id"
    if [ ! -d "$_dir" ]; then
        print_error "Extension '$_id' not found."
        return 1
    fi
    if ! _ext_is_under_base "$EXT_DIR" "$_dir"; then
        print_error "Extension '$_id' not found."
        return 1
    fi
    if ! rm -rf -- "$_dir"; then
        print_error "Failed to remove extension '$_id'."
        return 1
    fi
    _cpm_color stdout "35" "$_id"; _ici=$COLOR_TEXT
    if [ "$UI_COLOR" = 1 ]; then
        _cpm_color stdout "1;32" "[✓]"; _ok=$COLOR_TEXT
        _cpm_color stdout "92" "Extension '$_ici' removed successfully."
        printf '%s %s\n' "$_ok" "$COLOR_TEXT"
    else
        print_success "Extension '$_id' removed successfully."
    fi
    return 0
}
