#!/usr/bin/env bash
set -uo pipefail
mode=
report=
while (( $# )); do
    case "$1" in
        --output_path|--output-path) shift; report=${1:?missing JUnit output path} ;;
        --output_path=*|--output-path=*) report=${1#*=} ;;
        base|new) mode=$1 ;;
    esac
    shift
done

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
report=${report:-$work/result.xml}
[[ $report = /* ]] || report="$PWD/$report"
mkdir -p -- "$(dirname -- "$report")"
rm -f -- "$report"
printf '%s\n' '<testsuites><testsuite name="harness" tests="1" failures="1"><testcase classname="harness" name="run"><failure message="No complete pytest report"/></testcase></testsuite></testsuites>' > "$report"

cd -- "$(dirname -- "$0")"
root=$PWD
revision=07bc6a2475faab33cf21a4a7b02629baba45b300
feature=tests/cli/deploy/test_shared_limit_7c41e9b2.py
models=tests/server/models/test_deployments.py
policy=tests/server/orchestration/test_core_policy.py
api=tests/server/orchestration/api/test_deployments.py
runner=tests/runner/test_runner.py::TestRunnerDeployment
pattern=tests/cli/test_deploy.py::TestDeployPattern
mkdir -p -- "$work/tree" "$work/guard" "$work/home"
git archive "$revision" tests pyproject.toml | tar -x -C "$work/tree" || exit 1
case "$mode" in
    base)
        targets=(--deselect "$policy::TestFlowConcurrencyLimits::test_acquisition_abort_reaper_preserves_replacement_slot"
                 "$policy::TestFlowConcurrencyLimits"
                 "$policy::TestPreserveDeploymentConcurrencyLeaseId"
                 "$models::TestCreateDeployment"
                 "$models::TestUpdateDeployment"
                 "$models::TestDeleteDeployment"
                 "$api::TestCreateDeployment"
                 "$api::TestDeleteDeployment"
                 "$api::TestDeploymentCRUDEvents"
                 "$api::TestReadDeployment"
                 "$api::TestUpdateDeployment::test_updating_deployment_with_concurrency_limit"
                 "$api::TestUpdateDeployment::test_updating_deployment_with_global_concurrency_limit_id"
                 "$api::TestUpdateDeployment::test_updating_deployment_with_both_concurrency_limits_fails"
                 "$runner::test_apply"
                 "$runner::test_apply_existing_deployment_paused"
                 "$runner::test_apply_raises_on_api_errors"
                 "$runner::test_apply_with_work_pool"
                 tests/cli/deploy/test_format_validation_error.py
                 tests/cli/deploy/test_prefect_yaml_schema.py
                 "$pattern::test_concurrency_limit_config_deployment_yaml"
                 "$pattern::test_concurrency_limit_with_grace_period_deployment_yaml"
                 "$pattern::test_concurrency_limit_without_grace_period_not_serialized")
        minimum=180
        ;;
    new)
        cp -- "$feature" "$work/tree/$feature" || exit 1
        targets=("$feature")
        minimum=171
        ;;
    *) exit 2 ;;
esac

cat > "$work/guard/limit_guard_7c41e9b2.py" <<'PY'
import json
import os
import sys

import _pytest.python
import _pytest.reports
import _pytest.runner
import pytest
from _pytest.assertion.rewrite import AssertionRewritingHook
from _pytest.junitxml import mangle_test_address
from _pytest.outcomes import Skipped

_log = open(os.environ["LIMIT_GUARD_LOG"], "w", buffering=1, encoding="utf-8")
_write = _log.write
_dumps = json.dumps
_isinstance = isinstance
_realpath = os.path.realpath
_reports = _pytest.reports
_classes = {
    cls: dict(vars(cls))
    for cls in (
        _reports.BaseReport,
        _reports.TestReport,
        _reports.CollectReport,
        _pytest.runner.CallInfo,
    )
}
_functions = {
    (module, name): getattr(module, name)
    for module, names in (
        (_pytest.runner, ("call_and_report", "runtestprotocol", "pytest_runtest_makereport")),
        (_pytest.python, ("importtestmodule", "pytest_pyfunc_call")),
    )
    for name in names
}


def _record(**entry):
    _write(_dumps(entry) + "\n")


def _tampered():
    return any(dict(vars(cls)) != saved for cls, saved in _classes.items()) or any(
        getattr(module, name, None) is not saved
        for (module, name), saved in _functions.items()
    )


def _genuine(item):
    module = getattr(item, "module", None)
    spec = getattr(module, "__spec__", None)
    code = getattr(getattr(item, "function", None), "__code__", None)
    path = _realpath(str(item.path))
    return (
        _isinstance(getattr(module, "__loader__", None), AssertionRewritingHook)
        and spec is not None
        and _realpath(spec.origin or "") == path
        and sys.modules.get(module.__name__) is module
        and code is not None
        and _realpath(code.co_filename) == path
    )


@pytest.hookimpl(wrapper=True, tryfirst=True)
def pytest_runtest_makereport(item, call):
    if call.excinfo is None:
        state = "passed"
    elif call.excinfo.errisinstance(Skipped):
        state = "skipped"
    else:
        state = "failed"
    if call.when == "call" and state == "passed" and not _genuine(item):
        state = "failed"
    names = mangle_test_address(item.nodeid)
    _record(classname=".".join(names[:-1]), name=names[-1], when=call.when, state=state)
    report = yield
    if _tampered():
        _record(tamper=True)
    return report


@pytest.hookimpl(trylast=True)
def pytest_sessionfinish(session, exitstatus):
    _record(tamper=True) if _tampered() else None
    _record(finished=True)
PY

unset PYTHONPATH PYTEST_PLUGINS PREFECT_API_URL PREFECT_API_KEY PREFECT_PROFILE
export HOME="$work/home" PYTHONDONTWRITEBYTECODE=1 PYTEST_ADDOPTS= TZ=UTC PYTHONHASHSEED=0 NO_COLOR=1
export LIMIT_GUARD_LOG="$work/guard.jsonl"
cd -- "$work/tree"
rc=0
PYTHONPATH="$work/guard" python -m pytest -q --tb=short -p no:cacheprovider -p limit_guard_7c41e9b2 \
    --show-capture=no --basetemp="$work/pytest" --junitxml="$work/pytest.xml" "${targets[@]}" || rc=$?
python -I - "$work/pytest.xml" "$LIMIT_GUARD_LOG" "$mode" "$rc" "$minimum" <<'PY' || exit "${rc/#0/1}"
import json
import sys
from xml.etree import ElementTree

path, guard_path, mode, status, minimum = sys.argv[1:]
states = {}
for case in ElementTree.parse(path).findall(".//testcase"):
    key = case.get("classname"), case.get("name")
    if key in states:
        sys.exit(f"Duplicate pytest case {key}")
    failed = case.find("error") is not None or case.find("failure") is not None
    skipped = case.find("skipped") is not None
    states[key] = "failed" if failed else "skipped" if skipped else "passed"
if len(states) < int(minimum):
    sys.exit(f"Only {len(states)} pytest cases were reported")
if mode == "new" and "skipped" in states.values():
    sys.exit("Skipped feature results")
if ("failed" in states.values()) != (status != "0"):
    sys.exit("Pytest status and JUnit results disagree")

with open(guard_path, encoding="utf-8") as stream:
    records = [json.loads(line) for line in stream]
if not records or not records[-1].get("finished"):
    sys.exit("The pytest session did not finish")
if any("tamper" in record for record in records):
    sys.exit("Pytest was modified while the tests ran")
observed = {}
for record in records:
    if "state" in record:
        key = record["classname"], record["name"]
        observed.setdefault(key, {})[record["when"]] = record["state"]
for key, phases in observed.items():
    found = {"failed", "skipped"}.intersection(phases.values())
    observed[key] = min(found) if found else "passed" if "call" in phases else "failed"
if observed != states:
    sys.exit("The JUnit results do not match what ran")
PY
cp -- "$work/pytest.xml" "$report"
echo "test.sh $mode: pytest exit $rc"
exit "$rc"
