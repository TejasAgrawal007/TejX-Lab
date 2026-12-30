#!/usr/bin/env bash
# Runs the hidden test file on nu programs that are already built: seconds a build, no cargo, four at a time.
#
#   quick.sh TESTS.rs BUILDS_DIR [NAME...]     BUILDS_DIR/nu-NAME comes from grade.sh --keep; no NAME means all of them
#
# It works while the test file uses only the standard library and finds nu beside its own target folder (as Sandbox does).
# A helper program from crates/testbins has to lie beside the builds too. Use it after every change of a row. grade.sh is
# still the proof before an upload, because a saved build says nothing about a patch that changed since.
set -u
tests=$(realpath "$1"); builds=$(realpath "$2"); shift 2
box=$(mktemp -d "$(dirname "$builds")/quick.XXXX"); trap 'rm -rf "$box"' EXIT
rustc --edition 2024 --test -o "$box/tests" "$tests" || exit 2
[ $# -gt 0 ] || set -- $(cd "$builds" && ls nu-* | sed 's/^nu-//')
export box builds
one() {
    d=$box/$1; mkdir -p "$d/deps" "$d/tmp"; ln "$builds/nu-$1" "$d/nu" || { echo "$1 | NO BUILD"; return; }
    cp "$box/tests" "$d/deps/t"
    TMPDIR=$d/tmp timeout 300 "$d/deps/t" --test-threads 2 > "$d/log" 2>&1
    grep -q '^test result' "$d/log" || { echo "$1 | THE TEST PROGRAM DIED"; return; }
    echo "$1 | $(grep -c '\.\.\. FAILED' "$d/log") red of $(sed -n 's/^running \([0-9]*\) tests/\1/p' "$d/log") | $(sed -n 's/^test \(.*\) \.\.\. FAILED/\1/p' "$d/log" | sort | tr '\n' ' ')"
}
export -f one
printf '%s\n' "$@" | xargs -P 4 -I{} bash -c 'one {}' | sort
