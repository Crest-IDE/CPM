#!/bin/sh
# CPM regression tests. Usage: sh tests/run-tests.sh [shell]
# [shell] defaults to /bin/sh. Run under dash and bash to verify the
# implementation is POSIX-compatible:
#   sh tests/run-tests.sh dash
#   sh tests/run-tests.sh bash

TEST_SHELL=${1:-/bin/sh}
case "$TEST_SHELL" in
    */*) ;;
    *) TEST_SHELL=$(command -v "$TEST_SHELL") ;;
esac

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CPM_BIN="$ROOT/bin/cpm"

PASS=0; FAIL=0; N=0; TFAIL=0; CUR=""
SB=""; RC=0

_harness_tmp=$(mktemp -d)
TOOLBIN="$_harness_tmp/toolbin"
TOOLBIN_NOJQ="$_harness_tmp/toolbin-nojq"
mkdir -p "$TOOLBIN" "$TOOLBIN_NOJQ"
for _t in sh awk sed tr cat mkdir rm cp mv dirname readlink jq python3 sha256sum; do
    _p=$(command -v "$_t" 2>/dev/null || true)
    [ -n "$_p" ] && ln -s "$_p" "$TOOLBIN/$_t"
done
for _t in sh awk sed tr cat mkdir rm cp mv dirname readlink; do
    _p=$(command -v "$_t" 2>/dev/null || true)
    [ -n "$_p" ] && ln -s "$_p" "$TOOLBIN_NOJQ/$_t"
done
trap 'rm -rf -- "$_harness_tmp"' 0

setup_sb() {
    SB=$(mktemp -d)
    HOME="$SB/home dir"
    mkdir -p "$HOME"
    FAKE_DIR="$SB/fake"
    FAKE_LOG="$SB/fake.log"
    FAKEBIN="$SB/fakebin"
    mkdir -p "$FAKE_DIR" "$FAKEBIN"
    : > "$FAKE_LOG"
    unset CPM_CONFIG
    export HOME FAKE_DIR FAKE_LOG
}

teardown_sb() {
    [ -n "$SB" ] && rm -rf -- "$SB"
    SB=""
}

install_fake() {
    for _name in "$@"; do
        cp -- "$ROOT/tests/fake/fake-xbps.sh" "$FAKEBIN/$_name"
        chmod +x "$FAKEBIN/$_name"
    done
}

# run_cpm <args...> : stdin inherited (caller controls), PATH=fakebin:toolbin
run_cpm() {
    PATH="$FAKEBIN:$TOOLBIN" "$TEST_SHELL" "$CPM_BIN" "$@" >"$SB/out" 2>"$SB/err"
    RC=$?
}

run_cpm_in() {
    _in=$1; shift
    PATH="$FAKEBIN:$TOOLBIN" "$TEST_SHELL" "$CPM_BIN" "$@" <"$_in" >"$SB/out" 2>"$SB/err"
    RC=$?
}

run_cpm_path() {
    # run_cpm_path <PATH> <args...>
    _p=$1; shift
    PATH="$_p" "$TEST_SHELL" "$CPM_BIN" "$@" >"$SB/out" 2>"$SB/err"
    RC=$?
}

put_fake() {
    # put_fake <key.out|key.err>  (content on stdin)
    cat > "$FAKE_DIR/$1"
}

set_rc() {
    printf '%s\n' "$2" > "$FAKE_DIR/$1.rc"
}

t_begin() {
    N=$((N + 1)); CUR=$1; TFAIL=0
}

t_end() {
    if [ "$TFAIL" -eq 0 ]; then
        PASS=$((PASS + 1))
        printf 'ok %d - %s\n' "$N" "$CUR"
    else
        FAIL=$((FAIL + 1))
        printf 'not ok %d - %s\n' "$N" "$CUR"
    fi
}

_fail() {
    TFAIL=1
    printf '  FAIL: %s\n' "$1"
}

a_eq() {
    if [ "$1" != "$2" ]; then
        _fail "$3 (expected [$1], got [$2])"
    fi
}

a_rc() {
    a_eq "$1" "$RC" "exit code"
}

a_contains() {
    if ! grep -F -q -- "$2" "$1" 2>/dev/null; then
        _fail "expected $1 to contain: $2"
    fi
}

a_not_contains() {
    if grep -F -q -- "$2" "$1" 2>/dev/null; then
        _fail "expected $1 NOT to contain: $2"
    fi
}

a_exists() {
    [ -e "$1" ] || _fail "expected file to exist: $1"
}

a_not_exists() {
    [ ! -e "$1" ] || _fail "expected file NOT to exist: $1"
}

a_log() { a_contains "$FAKE_LOG" "$1"; }
a_log_not() { a_not_contains "$FAKE_LOG" "$1"; }
a_out() { a_contains "$SB/out" "$1"; }
a_out_not() { a_not_contains "$SB/out" "$1"; }
a_err() { a_contains "$SB/err" "$1"; }

reset_log() { : > "$FAKE_LOG"; }

# ---------------------------------------------------------------- tests

t01_syntax() {
    t_begin "syntax check of bin/cpm, lib/*.sh, commands/*.sh under $TEST_SHELL"
    for _f in "$CPM_BIN" "$ROOT"/lib/*.sh "$ROOT"/commands/*.sh; do
        if ! "$TEST_SHELL" -n "$_f" 2>"$SB/err"; then
            _fail "syntax error in $_f: $(cat "$SB/err")"
        fi
    done
    t_end
}

t02_version_help() {
    t_begin "version, top-level help, subcommand help, no-args error"
    setup_sb
    run_cpm_path "$TOOLBIN" --version
    a_rc 0
    a_eq "cpm 0.2.0" "$(cat "$SB/out")" "--version output"
    run_cpm_path "$TOOLBIN" --help
    a_rc 0
    a_out "Usage: cpm"
    a_out "Commands:"
    run_cpm_path "$TOOLBIN"
    a_rc 2
    a_err "Usage: cpm"
    run_cpm_path "$TOOLBIN" help install
    a_rc 0
    a_out "Usage: cpm install"
    run_cpm_path "$TOOLBIN" install --help
    a_rc 0
    a_out "--simulate"
    a_out_not "CPM - Crest-IDE Package Manager"
    teardown_sb
    t_end
}

t03_config_defaults() {
    t_begin "config defaults list shows banner, keys, defaults, path"
    setup_sb
    run_cpm_path "$TOOLBIN" config list
    a_rc 0
    a_out "CPM - Crest-IDE Package Manager"
    a_out "[CONFIG] Current CPM configuration settings:"
    a_out "show_banner"
    a_out "auto_yes"
    a_out "Config file:"
    a_out "$HOME/.config/cpm/config"
    run_cpm_path "$TOOLBIN" config get
    a_rc 0
    a_out "show_banner"
    teardown_sb
    t_end
}

t04_config_set_get() {
    t_begin "config set/get, aliases, invalid value/key failures"
    setup_sb
    run_cpm_path "$TOOLBIN" config set banner false
    a_rc 0
    a_contains "$HOME/.config/cpm/config" "show_banner=false"
    run_cpm_path "$TOOLBIN" config get show_banner
    a_rc 0
    a_eq "show_banner: false" "$(cat "$SB/out")" "get show_banner"
    run_cpm_path "$TOOLBIN" config get banner
    a_eq "banner: false" "$(cat "$SB/out")" "get banner (alias prints raw key)"
    run_cpm_path "$TOOLBIN" config set color maybe
    a_rc 1
    a_err "Invalid boolean value 'maybe'"
    a_contains "$HOME/.config/cpm/config" "color=true"
    run_cpm_path "$TOOLBIN" config set boguskey true
    a_rc 1
    a_err "Unknown configuration key 'boguskey'"
    run_cpm_path "$TOOLBIN" config get boguskey
    a_rc 1
    run_cpm_path "$TOOLBIN" config set auto_yes YES
    a_rc 0
    run_cpm_path "$TOOLBIN" config get yes
    a_eq "yes: true" "$(cat "$SB/out")" "get yes alias with YES value"
    run_cpm_path "$TOOLBIN" config set show_hints 0
    a_rc 0
    run_cpm_path "$TOOLBIN" config get hints
    a_eq "hints: false" "$(cat "$SB/out")" "get hints alias"
    teardown_sb
    t_end
}

t05_config_path_override() {
    t_begin "config path default and CPM_CONFIG override"
    setup_sb
    run_cpm_path "$TOOLBIN" config path
    a_out "$HOME/.config/cpm/config"
    CPM_CONFIG="$SB/custom/my.conf"
    export CPM_CONFIG
    mkdir -p "$SB/custom"
    run_cpm_path "$TOOLBIN" config path
    a_out "$CPM_CONFIG"
    run_cpm_path "$TOOLBIN" config set color false
    a_rc 0
    a_contains "$CPM_CONFIG" "color=false"
    a_not_exists "$HOME/.config/cpm/config"
    teardown_sb
    t_end
}

t06_config_migration_default() {
    t_begin "TOML migration at default path (backup, values, idempotent)"
    setup_sb
    mkdir -p "$HOME/.config/cpm"
    printf 'show_banner = false\nauto_yes = true\ncolor = false\nshow_hints = false\n' > "$HOME/.config/cpm/config.toml"
    printf 'show_banner = false\nauto_yes = true\ncolor = false\nshow_hints = false\n' > "$SB/orig.toml"
    run_cpm_path "$TOOLBIN" config list
    a_rc 0
    a_out "auto_yes"
    a_exists "$HOME/.config/cpm/config"
    a_contains "$HOME/.config/cpm/config" "auto_yes=true"
    a_contains "$HOME/.config/cpm/config" "show_banner=false"
    a_exists "$HOME/.config/cpm/config.toml"
    a_exists "$HOME/.config/cpm/config.toml.bak"
    if ! cmp -s "$SB/orig.toml" "$HOME/.config/cpm/config.toml.bak"; then
        _fail "backup differs from original TOML"
    fi
    if ! cmp -s "$SB/orig.toml" "$HOME/.config/cpm/config.toml"; then
        _fail "original TOML was modified by migration"
    fi
    run_cpm_path "$TOOLBIN" config get auto_yes
    a_eq "auto_yes: true" "$(cat "$SB/out")" "migrated value visible"
    run_cpm_path "$TOOLBIN" config list
    a_rc 0
    a_not_exists "$HOME/.config/cpm/config.toml.bak.1"
    teardown_sb
    t_end
}

t07_config_migration_explicit() {
    t_begin "TOML migration via explicit CPM_CONFIG (in-place + backup)"
    setup_sb
    printf 'show_banner = true\nauto_yes = false\ncolor = false\nshow_hints = true\n' > "$SB/cfg.toml"
    printf 'show_banner = true\nauto_yes = false\ncolor = false\nshow_hints = true\n' > "$SB/orig-explicit.toml"
    CPM_CONFIG="$SB/cfg.toml"
    export CPM_CONFIG
    run_cpm_path "$TOOLBIN" config get color
    a_rc 0
    a_out "color: false"
    a_contains "$SB/cfg.toml" "color=false"
    a_not_contains "$SB/cfg.toml" "color ="
    a_exists "$SB/cfg.toml.bak"
    if ! cmp -s "$SB/orig-explicit.toml" "$SB/cfg.toml.bak"; then
        _fail "explicit backup differs from original"
    fi
    run_cpm_path "$TOOLBIN" config set color true
    a_rc 0
    run_cpm_path "$TOOLBIN" config get color
    a_out "color: true"
    teardown_sb
    t_end
}

t08_config_invalid_reset() {
    t_begin "invalid config tolerated with defaults; config reset"
    setup_sb
    mkdir -p "$HOME/.config/cpm"
    printf 'not valid at all\nshow_banner=banana\nweird=1\n' > "$HOME/.config/cpm/config"
    run_cpm_path "$TOOLBIN" config list
    a_rc 0
    a_out "show_banner"
    run_cpm_path "$TOOLBIN" config reset
    a_rc 0
    a_contains "$HOME/.config/cpm/config" "show_banner=true"
    a_contains "$HOME/.config/cpm/config" "auto_yes=false"
    a_not_contains "$HOME/.config/cpm/config" "weird"
    teardown_sb
    t_end
}

t09_backend_missing() {
    t_begin "backend detection: nothing found -> exit 1 with message"
    setup_sb
    run_cpm_path "$TOOLBIN" list </dev/null
    a_rc 1
    a_err "Neither 'xbps-install', '~/login-void.sh', nor 'proot-distro' found!"
    teardown_sb
    t_end
}

t10_backend_native_preferred() {
    t_begin "backend detection: native preferred over login/proot"
    setup_sb
    install_fake xbps-install xbps-query proot-distro
    cp -- "$ROOT/tests/fake/login-void.sh" "$HOME/login-void.sh"
    chmod +x "$HOME/login-void.sh"
    put_fake list.out <<'EOF'
ii acl-2.4.0_1 Access Control List filesystem support
EOF
    run_cpm list
    a_rc 0
    a_log "CALL xbps-query"
    a_log_not "proot-distro"
    a_log_not "login-void"
    teardown_sb
    t_end
}

t11_backend_login() {
    t_begin "backend detection: login-void.sh wrapper with escaped args"
    setup_sb
    install_fake xbps-query proot-distro
    cp -- "$ROOT/tests/fake/login-void.sh" "$HOME/login-void.sh"
    chmod +x "$HOME/login-void.sh"
    put_fake search.out <<'EOF'
[*] bash-5.3_2 GNU Bourne Again Shell
EOF
    run_cpm search bash
    a_rc 0
    a_out "bash"
    a_log "CALL login-void"
    a_log "ARG:-c"
    a_log "xbps-query -Rs bash"
    a_log_not "CALL proot-distro"
    teardown_sb
    t_end
}

t12_backend_proot() {
    t_begin "backend detection: proot-distro void fallback"
    setup_sb
    install_fake xbps-query proot-distro
    put_fake list.out <<'EOF'
ii acl-2.4.0_1 Access Control List filesystem support
EOF
    run_cpm list
    a_rc 0
    a_log "CALL proot-distro"
    a_log "ARG:login"
    a_log "ARG:void"
    a_log "ARG:--"
    a_log "ARG:xbps-query"
    a_log "ARG:-l"
    teardown_sb
    t_end
}

t13_install_confirm() {
    t_begin "install: dry-run preview, sizes, confirm yes, real -y call"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out <<'EOF'
htop-3.5.3_1 install aarch64 main 2097152 1048576
bash-5.3_2 update aarch64 main 1048576 524288
EOF
    printf 'y\n' > "$SB/input"
    run_cpm_in "$SB/input" install htop bash
    a_rc 0
    a_out "INSTALLED / UPGRADED"
    a_out "+ htop"
    a_out "^ bash"
    a_out "Download:"
    a_out "1.5 MiB"
    a_out "Disk: +3.0 MiB"
    a_out "Package(s) installed/upgraded successfully!"
    a_log "ARG:-n"
    a_log "ARG:-y"
    a_log "CALL xbps-install"
    teardown_sb
    t_end
}

t14_install_simulate() {
    t_begin "install: --simulate does not execute"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out <<'EOF'
htop-3.5.3_1 install aarch64 main 2097152 1048576
EOF
    run_cpm install -s htop </dev/null
    a_rc 0
    a_out "DRY-RUN"
    a_log "ARG:-n"
    a_log_not "ARG:-y"
    teardown_sb
    t_end
}

t15_install_abort() {
    t_begin "install: answering no aborts with exit 0, no real call"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out <<'EOF'
htop-3.5.3_1 install aarch64 main 2097152 1048576
EOF
    printf 'n\n' > "$SB/input"
    run_cpm_in "$SB/input" install htop
    a_rc 0
    a_out "Operation aborted."
    a_log_not "ARG:-y"
    teardown_sb
    t_end
}

t16_install_auto_yes() {
    t_begin "install: -y flag and config auto_yes skip confirmation"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out <<'EOF'
htop-3.5.3_1 install aarch64 main 2097152 1048576
EOF
    run_cpm install -y htop </dev/null
    a_rc 0
    a_out "installed/upgraded successfully"
    reset_log
    mkdir -p "$HOME/.config/cpm"
    printf 'show_banner=false\nauto_yes=true\ncolor=true\nshow_hints=true\n' > "$HOME/.config/cpm/config"
    run_cpm install htop </dev/null
    a_rc 0
    a_out "installed/upgraded successfully"
    a_log "ARG:-y"
    teardown_sb
    t_end
}

t17_install_dry_failure() {
    t_begin "install: dry-run failure propagates exit code"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.err <<'EOF'
ERROR: package 'nope' not found
EOF
    set_rc install_dry 3
    run_cpm install nope </dev/null
    a_rc 3
    a_err "Unable to resolve package dependencies:"
    a_err "not found"
    a_log_not "ARG:-y"
    teardown_sb
    t_end
}

t18_install_already() {
    t_begin "install: empty dry-run means already installed"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out </dev/null
    run_cpm install htop </dev/null
    a_rc 0
    a_out "already installed and up to date"
    a_log_not "ARG:-y"
    teardown_sb
    t_end
}

t19_install_space_arg() {
    t_begin "install: package argument containing a space stays one word"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out <<'EOF'
htop-3.5.3_1 install aarch64 main 2097152 1048576
EOF
    printf 'y\n' > "$SB/input"
    run_cpm_in "$SB/input" install "my pkg"
    a_rc 0
    if ! grep -F -x -q -- "ARG:my pkg" "$FAKE_LOG"; then
        _fail "expected exact log line ARG:my pkg"
    fi
    teardown_sb
    t_end
}

t20_remove_flow() {
    t_begin "remove: preview, freed size, confirm, real call"
    setup_sb
    install_fake xbps-install xbps-remove
    put_fake remove_dry.out <<'EOF'
htop-3.5.3_1 remove aarch64 main 2097152 0
bash-5.3_2 remove aarch64 main 1048576 0
EOF
    printf 'yes\n' > "$SB/input"
    run_cpm_in "$SB/input" remove htop
    a_rc 0
    a_out "REMOVED:"
    a_out "- htop"
    a_out "Disk space to be freed:"
    a_out "3.0 MiB"
    a_out "removed successfully"
    a_log "ARG:-y"
    teardown_sb
    t_end
}

t21_remove_empty_failure() {
    t_begin "remove: empty dry-run and dry-run failure"
    setup_sb
    install_fake xbps-install xbps-remove
    put_fake remove_dry.out </dev/null
    run_cpm remove htop </dev/null
    a_rc 0
    a_out "None of the specified packages are currently installed."
    put_fake remove_dry.err <<'EOF'
ERROR: not installed
EOF
    set_rc remove_dry 2
    run_cpm remove htop </dev/null
    a_rc 2
    a_err "Unable to resolve removal dependencies:"
    teardown_sb
    t_end
}

t22_upgrade_flow() {
    t_begin "upgrade: check, preview, confirm, real -uy call"
    setup_sb
    install_fake xbps-install
    put_fake upgrade_dry.out <<'EOF'
bash-5.3_2 update aarch64 main 2097152 1048576
htop-3.5.3_1 update aarch64 main 1048576 524288
EOF
    printf 'y\n' > "$SB/input"
    run_cpm_in "$SB/input" upgrade
    a_rc 0
    a_out "Checking for system package updates"
    a_out "UPGRADED:"
    a_out "^ bash"
    a_log "ARG:-nu"
    a_log "ARG:-uy"
    a_out "upgraded successfully"
    teardown_sb
    t_end
}

t23_upgrade_empty_simulate_failure() {
    t_begin "upgrade: empty, simulate, and check failure"
    setup_sb
    install_fake xbps-install
    put_fake upgrade_dry.out </dev/null
    run_cpm upgrade </dev/null
    a_rc 0
    a_out "All packages are up to date."
    put_fake upgrade_dry.out <<'EOF'
bash-5.3_2 update aarch64 main 2097152 1048576
EOF
    run_cpm upgrade -s </dev/null
    a_rc 0
    a_out "DRY-RUN"
    a_log_not "ARG:-uy"
    put_fake upgrade_dry.err <<'EOF'
ERROR: repo broken
EOF
    set_rc upgrade_dry 5
    run_cpm upgrade </dev/null
    a_rc 5
    a_err "Upgrade check failed:"
    teardown_sb
    t_end
}

t24_update_flow() {
    t_begin "update: repo summary table and failure exit code"
    setup_sb
    install_fake xbps-install xbps-query
    put_fake update.out </dev/null
    put_fake repos.out <<'EOF'
1423 https://repo-default.voidlinux.org
42 https://crest-ide.github.io/Crest-Packages/aarch64
EOF
    run_cpm update
    a_rc 0
    a_out "Packages"
    a_out "Repository"
    a_out "crest-ide.github.io/Crest-Packages/aarch64"
    a_out "Package database is up to date!"
    a_log "ARG:-S"
    a_log "ARG:-L"
    put_fake update.err <<'EOF'
ERROR: sync failed
EOF
    set_rc update 4
    run_cpm update
    a_rc 4
    a_err "Update failed:"
    teardown_sb
    t_end
}

t25_search_parsing() {
    t_begin "search: installed/available, version split edge cases"
    setup_sb
    install_fake xbps-install xbps-query
    put_fake search.out <<'EOF'
[*] bash-5.3_2 GNU Bourne Again Shell
[-] htop-3.5.3_1 Interactive process viewer
[-] python3-pytest-8.3_1 Python testing framework
[-] a-1-2.0_1 Multi hyphen package
[-] weirdpkg No version here
EOF
    run_cpm search pkg
    a_rc 0
    a_out "Status"
    a_out "installed"
    a_out "available"
    a_out "bash"
    a_out "5.3_2"
    a_out "python3-pytest"
    a_out "8.3_1"
    a_out "a-1"
    a_out "2.0_1"
    a_out "unknown"
    teardown_sb
    t_end
}

t26_search_empty_failures() {
    t_begin "search: empty results (incl. silent-failure quirk) and errors"
    setup_sb
    install_fake xbps-install xbps-query
    put_fake search.out </dev/null
    run_cpm search nothing
    a_rc 0
    a_out "No packages found matching your query."
    set_rc search 9
    run_cpm search nothing
    a_rc 0
    a_out "No packages found matching your query."
    put_fake search.err <<'EOF'
boom
EOF
    run_cpm search nothing
    a_rc 9
    a_err "Search failed: boom"
    teardown_sb
    t_end
}

t27_list_parsing() {
    t_begin "list: rows, total count incl. malformed line, failure"
    setup_sb
    install_fake xbps-install xbps-query
    put_fake list.out <<'EOF'
ii acl-2.4.0_1 Access Control List filesystem support
ii bash-5.3_2 GNU Bourne Again Shell
xx
EOF
    run_cpm list
    a_rc 0
    a_out "acl"
    a_out "2.4.0_1"
    a_out "bash"
    a_out "Total installed packages: 3"
    put_fake list.err <<'EOF'
query exploded
EOF
    set_rc list 6
    run_cpm list
    a_rc 6
    a_err "Failed to retrieve packages:"
    teardown_sb
    t_end
}

t28_ext_lifecycle() {
    t_begin "ext: new/list/duplicate/remove without any XBPS backend"
    setup_sb
    mkdir -p "$SB/emptybin"
    run_cpm_path "$TOOLBIN" ext new foo -n "Foo Ext"
    a_rc 0
    a_exists "$HOME/.crestcode/extensions/foo/extension.json"
    a_exists "$HOME/.crestcode/extensions/foo/index.js"
    a_contains "$HOME/.crestcode/extensions/foo/extension.json" '"id": "foo"'
    a_contains "$HOME/.crestcode/extensions/foo/extension.json" '"name": "Foo Ext"'
    a_contains "$HOME/.crestcode/extensions/foo/index.js" "activate"
    run_cpm_path "$TOOLBIN" ext list
    a_rc 0
    a_out "foo"
    a_out "Foo Ext"
    a_out "Total Crest-IDE extensions: 1"
    run_cpm_path "$TOOLBIN" ext new foo
    a_rc 1
    a_err "already exists"
    run_cpm_path "$TOOLBIN" ext remove foo
    a_rc 0
    a_not_exists "$HOME/.crestcode/extensions/foo"
    run_cpm_path "$TOOLBIN" ext remove foo
    a_rc 1
    a_err "not found"
    teardown_sb
    t_end
}

t29_ext_manifest_cases() {
    t_begin "ext list: missing dir, invalid manifest skipped, manual manifest"
    setup_sb
    run_cpm_path "$TOOLBIN" ext list
    a_rc 0
    a_out "No extensions installed yet."
    mkdir -p "$HOME/.crestcode/extensions/bad-one"
    printf 'this is not json' > "$HOME/.crestcode/extensions/bad-one/extension.json"
    run_cpm_path "$TOOLBIN" ext list
    a_rc 0
    a_out "No valid Crest-IDE extensions found"
    mkdir -p "$HOME/.crestcode/extensions/manual"
    cat > "$HOME/.crestcode/extensions/manual/extension.json" <<'EOF'
{
  "id": "manual",
  "name": "Manual Ext",
  "version": "2.0.0",
  "author": "Tester",
  "description": "Hand written"
}
EOF
    run_cpm_path "$TOOLBIN" ext list
    a_rc 0
    a_out "manual"
    a_out "2.0.0"
    a_out "Hand written"
    teardown_sb
    t_end
}

t30_ext_traversal() {
    t_begin "ext: path traversal ids rejected for new and remove"
    setup_sb
    run_cpm_path "$TOOLBIN" ext new '../evil'
    a_rc 1
    a_err "Invalid extension id"
    a_not_exists "$HOME/.crestcode/evil"
    a_not_exists "$SB/evil"
    run_cpm_path "$TOOLBIN" ext new 'a/b'
    a_rc 1
    run_cpm_path "$TOOLBIN" ext remove '../evil'
    a_rc 1
    run_cpm_path "$TOOLBIN" ext new '..'
    a_rc 1
    teardown_sb
    t_end
}

t31_ext_nojq_fallback() {
    t_begin "ext: manifest fallback parser works without jq in PATH"
    setup_sb
    run_cpm_path "$TOOLBIN_NOJQ" ext new plain --name "Plain Ext"
    a_rc 0
    run_cpm_path "$TOOLBIN_NOJQ" ext list
    a_rc 0
    a_out "plain"
    a_out "Plain Ext"
    a_out "Crest-IDE extension for plain"
    teardown_sb
    t_end
}

t32_spaces_paths() {
    t_begin "paths with spaces: CPM_CONFIG dir and HOME with spaces"
    setup_sb
    mkdir -p "$SB/dir with spaces"
    CPM_CONFIG="$SB/dir with spaces/cfg.conf"
    export CPM_CONFIG
    run_cpm_path "$TOOLBIN" config set color false
    a_rc 0
    run_cpm_path "$TOOLBIN" config get color
    a_out "color: false"
    run_cpm_path "$TOOLBIN" ext new "space ext" --name "Spaced"
    a_rc 0
    a_exists "$HOME/.crestcode/extensions/space ext/extension.json"
    run_cpm_path "$TOOLBIN" ext list
    a_out "space ext"
    run_cpm_path "$TOOLBIN" ext remove "space ext"
    a_rc 0
    teardown_sb
    t_end
}

t33_no_banner_positions() {
    t_begin "--no-banner before/after subcommand suppresses banner"
    setup_sb
    run_cpm_path "$TOOLBIN" --no-banner config list
    a_rc 0
    a_out_not "CPM - Crest-IDE Package Manager"
    run_cpm_path "$TOOLBIN" config list --no-banner
    a_rc 0
    a_out_not "CPM - Crest-IDE Package Manager"
    run_cpm_path "$TOOLBIN" config --no-banner list
    a_rc 0
    a_out_not "CPM - Crest-IDE Package Manager"
    run_cpm_path "$TOOLBIN" config list
    a_out "CPM - Crest-IDE Package Manager"
    teardown_sb
    t_end
}

t34_usage_errors() {
    t_begin "usage errors exit 2 (unknown command/option, missing args)"
    setup_sb
    run_cpm_path "$TOOLBIN" boguscmd
    a_rc 2
    a_err "unrecognized subcommand"
    install_fake xbps-install xbps-query
    run_cpm install --bogus htop
    a_rc 2
    run_cpm install
    a_rc 2
    a_err "required arguments were not provided"
    run_cpm search
    a_rc 2
    run_cpm search one two
    a_rc 2
    run_cpm_path "$TOOLBIN" config bogus
    a_rc 2
    run_cpm_path "$TOOLBIN" config set onlykey
    a_rc 2
    run_cpm_path "$TOOLBIN" ext new
    a_rc 2
    run_cpm_path "$TOOLBIN" ext
    a_rc 2
    teardown_sb
    t_end
}

t35_cluster_flags() {
    t_begin "install: combined short flags -sy"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out <<'EOF'
htop-3.5.3_1 install aarch64 main 2097152 1048576
EOF
    run_cpm install -sy htop </dev/null
    a_rc 0
    a_out "DRY-RUN"
    a_log_not "ARG:-y"
    teardown_sb
    t_end
}

t36_direct_and_symlink() {
    t_begin "direct exec via shebang and via symlink"
    setup_sb
    if [ -x "$CPM_BIN" ]; then
        "$CPM_BIN" --version >"$SB/out" 2>"$SB/err"
        RC=$?
        a_rc 0
        a_eq "cpm 0.2.0" "$(cat "$SB/out")" "direct --version"
        ln -s "$CPM_BIN" "$SB/mycpm"
        PATH="$TOOLBIN" HOME="$HOME" "$SB/mycpm" config path >"$SB/out" 2>"$SB/err"
        RC=$?
        a_rc 0
        a_contains "$SB/out" ".config/cpm/config"
    else
        _fail "bin/cpm is not executable"
    fi
    teardown_sb
    t_end
}

t37_install_failure_real() {
    t_begin "install: real xbps failure propagates exit code"
    setup_sb
    install_fake xbps-install
    put_fake install_dry.out <<'EOF'
htop-3.5.3_1 install aarch64 main 2097152 1048576
EOF
    put_fake install_real.err <<'EOF'
ERROR: disk full
EOF
    set_rc install_real 7
    run_cpm install -y htop </dev/null
    a_rc 7
    a_err "Installation exited with status: exit status: 7"
    teardown_sb
    t_end
}

t38_login_space_escaping() {
    t_begin "login backend: argument with space is single-quoted"
    setup_sb
    cp -- "$ROOT/tests/fake/login-void.sh" "$HOME/login-void.sh"
    chmod +x "$HOME/login-void.sh"
    # xbps-query lives in innerbin (same PATH): detection looks for
    # xbps-install specifically, so login mode is selected, and the fake
    # login script then finds xbps-query via PATH like the real wrapper.
    mkdir -p "$SB/innerbin"
    cp -- "$ROOT/tests/fake/fake-xbps.sh" "$SB/innerbin/xbps-query"
    chmod +x "$SB/innerbin/xbps-query"
    put_fake search.out <<'EOF'
[*] bash-5.3_2 GNU Bourne Again Shell
EOF
    PATH="$FAKEBIN:$SB/innerbin:$TOOLBIN" "$TEST_SHELL" "$CPM_BIN" search "my query" >"$SB/out" 2>"$SB/err"
    RC=$?
    a_rc 0
    a_log "CALL login-void"
    a_log "xbps-query -Rs 'my query'"
    teardown_sb
    t_end
}

t39_ext_package() {
    t_begin "ext package: deterministic .cpm with nested extension/ layout"
    setup_sb
    run_cpm_path "$TOOLBIN" ext new foo -n "Foo Ext"
    a_rc 0
    a_exists "$HOME/.crestcode/extensions/foo/.crest-registry.json"
    _dir="$HOME/.crestcode/extensions/foo"
    run_cpm_path "$TOOLBIN" ext package "$_dir" -o "$SB/foo.cpm"
    a_rc 0
    a_exists "$SB/foo.cpm"
    a_out "sha256: "
    python3 - "$SB/foo.cpm" <<'PYEOF'
import json, sys, zipfile
zf = zipfile.ZipFile(sys.argv[1])
names = zf.namelist()
assert names == ["extension/extension.json", "extension/index.js"], names
m = json.loads(zf.read("extension/extension.json"))
assert m["schemaVersion"] == 1 and m["id"] == "foo" and m["capabilities"] == [], m
PYEOF
    a_eq 0 $? "zip structure check"
    run_cpm_path "$TOOLBIN" ext package "$_dir" -o "$SB/foo2.cpm"
    a_rc 0
    _s1=$(sha256sum -- "$SB/foo.cpm" | awk '{print $1}')
    _s2=$(sha256sum -- "$SB/foo2.cpm" | awk '{print $1}')
    a_eq "$_s1" "$_s2" "package is deterministic"
    teardown_sb
    t_end
}

t40_ext_publish_dryrun() {
    t_begin "ext publish --dry-run: sentinel payload, download URL, license required"
    setup_sb
    run_cpm_path "$TOOLBIN" ext new foo -n "Foo Ext"
    a_rc 0
    _dir="$HOME/.crestcode/extensions/foo"
    run_cpm_path "$TOOLBIN" ext publish "$_dir" --license MIT \
        --repo-url https://github.com/acme/foo --out "$SB/foo-0.1.0.cpm" --dry-run
    a_rc 0
    a_out "crest-publish:v1"
    a_out '"downloadUrl": "https://github.com/acme/foo/releases/download/v0.1.0/foo-0.1.0.cpm"'
    a_out '"publisher": "foo"'
    a_out "canonical_sha256: "
    run_cpm_path "$TOOLBIN" ext publish "$_dir" \
        --repo-url https://github.com/acme/foo --out "$SB/foo.cpm" --dry-run
    a_rc 1
    a_err "missing license"
    teardown_sb
    t_end
}

t41_ext_publish_submit_fake_gh() {
    t_begin "ext publish --submit: creates [publish] issue via gh"
    setup_sb
    run_cpm_path "$TOOLBIN" ext new foo -n "Foo Ext"
    a_rc 0
    cat > "$FAKEBIN/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_LOG"
case "$1" in
    auth) exit 0 ;;
    issue) printf 'https://github.com/Crest-IDE/Extensions-Registry/issues/99\n' ;;
esac
exit 0
EOF
    chmod +x "$FAKEBIN/gh"
    run_cpm ext publish "$HOME/.crestcode/extensions/foo" --license MIT \
        --repo-url https://github.com/acme/foo --out "$SB/foo.cpm" --submit
    a_rc 0
    a_out "issues/99"
    a_log "issue create"
    a_log "[publish] foo"
    teardown_sb
    t_end
}

# ---------------------------------------------------------------- main

printf '%s\n' "CPM regression tests (shell: $TEST_SHELL)"
SB=$(mktemp -d)
t01_syntax
teardown_sb

t02_version_help
t03_config_defaults
t04_config_set_get
t05_config_path_override
t06_config_migration_default
t07_config_migration_explicit
t08_config_invalid_reset
t09_backend_missing
t10_backend_native_preferred
t11_backend_login
t12_backend_proot
t13_install_confirm
t14_install_simulate
t15_install_abort
t16_install_auto_yes
t17_install_dry_failure
t18_install_already
t19_install_space_arg
t20_remove_flow
t21_remove_empty_failure
t22_upgrade_flow
t23_upgrade_empty_simulate_failure
t24_update_flow
t25_search_parsing
t26_search_empty_failures
t27_list_parsing
t28_ext_lifecycle
t29_ext_manifest_cases
t30_ext_traversal
t31_ext_nojq_fallback
t32_spaces_paths
t33_no_banner_positions
t34_usage_errors
t35_cluster_flags
t36_direct_and_symlink
t37_install_failure_real
t38_login_space_escaping
t39_ext_package
t40_ext_publish_dryrun
t41_ext_publish_submit_fake_gh

printf '%s\n' "----------------------------------------"
printf '%d tests, %d passed, %d failed\n' "$N" "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
