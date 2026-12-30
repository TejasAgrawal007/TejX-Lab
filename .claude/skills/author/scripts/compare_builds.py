#!/usr/bin/env python3
"""Compares what several builds of one program do on the same cases: the pin, the reference and every saved solution.

    compare_builds.py groups OUT REFERENCE,NAME,... [--match REGEX] [--all]
    compare_builds.py show   OUT CASES NAME,... ID...
    compare_builds.py rules  OUT RULES.json NAME,...

Write one small probe in the language of the project. It reads cases from a file, so each build is compiled once and a new
case costs nothing. CASES holds records divided by byte 0x1e: id 0x1f anything the probe needs. The probe writes OUT/NAME
with records of the same kind: id 0x1f status 0x1f text 0x1f state. The status is one word (OK, BROKEN, REFUSED), the text
is what the program wrote, the state is what it means after it is read back.

groups puts cases together in which the builds differ in the same way. Against the first name: "=" the same, "text" another
text with the same state, "state" the same status with another state, or the other status. Spaces and blank lines do not count.
rules prints one line for each rule and "+" or "-" for each build. RULES.json: {"rule": [["case id", "ok"], ["case id",
"has", "text"], ["case id", "lacks", "text"], ["case id", "is", "BROKEN"]]}. This is the table that says what to hint, what
to rule out and what to keep quiet about. Example: ../references/pixi-manifest-harness.
"""
import argparse
import collections
import json
import os
import re


def read(path):
    with open(path, encoding="utf-8", errors="replace") as file:
        records = [record.strip("\n").split("\x1f") for record in file.read().split("\x1e") if record.strip()]
    return {record[0]: (record[1:] + ["", "", ""])[:3] for record in records}


def plain(text):
    return [re.sub(r"[ \t]", "", line) for line in text.splitlines() if line.strip()]


def against(reference, other):
    if other is None:
        return "missing"
    if other[0] != reference[0]:
        return other[0]
    if plain(other[2]) != plain(reference[2]):
        return "state"
    return "=" if plain(other[1]) == plain(reference[1]) else "text"


def groups(builds, names, match=".", everything=False):
    found = collections.defaultdict(list)
    for case, reference in builds[names[0]].items():
        if re.search(match, case):
            found[tuple(against(reference, builds[name].get(case)) for name in names[1:])].append(case)
    lines = []
    for signs, cases in sorted(found.items(), key=lambda item: -len(item[1])):
        lines.append(f"{len(cases)}  " + " ".join(f"{name}:{sign}" for name, sign in zip(names[1:], signs)))
        lines.append("      " + " ".join(cases if everything else cases[:12]) + ("" if everything or len(cases) < 13 else " ..."))
    return lines


def holds(result, check):
    status, text = (result or ["missing", ""])[:2]
    kind, value = check[1], check[2] if len(check) > 2 else ""
    if kind == "is":
        return status == value
    return status == "OK" and (kind == "ok" or (kind == "has") == (value in text))


def rules(builds, names, table):
    width = max(map(len, table))
    lines = [" " * width + " " + " ".join(f"{name:>4}" for name in names)]
    for rule, checks in table.items():
        signs = ("+" if all(holds(builds[name].get(check[0]), check) for check in checks) else "-" for name in names)
        lines.append(f"{rule:{width}} " + " ".join(f"{sign:>4}" for sign in signs))
    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    part = commands.add_parser("groups")
    part.add_argument("out"), part.add_argument("names"), part.add_argument("--match", default="."), part.add_argument("--all", action="store_true")
    part = commands.add_parser("show")
    part.add_argument("out"), part.add_argument("cases"), part.add_argument("names"), part.add_argument("ids", nargs="+")
    part = commands.add_parser("rules")
    part.add_argument("out"), part.add_argument("rules"), part.add_argument("names")
    options = parser.parse_args()
    names = options.names.split(",")
    builds = {name: read(os.path.join(options.out, name)) for name in names}
    if options.command == "groups":
        print("\n".join(groups(builds, names, options.match, options.all)))
    elif options.command == "rules":
        with open(options.rules, encoding="utf-8") as file:
            print("\n".join(rules(builds, names, json.load(file))))
    else:
        with open(options.cases, encoding="utf-8") as file:
            cases = {record.split("\x1f")[0]: record.split("\x1f")[1:] for record in file.read().split("\x1e")}
        for case in options.ids:
            print(f"######## {case}\n" + "\n".join(cases[case]))
            same = collections.defaultdict(list)
            for name in names:
                same[tuple(builds[name].get(case, ["missing", "", ""]))].append(name)
            for (status, text, state), who in same.items():
                print(f"---- {', '.join(who)}: {status}\n{text}\n" + "".join(f"  > {line}\n" for line in state.splitlines()))


if __name__ == "__main__":
    main()
