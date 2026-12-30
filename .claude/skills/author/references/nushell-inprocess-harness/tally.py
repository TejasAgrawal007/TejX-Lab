"""Counts, for each build, the programs whose answer is not the judge's.

    tally.py DIR PIN BUILD... [--show N]

Reads DIR/<set>.<build>.out from probe.sh. `before` is judged by the build called PIN (the untouched commit), the other
sets by themselves. Two errors count as equal in `before`, because a wording may change; in the other sets they do not.
Read every row it shows. A difference is a defect, a missing sentence in the prompt, or something to rule out of scope.
"""
import argparse
import os
import re

ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ask.add_argument("dir"); ask.add_argument("pin"); ask.add_argument("builds", nargs="+"); ask.add_argument("--show", type=int, default=6)
args = ask.parse_args()


def answers(name, build):
    found, call = {}, None
    with open(os.path.join(args.dir, f"{name}.{build}.out")) as lines:
        for line in lines:
            line = line.rstrip("\n")
            if line.startswith("    => "):
                found[call] = line[7:]
            else:
                call = line.split(" # ", 1)[1]
    return found


def plain(answer):
    return "error" if answer.startswith(('"E: ', "ERR ")) else answer


sets = sorted(f[:-4] for f in os.listdir(args.dir) if f.endswith(".txt"))
for name in sets:
    judge = answers(name, args.pin) if name == "before" else None
    results = {build: answers(name, build) for build in args.builds}
    wrong = {}
    for build, found in results.items():
        for call, answer in found.items():
            bad = plain(answer) != plain(judge[call]) if judge else answer != '"same"' and answer != "same"
            if bad:
                wrong.setdefault(call, []).append(build)
    print(f"## {name}: " + ", ".join(f"{b} {sum(b in w for w in wrong.values())} of {len(results[b])}" for b in args.builds))
    kinds = {}
    for call, builds in wrong.items():
        kinds.setdefault(tuple(builds), []).append(call)
    for builds, calls in sorted(kinds.items(), key=lambda item: -len(item[1])):
        print(f"  {len(calls)} only in {', '.join(builds)}")
        for call in calls[:args.show]:
            answer = re.sub(r"TestError \{ location: [^,]*, kind: ", "", results[builds[0]][call])
            print(f"    {call[:170]}\n        {answer[:230]}" + (f"\n        pin: {judge[call][:120]}" if judge else ""))
