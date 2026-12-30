"""Random sequences of one to four pixi commands on random files, given the real name and given an alias. From pixi #6756.

usage: [JOBS=4] [IMPORTS=1] sequences.py COUNT SEED OUT.json BIN=PATH [BIN=PATH ...]     40 cases on 3 programs: 25 s
Judges: alias against real name on one program; the file must load after every step; the programs against each other.
IMPORTS=1 puts a `pixi import` into every sequence. `run w` calls the system's `w` when the task is missing: ignore it."""
import json, os, random, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import commands as c

REAL, ALIAS = "openfold-cpu", "openfold-metal"
WS = f'channels = ["file://{c.CH}"]\nplatforms = ["linux-64"]\n'
def body(p, rnd):
    """p is the table prefix: '' or 'tool.pixi.'"""
    t = lambda n: f"[{p}{n}]\n"
    alias = rnd.choice([f'"{ALIAS}"', f'["{ALIAS}"]', f'["mac", "{ALIAS}"]', f'[\n    "{ALIAS}", # Macs\n    "m4",\n]'])
    env = rnd.choice(["inline", "table", "dotted", "sub", "only", "ndf"])
    s = t("activation.env") + 'TOP = "1"\n\n' + t("feature.cpu.dependencies") + 'fold = "<2"\n\n' + t("feature.cpu.tasks") + \
        'predict = "echo $PIXI_ENVIRONMENT_NAME"\nname = "echo {{ pixi.environment.name }}"\nargs = { cmd = "echo {{ x }}", args = [{ arg = "x", default = "d" }] }\n\n'
    s += t("feature.gpu.dependencies") + 'zlib = "*"\n\n'
    tasks = ['a = { cmd = "echo a", depends-on = [{ task = "predict", environment = "NAME" }] }', 'b = { cmd = "echo b", depends-on = [{ task = "predict", environment = "openfold-cpu" }] }',
             'c = { depends-on = ["a", "b"] }', 'w = { cmd = "echo w $PIXI_ENVIRONMENT_NAME", default-environment = "NAME" }', 'g = { depends-on = [{ task = "args", args = ["1"], environment = "NAME" }] }']
    s += t("tasks") + "\n".join(x for x in tasks if rnd.random() < .7 or x[0] in "ab") + "\n\n"
    group = rnd.choice(["", ', solve-group = "all"'])
    if env == "inline": s += t("environments") + f'openfold-cpu = {{ features = ["cpu"], alias = {alias}{group} }} # keep\ndocs = {{ features = ["gpu"]{group} }}\n'
    if env == "table": s += t("environments.docs") + 'features = ["gpu"]\n\n' + t("environments.openfold-cpu") + f'features = ["cpu", "gpu"]\nalias = {alias} # keep\ndependencies = {{ bzip2 = "<2" }}\n\n' + t("environments.openfold-cpu.tasks") + 'own = "echo own"\n'
    if env == "dotted": s += t("environments") + f'openfold-cpu.features = ["cpu"]\nopenfold-cpu.alias = {alias}\ndocs = ["cpu"]\n'
    if env == "sub": s += t("environments.openfold-cpu.dependencies") + 'bzip2 = "<2"\n\n' + t("environments.openfold-cpu") + f'alias = {alias}\nfeatures = ["cpu"]\n\n' + t("environments.openfold-cpu.target.linux-64.tasks") + 'own = "echo own"\n'
    if env == "only": s = s.replace('"predict"', '"top"').replace("a = {", 'top = "echo top $PIXI_ENVIRONMENT_NAME"\na = {', 1).replace('task = "args", args = ["1"]', 'task = "top"') + t("environments") + f'openfold-cpu = {{ alias = {alias} }}\ndocs = ["cpu"]\n'
    if env == "ndf": s += t("environments") + f'openfold-cpu = {{ features = ["cpu"], no-default-feature = true, alias = {alias} }}\ndocs = []\n'
    return env, s
def manifest(rnd):
    if rnd.random() < .3:
        env, b = body("tool.pixi.", rnd)
        return "pyproject.toml", env, '[project]\nname = "folding"\nversion = "1"\n\n[tool.pixi.workspace]\n' + WS + "\n" + b
    env, b = body("", rnd)
    return "pixi.toml", env, '[workspace]\nname = "folding"\n' + WS + "\n" + b
STEPS = """add -e NAME --no-install zlib|add -e NAME --no-install bzip2 zlib|add -e NAME --no-install --platform linux-64 zlib|remove -e NAME --no-install bzip2|remove -e NAME --no-install zlib
upgrade -e NAME --no-install|update -e NAME --no-install|update -e NAME -e docs --no-install --json|task add -e NAME new pwd|task add new pwd --default-environment NAME|task alias -e NAME all own|task remove -e NAME own|task add -e NAME -p linux-64 only pwd
workspace channel add -e NAME --frozen bioconda|workspace channel prepend -e NAME --frozen bioconda|workspace channel remove -e NAME --frozen bioconda|workspace platform add -e NAME --no-install osx-arm64|workspace platform remove -e NAME --no-install osx-arm64
workspace activation env set -e NAME A=1|workspace activation env remove -e NAME A|workspace activation script add -e NAME own.sh|workspace activation script remove -e NAME own.sh|workspace activation env set -e NAME -t linux-64 A=1
workspace environment remove openfold-cpu|workspace environment add openfold-cpu --feature gpu --force|workspace environment add openfold-cpu --force|workspace environment add openfold-cpu --feature cpu --solve-group s --force|workspace environment add extra --feature cpu|workspace environment remove docs|workspace environment list
run c|run a|run w|run g|run -e NAME predict|run -e NAME name|run -e NAME args 5|run -e NAME own|run -e docs c|lock|lock --check|list -e NAME --no-install --json|tree -e NAME --no-install|task list -e NAME --json|task list --json|workspace activation list -e NAME
workspace export conda-environment -e NAME|workspace export conda-explicit-spec -e NAME out --no-install|install -e NAME|clean -e NAME|shell-hook -e NAME --no-install|import --format conda-env -e NAME env.yml|import --format conda-env named.yml|import named.yml|import --format conda-env -e NAME -f tools env.yml|import --format pypi-txt -e NAME req.txt|import --format conda-env -p linux-64 named.yml""".replace("\n", "|").split("|")
def case(seed):
    rnd = random.Random(seed)
    name, env, text = manifest(rnd)
    steps = [rnd.choice(STEPS) for _ in range(rnd.randint(1, 4))]
    if os.environ.get("IMPORTS"): steps[rnd.randrange(len(steps))] = rnd.choice([s for s in STEPS if s.startswith("import")])
    return dict(id=seed, name=name, env=env, text=text, steps=steps)
def play(binary, k, who):
    d, h = tempfile.mkdtemp(dir=c.ROOT), tempfile.mkdtemp(dir=c.ROOT)
    open(f"{d}/{k['name']}", "w").write(re.sub(r"\bNAME\b", who, k["text"])); open(f"{d}/own.sh", "w").write("export S=1\n")
    for f, n in (("env.yml", "elsewhere"), ("named.yml", who)): open(f"{d}/{f}", "w").write(f"name: {n}\nchannels:\n  - file://{c.CH}\ndependencies:\n  - zlib <2\n")
    open(f"{d}/req.txt", "w").write("requests\n")
    e = dict(c.BASE_ENV, HOME=h, PIXI_HOME=h, PIXI_CACHE_DIR=h + "/cache", NO_COLOR="1", COLUMNS="400", PIXI_NO_WRAP="1")
    sh = lambda a: subprocess.run(["unshare", "-n", binary, *a], cwd=d, env=e, capture_output=True, text=True, timeout=120, stdin=subprocess.DEVNULL)
    out = []
    for s in k["steps"]:
        r = sh(s.replace("NAME", who).split())
        so = c.norm(r.stdout, d)
        if s.startswith("shell-hook"): so = "\n".join(l for l in so.splitlines() if "PIXI_ENVIRONMENT" in l or "PROMPT" in l)
        if s.startswith("task list") and "--json" in s: so = so.replace(f"\"{ALIAS}\"", "\"REF\"").replace(f"\"{REAL}\"", "\"REF\"")
        err = "" if r.returncode == 0 else c.norm(r.stderr, d)
        out.append(dict(step=s, rc=r.returncode, out=so, err=err[:400], loads=sh(["workspace", "environment", "list"]).returncode == 0))
    rd = lambda f: c.norm(open(f"{d}/{f}").read(), d) if os.path.exists(f"{d}/{f}") else ""
    lock = rd("pixi.lock")
    res = dict(steps=out, manifest=rd(k["name"]).replace(f'environment = "{ALIAS}"', 'environment = "REF"').replace(f'environment = "{REAL}"', 'environment = "REF"'), lock=lock,
               envs=re.findall(r"(?m)^  (\S+):$", lock.split("packages:\n-")[0]), dirs=sorted(os.listdir(d + "/.pixi/envs")) if os.path.isdir(d + "/.pixi/envs") else [])
    shutil.rmtree(d); shutil.rmtree(h); return res
def main():
    n, seed, out = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]; bins = {a.split("=", 1)[0]: os.path.realpath(a.split("=", 1)[1]) for a in sys.argv[4:]}
    cases = [case(seed * 100000 + i) for i in range(n)]
    jobs = [(b, k, w) for k in cases for b in bins for w in (REAL, ALIAS)]
    with ThreadPoolExecutor(int(os.environ.get("JOBS", "4"))) as ex: got = list(ex.map(lambda j: play(bins[j[0]], j[1], j[2]), jobs))
    res = {}
    for (b, k, w), r in zip(jobs, got): res.setdefault(str(k["id"]), {}).setdefault(b, {})[w] = r
    json.dump(dict(cases=cases, res=res), open(out, "w"))
    shape = lambda r: dict(rc=[s["rc"] == 0 for s in r["steps"]], out=[s["out"] for s in r["steps"]], manifest=r["manifest"], lock=r["lock"], dirs=r["dirs"])
    for b in bins:
        a, l, e = [], [], []
        for k in cases:
            r = res[str(k["id"])][b]
            if shape(r[REAL]) != shape(r[ALIAS]): a.append(k["id"])
            if not all(s["loads"] for s in r[ALIAS]["steps"]): l.append(k["id"])
            if ALIAS in r[ALIAS]["envs"] + r[ALIAS]["dirs"]: e.append(k["id"])
        print(f"{b}: {len(cases)} cases | alias differs from real {len(a)} {a[:12]} | no longer loads {len(l)} {l[:12]} | alias in lock or folder {len(e)} {e[:12]}")
    first = next(iter(bins))
    for b in list(bins)[1:]:
        d = {}
        for k in cases:
            x, y = shape(res[str(k["id"])][first][ALIAS]), shape(res[str(k["id"])][b][ALIAS])
            for i, s in enumerate(k["steps"]):
                if x["rc"][i] != y["rc"][i] or x["out"][i] != y["out"][i]: d.setdefault((s, "rc" if x["rc"][i] != y["rc"][i] else "out"), []).append(k["id"]); break
            else:
                f = [f for f in ("manifest", "lock", "dirs") if x[f] != y[f]]
                if f: d.setdefault((" + ".join(k["steps"])[-90:], f[0]), []).append(k["id"])
        print(f"--- {first} against {b}: {sum(map(len, d.values()))}")
        for kk, v in sorted(d.items(), key=lambda z: -len(z[1]))[:25]: print("  ", len(v), kk, v[:4])
    shutil.rmtree(c.ROOT)
main()
