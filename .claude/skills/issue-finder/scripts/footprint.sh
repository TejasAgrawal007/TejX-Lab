#!/usr/bin/env bash
#
# footprint.sh - count the SITES a mechanism reaches in a clone (survivability S7, the
# long-run footprint) and the base suite that sits on them.
#
# The breadth that tends to reach the length row (every Orion solve at 256K or more; every
# Orion run when none solves) is sites, never rules. There is no fixed local file or turn target;
# /author later runs the Orion-matched local probe and requires useful headroom. The same
# obligation carried through N real consumers counts once for the platform's requirement
# count and N times for the solver's work. This script turns "the mechanism has many
# consumers" into a number read from the clone: for every term (a symbol, a function, a
# config key, a format name) it lists the production files that mention it, groups them
# by package (the first two path components), and counts the test functions in the
# touched packages - the base suite the natural first fix has to keep green.
#
# Usage:
#   footprint.sh <clone> -t <term> [-t <term> ...] [-x <exclude-regex>] [-v]
#     -t   a term the mechanism's consumers mention (extended regex, case-sensitive);
#          pass the symbol the fix must call, the struct it must extend, the key it reads
#     -x   extra path regex to exclude (vendor, generated, fixtures)
#     -v   list every matching file, not only the per-package counts
#
# Prints: per term, the production files and packages that mention it; the union; the
# test functions in the touched packages; and one verdict line against the S7 band
# (5-7 production files in 2 or more packages: the band of the twenty acceptances of late October
# 2026, which ran 2-10 files in 1-5 packages, median 6 in 3; the old 8-12 described none of
# them). The number is evidence for section 15
# and the context block's Footprint line; it is never a reason to pad.
#
# Needs git (for `git grep`) or falls back to grep -r on a snapshot without .git.

set -u

TEST_RE='(^|/)(tests?|testdata|__tests__|spec|fixtures?|e2e)(/|$)|_test\.go$|(^|/)test_[^/]*\.py$|_test\.py$|\.test\.[tj]sx?$|\.spec\.[tj]sx?$|(^|/)conftest\.py$'
SKIP_RE='\.(md|rst|txt|adoc|json|ya?ml|toml|lock|sum|svg|png|jpg|gif|html|css|csv|pdf)$|(^|/)docs?/|CHANGELOG|(^|/)vendor/|(^|/)node_modules/|(^|/)third_party/|(^|/)target/|(^|/)dist/|(^|/)build/|\.min\.js$|_pb2?\.py$|\.pb\.go$|\.generated\.|(^|/)generated/'
TESTFN_RE='^[[:space:]]*(func Test|(async[[:space:]]+)?def test_|#\[(tokio::|rstest::)?test\]|(it|test)\(|func \(.*\) Test)'

clone=""; terms=(); extra=""; verbose=0
while [ $# -gt 0 ]; do
  case "$1" in
    -t) terms+=("$2"); shift 2 ;;
    -x) extra="$2"; shift 2 ;;
    -v) verbose=1; shift ;;
    -h|--help) sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) clone="$1"; shift ;;
  esac
done
[ -n "$clone" ] && [ -d "$clone" ] || { echo "footprint.sh: clone directory missing" >&2; exit 2; }
[ "${#terms[@]}" -gt 0 ] || { echo "footprint.sh: at least one -t term" >&2; exit 2; }

list_files() {  # every tracked text file, or every file on a snapshot
  if [ -e "$clone/.git" ]; then git -C "$clone" ls-files; else (cd "$clone" && find . -type f | sed 's|^\./||'); fi
}
grep_term() {  # files mentioning the term
  if [ -e "$clone/.git" ]; then git -C "$clone" grep -l -I -E -e "$1" -- . 2>/dev/null
  else (cd "$clone" && grep -r -l -I -E -e "$1" . 2>/dev/null | sed 's|^\./||'); fi
}
# a package is the first two path components, except that a crate or project root with src/ or lib/
# as its second component is the package itself (pdf/src/x.rs and pdf/tests/x.rs are one crate)
pkg_of() { awk -F/ '{ if (NF >= 3 && $2 != "src" && $2 != "lib") print $1"/"$2; else if (NF >= 2) print $1; else print "(root)" }'; }

all_prod=""; all_test=""
for t in "${terms[@]}"; do
  hits=$(grep_term "$t" | grep -v -E "$SKIP_RE" | { [ -n "$extra" ] && grep -v -E "$extra" || cat; })
  prod=$(printf '%s\n' "$hits" | grep -v -E "$TEST_RE" | sed '/^$/d')
  test=$(printf '%s\n' "$hits" | grep -E "$TEST_RE" | sed '/^$/d')
  np=$(printf '%s\n' "$prod" | sed '/^$/d' | wc -l | tr -d ' '); nt=$(printf '%s\n' "$test" | sed '/^$/d' | wc -l | tr -d ' ')
  npk=$(printf '%s\n' "$prod" | sed '/^$/d' | pkg_of | sort -u | wc -l | tr -d ' ')
  printf 'term %-28s production files %3s in %2s packages; test files %3s\n' "$t" "$np" "$npk" "$nt"
  if [ "$verbose" = 1 ]; then printf '%s\n' "$prod" | sed '/^$/d' | sed 's/^/    /'; fi
  all_prod="$all_prod"$'\n'"$prod"; all_test="$all_test"$'\n'"$test"
done
uprod=$(printf '%s\n' "$all_prod" | sed '/^$/d' | sort -u); utest=$(printf '%s\n' "$all_test" | sed '/^$/d' | sort -u)
nprod=$(printf '%s\n' "$uprod" | sed '/^$/d' | wc -l | tr -d ' ')
pkgs=$(printf '%s\n' "$uprod" | sed '/^$/d' | pkg_of | sort | uniq -c | sort -rn)
npkg=$(printf '%s\n' "$pkgs" | sed '/^$/d' | wc -l | tr -d ' ')
echo "union: $nprod production files in $npkg packages"
printf '%s\n' "$pkgs" | sed '/^$/d' | awk '{printf "    %-40s %s files\n", $2, $1}'
# the base suite on the touched packages: test functions anywhere under those packages (Rust keeps
# unit tests inside src files, the others in test files; the regex matches only test definitions)
touched=$(printf '%s\n' "$uprod" | sed '/^$/d' | pkg_of | sort -u)
nfn=0; nfiles=0
while IFS= read -r p; do
  [ -n "$p" ] || continue
  for f in $(list_files | { if [ "$p" = "(root)" ]; then grep -v '/'; else grep -E "^$p(/|$)"; fi; } | grep -v -E "$SKIP_RE"); do
    c=$(grep -c -E "$TESTFN_RE" "$clone/$f" 2>/dev/null | head -1); c=${c:-0}
    [ "$c" -gt 0 ] 2>/dev/null && { nfn=$((nfn + c)); nfiles=$((nfiles + 1)); }
  done
done <<< "$touched"
suite_scope="on the touched packages"
if [ "$nfn" -eq 0 ]; then  # a central test tree (bluesky/test, tests/) sits outside the touched packages: count it repo-wide
  for f in $(list_files | grep -E "$TEST_RE" | grep -v -E "$SKIP_RE"); do
    c=$(grep -c -E "$TESTFN_RE" "$clone/$f" 2>/dev/null | head -1); c=${c:-0}
    [ "$c" -gt 0 ] 2>/dev/null && { nfn=$((nfn + c)); nfiles=$((nfiles + 1)); }
  done
  suite_scope="repo-wide (no test tree under the touched packages)"
fi
echo "base suite $suite_scope: $nfn test functions in $nfiles files"
# The record of late October 2026 (twenty acceptances): 2-10 files in 1-5 packages, median 6 in 3; two
# 2-file problems produced long runs on density alone, so under 5 is THIN (a dense core carries it), not a kill.
verdict="THIN (under 5: accepted only with a dense core - two 2-file acceptances held Nova's four-run average at 536K and 884K)"
[ "$nprod" -ge 5 ] && [ "$npkg" -ge 2 ] && verdict="IN BAND"
[ "$nprod" -ge 8 ] && verdict="WIDE-OK (8-10: accepted; cut a consumer whose hunk is thin)"
[ "$nprod" -gt 10 ] && verdict="WIDE (over 10: cut consumers, or the ask is width)"
[ "$npkg" -lt 2 ] && [ "$nprod" -ge 5 ] && verdict="ONE PACKAGE (the mechanism has no consumer outside its package; the walk is a module, not a crossing)"
echo "S7 footprint: $nprod files / $npkg packages against 5-7 in 2+ (2-10 accepted) = $verdict (the sites a solver reads; the files it changes may be fewer); base suite $nfn tests (hundreds expected)"
# READ LOAD drivers. Historical runs show that turns come from the files a solver must read, the end-to-end
# verification runs the behaviour forces and the reasoning an invariant costs. Their old 3.8K-per-turn
# conversion is not the current gate: author runs the Orion-matched local probe against 256K directly. Big modules
# are read in ranges, so their bytes matter through the number of read steps they cause, not per KB; the KB and
# the 530-tokens-per-line-numbered-read figure stay here as the driver's size, not as the formula.
kb_total=0; sizes=""
while IFS= read -r f; do
  [ -n "$f" ] && [ -f "$clone/$f" ] || continue
  b=$(wc -c < "$clone/$f" | tr -d ' '); kb_total=$((kb_total + b)); sizes="$sizes$b\t$f\n"
done <<< "$uprod"
kb=$((kb_total / 1024)); read_tok=$((kb * 850))
echo "read load: $kb KB over the $nprod files (~$((kb * 530)) tokens at one line-numbered read, ~$read_tok with re-reads); largest:"
printf "$sizes" | sort -rn | head -5 | awk -F'\t' '{printf "    %6d KB  %s\n", $1/1024, $2}'
echo "S19 drivers: $nprod production sites in $npkg packages, $kb KB across those sites, base suite $nfn tests; add the files a solver must discover, the end-to-end verification cycles and the invariant reasoning. No fixed turn conversion is a gate. At authoring, orionprobe runs gpt-6.2-astra at high, grades the tree, and estimates the peak request directly against 256K with headroom; the paid platform Orion run is authoritative"
