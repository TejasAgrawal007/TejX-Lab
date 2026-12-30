#!/usr/bin/env python3
"""Take every added line of the reference out, one at a time, and list the lines that the hidden tests do not miss.

    linecut.py TREE --test CMD [--build CMD] [--only REGEX] [--skip REGEX] [--jobs N] [--timeout SECONDS] [--part I/N]

TREE is a checkout of the pin with solution.patch and test.patch applied and not committed. Nothing in it is changed:
the work happens in copies. An `if` is turned round instead of taken out. CMD runs in a shell inside the copy. A line
whose removal breaks --build says nothing, and a run that hits the timeout counts as caught.

    linecut.py repo --build 'go build -o /dev/null ./cmd/mlr' --test 'go test -count=1 -failfast ./test/input_by_name'

For each survivor ask: does a sentence of the prompt promise it? Yes: a row is missing. The prompt should rule it out:
one plain fact. Neither, and it is not speed, wording or an error path: take the line out of the reference.
"""
import argparse, collections, concurrent.futures, os, queue, re, shutil, signal, subprocess, tempfile

SKIP = r"(^|/)(tests?|testdata|__tests__|spec|docs?|man|examples?)/|_test\.\w+$|(^|/)test_[^/]*$|\.(test|spec)\.\w+$|\.(md|in|txt|rst|adoc|json|lock|snap|\d)$"
NOTHING = re.compile(r"^(//|#(?!\[)|/?\*|\"\"\"|'''|import\b|package\b|use\b|from\b|func\b|type\b|def\b|class\b|(pub\b.*\s)?(fn|struct|enum|impl|trait|mod)\b|(export\s+)?(interface|function)\b|else\b|@)|^[\W_]*$|^\} else \{$")
IF = re.compile(r"^(\s*(?:\} )?(?:else )?(?:el)?if )(.+?)(\s*(?:\{|:)\s*(?:(?://|#).*)?)$")


def added(tree):
    """-> [(path, line number, text)] of every added line, new files included, without touching the index"""
    index = subprocess.run(["git", "rev-parse", "--git-path", "index"], cwd=tree, stdout=subprocess.PIPE, text=True, check=True).stdout.strip()
    with tempfile.TemporaryDirectory() as d:
        env = dict(os.environ, GIT_INDEX_FILE=os.path.join(d, "index"))
        shutil.copy(os.path.join(tree, index), env["GIT_INDEX_FILE"])
        subprocess.run(["git", "add", "-N", "."], cwd=tree, env=env, check=True)
        diff = subprocess.run(["git", "-c", "core.quotepath=off", "diff", "-U0", "--no-color", "--no-ext-diff", "HEAD"], cwd=tree, env=env, stdout=subprocess.PIPE, check=True).stdout
    out, path, n = [], None, 0
    for line in diff.decode("utf-8", "replace").split("\n"):
        if line.startswith("+++ "):
            path = line[6:].rstrip("\t") if line.startswith("+++ b/") else None
        elif line.startswith("@@"):
            n = int(re.search(r"\+(\d+)", line).group(1)) - 1
        elif line.startswith("+") and path:
            n += 1
            out.append((path, n, line[1:]))
    return out


def change(path, text):
    """-> (what the line becomes, whether it was turned round), or None when there is nothing to learn from it"""
    if NOTHING.search(text.strip()):
        return None
    m = IF.match(text)
    if not m:
        return "", False
    first, sep, cond = m.group(2).rpartition("; ")
    if cond.startswith("let "):
        return None
    if path.endswith(".py"):
        cond = "not (%s)" % cond
    else:
        cond = "(!%s)" % cond if cond.startswith("(") and cond.endswith(")") else "!(%s)" % cond
    return m.group(1) + first + sep + cond + m.group(3), True


def shell(cmd, cwd, timeout):
    p = subprocess.Popen(cmd, shell=True, cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        out = p.communicate(timeout=timeout)[0]
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        p.communicate()
        return None, b""
    return p.returncode, out


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("tree"), a.add_argument("--test", required=True), a.add_argument("--build")
    a.add_argument("--only", default=""), a.add_argument("--skip", default=SKIP), a.add_argument("--jobs", type=int, default=3)
    a.add_argument("--timeout", type=float, default=120), a.add_argument("--part", default="0/1")
    a = a.parse_args()
    tree = os.path.abspath(a.tree)
    jobs = [(p, n, t, change(p, t)) for p, n, t in added(tree) if re.search(a.only, p) and not re.search(a.skip, p)]
    part, parts = map(int, a.part.split("/"))
    jobs = [j for j in jobs if j[3]][part::parts]
    copies, count = queue.Queue(), collections.Counter()
    with tempfile.TemporaryDirectory(prefix="linecut") as d:
        for i in range(max(1, min(a.jobs, len(jobs) or 1))):
            shutil.copytree(tree, "%s/%d" % (d, i), symlinks=True)
            copies.put("%s/%d" % (d, i))
        for cmd in filter(None, (a.build, a.test)):
            code, out = shell(cmd, d + "/0", None)
            if code:
                raise SystemExit("the untouched tree already fails, nothing measured: %s\n%s" % (cmd, out.decode("utf-8", "replace")[-2000:]))

        def one(job):
            path, n, _, (new, _) = job
            copy = copies.get()
            name = os.path.join(copy, path)
            with open(name, "rb") as f:
                before = f.read()
            try:
                lines = before.split(b"\n")
                lines[n - 1] = new.encode()
                with open(name, "wb") as f:
                    f.write(b"\n".join(lines))
                if a.build and shell(a.build, copy, a.timeout)[0] != 0:
                    return job, "does not build"
                return job, "SURVIVED" if shell(a.test, copy, a.timeout)[0] == 0 else "caught"
            finally:
                with open(name, "wb") as f:
                    f.write(before)
                copies.put(copy)

        with concurrent.futures.ThreadPoolExecutor(copies.qsize()) as pool:
            for job, result in pool.map(one, jobs):
                count[result] += 1
                if result == "SURVIVED":
                    print("%s:%d  %s%s" % (job[0], job[1], job[2].strip(), "   [turned round]" if job[3][1] else ""), flush=True)
    print("%d lines: %s" % (len(jobs), ", ".join("%d %s" % (v, k) for k, v in sorted(count.items()))))


if __name__ == "__main__":
    main()
