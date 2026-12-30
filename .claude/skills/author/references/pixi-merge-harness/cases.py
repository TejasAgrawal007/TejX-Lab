"""The deciding merges of pixi #6957: 13 small ones in both directions, one letter for each solution.

    cases.py PIN NAME=BUILD...         a minute for eight debug builds of `pixi`; ONLY=text runs the cases with that text
    SHOW=1 ONLY="build that fits" cases.py PIN NAME=BUILD      what each solution wrote

Two branches lock a project with the pin, a real `git merge` leaves conflict markers in pixi.lock, and each solution runs
`pixi lock` on that file. No expected file is written by hand: the pin locks the merged manifest anew with the versions
that the rules ask for, and every field of every record has to be the same.

    .  the same as a new lock file      V  other versions, builds or lists      R  the right packages, a wrong field in a record
    E  an error                         C  `lock --check` fails afterwards      S  right, but more than 5 seconds for 200 packages
"""
import concurrent.futures, hashlib, json, os, re, shutil, subprocess, sys, tempfile, time
import yaml

LOAD = getattr(yaml, "CSafeLoader", yaml.SafeLoader)
PLATFORMS = ("linux-64", "osx-arm64")
STOCK = {f"{n} {v} 0": [] for n in ("bolt", "core", "dash", "echo") for v in ("1", "1.9", "1.10", "2", "3")}


def run(cmd, root):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("PIXI_", "GIT_"))}
    env.update(HOME=root, PIXI_HOME=f"{root}/h", PIXI_CACHE_DIR=f"{root}/c", NO_COLOR="1", GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1",
               GIT_AUTHOR_NAME="a", GIT_AUTHOR_EMAIL="a@b", GIT_COMMITTER_NAME="a", GIT_COMMITTER_EMAIL="a@b")
    r = subprocess.run(cmd, cwd=f"{root}/p", env=env, capture_output=True, text=True, timeout=300)
    return r.returncode, r.stderr.replace(root, "")


def publish(root, records):
    """records: "name version build" -> depends. Equal versions share size and timestamp, so git mixes up those lines."""
    for sub in (*PLATFORMS, "noarch"):
        out = {}
        for key, depends in records.items() if sub != "noarch" else ():
            n, v, b = key.split(); h = hashlib.sha256(f"{key} {sub}".encode()).hexdigest(); same = sum(map(ord, v))
            out[f"{n}-{v}-{b}.conda"] = dict(name=n, version=v, build=b, build_number=0, subdir=sub, depends=depends, run_exports={},
                                             sha256=h, md5=h[:32], size=900 + same, timestamp=(1_700_000_000 + same) * 1000)
        os.makedirs(f"{root}/ch/{sub}", exist_ok=True)
        with open(f"{root}/ch/{sub}/repodata.json", "w") as f:
            json.dump({"info": {"subdir": sub}, "packages": {}, "packages.conda": out}, f)


def project(deps, both=False, workspace="", envs=(), tail=""):
    """A manifest. deps: "bolt core<2"; both: two platforms; envs: names, each with a feature that adds echo."""
    lines = [re.match(r"([a-z]+)(.*)", d).groups() for d in deps.split()]
    text = f"[workspace]\nchannels = ['file://ROOT/ch']\nplatforms = {list(PLATFORMS if both else PLATFORMS[:1])}\n{workspace}\n[dependencies]\n"
    text += "".join(f"{n} = '{v or '*'}'\n" for n, v in lines) + tail
    if envs:
        text += "[environments]\n" + "".join(f"{e} = ['{e}']\n" for e in envs)
    return text + "".join(f"[feature.{e}.dependencies]\necho = '*'\n" for e in envs)


def lock(program, root, manifest, versions=()):
    with open(f"{root}/p/pixi.toml", "w") as f:
        f.write(manifest.replace("ROOT", root))
    return run([program, "lock", *[x for v in versions for x in ("--with-constraint", v)]], root)


def content(root):
    doc = yaml.load(open(f"{root}/p/pixi.lock"), LOAD)
    lists = {(e, p): sorted(x["conda"].replace(root, "") for x in row or []) for e, env in doc["environments"].items() for p, row in env["packages"].items()}
    return lists, sorted(json.dumps(r, sort_keys=True).replace(root, "") for r in doc["packages"])


ONE = ("bolt==1", "core==1", "dash==1", "echo==1")
P3, P2 = project("bolt core dash"), project("bolt dash")
FIT = {f"app {v} for_core_{c}": [f"core =={c}"] for v in "123" for c in "12"}
APP = project("app core")
LOW = dict(workspace="solve-strategy = 'lowest'")
LINUX = dict(tail="[system-requirements]\nlinux = '6.1'\n")
MANY = {f"p{chr(97 + i // 26)}{chr(97 + i % 26)}": i for i in range(200)}
LONG = {f"{n} {v} 0": [f"pab {'<2' if v == '2' else ''}".strip()] if i == 0 else [] for n, i in MANY.items() for v in ("1", "2")}
ALL = project(" ".join(MANY))
# name: (more records, base, one branch, the other branch, the merged manifest with the versions that the rules ask for or a check)
# A renamed platform is a new one for pixi. The accepted reference and the verified Vega both lose the other branch's update there,
# so that row only asks for no error and for versions that a branch locked.
CASES = {
    "two packages": ({}, (P3, ONE), (P3, ["bolt==2"]), (P3, ["core==2"]), (P3, ["bolt==2", "core==2", "dash==1"])),
    "neighbours": ({}, (P3, ONE), (P3, ["core==2"]), (P3, ["dash==2"]), (P3, ["bolt==1", "core==2", "dash==2"])),
    "same update, one adds": ({}, (P2, ONE), (P2, ["dash==2"]), (project("bolt dash echo"), ["dash==2", "echo==1"]), (project("bolt dash echo"), ["bolt==1", "dash==2", "echo==1"])),
    "1.10 is above 1.9": ({}, (P3, ONE), (P3, ["bolt==1.9", "core==1.10"]), (P3, ["bolt==1.10", "core==1.9"]), (P3, ["bolt==1.10", "core==1.10", "dash==1"])),
    "build that fits": (FIT, (APP, ["app==1", "core==1"]), (APP, ["app==2", "core==1"]), (APP, ["app==1", "core==2"]), (APP, ["app==2", "core==2"])),
    "too high for the manifest": ({}, (P3, ONE), (P3, ["bolt==3", "core==2"]), (P3, ["bolt==2"]), (project("bolt<3 core dash"), ["bolt==2", "core==2", "dash==1"])),
    "package removed": ({}, (P3, ONE), (P2, ["bolt==2"]), (P3, ["core==2", "dash==2"]), (P2, ["bolt==2", "dash==2"])),
    "platform added": ({}, (P3, ONE), (project("bolt core dash", True), ONE), (P3, ["dash==2"]), (project("bolt core dash", True), lambda got: got == ["bolt-1", "core-1", "dash-2", "bolt-1", "core-1", "dash-1"])),
    "platform removed": ({}, (project("bolt core dash", True), ONE), (P3, ["bolt==2"]), (project("bolt core dash", True), ["core==2"]), (P3, ["bolt==2", "core==2", "dash==1"])),
    "platform renamed": ({}, (P3, ONE), (project("bolt core dash", **LINUX), ["bolt==2", "core==1", "dash==1"]), (P3, ["core==2"]), (project("bolt core dash", **LINUX), lambda got: got in (["bolt-2", f"core-{c}", "dash-1"] for c in (1, 2)))),
    "environment removed": ({}, (project("bolt core dash", envs=["docs"]), ONE), (P3, ["bolt==2"]), (project("bolt core dash", envs=["docs"]), ["core==2"]), (P3, ["bolt==2", "core==2", "dash==1"])),
    "solve-strategy lowest": ({}, (project("bolt core dash", **LOW), ()), (project("bolt>=2 core dash", **LOW), ()), (project("bolt core>=2 dash", **LOW), ()), (project("bolt>=2 core>=2 dash>=2", **LOW), ["bolt==2", "core==2", "dash==2"])),
    "200 packages, two clash": (LONG, (ALL, [f"{n}==1" for n in MANY]), (ALL, ["paa==2"]), (ALL, ["pab==2"]), (ALL, lambda got: len(got) == 200 and sum(x.endswith("-2") for x in got) == 1)),
}


def letters(pin, builds, name, flip):
    more, base, one, two, result = CASES[name]
    ours, theirs = (two, one) if flip else (one, two)
    root = tempfile.mkdtemp(prefix="merge-")
    try:
        os.mkdir(f"{root}/p"); publish(root, {**STOCK, **more}); git = lambda *a: run(["git", *a], root)
        git("init", "-q", "-b", "base")
        for branch, state in (("base", base), ("theirs", theirs), ("ours", ours)):
            git("checkout", "-q", "-B", branch, *(["base"] if branch != "base" else []))
            code, err = lock(pin, root, *state); assert not code, (name, branch, err)
            git("add", "pixi.lock"); git("commit", "-qm", branch)
        git("merge", "-q", "theirs"); text = open(f"{root}/p/pixi.lock").read(); assert "<<<<<<< " in text, f"{name}: git found no conflict"
        out = {}
        if not callable(result[1]):
            os.remove(f"{root}/p/pixi.lock"); code, err = lock(pin, root, *result); assert not code, (name, err); right = content(root)
        for label, program in builds.items():
            with open(f"{root}/p/pixi.lock", "w") as f: f.write(text)
            start = time.time(); code, err = lock(program, root, result[0]); took = time.time() - start
            if code: out[label] = ("E", err.strip()[-300:]); continue
            got = content(root); short = [x.rsplit("/", 1)[1][:-8] for k in sorted(got[0]) for x in got[0][k]]; same = result[1](short) if callable(result[1]) else got[0] == right[0]
            letter = "V" if not same else "R" if not callable(result[1]) and got[1] != right[1] else "C" if run([program, "lock", "--check"], root)[0] else "S" if took > 5 and len(more) > 99 else "."
            what = {"V": lambda: got[0], "R": lambda: [x for x in got[1] if x not in right[1]], "S": lambda: f"{took:.1f} s"}.get(letter, str)()
            out[label] = (letter, str(what)[:1500])
        return out
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    pin = os.path.abspath(sys.argv[1]); builds = {k: os.path.abspath(v) for k, v in (a.split("=", 1) for a in sys.argv[2:])}
    names = [n for n in CASES if os.environ.get("ONLY", "") in n]
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        list(pool.map(lambda b: subprocess.run([b, "--version"], capture_output=True), [pin, *builds.values()]))  # the first start reads 1 GB
        rows = {n: [pool.submit(letters, pin, builds, n, flip) for flip in (0, 1)] for n in names}
        print(" " * 28 + " ".join(f"{b:>10}" for b in builds))
        for n in names:
            both = [r.result() for r in rows[n]]
            print(f"{n:28}" + " ".join(f"{both[0][b][0] + both[1][b][0]:>10}" for b in builds), flush=True)
            if os.environ.get("SHOW"):
                for b in builds:
                    for r in both: print(f"    {b}: {r[b][0]} {r[b][1]}")
