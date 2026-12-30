#!/usr/bin/env python3
"""Runs generated programs on several builds of nu and prints every program where the reference stands alone.

    compare.py REFERENCE OTHER...  [--seed 1] [--count 500] [--shapes FILE]

Each argument is a nu program, for example from grade.sh --keep. The others vote: a program is printed as REF when the
reference differs from the most common answer among them, and as SPLIT when the others disagree with each other.
Give it every solver build you have, passing or not, and never compare the reference with one build only: two builds
can share a bug. Run a SPLIT program on the untouched pin, without the new syntax, before calling it a finding.
About 1,000 programs on 8 builds take a minute on 4 cores.

STATEMENTS and WRAPPERS below are the ones for #17282 (a file as a command's stdin). For another feature, write a file
that defines the same two lists and SETUP, and pass it as --shapes. A statement should print something, and at least
one in four should not use the feature at all.
"""
import argparse
import collections
import concurrent.futures
import os
import random
import runpy
import shutil
import subprocess
import tempfile

SETUP = "extern ext [...rest]; alias al = ^cat; "  # ext is a copy of cat; in.txt holds the word FILE
STATEMENTS = [
    "$in", "$in | ^cat", "1", "^cat <in in.txt", "^cat <in $in", "$in | ^cat <in in.txt", "'y' | ^cat <in in.txt",
    "^cat <in in.txt o> o1", "^cat <in in.txt o>> $in", "^cat <in in.txt e> e1", "^cat <in in.txt o+e> o2 | ignore",
    "^cat <in in.txt e>| ^cat", "^cat <in in.txt o+e>| ^cat", "'a' | ^cat <in in.txt | ^cat <in in.txt",
    "^cat <in in.txt | complete | get stdout", "let a = (^cat <in in.txt); $a", "FOO=1 ^cat <in in.txt",
    "^cat <in (if true { 'in.txt' } else { 'zz' })", "try { ^cat <in missing } catch { 'c' }",
    "try { ^cat <in in.txt; $in } catch { 'c' }", "if (^cat <in in.txt) == 'FILE' { $in }",
    "for f in ['in.txt'] { ^cat <in $f }", "loop { ^cat <in in.txt; break }", "'z' | do { ^cat <in in.txt; $in }",
    "[1 2] | each { ^cat <in in.txt; $in } | to nuon", "let c = 'cat'; ^$c <in in.txt", "ext <in in.txt", "al <in $in",
    "let c = {|f| ^cat <in $f; $in }; 'k' | do $c 'in.txt'", "match 1 { 1 => (^cat <in in.txt) }",
    "[(^cat <in in.txt) $in] | to nuon", "^cat ...['-'] <in in.txt", "^false <in in.txt; 'after'",
    "with-env {A: 1} { ^cat <in in.txt; $in }", "return (^cat <in in.txt)", "do -i { ^cat <in missing }; 'kept'",
    "[{name: abc}] | ($in | first).name o> o3",
]
WRAPPERS = [
    "%s", "'in.txt' | do { %s }", "def f [] { %s }; 'in.txt' | f", "['in.txt' 'in.txt'] | each { %s } | to nuon",
    "'in.txt' | (%s)", "do {|| %s }", "'in.txt' | if true { %s }", "'in.txt' | try { %s } catch { 'caught' }",
    "^cat <in in.txt | do { %s }", "'in.txt' | do { let q = $in; $q | do { %s } }", "'in.txt' | match 1 { 1 => { %s } }",
    "module m { export def f [] { %s } }; use m f; 'in.txt' | f",
]


def run(nu, code):
    folder = tempfile.mkdtemp(dir="/dev/shm" if os.path.isdir("/dev/shm") else None)
    try:
        with open(f"{folder}/in.txt", "w") as file:
            file.write("FILE")
        os.symlink(shutil.which("cat"), f"{folder}/ext")
        env = {"PATH": f"{folder}:/usr/bin:/bin", "HOME": folder, "NO_COLOR": "1"}
        result = subprocess.run([nu, "-n", "--no-std-lib", "-c", code], cwd=folder, env=env, timeout=20,
                                stdin=subprocess.DEVNULL, capture_output=True)
        error = next((line for line in result.stderr.decode(errors="replace").splitlines() if line.startswith("Error")), "")
        files = tuple((name, open(f"{folder}/{name}", errors="replace").read()) for name in sorted(os.listdir(folder)) if name != "ext")
        return result.returncode, result.stdout.decode(errors="replace"), error, files
    except subprocess.TimeoutExpired:
        return ("TIMEOUT",)
    finally:
        shutil.rmtree(folder, ignore_errors=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("reference")
    parser.add_argument("others", nargs="+")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--count", type=int, default=500)
    parser.add_argument("--shapes")
    options = parser.parse_args()
    shapes = {"SETUP": SETUP, "STATEMENTS": STATEMENTS, "WRAPPERS": WRAPPERS}
    if options.shapes:
        shapes.update(runpy.run_path(options.shapes))
    builds = [os.path.realpath(path) for path in [options.reference, *options.others]]
    pick = random.Random(options.seed)
    programs = set()
    for _ in range(options.count * 20):
        if len(programs) == options.count:
            break
        body = "; ".join(pick.choice(shapes["STATEMENTS"]) for _ in range(pick.choice([1, 2, 2, 3, 3])))
        programs.add(pick.choice(shapes["WRAPPERS"]) % body)
    programs = sorted(programs)
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        jobs = {(code, nu): pool.submit(run, nu, shapes["SETUP"] + code) for code in programs for nu in builds}
    alone = split = passed = 0
    for code in programs:
        reference, *votes = [jobs[code, nu].result() for nu in builds]
        answer, count = collections.Counter(votes).most_common(1)[0]
        passed += answer[0] == 0
        if reference != answer:
            alone += 1
            print(f"REF    {code}\n         reference {reference}\n         {count} of {len(votes)}    {answer}")
        elif count < len(votes):
            split += 1
            odd = [os.path.basename(nu) for nu, vote in zip(builds[1:], votes) if vote != answer]
            print(f"SPLIT  {code}\n         not with the rest: {', '.join(odd)}")
    print(f"{len(programs)} programs, {passed} of them succeed; the reference stands alone on {alone}, the others split on {split}")


main()
