"""An included file changes, then a random command runs. Right after it `lock --check` must pass, and the pin's own
`lock --check` must accept the lock file on the manifest with the file's content written out.

    edited.py PIN BUILD SEED COUNT
"""
import os, random, shutil, sys, tempfile, collections
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fuzz


def commands(rng, manifest):
    features = list(manifest["feature"]) + ["default"]
    f = rng.choice([[], [], ["-f", rng.choice(features)], ["-f", rng.choice(features)]])
    name = rng.choice(features) if not f else f[1]
    table = manifest if name == "default" else manifest["feature"][name]
    listed = list(table.get("dependencies", {}))
    f = f or ([] if name == "default" else ["-f", name])
    p = rng.choice([[], [], [], ["--platform", "linux-64"]])
    kind = rng.choice(["upgrade", "upgrade", "upgrade", "exclude", "named", "add", "remove", "json", "dry", "dry json"])
    if kind in ("exclude", "named", "remove") and not listed:
        kind = "upgrade"
    if rng.random() < .3 and kind == "upgrade":
        f = []
    return kind, {
        "upgrade": ["upgrade", *f], "exclude": ["upgrade", *f, *sum((["--exclude", x] for x in listed), [])],
        "named": ["upgrade", *f, *listed[:1]], "add": ["add", *f, *p, f"{rng.choice(fuzz.NAMES)}>=1"],
        "remove": ["remove", *f, *listed[:1]], "json": ["upgrade", *f, "--json"], "dry": ["upgrade", *f, "--dry-run"],
        "dry json": ["upgrade", *f, "--dry-run", "--json"],
    }[kind]


def case(pin, build, seed):
    rng = random.Random(seed)
    root = os.path.realpath(tempfile.mkdtemp())
    try:
        kind, manifest, files = fuzz.make(rng, root)
        if not files:
            return "no file"
        path, lock = f"{root}/{kind}", f"{root}/pixi.lock"
        open(path, "w").write(fuzz.dump(manifest, kind))
        fuzz.write_files(root, files)
        if fuzz.pixi(build, root, root, "lock")[0]:
            return "unsolvable"
        state = rng.getstate()
        for _ in range(6):  # another content for one of the files
            _, _, other = fuzz.make(rng, tempfile.mkdtemp(dir=root))
            if other:
                break
        else:
            return "no file"
        p = rng.choice(list(files))
        new = rng.choice(list(other.values()))
        new["dependencies"] = [d.split("::")[-1] for d in new["dependencies"]]
        if "channels" in new:
            new["channels"] = rng.choice([[f"file://{root}/two", f"file://{root}/one"], [f"file://{root}/one"]])
        files[p] = new
        fuzz.write_files(root, files)
        old_lock, old = open(lock).read(), open(path).read()
        if fuzz.pixi(build, root, root, "lock", "--dry-run")[0]:
            return "unsolvable after the change"
        what, args = commands(rng, manifest)
        code, out = fuzz.pixi(build, root, root, *args, *([] if "--dry-run" in args else ["--no-install"]))
        if "--dry-run" in args:
            same = open(lock).read() == old_lock and open(path).read() == old
            return "ok" if same and code == 0 else f"DRY RUN {'fails' if code else 'changes a file'} {what} #{seed}"
        if code:
            return f"command fails: {what}" if what in ("add", "remove") else f"COMMAND FAILS {what} #{seed} {out[-150:]}"
        if fuzz.pixi(build, root, root, "lock", "--check")[0]:
            return f"STALE after {what}{' -f' if '-f' in args else ''} #{seed}"
        own = fuzz.load(path, kind)
        own.setdefault("feature", {}); own.setdefault("environments", {})
        saved = open(path).read()
        open(path, "w").write(fuzz.dump(fuzz.written_out(own, files, root), kind))
        ok = fuzz.pixi(pin, root, root, "lock", "--check")[0] == 0
        open(path, "w").write(saved)
        return "ok" if ok else f"PIN DISAGREES after {what} #{seed}"
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    pin, build, seed, count = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
    with ThreadPoolExecutor(3) as ex:
        results = collections.Counter(ex.map(lambda s: case(pin, build, s), range(seed, seed + count)))
    print(os.path.basename(build), dict(results.most_common()))
