#!/usr/bin/env python3
"""Every way to give an option x every other word x every kind of command, with the untouched pin as the judge.

    call_matrix.py PIN_NU BUILD_NU... [--show 10]

Each argument is a nu program, for example from grade.sh --keep. About 6,200 calls, a minute for each build on 4 cores.
This is the version for #16358 (`--name!` marks a flag as required). For another change to signatures or calls, edit the
tables and judge(). The idea stays: write the option in every spelling, put every other word before and after it, and let
the pin answer for the same call without the new syntax. A build prints how many calls differ from the rule, by kind.

Compare the counts of two builds as well. The accepted reference and the passing run differed from the rule on
436 calls each, in the same groups. A solver run whose groups differ from the reference's shows where Trial QA will look.
"""
import argparse
import collections
import concurrent.futures
import itertools
import os
import subprocess
import tempfile

FLAGS = "--name{mark}(-n): string, --other(-o): string, --loud(-l)"
BODY = "{ {n: $name, o: $other, l: $loud, i: $in, r: REST} | to nuon | save ran.log }"
KINDS = {  # {mark} is empty for the pin and "!" for the builds
    "def": f"def w [{FLAGS}, ...rest: string] " + BODY.replace("REST", "$rest"),
    "def, no rest": f"def w [{FLAGS}] " + BODY.replace("REST", "0"),
    "wrapped": f"def --wrapped w [{FLAGS}, ...rest] " + BODY.replace("REST", "$rest"),
    "wrapped, positional": f"def --wrapped w [{FLAGS}, first: string, ...rest] " + BODY.replace("REST", "[$first ...$rest]"),
    "extern": f"extern w [{FLAGS}, ...rest: string]",
    "extern --strict": f"extern --strict w [{FLAGS}]",
}
SETUP = "let v = 'a'; let z = null; let r = {name: a}; let ro = {other: b}; let h = [--help]\n"
GIVEN = ["--name a", "--name=a", "-n a", "-ln a", "--name $v", "--name ($v)", "...{name: a}", "...$r", "...{name: a} ...[p]"]
NOT_GIVEN = ["", "--name $z", "--name=$z", "...{}", "...{name: null}", "...{other: b}", "...$ro", "...$z", "...[p q]",
             "--other b", "--other --name"]
WORDS = ["", "--help", "-h", "x", "x --help", "--help x", "-- --help", "--help -- y", "--zzz", "--zzz --help", "-l --help",
         "--help --help", "'--help'", "-hx", "...[--help]", "...[x --help]", "...[--] --help", "...[--help --]", "--help ...[p]", "...$h"]
USES = {"direct": "w {}", "alias": "alias k = w\nk {}", "pipe": "'in' | w {}", "inner": "do { w {} }"}


def asks_for_help(word):
    words = word.replace("...$h", "--help").replace("...[", "").replace("]", "").split()
    return "--help" in (words[:words.index("--")] if "--" in words else words)


def judge(kind, given, help_word, pin):
    """The results that are right for this call. `pin` is what the pin does with it when nothing is marked."""
    if given:
        return {pin}
    if kind.startswith("def"):
        return {pin if pin in (("help",), ("refused",)) else ("refused",)}
    if not help_word:
        return {("refused",)}
    if kind.startswith("extern"):
        return {pin}
    return {("help",), ("refused",)} if pin == ("refused",) else {("help",)}


def calls():
    for kind, give, word, after, use in itertools.product(KINDS, GIVEN + NOT_GIVEN, WORDS, (False, True), USES):
        if after and not (give and word):
            continue
        if "..." in give + word and kind.startswith("extern"):  # spreads into an extern are out of scope
            continue
        if use != "direct" and (len(give) * 7 + len(word) * 3 + len(kind) + after + len(use)) % 4:  # a quarter of the rest
            continue
        text = " ".join(part for part in ((word, give) if after else (give, word)) if part)
        given = give in GIVEN and (not (after and "--" in word.split()) or "..." in give)
        yield kind, give, word, use, given, SETUP + KINDS[kind] + "\n" + USES[use].replace("{}", text)


def run(nu, code):
    with tempfile.TemporaryDirectory(dir="/dev/shm" if os.path.isdir("/dev/shm") else None) as folder:
        os.mkdir(f"{folder}/bin")
        with open(f"{folder}/bin/w", "w") as program:
            program.write("#!/bin/sh\nprintf '%s ' \"$@\" > ran.log\nprintf . >> ran.log\n")
        os.chmod(f"{folder}/bin/w", 0o755)
        try:
            result = subprocess.run([nu, "-n", "-c", code], cwd=folder, env={"PATH": f"{folder}/bin", "HOME": folder},
                                    stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30)
        except subprocess.TimeoutExpired:
            return ("timeout",)
        ran = open(f"{folder}/ran.log").read() if os.path.exists(f"{folder}/ran.log") else None
    if result.returncode == 0:
        return ("ran", ran) if ran is not None else ("help",) if "Usage" in result.stdout else ("odd", result.stdout[:40])
    return ("refused",) if ran is None else ("ran, then failed", ran)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pin")
    parser.add_argument("builds", nargs="+")
    parser.add_argument("--show", type=int, default=10, help="examples for each build")
    args = parser.parse_args()

    def check(call):
        kind, give, word, use, given, code = call
        pin = run(args.pin, code.replace("{mark}", ""))
        right = judge(kind, given, asks_for_help(word), pin)
        return call, right, [run(nu, code.replace("{mark}", "!")) for nu in args.builds]

    everything = list(calls())
    wrong = collections.defaultdict(list)
    with concurrent.futures.ThreadPoolExecutor(2 * (os.cpu_count() or 2)) as pool:
        for call, right, results in pool.map(check, everything):
            for nu, result in zip(args.builds, results):
                if result not in right:
                    wrong[nu].append((call, right, result))
    print(len(everything), "calls")
    for nu in args.builds:
        print(f"== {os.path.basename(nu)}: {len(wrong[nu])} differ")
        kinds = collections.Counter((call[0], "given" if call[4] else call[1] or "not given", sorted(right)[0][0], result[0])
                                    for call, right, result in wrong[nu])
        for (kind, give, right, result), count in kinds.most_common():
            print(f"  {count:4} {kind} | {give} | should be: {right} | is: {result}")
        for call, right, result in wrong[nu][:args.show]:
            print("   e.g.", call[5].splitlines()[-1], "|", call[0], "| should be", sorted(right), "| is", result)


if __name__ == "__main__":
    main()
