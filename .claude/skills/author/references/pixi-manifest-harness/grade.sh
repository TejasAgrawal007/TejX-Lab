#!/usr/bin/env bash
# The hidden tests on saved solutions, without Docker: about 20 seconds each, 90 with the tests of the command line.
#
#   TREE=worktree TARGET=build-folder TESTS=test.patch [CLI=1] grade.sh pin= reference=solution.patch vega5=run.patch ...
#   ... DESIGNS=designs.py grade.sh design=NAME ...     a wrong design: the script gets NAME and edits the reference in TREE
#
# With DESIGNS, SOLUTION is the reference patch, and `python3 designs.py --list` prints the names. Every wrong design must
# fail a test. "overflow" counts as failing: it ends the test program, so its other tests are missing from the numbers.
set -u
: "${TREE:?}" "${TARGET:?}" "${TESTS:?}"; TESTS=$(realpath "$TESTS")
export CARGO_INCREMENTAL=0 CARGO_PROFILE_DEV_DEBUG=0 CARGO_NET_OFFLINE=true CARGO_TARGET_DIR=$(realpath -m "$TARGET")
wanted=$(sed -n 's#^+++ b/crates/\([^/]*\)/tests/\([^/]*\)\.rs$#\1 \2#p' "$TESTS" | { [ -n "${CLI:-}" ] && cat || grep -v '^pixi_cli '; } | sort)
arguments=$(awk '{ if ($1 != last) printf " -p %s", $1; last = $1; printf " --test %s", $2 }' <<< "$wanted")
log=$(mktemp)
for pair in "$@"; do
    name=${pair%%=*} patch=${pair#*=} started=$SECONDS
    [ "$name" = design ] && { name=$patch; patch=${SOLUTION:?}; design=1; } || design=
    [ -z "$patch" ] || patch=$(realpath "$patch")
    git -C "$TREE" checkout -q -f . && git -C "$TREE" clean -fdq || exit 2
    [ -z "$patch" ] || git -C "$TREE" apply --exclude='crates/*/tests/*' --exclude=test.sh "$patch" 2>/dev/null || { echo "$name does not apply"; continue; }
    [ -z "$design" ] || (script=$(realpath "$DESIGNS"); cd "$TREE" && python3 "$script" "$name") || { echo "$name: the design no longer applies"; continue; }
    git -C "$TREE" apply "$TESTS" || exit 2
    (cd "$TREE" && { git diff --name-only; git ls-files -o --exclude-standard; ls crates/pixi_toml_edit/src/*.rs crates/pixi_manifest/src/lib.rs; } | xargs touch
        # shellcheck disable=SC2086
        timeout 1200 cargo test --offline --locked --no-fail-fast $arguments) > "$log" 2>&1
    echo "$name $(grep -c '^test .* ok$' "$log") passed, $(grep -c '^test .* FAILED$' "$log") failed, $(grep -c 'overflowed its stack' "$log") overflow, $(grep -cE '^error(\[|: could not compile)' "$log") build errors, $((SECONDS - started)) s: $(sed -n 's/^test \(.*\) \.\.\. FAILED$/\1/p' "$log" | tr '\n' ' ')"
done
rm -f "$log"
