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
    base) classes=TimestampParserTest,DataFormatTest,GitOpsConfigTest,GitOpsMultiRepoTest,GitOpsReferencesTest,GitOpsParseErrorTest,GitOpsStatusTest,GitOpsValidateTest ;;
    new) classes=PathFilter7c41d9b2Test ;;
    *) exit 2 ;;
esac
python3 - "$output" "$classes" <<'PY'
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

out = Path(sys.argv[1])
out.parent.mkdir(parents=True, exist_ok=True)
names = sys.argv[2].split(",")
reports = Path("app/target/surefire-reports")
for name in names:
    for stale in reports.glob(f"TEST-*.{name}.xml"):
        stale.unlink()
suites = ET.Element("testsuites")
failed = False
tests = Path("app/src/test/java")
impl = tests / "io/apicurio/registry/storage/impl"
fixtures = re.compile(r"\b(GitTestRepository|GitTestRepositoryManager|GitMultiRepoTestManager)\b")
needed = {"TimestampParserTest", "DataFormatTest", "GitOpsConfigTest", "GitOpsMultiRepoTest", "GitOpsReferencesTest",
          "GitOpsParseErrorTest", "GitOpsStatusTest", "GitOpsValidateTest", "PathFilter7c41d9b2Test",
          "GitTestRepository", "GitTestRepositoryManager", "GitMultiRepoTestManager"}
others = [path for package in ("gitops", "polling") for path in sorted((impl / package).rglob("*.java"))
          if path.stem not in needed and (path.stem.endswith("Test") or fixtures.search(path.read_text(encoding="utf-8")))]
names_aside = re.compile(r"\b(" + "|".join(path.stem for path in others) + r")\b")
others += [path for path in sorted(tests.rglob("*.java")) if path not in others and path.stem not in needed
           and names_aside.search(path.read_text(encoding="utf-8"))]
aside = Path(tempfile.mkdtemp())
try:
    for path in others:
        (aside / path).parent.mkdir(parents=True, exist_ok=True)
        shutil.move(path, aside / path)
    cmd = ["mvn", "-B", "-ntp", "-o", "-Dlocal", "-f", "app/pom.xml", "-Dmaven.test.failure.ignore=true", "-Dtest=" + sys.argv[2], "test"]
    result = subprocess.run(cmd, timeout=510)
    for name in names:
        report, = reports.glob(f"TEST-*.{name}.xml")
        suite = ET.parse(report).getroot()
        cases = suite.findall("testcase")
        if not cases or any(case.find("skipped") is not None for case in cases):
            raise ValueError(f"Missing or skipped cases in {name}")
        controls = [case for case in cases if name.startswith("PathFilter") and case.get("name").startswith("control")]
        if len(controls) != 3 * name.startswith("PathFilter"):
            raise ValueError(f"Missing controls in {name}")
        for case in controls:
            if case.find("failure") is None and case.find("error") is None:
                raise ValueError(f"The failure of {case.get('name')} was not reported")
            suite.remove(case)
            cases.remove(case)
        suite.set("tests", str(len(cases)))
        for kind in ("failure", "error"):
            suite.set(kind + "s", str(sum(case.find(kind) is not None for case in cases)))
        suites.append(suite)
        for case in cases:
            for problem in [*case.findall("failure"), *case.findall("error")]:
                print(f"FAILED {name}::{case.get('name')} - {problem.get('message')}", flush=True)
                failed = True
    if result.returncode:
        raise RuntimeError(f"Maven exited with status {result.returncode}")
except Exception as exc:
    suite = ET.SubElement(suites, "testsuite", name="Runner", tests="1", errors="1")
    case = ET.SubElement(suite, "testcase", classname="Runner", name="completeReports")
    ET.SubElement(case, "error", message=str(exc))
    print(f"FAILED Runner::completeReports - {exc}", flush=True)
    failed = True
finally:
    for path in others:
        if (aside / path).exists():
            shutil.move(aside / path, path)
    shutil.rmtree(aside)
ET.ElementTree(suites).write(out, encoding="utf-8", xml_declaration=True)
sys.exit(int(failed))
PY
