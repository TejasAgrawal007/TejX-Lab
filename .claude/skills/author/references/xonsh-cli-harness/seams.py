#!/usr/bin/env python3
"""Compare every way that the output of two commands can meet with one command that prints the same text.

    python3 -I seams.py PYTHON PIN_TREE BUILD_TREE...

PYTHON is an interpreter with xonsh's requirements. PIN_TREE is the untouched checkout and gives the right answers, from
`$(sh -c "printf A; printf B")`. Each BUILD_TREE answers for `$(printf A; printf B)`. 380 cases, about 15 seconds a tree.
For another program, change ENDS and STARTS, and the two templates in worker().
"""
from concurrent.futures import ThreadPoolExecutor
import json
import os
import shutil
import subprocess
import sys
import tempfile

# How the first part can end and the second can begin: no line end, one, two, every other character that ends a line
# for str.splitlines(), half of a character, nothing at all.
ENDS = [r"a", r"a\n", r"a\n\n", r"a\f", r"a\v", r"a\r", r"a\r\n", r"a\034", r"a\035", r"a\036", r"a\302\205",
        r"a\342\200\250", r"a\342\200\251", r"a\342\202", r"\033[1ma\033[0m", r"", r"\n", r"\f", r"a\n\f"]
STARTS = [r"b", r"b\n", r"\nb\n", r"\n", r"", r"\254", r"\fb\n", r"b\f", r"b\nc\n", r"\r\n"]
FORMATS = ("stream_lines", "list_lines")


def worker(one, target):
    from xonsh.built_ins import XSH
    from xonsh.main import setup

    setup(shell_type="none")
    XSH.env["XONSH_SUBPROC_RAISE_ERROR"] = False
    answers = {}
    for form in FORMATS:
        XSH.env["XONSH_SUBPROC_OUTPUT_FORMAT"] = form
        for end in ENDS:
            for start in STARTS:
                a, b = end.replace("\\", "\\\\"), start.replace("\\", "\\\\")
                code = f"$(sh -c \"printf '{a}'; printf '{b}'\")" if one else f"$(printf '{a}'; printf '{b}')"
                try:
                    answer = XSH.execer.eval(code, glbs={}, locs={})
                except BaseException as error:
                    answer = f"raised {type(error).__name__}"
                answers[f"{form:12} {end!r} + {start!r}"] = answer
    with open(target, "w") as file:
        json.dump(answers, file)


def answers(python, tree, one):
    with tempfile.TemporaryDirectory() as folder:
        target = os.path.join(folder, "answers.json")
        env = {**os.environ, "PYTHONPATH": os.path.abspath(tree), "HOME": folder}
        done = subprocess.run([python, os.path.abspath(__file__), "--worker", str(int(one)), target], env=env, cwd=folder,
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=300)
        if not os.path.exists(target):
            sys.exit(f"{tree}: no answers\n{done.stderr[-1500:]}")
        with open(target) as file:
            return json.load(file)


def main():
    python, pin, *trees = sys.argv[1:]
    python = shutil.which(os.path.abspath(python)) or python
    with ThreadPoolExecutor(3) as pool:
        right = pool.submit(answers, python, pin, True)
        found = {tree: pool.submit(answers, python, tree, False) for tree in trees}
    right = right.result()
    for tree, result in found.items():
        wrong = {case: got for case, got in result.result().items() if got != right[case]}
        print(f"{tree}: {len(wrong)} of {len(right)} differ")
        for case, got in list(wrong.items())[:12]:
            print(f"    {case}: {got!r}, one command gives {right[case]!r}")


if __name__ == "__main__":
    if sys.argv[1:2] == ["--worker"]:
        worker(sys.argv[2] == "1", sys.argv[3])
    elif len(sys.argv) < 4:
        sys.exit(__doc__)
    else:
        main()
