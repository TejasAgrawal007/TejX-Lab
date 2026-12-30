"""A channel corrects the dependencies of a build that is already locked (same name, version, build and URL).
corrected.py NAME=BINARY...      The build called "pin" runs on a channel where nothing lists qt.

The old lock file and the channel then hold two records with one URL. On pixi #4569 four of four Orions put the
original dependencies back by URL, and `pixi lock --check` refused the lock file that `pixi lock` had just written."""
import json, os, shutil, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from edges import chan, run
OLD = {"app 1": ["gui"], "gui 1": ["core", "qt <6"], "core 1": [], "core 2": [], "qt 5": ["fonts", "core <2"], "fonts 1": [], "kit 1": []}
FIXES = {
    "tighter core": ["core >=2", "qt <6"], "looser qt": ["core", "qt <7"], "core gone": ["qt <6"], "qt gone": ["core"], "qt new": ["core", "qt <6", "fonts"],
}
def case(binary, gui, pin):
    d = tempfile.mkdtemp(prefix="hf"); strip = lambda r: {k: [x for x in v if not x.startswith("qt")] for k, v in r.items()} if pin else r
    head = "" if pin else 'exclude-dependencies = ["qt"]\n'
    out = []
    # the first lock holds core 1 because of a temporary limit
    for records, deps in ((OLD, 'app = "*"\ncore = "==1"'), ({**OLD, "gui 1": gui}, 'app = "*"\nkit = "*"')):
        chan(f"{d}/ch", strip(records))
        open(f"{d}/pixi.toml", "w").write(f'{head}[workspace]\nchannels = ["file://{d}/ch"]\nplatforms = ["linux-64"]\n[dependencies]\n{deps}\n')
        code, _, err = run(binary, d, "lock")
        if code: return "ERR " + " ".join(err.split())[:100]
        text = open(f"{d}/pixi.lock").read(); envs, _, recs = text.partition("\npackages:")
        names = " ".join("-".join(l.rsplit("/", 1)[1].split("-")[:2]) for l in envs.splitlines() if "- conda:" in l)
        block = [b for b in recs.replace("\n- conda: ", "\0").split("\0") if b.strip() and "/gui-1-0" in b.splitlines()[0]][0]
        depends = [l.strip()[2:] for l in block.splitlines() if l.startswith("  - ")]
        out.append(f"{names} {depends} {'ok' if not run(binary, d, 'lock', '--check')[0] else 'CHECK FAILS'}")
    shutil.rmtree(d); return out[-1]
for label, gui in FIXES.items():
    print(f"## {label}: {gui}")
    for a in sys.argv[1:]:
        n, b = a.split("=", 1); print(f"   {n:7}", case(b, gui, n == "pin"))
