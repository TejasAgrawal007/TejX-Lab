#!/usr/bin/env bash
# nearone.sh - the testLog reader behind failmap / closest / nearmiss (cmd__nearone in olympus.sh), on
# synthetic logs: the counts and the failing-test names it must read. Exit 1 on any mismatch.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); fail=0; n=0
py=$(mktemp "${TMPDIR:-/tmp}/nearone.XXXXXX.py")
python3 - "$HERE/../olympus.sh" "$py" <<'PY'
import sys
s = open(sys.argv[1]).read()
i = s.index('cmd__nearone()'); j = s.index("python3 -c '", i) + len("python3 -c '"); k = s.index("\n' \"$run\"", j)
open(sys.argv[2], "w").write(s[j:k] + "\n")
PY
check() {  # <label> <expected row without the run column> <log text>
  local label="$1" exp="$2" log="$3" got; n=$((n+1))
  got=$(printf '%s\n' "$log" | python3 "$py" run | cut -f2-)
  if [ "$got" = "$exp" ]; then printf 'ok   %s\n' "$label"; else printf 'FAIL %s\n  expected [%s]\n  got      [%s]\n' "$label" "$exp" "$got"; fail=1; fi
}
T=$'\t'
check "pytest FAILED lines" "1${T}3${T}2${T}test_b,test_c${T}tests/t.py::test_b,tests/t.py::test_c" \
  $'FAILED tests/t.py::test_b - assert 1\nFAILED tests/t.py::test_c\n2 failed, 1 passed'
check "the platform's 'N tests, P passed, F failed' line (base + new) is not read as the hidden suite's count" "-1${T}-1${T}-1${T}-${T}-" \
  $'23 tests, 20 passed, 3 failed\n[INFO] BUILD FAILURE'
check "surefire 3 per-test failure lines -> Class::method" \
  "7${T}9${T}2${T}writesAreRefused,headHoldsNothing${T}io.x.ExportTest::writesAreRefused,io.x.ExportTest::headHoldsNothing" \
  $'[ERROR] io.x.ExportTest.writesAreRefused -- Time elapsed: 2.1 s <<< FAILURE!\n[ERROR] io.x.ExportTest.headHoldsNothing -- Time elapsed: 0.4 s <<< ERROR!\nnew_tests_passed=False (7/9)'
check "a FAILED Class::method line printed by test.sh (Java)" "8${T}9${T}1${T}icebergWriteRefused${T}io.x.ImportTest::icebergWriteRefused" \
  $'FAILED io.x.ImportTest::icebergWriteRefused - expected <409> but was <500>\nnew_tests_passed=False (8/9)'
check "a surefire class-level error line names no test" "5${T}9${T}4${T}writesAreRefused${T}io.x.ExportTest::writesAreRefused" \
  $'[ERROR] io.x.ImportTest -- Time elapsed: 3.1 s <<< ERROR!\n[ERROR] io.x.ExportTest.writesAreRefused -- Time elapsed: 2.1 s <<< FAILURE!\nnew_tests_passed=False (5/9)'
check "a surefire parameterised name splits before the parameters" "8${T}9${T}1${T}testFoo[1.5]${T}io.x.ParamTest::testFoo[1.5]" \
  $'[ERROR] io.x.ParamTest.testFoo[1.5] -- Time elapsed: 0.1 s <<< FAILURE!\nnew_tests_passed=False (8/9)'
check "Maven alone: the new suite's total without its must-fail controls, one name per test" \
  "16${T}17${T}1${T}starStaysInOne${T}io.x.FilterTest::starStaysInOne" \
  $'--- Baseline Test Output ---\n[INFO] Tests run: 82, Failures: 0, Errors: 0, Skipped: 0\n--- New Test Output ---\n[ERROR] io.x.FilterTest.controlWaitMustFail -- Time elapsed: 1 s <<< ERROR!\n[ERROR] io.x.FilterTest.controlAssertionMustFail -- Time elapsed: 0 s <<< FAILURE!\n[ERROR] io.x.FilterTest.controlResponseMustFail -- Time elapsed: 1 s <<< FAILURE!\n[ERROR] io.x.FilterTest.starStaysInOne -- Time elapsed: 45 s <<< ERROR!\n[ERROR] Tests run: 20, Failures: 2, Errors: 2, Skipped: 0\nFAILED FilterTest::starStaysInOne - timed out'
check "Maven alone, the baseline only: not the hidden suite's count" "-1${T}-1${T}-1${T}-${T}-" \
  $'--- Baseline Test Output ---\n[INFO] Tests run: 82, Failures: 0, Errors: 0, Skipped: 0'
check "a log with counts and no names" "6${T}9${T}3${T}-${T}-" $'new_tests_passed=False (6/9)\n[INFO] BUILD FAILURE'
rm -f "$py"
echo "nearone: $n case(s), $([ $fail = 0 ] && echo ok || echo FAILED)"
exit $fail
