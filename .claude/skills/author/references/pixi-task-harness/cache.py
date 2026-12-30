#!/usr/bin/env python3
"""What a cached pixi task does when something around it changes, on every program at once.

  cache.py NAME=PROGRAM ...      R = ran, . = skipped, ! = error, one letter for each command

A row where the programs differ is marked. The rows without a table of variables have
the untouched pixi as their judge. For another feature change NEW, the lines that switch it on, and the words in the rows.
Every row that ends in a needless run is a strike in Trial QA, although the output is right.
"""
import os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

HEAD = '[workspace]\nname = "a"\nchannels = []\nplatforms = ["linux-64"]\n'
NEW = '[vars]\nmode = "rel"\nother = "u"\n'
ELSEWHERE = '[feature.x.vars]\nmode = "rel"\nother = "u"\n[environments]\nx = ["x"]\n'
IN, OUT = ', inputs = ["in"] }', ', outputs = ["o.txt"] }'
FOLDER = 'S = "{{ pixi.init_cwd }}"'


def task(cmd, env, tail, args=""):
    return '[tasks]\nt = { cmd = "echo ran %s", env = { %s }%s%s\n' % (cmd, env, args, tail)


MODE, ARG = task("$M", 'M = "{{ mode }}"', IN), task("$M", 'M = "{{ k }}"', IN, ', args = ["k"]')
THREE = ["t", "docs:t", "t"]
ROWS = {
    # the new key is not there: the untouched program is the judge
    "no table, folder in env": (task("", FOLDER, IN), THREE),
    "no table, folder in the command": (task("{{ pixi.init_cwd }}", 'A = "1"', IN), THREE),
    "no table, argument only in env": (ARG, ["t a", "t b", "t b", "t a"]),
    # the key is there and this task does not use it: the same answers as above
    "unused table, folder in env": (NEW + task("", FOLDER, IN), THREE),
    "unused table, the same with outputs": (NEW + task("> o.txt; echo ran", FOLDER, OUT), THREE),
    "table only in another environment": (task("", FOLDER, IN) + ELSEWHERE, THREE),
    "table, argument only in env": (NEW + ARG, ["t a", "t b", "t b", "t a"]),
    "table added to the file later": (task("$M", 'M = "quick"', IN), ["t", "ADD", "t"]),
    "--var that this task does not use": (NEW + task("$A", 'A = "1"', IN), ["t", "--var mode=z t", "t"]),
    "the same, no variables here": (task("$A", 'A = "1"', IN) + ELSEWHERE, ["t", "--var mode=z t", "t"]),
    "one of two variables replaced": (NEW + MODE, ["t", "--var other=z t", "t"]),
    "replaced by the value it has": (NEW + MODE, ["t", "--var mode=rel t"]),
    # the key is used: the change must be noticed, and nothing beside it
    "variable only in env": (NEW + MODE, ["t", "--var mode=z t", "--var mode=z t"]),
    "plain, --var, plain": (NEW + MODE, ["t", "--var mode=z t", "t"]),
    "the same with outputs": (NEW + task("$M; echo $M > o.txt", 'M = "{{ mode }}"', OUT), ["t", "--var mode=z t", "t"]),
    "the same, in the command": (NEW + '[tasks]\nt = { cmd = "echo ran {{ mode }}"' + IN + "\n", ["t", "--var mode=z t", "t"]),
    "in the command, folder in env": (NEW + task("{{ mode }}", FOLDER, IN), ["t", "docs:t", "--var mode=z t", "docs:--var mode=z t"]),
    "one entry each in env": (NEW + task("$M", FOLDER + ', M = "{{ mode }}"', IN), ["t", "docs:t", "--var mode=z t"]),
    "an expression in env": (NEW + task("$M", 'M = "{{ mode | upper }}"', IN), ["t", "--var mode=z t", "--var mode=z t"]),
    "an argument hides the variable": (NEW + task("$M", 'M = "{{ mode }}"', IN, ', args = [{ arg = "mode", default = "d" }]'), ["t", "--var mode=z t"]),
    "two environments, one task": (NEW + MODE + '[feature.f.vars]\nmode = "f"\n[environments]\nf = ["f"]\n',
                                   ["-e default t", "-e f t", "-e default t", "-e f t"]),
    "value edited in the file": (NEW + MODE, ["t", "EDIT", "t"]),
}


def answers(job):
    program, row = job
    tables, commands = ROWS[row]
    said = ""
    with tempfile.TemporaryDirectory() as folder:
        for name in ("home", "docs"):
            os.mkdir(f"{folder}/{name}")
        open(f"{folder}/in", "w").write("x")
        manifest = f"{folder}/pixi.toml"
        open(manifest, "w").write(HEAD + tables)
        env = {"PATH": os.environ["PATH"], "HOME": f"{folder}/home", "PIXI_HOME": f"{folder}/home/p", "NO_COLOR": "1"}
        for command in commands:
            if command in ("ADD", "EDIT"):
                text = open(manifest).read()
                text = text.replace("[tasks]", NEW + "[tasks]") if command == "ADD" else text.replace('"rel"', '"deb"')
                open(manifest, "w").write(text)
                continue
            where, _, words = command.rpartition("docs:") if command.startswith("docs:") else ("", "", command)
            place = f"{folder}/docs" if command.startswith("docs:") else folder
            done = subprocess.run([program, "run", *words.split()], cwd=place, env=env, capture_output=True, text=True, timeout=60)
            said += "!" if done.returncode else "R" if done.stdout.strip() else "."
    return said


if __name__ == "__main__":
    programs = [one.split("=", 1) for one in sys.argv[1:]] or sys.exit(__doc__)
    jobs = [(os.path.abspath(path), row) for row in ROWS for _, path in programs]
    with ThreadPoolExecutor(8) as pool:
        found = dict(zip(jobs, pool.map(answers, jobs)))
    print(" " * 38 + " ".join(f"{name[:9]:9}" for name, _ in programs))
    for row in ROWS:
        said = [found[os.path.abspath(path), row] for _, path in programs]
        know = {one for one in said if set(one) != {"!"}}      # a program without the feature only answers the first rows
        print((f"{row:38}" + " ".join(f"{one:9}" for one in said)).rstrip() + ("" if len(know) < 2 else "   <-"))
