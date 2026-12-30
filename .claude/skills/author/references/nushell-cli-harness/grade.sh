#!/usr/bin/env bash
# Runs the hidden tests on any number of solver patches, one after the other, in one tree.
#
#   grade.sh [--keep DIR] PATCH...     prints "name | N red | the red tests" for each patch, or why it has no verdict
#
# Set REPO (a clone that has the pin), PIN, TESTS (test.patch) and WORK (a scratch folder) first.
# --keep also saves each build as DIR/nu-<name>, for compare.py.
# TARGET names another cargo target folder (default WORK/target). Never run two of these on one target folder.
# The first build takes minutes; after that a patch takes 15 to 45 seconds.
set -u
: "${REPO:?}" "${PIN:?}" "${TESTS:?}" "${WORK:?}"
keep=
if [ "${1:-}" = --keep ]; then keep=$(realpath -m "$2"); mkdir -p "$keep"; shift 2; fi
mkdir -p "$WORK"; WORK=$(realpath "$WORK"); tests=$(realpath "$TESTS"); tree=$WORK/tree
export CARGO_TARGET_DIR=${TARGET:-$WORK/target} CARGO_PROFILE_DEV_DEBUG=0
[ -d "$tree" ] || git -C "$REPO" worktree add -q --detach "$tree" "$PIN" || exit 2
clean() { git -C "$tree" reset -q --hard "$PIN" && git -C "$tree" clean -fdq; }
touch "$WORK/changed-files"
for patch in "$@"; do
    name=$(basename "$patch" .patch); patch=$(realpath "$patch"); log=$WORK/$name.log
    clean
    git -C "$tree" apply "$patch" || { echo "$name | THE PATCH DOES NOT APPLY"; continue; }
    git -C "$tree" apply "$tests" || { echo "$name | THE TESTS DO NOT APPLY"; continue; }
    # cargo compares file times, not contents. Without this a patch can be graded on the build of the one before it.
    sed -n 's#^[+-][+-][+-] [ab]/##p' "$patch" >> "$WORK/changed-files"; sort -uo "$WORK/changed-files" "$WORK/changed-files"
    (cd "$tree" && while read -r f; do [ ! -e "$f" ] || touch "$f"; done < "$WORK/changed-files")
    (cd "$tree" && ./test.sh --output_path "$WORK/$name.xml" new) > "$log" 2>&1
    if grep -q '^error' "$log"; then echo "$name | DOES NOT BUILD | $(grep -m1 '^error' "$log")"; continue; fi
    if grep -q '^FAILED harness::' "$log"; then echo "$name | REFUSED by test.sh | $(sed -n 's/^FAILED harness:://p' "$log" | head -1)"; continue; fi
    if ! grep -qE '^test result:|cases, 0 failed' "$log"; then echo "$name | THE TEST PROGRAM DIED, so its red tests are not verdicts | $log"; continue; fi
    echo "$name | $(grep -c '^FAILED' "$log") red | $(sed -n 's/^FAILED .*::\([^ ]*\) .*/\1/p' "$log" | tr '\n' ' ')"
    if [ -n "$keep" ]; then
        (cd "$tree" && cargo build --locked --offline -q -p nu --bin nu) && cp "$CARGO_TARGET_DIR/debug/nu" "$keep/nu-$name"
    fi
done
clean
