#!/usr/bin/env python3
"""The untouched pin judges a new way of reading files.  [REPO=clone] judge.py PIN_MLR BUILD_MLR...

Written for `--iauto` of Miller #1188. For another feature change NEW and FLAG: NEW is what the build gets, FLAG[format]
is what the pin gets for the same thing. Both programs are run on the same files, and everything is compared: the exit
code, both outputs and every file left behind.

SETS   which comparisons (default: alone inplace mixed)
  alone    one format at a time: verbs x output formats x flags
  inplace  the same with -I
  mixed    several formats in one command, against the pin's output of each file on its own (JSON Lines)
  odd      random commands with every reader option, joins, -n, seqgen, and files that are empty, missing or broken
  docs     every documented command whose file names say their format (needs REPO)
CLEAN=1  with odd: nothing broken or missing and no pipes, so every difference is a real one. Look at each.
N, SEED  how many random commands, and which (default 1500, 7).  SHOW  how many differences to print (default 4)

Known noise on the pin: `--prepipe` and `--prepipex` sometimes read nothing, and a read error is sometimes lost.
"""
import itertools, os, random, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
REPO = os.environ.get("REPO", "")
NEW = "--iauto"
ENV = {"PATH": "/usr/bin:/bin", "HOME": "/nonexistent", "TZ": "UTC", "MLR_NO_COLOR": "1"}
FLAG = {"csv": "--icsv", "tsv": "--itsv", "json": "--ijson", "jsonl": "--ijsonl", "ndjson": "--ijsonl", "yaml": "--iyaml", "yml": "--iyaml",
        "xtab": "--ixtab", "nidx": "--inidx", "dkvp": "--idkvp", "pprint": "--ipprint"}

def run(mlr, args, cwd, shell=False, stdin=""):
    env = dict(ENV, PATH=os.path.dirname(mlr) + ":" + ENV["PATH"])
    try: p = subprocess.run(args if shell else [mlr, "--norc"] + args, cwd=cwd, env=env, shell=shell, input=stdin.encode(),
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=4)
    except subprocess.TimeoutExpired: return "hang", b"", b""
    return p.returncode, p.stdout, p.stderr

def files(d):
    rows = [{"k": str(i), "x.y": str(i * 3 % 7), "x.z": "a" if i % 2 else "", "b": "b%d" % (i % 3)} for i in range(1, 6)]
    def put(name, text): open(os.path.join(d, name), "w").write(text)
    for n, rs in (("one", rows[:3]), ("two", rows[3:])):
        head = list(rows[0])
        put(n + ".csv", "\n".join([",".join(head)] + [",".join(r.values()) for r in rs]) + "\n")
        put(n + ".tsv", "\n".join(["\t".join(head)] + ["\t".join(r.values()) for r in rs]) + "\n")
        put(n + ".dkvp", "\n".join(",".join("%s=%s" % kv for kv in r.items()) for r in rs) + "\n")
        put(n + ".nidx", "\n".join("  ".join(v or "-" for v in r.values()) for r in rs) + "\n")
        put(n + ".xtab", "\n\n".join("\n".join("%s   %s" % (k, v or "-") for k, v in r.items()) for r in rs) + "\n")
        put(n + ".pprint", "\n".join([" ".join("%-4s" % h for h in head)] + [" ".join("%-4s" % (v or "-") for v in r.values()) for r in rs]) + "\n")
        objs = ['{"k": %s, "x.y": %s, "x": {"w": [1, {"v.u": 2}]}, "b": "%s"}' % (r["k"], r["x.y"], r["b"]) for r in rs]
        put(n + ".json", "[\n" + ",\n".join(objs) + "\n]\n"); put(n + ".jsonl", "\n".join(objs) + "\n"); put(n + ".ndjson", "\n".join(objs) + "\n")
        y = "\n".join('- k: %s\n  x.y: %s\n  x: {w: 7}\n  b: %s' % (r["k"], r["x.y"], r["b"]) for r in rs) + "\n"
        put(n + ".yaml", y); put(n + ".yml", y)

VERBS = [["cat"], ["cat", "-n", "-g", "b"], ["put", '${n.m} = NR . ":" . FNR; $f = FILENAME . FILENUM'], ["put", "$s = IFS . IPS . IRS"], ["put", "-q", "tee > \"out.\".$b.\".txt\", $*"],
         ["put", "-q", '@s[$b] = $k; end { emit @s, "b"; emit {"p.q": 1} }'], ["put", '$m = {"a": {"b": $k}}'], ["head", "-n", "1"], ["head", "-n", "1", "-g", "b"], ["tac"], ["sort", "-nr", "k"],
         ["sort", "-f", "x.y", "then", "put", '${x.y} .= "s"'], ["flatten"], ["flatten", "then", "put", '${c.d} = 1'], ["unflatten"], ["cut", "-f", "k,x.y"], ["count-distinct", "-f", "b"],
         ["stats1", "-a", "mean,count", "-f", "x.y", "-g", "b"], ["reorder", "-e", "-f", "k"], ["fill-empty"], ["skip-trivial-records"], ["nothing"], ["filter", "false"], ["group-by", "b"], ["top", "-f", "k", "-a"],
         ["nest", "--ivar", ";", "-f", "k"], ["tee", "t.out"], ["regularize"], ["unsparsify"], ["rename", "x.y,x.q"], ["sec2gmt", "k"], ["count-similar", "-g", "b"], ["fraction", "-f", "k"], ["step", "-a", "shift", "-f", "k"],
         ["merge-fields", "-a", "sum", "-f", "x.", "-o", "t"], ["template", "-f", "b,k"], ["sparsify"], ["case", "-u", "-k", "-f", "b"], ["summary"], ["split-lines"], ["utf8-to-latin1"], ["having-fields", "--at-least", "k"], ["seqgen", "--start", "1", "--stop", "2"]]
OUTS = [[], ["--ojson"], ["--ojsonl"], ["--oyaml"], ["--ocsv"], ["--oxtab"], ["--opprint"]]
MORE = [[], ["--ifs", ";"], ["--ifs", "semicolon", "--ips", ":"], ["--no-auto-unflatten"], ["--no-auto-flatten"], ["--flatsep", ":"], ["--implicit-csv-header"], ["--allow-ragged-csv-input"], ["--records-per-batch", "1"],
        ["--repifs"], ["--irs", ";"], ["--skip-comments"], ["-S"], ["-n"], ["--ips-regex", "[=:]"], ["--ifs-regex", "[,;]"], ["--ofs", ";"], ["--nr-progress-mod", "100"], ["--no-dedupe-field-names"]]

def tree(d):
    return {f: open(os.path.join(d, f), "rb").read() for f in sorted(os.listdir(d))}

def alone(pin, build):
    def one(job):
        fmt, out, more, verb, names = job
        got = []
        for mlr, flag in ((pin, FLAG[fmt]), (build, NEW)):
            with tempfile.TemporaryDirectory() as d:
                files(d)
                r = run(mlr, [flag] + out + more + verb + ["%s.%s" % (n, fmt) for n in names], d)
                got.append((r, tree(d)))
        return job, got[0] == got[1], got
    jobs = [(f, o, [], v, ["one", "two"]) for f in FLAG for o in OUTS[:4] for v in VERBS] + [(f, o, m, v, ["one", "two"]) for f in FLAG for o in OUTS[1:5:3] for m in MORE for v in VERBS[:4]]
    if not os.environ.get("FULL"): jobs = random.Random(1).sample(jobs, 900)
    return parallel(one, jobs)

def parallel(f, jobs):
    with ThreadPoolExecutor(4) as pool:
        return list(pool.map(f, jobs))

ODD_FILES = [["one"], ["one", "two"], ["empty"], ["one", "empty", "two"], ["missing"], ["one", "missing", "two"], ["bad"], ["one", "bad"], ["adir"], ["one", "one"]]
ODD = [["cat"], ["put", "-q", 'begin{print "start"} end{print NR.":".FILENUM.":".FILENAME.":".IFS.IPS.IRS}'], ["seqgen", "-f", "a.b", "--stop", "2"], ["seqgen", "-f", "i", "--stop", "3", "then", "put", '${c.d} = IFS'],
       ["head", "-n", "1", "then", "put", "-q", 'end{emit {"p.q": 1}}'], ["nothing"], ["tac", "then", "put", '$f = FILENAME . FILENUM . FNR'], ["join", "-j", "k", "-f", "LEFT"], ["join", "-s", "-j", "k", "-f", "LEFT"], ["join", "--np", "--ul", "--ur", "-j", "k", "-f", "LEFT"],
       ["join", "-s", "--np", "--ul", "--ur", "-j", "k", "-f", "LEFT"], ["join", "-j", "k", "-f", "GONE"], ["join", "-s", "-j", "k", "-f", "GONE"], ["join", "--lp", "l_", "--lk", "k,x.y", "-j", "k", "-f", "LEFT", "then", "put", "-q", 'begin{print "start"} emit $*'],
       ["split", "-n", "2"], ["tee", "-a", "t.out"], ["put", "-q", 'emit > $b.".out", $*'], ["count"], ["stats1", "-a", "p50,count", "-f", "k"], ["merge-fields", "-k", "-a", "max", "-c", "x.", "-o", "o"], ["count-distinct", "-f", "x.y,b"], ["reshape", "-i", "k,b", "-o", "q,w"], ["reshape", "-s", "b,k"], ["fraction", "-f", "k"], ["rank", "-f", "k"], ["nest", "--ivar", ";", "-f", "b"], ["bar", "-f", "k", "--auto"], ["filter", "-x", "NR == 2"], ["describe"], ["sparkline", "-f", "k"]]
ODD_FLAGS = [[], ["-n"], ["--ifs", ";;"], ["--irs", ";"], ["--ips", ""], ["--irs", ""], ["--gzin"], ["--prepipe", "cat"], ["--prepipex", "cat"], ["--quote-all"], ["--lazy-quotes"], ["--csv-trim-leading-space"], ["--ofmt", "%.3f"], ["--fflush"], ["--load", "/dev/null"], ["--infer-none"], ["--infer-octal"], ["--pass-comments"], ["--skip-comments-with", "k"], ["--headerless-csv-output"], ["--no-auto-unflatten"], ["--xvright"], ["--barred-input"], ["--fixed", "left-align"], ["--fs", ";"], ["--ps", ":"], ["--repifs"], ["--implicit-pprint-header"], ["--records-per-batch", "2"], ["--nr-progress-mod", "2"], ["--errors-json"], ["--ofs", ";", "--ifs", "tab"], ["--ifs-regex", "[,;]"], ["--ips-regex", "[=:]"]]
SEPS = '$s = IFS . "|" . IPS . "|" . IRS . "|" . FLATSEP'
ODD_MORE = [["put", SEPS], ["put", "-q", "end{print IFS . IPS . IRS . FILENAME . FILENUM . NR . FNR}"], ["put", "-q", "begin{print IFS . IPS . IRS . FILENAME . M_PI}"], ["tac", "then", "put", SEPS], ["rank", "-f", "k", "then", "put", SEPS], ["reshape", "-s", "b,k", "then", "put", SEPS],
        ["put", "-q", "tee > \"t_\".$b.\".out\", $*"], ["put", "-q", '@r[NR] = $*; end{emit @r, "NR"}'], ["put", '$n = splitax("a,b;c", IFS)[1]'], ["split-join", "-f", "k"], ["template", "-f", "k,x.y,zz"], ["unsparsify"], ["sec2gmt", "k"], ["fill-empty"], ["fill-down", "-a", "-f", "b"],
        ["flatten"], ["unflatten"], ["flatten", "then", "unflatten"], ["json-stringify", "-f", "k"], ["json-parse", "-f", "k"], ["case", "-u", "-k", "-f", "k,b"], ["nest", "--evar", ";", "-f", "b"], ["sort", "-nr", "k"], ["top", "-f", "k", "-a"], ["step", "-a", "shift,delta", "-f", "k"], ["cut", "-r", "-f", "^x"], ["rename", "-r", "^x,y"], ["reorder", "-e", "-f", "k"], ["nidx-ify"], ["utf8-to-latin1"], ["gsub", "-f", "b", "b", "c"], ["summary"], ["merge-fields", "-a", "sum", "-f", "k,x.y", "-o", "z"], ["having-fields", "--at-least", "k"], ["sec2str", "k", "%Y"], ["strptime", "k"]]
MORE_FLAGS = [["--ifs-regex", " +"], ["--ips-regex", " +"], ["--ifs", "semicolon"], ["--ifs", "spaces"], ["--ifs", "space"], ["--ips", "colon"], ["--repifs", "--ifs", ";"], ["--fw"], ["--fixed", "right-align"], ["--implicit-csv-header"], ["--hi"], ["--ho"], ["--allow-ragged-csv-input"], ["--ragged"], ["-S"], ["-A"], ["-O"], ["--no-dedupe-field-names"], ["--dedupe-field-names"],
              ["--flatsep", ":"], ["--no-auto-flatten"], ["--no-auto-unflatten"], ["--no-fflush"], ["--hash-records"], ["--no-hash-records"], ["--tz", "Asia/Tokyo"], ["--nidx-fs", "x"], ["--csvlite"], ["--quote-original"], ["--fs", "semicolon", "--ps", "colon"], ["--rs", "lf"], ["--irs", "lf"], ["--irs", "\\n"], ["--ofs", "tab"], ["--ops", ":"], ["--xtab-ops", ":"], ["--right"], ["--barred"], ["--key-color", "red"], ["-M"], ["-C"], ["--no-implicit-csv-header"], ["--pass-comments-with", "k"], ["--skip-trivial-records"], ["--records-per-batch", "1"], ["--nr-progress-mod", "100"], ["--ifs", ""], ["--jvstack"], ["--jlistwrap"], ["--jvquoteall"], ["--vflatsep", ":"], ["--x"]]
def odd(pin, build):
    def one(job):
        fmt, names, verb, more, out = job; got = []
        for mlr, flag in ((pin, FLAG[fmt]), (build, NEW)):
            with tempfile.TemporaryDirectory() as d:
                files(d); open(d + "/empty." + fmt, "w").close(); os.mkdir(d + "/adir." + fmt)
                open(d + "/bad." + fmt, "w").write('[{"k": 1,\n"b"' if fmt in ("json", "jsonl", "ndjson") else 'k,x.y\n1,2,3,4\n' if fmt == "csv" else "k\tb\n1\t2\t3\n" if fmt == "tsv" else "- k: [1\nb: }\n")
                v = [{"LEFT": "two." + fmt, "GONE": "gone." + fmt}.get(a, a) for a in verb]
                r = run(mlr, [flag] + out + more + v + [n + "." + fmt for n in names], d)
                got.append(((r[0], r[1], r[2].replace(d.encode(), b"")), {k: open(os.path.join(d, k), "rb").read() for k in sorted(os.listdir(d)) if os.path.isfile(os.path.join(d, k))}))
        return job, got[0] == got[1], got
    r = random.Random(int(os.environ.get("SEED", 7)))
    if os.environ.get("CLEAN"):  # nothing broken or missing, no pipes: every difference is a real one
        ff, fl = [["one"], ["one", "two"], ["empty"], ["one", "empty", "two"], ["one", "one"]], [f for f in ODD_FLAGS if not (f and f[0].startswith(("--prepipe", "--gzin", "--errors", "--nr-progress")))] + MORE_FLAGS
        vv = [v for v in ODD if "GONE" not in v] + ODD_MORE
        return parallel(one, [(r.choice(list(FLAG)), r.choice(ff), r.choice(vv), sum((r.choice(fl) for _ in range(r.choice([0, 1, 1, 2]))), []), r.choice(OUTS)) for _ in range(int(os.environ.get("N", 1500)))])
    return parallel(one, [(r.choice(list(FLAG)), r.choice(ODD_FILES), r.choice(ODD), r.choice(ODD_FLAGS) if r.random() < .6 else [], r.choice(OUTS)) for _ in range(int(os.environ.get("N", 1500)))])

OWN = {"jsonl": "--ojsonl", "ndjson": "--ojsonl"}
def inplace(pin, build):
    def one(job):
        fmts, verb, more = job
        fmts = [f for f in fmts if f != "tsv" or not {"--ofs", "--fs"} & set(more)]  # TSV refuses these
        with tempfile.TemporaryDirectory() as d:
            files(d)
            for f in fmts:
                out = [] if "--ojson" in more else [OWN.get(f, FLAG[f].replace("--i", "--o"))]
                run(pin, ["-I", FLAG[f]] + out + more + verb + ["one." + f, "two." + f], d)
            want = tree(d)
        with tempfile.TemporaryDirectory() as d:
            files(d)
            r = run(build, ["-I", NEW] + more + verb + ["%s.%s" % (n, f) for n in ("one", "two") for f in fmts], d)
            have = tree(d)
        return job, want == have, [r] + [(k, want[k], have.get(k)) for k in want if want[k] != have.get(k)][:2]
    return parallel(one, [(list(FLAG), v, m) for v in VERBS[:-1] if v[0] not in ("tee", "summary", "split-lines") for m in ([], ["--ojson"], ["--ofs", ";"], ["--no-auto-flatten"], ["--fs", ";"])])

THROUGH = [["cat"], ["put", '${n.m} = $k . ":" . FNR; $f = FILENAME'], ["put", "$s = IFS . IPS . IRS"], ["reorder", "-e", "-f", "k"], ["cut", "-x", "-f", "b"], ["rename", "x.y,x.q"], ["flatten"], ["sec2gmt", "k"], ["fill-empty"], ["tac"], ["group-like"], ["head", "-n", "9999"], ["put", '$m = {"a": {"b": $k}}'], ["template", "-f", "b,k,x.y"], ["skip-trivial-records"], ["unsparsify", "-f", "z.z"], ["nest", "--explode", "--values", "--across-records", "-f", "b", "--nested-fs", "b"], ["repeat", "-n", "2"], ["sparsify"], ["gap", "-n", "99"], ["altkv"], ["format-values"], ["sort-within-records"], ["utf8-to-latin1"], ["unspace"], ["decimate", "-n", "1"], ["having-fields", "--at-least", "k"]]
def mixed(pin, build):
    def one(job):
        fmts, verb, out = job
        with tempfile.TemporaryDirectory() as d:
            files(d)
            want = [run(pin, [FLAG[f], out] + verb + [n + "." + f], d)[1] for n, f in fmts]
            want = b"".join(reversed(want) if verb == ["tac"] else want)
            r = run(build, [NEW, out] + verb + [n + "." + f for n, f in fmts], d)
        if verb == ["group-like"]: return job, sorted(want.splitlines()) == sorted(r[1].splitlines()), (want, r)
        return job, want == r[1], (want, r)
    seqs = [[("one", a), ("two", b)] for a, b in itertools.permutations(FLAG, 2)] + [[("one", f) for f in FLAG], [("two", f) for f in reversed(list(FLAG))] + [("one", f) for f in FLAG]]
    return parallel(one, [(s, THROUGH[i % len(THROUGH)] if len(s) == 2 else v, o) for i, s in enumerate(seqs) for v in (THROUGH if len(s) > 2 else THROUGH[:1]) for o in ("--ojsonl", "--odkvp")] + [(s, v, "--ojsonl") for s in seqs[::9] for v in THROUGH])

def docs(pin, build):
    src = os.path.join(REPO, "docs", "src"); jobs = []
    for f in sorted(os.listdir(src)):
        if f.endswith(".md.in"):
            for block in re.findall(r"GENMD-RUN-COMMAND(?:-TOLERATING-ERROR)?\n(.*?)\nGENMD-EOF", open(os.path.join(src, f)).read(), re.S):
                m = re.search(r"(?<=mlr )(--icsv|--ijson|--ijsonl|--itsv|--ixtab|--inidx|--c2p|--c2j|--csv|--json|--c2t|--c2d|--c2l|--c2m|--xtab|--ojson)\b", block)
                names = re.findall(r"[\w./-]+\.(csv|tsv|json|jsonl|dkvp|xtab|nidx|txt|dat|md|gz|yaml)\b", block)
                if not m or block.count("mlr") != 1 or not names: continue
                flag = m.group(1); fmt = {"--c": "csv", "--j": "json", "--x": "xtab"}.get(flag[:3], "")
                fmt = {"--icsv": "csv", "--ijson": "json", "--ijsonl": "jsonl", "--itsv": "tsv", "--ixtab": "xtab", "--inidx": "nidx", "--ojson": "dkvp"}.get(flag, fmt)
                if set(names) != {fmt} or re.search(r"seqgen|urand|systime|split |tee|shuffle|bootstrap|sample|os\.|version|exec|system|hostname|--from \S+ .*-n ", block): continue
                out = {"--c2p": "--opprint", "--c2j": "--ojson", "--c2t": "--otsv", "--c2d": "--odkvp", "--c2l": "--ojsonl", "--c2m": "--omd", "--csv": "--ocsv", "--json": "--ojson", "--xtab": "--oxtab", "--ojson": "--ojson"}.get(flag, "")
                jobs.append((f, block, block.replace(flag, NEW + " " + out, 1)))
    def one(job):
        a, b = run(pin, job[1], src, True), run(build, job[2], src, True)
        return job[:2], a[:2] == b[:2], (a, b)
    return parallel(one, jobs)

if __name__ == "__main__":
    os.makedirs("/tmp/judge-pin-%d" % os.getpid(), exist_ok=True); shutil.copy(sys.argv[1], "/tmp/judge-pin-%d/mlr" % os.getpid()); pin = "/tmp/judge-pin-%d/mlr" % os.getpid()
    for i, b in enumerate(sys.argv[2:]):
        d = "/tmp/judge-%d" % i; os.makedirs(d, exist_ok=True); shutil.copy(b, d + "/mlr")
        for name in (os.environ.get("SETS") or "alone inplace mixed").split():
            rows = globals()[name](pin, d + "/mlr"); bad = [r for r in rows if not r[1]]
            print("%s %-7s %d of %d differ" % (os.path.basename(b), name, len(bad), len(rows)))
            for r in bad[:int(os.environ.get("SHOW", 4))]: print("   ", r[0], "\n       ", *([r[2][0][0], "\n       ", r[2][1][0]] if name == "odd" else [str(r[2])[:700]]))
