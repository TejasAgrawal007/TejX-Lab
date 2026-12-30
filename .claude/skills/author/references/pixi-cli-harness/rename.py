"""What happens to locked versions when an environment changes its name after newer packages have come out. From pixi #6756.

usage: rename.py BIN=PATH [BIN=PATH ...]
Each list in T is a story: a tuple publishes those versions, "[..." writes the environments, any other text is a command.
Read "same name (control)" first: it shows what pixi does when nothing is renamed."""
import json, os, re, subprocess, sys, tempfile, shutil
ROOT = tempfile.mkdtemp()
BINS = {a.split("=", 1)[0]: os.path.realpath(a.split("=", 1)[1]) for a in sys.argv[1:]}
def channel(d, versions):
    os.makedirs(d + "/linux-64", exist_ok=True); os.makedirs(d + "/noarch", exist_ok=True)
    rec = lambda n, v, sub: dict(name=n, version=v, build="0", build_number=0, depends=[], subdir=sub, md5="0" * 32, sha256="0" * 64, size=1)
    for sub, names in (("linux-64", ("fold", "zlib")), ("noarch", ())):
        json.dump(dict(info=dict(subdir=sub), packages={f"{n}-{v}-0.tar.bz2": rec(n, v, sub) for n in names for v in versions}, **{"packages.conda": {}}), open(f"{d}/{sub}/repodata.json", "w"))
def play(b, steps):
    d = tempfile.mkdtemp(dir=ROOT); ch, w, h = d + "/ch", d + "/w", d + "/h"; [os.mkdir(x) for x in (ch, w, h)]
    e = dict(PATH=os.environ["PATH"], HOME=h, PIXI_HOME=h, PIXI_CACHE_DIR=h + "/c", NO_COLOR="1", USER="u"); out = []
    for s in steps:
        if isinstance(s, tuple): channel(ch, s); shutil.rmtree(h + "/c", ignore_errors=True); continue
        if s.startswith("["): open(w + "/pixi.toml", "w").write(f'[workspace]\nname = "w"\nchannels = ["file://{ch}"]\nplatforms = ["linux-64"]\n\n[feature.cpu.dependencies]\nfold = "*"\n\n[feature.doc.dependencies]\nzlib = "*"\nfold = "*"\n\n[environments]\n' + s[1:]); continue
        r = subprocess.run(["unshare", "-n", BINS[b], *s.split()], cwd=w, env=e, capture_output=True, text=True, timeout=90)
        l = open(w + "/pixi.lock").read() if os.path.exists(w + "/pixi.lock") else ""
        envs = {}; cur = None
        for line in l.split("\npackages:")[0].splitlines():
            m = re.match(r"  ([a-z-]+):$", line); cur = m.group(1) if m else cur
            m = re.search(r"/(\w+)-([\d.]+)-0\.tar", line)
            if m and cur: envs.setdefault(cur, []).append(m.group(1) + m.group(2))
        out.append(f"{s}: rc{r.returncode} {envs}" + (" " + r.stderr.strip()[-160:] if r.returncode else ""))
    return out
OLD, NEW = ("1.0.0",), ("1.0.0", "2.0.0")
T = {
 "rename": [OLD, '[metal = ["cpu"]\n', "lock", NEW, '[cpu = { features = ["cpu"], alias = "metal" }\n', "lock", "lock --check"],
 "rename, then update": [OLD, '[metal = ["cpu"]\n', "lock", NEW, '[cpu = { features = ["cpu"], alias = "metal" }\n', "lock", "update -e metal"],
 "same name (control)": [OLD, '[cpu = ["cpu"]\n', "lock", NEW, '[cpu = { features = ["cpu", "doc"], alias = "metal" }\n', "lock"],
 "rename in a solve group": [OLD, '[metal = { features = ["cpu"], solve-group = "g" }\ndocs = { features = ["doc"], solve-group = "g" }\n', "lock", NEW, '[cpu = { features = ["cpu"], solve-group = "g", alias = "metal" }\ndocs = { features = ["doc"], solve-group = "g" }\n', "lock"],
 "merge of two": [OLD, '[metal = ["cpu"]\ncpu = ["cpu"]\n', "lock", NEW, '[cpu = { features = ["cpu"], alias = "metal" }\n', "lock"],
 "rename without alias": [OLD, '[metal = ["cpu"]\n', "lock", NEW, '[cpu = ["cpu"]\n', "lock"],
 "rename, read the old lock file": [OLD, '[metal = ["cpu"]\n', "lock", NEW, '[cpu = { features = ["cpu"], alias = "metal" }\n', "list -e metal --frozen --no-install", "workspace export conda-environment --from-lock-file -e metal"],
 "rename, then update one package": [OLD, '[metal = ["cpu"]\n', "lock", NEW, '[cpu = { features = ["cpu"], alias = "metal" }\n', "update -e cpu --no-install fold"],
 "rename to default": [OLD, '[metal = ["cpu"]\n', "lock", NEW, '[default = { features = ["cpu"], alias = "metal" }\n', "lock"],
}
for t, steps in T.items():
    print("==", t)
    for b in BINS: print("  ", b, "|", " | ".join(play(b, steps)[1:]))
shutil.rmtree(ROOT)
