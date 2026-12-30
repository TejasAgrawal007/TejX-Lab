"""What the reading commands print for a workspace with included files: a build against the pin on the written-out manifest.

    commands.py PIN BUILD SEED COUNT [--show]
"""
import json, os, random, re, shutil, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import fuzz

READ = [["info", "--json"], ["list", "--json"], ["list", "--json", "-x"], ["tree"], ["workspace", "channel", "list"],
        ["workspace", "channel", "list", "--urls"], ["workspace", "feature", "list"], ["workspace", "environment", "list"]]
PER_ENV = [["list", "--json", "-x", "-e"], ["tree", "-e"], ["workspace", "export", "conda-environment", "-e"], ["run", "-e"]]


def clean(text, args):
    if args[:2] == ["info", "--json"]:
        try:
            envs = json.loads(text[: text.rindex("}") + 1])["environments_info"]
            return json.dumps([{k: sorted(v) if isinstance(v, list) and k != "channels" else v for k, v in e.items() if k != "prefix"} for e in envs])
        except (ValueError, KeyError):
            pass
    if args[0] == "run":  # which package it tries first is random
        return re.sub(r"p\d-\d-0|q-1-0|python-3\.\d+-0", "PACKAGE", text)
    if args[1:3] == ["channel", "list"]:  # the order of the environments is random
        return "Environment: ".join(sorted(text.split("Environment: ")))
    if args[:2] == ["workspace", "export"]:
        return "\n".join(sorted(text.splitlines()))
    text = re.sub(r'"requested_spec": "(.*?)"', lambda m: '"requested_spec": ' + ", ".join(sorted(m[1].split(", "))), text)
    text = re.sub(r"\n +dependencies: (.*)", lambda m: "\n dependencies: " + ", ".join(sorted(m[1].split(", "))), text)
    return re.sub(r"(?s)WARN.*?(?=\n\S|$)", "", text) if "WARN" in text else text


def case(pin, build, seed):
    rng = random.Random(seed)
    root = os.path.realpath(tempfile.mkdtemp())
    try:
        kind, manifest, files = fuzz.make(rng, root)
        fuzz.write_files(root, files)
        text, written = fuzz.dump(manifest, kind), fuzz.dump(fuzz.written_out(manifest, files, root), kind)
        path = f"{root}/{kind}"
        put = lambda t: open(path, "w").write(t)
        put(written)
        if fuzz.pixi(pin, root, root, "lock")[0]:
            return seed, []
        envs = ["default", *manifest["environments"]]
        commands = READ + [c + [e] + (["true"] if c[0] == "run" else []) for c in PER_ENV for e in envs]
        answers = {}
        for name, binary, t in (("pin", pin, written), ("build", build, text)):
            put(t)
            shutil.rmtree(f"{root}/.pixi", ignore_errors=True)
            for c in commands:
                rc, out = fuzz.pixi(binary, root, root, *c)
                answers[name, tuple(c)] = rc, clean(out, c)
        return seed, [(c, answers["pin", tuple(c)], answers["build", tuple(c)]) for c in commands if answers["pin", tuple(c)] != answers["build", tuple(c)]]
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    pin, build, first, count = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
    with ThreadPoolExecutor(4) as pool:
        results = list(pool.map(lambda s: case(pin, build, s), range(first, first + count)))
    kinds, sample = {}, {}
    for seed, differences in results:
        for c, a, b in differences:
            key = " ".join(c[:3] if c[0] == "workspace" else c[:2])
            kinds[key] = kinds.get(key, 0) + 1
            sample.setdefault(key, (seed, a, b))
    print(f"{os.path.basename(build)}: {count} cases, {sum(1 for r in results if r[1])} differ", kinds)
    if "--show" in sys.argv:
        for key, (seed, a, b) in sample.items():
            print(f"--- {key} (seed {seed})\n  pin   {a[0]} {a[1][-700:]}\n  build {b[0]} {b[1][-700:]}")
