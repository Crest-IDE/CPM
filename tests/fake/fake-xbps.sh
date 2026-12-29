#!/bin/sh
# Fake XBPS tool dispatcher for the CPM regression tests.
# Installed under the names xbps-install / xbps-remove / xbps-query /
# proot-distro. Behaviour is driven by $FAKE_DIR/<key>.out|.err|.rc files
# and every call is logged to $FAKE_LOG as:
#   CALL <tool>
#   ARG:<arg>          (one per argument, preserves spaces/boundaries)

tool=${0##*/}
if [ -n "${FAKE_LOG:-}" ]; then
    {
        printf 'CALL %s\n' "$tool"
        for _a in "$@"; do
            printf 'ARG:%s\n' "$_a"
        done
    } >> "$FAKE_LOG"
fi

if [ "$tool" = proot-distro ]; then
    # proot-distro login void -- <tool> <args...>
    [ "$1" = login ] && shift
    [ "$1" = void ] && shift
    [ "$1" = -- ] && shift
    exec "$@"
fi

key=unexpected
case "$tool" in
    xbps-install)
        for _a in "$@"; do
            case "$_a" in
                -S) key=update ;;
                -nu) key=upgrade_dry ;;
                -uy) key=upgrade_real ;;
                -n) [ "$key" = unexpected ] && key=install_dry ;;
                -y) [ "$key" = unexpected ] && key=install_real ;;
            esac
        done
        ;;
    xbps-remove)
        key=remove_real
        for _a in "$@"; do
            [ "$_a" = -n ] && key=remove_dry
        done
        ;;
    xbps-query)
        case "$1" in
            -Rs) key=search ;;
            -l) key=list ;;
            -L) key=repos ;;
        esac
        ;;
esac

if [ "$key" = unexpected ]; then
    printf 'fake-xbps: unexpected invocation: %s %s\n' "$tool" "$*" >&2
    exit 99
fi

[ -f "$FAKE_DIR/$key.out" ] && cat -- "$FAKE_DIR/$key.out"
[ -f "$FAKE_DIR/$key.err" ] && cat -- "$FAKE_DIR/$key.err" >&2

_rc=0
if [ -f "$FAKE_DIR/$key.rc" ]; then
    _rc=$(cat -- "$FAKE_DIR/$key.rc")
    case "$_rc" in
        ''|*[!0-9]*) _rc=0 ;;
    esac
fi
exit "$_rc"
