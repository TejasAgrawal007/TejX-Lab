"""Edge cases next to `exclude-dependencies`, run on one or more builds.   edges.py NAME=BINARY...

Equal answers are printed once. `chan`, `run` and `steps` serve any feature that changes the solve: a channel is
nothing but repodata.json, and `steps` keeps the lock file between the manifests of one case. Change CASES."""
import json, os, shutil, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fuzz import HEX, locked

ENV = lambda d: dict(os.environ, PIXI_HOME=f"{d}/h", PIXI_CACHE_DIR=f"{d}/c", NO_COLOR="1", RUST_BACKTRACE="0")


def chan(root, records, subs=("linux-64",)):
    for sub in (*subs, "noarch"):
        os.makedirs(f"{root}/{sub}", exist_ok=True)
        out = {}
        for key, more in records.items() if sub != "noarch" else ():
            n, v = key.split()
            depends = more if isinstance(more, list) else more.get("depends", [])
            rec = dict(name=n, version=v, build="0", build_number=0, subdir=sub, sha256=HEX, depends=depends)
            if isinstance(more, dict):
                rec.update({k: x for k, x in more.items() if k != "depends"})
            out[f"{n}-{v}-0.conda"] = rec
        with open(f"{root}/{sub}/repodata.json", "w") as f:
            json.dump({"info": {"subdir": sub}, "packages": {}, "packages.conda": out}, f)


def run(binary, d, *args):
    r = subprocess.run([binary, *args], cwd=d, env=ENV(d), capture_output=True, text=True, timeout=60)
    return r.returncode, r.stdout, r.stderr


def steps(binary, items):
    """Each item is (records, manifest, platforms); the lock file stays between them."""
    d = tempfile.mkdtemp(prefix="ed")
    out = []
    for records, body, *platforms in items:
        platforms = platforms[0] if platforms else ["linux-64"]
        chan(f"{d}/ch", records, platforms)
        head, _, rest = body.partition("---\n") if "---\n" in body else ("", "", body)
        with open(f"{d}/pixi.toml", "w") as f:
            f.write(f'{head}[workspace]\nchannels = ["file://{d}/ch"]\nplatforms = {json.dumps(platforms)}\n{rest}')
        code, _, err = run(binary, d, "lock")
        if code:
            out.append("ERR " + " ".join(err.split())[:110])
            continue
        lines, env = [], None
        for line in open(f"{d}/pixi.lock").read().split("\npackages:")[0].splitlines():
            if line.startswith("  ") and line[2] != " " and line.endswith(":"):
                env = line.strip()[:-1]
            elif line.startswith("      ") and line.endswith(":") and "- " not in line:
                lines.append([f"{env}/{line.strip()[:-1]}"])
            elif "- conda:" in line:
                lines[-1].append("-".join(line.rsplit("/", 1)[1].split("-")[:2]))
        check = run(binary, d, "lock", "--check")[0]
        out.append(" | ".join(f"{l[0]}: {' '.join(l[1:])}" for l in lines) + (" [check ok]" if not check else " [CHECK FAILS]"))
    shutil.rmtree(d)
    return out


BASE = {"app 1": ["lib", "gui"], "lib 1": ["core"], "gui 1": ["core", "qt <6"], "core 1": [], "core 2": [],
        "qt 5": ["fonts", "core <2"], "qt 6": ["fonts", "core <2"], "fonts 1": []}
Q = 'exclude-dependencies = ["qt"]\n---\n'
APP = '[dependencies]\napp = "*"\n'
GROUP = lambda a, b: f'{APP}[environments]\na = {{ solve-group = "g"{a} }}\nb = {{ solve-group = "g"{b} }}\n'
X = lambda *n: f", exclude-dependencies = {json.dumps(list(n))}"
CASES = {
    "upper case in the list": [(BASE, 'exclude-dependencies = ["QT"]\n---\n' + APP)],
    "twice in the list": [(BASE, 'exclude-dependencies = ["qt", "qt"]\n---\n' + APP)],
    "a list with a version": [(BASE, 'exclude-dependencies = ["qt <6"]\n---\n' + APP)],
    "an empty list": [(BASE, 'exclude-dependencies = []\n---\n' + APP)],
    "a name nobody needs": [(BASE, 'exclude-dependencies = ["nope"]\n---\n' + APP)],
    "conditional dependency on it": [({**BASE, "gui 1": ["core", 'qt[when="core"]']}, Q + APP)],
    "package that needs X when qt is there": [({**BASE, "gui 1": ["core", 'fonts[when="qt"]', "qt"]}, Q + APP)],
    "the same in a group, one excludes": [({**BASE, "gui 1": ["core", 'theme[when="qt"]', "qt"], "theme 1": []}, GROUP(X("qt"), ""))],
    "pin's own when in a group": [({**BASE, "gui 1": ["core", 'theme[when="fonts"]'], "theme 1": []},
        '[dependencies]\ngui = "*"\n[feature.f.dependencies]\nfonts = "*"\n[environments]\na = { solve-group = "g" }\nb = { solve-group = "g", features = ["f"] }\n')],
    "constrains on it, asked for directly": [({**BASE, "gui 1": {"depends": ["core", "qt"], "constrains": ["qt <6"]}}, Q + APP + 'qt = "*"\n')],
    "virtual package": [({**BASE, "gui 1": ["core", "__cuda >=12"]}, 'exclude-dependencies = ["__cuda"]\n---\n' + APP)],
    "channel in the requirement": [({**BASE, "gui 1": ["core", "conda-forge::qt"]}, Q + APP)],
    "one platform only in a": [(BASE, '[dependencies]\napp = "*"\n[feature.l]\nplatforms = ["linux-64"]\n[environments]\na = { solve-group = "g"' + X("qt")
        + ' }\nb = { solve-group = "g", features = ["l"] }\n', ["linux-64", "osx-arm64"])],
    "excluded and asked for in one env of a group": [(BASE, f'{APP}[feature.q.dependencies]\nqt = "*"\n[environments]\na = {{ solve-group = "g", features = ["q"]{X("qt")} }}\nb = {{ solve-group = "g"{X("qt")} }}\n')],
    "needed extra of qt": [({**BASE, "gui 1": ["core", "qt[extras=[web]]"], "qt 6": {"depends": ["fonts"], "extra_depends": {"web": ["theme"]}}, "theme 1": []}, Q + APP + 'qt = "*"\n')],
    "the same in a group, one excludes ": [({**BASE, "gui 1": ["core", "qt[extras=[web]]"], "qt 6": {"depends": ["fonts"], "extra_depends": {"web": ["theme"]}}, "theme 1": []},
        f'{APP}qt = "*"\n[environments]\na = {{ solve-group = "g"{X("qt")} }}\nb = {{ solve-group = "g" }}\n')],
    "locked, then excluded (core stays?)": [(BASE, APP), (BASE, Q + APP), (BASE, APP)],
    "locked group, then both exclude": [(BASE, GROUP("", "")), (BASE, GROUP(X("qt"), "")), (BASE, GROUP(X("qt"), X("qt"))), (BASE, GROUP("", ""))],
    "record changed in the channel": [(BASE, Q + APP), ({**BASE, "gui 1": ["qt <7"]}, Q + APP + 'fonts = "*"\n')],
    "lowest strategy": [(BASE, Q.replace("---\n", "---\n") + 'solve-strategy = "lowest"\n' + APP)],
    "cycle through it": [({**BASE, "qt 5": ["gui", "fonts"]}, Q + APP)],
    "excluded package is only asked for": [(BASE, Q + '[dependencies]\nqt = "*"\n')],
    "all direct ones excluded": [(BASE, 'exclude-dependencies = ["app"]\n---\n' + APP)],
}
if __name__ == "__main__":
    builds = dict(a.split("=", 1) for a in sys.argv[1:])
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(4) as pool:
        jobs = {(c, b): pool.submit(steps, path, items) for c, items in CASES.items() for b, path in builds.items()}
    for c in CASES:
        print(f"## {c}")
        answers = {}
        for b in builds:
            answers.setdefault("\n      ".join(jobs[c, b].result()), []).append(b)
        for a, who in answers.items():
            print(f"   {','.join(who)}: {a}")
