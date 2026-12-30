"""Seconds and peak memory of a build against the pin.  bench.py PIN_MLR BUILD_MLR [REPS]

Columns: the pin with an explicit format flag, the build with the same flag, the build with NEW. The last lines read
FILES small files, of one format and of two in turn: what is kept for each file shows only there.
ONLY=reshape,ifs  picks commands.  ROWS (default 200000), FILES (default 10000).  Repeat a single odd number with more
REPS before you believe it. Solution Quality measured 9 % more memory, 20 % more time and 711 MB instead of 135.
"""
import os, statistics, subprocess, sys, tempfile, time
pin, build, reps = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), int(sys.argv[3]) if len(sys.argv) > 3 else 5
NEW = "--iauto"; FILES = int(os.environ.get("FILES", 10000))
ROWS = int(os.environ.get("ROWS", 200000))
V = {"cat": ["cat"], "tac": ["tac"], "sort": ["sort", "-nr", "k"], "reshape": ["reshape", "-s", "b,v"], "nest": ["nest", "--ivar", ";", "-f", "b"], "fraction": ["fraction", "-f", "v"],
     "rank": ["rank", "-f", "v"], "join-u": ["join", "-j", "k", "-f", "F"], "join-s": ["join", "-s", "-j", "k", "-f", "F"], "ifs": ["put", "$s = IFS . IPS"], "put": ["put", "$z = $k . FILENAME"], "head": ["head", "-n", "1"], "to-json": ["--J", "cat"], "dotted": ["--J", "rename", "v,v.w"]}
only = os.environ.get("ONLY", "").split(",") if os.environ.get("ONLY") else list(V)
def once(cmd):
    t = time.time(); p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); _, st, ru = os.wait4(p.pid, 0); p.returncode = st
    return time.time() - t, ru.ru_maxrss / 1024, st
with tempfile.TemporaryDirectory() as d:
    for ext, head, line in (("csv", "k,b,v\n", "%d,a,1\n"), ("json", "", '{"k":%d,"b":"a","v":1}\n')):
        with open(d + "/f." + ext, "w") as f: f.write(head); f.writelines(line % (10000000 + i) for i in range(ROWS))
    print(f"{'':16}{'pin s':>7}{'flag':>7}{'iauto':>7}   {'pin MB':>7}{'flag':>7}{'iauto':>7}")
    for ext in ("csv", "json"):
        for name in only:
            verb = [d + "/f." + ext if a == "F" else a for a in V[name]]; out = ["--o" + ext]
            if verb[0] == "--J": out, verb = ["--ojson"], verb[1:]
            runs = {k: [] for k in "pfa"}
            for _ in range(reps):
                for k, mlr, flag in (("p", pin, "--i" + ext), ("f", build, "--i" + ext), ("a", build, NEW)):
                    runs[k].append(once([mlr, "--norc", flag] + out + verb + [d + "/f." + ext]))
            m = {k: [statistics.median(r[i] for r in v) for i in (0, 1)] for k, v in runs.items()}
            bad = "" if all(r[2] == 0 for v in runs.values() for r in v) else "  EXIT"
            pct = lambda i, k: f"{100 * (m[k][i] / m['p'][i] - 1):+6.0f}%"
            print(f"{ext + ' ' + name:16}{m['p'][0]:7.2f}{pct(0,'f')}{pct(0,'a')}   {m['p'][1]:7.0f}{pct(1,'f')}{pct(1,'a')}{bad}", flush=True)
    if FILES:
        for i in range(FILES):
            for name, text in (("s%06d.dkvp" % i, "a=1,b=2\n"), ("t%06d.%s" % (i, "dkvp" if i % 2 else "csv"), "a=1,b=2\n" if i % 2 else "a,b\n1,2\n")):
                with open(d + "/" + name, "w") as f: f.write(text)
        names = lambda c: sorted(d + "/" + n for n in os.listdir(d) if n[0] == c and n[1:7].isdigit())
        for label, cmd in (("pin, one format", [pin, "--norc", "--idkvp"]), ("build, one format", [build, "--norc", NEW]), ("build, two in turn", [build, "--norc", NEW])):
            r = [once(cmd + ["--ojson", "cat"] + names("t" if "two" in label else "s")) for _ in range(reps)]
            print(f"{FILES} files, {label:20}{statistics.median(x[0] for x in r):7.2f} s {statistics.median(x[1] for x in r):7.0f} MB{'' if all(x[2] == 0 for x in r) else '  EXIT'}")
