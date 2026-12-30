"""Every pixi command that takes an environment, on compiled programs, without a network. From pixi #6756.

usage: commands.py OUT.json BIN=PATH [BIN=PATH ...]   each BIN is a pixi program; `pin` runs on files without the key.
Three judges: the alias must do what the real name does (same program), the real name must do what the pin does
on the file without `alias`, and the file must still load afterwards. Output, errors, exit code, manifest, lock file,
exports and folders are compared. For another feature, keep channel(), run() and norm(), and change SHAPES and the lists.
"""
import hashlib, io, itertools, json, os, re, shutil, subprocess, sys, tarfile, tempfile
from concurrent.futures import ThreadPoolExecutor

ROOT = tempfile.mkdtemp(prefix="alias-lab-")
CH = os.path.join(ROOT, "channel")

def channel():
    """A channel on disk with six real, empty packages, so that installs work without a network."""
    for sub in ("noarch", "linux-64"):
        os.makedirs(os.path.join(CH, sub))
    pk = {}
    for n in ("zlib", "bzip2", "fold"):
        for v in ("1.0.0", "2.0.0"):
            index = dict(arch=None, build="0", build_number=0, depends=[], name=n, noarch="generic", platform=None, subdir="noarch", timestamp=1700000000000, version=v)
            body = f"{n} {v}\n".encode()
            paths = {"paths_version": 1, "paths": [{"_path": f"share/{n}.txt", "path_type": "hardlink", "sha256": hashlib.sha256(body).hexdigest(), "size_in_bytes": len(body)}]}
            fn = f"{n}-{v}-0.tar.bz2"; path = os.path.join(CH, "noarch", fn)
            with tarfile.open(path, "w:bz2") as t:
                for name, data in (("info/index.json", json.dumps(index).encode()), ("info/paths.json", json.dumps(paths).encode()), (f"share/{n}.txt", body)):
                    i = tarfile.TarInfo(name); i.size = len(data); t.addfile(i, io.BytesIO(data))
            data = open(path, "rb").read()
            pk[fn] = dict(index, md5=hashlib.md5(data).hexdigest(), sha256=hashlib.sha256(data).hexdigest(), size=len(data))
    for sub, p in (("noarch", pk), ("linux-64", {})):
        json.dump({"info": {"subdir": sub}, "packages": p, "packages.conda": {}, "repodata_version": 1},
                  open(os.path.join(CH, sub, "repodata.json"), "w"))
channel()

HEAD = f'''[workspace]
name = "folding"
channels = ["file://{CH}"]
platforms = ["linux-64"]

[activation.env]
TOP = "1"

[feature.cpu]
dependencies = {{ fold = "<2" }}
activation = {{ env = {{ CPU = "1" }} }}

[feature.cpu.tasks]
predict = "echo $PIXI_ENVIRONMENT_NAME"
'''
SHAPES = {
 "inline": '''
[environments]
openfold-cpu = { features = ["cpu"], alias = "openfold-metal" }
docs = { features = [], solve-group = "x" }
''',
 "table": '''
[environments.openfold-cpu]
features = ["cpu"]
alias = ["other", "openfold-metal"] # Macs
dependencies = { zlib = "<2" }
channels = ["conda-forge"]
platforms = ["linux-64"]

[environments.openfold-cpu.tasks]
own = "echo own"

[environments.openfold-cpu.activation]
scripts = ["own.sh"]
env = { OWN = "1" }

[environments]
docs = []
''',
}
REAL, ALIAS = "openfold-cpu", "openfold-metal"
N = "{}"
EXES = [os.path.realpath(a.split("=", 1)[1]) for a in sys.argv[1:] if "=" in a]
READ = [
 ["run", "-e", N, "predict"], ["run", "--dry-run", "-e", N, "predict"], ["run", "-e", N, "nope"], ["run", "-e", N],
 ["task", "list", "-e", N], ["task", "list", "-e", N, "--json"], ["task", "list", "-e", N, "--machine-readable"],
 ["list", "-e", N, "--no-install"], ["list", "-e", N, "--json", "--no-install"], ["tree", "-e", N, "--no-install"], ["tree", "-e", N, "-i", "fold", "--no-install"],
 ["install", "-e", N], ["install", "-e", N, "-e", N], ["reinstall", "-e", N],
 ["shell-hook", "-e", N], ["shell-hook", "-e", N, "--json"], ["clean", "-e", N], ["clean", "-e", N, "--activation-cache"],
 ["update", "-e", N, "--no-install"], ["update", "-e", N, "--no-install", "fold"], ["update", "-e", N, "--no-install", "--json", "--dry-run"], ["update", "-e", N, "-e", "docs", "--no-install"],
 ["workspace", "export", "conda-environment", "-e", N], ["workspace", "export", "conda-environment", "-e", N, "out.yml"],
 ["workspace", "export", "conda-explicit-spec", "-e", N, "out", "--no-install"], ["workspace", "export", "conda-explicit-spec", "-e", N, "out", "--frozen"],
 ["workspace", "activation", "list", "-e", N], ["workspace", "activation", "env", "list", "-e", N], ["workspace", "activation", "script", "list", "-e", N],
]
EDIT = [
 ["add", "-e", N, "--no-install", "bzip2"], ["add", "-e", N, "--no-install", "zlib>=1"], ["add", "-e", N, "--frozen", "bzip2"], ["remove", "-e", N, "--no-install", "zlib"], ["remove", "-e", N, "--no-install", "bzip2"],
 ["upgrade", "-e", N, "--no-install"], ["upgrade", "-e", N, "--no-install", "zlib"], ["upgrade", "-e", N, "--dry-run", "--json"],
 ["task", "add", "-e", N, "t", "echo t"], ["task", "add", "-e", N, "own", "echo t"], ["task", "alias", "-e", N, "t", "predict"], ["task", "remove", "-e", N, "own"], ["task", "remove", "-e", N, "predict"],
 ["workspace", "channel", "add", "-e", N, "--no-install", "--frozen", "bioconda"], ["workspace", "channel", "prepend", "-e", N, "--no-install", "--frozen", "bioconda"], ["workspace", "channel", "remove", "-e", N, "--no-install", "--frozen", "conda-forge"],
 ["workspace", "platform", "add", "-e", N, "--no-install", "osx-arm64"], ["workspace", "platform", "remove", "-e", N, "--no-install", "linux-64"],
 ["workspace", "activation", "script", "add", "-e", N, "x.sh"], ["workspace", "activation", "script", "prepend", "-e", N, "x.sh"], ["workspace", "activation", "script", "remove", "-e", N, "own.sh"],
 ["workspace", "activation", "env", "set", "-e", N, "A=1"], ["workspace", "activation", "env", "remove", "-e", N, "OWN"], ["workspace", "activation", "env", "remove", "-e", N, "NOPE"],
]
ENVVAR = [["run", "predict"], ["run", "--dry-run", "predict"], ["list", "--no-install"], ["shell-hook"], ["tree", "--no-install"], ["workspace", "export", "conda-environment"]]

BASE_ENV = {k: v for k, v in os.environ.items() if "proxy" not in k.lower() and not k.startswith(("PIXI_", "CONDA"))}

def tree(d):
    out = []
    for base, dirs, files in os.walk(d):
        dirs.sort()
        for f in sorted(files) + [x + "/" for x in dirs]:
            out.append(os.path.relpath(os.path.join(base, f), d))
    return sorted(x for x in out if not x.startswith(".pixi/task-cache"))

def norm(t, d):
    if t.startswith("export "): t = "\n".join(sorted(t.splitlines()))
    try:
        order = lambda x: {k: order(v) for k, v in sorted(x.items())} if isinstance(x, dict) else sorted(map(order, x), key=json.dumps) if isinstance(x, list) else x
        t = json.dumps(order(json.loads(t)), indent=1)
    except ValueError: pass
    t = t.replace(d, "<DIR>").replace(ROOT, "<ROOT>")
    t = re.sub(r"\d+ (ms|s|B|KiB)\b|\d+\.\d+ (KiB|MiB)", "<N>", t)
    t = re.sub(r"(PIXI_EXE=|PIXI_EXE\": \")[^\s\"]*", r"\1<EXE>", t)
    for path in EXES: t = t.replace(path, "<EXE>")
    return t

def run(binary, manifest, argv, env=None, pre=(), lock=None, name="pixi.toml"):
    d = tempfile.mkdtemp(dir=ROOT); h = tempfile.mkdtemp(dir=ROOT)
    open(os.path.join(d, name), "w").write(manifest)
    open(os.path.join(d, "own.sh"), "w").write("export S=1\n"); open(os.path.join(d, "x.sh"), "w").write("export X=1\n")
    if lock: open(os.path.join(d, "pixi.lock"), "w").write(lock)
    e = dict(BASE_ENV, HOME=h, PIXI_HOME=h, PIXI_CACHE_DIR=h + "/cache", NO_COLOR="1", COLUMNS="400", PIXI_NO_WRAP="1", **(env or {}))
    for p in pre: subprocess.run([binary, *p], cwd=d, env=dict(e), capture_output=True, text=True, timeout=120)
    r = subprocess.run(["unshare", "-n", binary, *argv], cwd=d, env=e, capture_output=True, text=True, timeout=120, stdin=subprocess.DEVNULL)
    read = lambda f: open(os.path.join(d, f)).read() if os.path.exists(os.path.join(d, f)) else None
    res = dict(rc=r.returncode, out=norm(r.stdout, d), err=norm(r.stderr, d), manifest=norm(read(name), d), lock=norm(read("pixi.lock") or "", d), tree=tree(d))
    out = os.path.join(d, "out")
    if os.path.isdir(out): res["export"] = {f: norm(open(os.path.join(out, f)).read(), d) for f in sorted(os.listdir(out))}
    load = subprocess.run([binary, "workspace", "environment", "list"], cwd=d, env=e, capture_output=True, text=True, timeout=120)
    res["loads"] = load.returncode
    shutil.rmtree(d); shutil.rmtree(h)
    return res

def strip_alias(t):
    t = re.sub(r', alias = "openfold-metal"', "", t)
    return re.sub(r'(?m)^alias = .*\n', "", t)

def fill(argv, name): return [a.replace(N, name) for a in argv]

def main():
    out, bins = sys.argv[1], {a.split("=", 1)[0]: os.path.realpath(a.split("=", 1)[1]) for a in sys.argv[2:]}
    cases = [(s, argv, None, "noinst") for s in SHAPES for argv in READ + EDIT] + [(s, argv, "env", "noinst") for s in SHAPES for argv in ENVVAR]
    def one(job):
        b, (shape, argv, how, _) = job
        m = HEAD + SHAPES[shape].replace('channels = ["conda-forge"]', f'channels = ["file://{CH}"]' if argv[:2] != ["workspace", "channel"] else 'channels = ["conda-forge"]')
        pre = [["lock"]] if argv[:2] != ["workspace", "channel"] else []
        if argv[0] == "clean": pre.append(["install", "-e", REAL])
        env = lambda n: dict(PIXI_IN_SHELL="1", PIXI_ENVIRONMENT_NAME=n) if how else None
        r = {}
        if b == "pin":
            r["real"] = run(bins[b], strip_alias(m), fill(argv, REAL), env(REAL), pre)
        else:
            r["real"] = run(bins[b], m, fill(argv, REAL), env(REAL), pre)
            r["alias"] = run(bins[b], m, fill(argv, ALIAS), env(ALIAS), pre)
        return b, shape + "/" + ("ENV " if how else "") + " ".join(argv), r
    with ThreadPoolExecutor(4) as ex:
        res = {}
        for b, k, r in ex.map(one, itertools.product(bins, cases)): res.setdefault(b, {})[k] = r
    json.dump(res, open(out, "w"), indent=1)
    for b in bins:
        if b == "pin":
            print("pin: commands that fail:", *[f"\n  {k}: {r['real']['err'].strip().splitlines()[:2]}" for k, r in res[b].items() if r["real"]["rc"]]); continue
        bad = 0
        for k, r in res[b].items():
            diff = [f for f in r["real"] if r["real"][f] != r["alias"].get(f)]
            if diff: bad += 1; print(f"{b} ALIAS != REAL  {k}  {diff}")
            if r["alias"]["loads"]: bad += 1; print(f"{b} NO LONGER LOADS  {k}")
            if "pin" in res:
                p = res["pin"][k]["real"]; q = dict(r["real"]); q["manifest"] = strip_alias(q["manifest"])
                diff = [f for f in p if p[f] != q.get(f)]
                if diff: bad += 1; print(f"{b} REAL != PIN  {k}  {diff}")
        print(f"{b}: {len(res[b])} commands, {bad} differences")
    shutil.rmtree(ROOT)
if __name__ == "__main__": main()
