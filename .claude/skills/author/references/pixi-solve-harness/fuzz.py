"""Random channels and manifests: a build with a new setting against the untouched pin (from pixi #4569).

For another setting, change `manifest` (how it is written) and `judge` (the channel on which the pin gives the
right answer without it). The rest stays: the lock file is read back, the records are compared with the channel,
`lock --check` runs, and the same project is locked again without and with the setting on the old lock file.

The pin solves the same manifest without the setting on a second channel whose records do not list the
packages that the whole solve group excludes. For a group with different lists the result of the pin is
cut down to what each environment still reaches.

    fuzz.py PIN BUILD SEED COUNT [--show]        100 cases take about half a minute on 4 cores with debug builds

Run it on a build that is known to be wrong first. PIN as BUILD must differ on every solvable case.
"""
import json, os, random, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

HEX = "0" * 64
name = lambda spec: re.split(r"[ <>=\[]", spec, maxsplit=1)[0]


def channel(root, packages, drop=()):
    for sub, items in (("linux-64", packages), ("noarch", [])):
        os.makedirs(f"{root}/{sub}", exist_ok=True)
        records = {}
        for n, v, depends, extras in items:
            keep = lambda specs: [s for s in specs if name(s) not in drop]
            records[f"{n}-{v}-0.conda"] = dict(
                name=n, version=v, build="0", build_number=0, subdir=sub, sha256=HEX,
                depends=keep(depends), extra_depends={k: keep(s) for k, s in extras.items()})
        with open(f"{root}/{sub}/repodata.json", "w") as f:
            json.dump({"info": {"subdir": sub}, "packages": {}, "packages.conda": records}, f)


def manifest(root, ch, envs, lists):
    """envs: name -> (deps, list, group); the list is written on the environment or in a feature."""
    out = [f'[workspace]\nchannels = ["file://{ch}"]\nplatforms = ["linux-64"]\n']
    table = ["[environments]"]
    for i, (env, (deps, excluded, group, where)) in enumerate(envs.items()):
        cut = len(excluded) // 2 if where == "two" else len(excluded)
        parts = [excluded[:cut], excluded[cut:]] if lists else [[], []]
        fmt = lambda e: f"exclude-dependencies = {json.dumps(e)}\n" if e else ""
        inline = where == "inline" and lists and excluded
        out.append(f"[feature.f{i}]\n{'' if inline else fmt(parts[0])}[feature.f{i}.dependencies]\n"
                   + "".join(f"{name(d)} = {value(d)}\n" for d in deps))
        out.append(f"[feature.g{i}]\n{fmt(parts[1])}channels = []\n")
        table.append(f"{env} = {{ features = [\"f{i}\", \"g{i}\"]" + (f', solve-group = "{group}"' if group else "")
                     + (f", exclude-dependencies = {json.dumps(excluded)}" if inline else "") + " }")
    with open(f"{root}/pixi.toml", "w") as f:
        f.write("\n".join(out + table) + "\n")


def value(dep):
    m = re.match(r"[a-z0-9]+(\[(.*)\])? ?(.*)", dep)
    version = json.dumps(m[3] or "*")
    return f'{{ version = {version}, extras = ["{m[2]}"] }}' if m[2] else version


def pixi(binary, root, *args):
    env = dict(os.environ, PIXI_HOME=f"{root}/h", PIXI_CACHE_DIR=f"{root}/c", NO_COLOR="1", RUST_BACKTRACE="0")
    r = subprocess.run([binary, *args], cwd=root, env=env, capture_output=True, text=True, timeout=60)
    return r.returncode, r.stderr


def locked(root):
    envs, env, records = {}, None, {}
    with open(f"{root}/pixi.lock") as f:
        text = f.read()
    head, _, tail = text.partition("\npackages:")
    for line in head.splitlines():
        if m := re.match(r"  ([a-z0-9]+):$", line):
            env = envs.setdefault(m[1], {})
        elif m := re.match(r"      - conda: .*/([^/]+)-([^-/]+)-0\.conda", line):
            env[m[1]] = m[2]
    for block in tail.split("\n- conda: ")[1:]:
        m = re.match(r".*/([^/]+)-([^-/]+)-0\.conda", block.splitlines()[0])
        records[m[1], m[2]] = block.split("\n", 1)[1]
    envs.pop("default", None)
    return envs, records


def reach(deps, chosen, packages, excluded):
    table = {(n, v): (d, e) for n, v, d, e in packages}
    seen, todo = set(), [(name(d), extra(d)) for d in deps] + [(name(d), None) for d in deps]
    while todo:
        item = todo.pop()
        if item in seen or item[0] not in chosen:
            continue
        seen.add(item)
        d, e = table[item[0], chosen[item[0]]]
        for s in (e.get(item[1], []) if item[1] else d):
            if name(s) not in excluded:
                todo += [(name(s), None), (name(s), extra(s))]
    return {n: chosen[n] for n, _ in seen}


def extra(spec):
    m = re.match(r"[a-z0-9]+\[(?:extras=\[)?([a-z]+)\]", spec)
    return m and m[1]


def make(rng):
    names = [f"p{i}" for i in range(rng.randint(4, 8))]
    packages = []
    for i, n in enumerate(names):
        for v in range(1, rng.randint(1, 3) + 1):
            def specs(k):
                out = []
                for m in rng.sample(names[i + 1:], min(len(names) - i - 1, rng.randint(0, k))):
                    limit = rng.choice(["", "", "", " <2", " >=2", " <3"])
                    out.append(m + (rng.choice(["", "", "[extras=[x]]"]) if not limit else "") + limit)
                return out
            packages.append((n, str(v), specs(3), {"x": specs(2)} if rng.random() < .8 else {"x": []}))
    count = rng.choice([1, 1, 2, 2, 3])
    group = rng.choice([None, "g"]) if count > 1 else None
    envs = {}
    for i in range(count):
        deps = [d + rng.choice(["", "", "[x]"]) for d in rng.sample(names[:4], rng.randint(1, 2))]
        envs[f"e{i}"] = (deps, rng.sample(names, rng.choice([0, 1, 1, 2])), group, rng.choice(["one", "two", "inline"]))
    return packages, envs


def judge(pin, root, packages, envs):
    """What the pin gives, or None when it finds no solution."""
    groups = {}
    for env, spec in envs.items():
        groups.setdefault(spec[2] or env, {})[env] = spec
    expected = {}
    for i, group in enumerate(groups.values()):
        common = set.intersection(*(set(s[1]) for s in group.values()))
        d = f"{root}/j{i}"
        shutil.rmtree(d, ignore_errors=True)
        channel(f"{d}/ch", packages, common)
        manifest(d, f"{d}/ch", group, False)
        if pixi(pin, d, "lock")[0]:
            return None
        got, _ = locked(d)
        if len(group) == 1:
            expected.update(got)
        else:
            chosen = {n: v for e in got.values() for n, v in e.items()}
            for env, s in group.items():
                expected[env] = reach(s[0], chosen, packages, s[1])
    return expected


def case(pin, build, seed):
    rng = random.Random(seed)
    packages, envs = make(rng)
    root = tempfile.mkdtemp(prefix="fz")
    try:
        expected = judge(pin, root, packages, envs)
        channel(f"{root}/ch", packages)
        manifest(root, f"{root}/ch", envs, True)
        code, err = pixi(build, root, "lock")
        if expected is None or code:
            return ("ok-unsolvable" if (expected is None) == bool(code) else "solvable-differs", seed, packages, envs, expected, err)
        got, records = locked(root)
        if got != expected:
            return ("packages", seed, packages, envs, expected, got)
        table = {(n, v): d for n, v, d, _ in packages}
        for key, text in records.items():
            for s in table[key]:
                if f"- {s}" not in text and f"- '{s}'" not in text:
                    return ("record", seed, packages, envs, key, text)
        if pixi(build, root, "lock", "--check")[0]:
            return ("check", seed, packages, envs, expected, pixi(build, root, "lock", "--check")[1])
        # the same project without the lists, then with them again: the old lock file is part of the solve
        names = lambda r: {e: sorted(p) for e, p in r.items()}
        manifest(root, f"{root}/ch", envs, False)
        if pixi(build, root, "lock")[0]:
            return ("ok", seed)
        if pixi(build, root, "lock", "--check")[0]:
            return ("check-without", seed, packages, envs, None, None)
        full, _ = locked(root)
        for e, (deps, *_) in envs.items():
            if sorted(reach(deps, full[e], packages, ())) != sorted(full[e]):
                return ("removed-list", seed, packages, envs, full, None)
        manifest(root, f"{root}/ch", envs, True)
        code, err = pixi(build, root, "lock")
        if code:
            return ("relock-fails", seed, packages, envs, expected, err)
        again, records = locked(root)
        for e, (deps, excluded, *_) in envs.items():
            if sorted(reach(deps, again[e], packages, excluded)) != sorted(again[e]):
                return ("existing-lock", seed, packages, envs, expected, again)
        for key, text in records.items():
            if any(f"- {s}" not in text and f"- '{s}'" not in text for s in table[key]):
                return ("existing-record", seed, packages, envs, key, text)
        if pixi(build, root, "lock", "--check")[0]:
            return ("existing-check", seed, packages, envs, again, pixi(build, root, "lock", "--check")[1])
        return ("ok", seed)
    except Exception as e:
        return ("crash", seed, repr(e))
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    pin, build, seed, count = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    with ThreadPoolExecutor(4) as pool:
        results = list(pool.map(lambda s: case(pin, build, s), range(seed, seed + count)))
    kinds = {}
    for r in results:
        kinds.setdefault(r[0], []).append(r)
    print({k: len(v) for k, v in kinds.items()})
    for k, v in kinds.items():
        if not k.startswith("ok"):
            for r in v[: 3 if "--show" in sys.argv else 1]:
                print("==", *map(str, r), sep="\n   ")
