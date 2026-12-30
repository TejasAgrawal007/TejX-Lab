#!/usr/bin/env python3
"""compare-sockopts.py PIN.txt SOLUTION.txt [--asked NAME,NAME,...]

Compares two outputs of `three-ways.sh ... accepted-sockopts` and prints every row in which the solution does not do what
Linux does. Values are not compared, because the systems report different sizes. What counts is whose value the accepted
socket has: the listener's `first` one, its `second` one, the default, or another.

REGRESSION  the pin hands the option on as Linux does, and the solution no longer does. Look at these first: nobody asked for them.
WRONG       the option is in --asked, and the solution differs from Linux.
OPEN        an option outside --asked that the pin already handles differently.

A row is a question and not a verdict. Find the sentence of the prompt that decides it, or write one, or fix the solution.
"""
import argparse
import re
import sys

ROW = re.compile(r"^(MOMENT|EDGE) (\S+) (\S+) (.*)$")


def sections(path):
    found, name = {}, None
    for line in open(path, encoding="utf-8", errors="replace"):
        line = line.strip()
        if match := re.match(r"^(NATIVE|NETSTACK|HOSTNET)-(BEGIN|END)$", line):
            name = match[1] if match[2] == "BEGIN" else None
        elif name and (match := ROW.match(line)):
            fields = dict(item.split("=", 1) for item in match[4].split())
            for case, whose in cases(match[1], fields):
                found.setdefault(name, {})[match[2], match[3], case] = whose, match[4]
    return found


def cases(kind, f):
    if kind == "MOMENT":
        for moment in ("waiting", "deferred"):
            if f["first"] != f["second"] and f[moment] != "-":
                value = f[moment]
                default = " or default" if value == f["default"] else ""
                yield moment, "first" + default if value == f["first"] else "second" + default if value == f["second"] else "default" if default else "another"
    elif not f["listener"].startswith("errno"):
        same, default = f["accepted"] == f["listener"], f["accepted"] == f["default"]
        yield f"value {f['value']} before bind", "either" if same and default else "listener's" if same else "default" if default else "another"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pin")
    parser.add_argument("solution")
    parser.add_argument("--asked", default="", help="the options that the task names, separated by commas")
    args = parser.parse_args()
    pin, solution, asked, bad = sections(args.pin), sections(args.solution), set(filter(None, args.asked.split(","))), 0
    for backend in ("NETSTACK", "HOSTNET"):
        rows = {}
        for (family, name, case), (linux, linux_raw) in solution.get("NATIVE", {}).items():
            mine, old = (run.get(backend, {}).get((family, name, case)) for run in (solution, pin))
            if not mine or not old or "either" in (linux, mine[0]) or mine[0] == linux:
                continue
            inherits = pin.get(backend, {}).get((family, name, "waiting"), ("",))[0].startswith("first")
            kind = "REGRESSION" if inherits and old[0] == linux else "WRONG" if name.split("/")[0] in asked else "OPEN"
            rows.setdefault((kind, name, case, linux, mine[0], old[0]), []).append((family, linux_raw, mine[1]))
        for (kind, name, case, linux, mine, old), where in sorted(rows.items(), key=lambda row: ("REGRESSION", "WRONG", "OPEN").index(row[0][0])):
            bad += kind != "OPEN"
            print(f"{kind:10} {backend:8} {name:22} {case}: Linux {linux}, solution {mine}, pin {old}  ({', '.join(f for f, _, _ in where)})")
        print(f"{backend}: {len(solution.get(backend, {}))} cases compared")
        if not solution.get(backend) or not solution.get("NATIVE"):
            sys.exit(f"{args.solution} has no {backend} or no NATIVE rows")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
