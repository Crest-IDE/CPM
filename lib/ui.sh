# ui.sh - banner, colored status messages, prompts, tables, human sizes.
# Colors are emitted only when UI_COLOR=1 (decided from cfg.color plus a
# tty/TERM/NO_COLOR check in bin/cpm, mirroring the Rust `colored` crate).

UI_COLOR=0
UI_COLOR_ERR=0

_cpm_color() {
    # _cpm_color <code> <text> -> COLOR_TEXT
    if [ "$1" = stdout ]; then _en=$UI_COLOR; else _en=$UI_COLOR_ERR; fi
    if [ "$_en" = 1 ]; then
        COLOR_TEXT=$(printf '\033[%sm%s\033[0m' "$2" "$3")
    else
        COLOR_TEXT=$3
    fi
}

print_banner() {
    _cpm_color stdout "1;36" "┌──────────────────────────────────────────────┐"
    printf '%s\n' "$COLOR_TEXT"
    _cpm_color stdout "1;36" "│"
    _b1=$COLOR_TEXT
    _cpm_color stdout "1;92" "CPM - Crest-IDE Package Manager"
    _b2=$COLOR_TEXT
    _cpm_color stdout "1;36" "│"
    printf '%s   %s    %s\n' "$_b1" "$_b2" "$COLOR_TEXT"
    _cpm_color stdout "1;36" "└──────────────────────────────────────────────┘"
    printf '%s\n' "$COLOR_TEXT"
}

print_info() {
    # print_info <TAG> <msg>
    _cpm_color stdout "1;36" "[$1]"
    printf '%s %s\n' "$COLOR_TEXT" "$2"
}

print_success() {
    _cpm_color stdout "1;32" "[✓]"
    _s1=$COLOR_TEXT
    _cpm_color stdout "92" "$1"
    printf '%s %s\n' "$_s1" "$COLOR_TEXT"
}

print_error() {
    _cpm_color stderr "1;31" "[✗]"
    _e1=$COLOR_TEXT
    _cpm_color stderr "91" "$1"
    printf '%s %s\n' "$_e1" "$COLOR_TEXT" >&2
}

print_warning() {
    _cpm_color stdout "1;33" "[!]"
    _w1=$COLOR_TEXT
    _cpm_color stdout "93" "$1"
    printf '%s %s\n' "$_w1" "$COLOR_TEXT"
}

# print_dimmed <stream> <msg> ; stream is "stdout" or "stderr"
print_dimmed() {
    case "$1" in
        stderr) _cpm_color stderr "2" "$2"; printf '%s\n' "$COLOR_TEXT" >&2 ;;
        *)      _cpm_color stdout "2" "$2"; printf '%s\n' "$COLOR_TEXT" ;;
    esac
}

# print_bold_line <msg> : bold line on stdout (Rust .bold() headings)
print_bold_line() {
    _cpm_color stdout "1" "$1"
    printf '%s\n' "$COLOR_TEXT"
}

# print_yellow_line <msg>
print_yellow_line() {
    _cpm_color stdout "33" "$1"
    printf '%s\n' "$COLOR_TEXT"
}

# print_bright_green_bold_line <msg>
print_bright_green_bold_line() {
    _cpm_color stdout "1;92" "$1"
    printf '%s\n' "$COLOR_TEXT"
}

# human_bytes <n> -> HUMAN_BYTES (formatting matches Rust ui::human_bytes)
human_bytes() {
    HUMAN_BYTES=$(awk -v b="$1" 'BEGIN {
        if (b >= 1073741824) printf "%.1f GiB", b / 1073741824
        else if (b >= 1048576) printf "%.1f MiB", b / 1048576
        else if (b >= 1024) printf "%.1f KiB", b / 1024
        else printf "%d B", b
    }')
}

# confirm_prompt <prompt> -> CONFIRM_RESULT (1 = yes, 0 = no)
# Rust: empty input, "y" and "yes" (after trim+lowercase) mean yes.
# EOF is treated as empty input, exactly like Rust's read_line.
confirm_prompt() {
    _cpm_color stdout "1" "$1"
    printf '\n%s [Y/n] ' "$COLOR_TEXT"
    _ans=""
    IFS= read -r _ans || _ans=""
    util_trim_lower "$_ans"
    case "$TRIMMED_LOWER" in
        ""|y|yes) CONFIRM_RESULT=1 ;;
        *) CONFIRM_RESULT=0 ;;
    esac
}

# ui_spaces <count> -> SPACES (that many spaces, count may be <= 0)
ui_spaces() {
    if [ "$1" -gt 0 ] 2>/dev/null; then
        SPACES=$(printf '%*s' "$1" '')
    else
        SPACES=""
    fi
}

# ui_cell <plain> <ansi-code-or-empty> <width> <is-last 0/1>
# Prints one table cell padded to width (padding based on plain length).
# Colors only apply on stdout tables; stderr is never used for tables.
ui_cell() {
    _plain=$1; _code=$2; _width=$3; _last=$4
    if [ "$UI_COLOR" = 1 ] && [ -n "$_code" ]; then
        printf '\033[%sm%s\033[0m' "$_code" "$_plain"
    else
        printf '%s' "$_plain"
    fi
    if [ "$_last" != 1 ]; then
        ui_spaces $((_width - ${#_plain}))
        printf '%s  ' "$SPACES"
    fi
}

# ui_table_sep <width>... : dashed separator line matching column widths.
ui_table_sep() {
    _first=1
    for _w in "$@"; do
        if [ "$_first" = 1 ]; then _first=0; else printf '  '; fi
        printf '%*s' "$_w" '' | tr ' ' '-'
    done
    printf '\n'
}
