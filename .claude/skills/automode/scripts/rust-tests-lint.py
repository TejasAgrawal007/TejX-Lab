#!/usr/bin/env python3
"""Mistakes in a Rust test.patch that the platform reports only after a paid build: rust-tests-lint.py test.patch

FAIL  a standard macro without its full path. Verify Solution stops with "macro shadowing" before any test runs. It cost
      a run on pixi #4569 and again on pixi #6940, both times with the rule already written in the recipe.
FAIL  test.sh names CARGO_HOME. The grader points it at its own clean copy and refuses such a file.
WARN  test.sh runs cargo and does not unset SOURCE_DATE_EPOCH. Shipd's sandbox sets it and build scripts watch it, so cargo
      compiles the C libraries, and everything that uses them, again.
Exits 1 on a FAIL. Prints nothing for a patch without Rust tests.
"""
import re, sys

MACROS = "assert|assert_eq|assert_ne|debug_assert|format|vec|env|option_env|panic|matches|write|writeln|print|println|eprint|eprintln|include_str|include_bytes|concat|todo|unreachable|unimplemented"
BARE = re.compile(rf"(?<![:\w!])({MACROS})!\s*[(\[{{]")
STRINGS = re.compile(r'r(#+)".*?"\1|r"[^"]*"|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])\'', re.S)


def added(patch):
    files, name = {}, None
    for line in patch.splitlines():
        if line.startswith("+++ "):
            name = line[6:].strip() if line.startswith("+++ b/") else None
        elif line.startswith("@@"):
            number = int(re.search(r"\+(\d+)", line).group(1))
        elif name and line[:1] in ("+", " "):
            if line[0] == "+":
                files.setdefault(name, []).append((number, line[1:]))
            number += 1
    return files


def lint(patch):
    fails, warns = [], []
    files = added(patch)
    if not any(f.endswith(".rs") for f in files):
        return fails, warns
    for name, lines in files.items():
        text = "\n".join(l for _, l in lines)
        if name.endswith(".rs"):
            blank = lambda m: re.sub(r"[^\n]", " ", m.group(0))
            code = re.sub(r"//[^\n]*", blank, STRINGS.sub(blank, text))
            for (number, line), bare in zip(lines, code.split("\n")):
                for m in BARE.finditer(bare):
                    fails.append(f"{name}:{number}: {m.group(1)}! needs its full path, ::std::{m.group(1)}!")
        elif name.endswith("test.sh"):
            if "CARGO_HOME" in text:
                fails.append(f"{name}: names CARGO_HOME, which the grader sets itself and refuses to see here")
            if re.search(r"\bcargo (test|nextest)\b", text):
                if not re.search(r"\bunset\b[^\n]*\bSOURCE_DATE_EPOCH\b|env -u SOURCE_DATE_EPOCH", text):
                    warns.append(f"{name}: does not unset SOURCE_DATE_EPOCH, which makes cargo compile C libraries again in Shipd's sandbox")
    return fails, warns


if __name__ == "__main__":
    fails, warns = lint(open(sys.argv[1], encoding="utf-8", errors="replace").read())
    for f in fails[:20]: print("  FAIL", f)
    if len(fails) > 20: print(f"  FAIL and {len(fails) - 20} more")
    for w in warns: print("  WARN", w)
    sys.exit(1 if fails else 0)
