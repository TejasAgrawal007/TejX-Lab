#!/usr/bin/env bash
# mutone.sh - how one mutant's harness result is booked (cmd__mutone in olympus.sh), with _replay_run stubbed:
# a synthetic build-failure report is nobuild, a short report with no failure is a survivor, a run that
# stopped part-way is a kill. Exit 1 on any mismatch.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); fail=0; n=0
ws=$(mktemp -d "${TMPDIR:-/tmp}/mutone.XXXXXX"); mkdir -p "$ws/fp/mutants"
printf '# mid\tkind\tfile\tline\twhat\nm1\thunk\tsrc/a.java\t-1,2 +1,3\thunk left out\n' > "$ws/fp/mutants/index.tsv"
fn=$(awk '/^cmd__mutone\(\) \{/{f=1} f{print} f && /^\}/{exit}' "$HERE/../olympus.sh")
[ -n "$fn" ] || { echo "FAIL cmd__mutone not found in olympus.sh"; exit 1; }
eval "$fn"
_replay_run() { printf '%s\n' "$STUB"; }
check() {  # <label> <stub line: res total failed names msgs where> <control cases> <expected result column>
  local label="$1" got; n=$((n+1)); STUB="$2"; export MUT_N0="$3" MUT_WS="$ws" MUT_PIN=p MUT_TP=t MUT_IMAGE= MUT_BUDGET=60 MUT_T0=10
  rm -f "$ws/fp/mutants/results/m1.row"; ( cmd__mutone m1 >/dev/null )
  got=$(cut -f6 "$ws/fp/mutants/results/m1.row" 2>/dev/null)
  if [ "$got" = "$4" ]; then printf 'ok   %s -> %s\n' "$label" "$got"; else printf 'FAIL %s: expected [%s] got [%s]\n' "$label" "$4" "$got"; fail=1; fi
}
T=$'\t'
check "a synthetic build-failure report (1 case, failed)" "ok${T}1${T}1${T}CompleteReports${T}build failed${T}-" 9 "nobuild(1 of 9 cases)"
check "the whole suite ran, some failed" "ok${T}9${T}3${T}a,b,c${T}-${T}-" 9 "killed(3/9)"
check "the whole suite ran, none failed" "ok${T}9${T}0${T}-${T}-${T}-" 9 "SURVIVED"
check "fewer cases, none failed (a survivor, not nobuild)" "ok${T}7${T}0${T}-${T}-${T}-" 9 "SURVIVED"
check "fewer cases, some passed (stopped part-way: a kill)" "ok${T}4${T}1${T}a${T}panic${T}-" 9 "killed(1/4)"
check "no control count (older callers)" "ok${T}1${T}1${T}CompleteReports${T}-${T}-" "" "killed(1/1)"
check "no report" "no-report${T}0${T}0${T}-${T}-${T}-" 9 "nobuild(no report)"
check "timeout" "timeout${T}0${T}0${T}-${T}-${T}-" 9 "killed(timeout)"
rm -rf "$ws"
echo "mutone: $n case(s), $([ $fail = 0 ] && echo ok || echo FAILED)"
exit $fail
