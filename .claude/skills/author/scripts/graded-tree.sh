#!/usr/bin/env bash
# Lays a solver's patch out the way Shipd grades it: every test file that the pin already has goes back to the pin's bytes.
#
#   graded-tree.sh TREE PIN SOLVER.patch [TEST.patch]     TREE is a checkout that may be thrown away
#   graded-tree.sh --list PIN SOLVER.patch                only names the test files that would go back (run in the repository)
#
# Use it before the EXISTING suite runs on any solver's patch, a blind local one included. A solver that renames a private
# function and updates the test that calls it passes on its own tree and fails to compile on Shipd's (pixi #6756, gVisor
# #3525 and #5270). New test files of the solver stay, as they do there. Unit tests and snapshots inside source files stay too.
# What counts as a test file is read off the graders' reports on pixi #6756. Give TESTS_RE another pattern if a report
# on your repository names other files.
set -euo pipefail
: "${TESTS_RE:=(^|/)(tests?|__tests__|testdata)/|(^|/)tests?\.[a-z]+$|(^|/)test_[^/]*\.[a-z]+$|_tests?\.[a-z]+$|\.(test|spec)\.[a-z]+$}"
touched() { sed -nE 's#^diff --git a/(.*) b/.*#\1#p' "$1" | sort -u | { grep -E "$TESTS_RE" || true; } | while read -r f; do ! git cat-file -e "$2:$f" 2>/dev/null || echo "$f"; done; }
if [ "${1:-}" = --list ]; then touched "$3" "$2"; exit; fi
tree=$1 pin=$2 patch=$(realpath "$3") tests=${4:+$(realpath "$4")}
cd "$tree"; git checkout -q -f --detach "$pin"; git clean -fdq
new=(); if [ -n "$tests" ]; then while read -r f; do new+=("--exclude=$f"); done < <(sed -nE 's#^\+\+\+ b/##p' "$tests"); fi
git apply "${new[@]}" "$patch"
back=$(touched "$patch" "$pin"); if [ -n "$back" ]; then xargs -d '\n' git checkout -q "$pin" -- <<< "$back"; fi
[ -z "$tests" ] || git apply "$tests"
echo "restored: ${back:-nothing}" | tr '\n' ' '; echo
