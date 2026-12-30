"""Like fuzz.py, but the channel changes under an existing lock file: builds get other dependencies under
the same URL, versions appear and disappear, the manifest changes a little. The pin takes the same steps
on channels whose records do not list what the whole group excludes. Cases in which the pin refuses its own
fresh lock file are skipped, and so are unsolvable steps of a group with different lists.    fuzz_locked.py PIN BUILD SEED COUNT"""
import os, random, shutil, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from concurrent.futures import ThreadPoolExecutor
from fuzz import channel, locked, make, manifest, name, pixi, reach


def change(rng, packages, envs):
    names = sorted({p[0] for p in packages})
    out = []
    for n, v, depends, extras in packages:
        later = names[names.index(n) + 1:]
        roll = rng.random()
        if roll < .12:
            continue
        if roll < .4 and later:
            depends = [d for d in depends if rng.random() < .7]
            extra = rng.choice(later)
            if extra not in map(name, depends):
                depends = depends + [extra + rng.choice(["", " <2", " >=2"])]
        out.append((n, v, depends, extras))
        if rng.random() < .1:
            out.append((n, "9", depends, extras))
    seen, unique = set(), []
    for p in out:
        if p[:2] not in seen:
            seen.add(p[:2]); unique.append(p)
    changed = {}
    for e, (deps, excluded, group, where) in envs.items():
        more = [n for n in names if n not in map(name, deps)]
        changed[e] = (deps + ([rng.choice(more)] if more and rng.random() < .5 else []), excluded, group, where)
    return unique, changed


def case(pin, build, seed):
    rng = random.Random(seed)
    packages, envs = make(rng)
    if len(envs) > 1 and rng.random() < .5:
        first = next(iter(envs.values()))[1]
        envs = {e: (d, first, g, w) for e, (d, _, g, w) in envs.items()}
    steps = [(packages, envs)]
    for _ in range(2):
        steps.append(change(rng, *steps[-1]))
    groups = {}
    for env, spec in envs.items():
        groups.setdefault(spec[2] or env, []).append(env)
    root = tempfile.mkdtemp(prefix="fl")
    try:
        for i, (packages, envs) in enumerate(steps):
            expected, solvable = {}, True
            for g, members in groups.items():
                part = {e: envs[e] for e in members}
                common = set.intersection(*(set(s[1]) for s in part.values()))
                d = f"{root}/j{g}"
                channel(f"{d}/ch", packages, common); manifest(d, f"{d}/ch", part, False)
                if pixi(pin, d, "lock")[0]:
                    solvable = False; break
                if pixi(pin, d, "lock", "--check")[0]:
                    return ("skip", seed)
                got, _ = locked(d)
                if len(part) == 1:
                    expected.update(got)
                    continue
                expected.update({e: None for e in part} if any(set(s[1]) != common for s in part.values()) else got)
            channel(f"{root}/ch", packages); manifest(root, f"{root}/ch", envs, True)
            code, err = pixi(build, root, "lock")
            if any(e is None for e in expected.values()) and code:
                return ("skip", seed)
            if not solvable or code:
                return ("ok" if solvable == (not code) else "solvable-differs", seed, i, steps[: i + 1], expected, err[:600])
            got, _ = locked(root)
            if pixi(build, root, "lock", "--check")[0]:
                return ("check", seed, i, steps[: i + 1], expected, got)
            if any(expected[e] is not None and expected[e] != got[e] for e in expected):
                return ("packages", seed, i, steps[: i + 1], expected, got)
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
    print({k: len(v) for k, v in kinds.items()}, {k: [r[1] for r in v][:12] for k, v in kinds.items() if k not in ("ok", "skip")})
    if "--show" in sys.argv:
        for k, v in kinds.items():
            if k not in ("ok", "skip"):
                print("==", *map(str, v[0]), sep="\n   ")
