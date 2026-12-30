#!/usr/bin/env bash
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE=""
OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --output_path) OUT="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    --output_path=*) OUT="${1#*=}"; shift ;;
    base|new) MODE="$1"; shift ;;
    *) shift ;;
  esac
done
[ -n "$MODE" ] || { echo "usage: test.sh base|new --output_path FILE"; exit 2; }
[ -n "$OUT" ] || OUT="$ROOT/test-results-$MODE.xml"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
PY=/opt/venv/bin/python
[ -x "$PY" ] || PY="${TEST_PYTHON:-python3}"
WORK="$(mktemp -d)"
export HOME=/tmp/xonsh-tests-home PYTHONHASHSEED=0 TZ=UTC LC_ALL=C.UTF-8 PYTHONDONTWRITEBYTECODE=1
unset PYTEST_ADDOPTS PYTEST_PLUGINS PYTHONSTARTUP PYTHONINSPECT
mkdir -p "$HOME"
chmod 777 "$HOME" 2>/dev/null
cd "$ROOT" || exit 2
rm -f xonsh/parser_table.py xonsh/completion_parser_table.py
(cd "$WORK" && timeout 120 "$PY" -m xonsh --no-rc -c "echo ready" < /dev/null)
ARGS=(-q -c /dev/null --rootdir "$ROOT" -p no:cacheprovider --timeout=120 --basetemp="$WORK/t" --junitxml="$OUT")
if [ "$MODE" = base ]; then
  for t in test_tools.py::test_to_logfile_opt \
    test_subproc_raise_error.py::test_captured_stdout_form_raises \
    test_subproc_raise_error.py::test_inject_form_raises \
    test_subproc_raise_error.py::test_inject_inside_outer_command_raises \
    procs/test_specs.py::test_proc_raise_subproc_error \
    procs/test_specs.py::test_specs_with_suspended_captured_process_pipeline; do
    ARGS+=(--deselect "tests/$t")
  done
  timeout -k 10 540 "$PY" -m pytest "${ARGS[@]}" \
    tests/parsers tests/test_subproc_raise_error.py tests/test_execer.py \
    tests/test_execer_llm.py tests/test_tools.py tests/test_tools_llm.py \
    tests/test_builtins.py tests/test_completion_context.py \
    tests/procs/test_specs.py 2>&1 | tee "$WORK/log"
  RC=${PIPESTATUS[0]}
  LEAST=1000
else
  NEW=tests/test_captured_commands_7d41c9ae.py
  PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 timeout -k 10 540 "$PY" -P -m pytest "${ARGS[@]}" \
    -p pytest_timeout --noconftest --import-mode=importlib "$NEW" 2>&1 | tee "$WORK/log"
  RC=${PIPESTATUS[0]}
  LEAST=$(grep -c '^def test_' "$NEW")
fi
CASES=$(grep -o '<testcase ' "$OUT" 2>/dev/null | wc -l)
if [ "$CASES" -lt "$LEAST" ]; then
  LOG="$(tail -c 3000 "$WORK/log" | tr -cd '\11\12\15\40-\176' | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')"
  printf '<?xml version="1.0" encoding="utf-8"?>\n<testsuites><testsuite name="harness" tests="1" failures="1"><testcase classname="harness" name="run"><failure message="%s of %s cases reported, exit %s">%s</failure></testcase></testsuite></testsuites>\n' "$CASES" "$LEAST" "$RC" "$LOG" > "$OUT"
  RC=1
fi
rm -rf "$WORK"
echo "test.sh $MODE: $CASES cases, exit $RC, report $OUT"
exit "$RC"
