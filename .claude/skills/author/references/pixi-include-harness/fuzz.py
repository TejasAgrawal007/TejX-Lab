"""Random workspaces with included conda environment files, and random edits: a build against the untouched pin.

It fits every feature in which something outside the manifest counts as if it were written there: `make` builds the
workspace, and `written_out` says what the pin gets in its place. WIDE=1 adds what the prompt of #3556 ruled out in the
end (`channel::package`, one channel in several spellings). KEEP=folder keeps the projects that differ.

The pin gets the same manifest with the content of the files written out by hand (`written_out`). After every step
  - `lock` must give the lock file that the pin gives (first step), and the pin's `lock --check` on the
    written-out manifest must accept the lock file of the build (every step);
  - the build's own `lock --check` must pass;
  - the files stay as they were, and only packages that the manifest itself lists change in it;
  - a command must succeed or fail as the model says.

    fuzz.py PIN BUILD SEED COUNT [--show]
"""
import json, os, random, shutil, subprocess, sys, tempfile, tomllib
from concurrent.futures import ThreadPoolExecutor

HEX = "0" * 64
NARROW = not os.environ.get("WIDE")
NAMES = [f"p{i}" for i in range(6)]


def channel(root, packages):
    for sub, items in (("linux-64", packages), ("noarch", [])):
        os.makedirs(f"{root}/{sub}", exist_ok=True)
        records = {f"{n}-{v}-0.conda": dict(name=n, version=v, build="0", build_number=0, subdir=sub, sha256=HEX,
                                            depends=d) for n, v, d in items}
        with open(f"{root}/{sub}/repodata.json", "w") as f:
            json.dump({"info": {"subdir": sub}, "packages": {}, "packages.conda": records}, f)


def pixi(binary, cwd, home, *args):
    env = dict(os.environ, PIXI_HOME=f"{home}/h", PIXI_CACHE_DIR=f"{home}/c", NO_COLOR="1", RUST_BACKTRACE="0")
    r = subprocess.run([binary, *args], cwd=cwd, env=env, capture_output=True, text=True, timeout=60)
    return r.returncode, r.stdout + r.stderr


def value(v):
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {value(x)}" for k, x in v.items()) + " }"
    if isinstance(v, bool):
        return str(v).lower()
    return json.dumps(v)


def dump(manifest, kind):
    """The manifest as text. Tables that hold tables become headers."""
    prefix = "tool.pixi." if kind == "pyproject.toml" else ""
    out = []
    if prefix:
        out.append('[project]\nname = "x"\nversion = "1"' + (f'\nrequires-python = "{manifest["python"]}"' if manifest.get("python") else ""))
    out.append(f"[{prefix}workspace]\n" + "\n".join(f"{k} = {value(v)}" for k, v in manifest["workspace"].items()))
    def deps(head, table):
        if table.get("dependencies") is not None:
            out.append(f"[{head}dependencies]\n" + "\n".join(f"{k} = {value(v)}" for k, v in table["dependencies"].items()))
        for sel, t in table.get("target", {}).items():
            out.append(f"[{head}target.{sel}.dependencies]\n" + "\n".join(f"{k} = {value(v)}" for k, v in t["dependencies"].items()))
    deps(prefix, manifest)
    for name, feature in manifest.get("feature", {}).items():
        out.append(f"[{prefix}feature.{name}]\n" + "\n".join(f"{k} = {value(v)}" for k, v in feature.items() if k not in ("dependencies", "target")))
        deps(f"{prefix}feature.{name}.", feature)
    out.append(f"[{prefix}environments]\n" + "\n".join(f"{k} = {value(v)}" for k, v in manifest["environments"].items()))
    return "\n\n".join(out) + "\n"


def load(path, kind):
    with open(path, "rb") as f:
        data = tomllib.load(f)
    python = data.get("project", {}).get("requires-python")
    data = data["tool"]["pixi"] if kind == "pyproject.toml" else data
    if python:
        data["python"] = python
    return data


def spec(text):
    """A line of an environment file as `pixi import` writes it."""
    where, _, rest = text.rpartition("::")
    parts = rest.split(" ", 1) if " " in rest else rest.split("=", 1) if "=" in rest else [rest, "*"]
    version = parts[1]
    if "=" in rest and " " not in rest:
        version += ".*"
    pinned = {"channel": where} if version == "*" else {"version": version, "channel": where}
    return parts[0], (pinned if where else version), where


def written_out(manifest, files, root):
    new = json.loads(json.dumps({k: v for k, v in manifest.items()}))
    url = lambda c: ("file://" + os.path.normpath(f"{root}/{c}") if c.startswith(".") else c).rstrip("/")
    known = [c for t in (new["workspace"], *new.get("feature", {}).values()) for c in t.get("channels", [])]
    def fill(table, holder):
        path = holder.pop("include", {}).get("conda-env")
        if path is None:
            return
        content = files[path]
        table["dependencies"] = {**{n: s for n, s, _ in map(spec, content["dependencies"])}, **table.get("dependencies", {})}
        more = content.get("channels", []) + [w for _, _, w in map(spec, content["dependencies"]) if w]
        listed = holder.get("channels")
        for c in more:
            if url(c) not in map(url, listed or []):
                # `pixi import` writes no slash at the end. A channel that is known already keeps its spelling, which makes
                # it one channel in an environment.
                same = [k for k in known if url(k) == url(c)] or [c.rstrip("/")]
                known.append(same[0])
                listed = (listed or []) + [same[0]]
        if listed is not None:
            holder["channels"] = listed
    fill(new, new["workspace"])
    for f in new.get("feature", {}).values():
        fill(f, f)
    return new


def make(rng, root):
    versions = {}
    first, second = [], []
    for i, n in enumerate(NAMES):
        for v in range(1, rng.randint(1, 3) + 1):
            depends = [m + rng.choice(["", "", "", "", " <2"]) for m in rng.sample(NAMES[i + 1:], rng.randint(0, min(2, len(NAMES) - i - 1)))]
            first.append((n, str(v), depends))
            versions[n] = v
        if rng.random() < .5:
            second.append((n, "9", []))
    first += [("python", v, []) for v in ("3.10", "3.12")]
    second.append(("q", "1", [rng.choice(NAMES)]))
    channel(f"{root}/one", first)
    channel(f"{root}/two", second)
    one, two = f"file://{root}/one", f"file://{root}/two"
    kind = rng.choice(["pixi.toml", "pixi.toml", "pyproject.toml"])

    def dep(names, k):
        return {n: rng.choice(["*", "*", "*", f"=={rng.randint(1, versions[n])}", f">={rng.randint(1, versions[n])}"]) for n in rng.sample(names, k)}

    def env_file():
        lines = []
        for n, v in dep(NAMES, rng.randint(1, 3)).items():
            text = n if v == "*" else f"{n}={v[2:]}" if v.startswith("==") and rng.random() < .3 else f"{n} {v}"
            lines.append((rng.choice([one, one, two]) + "::" if rng.random() < .2 and not NARROW else "") + text)
        if kind == "pyproject.toml" and rng.random() < .6 or rng.random() < .1:
            lines.append(rng.choice(["python=3.10", "python"]))
        content = {"name": "team"} if rng.random() < .5 else {}
        channels = rng.choice([None, None, [one], [two], [two, one], ["./two"], [one + "/"], [two, two]] if not NARROW else [None, None, [one], [two], [two, one], [two, two]])
        return {**content, **({"channels": channels} if channels else {}), "dependencies": lines}

    files, manifest = {}, {"workspace": {"channels": rng.choice([[one], [one], [one, two], ["./one"], [two, one]] if not NARROW else [[one], [one], [one, two], [two, one]]), "platforms": ["linux-64"]}}
    if kind == "pyproject.toml" and rng.random() < .5:
        manifest["python"] = ">=3.9"
    def include(holder, path):
        files[path] = env_file()
        holder["include"] = {"conda-env": path}
    if rng.random() < .6:
        include(manifest["workspace"], rng.choice(["environment.yml", "env/team.yaml"]))
    if rng.random() < .8:
        manifest["dependencies"] = dep(NAMES, rng.randint(0, 2))
    if rng.random() < .2:
        manifest["target"] = {rng.choice(["linux-64", "linux", "unix"]): {"dependencies": dep(NAMES, 1)}}
    manifest["feature"], manifest["environments"] = {}, {}
    for i in range(rng.randint(0, 2)):
        feature = manifest["feature"][f"f{i}"] = {}
        c = rng.choice([None, None, [], [two], [one]])
        if c is not None:
            feature["channels"] = c
        if rng.random() < .7:
            include(feature, f"f{i}/environment.yml")
        if rng.random() < .6:
            feature["dependencies"] = dep(NAMES, rng.randint(1, 2))
        if rng.random() < .15:
            feature["target"] = {"linux-64": {"dependencies": dep(NAMES, 1)}}
        env = {"features": [f"f{i}"]}
        if rng.random() < .4:
            env["no-default-feature"] = True
        if rng.random() < .3:
            env["solve-group"] = "g"
        manifest["environments"][f"e{i}"] = env
    return kind, manifest, files


def write_files(root, files):
    for path, content in files.items():
        os.makedirs(os.path.dirname(f"{root}/{path}") or root, exist_ok=True)
        out = [f"name: {content['name']}"] if "name" in content else []
        if "channels" in content:
            out += ["channels:"] + [f"  - {c}" for c in content["channels"]]
        out += ["dependencies:"] + [f"  - {d}" for d in content["dependencies"]]
        with open(f"{root}/{path}", "w") as f:
            f.write("\n".join(out) + "\n")


def case(pin, build, seed):
    rng = random.Random(seed)
    root = os.path.realpath(tempfile.mkdtemp())
    log = []
    def fail(what, more=""):
        if os.environ.get("KEEP"):
            shutil.copytree(root, f"{os.environ['KEEP']}/{os.path.basename(build)}-{seed}", dirs_exist_ok=True)
        return seed, f"{what} [{'; '.join(log)}]", more[-600:]
    try:
        kind, manifest, files = make(rng, root)
        # The pin works in the same folder, so that no path in a lock file differs. Its files are swapped in and out.
        work, path, lockfile = root, f"{root}/{kind}", f"{root}/pixi.lock"
        with open(path, "w") as f:
            f.write(dump(manifest, kind))
        write_files(work, files)

        def judge(own, *args, keep_lock=False):
            saved = {p: open(p).read() for p in (path, lockfile) if os.path.exists(p)}
            with open(path, "w") as f:
                f.write(dump(written_out(own, files, root), kind))
            if not keep_lock and os.path.exists(lockfile):
                os.remove(lockfile)
            result = pixi(pin, root, root, *args)
            made = open(lockfile).read() if os.path.exists(lockfile) else None
            if made is not None:
                os.remove(lockfile)
            for p, t in saved.items():
                with open(p, "w") as f:
                    f.write(t)
            return *result, made
        want = judge(manifest, "lock")
        got = pixi(build, work, root, "lock") if rng.random() < .7 else pixi(build, "/", root, "lock", "--manifest-path", path)
        if (want[0] == 0) != (got[0] == 0):
            return fail(f"lock: pin {want[0]}, build {got[0]}", want[1] + "\n---\n" + got[1])
        if want[0]:
            return seed, None, "unsolvable"
        if want[2] != open(lockfile).read():
            with open(f"{root}/pin.lock", "w") as f:
                f.write(want[2])
            return fail("the lock files differ")
        for _ in range(rng.randint(1, 4)):
            before = load(path, kind)
            text = open(path).read()
            where = rng.choice([None, *manifest["feature"]])
            table = before if where is None else before["feature"][where]
            own = dict(table.get("dependencies", {}))
            at = ["-f", where] if where else []
            command = rng.choice(["add", "remove", "remove", "remove", "upgrade", "edit", "lock"])
            if command == "add":
                n = rng.choice(NAMES)
                args = ["add", *at, f"{n}==1", "--no-install"]
                expect = None
            elif command == "remove":
                n = rng.choice(list(own) or NAMES) if rng.random() < .6 else rng.choice(NAMES)
                args = ["remove", *at, n, "--no-install"]
                expect = n in own
            elif command == "upgrade":
                args = ["upgrade", *at, "--no-install"]
                expect = None
                if rng.random() < .5:
                    n = rng.choice(NAMES)
                    args.insert(1, n)
                    tables = [before, *before.get("feature", {}).values()] if where is None else [table]
                    lists = any(n in t.get("dependencies", {}) or any(n in x["dependencies"] for x in t.get("target", {}).values()) for t in tables)
                    expect = None if lists else False
            elif command == "edit" and files:
                p = rng.choice(list(files))
                lines = files[p]["dependencies"]
                n = rng.choice([x for x in NAMES if not any(spec(l)[0] == x for l in lines)])
                files[p]["dependencies"] = rng.choice([lines[1:] or [n], lines + [n]])
                write_files(work, files)
                args, expect = ["lock"], None
            else:
                args, expect = ["lock"], None
            if command == "remove" and where and set(table) == {"dependencies"} and set(own) == {n}:
                continue  # wrong at the pin: the feature is gone from the file and an environment still names it
            log.append(" ".join(args))
            snapshot = {p: open(f"{work}/{p}").read() for p in files}
            rc, output = pixi(build, work, root, *args)
            if "panicked" in output:
                return fail("panic", output)
            after = load(path, kind)
            if any(open(f"{work}/{p}").read() != t for p, t in snapshot.items()):
                return fail("an included file changed")
            if rc and expect is not False:
                # The pin has to refuse the state that was asked for.
                wanted = json.loads(json.dumps(before))
                t = wanted if where is None else wanted["feature"][where]
                if command == "add":
                    t.setdefault("dependencies", {})[n] = "==1"
                elif command == "remove":
                    t.get("dependencies", {}).pop(n, None)
                if command == "upgrade" or judge(wanted, "lock")[0] == 0:
                    return fail(f"{args[0]} fails", output)
                return seed, None, "unsolvable after an edit"
            if expect is False:
                if rc == 0:
                    return fail(f"{args[0]} of a package that is not listed succeeds", output)
                if open(path).read() != text:
                    return fail("a failed command changed the manifest")
                continue
            tables = lambda m: {(f, s): set(x.get("dependencies", {})) for f, t in [(None, m), *m.get("feature", {}).items()]
                                for s, x in [(None, t), *t.get("target", {}).items()]}
            a, b = tables(before), tables(after)
            for key in a.keys() | b.keys():
                x, y = a.get(key, set()), b.get(key, set())
                want_set = x
                if key == (where, None) and command == "add":
                    want_set = x | {n}
                if key == (where, None) and command == "remove":
                    want_set = x - {n}
                if y != want_set:
                    return fail(f"{key}: {sorted(x)} became {sorted(y)}")
            check = pixi(build, work, root, "lock", "--check")
            if check[0]:
                return fail("CHECK FAILS", check[1])
            check = judge(after, "lock", "--check", keep_lock=True)
            if check[0]:
                return fail("the pin refuses the lock file", check[1])
        return seed, None, "ok"
    except Exception as e:
        return fail(f"HARNESS {type(e).__name__}: {e}")
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    pin, build, first, count = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
    with ThreadPoolExecutor(4) as pool:
        results = list(pool.map(lambda s: case(pin, build, s), range(first, first + count)))
    bad = [r for r in results if r[1]]
    kinds = {}
    for r in results:
        kinds[r[1].split(" [")[0] if r[1] else r[2]] = kinds.get(r[1].split(" [")[0] if r[1] else r[2], 0) + 1
    print(f"{os.path.basename(build)}: {count} cases, {len(bad)} differ")
    for k, n in sorted(kinds.items(), key=lambda x: -x[1]):
        print(f"  {n:4} {k}")
    for seed, what, more in bad[: 200 if "--show" in sys.argv else 6]:
        print(seed, what)
        if "--show" in sys.argv:
            print(more)
