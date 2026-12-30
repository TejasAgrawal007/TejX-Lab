#!/usr/bin/env python3
"""Random chains of commands: a build's `$(chain)` against the same chain on a line of its own in the untouched pin.

    python3 -I chains.py PYTHON PIN_TREE BUILD_TREE [SEED] [BATCHES]

Compares the printed text and whether the line raises. A batch is 20 chains, and 20 batches take about a minute.
"""
from concurrent.futures import ThreadPoolExecutor
import os
import random
import shutil
import subprocess
import sys
import tempfile

COMMANDS = ["echo a", "printf b", "false", "true", "@error_ignore false", "echo c | cat", "hi", "bad", 'echo "x; y"',
            'sh -c "echo e; exit 3"', "echo d | false", 'printf "f\\n\\n"', "printf 'g\\f'"]
HEAD = """import subprocess
$XONSH_SUBPROC_RAISE_ERROR = {raising}
aliases['hi'] = lambda: print('hello')
def _bad():
    print('oops'); return 2
aliases['bad'] = _bad
"""
CASE = "print('@@', flush=True)\ntry:\n    {line}\nexcept subprocess.CalledProcessError:\n    print('RAISED', flush=True)\n"


def chain(pick):
    while True:
        groups = []
        for _ in range(pick.choice([1, 2, 2, 3])):
            joiner = pick.choice([" && ", " || ", " and ", " or "])
            groups.append(joiner.join(pick.choice(COMMANDS) for _ in range(pick.choice([1, 1, 2, 3]))))
        text = pick.choice(["; ", " ; ", ";"]).join(groups) + pick.choice(["", "", "", ";"])
        if any(mark in text for mark in (";", "&&", "||", " and ", " or ")):
            return text


def run(python, tree, script):
    with tempfile.TemporaryDirectory() as folder:
        env = {**os.environ, "PYTHONPATH": os.path.abspath(tree), "PYTHONUNBUFFERED": "1", "HOME": folder}
        done = subprocess.run([python, "-m", "xonsh", "--no-rc", "-c", script], cwd=folder, env=env, text=True,
                              stdin=subprocess.DEVNULL, capture_output=True, timeout=110)
    return done.stdout.split("@@\n")[1:], done.stderr


def compare(python, pin, build, raising, chains):
    head = HEAD.format(raising=raising)
    bare, bare_error = run(python, pin, head + "".join(CASE.format(line=c) for c in chains))
    captured, error = run(python, build, head + "".join(CASE.format(line=f"print(repr($({c})), flush=True)") for c in chains))
    if len(bare) != len(chains) or len(captured) != len(chains):
        return [("the script stopped early", len(bare), len(captured), (bare_error + error)[-400:])]
    wrong = []
    for text, printed, got in zip(chains, bare, captured):
        one_line = len(printed.splitlines()) == 1
        want = "RAISED" if printed.endswith("RAISED\n") else repr(printed.rstrip("\n") if one_line else printed)
        if got.strip() != want:
            wrong.append((text, f"raising={raising}", "want", want, "got", got.strip()))
    return wrong


def main():
    python, pin, build = sys.argv[1:4]
    python = shutil.which(os.path.abspath(python)) or python
    pick = random.Random(int(sys.argv[4]) if len(sys.argv) > 4 else 1)
    count = int(sys.argv[5]) if len(sys.argv) > 5 else 20
    batches = [(pick.choice([True, True, False]), [chain(pick) for _ in range(20)]) for _ in range(count)]
    with ThreadPoolExecutor(3) as pool:
        wrong = [row for rows in pool.map(lambda batch: compare(python, pin, build, *batch), batches) for row in rows]
    print(f"{count * 20} chains, {len(wrong)} differences")
    for row in wrong[:12]:
        print("   ", *row)


if __name__ == "__main__":
    sys.exit(__doc__) if len(sys.argv) < 4 else main()
