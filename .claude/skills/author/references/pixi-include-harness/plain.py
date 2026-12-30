"""Workspaces that do not use the feature at all: the pin and a build must do the same with every edit command.

    python3 plain.py PIN COUNT solver=bins/solver ...

Run it on every pass before Trial QA. It compares exit code, manifest and lock file. The same is right for any feature:
a refactoring for something new that changes an old answer is a wrong pass.
"""
import collections, os, random, shutil, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import edited, fuzz


def case(pin, build, seed):
    rng, root = random.Random(seed), os.path.realpath(tempfile.mkdtemp())
    try:
        kind, manifest, files = fuzz.make(rng, root)
        manifest = fuzz.written_out(manifest, files, root)
        for table in (manifest["workspace"], *manifest.get("feature", {}).values()):
            table.pop("include", None)
        what, args = edited.commands(rng, manifest)
        args += [] if "--dry-run" in args else ["--no-install"]
        path, lock, answers = f"{root}/{kind}", f"{root}/pixi.lock", []
        for program in (pin, build):
            with open(path, "w") as f:
                f.write(fuzz.dump(manifest, kind))
            if os.path.exists(lock):
                os.remove(lock)
            if fuzz.pixi(pin, root, root, "lock")[0]:
                return "unsolvable"
            code = fuzz.pixi(program, root, root, *args)[0]
            answers.append((code, open(path).read(), open(lock).read()))
        for name, a, b in zip(("exit code", "manifest", "lock file"), *answers):
            if a != b:
                return f"{name} differs: {what} #{seed}"
        return "same"
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    pin, count = os.path.abspath(sys.argv[1]), int(sys.argv[2])
    for name, build in (a.split("=", 1) for a in sys.argv[3:]):
        with ThreadPoolExecutor(int(os.environ.get("JOBS", 4))) as pool:
            print(name, dict(collections.Counter(pool.map(lambda s: case(pin, os.path.abspath(build), s), range(1, count + 1))).most_common()))
