#!/usr/bin/env python3
"""Count how often each saved agent run raised a rule in its own words, helper agents included.

    shipd runs list ID --json > runs.json
    shipd runs download ID --run RUN --all-artifacts -d FOLDER
    python3 -I raised.py --runs runs.json --pattern 'commit_creds|setns.{0,80}dumpab' [--show 3] FOLDER...

Each FOLDER holds one folder per run with its trajectory.json. Tool output, the prompt and system text are not counted.
Zero in every run: the prompt never raises the question, so one more run of it rarely helps. Many mentions and a fail: read
where the run dropped the rule. Zero from a run that reports little of its reasoning proves nothing, so try the pattern
first on a rule that the run did handle.
"""
import argparse
import json
from pathlib import Path
import re


def texts(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, list):
        for item in value:
            yield from texts(item)
    elif isinstance(value, dict):
        for key, item in value.items():
            if key not in ("type", "id"):
                yield from texts(item)


def steps(trajectory, name="main"):
    for number, step in enumerate(trajectory.get("steps") or []):
        if step.get("source") not in ("user", "system"):
            yield name, number, step
    for number, child in enumerate(trajectory.get("subagent_trajectories") or [], 1):
        if isinstance(child, dict):
            yield from steps(child, f"helper {number}")


def mentions(trajectory, pattern):
    found, seen, words = [], set(), 0
    for name, number, step in steps(trajectory):
        for key in ("reasoning_content", "message"):
            for text in texts(step.get(key) or ""):
                words += len(text.split())
                for sentence in re.split(r"(?<=[.!?])\s+|\n+", text):
                    sentence = " ".join(sentence.split())
                    if sentence not in seen and pattern.search(sentence):
                        seen.add(sentence)
                        found.append((name, number, sentence))
    return found, words


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("folders", nargs="+", type=Path)
    parser.add_argument("--pattern", required=True, help="regular expression, case is ignored")
    parser.add_argument("--runs", type=Path, help="output of: shipd runs list ID --json")
    parser.add_argument("--show", type=int, default=0, help="sentences to print for each run")
    args = parser.parse_args()
    pattern = re.compile(args.pattern, re.I)
    known = {}
    if args.runs:
        data = json.loads(args.runs.read_text())
        known = {run["id"]: run for run in (data if isinstance(data, list) else data["runs"])}
    files = [path for folder in args.folders for path in sorted(folder.glob("**/trajectory.json"))]
    if not files:
        parser.error("no trajectory.json below these folders")
    print("folder\trun\tmodel\tverdict\tmentions\tfirst\twords read")
    for path in files:
        run = path.parent.name
        found, words = mentions(json.loads(path.read_text()), pattern)
        row = known.get(run, {})
        first = f"{found[0][0]} {found[0][1]}" if found else "-"
        print(path.parent.parent.name, run[:8], row.get("label", "?"), row.get("verdict") or "?", len(found), first, words, sep="\t")
        for name, number, sentence in found[:args.show]:
            print(f"    {name} {number}: {sentence[:300]}")


if __name__ == "__main__":
    main()
