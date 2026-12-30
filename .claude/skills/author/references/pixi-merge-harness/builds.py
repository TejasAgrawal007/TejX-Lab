"""Which build of a version is locked, on real git merges of small projects (from pixi #6957).

    builds.py PIN SEED COUNT NAME=BUILD...     50 seeds give about 10 merges and take half a minute for four builds

Conda packages are built against one version of another package, so the higher version may need another build than either branch
locked. No program is the judge here: the script tries every combination of builds in the channel. If each package can have the
higher of its locked versions, that is the only right answer. If not, the result may only hold versions that a branch locked,
as long as such a result exists. The list of all combinations is worth copying for anything that changes what is solved.
"""
import collections, itertools, json, os, random, re, shutil, sys, tempfile, hashlib
from concurrent.futures import ThreadPoolExecutor
import yaml
from merges import run
order = lambda v: [int(p) for p in v.split(".")]
def publish(ch, records):
    for s in ("linux-64", "noarch"):
        os.makedirs(f"{ch}/{s}", exist_ok=True); out = {}
        if s == "linux-64":
            for (n, v, b), dep in records.items():
                f = f"{n}-{v}-{b}"; h = hashlib.sha256(f.encode()).hexdigest()
                out[f + ".conda"] = dict(name=n, version=v, build=b, build_number=0, subdir=s, depends=dep, run_exports={}, sha256=h, md5=h[:32], size=900 + int(h[:2], 16), timestamp=(1_700_000_000 + int(h[:3], 16)) * 1000)
        json.dump({"info": {"subdir": s}, "packages": {}, "packages.conda": out}, open(f"{ch}/{s}/repodata.json", "w"))
def manifest(d, ch, deps):
    open(f"{d}/pixi.toml", "w").write(f"[workspace]\nchannels = ['file://{ch}']\nplatforms = ['linux-64']\n[dependencies]\n" + "".join(f"{n} = '{s}'\n" for n, s in deps.items()))
def locked(text):
    doc = yaml.safe_load(text); return {m[1]: (m[2], m[3]) for x in doc["environments"]["default"]["packages"]["linux-64"] or [] if (m := re.search(r"/([a-z]+)-([\d.]+)-(\w+)\.conda$", x["conda"]))}
def ok(spec, v):
    return all((lambda op, x: order(v) == order(x) if op in ("==", "=") else order(v) < order(x) if op == "<" else order(v) >= order(x))(*re.match(r"(==|>=|<)(.*)", p).groups()) for p in spec.split(",") if p and p != "*")
def valid(pick, records, deps):
    if any(n not in pick or not ok(s, pick[n][0]) for n, s in deps.items()): return False
    for n, (v, b) in pick.items():
        for d in records[n, v, b]:
            m, _, s = d.partition(" ")
            if m not in pick or not ok(s or "*", pick[m][0]): return False
    return True
def one(pin, seed, builds):
    rng = random.Random(seed); root = tempfile.mkdtemp(prefix="bl"); d, ch = f"{root}/p", f"{root}/ch"; os.mkdir(d)
    try:
        base = "foo"; users = ["bar", "baz", "qux"][: rng.choice([1, 2, 2, 3])]; records = {("foo", v, "0"): [] for v in "1234"}
        for n in users:
            for v in "1234":
                if rng.random() < .3: records[n, v, "zoo"] = ["foo"]
                for f in "1234":
                    if rng.random() < .6: records[n, v, "foo" + f] = [f"foo =={f}"]
                if rng.random() < .3: records[n, v, "any"] = ["foo"]
        if any(not any(k[0] == n for k in records) for n in users): return None
        publish(ch, records); deps = {n: "*" for n in [base, *users]}
        g = lambda *a: run(["git", *a], d, root); g("init", "-q", "-b", "base"); g("config", "merge.conflictStyle", rng.choice(["merge", "diff3"])); texts = []
        for branch in ("base", "theirs", "ours"):
            if branch != "base": g("checkout", "-q", "-B", branch, "base")
            manifest(d, ch, deps); want = [f"{n}=={rng.choice('112' if branch == 'base' else '1223')}" for n in rng.sample([base, *users], rng.choice([1, 2]) if branch != "base" else 1 + len(users))]
            args = [x for w in want for x in ("--with-constraint", w)]
            if run([pin, "lock", *args], d, root)[0]: return None
            texts.append(open(f"{d}/pixi.lock").read()); g("add", "pixi.lock"); g("commit", "-qm", branch, "--allow-empty")
        g("merge", "-q", "theirs"); text = open(f"{d}/pixi.lock").read()
        if "<<<<<<< " not in text: return None
        T, O = locked(texts[1]), locked(texts[2]); final = dict(deps)
        if rng.random() < .3: final[rng.choice([base, *users])] = rng.choice(["<3", "<2", ">=2"])
        # what the file still says: a version that git took out of the lists is not known to anyone
        seen = collections.defaultdict(set); [seen[m[1]].add(m[2]) for m in re.finditer(r"^      - conda: \S*/([a-z]+)-([\d.]+)-\w+\.conda$", re.sub(r"(?ms)^\|{7}.*?^=======$", "=======", text), re.M)]
        names = [base, *users]
        if any({T[n][0], O[n][0]} != seen[n] for n in names): return None
        top = {n: max(seen[n], key=order) for n in names}
        combos = lambda versions: (dict(zip(names, c)) for c in itertools.product(*[[(v, b) for (m, v, b) in records if m == n and v in versions[n]] for n in names]))
        best = {tuple(sorted((n, x[0]) for n, x in c.items())) for c in combos({n: {top[n]} for n in names}) if valid(c, records, final)}
        some = {tuple(sorted((n, x[0]) for n, x in c.items())) for c in combos(seen) if valid(c, records, final)}
        # results where no package could be raised to its other locked version without changing another one
        rank = lambda r: {n: order(v) for n, v in r}
        some = {r for r in some if not any(q != r and all(rank(q)[n] >= rank(r)[n] for n in names) for q in some)}
        out = {}
        for x, program in builds.items():
            manifest(d, ch, final); open(f"{d}/pixi.lock", "w").write(text); code, _, err = run([program, "lock"], d, root)
            if code: out[x] = ("error" if some else "none possible", err[-200:]); continue
            got = locked(open(f"{d}/pixi.lock").read()); r = tuple(sorted((n, v[0]) for n, v in got.items()))
            check = run([program, "lock", "--check"], d, root)[0]
            kind = "check" if check else ("ok" if r in best else "NOT THE GREATEST") if best else ("ok, partly" if r in some else "NEITHER BRANCH" if any(v not in seen[n] for n, v in r) else "lower than possible") if some else "free"
            builds_of = {n: {side[n][1] for side in (O, T) if side[n][0] == v} for n, (v, _) in got.items() if n in O}
            swapped = [n for n, (v, b) in got.items() if builds_of.get(n) and b not in builds_of[n] and any(valid({**got, n: (v, other)}, records, final) for other in builds_of[n])]
            if swapped and kind.startswith(("ok", "free")): kind = "GOOD BUILD SWAPPED"
            out[x] = (kind, got)
        return seed, out, dict(ours=O, theirs=T, manifest=final, best=sorted(best), some=sorted(some), records=records)
    finally: shutil.rmtree(root, ignore_errors=True)
if __name__ == "__main__":
    pin, seed, count = os.path.abspath(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]); builds = {k: os.path.abspath(v) for k, v in (a.split("=", 1) for a in sys.argv[4:])}
    with ThreadPoolExecutor(os.cpu_count()) as p: rows = [r for r in p.map(lambda s: one(pin, s, builds), range(seed, seed + count)) if r]
    print(len(rows), "merges")
    for x in builds:
        k = collections.defaultdict(list); [k[r[1][x][0]].append(r[0]) for r in rows]
        print(f"{x:12}", {a: len(b) for a, b in k.items()}, {a: b[:6] for a, b in k.items() if a.isupper() or a in ("error", "check", "lower than possible")})
