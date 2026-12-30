#!/bin/bash
set -eu
cd "$(dirname "$0")"
output=results.xml
mode=
while (( $# )); do
    case "$1" in
        --output_path) output=$2; shift 2 ;;
        base|new) mode=$1; shift ;;
        *) exit 2 ;;
    esac
done
case "$mode" in
    base) classes=LimitsTest,RestMetricsDefaultsTest,StorageMetricsInterceptorTest,OTelMetricsProviderTest,AbstractPollingRegistryStorageTest,AbstractSqlRegistryStorageTest ;;
    new) classes=GroupUsageScrape5d2ce81bTest,GroupUsageGitops5d2ce81bTest,GroupUsageIceberg5d2ce81bTest,GroupUsageRefresh5d2ce81bTest,GroupUsageWitness5d2ce81bTest ;;
    *) exit 2 ;;
esac
grep -rq --exclude=TestInMemoryRegistryStorage.java TestInMemoryRegistryStorage app/src/test ||
    rm -f app/src/test/java/io/apicurio/registry/storage/impl/search/TestInMemoryRegistryStorage.java
python3 -I - "$output" "$mode" "$classes" <<'PY'
from pathlib import Path
import ctypes
import hashlib
import os
import re
import signal
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

WITNESS = "GroupUsageWitness5d2ce81bTest"
WITNESS_FAILURE = "Usage of ledger ==> expected: <[1.0, 1.0, 41.0]> but was: <[1.0, 1.0, 40.0]>"
CASES = {
    "GroupUsageScrape5d2ce81bTest": 10,
    "GroupUsageGitops5d2ce81bTest": 1,
    "GroupUsageIceberg5d2ce81bTest": 1,
    "GroupUsageRefresh5d2ce81bTest": 1,
    WITNESS: 1,
}
BUILD_SETTINGS = {
    "pom.xml": "0a0af590fc88e169",
    "app/pom.xml": "3f781d65d3b1e94d",
    ".mvn/maven.config": "956642d2650d8b3c",
    ".mvn/extensions.xml": "4847cca1b9cd5ca8",
}
HOOK_FILE = re.compile(
    r"/META-INF/services/(org\.junit|io\.quarkus\.test|org\.apache\.maven\.surefire)|/junit-platform\.properties$"
    r"|/(org/(junit|opentest4j|hamcrest|awaitility|apache/maven/surefire)|io/(restassured|quarkus/test))/.*\.class$")
HOOK_SOURCE = re.compile(
    r"^\s*package\s+(org\.(junit|opentest4j|hamcrest|awaitility|apache\.maven\.surefire)|io\.(restassured|quarkus\.test))\b"
    r"|\b(InvocationInterceptor|TestExecutionExceptionHandler|LifecycleMethodExecutionExceptionHandler)\b"
    r"|java\.lang\.instrument|jdk\.attach|com\.sun\.tools\.attach", re.M)


def build_settings(path):
    text = Path(path).read_text()
    if path.endswith(".xml"):
        text = ET.canonicalize(text, strip_text=True)
    text = re.sub(r"<dependency>((?!</dependency>|<systemPath>).)*</dependency>", "", text, flags=re.S)
    text = re.sub(r"<(version\.[\w.-]+|[\w.-]+\.version)>[^<]*</\1>", "", text)
    return hashlib.sha256("".join(text.split()).encode()).hexdigest()[:16]


def test_hooks():
    found = [path for path, expected in BUILD_SETTINGS.items()
             if Path(path).exists() and build_settings(path) != expected]
    found += [path for path in [".mvn/jvm.config", "app/.mvn"] if Path(path).exists()]
    for folder, _, files in os.walk("app"):
        for path in (f"{folder}/{file}" for file in files):
            if HOOK_FILE.search(path) or (path.endswith((".java", ".kt")) and Path(path).is_file()
                                          and HOOK_SOURCE.search(Path(path).read_text(errors="replace"))):
                found.append(path)
    return found


def stop_leftover_processes():
    for _ in range(50):
        try:
            while os.waitpid(-1, os.WNOHANG)[0]:
                pass
        except ChildProcessError:
            return
        for stat in Path("/proc").glob("[0-9]*/stat"):
            try:
                if int(stat.read_text(errors="replace").rpartition(")")[2].split()[1]) == os.getpid():
                    os.kill(int(stat.parent.name), signal.SIGKILL)
            except OSError:
                pass
        time.sleep(0.1)


def problems_of(case):
    return [*case.findall("failure"), *case.findall("error"), *case.findall("skipped")]


out = Path(sys.argv[1])
out.parent.mkdir(parents=True, exist_ok=True)
mode, names = sys.argv[2], sys.argv[3].split(",")
reports = Path("app/target/surefire-reports")
for stale in reports.glob("TEST-*.xml"):
    stale.unlink()
ctypes.CDLL(None).prctl(36, 1, 0, 0, 0)
suites = ET.Element("testsuites")
distrust, missing, failures = [], [], 0
hooks = test_hooks() if mode == "new" else []
cmd = ["mvn", "-B", "-ntp", "-o", "-Dlocal", "-f", "app/pom.xml", "-Dtest=" + ",".join(names),
       "-Dsurefire.rerunFailingTestsCount=0", "-Djunit.jupiter.extensions.autodetection.enabled=false", "test"]
try:
    run = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=540)
    log, status = run.stdout, run.returncode
except subprocess.TimeoutExpired as exc:
    log, status = exc.stdout or b"", None
log = log.decode(errors="replace")
print(log, flush=True)
stop_leftover_processes()
if mode == "new":
    hooks += test_hooks()
if hooks:
    distrust.append("test framework or build settings changed in " + ", ".join(sorted(set(hooks))[:5]))
for name in names:
    try:
        report, = reports.glob(f"TEST-*.{name}.xml")
        suite = ET.parse(report).getroot()
    except (ValueError, ET.ParseError):
        missing.append(name)
        distrust.append(f"no report of {name}")
        continue
    cases = suite.findall("testcase")
    failed = sum(bool(problems_of(case)) for case in cases)
    failures += failed
    if mode == "new":
        logged = re.findall(r"Tests run: (\d+), Failures: (\d+), Errors: (\d+), Skipped: (\d+),.* -- in \S+\." + name + r"\s", log)
        if len({case.get("name") for case in cases}) != len(cases) or len(cases) != CASES[name] \
                or [(int(run), sum(map(int, bad))) for run, *bad in logged] != [(len(cases), failed)]:
            distrust.append(f"incomplete or inconsistent results of {name}")
    if name != WITNESS:
        suites.append(suite)
    elif [problem.get("message") for case in cases for problem in problems_of(case)] != [WITNESS_FAILURE]:
        distrust.append("the test that has to fail did not fail as expected")
if status is None or bool(status) != bool(failures):
    distrust.append("Maven timed out" if status is None else f"Maven exited with status {status}")
if distrust:
    print("Untrusted results: " + "; ".join(distrust), flush=True)
    for suite in suites:
        for case in suite.findall("testcase"):
            if not problems_of(case):
                ET.SubElement(case, "failure", message="Untrusted result: " + "; ".join(distrust))
                suite.set("failures", str(int(suite.get("failures", 0)) + 1))
if missing:
    suite = ET.SubElement(suites, "testsuite", name="Runner", tests="1", errors="1")
    case = ET.SubElement(suite, "testcase", classname="Runner", name="completeReports")
    ET.SubElement(case, "error", message="No report of " + ", ".join(missing))
failed = False
for case in suites.iter("testcase"):
    for problem in problems_of(case):
        print(f"FAILED {case.get('classname').rpartition('.')[2]}::{case.get('name')} - {problem.get('message')}", flush=True)
        failed = True
ET.ElementTree(suites).write(out, encoding="utf-8", xml_declaration=True)
sys.exit(int(failed))
PY
