#!/usr/bin/env bash
# One probe program for each solution, about ten seconds each once the first is built.
#
#   TREE=worktree TARGET=build-folder BINS=folder build.sh pin= reference=solution.patch vega5=run.patch ...
#
# TREE is a worktree at the pin that this script may reset. An empty patch builds the pin. Test files of a patch are left out.
# The `ls` line matters: two trees that share a build folder hand each other stale crates, because cargo compares file times.
set -u
: "${TREE:?}" "${TARGET:?}" "${BINS:?}"; here=$(cd "$(dirname "$0")" && pwd); mkdir -p "$BINS"; BINS=$(realpath "$BINS")
export CARGO_INCREMENTAL=0 CARGO_PROFILE_DEV_DEBUG=0 CARGO_NET_OFFLINE=true CARGO_TARGET_DIR=$(realpath -m "$TARGET")
for pair in "$@"; do
    name=${pair%%=*} patch=${pair#*=}; [ -z "$patch" ] || patch=$(realpath "$patch")
    git -C "$TREE" checkout -q -f . && git -C "$TREE" clean -fdq || exit 2
    [ -z "$patch" ] || git -C "$TREE" apply --exclude='crates/*/tests/*' --exclude=test.sh "$patch" 2>/dev/null || { echo "$name does not apply"; continue; }
    mkdir -p "$TREE/crates/pixi_task_resolve/tests" && cp "$here/probe.rs" "$TREE/crates/pixi_task_resolve/tests/zz_probe.rs"
    (cd "$TREE" && { git diff --name-only; git ls-files -o --exclude-standard; ls crates/pixi_toml_edit/src/*.rs crates/pixi_manifest/src/lib.rs; } | xargs touch
        cargo test --offline --locked --no-run -p pixi_task_resolve --test zz_probe) > "$BINS/$name.log" 2>&1
    program=$(sed -n 's/.*Executable.*(\(.*\))$/\1/p' "$BINS/$name.log")
    [ -n "$program" ] && cp "$program" "$BINS/$name" && echo "$name built" || echo "$name FAILED, see $BINS/$name.log"
done
