#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
exec python3 - "$@" <<'PY'
import argparse
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

parser = argparse.ArgumentParser()
parser.add_argument("mode", choices=["base", "new"])
parser.add_argument("--output_path", type=Path, required=True)
args = parser.parse_args()
tests = {"base": "Preadv2Test.*:Pwritev2Test.*:Writev2Test.*", "new": "*Rwf*"}[args.mode]
output = args.output_path.absolute()
output.parent.mkdir(parents=True, exist_ok=True)
output.unlink(missing_ok=True)

with tempfile.TemporaryDirectory() as directory:
    guest = Path(directory, "tests")
    runtime = Path(directory, "runtime")
    packages = ["gmock_main", "absl_optional", "absl_strings", "absl_str_format", "absl_time"]
    def flags(*options):
        return subprocess.check_output(["pkg-config", *options, *packages], text=True).split()
    sources = ["syscalls/linux/preadv2", "syscalls/linux/pwritev2", "syscalls/linux/rwf_flags_ed5890",
               "util/fs_util", "util/fuse_util", "util/linux_capability_util", "util/logging", "util/posix_error", "util/save_util",
               "util/save_util_linux", "util/signal_util", "util/socket_util",
               "util/socket_util_impl", "util/temp_path", "util/test_util", "util/timer_util"]
    subprocess.run(["g++", "-std=c++17", "-O1", "-static", "-pthread", "-I.", *flags("--cflags"),
                    *(f"test/{name}.cc" for name in sources), *flags("--static", "--libs"),
                    "-o", guest], check=True)
    listing = subprocess.check_output([guest, "--gtest_list_tests", f"--gtest_filter={tests}"], text=True)
    try:
        subprocess.run(["gvisor-build-runtime", runtime], check=True)
        # The tests get a file on the host as their standard error.
        runsc = runtime / "runsc"
        runsc.rename(runtime / "gvisor-bin/runsc")
        runsc.write_text('#!/bin/sh\nGVISOR_SIDECAR_BINARIES_DIR=/gvisor-bin exec /gvisor-bin/runsc "$@" 2<>/tmp/stderr\n')
        subprocess.run(["gvisor-run-tests", runtime, guest, tests, output], check=True)
        ET.parse(output)
    except (OSError, ET.ParseError, subprocess.CalledProcessError) as error:
        # Without a report, every selected test is an error.
        report = ET.Element("testsuites")
        for line in listing.splitlines():
            name = line.split("#")[0].strip()
            if not line.startswith(" "):
                suite = ET.SubElement(report, "testsuite", name=name.rstrip("."))
            elif name:
                case = ET.SubElement(suite, "testcase", classname=suite.get("name"), name=name)
                ET.SubElement(case, "error", message=str(error))
        ET.ElementTree(report).write(output, encoding="utf-8", xml_declaration=True)

cases = ET.parse(output).findall(".//testcase")
bad = [case for case in cases if len(case) or case.get("result") != "completed"]
for case in bad:
    print("FAILED", case.get("classname"), case.get("name"))
print(f"{len(cases) - len(bad)} of {len(cases)} passed")
raise SystemExit(1 if bad or not cases else 0)
PY
