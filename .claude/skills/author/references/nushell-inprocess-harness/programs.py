"""Writes random Nushell programs for a feature that gives commands a cell path.

    programs.py DIR [--seed N] [--count N]

Each program carries its own judge, so no expected value comes from the author's head:

    row.txt      cmd <path with a row number>       against  update <path> { cmd }
    several.txt  cmd <path> <path> ...              against  the command once for each path, one after the other
    typed.txt    let x = (... | cmd <path>); $x     against  the same call without `let`
    before.txt   paths without a row number, none   against  the untouched pin (tally.py does the comparison)

Change CELLS, COMMANDS and the four judges for another feature. Keep null cells, errors and nested values in CELLS:
the two Trial QA rounds that failed on #13632 struck exactly what the first version of this file had left out.
"""
import argparse
import os
import random

CELLS = ["ab", "' x '", "'1'", "5", "1.6", "true", "null", "null", "3kb", "2min", "[ab ' c ']", "['1' null]", "[1.6 2.4]",
         "{b: ' q '}", "{b: null}", "{b: '7' c: [1.5 2.5]}", "[[b]; [' m '] [null]]", "[]", "{}", "0x[01 02]"]
COMMANDS = ["str trim", "str trim --char a", "str reverse", "str upcase", "str length", "str replace a z", "str contains a",
            "str substring 0..0", "into string", "into int", "into float", "into bool", "into bool --relaxed", "into binary",
            "into duration", "into filesize", "math round", "math abs", "math sqrt", "ansi link", "ansi strip", "hash md5",
            "url encode", "bytes length", "format filesize kB", "format duration sec"]
# For typed.txt: commands that take a list of text without a path, so that a refusal can only come from the `let`.
ON_TEXT = [c for c in COMMANDS if c.startswith(("str ", "into ", "hash ", "url ")) and "bool" not in c]
COLUMNS = ["a", "n"]
pick = random.choice


def table(rows=None):
    row = lambda: "{" + ", ".join(f"{c}: {pick(CELLS)}" for c in random.sample(COLUMNS, random.randint(1, 2))) + "}"
    return "[" + " ".join(row() for _ in range(rows or random.randint(2, 4))) + "]"


def mark():
    return pick(["", "", "", "?", "!"])


def path(row):
    parts = [pick(COLUMNS) + mark()]
    if random.random() < .35:
        inner = ["b" + mark(), "c" + mark()]
        parts.append(pick(inner + [f"{random.randint(0, 2)}{pick(['', '?'])}"] if row else inner))
    if row:
        parts.insert(pick([0, 0, 1]), f"{random.randint(0, 4)}{pick(['', '', '?'])}")
    return ".".join(parts)


def caught(body):
    return f"try {{ {body} | to json -r }} catch {{|e| 'E: ' + $e.msg }}"


def judged(source, mine, oracle):
    """Two errors are the same only when their text is: counting any two errors as equal hides defects."""
    return (f"let i = {source}; let r = {caught('$i' + mine)}; let u = {caught('$i' + oracle)}; "
            f"if $r == $u {{ 'same' }} else {{ $'DIFF ($r) ORACLE ($u)' }} # {source}{mine}")


def programs(count):
    sets = {"row": [], "several": [], "typed": [], "before": []}
    for _ in range(count):
        source, command = table(), pick(COMMANDS)
        stream, tail = pick(["", " | each {|r| $r}"]), pick(["", "", " | first 1", " | first 2"])
        one = path(True)
        sets["row"].append(judged(source, f"{stream} | {command} {one}{tail}", f"{stream} | update {one} {{ {command} }}{tail}"))
        many = [path(random.random() < .65) for _ in range(pick([2, 2, 3]))]
        chain = "".join(f" | {command} {p}" for p in many)
        sets["several"].append(judged(source, f"{stream} | {command} {' '.join(many)}{tail}", f"{stream}{chain}{tail}"))
        values = "[" + " ".join(pick(["'1'", "'2'", "'3'"]) for _ in range(3)) + "]"
        call = f"{values} | {pick(ON_TEXT)} {random.randint(0, 2)}"
        sets["typed"].append(f"let p = {caught(call)}; let l = {caught(f'let x = ({call}); $x')}; "
                             f"if $p == $l {{ 'same' }} else {{ $'DIFF ($l) ORACLE ($p)' }} # {call}")
        shape = random.random()
        if shape < .6:
            given, at = source + stream, " ".join(path(False) for _ in range(pick([1, 1, 2])))
        elif shape < .85:
            given = "{" + f"a: {pick(CELLS)}, n: {pick(CELLS)}, t: {table(2)}" + "}"
            at = pick(["a?", "n?", "a", "a.b?", "t.0.a", "t.0.a?", "t.1.n?", "t.a", "a? n?"])
        else:
            given, at = f"({pick([source, pick(CELLS)])})", ""
        sets["before"].append(f"{caught(f'{given} | {command} {at}')} # {given} | {command} {at}")
    return sets


if __name__ == "__main__":
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("dir"); ask.add_argument("--seed", type=int, default=1); ask.add_argument("--count", type=int, default=400)
    args = ask.parse_args(); random.seed(args.seed); os.makedirs(args.dir, exist_ok=True)
    for name, lines in programs(args.count).items():
        lines = list(dict.fromkeys(lines))
        with open(os.path.join(args.dir, name + ".txt"), "w") as out:
            out.write("\n".join(lines) + "\n")
        print(name, len(lines))
