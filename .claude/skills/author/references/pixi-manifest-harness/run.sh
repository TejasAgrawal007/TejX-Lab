#!/usr/bin/env bash
# The cases on each program: BINS=folder run.sh CASES OUT NAME...   Then compare_builds.py groups OUT reference,NAME,...
# SINGLE=1 gives every case a process of its own. Use it for the large set: a stack overflow ends the whole program.
set -u
: "${BINS:?}"; cases=$1 out=$2; shift 2; mkdir -p "$out"
for name in "$@"; do
    if [ -z "${SINGLE:-}" ]; then
        PROBE_CASES=$cases PROBE_OUT=$out/$name timeout 600 "$BINS/$name" -q > /dev/null 2>&1 || echo "$name crashed: use SINGLE=1"
    else
        : > "$out/$name"; part=$(mktemp -d)
        python3 -I -c 'import sys
for number, record in enumerate(open(sys.argv[1]).read().split("\x1e")): open(f"{sys.argv[2]}/{number:04}", "w").write(record)' "$cases" "$part"
        for one in "$part"/*; do
            start=$(date +%s%N)
            PROBE_CASES=$one PROBE_OUT=$part.out timeout 120 "$BINS/$name" -q > /dev/null 2>&1 && cat "$part.out" >> "$out/$name" ||
                printf '%s\x1fCRASH\x1f\x1f\x1e' "$(cut -d $'\x1f' -f1 "$one" | head -1)" >> "$out/$name"
            [ -z "${TIME:-}" ] || echo "$name $(cut -d $'\x1f' -f1 "$one" | head -1) $((($(date +%s%N) - start) / 1000000)) ms"
        done
        rm -rf "${part:?}" "${part:?}.out"
    fi
done
