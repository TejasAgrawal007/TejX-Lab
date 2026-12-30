"""Random projects whose pixi.lock gets conflict markers from a real `git merge`, judged by the pin (from pixi #6957).

    merges.py PIN SEED COUNT NAME=BUILD...     60 seeds give about 15 merges and take half a minute for three builds
    CORRECT=1   the channel also corrects packages that are already locked        SHOW=2   print two cases of each kind

Each branch changes the project with the pin: it updates or adds or removes a package, changes a limit, adds or removes an
environment or a platform. The judge is the pin on a lock file merged from the two complete files, with the higher version for
each environment, platform and name. The solution only gets what git left.

ok        the same packages as the judge, `lock --check` passes, every field of every record is as a branch or the channel has it
lost      the versions differ, and git had taken the entry or the line out of the file. Nobody can know it: leave it out of tests
record    a record holds a line that belongs to another package    packages  other versions than the judge    error, check, refuse
"""
import collections, json, os, random, re, shutil, subprocess, sys, tempfile, traceback
from concurrent.futures import ThreadPoolExecutor
import yaml

LOADER = getattr(yaml, "CSafeLoader", yaml.SafeLoader)
name = lambda spec: re.split(r"[ <>=]", spec, maxsplit=1)[0]
SUBS = ("linux-64", "osx-arm64", "noarch")


def env_of(root):
    keep = {k: v for k, v in os.environ.items() if not k.startswith(("PIXI_", "GIT_"))}
    return dict(keep, PIXI_HOME=f"{root}/h", PIXI_CACHE_DIR=f"{root}/c", NO_COLOR="1", RUST_BACKTRACE="0", HOME=root,
                GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="a", GIT_AUTHOR_EMAIL="a@b", GIT_COMMITTER_NAME="a", GIT_COMMITTER_EMAIL="a@b")


def run(cmd, cwd, root, ok=False):
    r = subprocess.run(cmd, cwd=cwd, env=env_of(root), capture_output=True, text=True, timeout=60)
    if ok and r.returncode:
        raise RuntimeError(f"{cmd}: {r.stderr[-400:]}")
    return r.returncode, r.stdout, r.stderr


def publish(ch, records):
    """records: (name, version, build number, subdir) -> depends"""
    for sub in SUBS:
        os.makedirs(f"{ch}/{sub}", exist_ok=True)
        out = {}
        for (n, v, b, s), depends in records.items():
            if s != sub:
                continue
            rng = random.Random(f"{n} {v} {b} {s}")
            same = random.Random(v)   # equal versions share size and timestamp: then git mixes up these lines more often
            out[f"{n}-{v}-{b}.conda"] = dict(name=n, version=v, build=str(b), build_number=b, subdir=sub, depends=depends,
                sha256=f"{rng.getrandbits(256):064x}", md5=f"{rng.getrandbits(128):032x}", license=rng.choice(["MIT", "BSD-3-Clause"]),
                size=same.randrange(10**4, 10**6), timestamp=same.randrange(16 * 10**11, 17 * 10**11))
            if s == "noarch":
                out[f"{n}-{v}-{b}.conda"]["noarch"] = "generic"
        with open(f"{ch}/{sub}/repodata.json", "w") as f:
            json.dump({"info": {"subdir": sub}, "packages": {}, "packages.conda": out}, f)


def manifest(d, ch, model):
    out = [f'[workspace]\nchannels = ["file://{ch}"]\nplatforms = {json.dumps(model["platforms"])}\n\n[dependencies]']
    out += [f"{k} = {json.dumps(v)}" for k, v in sorted(model["envs"]["default"].items())]
    more = [e for e in model["envs"] if e != "default"]
    for e in more:
        out.append(f"\n[feature.{e}.dependencies]")
        out += [f"{k} = {json.dumps(v)}" for k, v in sorted(model["envs"][e].items())]
    if more:
        out.append("\n[environments]")
        out += [f'{e} = ["{e}"]' for e in more]
    with open(f"{d}/pixi.toml", "w") as f:
        f.write("\n".join(out) + "\n")


def copy(model):
    return dict(platforms=list(model["platforms"]), envs={e: dict(d) for e, d in model["envs"].items()})


def load(text):
    return yaml.load(text, LOADER)


def locked(text):
    """(environment, platform) -> name -> (version, build, url), and url -> record"""
    doc = load(text)
    envs = {}
    for e, env in doc["environments"].items():
        for p, items in env["packages"].items():
            row = envs.setdefault((e, p), {})
            for item in items or []:
                n, v, b = item["conda"].rsplit("/", 1)[1][:-6].rsplit("-", 2)
                assert n not in row, f"{n} twice in {e} {p}"
                row[n] = (v, b, item["conda"])
    return envs, {r["conda"]: r for r in doc["packages"]}


order = lambda x: ([int(p) for p in x[0].split(".")], int(x[1]))


def judge_lock(ours, theirs, first="ours"):
    a, b = load(ours), load(theirs)
    records = {r["conda"]: r for r in (b if first == "ours" else a)["packages"]}
    records.update({r["conda"]: r for r in (a if first == "ours" else b)["packages"]})
    out = dict(version=a["version"], platforms=list({p["name"]: p for p in b["platforms"] + a["platforms"]}.values()), environments={})
    la, lb = locked(ours)[0], locked(theirs)[0]
    used = set()
    for e in {**a["environments"], **b["environments"]}:
        src = a["environments"].get(e) or b["environments"][e]
        env = {k: v for k, v in src.items() if k != "packages"}
        env["packages"] = {}
        for p in {p for (x, p) in [*la, *lb] if x == e}:
            row = dict(lb.get((e, p), {}))
            for n, x in la.get((e, p), {}).items():
                if n not in row or order(x) >= order(row[n]):
                    row[n] = x
            env["packages"][p] = [{"conda": x[2]} for x in row.values()]
            used |= {x[2] for x in row.values()}
        out["environments"][e] = env
    out["packages"] = [r for u, r in records.items() if u in used]
    return yaml.safe_dump(out, sort_keys=False)


NAMES = ["app", "bolt", "core", "dash", "echo", "font", "gear", "hook", "iris", "jade", "kite", "lamp"]


def channel(rng):
    names = NAMES[: rng.randrange(6, 12)]
    records = {}
    for i, n in enumerate(names):
        sub = "noarch" if rng.random() < .25 else None
        for v in rng.sample(["1", "1.2", "1.10", "2", "3"], rng.randrange(1, 4)):
            deps = [d + rng.choice(["", "", " >=1.2", " <3"]) for d in rng.sample(names[i + 1:], min(len(names) - i - 1, rng.randrange(0, 3)))]
            for s in ([sub] if sub else SUBS[:2]):
                records[n, v, 0, s] = deps
    return names, records


def evolve(rng, names, records, correct):
    """A later state of the channel: new versions, now and then a new build, sometimes a corrected one."""
    out = dict(records)
    for n in names:
        subs = {k[3] for k in records if k[0] == n}
        last = [k for k in records if k[0] == n]
        roll = rng.random()
        if roll < .5:
            v, b = rng.choice(["1.3", "2.1", "3.1", "4"]), 0
        elif roll < .6:
            v, b = rng.choice(last)[1], 1
        else:
            continue
        deps = list(records[last[-1]])
        later = names[names.index(n) + 1:]
        if later and rng.random() < .3:
            extra = rng.choice(later)
            if extra not in map(name, deps):
                deps = deps + [extra]
        for s in subs:
            out[n, v, b, s] = deps
    if correct:
        for k in rng.sample(sorted(records), 2):
            later = [x for x in names[names.index(k[0]) + 1:] if x not in map(name, records[k])]
            if later and rng.random() < .5:
                fixed = records[k] + [rng.choice(later)]
            else:
                fixed = records[k][1:]
            for s in SUBS:
                if (*k[:3], s) in out:
                    out[(*k[:3], s)] = fixed
    return out


def change(rng, names, model):
    """What one branch does: a new manifest and the packages it updates (None: only lock)."""
    m, update = copy(model), None
    env = rng.choice(sorted(m["envs"]))
    roll = rng.random()
    if roll < .45:
        update = rng.sample(names, rng.randrange(1, 4)) if rng.random() < .8 else []
    elif roll < .65:
        m["envs"][env][rng.choice(names)] = "*"
    elif roll < .75 and len(m["envs"][env]) > 1:
        del m["envs"][env][rng.choice(sorted(m["envs"][env]))]
    elif roll < .83:
        n = rng.choice(sorted(m["envs"][env]))
        m["envs"][env][n] = rng.choice(["<2", ">=1.2", "<3", ">=2"])
    elif roll < .92:
        m["envs"][rng.choice(["test", "docs"])] = {rng.choice(names): "*" for _ in range(2)}
        update = rng.sample(names, 1)
    else:
        m["platforms"] = ["linux-64", "osx-arm64"]
        update = rng.sample(names, 1)
    roll, more = rng.random(), [e for e in m["envs"] if e != "default" and e in model["envs"]]
    if roll < .2 and len(model["platforms"]) > 1:   # what one branch can add, one branch can also remove
        m["platforms"] = [rng.choice(model["platforms"])]
    elif roll < .35 and more:
        del m["envs"][rng.choice(more)]
    return m, update


def merge_models(base, a, b):
    out = copy(a)
    if b["platforms"] != base["platforms"]:
        out["platforms"] = b["platforms"]
    for e, deps in b["envs"].items():
        mine, old = out["envs"].setdefault(e, {}), base["envs"].get(e, {})
        for n in {*deps, *old}:
            if deps.get(n) != old.get(n):
                if n in deps:
                    mine[n] = deps[n]
                else:
                    mine.pop(n, None)
    for e in base["envs"]:
        if e not in a["envs"] or e not in b["envs"]:
            out["envs"].pop(e, None)
    return out


def make(pin, seed, root, correct=False, wide=False):
    """A dictionary with the conflicted text, both complete files, the merged manifest and the last channel, or None."""
    rng = random.Random(seed)
    names, records = channel(rng)
    d, ch = f"{root}/p", f"{root}/ch"
    os.makedirs(d)
    git = lambda *a, ok=True: run(["git", *a], d, root, ok)
    git("init", "-q", "-b", "main")
    style = rng.choice(["merge", "diff3", "merge", "zdiff3"])
    git("config", "merge.conflictStyle", style)
    base = dict(platforms=["linux-64"] if rng.random() < .7 else ["linux-64", "osx-arm64"], envs={"default": {n: "*" for n in rng.sample(names, 3)}})
    if rng.random() < .4:
        base["envs"]["test"] = {n: "*" for n in rng.sample(names, 2)}
    if wide:  # several environments with much in common, on two platforms
        base["platforms"] = ["linux-64", "osx-arm64"]
        for e in ("docs", "lint", "test"):
            base["envs"][e] = {**{n: "*" for n in rng.sample(names, 1)}, **({n: "*" for n in base["envs"]["default"]} if rng.random() < .7 else {})}
    publish(ch, records); manifest(d, ch, base)
    open(f"{d}/.gitignore", "w").write(".pixi\n")
    if run([pin, "lock"], d, root)[0]:
        return None
    git("add", "-A"); git("commit", "-qm", "base")
    sides = []
    for branch in ("ours", "theirs"):
        git("checkout", "-q", "-b", branch, "main")
        records = evolve(rng, names, records, correct)
        publish(ch, records)
        model, update = change(rng, names, base)
        manifest(d, ch, model)
        known = set(re.findall(r"/([a-z]+)-[^/]*\.conda", open(f"{d}/pixi.lock").read()))
        cmds = [["lock"]]
        if update is not None:
            cmds.append(["update", "--no-install", *[u for u in update if u in known]] if not update or any(u in known for u in update) else ["lock"])
        for c in cmds:
            if run([pin, *c], d, root)[0]:
                return None
        sides.append((model, open(f"{d}/pixi.lock").read()))
        git("add", "-A"); git("commit", "-qm", branch, "--allow-empty")
    git("checkout", "-q", "ours")
    git("merge", "theirs", ok=False)
    text = open(f"{d}/pixi.lock").read()
    if "<<<<<<< " not in text:
        return None
    if rng.random() < .5:
        records = evolve(rng, names, records, False)
        publish(ch, records)
    model = merge_models(base, sides[0][0], sides[1][0])
    manifest(d, ch, model)
    return dict(seed=seed, style=style, text=text, ours=sides[0][1], theirs=sides[1][1], base=base, models=[s[0] for s in sides],
                model=model, records=records, dir=d, channel=ch, root=root)


def expected(pin, case):
    """What the pin makes of the two complete files: a list of accepted answers, or an error text."""
    answers, d = [], case["root"] + "/judge"
    for first in ("ours", "theirs", "channel"):
        shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
        manifest(d, case["channel"], case["model"])
        merged = judge_lock(case["ours"], case["theirs"], first)
        if first == "channel":  # a build whose dependencies were corrected may also be locked as the channel has it now
            doc, now = load(merged), {f"{s}/{n}-{v}-{b}.conda": deps for (n, v, b, s), deps in case["records"].items()}
            for r in doc["packages"]:
                r["depends"] = now.get("/".join(r["conda"].rsplit("/", 2)[1:]), r.get("depends") or [])
            merged = yaml.safe_dump(doc, sort_keys=False)
        open(f"{d}/pixi.lock", "w").write(merged)
        code, _, err = run([pin, "lock"], d, case["root"])
        if code:
            answers.append(("error", err)); continue
        check = run([pin, "lock", "--check"], d, case["root"])[0]
        text = open(f"{d}/pixi.lock").read()
        answers.append(("ok", locked(text)[0], check, merged, text))
    return answers


def side(text, which):
    """The lines of one side, each with whether it is in a conflict."""
    out, state = [], None
    for l in text.splitlines():
        if l.startswith("<<<<<<< "): state = "ours"
        elif l.startswith("||||||| ") and state: state = "base"
        elif l == "=======" and state: state = "theirs"
        elif l.startswith(">>>>>>> ") and state: state = None
        elif state in (None, which): out.append((l, bool(state)))
    return out

def entries(text, which):
    """location -> whether all lines of the entry are from one place"""
    seen, now = {}, None
    for l, inside in side(text, which):
        if l.startswith("- conda: "): now = l[9:]; seen[now] = set()
        if now and l.startswith(("- ", "  ")): seen[now].add(inside)
    return {u: len(k) == 1 for u, k in seen.items()}

def lists(text, which):
    e = p = None
    for l, _ in side(text, which):
        if m := re.match(r"  (\S+):$", l): e = m[1]
        elif m := re.match(r"      (\S+):$", l): p = m[1]
        elif m := re.match(r"      - conda: (\S+)$", l): yield e, p, m[1]

def key(r):
    return json.dumps(r, sort_keys=True)

def one(pin, build, seed, correct, wide):
    root = tempfile.mkdtemp(prefix="mg")
    try:
        c = make(pin, seed, root, correct, wide)
        if c is None:
            return ("none", seed)
        answers = expected(pin, c)
        d = c["dir"]
        for cmd in (["lock", "--check"],):
            code, _, err = run([build, *cmd], d, root)
            if code == 0 or "conflict" not in err.lower().replace(root, "") or open(f"{d}/pixi.lock").read() != c["text"]:
                return ("refuse", seed, err[:300])
        code, _, err = run([build, "lock"], d, root)
        good = [a for a in answers if a[0] == "ok"]
        if code:
            return ("ok", seed) if not good else ("error", seed, err[:700], c)
        if not good:
            return ("should-fail", seed, answers[0][1][:300], c)
        text = open(f"{d}/pixi.lock").read()
        got, records = locked(text)
        check = run([build, "lock", "--check"], d, root)
        if check[0]:
            return ("skip-pin-bug", seed) if all(a[2] for a in good) else ("check", seed, check[2][:500], c, text)
        known = {key(r) for t in (c["ours"], c["theirs"], *(a[4] for a in good)) for r in locked(t)[1].values()}
        for u, r in records.items():
            if key(r) not in known:
                same = [k for k in known if json.loads(k)["conda"] == u]
                if same:   # a build that no branch and no judge has locked is judged by its version below
                    return ("record", seed, f"{u.rsplit('/', 1)[1]}: {sorted(set(map(str, r.items())) - set(map(str, json.loads(same[0]).items())))}", c, text)
        if any(got == a[1] for a in good):
            return ("ok", seed)
        # what the judge knows and the file does not: an entry that is gone, or a build that git took off an environment's list
        whole = {u for w in ("ours", "theirs") for u, ok in entries(c["text"], w).items() if ok}
        listed = {u for w in ("ours", "theirs") for u in lists(c["text"], w)}
        lost = any((e, p, x[2]) not in listed or x[2] not in whole for a in good for (e, p), row in locked(a[3])[0].items() for x in row.values())
        diff = {k: ({n: x[:2] for n, x in got.get(k, {}).items() if x != good[0][1].get(k, {}).get(n)}, {n: x[:2] for n, x in good[0][1].get(k, {}).items() if x != got.get(k, {}).get(n)}) for k in {*got, *good[0][1]}}
        diff = {k: v for k, v in diff.items() if v != ({}, {})}
        return ("lost" if lost else "packages", seed, diff, c, text)
    except Exception:
        return ("crash", seed, traceback.format_exc()[-600:])
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    pin, seed, count = os.path.abspath(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3])
    builds = {k: os.path.abspath(v) for k, v in (a.split("=", 1) for a in sys.argv[4:])}
    correct, show = bool(os.environ.get("CORRECT")), int(os.environ.get("SHOW", 0))
    with ThreadPoolExecutor(os.cpu_count()) as pool:   # every other seed has several environments on two platforms
        rows = list(pool.map(lambda s: {b: one(pin, p, s, correct, s % 2 == 0) for b, p in builds.items()}, range(seed, seed + count)))
    rows = [r for r in rows if next(iter(r.values()))[0] != "none"]
    print(len(rows), "merges with a conflict")
    for b in builds:
        kinds = collections.defaultdict(list)
        for r in rows:
            kinds[r[b][0]].append(r[b])
        print(f"{b:12}", {k: len(v) for k, v in kinds.items()}, {k: [r[1] for r in v][:8] for k, v in kinds.items() if k not in ("ok", "lost")})
        for k, v in kinds.items():
            for r in v[:show] if k not in ("ok", "lost") else ():
                print("    ", k, r[1], str(r[2])[-600:])
