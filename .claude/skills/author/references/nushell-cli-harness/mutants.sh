#!/usr/bin/env bash
# Every mutant of the reference against the hidden tests, in one tree (about 20 minutes for 105 mutants).
# `olympus.sh mutscan` starts each mutant in a new tree, which rebuilds all of Nushell every time.
#
#   mutants.sh SOLUTION.patch          prints the survivors, each with the line it changed
#
# Uses the settings of grade.sh. A mutant that DOES NOT BUILD proves nothing either way.
set -eu
: "${REPO:?}" "${PIN:?}" "${WORK:?}"
here=$(dirname "$(realpath "$0")"); mkdir -p "$WORK"; out=$(realpath "$WORK")/mutants; rm -rf "$out"; mkdir -p "$out"
python3 "${FPWALL:-$HOME/.olympus/skills/automode/scripts/fpwall.py}" mutgen --repo "$REPO" --pin "$PIN" --solution "$1" --out "$out" --max "${MAX:-200}" | tail -1
mapfile -t list < <(awk -F'\t' -v d="$out" '!/^#/ && NF { print d "/" $1 ".patch" }' "$out/index.tsv")
"$here/grade.sh" "${list[@]}" > "$out/results.txt"
echo "$(grep -c 'DOES NOT BUILD' "$out/results.txt" || true) do not build, $(grep -c '| [1-9][0-9]* red' "$out/results.txt" || true) red, all in $out/results.txt. Survivors:"
awk -F'\t' 'NR == FNR { if (!/^#/) what[$1] = $3 ":" $4 "  " $5; next }
    { split($0, a, " \\| "); if (a[2] == "0 red") print "  " a[1] "  " what[a[1]] }' "$out/index.tsv" "$out/results.txt"
