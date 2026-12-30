#!/usr/bin/env python3
"""Random pixi workspaces with source packages, judged by what each environment really received.

    workspaces.py run FIRST COUNT name=PIXI...      every solution on the same workspaces, faults and a table
    workspaces.py show SEED name=PIXI...            one workspace in full
    workspaces.py shrink SEED SECONDS good=PIXI bad=PIXI    the smallest workspace that still tells the two apart

The fake backend writes into every package the packages that it was built with, so no expected value is needed: a
library must have been built with the version and build that its environment holds (rule() below). A workspace that one
solution installs and another refuses is reported as well.

OFF=when,variants,... leaves kinds of input out (see KINDS). EASY=1 uses only wide ranges, so that a refusal has no
excuse. SMALL=1 keeps to two libraries. JOBS=4 is the default.
"""
import copy, json, os, random, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
import channel

HERE = os.path.dirname(os.path.abspath(__file__))
EASY, SMALL = bool(os.environ.get("EASY")), bool(os.environ.get("SMALL"))
# One entry for each thing that the format can say. A fault in a kind that is not in this list cannot be found.
KINDS = ("export", "export_other", "strong", "constraint", "pin", "needs", "variants", "noarch", "stack", "when")
OFF = set(filter(None, os.environ.get("OFF", "").split(",")))
RANGES = ["*", ">=1,<4", ">=1"] if EASY else ["*", ">=1,<4", "<3", ">=2", "<2", ">=3"]
WHEN = {"__unix": True, "__linux": True, "__win": False, "__osx": False}
SECTIONS = ("build", "host", "run")


def allows(range_, version):
    n = int(version[0])
    return all(c == "*" or (c[:2] == ">=" and n >= int(c[2:])) or (c[0] == "<" and n < int(c[1:])) for c in range_.split(","))


def make(seed):
    r = random.Random(seed)
    # Each workspace leaves out about half of the kinds. With all of them in every workspace the rare pairs never meet:
    # the fault of the first five Orions then showed up in none of 70 workspaces.
    off = OFF | {k for k in KINDS if r.random() < .5}
    chance = lambda kind, p: kind not in off and r.random() < p
    w = {"export": [], "needs": chance("needs", .4) and not EASY, "variants": chance("variants", .6), "src": {}, "env": {}}
    if "export" not in off:
        reach = r.choice(["runtime", "both"]) if "export_other" not in off else "compiler"
        prefix = ("!" if chance("strong", .5) else "") + ("~" if chance("constraint", .3) else "")
        w["export"] = [prefix, *(("compiler", "runtime") if reach == "both" else (reach,))]
    names = ["a", "b", "c"][: 1 if "stack" in off else r.choice([1, 2] if SMALL else [1, 2, 2, 3])]
    for i, n in enumerate(names):
        s = {"build": {}, "host": {}, "run": {}, "pin": chance("pin", .6), "noarch": chance("noarch", .2)}
        for d in ("compiler", "runtime") if r.random() < .5 else ("compiler",):
            base = r.choice(RANGES[:3] if r.random() < .8 else RANGES)
            for k, p in zip(SECTIONS, (.4, .7, .9)):
                if r.random() < p:
                    s[k][d] = [base if r.random() < .8 else r.choice(RANGES), r.choice(["__unix", "__win", "__win", "__linux", "__osx"]) if chance("when", .5) else ""]
        for d in names[:i]:
            for k, p in zip(SECTIONS, (.15, .5, .7)):
                if r.random() < p:
                    s[k][d] = None
        w["src"][n] = s
    w["top"] = [n for n in names if n == names[-1] or r.random() < .5]
    for i in range(r.choice([2, 3])):
        e = w["env"][f"e{i}"] = {}
        if i == 0 and r.random() < .8:   # one environment that is held back in everything
            e.update({d: "<2" for d in ("compiler", "runtime") if r.random() < .9}); continue
        if r.random() < .6: e["compiler"] = r.choice(["<2", "<3", ">=3", "*", "==2.0.0"])
        if r.random() < .4: e["runtime"] = r.choice(["<2", "<3", "*"])
        if r.random() < .3: e["tool"] = "*"
    return w


def active(spec):
    return spec is None or not spec[1] or WHEN[spec[1]]


def write(w, d):
    specs = ["tool=1.0.0:compiler <3"]
    for v in (1, 2, 3):
        specs.append(f"compiler={v}.0.0" + "".join(f"|{w['export'][0]}{p} >={v},<{v + 1}" for p in w["export"][1:]))
        specs.append(f"runtime={v}.0.0" + (f":compiler >={v}" if w["needs"] and v > 1 else ""))
    channel.write(f"{d}/channel", specs)
    text = f'[workspace]\nname = "ws"\nchannels = ["file://{d}/channel"]\nplatforms = ["linux-64"]\npreview = ["pixi-build"]\n'
    text += '[workspace.build-variants]\ncompiler = ["1", "2", "3"]\n' if w["variants"] else ""
    text += "[dependencies]\n" + "".join(f'{n} = {{ path = "{n}" }}\n' for n in w["top"])
    for e, deps in w["env"].items():
        text += f"[feature.{e}.dependencies]\n" + "".join(f'{k} = "{v}"\n' for k, v in deps.items())
    text += "[environments]\n" + "".join(f'{e} = ["{e}"]\n' for e in w["env"])
    os.makedirs(f"{d}/ws"); open(f"{d}/ws/pixi.toml", "w").write(text)
    for n, s in w["src"].items():
        text = f'[package]\nname = "{n}"\nversion = "0.1.0"\n[package.build]\nbackend = {{ name = "recording", version = "*" }}\n[package.build.config]\nnoarch = {str(s["noarch"]).lower()}\n'
        if s["pin"] and any(active(s[k].get("compiler", ["", "__win"])) for k in ("build", "host")) and "compiler" in s["run"]:
            text += 'pin = "exact"\n'
        for k in SECTIONS:
            text += f"[package.{k}-dependencies]\n"
            for x, v in s[k].items():
                text += f'{x} = {{ path = "../{x}" }}\n' if v is None else f'{x} = {{ version = "{v[0]}"' + (f', when = "{v[1]}"' if v[1] else "") + " }\n"
        os.makedirs(f"{d}/ws/{n}"); open(f"{d}/ws/{n}/pixi.toml", "w").write(text)


def install(w, pixi):
    d = tempfile.mkdtemp(prefix="ws"); write(w, d)
    env = {**os.environ, "PIXI_BUILD_BACKEND_OVERRIDE": f"recording={HERE}/recording-backend.py", "PIXI_NO_PROGRESS": "true", "NO_COLOR": "1",
           "PIXI_HOME": f"{d}/home", "PIXI_CACHE_DIR": f"{d}/cache", "RECORD_LOG": f"{d}/log", "PIXI_OFFLINE": "true"}
    px = lambda *a: subprocess.run([pixi, *a], cwd=f"{d}/ws", env=env, capture_output=True, text=True, timeout=300)
    log = lambda: open(f"{d}/log").read() if os.path.exists(f"{d}/log") else ""
    try:
        got = {}
        for e in [*w["env"], "default"]:
            p = px("install", "-e", e)
            if p.returncode: return {"refuses": f"{e}: " + " ".join(p.stderr.split())[-400:]}
        for e in [*w["env"], "default"]:
            share = f"{d}/ws/.pixi/envs/{e}/share"; got[e] = {}
            for n in os.listdir(share) if os.path.isdir(share) else []:
                got[e][n] = json.load(open(f"{share}/{n}/{os.listdir(f'{share}/{n}')[0]}"))
        before = log(), open(f"{d}/ws/pixi.lock").read()
        p = px("install", "--all")
        return {"env": got, "again": p.returncode == 0 and before == (log(), open(f"{d}/ws/pixi.lock").read())}
    finally:
        shutil.rmtree(d, ignore_errors=True)


def rule(w, result):
    """Where the prompt of #6940 is broken. Rewrite this function for another feature; the rest stays."""
    out = []
    for e, inst in result["env"].items():
        for n, rec in inst.items():
            s = w["src"].get(n)
            if not s or s["noarch"]: continue
            has = lambda k: "compiler" in s[k] and active(s[k]["compiler"])
            run = {d for d, v in s["run"].items() if active(v)}
            if w["export"] and "~" not in w["export"][0] and (has("host") or ("!" in w["export"][0] and has("build"))):
                run |= set(w["export"][1:])
            for k in ("build", "host"):
                for d, v in s[k].items():
                    built, want = rec.get(f"{k}:{d}"), inst.get(d)
                    if active(v) and d in run and built != want and (v is None or allows(v[0], want)):
                        out.append(f"{e}: {n} {k}:{d} built with {json.dumps(built)}, environment has {json.dumps(want)}")
    if not out and not result["again"]: out.append("a second install changes something")
    return out


def short(w):
    lib = lambda s: {k: {d: v and (v[0] + (" when " + v[1] if v[1] else "")) for d, v in s[k].items()} for k in SECTIONS if s[k]} | {k: 1 for k in ("pin", "noarch") if s[k]}
    return json.dumps({"exports": "".join(w["export"][:1]) + "+".join(w["export"][1:]), **{k: 1 for k in ("needs", "variants") if w[k]}, "top": w["top"], "src": {n: lib(s) for n, s in w["src"].items()}, "env": w["env"]})


def verdict(w, pixi):
    r = install(w, pixi)
    return "refuses" if "refuses" in r else "breaks" if rule(w, r) else "ok", r


def smaller(w):
    for n in list(w["src"]):
        if len(w["src"]) > 1:
            v = copy.deepcopy(w); del v["src"][n]; v["top"] = [x for x in v["top"] if x != n] or [list(v["src"])[-1]]
            for s in v["src"].values():
                for k in SECTIONS: s[k].pop(n, None)
            yield v
    for e in list(w["env"]):
        if len(w["env"]) > 1: v = copy.deepcopy(w); del v["env"][e]; yield v
        for d in w["env"][e]: v = copy.deepcopy(w); del v["env"][e][d]; yield v
    for f, z in (("export", []), ("needs", False), ("variants", False)):
        if w[f]: v = copy.deepcopy(w); v[f] = z; yield v
    if len(w["export"]) > 2:
        for i in (1, 2): v = copy.deepcopy(w); del v["export"][i]; yield v
    for n, s in w["src"].items():
        for f in ("pin", "noarch"):
            if s[f]: v = copy.deepcopy(w); v["src"][n][f] = False; yield v
        for k in SECTIONS:
            for d, q in s[k].items():
                v = copy.deepcopy(w); del v["src"][n][k][d]; yield v
                if q and q[1]: v = copy.deepcopy(w); v["src"][n][k][d][1] = ""; yield v
                if q and q[0] != "*": v = copy.deepcopy(w); v["src"][n][k][d][0] = "*"; yield v


def main():
    mode, args = sys.argv[1], [a for a in sys.argv[2:] if "=" not in a]
    pixis = dict(a.split("=", 1) for a in sys.argv[2:] if "=" in a)
    if mode == "run":
        seeds = range(int(args[0]), int(args[0]) + int(args[1])); table = {n: {} for n in pixis}; first = {}
        with ThreadPoolExecutor(int(os.environ.get("JOBS", 4))) as pool:
            jobs = {s: (make(s), {n: pool.submit(verdict, make(s), p) for n, p in pixis.items()}) for s in seeds}
            for seed, (w, j) in jobs.items():
                got = {n: f.result() for n, f in j.items()}; ok = any(v == "ok" for v, _ in got.values())
                for n, (v, _) in got.items():
                    v = v if ok or v == "breaks" else "nobody installs"
                    table[n][v] = table[n].get(v, 0) + 1
                bad = {n: v for n, (v, _) in got.items() if v != "ok" and (ok or v == "breaks")}
                for n in bad: first.setdefault(n, seed)
                if bad: print(seed, bad, short(w)[:700], flush=True)
        for n, t in table.items(): print(f"{n:12} {t}  first fault at seed {first.get(n, '-')}")
    elif mode == "show":
        w = make(int(args[0])); print(short(w))
        for n, p in pixis.items():
            v, r = verdict(w, p); print(f"-- {n}: {v}", r.get("refuses") or rule(w, r))
            for e, inst in r.get("env", {}).items(): print("    ", e, json.dumps(inst)[:500])
    else:
        w, limit = make(int(args[0])), time.time() + int(args[1]); good, bad = pixis["good"], pixis["bad"]
        differs = lambda v: verdict(v, bad)[0] != "ok" and verdict(v, good)[0] == "ok"
        go = differs(w)
        while go and time.time() < limit:
            go = False
            for v in smaller(w):
                if time.time() > limit: break
                if differs(v): w, go = v, True; break
        print(verdict(w, bad)[0], short(w))


if __name__ == "__main__":
    main()
