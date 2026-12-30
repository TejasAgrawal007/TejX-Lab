#!/usr/bin/env bash
# Is there a test for a repair of the reference? The solution from BEFORE the repair has to fail the finished tests.
#
#   repair-check.sh TREE PIN BEFORE.patch TEST.patch [command]     TREE is a checkout that may be thrown away
#
# The command runs in TREE and defaults to ./test.sh --output_path ../repair-check.xml new. Exit 0: the old solution fails, so
# the repair has a row (read which one: it must be the row of this repair). Exit 1: it passes, so any solver may ship the fault.
# Several repairs at once hide each other: give each its own BEFORE.patch, with only that repair taken back.
#   git log --format=%h -- deliverables/solution.patch      then   git show <commit>:<path>/deliverables/solution.patch > before.patch
# On pixi #3835 a repair of the reference had no row. Trial QA struck three passes for the same fault, about 290 tokens later.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); tree=$1 pin=$2 before=$(realpath "$3") tests=$(realpath "$4"); shift 4
"$here/graded-tree.sh" "$tree" "$pin" "$before" "$tests" || { echo "the old solution or the tests do not apply"; exit 2; }
cd "$tree" || exit 2
if [ $# = 0 ]; then set -- ./test.sh --output_path ../repair-check.xml new; fi
"$@" > ../repair-check.log 2>&1; code=$?
grep -E '(\.\.\. FAILED|^--- FAIL|^FAILED )' ../repair-check.log | sort -u | head -20
if [ $code = 0 ]; then echo "MISSING: the solution from before the repair passes every test"; exit 1; fi
echo "the old solution fails (exit $code). Check that a row above belongs to this repair; a build error is no answer: ../repair-check.log"
