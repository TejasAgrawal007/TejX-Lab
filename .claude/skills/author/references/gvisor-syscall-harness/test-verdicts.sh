#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
exec python3 - "$@" <<'PY'
import argparse
from pathlib import Path
import re
import secrets
import subprocess
import tempfile
import xml.etree.ElementTree as ET

parser = argparse.ArgumentParser()
parser.add_argument("mode", choices=["base", "new"])
parser.add_argument("--output_path", type=Path, required=True)
args = parser.parse_args()
if args.mode == "base":
    suite = "ProcPidOomscoreAdjTest"
    cases = ["BasicWrite", "WriteNullTerminatedString", "ForkCopiesAdjustment"]
else:
    suite = "ProcOomAdjustmentTest"
    cases = ["InitialFloor", "ModernFloor", "NegativeFloor", "LegacyWritesAndRounding",
             "LegacyFileMode", "ModernWritesAndRounding", "TerminatedWrites", "HexadecimalWrites",
             "RepeatedWrites", "NegativeEndpoint", "LegacyPermission", "LegacyPermissionBoundary",
             "FloorAboveCurrentAdjustment", "InvalidValues", "WriterNeedsTheCapability",
             "CapabilityIsCheckedOnWrite", "CapabilityInChildUserNamespace", "ForkInheritsFloor",
             "SharedAddressSpace", "NestedHelperShares", "ExitedHelperDoesNotShare",
             "SharingOutlivesHelper", "SharingOutlivesCreator", "ReapedProcess",
             "EveryHelperSharesButAForkDoesNot", "VforkChildDoesNotShare",
             "HelperOfVforkChildShares", "SharingAfterVforkAndExec", "FailedExecKeepsSharing",
             "ExecOfCreatorStopsSharing", "ExecStopsSharing"]

expected = {f"{suite}.{name}": name for name in cases}
verdicts = {full: (secrets.randbits(64), secrets.randbits(64)) for full in expected}
table = "\n".join(f'    {{"{full}", {value ^ mask:#x}, {mask:#x}}},'
                  for full, (value, mask) in verdicts.items())
harness = """\
#include <cinttypes>
#include <cstdio>

#include "gtest/gtest.h"
#include "absl/flags/parse.h"
#include "absl/strings/str_cat.h"

namespace gvisor::testing {

namespace {

struct Verdict {
  const char* test;
  uint64_t value;
  uint64_t mask;
};

const volatile Verdict kVerdicts[] = {
VERDICTS
};

class VerdictPrinter : public ::testing::EmptyTestEventListener {
  void OnTestEnd(const ::testing::TestInfo& info) override {
    if (!info.result()->Passed()) {
      return;
    }
    const std::string test =
        absl::StrCat(info.test_suite_name(), ".", info.name());
    for (const auto& verdict : kVerdicts) {
      const char* const name = verdict.test;
      if (test == name) {
        printf("\\nverdict %016" PRIx64 "\\n", verdict.value ^ verdict.mask);
        fflush(stdout);
      }
    }
  }
};

}

void TestInit(int* argc, char*** argv) {
  ::testing::InitGoogleTest(argc, *argv);
  absl::ParseCommandLine(*argc, *argv);
}

int RunAllTests() {
  ::testing::UnitTest::GetInstance()->listeners().Append(new VerdictPrinter);
  return RUN_ALL_TESTS();
}

}
""".replace("VERDICTS", table)
report = ET.Element("testsuite", name=suite)
passed = set()
output = {}
failure = ""
try:
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        guest = work / "tests"
        runtime = work / "runtime"
        packages = ["gmock", "absl_flags", "absl_flags_parse", "absl_strings", "absl_str_format", "absl_time"]
        def flags(*options):
            return subprocess.check_output(["pkg-config", *options, *packages], text=True).split()
        helpers = ["fs_util", "posix_error", "logging", "multiprocess_util", "save_util", "save_util_linux", "test_util"]
        (work / "harness.cc").write_text(harness)
        subprocess.run(["g++", "-std=c++17", "-O1", "-s", "-static", "-pthread", "-I.",
                        "-ffunction-sections", "-fdata-sections", "-Wl,--gc-sections",
                        *flags("--cflags"), "test/syscalls/linux/proc_pid_oomscore.cc",
                        work / "harness.cc", *(f"test/util/{name}.cc" for name in helpers),
                        *flags("--static", "--libs"), "-o", guest], check=True)
        subprocess.run(["gvisor-build-runtime", runtime], check=True)
        for attempt in range(2):
            run = subprocess.run(["gvisor-run-tests", runtime, guest, ":".join(expected)],
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 text=True, errors="replace")
            print(run.stdout, end="")
            # The emulated kernel can hang at boot. Once a test has started, the result stands.
            if "[ RUN" in run.stdout or "GVISOR_GUEST_STATUS" in run.stdout:
                break
        passed = {full for full, (value, _) in verdicts.items() if f"{value:016x}" in run.stdout}
        active = None
        for line in run.stdout.splitlines():
            match = re.fullmatch(r"\[ RUN      \] (\S+)", line)
            if match and match[1] in expected:
                active = match[1]
                output[active] = []
            elif re.fullmatch(r"\[\s*(OK|FAILED|SKIPPED)\s*\] \S+ \(\d+ ms\)", line):
                active = None
            elif active:
                output[active].append(line)
        if run.returncode and passed == set(expected):
            failure = f"Guest runner exited {run.returncode}"
except (OSError, ValueError, subprocess.CalledProcessError) as error:
    failure = str(error)
for full, name in expected.items():
    case = ET.SubElement(report, "testcase", classname=suite, name=name)
    if full in passed:
        continue
    if full in output:
        ET.SubElement(case, "failure", message=full).text = "\n".join(output[full])
        print(f"FAILED {full}")
    else:
        ET.SubElement(case, "error", message=failure or "Test did not finish")
if failure and passed == set(expected):
    row = ET.SubElement(report, "testcase", classname=suite, name="GuestRunner")
    ET.SubElement(row, "error", message=failure)
report.set("tests", str(len(report)))
for key, kind in [("errors", "error"), ("failures", "failure")]:
    report.set(key, str(len(report.findall("testcase/" + kind))))
args.output_path.parent.mkdir(parents=True, exist_ok=True)
ET.ElementTree(report).write(args.output_path, encoding="utf-8", xml_declaration=True)
raise SystemExit(1 if report.findall("testcase/*") else 0)
PY
