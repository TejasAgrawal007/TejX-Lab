#!/usr/bin/env bash
# The hidden tests on compiled trees, without Docker: 10 to 30 seconds each. Four at a time is the most that four cores take.
# On a busy machine the 50-second limit of a command gives false failures, so grade again before you believe one.
#
#   TREES=trees grade.sh deliverables/test.patch reference vega1 orion1 ...
set -u
: "${TREES:?}"; TREES=$(realpath "$TREES"); tests=$(realpath "$1"); shift
file=$(sed -n 's#^+++ b/\(tests/e2e/.*\.test\.ts\)$#\1#p' "$tests" | head -1)
one() {
    cd "$TREES/$1" || exit 2
    mkdir -p "$(dirname "$file")"
    awk -v want="+++ b/$file" '/^diff --git /{on=0} on&&/^\+/{print substr($0,2)} $0==want{on=1}' "$tests" > "$file"
    npx vitest run --project e2e "$file" > "$TREES/$1.grade.log" 2>&1
    echo "$1:$(grep -aE '^ +Tests ' "$TREES/$1.grade.log" | sed 's/ \+/ /g')$(grep -a '^ FAIL' "$TREES/$1.grade.log" | sed 's/.* > /; /' | sort -u | tr -d '\n')"
}
export -f one; export TREES tests file
printf '%s\n' "$@" | xargs -P 4 -I{} bash -c 'one {}'
