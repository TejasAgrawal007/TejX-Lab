#!/usr/bin/env bash
# spec-gap.sh — list the spec gaps a clone admits to: the places where the code says a part of a
# published standard or a documented feature is unsupported, unimplemented or partial. A gap is a
# seed like an issue is (2026-10-14: 59 of 107 accepted problems in one measured set, and 6 of the 7
# accepted in the first half of October 2026, carried no GitHub issue; their asks were the missing
# half of a standard the repository already half-implemented - ISO 8601 beyond RFC 3339, FormCalc
# predicates in SOM paths, enhanced LRC word timing, TAP 14 subtests, gettext plural entries). The
# gates do not change: the mechanism must still be unclaimed (pr-overlap.sh with the spec's terms),
# dense, survivable and one ask; the deliverable names the repo, the spec section and the landing file.
#
# Usage: spec-gap.sh <clone dir> [-n N] [-x 'extra|regex']   (prints path:line: text, then a per-file count)
#   -n N   lines kept per file (default 6)       -x RE  an extra alternation appended to the marker regex
set -euo pipefail
dir=${1:?usage: spec-gap.sh <clone dir> [-n N] [-x RE]}; shift || true
n=6; extra=""
while getopts n:x: o; do case $o in n) n=$OPTARG ;; x) extra=$OPTARG ;; esac; done
RE='not (yet )?(supported|implemented|handled)|unsupported|unimplemented|only supports?|partial(ly)? (support|implement)|TODO\(?[^)]*\)?:? *(support|implement|handle)|RFC ?[0-9]{3,5}|ISO ?[0-9]{4,5}|per the spec|spec(ification)? (says|requires|section)'
[ -n "$extra" ] && RE="$RE|$extra"
cd "$dir"
if [ -e .git ]; then   # the clone itself (a snapshot inside another repo must use plain grep: git grep reads the index)
  git grep -nIiE "$RE" -- ':!*test*' ':!*spec*' ':!*_test.*' ':!*vendor/*' ':!*node_modules/*' ':!*.md' ':!*.txt' ':!*.lock' ':!*.json' ':!*.yaml' ':!*.yml' ':!*.html' ':!*CHANGELOG*' ':!.github/*' ':!docs/*' ':!*playground*' ':!*example*' 2>/dev/null
else   # a snapshot without .git: plain grep with the same exclusions
  grep -rnIiE "$RE" . --exclude-dir=.git --exclude-dir=.git-snapshot --exclude-dir=.github --exclude-dir=docs --exclude-dir=vendor --exclude-dir=node_modules --exclude-dir='*test*' --exclude-dir=spec --exclude-dir='*playground*' --exclude-dir='*example*' --exclude='*_test.*' --exclude='*.md' --exclude='*.txt' --exclude='*.lock' --exclude='*.json' --exclude='*.yaml' --exclude='*.yml' --exclude='*.html' --exclude='*CHANGELOG*' 2>/dev/null | sed 's|^\./||'
fi > /tmp/spec-gap.$$ || true
awk -F: -v n="$n" '{ c[$1]++; if (c[$1] <= n) print }' /tmp/spec-gap.$$
echo "# files with gap markers (all hits; $n shown per file), most first:"
cut -d: -f1 /tmp/spec-gap.$$ | sort | uniq -c | sort -rn | head -25 | awk '{printf "#   %4d  %s\n", $1, $2}'
rm -f /tmp/spec-gap.$$
