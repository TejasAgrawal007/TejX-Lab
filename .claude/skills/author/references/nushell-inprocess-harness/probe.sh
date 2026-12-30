#!/usr/bin/env bash
# Runs one-line Nushell scripts inside one build, without starting a shell for each: about 500 a minute.
#
#   probe.sh TREE TARGET DIR NAME     runs every DIR/*.txt in TREE and writes DIR/<set>.NAME.out
#
# TREE is a Nushell checkout with one solution applied, TARGET its own cargo target folder. Different trees can run
# at the same time, two calls on one target folder cannot. Copy a warm target folder instead of building again.
set -u
here=$(cd "$(dirname "$0")" && pwd); tree=$(realpath "$1"); export CARGO_TARGET_DIR=$(realpath -m "$2")
dir=$(realpath "$3"); name=$4
export CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0 CARGO_TERM_COLOR=never
file=$tree/crates/nu-cmd-lang/tests/zz_probe.rs
trap 'rm -f "$file"' EXIT
cp "$here/zz_probe.rs" "$file"; cd "$tree" || exit 2
for scripts in "$dir"/*.txt; do
    out=$dir/$(basename "$scripts" .txt).$name.out
    NU_PROBE=$scripts cargo nextest run --locked -p nu-protocol -p nu-command -p nu-cmd-lang --test zz_probe --no-capture > "$out.log" 2>&1
    grep -E -A1 '^[^ ].* # ' "$out.log" | grep -v '^--$' > "$out"
    want=$(grep -c . "$scripts"); got=$(grep -c '^    => ' "$out")
    if [ "$want" = "$got" ]; then rm -f "$out.log"; else echo "$name: $(basename "$scripts") answered $got of $want scripts, see $out.log" >&2; fi
done
