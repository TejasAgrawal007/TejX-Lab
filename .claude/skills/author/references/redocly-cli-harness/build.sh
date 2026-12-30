#!/usr/bin/env bash
# One compiled tree for each solution, so that every comparison runs without a new build. About a minute and 550 MB each.
#
#   REPO=repo PIN=<commit> TREES=trees build.sh pin= reference=deliverables/solution.patch vega1=fp/runs/.../solution-patch.patch
#
# REPO needs `npm ci` done once. A tree that exists is left alone. The packages link to each other inside node_modules, so
# each tree gets its own copy: with one shared node_modules every tree would run the code of REPO.
set -u
: "${REPO:?}" "${PIN:?}" "${TREES:?}"; mkdir -p "$TREES"; TREES=$(realpath "$TREES"); REPO=$(realpath "$REPO")
for pair in "$@"; do
    name=${pair%%=*} patch=${pair#*=} tree=$TREES/${pair%%=*}
    [ -d "$tree" ] && { echo "$name exists"; continue; }
    [ -z "$patch" ] || patch=$(realpath "$patch")
    git -C "$REPO" worktree add -q --detach "$tree" "$PIN" || exit 2
    (cd "$REPO" && find . -name node_modules -prune -not -path './.git/*') | while read -r found; do
        mkdir -p "$tree/$(dirname "$found")" && cp -a "$REPO/$found" "$tree/$found"; done
    [ -z "$patch" ] || git -C "$tree" apply --exclude='tests/*' --exclude=test.sh "$patch" || { echo "$name does not apply"; continue; }
    (cd "$tree" && npm run compile) > "$TREES/$name.log" 2>&1 && echo "$name built" || echo "$name FAILED, see $TREES/$name.log"
done
