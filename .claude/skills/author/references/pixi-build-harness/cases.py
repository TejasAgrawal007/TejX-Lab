#!/usr/bin/env python3
"""The cases that decided #6940, one letter for each solution: cases.py name=PIXI...

.  installs and keeps the rule    R  refuses a workspace that installs    B  a library was built with something else
"""
import sys
from concurrent.futures import ThreadPoolExecutor
import workspaces as W

ANY, ONE = [">=1", ""], [">=1,<4", ""]
OLD, NEW = {"compiler": "<2", "runtime": "<2"}, {"compiler": "<3", "runtime": "<3"}


def lib(build=None, host=None, run=None, pin=False):
    return {"build": build or {}, "host": host or {}, "run": run or {}, "pin": pin, "noarch": False}


def case(src, export=(), variants=False, env=None):
    return {"export": list(export), "needs": False, "variants": variants, "src": src, "top": [list(src)[-1]], "env": env or {"old": OLD, "new": NEW}}


C = {"compiler": ONE}
BOTH = lib(host={**C, "a": None}, run={**C, "a": None})
OFF_WIN = [">=2", "__win"]
CASES = {
    "a range everywhere, as in the issue": case({"a": lib(C, C, C)}),
    "from build only": case({"a": lib(build=C, run=C)}),
    "an exact pin": case({"a": lib(host=C, run=C, pin=True)}),
    "the compiler exports itself, weak, host": case({"a": lib(host=C)}, ["", "compiler"]),
    "the compiler exports itself, strong, build": case({"a": lib(build=C)}, ["!", "compiler"]),
    "it exports another package, weak": case({"a": lib(host=C, run=C)}, ["", "runtime"]),
    "it exports another package, strong, build": case({"a": lib(build=C, run=C)}, ["!", "runtime"]),
    "it exports another package, as a constraint": case({"a": lib(host=C, run=C)}, ["~", "runtime"]),
    "a library on a library": case({"a": lib(host=C, run=C), "b": BOTH}),
    "a library on a library, the compiler exports both": case({"a": lib(host=C), "b": lib(host={**C, "a": None}, run={"a": None})}, ["", "compiler", "runtime"]),
    "the same, the environment names only the compiler": case({"a": lib(C, C, C), "b": lib(host={**C, "a": None}, run={"a": None})}, ["", "compiler", "runtime"], env={"old": {"compiler": "<2"}, "new": {"compiler": "<3"}}),
    "build variants": case({"a": lib(host={"compiler": ["*", ""]}, run={"compiler": ["*", ""]})}, variants=True),
    "build variants, a library on a library": case({"a": lib(host={"compiler": ["*", ""]}, run={"compiler": ["*", ""]}), "b": lib(host={"a": None}, run={"a": None, "compiler": ["*", ""]})}, variants=True),
    "a range for another platform, strong export": case({"a": lib({"compiler": ["*", ""]}, {"compiler": OFF_WIN})}, ["!", "compiler"]),
    "a range for another platform, exact pin": case({"a": lib({"compiler": ["*", ""]}, {"compiler": OFF_WIN}, {"compiler": ["*", ""]}, True)}),
}

if __name__ == "__main__":
    pixis = [a.split("=", 1) for a in sys.argv[1:]]
    with ThreadPoolExecutor(4) as pool:
        jobs = {n: [pool.submit(W.verdict, w, p) for _, p in pixis] for n, w in CASES.items()}
        print(" ".join(n for n, _ in pixis))
        for name, row in jobs.items():
            print("".join({"ok": ".", "refuses": "R", "breaks": "B"}[f.result()[0]] for f in row), name, flush=True)
