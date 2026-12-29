#!/bin/sh
# Fake ~/login-void.sh for the CPM regression tests.
# Logs the call, then runs the -c command string (test code only) or
# execs the given command directly, exactly like the real wrapper is
# expected to do inside the Void rootfs.
if [ -n "${FAKE_LOG:-}" ]; then
    {
        printf 'CALL login-void\n'
        for _a in "$@"; do
            printf 'ARG:%s\n' "$_a"
        done
    } >> "$FAKE_LOG"
fi

if [ "$1" = "-c" ]; then
    shift
    exec sh -c "$1"
fi
exec "$@"
