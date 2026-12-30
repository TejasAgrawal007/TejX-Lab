#!/usr/bin/env python3
"""fpwall.py - the mechanical half of the FP firewall (references/fp-panel.md).

Every gate input is either written by a script from an executed run, or checked here against the
files on disk. Nothing the gate trusts is free text. This file reads and validates; it never calls
the platform and never spends a token. olympus.sh drives it.

  sentences   <Description.md>                         sid / kind / sentence, one row per sentence
  gridcheck   --desc D --grid G --tests T              every sentence x the twelve axes has a cell
  mutgen      --repo R --pin P --solution S --out DIR  mutants of the reference, as patches at the pin
  junit       <xml>                                    name<TAB>status per testcase
  proberesults ...                                     probe x {pin, reference, candidate} + signature
  panelcheck  --dir fp/panel/<sha> ...                 one subject's panel evidence
  ledgercheck --ledger L ...                           statuses and closure proofs
  ledgersync  --ledger L [--snapshot J] [--fp J]       platform findings -> OPEN / TRIAGE rows: fairness
              [--desc D --tests T --solution S]        suggestions and the Trial QA report (TRIAGE? when
                                                       the finding names nothing in this task)
  failmap     --runs J --cache T [--grid G]            every hidden test a live run failed -> the sentence(s)
              [--sentences S] [--desc D]               the grid grounds it in, or UNGROUNDED (the unfair-fail
                                                       half of Trial QA, made first)
  mutcheck    --mutscan M ...                          scan is fresh, every survivor is explained
  gate        --mode pre|fp ...                        all of the above, one verdict (fp = the gate before
                                                       Trial QA: with --runs and --cache it reads failmap too)
  report      --ws DIR                                 the FP report from the files on disk, as markdown
"""
import sys, os, re, json, hashlib, argparse, subprocess, tempfile, shutil, datetime

AXES = ["surface", "combination", "form", "state", "asymmetry", "magnitude", "names", "topology",
        "preservation", "malformed", "oracle", "environment"]
AX_ALIAS = {str(i + 1): a for i, a in enumerate(AXES)}
STATUSES = ("OPEN", "TRIAGE", "TRIAGE?", "CLOSED", "WATCH", "UNFAIR")
MIN_REPEAT = 5    # reference runs of the suite in fp/repeat.tsv, each green with one same total
LEDGER_HEADER = "# id\tstatus\tsource\trun\tsentence\tprobe\tpin\treference\tcandidate\tclosure"
SIG_SALT = "fpwall-v1"
NEAR = 3          # a candidate failing this many suite tests or fewer is panelled like a pass
MIN_PROBES = 12   # executed probes per fully panelled subject
MIN_COHORT = 3    # distinct candidate patches seen before a batch is fired
MIN_MUTANTS = 30  # mutants of the reference scanned, or all of them when fewer exist
COPY_LINES = 30   # a reference this long or longer is compared with each local solver's patch


def sha16_bytes(b):
    return hashlib.sha256(b).hexdigest()[:16]


def sha16_file(p):
    try:
        with open(p, "rb") as f:
            return sha16_bytes(f.read())
    except OSError:
        return "MISSING"


def read_text(p):
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def tsv_rows(p):
    """Rows of a TSV, comments and blanks dropped. Returns (header_comments, rows)."""
    t = read_text(p)
    if t is None:
        return None, None
    heads, rows = [], []
    for ln in t.split("\n"):
        if not ln.strip():
            continue
        if ln.startswith("#"):
            heads.append(ln)
            continue
        rows.append(ln.split("\t"))
    return heads, rows


def has_token(text, name):
    """name stands in text as a whole token, never as part of a longer identifier"""
    if not name or not text:
        return False
    return re.search(r"(?<![A-Za-z0-9_])" + re.escape(name) + r"(?![A-Za-z0-9_])", text) is not None


def test_in(added, name):
    """a test name is in a patch: literally, or by its function (`TestX/case` -> TestX, `f.py::t[p]` -> t)"""
    if not name:
        return False
    base = name.split("/")[0].split("::")[-1].split("[")[0]
    return has_token(added, name) or (len(base) >= 3 and has_token(added, base))


def tokens(cell):
    return {t for t in re.split(r"[\s,;|]+", cell or "") if t and t != "-"}


def failing_of(row):
    f = (row.get("failing") or "").split(" | base:")[0]
    return [x.strip() for x in f.split(",") if x.strip() and x.strip() != "-"]


def fails(row, name):
    return any(f == name or f.startswith(name + "/") or f.endswith("/" + name) or f.endswith("." + name) for f in failing_of(row))


def header_of(heads):
    head = " ".join(heads or [])

    def h(k):
        m = re.search(r"(?<![\w.])" + re.escape(k) + r" (\S+)", head)
        return m.group(1) if m else ""
    return h


def history_add(path, key, note=""):
    """append key to a one-per-line history file when it is not there; -> the set of keys"""
    keys = set()
    t = read_text(path)
    if t:
        keys = {ln.split("\t")[0] for ln in t.split("\n") if ln and not ln.startswith("#")}
    if key and key not in keys:
        try:
            os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
            with open(path, "a") as f:
                f.write("%s\t%s\t%s\n" % (key, datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d"), note.replace("\t", " ")[:200]))
            keys.add(key)
        except OSError:
            pass
    return keys


def axis_name(a):
    a = (a or "").strip().lower()
    return AX_ALIAS.get(a, a)


# ------------------------------------------------------------------ sentences --

ABBR = ["e.g.", "i.e.", "etc.", "vs.", "cf.", "resp.", "approx."]
UNIVERSAL = re.compile(
    r"\b(every|each|any|all|always|never|none|nothing|no matter|regardless|whatever|whichever|"
    r"however many|however deep|only|exactly|at most|at least|must not|cannot|can not|arbitrary|"
    r"arbitrarily|unlimited|unbounded|neither|no other|without exception)\b", re.I)
PRESERVE = re.compile(
    r"\b(keeps?|kept|still|continues?|remains?|remained|unchanged|untouched|unaffected|existing|"
    r"as before|as today|preserv\w+|backward\w*|compatib\w+|no longer|previously|retains?|retained|"
    r"stays?|only adds?|stands?)\b", re.I)


def split_sentences(text):
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    spans = []

    def keep(m):
        spans.append(m.group(0))
        return "\x00%d\x00" % (len(spans) - 1)

    text = re.sub(r"`[^`\n]*`", keep, text)
    for a in ABBR:
        text = text.replace(a, a.replace(".", "\x01"))
    text = re.sub(r"(?<=\w)\.(?=\w)", "\x01", text)
    units = []
    for para in re.split(r"\n\s*\n", text):
        cur = []
        for ln in para.split("\n"):
            if re.match(r"\s*#{1,6}\s", ln):
                if cur:
                    units.append(" ".join(cur))
                    cur = []
                continue
            m = re.match(r"\s*(?:[-*+]|\d+[.)])\s+(.*)", ln)
            if m:
                if cur:
                    units.append(" ".join(cur))
                cur = [m.group(1).strip()]
            else:
                cur.append(ln.strip())
        if cur:
            units.append(" ".join(cur))
    out = []
    for u in units:
        for s in re.split(r"(?<=[.!?])\s+(?=[A-Z0-9\x00\"'(\[])", u):
            s = s.replace("\x01", ".")
            s = re.sub(r"\x00(\d+)\x00", lambda m: spans[int(m.group(1))], s)
            s = re.sub(r"\s+", " ", s).strip()
            if len(s.split()) >= 3:
                out.append(s)
    return out


def sid_of(sentence):
    norm = re.sub(r"\s+", " ", sentence.lower()).strip().rstrip(".!?;:")
    return hashlib.sha256(norm.encode("utf-8")).hexdigest()[:8]


def kind_of(sentence):
    bare = re.sub(r"`[^`]*`", " ", sentence)
    k = []
    if UNIVERSAL.search(bare):
        k.append("universal")
    if PRESERVE.search(bare):
        k.append("preservation")
    return ",".join(k) if k else "explicit"


def sentences_of(desc_path):
    t = read_text(desc_path)
    if t is None:
        return None
    seen, out = set(), []
    for s in split_sentences(t):
        sid = sid_of(s)
        if sid in seen:
            continue
        seen.add(sid)
        out.append((sid, kind_of(s), s))
    return out


def cmd_sentences(a):
    ss = sentences_of(a.desc)
    if ss is None:
        print("no such file: %s" % a.desc, file=sys.stderr)
        return 2
    lines = ["# sid\tkind\tsentence"] + ["%s\t%s\t%s" % x for x in ss]
    if a.out:
        for sid, _, text in ss:
            history_add(os.path.join(os.path.dirname(a.out) or ".", "sentences.history.tsv"), sid, text)
        os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
        with open(a.out, "w") as f:
            f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    nu = sum(1 for x in ss if "universal" in x[1])
    npv = sum(1 for x in ss if "preservation" in x[1])
    print("%d sentences: %d universal, %d preservation. Each needs its twelve cells in fp/grid.tsv." %
          (len(ss), nu, npv), file=sys.stderr)
    return 0


# ------------------------------------------------------------------ grid --

def added_lines(patch_path):
    t = read_text(patch_path)
    if t is None:
        return None
    return "\n".join(ln[1:] for ln in t.split("\n") if ln.startswith("+") and not ln.startswith("+++"))


FILLER = re.compile(r"^(n/?a|none|not applicable|not relevant|no|-+|nil|\.+|todo|tbd)\.?$", re.I)


def upstream_lookup(repo):
    """-> f(name) -> bool : the name stands in a tracked file of the clone; None when there is no clone"""
    if not repo or not os.path.isdir(os.path.join(repo, ".git")) and not os.path.isfile(os.path.join(repo, ".git")):
        return None

    def f(name):
        base = name.split("/")[0].split("::")[-1].split("[")[0]
        if len(base) < 3:
            return False
        r = git(repo, "grep", "-q", "-w", "-F", "-e", base, "HEAD")      # the pin, not the working tree
        return r.returncode == 0
    return f


def check_grid(desc, grid, tests, repo=None):
    """-> (errors, notes)"""
    upstream = upstream_lookup(repo)
    errs, notes = [], []
    ss = sentences_of(desc)
    if ss is None:
        return ["missing %s" % desc], notes
    if not ss:
        return ["%s holds no sentence" % desc], notes
    _, rows = tsv_rows(grid)
    if rows is None:
        return ["missing %s - run `olympus.sh sentences`, then write one row per sentence per axis "
                "(sid, axis, test|na|narrowed, evidence)" % grid], notes
    added = added_lines(tests) or ""
    cells, stale = {}, 0
    known = {s[0] for s in ss}
    for r in rows:
        if len(r) < 4:
            errs.append("grid row with fewer than 4 columns: %s" % "\t".join(r)[:120])
            continue
        sid, ax, st, ev = r[0].strip(), axis_name(r[1]), r[2].strip().lower(), r[3].strip()
        if sid not in known:
            stale += 1
            continue
        if ax not in AXES:
            errs.append("%s: unknown axis '%s'" % (sid, r[1]))
            continue
        if st not in ("test", "na", "narrowed"):
            errs.append("%s/%s: status '%s' is not test|na|narrowed" % (sid, ax, r[2]))
            continue
        if (sid, ax) in cells and cells[(sid, ax)] != (st, ev):
            errs.append("%s/%s: two rows for one cell (%s | %s) - one cell, one row" % (sid, ax, cells[(sid, ax)][0], st))
        cells[(sid, ax)] = (st, ev)
    if stale:
        notes.append("%d grid row(s) name a sentence no longer in the description (ignored)" % stale)
    total = na = 0
    for sid, kind, text in ss:
        short = text[:70]
        missing = [x for x in AXES if (sid, x) not in cells]
        if missing:
            errs.append("%s [%s] \"%s\": no cell for %s" % (sid, kind, short, ", ".join(missing)))
        has_test = has_gen = False
        for ax in AXES:
            c = cells.get((sid, ax))
            if not c:
                continue
            total += 1
            st, ev = c
            if st == "na":
                na += 1
                if FILLER.match(ev) or len(ev.split()) < 3:
                    errs.append("%s/%s: `na` needs the reason the axis cannot reach the sentence, got \"%s\"" % (sid, ax, ev[:40]))
            elif st == "narrowed":
                if len(ev.split()) < 3:
                    errs.append("%s/%s: `narrowed` needs the note of what the sentence was narrowed to" % (sid, ax))
            else:
                has_test = True
                names = [x.strip() for x in ev.split(",") if x.strip()]
                if not names:
                    errs.append("%s/%s: `test` with no test name" % (sid, ax))
                for n in names:
                    if n.startswith("upstream:"):
                        u = n[len("upstream:"):].strip()
                        if not u:
                            errs.append("%s/%s: `upstream:` names no test" % (sid, ax))
                        elif upstream is not None and not upstream(u):
                            errs.append("%s/%s: upstream test `%s` is not in the repository at the pin" % (sid, ax, u))
                        continue
                    if n.startswith("gen:"):
                        body = n[len("gen:"):]
                        nm, _, cnt = body.rpartition(":")
                        if not nm.strip() or not cnt.isdigit() or int(cnt) < 2:
                            errs.append("%s/%s: `%s` must read gen:<test>:<instances>, a test name and instances >= 2" % (sid, ax, n))
                            continue
                        has_gen = True
                        n = nm.strip()
                    if not test_in(added, n):
                        errs.append("%s/%s: test `%s` is not in test.patch" % (sid, ax, n))
        if not missing:
            if not has_test:
                errs.append("%s \"%s\": no cell names a test - a sentence nothing tests is cut or tested" % (sid, short))
            if "universal" in kind and not has_gen:
                errs.append("%s [universal] \"%s\": no gen:<test>:<n> cell - a quantified sentence is pinned by a set of "
                            "instances, or narrowed to the instances the tests name" % (sid, short))
            if "preservation" in kind and cells.get((sid, "preservation"), ("na",))[0] == "na":
                errs.append("%s [preservation] \"%s\": the preservation cell cannot be `na`" % (sid, short))
            if has_test and cells.get((sid, "oracle"), ("na",))[0] == "na":
                errs.append("%s \"%s\": the oracle cell cannot be `na` - name the test whose assertion was audited" % (sid, short))
    if total:
        notes.append("grid: %d sentences, %d cells, %d na (%d%%)" % (len(ss), total, na, 100 * na // total))
        if na * 100 // total > 80:
            notes.append("more than 80%% of the cells read `na`: a grid that excuses itself found nothing")
    return errs, notes


def cmd_gridcheck(a):
    errs, notes = check_grid(a.desc, a.grid, a.tests, getattr(a, "repo", None))
    for n in notes:
        print("  " + n)
    for e in errs:
        print("  GRID  " + e)
    print("GRIDCHECK: %s" % ("FAIL (%d)" % len(errs) if errs else "ok"))
    return 1 if errs else 0


# ------------------------------------------------------------------ mutants --

OPS = [
    ("<=", "<"), (">=", ">"), ("==", "!="), ("!=", "=="), ("&&", "||"), ("||", "&&"),
    (" < ", " <= "), (" > ", " >= "),
    (" -lt ", " -le "), (" -le ", " -lt "), (" -gt ", " -ge "), (" -ge ", " -gt "), (" -eq ", " -ne "), (" -ne ", " -eq "),
    (" + ", " - "), (" - ", " + "), (" * ", " + "), (" / ", " * "), (" % ", " / "),
    ("+= ", "-= "), ("-= ", "+= "),
]
WORD_OPS = [("true", "false"), ("false", "true"), ("True", "False"), ("False", "True")]
PY_OPS = [(" and ", " or "), (" or ", " and "), (" not ", " "), (" is None", " is not None"), (" is not None", " is None")]
NUM = re.compile(r"(?<![\w.\"'$])(\d{1,7})(?![\w.\"'])")
CALL_STMT = re.compile(r"^\s*[\w.\[\]\"']+\(.*\)\s*;?\s*$")
SKIP_LINE = re.compile(r"^\s*(//|#|/\*|\*|import\b|from\b.*\bimport\b|package\b|use\b|\"\"\"|'''|$)")
TEST_PATH = re.compile(r"(^|/)(tests?|testdata|__tests__|spec|fixtures?)(/|$)|_test\.go$|(^|/)test_[^/]*\.py$|[._]test\.[jt]sx?$|[._]spec\.[jt]sx?$", re.I)


DOC_PATH = re.compile(r"\.(md|rst|txt|adoc|markdown)$|(^|/)(docs?|documentation|examples?)/|(^|/)(CHANGELOG|README|LICENSE)", re.I)


def parse_patch(text):
    """-> [(path, header_lines, [hunk_lines...])]"""
    files, cur = [], None
    for ln in text.split("\n"):
        if ln.startswith("diff --git "):
            cur = {"head": [ln], "hunks": [], "path": None}
            files.append(cur)
            continue
        if cur is None:
            continue
        if ln.startswith("@@"):
            cur["hunks"].append([ln])
        elif cur["hunks"]:
            cur["hunks"][-1].append(ln)
        else:
            cur["head"].append(ln)
            if ln.startswith("+++ b/"):
                cur["path"] = ln[6:].strip()
    return files


def added_with_lineno(hunk):
    m = re.match(r"@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@", hunk[0])
    if not m:
        return []
    n, out = int(m.group(1)), []
    for ln in hunk[1:]:
        if ln.startswith("+"):
            out.append((n, ln[1:]))
            n += 1
        elif ln.startswith("-") or ln.startswith("\\"):
            continue
        else:
            n += 1
    return out


def line_mutations(path, text):
    if SKIP_LINE.match(text):
        return []
    out, ops = [], list(OPS)
    if path.endswith(".py"):
        ops += PY_OPS
    for a, b in ops:
        start = 0
        k = 0
        while True:
            i = text.find(a, start)
            if i < 0 or k >= 4:
                break
            out.append(("op", text[:i] + b + text[i + len(a):], "%s -> %s (#%d)" % (a.strip(), b.strip(), k + 1)))
            start = i + len(a)
            k += 1
    for a, b in WORD_OPS:
        m = re.search(r"(?<![\w\"'])" + a + r"(?![\w\"'])", text)
        if m:
            out.append(("op", text[:m.start()] + b + text[m.end():], "%s -> %s" % (a, b)))
    for k, m in enumerate(NUM.finditer(text)):
        if k >= 4:
            break
        v = int(m.group(1))
        out.append(("const", text[:m.start()] + str(v + 1) + text[m.end():], "%d -> %d (#%d)" % (v, v + 1, k + 1)))
    if CALL_STMT.match(text) and "=" not in text.split("(")[0]:
        out.append(("drop", None, "statement removed"))
    if re.match(r"^\s*(continue|break)\s*;?\s*$", text):
        out.append(("drop", None, "%s removed" % text.strip()))
    return out


def git(cwd, *args, **kw):
    return subprocess.run(["git", "-C", cwd] + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE, **kw)


def cmd_mutgen(a):
    sol = read_text(a.solution)
    if sol is None:
        print("no such file: %s" % a.solution, file=sys.stderr)
        return 2
    files = [f for f in parse_patch(sol) if f["path"] and not TEST_PATH.search(f["path"]) and not DOC_PATH.search(f["path"])]
    if not files:
        print("solution.patch touches no production file", file=sys.stderr)
        return 2
    # hand mutants (`olympus.sh mutadd`) survive a regeneration: their rows are re-appended and
    # their patch files are left alone
    hand = []
    _, old = tsv_rows(os.path.join(a.out, "index.tsv"))
    for r in old or []:
        r = [x.strip() for x in (r + [""] * 5)[:5]]
        if r[1] == "hand" and r[0] and os.path.isfile(os.path.join(a.out, r[0] + ".patch")):
            hand.append(r)
    keep = {r[0] + ".patch" for r in hand}
    if os.path.isdir(a.out):
        for n in os.listdir(a.out):
            if (re.match(r"m[0-9a-f]+\.patch$", n) and n not in keep) or n == "index.tsv":
                os.remove(os.path.join(a.out, n))
    os.makedirs(a.out, exist_ok=True)
    wt = tempfile.mkdtemp(prefix="mutgen.")
    os.rmdir(wt)
    r = git(a.repo, "worktree", "add", "-q", "--detach", wt, a.pin)
    if r.returncode != 0:
        print("cannot create a worktree at %s: %s" % (a.pin, r.stderr.decode()[:200]), file=sys.stderr)
        return 2
    muts = []
    try:
        r = git(wt, "apply", "--whitespace=nowarn", os.path.abspath(a.solution))
        if r.returncode != 0:
            print("solution.patch does not apply at the pin: %s" % r.stderr.decode()[:200], file=sys.stderr)
            return 2
        git(wt, "add", "-A")
        # class H: one hunk of the reference left out
        hunks = []
        for fi, f in enumerate(files):
            for hi in range(len(f["hunks"])):
                hunks.append((fi, hi))
        for fi, hi in hunks:
            if sum(len(f["hunks"]) for f in files) < 2:
                break
            parts = []
            for fj, f in enumerate(parse_patch(sol)):
                if not f["path"]:
                    continue
                hs = f["hunks"]
                if f["path"] == files[fi]["path"]:
                    hs = [h for k, h in enumerate(hs) if k != hi]
                    if not hs:
                        continue
                parts.append("\n".join(f["head"] + [ln for h in hs for ln in h]))
            txt = "\n".join(parts)
            if not txt.endswith("\n"):
                txt += "\n"
            first = files[fi]["hunks"][hi][0]
            muts.append(("hunk", files[fi]["path"], first.split("@@")[1].strip(), "hunk left out", txt))
        # classes op / const / drop: one added line of the reference changed
        line_m = []
        for f in files:
            for h in f["hunks"]:
                for n, text in added_with_lineno(h):
                    for kind, new, what in line_mutations(f["path"], text):
                        line_m.append((kind, f["path"], n, text, new, what))
        # deterministic spread: operators and constants first, round-robin over files
        order = {"op": 0, "const": 1, "drop": 2}
        line_m.sort(key=lambda m: (order[m[0]], hashlib.sha256(("%s:%d:%s" % (m[1], m[2], m[5])).encode()).hexdigest()))
        possible = len(muts) + len(line_m)
        if a.max > 0:
            keep_h = min(len(muts), max(1, a.max // 3))
            muts = muts[:keep_h]
            line_m = line_m[:max(0, a.max - keep_h)]
        for kind, path, n, text, new, what in line_m:
            fp = os.path.join(wt, path)
            try:
                with open(fp, encoding="utf-8", errors="surrogateescape") as fh:
                    lines = fh.read().split("\n")
            except OSError:
                continue
            if n - 1 >= len(lines) or lines[n - 1] != text:
                continue
            saved = list(lines)
            if new is None:
                del lines[n - 1]
            else:
                lines[n - 1] = new
            with open(fp, "w", encoding="utf-8", errors="surrogateescape") as fh:
                fh.write("\n".join(lines))
            d = git(wt, "diff", "--binary", a.pin, "--", ".")
            with open(fp, "w", encoding="utf-8", errors="surrogateescape") as fh:
                fh.write("\n".join(saved))
            if d.returncode == 0 and d.stdout:
                muts.append((kind, path, str(n), "%s  ::  %s" % (what, text.strip()[:90]), d.stdout.decode("utf-8", "surrogateescape")))
    finally:
        git(a.repo, "worktree", "remove", "--force", wt)
        git(a.repo, "worktree", "prune")
        shutil.rmtree(wt, ignore_errors=True)
    rows = ["# possible %d" % (possible + len(hand)), "# mid\tkind\tfile\tline\twhat"]
    used = {r[0] for r in hand}
    for kind, path, n, what, txt in muts:
        # the id is the mutation's content, not its position: it survives a change elsewhere in the
        # reference, so a ledger row keeps naming the same mutant
        mid = "m" + hashlib.sha256(("%s|%s|%s" % (kind, path, what)).encode()).hexdigest()[:6]
        while mid in used:
            mid = "m" + hashlib.sha256(mid.encode()).hexdigest()[:6]
        used.add(mid)
        with open(os.path.join(a.out, mid + ".patch"), "w", encoding="utf-8", errors="surrogateescape") as fh:
            fh.write(txt)
        rows.append("\t".join([mid, kind, path, n, what.replace("\t", " ")]))
    for r in hand:
        rows.append("\t".join(r))
    with open(os.path.join(a.out, "index.tsv"), "w") as fh:
        fh.write("\n".join(rows) + "\n")
    print("%d mutant(s) of the reference written to %s (%d possible)%s" % (len(muts), a.out, possible, (", %d hand mutant(s) kept" % len(hand)) if hand else ""))
    return 0 if (muts or hand) else 3


def mutscan_rows(mutscan):
    heads, rows = tsv_rows(mutscan)
    if rows is None:
        return None, None
    out = []
    for r in rows:
        r = [x.strip() for x in (r + [""] * 8)[:8]]
        out.append({"mid": r[0], "kind": r[1], "file": r[2], "line": r[3], "what": r[4], "result": r[5], "failing": r[6], "messages": r[7]})
    return heads, out


def check_mutscan(mutscan, solution, tests, ledger_rows):
    errs, notes = [], []
    heads, rows = mutscan_rows(mutscan)
    if rows is None:
        return ["missing %s - run `olympus.sh mutscan <PIN>`" % mutscan], notes
    h = header_of(heads)
    if h("solution") != sha16_file(solution) or h("test.patch") != sha16_file(tests):
        return ["%s was scanned against other bytes (solution %s, test.patch %s; now %s, %s) - re-run `olympus.sh mutscan <PIN>`" % (
            mutscan, h("solution") or "?", h("test.patch") or "?", sha16_file(solution), sha16_file(tests))], notes
    if h("control") != "ok":
        return ["%s carries no `control ok`: the reference was not shown green before the mutants ran - re-run `olympus.sh mutscan <PIN>`" % mutscan], notes
    surv, killed, nobuild, other = [], 0, [], []
    for r in rows:
        if r["result"] == "SURVIVED":
            surv.append(r)
        elif r["result"].startswith("killed("):
            killed += 1
        elif r["result"].startswith("nobuild("):
            # 0 test cases: the mutant does not compile. A build error is not an assertion, so it
            # is not a kill; it is a mutant that never ran, and it does not count toward the floor
            nobuild.append(r)
        elif r["result"].startswith("invalid("):
            pass
        else:
            other.append(r)
    for r in other:
        errs.append("mutant %s has no readable result (\"%s\") - re-run the scan" % (r["mid"] or "?", r["result"][:30]))
    valid = killed + len(surv)
    poss = h("possible")
    # a mutant that does not build never ran: it is not in the floor either (a hand one is a finding
    # of its own - the author wrote a wrong design that does not compile)
    floor = min(max(int(poss) - len(nobuild), 0), MIN_MUTANTS) if poss.isdigit() else MIN_MUTANTS
    for r in nobuild:
        if r["kind"] == "hand":
            errs.append("hand mutant %s (%s) does not build: fix the patch (`olympus.sh mutadd` again) or delete its row from fp/mutants/index.tsv" % (r["mid"], r["what"][:50]))
    if valid < floor:
        errs.append("%s: %d mutant(s) ran to a result (killed or survived), the floor is %d of %s possible - `olympus.sh mutscan <PIN> --max 0`" % (
            mutscan, valid, floor, poss or "?"))
    notes.append("mutscan: %d mutants, %d killed, %d survived, %d did not build (not a kill, not counted), %d did not apply" % (
        len(rows), killed, len(surv), len(nobuild), len(rows) - valid - len(nobuild) - len(other)))
    if nobuild:
        notes.append("nobuild: " + ", ".join("%s (%s:%s %s)" % (r["mid"], r["file"], r["line"], r["what"][:40]) for r in nobuild[:6])
                     + (" ..." if len(nobuild) > 6 else "") + " - the bug each stands for is untested until a compiling hand mutant of it is scanned (`olympus.sh mutadd`)")
    for r in surv:
        tag = "mut:" + r["mid"]
        hit = [x for x in (ledger_rows or []) if len(x) > 5 and tag in tokens(x[5])]
        if not hit:
            errs.append("mutant %s SURVIVED (%s:%s %s) and no ledger row carries `%s` in its probe column" % (r["mid"], r["file"], r["line"], r["what"][:80], tag))
        elif all(x[1].strip() == "CLOSED" for x in hit):
            errs.append("mutant %s still survives the current suite; its ledger row reads CLOSED - the closing test does not kill it" % r["mid"])
    return errs, notes


def cmd_mutcheck(a):
    _, lrows = tsv_rows(a.ledger)
    errs, notes = check_mutscan(a.mutscan, a.solution, a.tests, lrows)
    for n in notes:
        print("  " + n)
    for e in errs:
        print("  MUT   " + e)
    print("MUTCHECK: %s" % ("FAIL (%d)" % len(errs) if errs else "ok"))
    return 1 if errs else 0


# ------------------------------------------------------------------ junit / probes --

def junit_cases(xml_path):
    import xml.etree.ElementTree as ET
    try:
        root = ET.parse(xml_path).getroot()
    except Exception:
        return None
    out = {}
    for c in root.iter("testcase"):
        name = c.get("name") or "?"
        st = "pass"
        if c.find("failure") is not None or c.find("error") is not None:
            st = "fail"
        elif c.find("skipped") is not None:
            st = "skip"
        for key in (name, "%s.%s" % (c.get("classname") or "", name)):
            if out.get(key) != "fail":
                out[key] = st
    return out


def cmd_junit(a):
    cs = junit_cases(a.xml)
    if cs is None:
        print("unreadable: %s" % a.xml, file=sys.stderr)
        return 2
    for k in sorted(cs):
        print("%s\t%s" % (k, cs[k]))
    return 0


def probe_map(path):
    """probes.tsv -> rows of (probe, judge, sid, axis, note)"""
    _, rows = tsv_rows(path)
    if rows is None:
        return None
    out = []
    for r in rows:
        r = (r + ["", "", "", "", ""])[:5]
        out.append((r[0].strip(), r[1].strip().upper(), r[2].strip(), axis_name(r[3]), r[4].strip()))
    return out


def results_sig(body, probes_sha, sol_sha, test_sha, patch_sha):
    return sha16_bytes(("\n".join(body) + "|" + "|".join([probes_sha, sol_sha, test_sha, patch_sha, SIG_SALT])).encode())


def lookup(cases, name):
    if cases is None:
        return "norun"
    if name in cases:
        return cases[name]
    hits = [v for k, v in cases.items() if k.endswith("." + name) or k.endswith("/" + name) or k == name]
    if hits:
        return "fail" if "fail" in hits else hits[0]
    return "absent"


def cmd_proberesults(a):
    maps = []
    for p in a.probes:
        m = probe_map(p)
        if m is None:
            print("no such probe map: %s" % p, file=sys.stderr)
            return 2
        maps += m
    names = []
    for m in maps:
        if m[0] and m[0] != "-" and m[0] not in names:
            names.append(m[0])
    pin, ref, cand = junit_cases(a.pin) if a.pin else None, junit_cases(a.ref), junit_cases(a.cand)
    if ref is None or cand is None:
        print("no report from the reference or the candidate tree", file=sys.stderr)
        return 2
    probe_keys = set(names)
    broken = sorted(k for k, v in ref.items() if v == "fail" and "." not in k[:1]
                    and not any(k == n or k.endswith("." + n) or k.endswith("/" + n) for n in probe_keys))
    broken = [k for k in broken if not any(k != o and o.endswith("." + k) for o in broken)]
    if broken:
        print("CONTROL: the reference fails %d test(s) of the suite itself on this tree (%s) - nothing here means anything until it is green" % (
            len(broken), ", ".join(broken[:5])))
        return 3
    body, div, reffail, absent = [], [], [], []
    for n in names:
        rp, rr, rc = lookup(pin, n), lookup(ref, n), lookup(cand, n)
        body.append("\t".join([n, rp, rr, rc]))
        if rr == "absent":
            absent.append(n)
        elif rr == "fail":
            reffail.append(n)
        elif rr == "pass" and rc != "pass":
            div.append((n, rp, rc))
    head = "# probe-run %s patch %s solution %s test.patch %s probes %s mode %s" % (
        datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%MZ"), a.patch_sha, a.solution_sha, a.test_sha, a.probes_sha, a.mode)
    sig = results_sig(body, a.probes_sha, a.solution_sha, a.test_sha, a.patch_sha)
    os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
    with open(a.out, "w") as f:
        f.write("\n".join([head, "# probe\tpin\treference\tcandidate"] + body + ["# sig " + sig]) + "\n")
    judges = sorted({m[1] for m in maps if m[1]})
    axes = sorted({str(AXES.index(m[3]) + 1) for m in maps if m[3] in AXES}, key=int)
    print("probes executed: %d   judges: %s   axes: %s" % (len(names) - len(absent), ",".join(judges) or "-", ",".join(axes) or "-"))
    for n in absent:
        print("  NOT RUN   %s   in no report of the reference tree: test.sh new did not select it" % n)
    for n in reffail:
        print("  REF-FAIL  %s   the reference fails its own probe: a reference defect or an unfair probe - a ledger row either way" % n)
    for n, rp, rc in div:
        print("  DIVERGES  %s   pin=%s reference=pass candidate=%s%s" % (n, rp, rc, "   (regression: the pin passes)" if rp == "pass" else ""))
    print("PANELROW\t%s\t%d\t%s\t%d\t%d\t%d" % (",".join(judges) or "-", len(names) - len(absent), ",".join(axes) or "-", len(div), len(reffail), len(absent)))
    return 0


def divergences_now(ws_fp, solution, tests):
    """every probe that diverges in a results.tsv run on the current bytes -> {name: [panel sha]}"""
    out = {}
    pdir = os.path.join(ws_fp, "panel")
    if not os.path.isdir(pdir):
        return out
    for d in sorted(os.listdir(pdir)):
        heads, rows = tsv_rows(os.path.join(pdir, d, "results.tsv"))
        if rows is None:
            continue
        h = header_of(heads)
        if h("solution") != sha16_file(solution) or h("test.patch") != sha16_file(tests):
            continue
        for r in rows:
            r = [x.strip() for x in (r + [""] * 4)[:4]]
            if r[2] == "pass" and r[3] != "pass":
                out.setdefault(r[0], []).append(d)
    return out


def check_panel(pdir, common, desc, solution, tests, patch, ledger_rows, need=("A", "B", "C"), label=""):
    errs, notes = [], []
    tag = label or os.path.basename(pdir.rstrip("/"))
    res = os.path.join(pdir, "results.tsv")
    heads, rows = tsv_rows(res)
    if rows is None:
        return ["%s: no %s - `olympus.sh probe-run <PIN> <patch>` writes it from an executed run" % (tag, res)], notes
    h = header_of(heads)
    sig = None
    for x in heads:
        m = re.match(r"# sig (\w+)", x)
        if m:
            sig = m.group(1)
    body = ["\t".join(r) for r in rows]
    if sig != results_sig(body, h("probes"), h("solution"), h("test.patch"), h("patch")):
        errs.append("%s: results.tsv does not carry the signature of the run that wrote it (edited by hand, or cut short) - re-run probe-run" % tag)
    if h("solution") != sha16_file(solution):
        errs.append("%s: probed against reference %s, solution.patch is now %s" % (tag, h("solution"), sha16_file(solution)))
    if h("test.patch") != sha16_file(tests):
        errs.append("%s: probed on test.patch %s, it is now %s" % (tag, h("test.patch"), sha16_file(tests)))
    if patch and h("patch") != sha16_file(patch):
        errs.append("%s: results are for patch %s, the subject is %s" % (tag, h("patch"), sha16_file(patch)))
    pfiles = [p for p in (os.path.join(common, "probes.patch") if common else None, os.path.join(pdir, "probes.patch")) if p and os.path.isfile(p)]
    cur = sha16_bytes("".join(sha16_file(p) for p in pfiles).encode()) if pfiles else "MISSING"
    if h("probes") != cur:
        errs.append("%s: the probe patches changed since the run (%s, now %s) - re-run probe-run" % (tag, h("probes"), cur))
    padded = "\n".join(added_lines(p) or "" for p in pfiles)
    suite = added_lines(tests) or ""
    maps = []
    for p in (os.path.join(common, "probes.tsv") if common else None, os.path.join(pdir, "probes.tsv")):
        if p and os.path.isfile(p):
            maps += probe_map(p) or []
    if not maps:
        errs.append("%s: no probes.tsv (probe, judge, sid, axis, note)" % tag)
        return errs, notes
    result = {}
    for r in rows:
        r = [x.strip() for x in (r + ["", "", ""])[:4]]
        result[r[0]] = r
    # a probe counts once, when it is a test the probe patches ADD, the reference ran it and passed it
    real, by_judge, real_axes, real_sids = set(), {}, set(), set()
    for m in maps:
        name = m[0]
        if not name or name == "-":
            if len(m[4].split()) < 3:
                errs.append("%s: a `-` row (judge %s, axis %s, sid %s) needs the reason in its note" % (tag, m[1], m[3] or "-", m[2] or "-"))
            continue
        r = result.get(name)
        if not r or r[2] in ("absent", "norun", ""):
            errs.append("%s: probe `%s` was never executed on the reference tree" % (tag, name))
            continue
        if not test_in(padded, name):
            if test_in(suite, name):
                errs.append("%s: `%s` is a test of the suite, not a probe: a probe is a test the probe patch adds" % (tag, name))
            else:
                errs.append("%s: probe `%s` is in no probe patch" % (tag, name))
            continue
        if r[2] == "skip":
            errs.append("%s: probe `%s` was skipped on the reference tree - a skipped probe probes nothing" % (tag, name))
            continue
        if r[2] != "pass":
            continue            # the reference fails it: a ledger row (below), not an executed probe
        real.add(name)
        by_judge.setdefault(m[1], set()).add(name)
        if m[3] in AXES:
            real_axes.add(m[3])
        if m[2] and m[2] != "-":
            real_sids.add(m[2])
    for j in need:
        if not by_judge.get(j):
            errs.append("%s: judge %s executed no probe (a probe is a test the probe patch adds and the reference passes)" % (tag, j))
    if len(real) < MIN_PROBES:
        errs.append("%s: %d distinct probes executed, the floor is %d" % (tag, len(real), MIN_PROBES))
    reasoned_axes = {m[3] for m in maps if (not m[0] or m[0] == "-") and m[3] in AXES and len(m[4].split()) >= 3}
    miss = [x for x in AXES if x not in real_axes and x not in reasoned_axes]
    if miss:
        errs.append("%s: no executed probe and no reasoned `-` row on axis %s" % (tag, ", ".join(miss)))
    if len(real_axes) < 4:
        errs.append("%s: executed probes stand on %d axis/axes; a panel that reasons away nine of twelve has not looked" % (tag, len(real_axes)))
    ss = sentences_of(desc) or []
    reasoned_sids = {m[2] for m in maps if (not m[0] or m[0] == "-") and m[1] in ("A", "C") and len(m[4].split()) >= 3}
    unc = [x for x in ss if x[0] not in real_sids and x[0] not in reasoned_sids]
    if unc:
        errs.append("%s: judges A and C have no executed probe and no reasoned row for %d sentence(s): %s" % (
            tag, len(unc), ", ".join("%s \"%s\"" % (x[0], x[2][:40]) for x in unc[:6])))
    named = set()
    for x in (ledger_rows or []):
        if len(x) > 5:
            named |= tokens(x[5])
    nd = 0
    listed = {m[0] for m in maps}
    for name, r in result.items():
        if name not in listed:
            continue
        if r[2] == "pass" and r[3] != "pass":
            nd += 1
            if name not in named:
                errs.append("%s: probe `%s` DIVERGES (reference pass, candidate %s) and no ledger row names it" % (tag, name, r[3] or "?"))
        elif r[2] == "fail" and name not in named:
            errs.append("%s: the reference FAILS probe `%s` and no ledger row names it" % (tag, name))
    notes.append("%s: %d distinct probes executed, judges %s, %d axes, %d divergence(s)" % (
        tag, len(real), ",".join(sorted(k for k in by_judge if by_judge[k])), len(real_axes), nd))
    return errs, notes


def cmd_panelcheck(a):
    _, lrows = tsv_rows(a.ledger)
    errs, notes = check_panel(a.dir, a.common, a.desc, a.solution, a.tests, a.patch, lrows,
                              need=tuple(a.need.split(",")) if a.need else ("A", "B", "C"))
    for n in notes:
        print("  " + n)
    for e in errs:
        print("  PANEL " + e)
    print("PANELCHECK: %s" % ("FAIL (%d)" % len(errs) if errs else "ok"))
    return 1 if errs else 0


# ------------------------------------------------------------------ replay files --

def replay_file(path, tests, solution=None, patch_dir=None):
    """A replay file the gate may trust -> dict(rows, why, scope, problems). None when it is missing.
    why == "" means usable: run on these bytes, the reference shown green first, the suite alone."""
    heads, rows = tsv_rows(path)
    if rows is None:
        return None
    h = header_of(heads)
    why = ""
    if h("test.patch") != sha16_file(tests):
        why = "replayed on another test.patch"
    elif solution and h("solution") != sha16_file(solution):
        why = "replayed against another solution.patch"
    elif h("control") != "ok":
        why = "the reference was not replayed first as the control (--no-control, or a replay older than the control rule)"
    elif h("probes") not in ("", "-"):
        why = "replayed with --probes: its failures are not the suite's"
    out, problems = {}, []
    for r in rows:
        r = [x.strip() for x in (r + ["-"] * 12)[:12]]
        out[r[0]] = {"run": r[0], "sha": r[1], "verdict": r[2], "apply": r[5], "total": r[6], "failed": r[7], "failing": r[10], "messages": r[11]}
    # a row that stands for the same patch as another is read through that other row
    by_sha = {}
    for k, v in out.items():
        if v["apply"] != "same-patch":
            by_sha.setdefault(v["sha"], v)
    for k, v in out.items():
        if v["apply"] == "same-patch":
            src = by_sha.get(v["sha"])
            if src:
                v.update(apply=src["apply"], total=src["total"], failed=src["failed"], failing=src["failing"], messages=src["messages"], same_as=src["run"])
            else:
                problems.append("%s: row `%s` says same-patch and no row carries that patch" % (path, k))
    if patch_dir and os.path.isdir(patch_dir):
        on_disk = {x[:-6]: os.path.join(patch_dir, x) for x in os.listdir(patch_dir) if x.endswith(".patch")}
        for k, v in out.items():
            f = on_disk.get(k)
            if f and sha16_file(f) != v["sha"]:
                problems.append("%s: %s.patch changed after the replay (row %s, file %s) - replay again" % (path, k, v["sha"], sha16_file(f)))
        for k in sorted(on_disk):
            if k not in out and os.path.getsize(on_disk[k]) > 0:
                problems.append("%s: %s.patch was never replayed - replay again" % (path, k))
    return {"rows": out, "why": why, "scope": h("scope") or "live", "problems": problems}


def production_lines(patch_path):
    """added code lines of a patch that land in production files (no tests, no docs)"""
    t = read_text(patch_path)
    if t is None:
        return set()
    out = set()
    for f in parse_patch(t):
        if not f["path"] or TEST_PATH.search(f["path"]) or DOC_PATH.search(f["path"]):
            continue
        for hk in f["hunks"]:
            for _, ln in added_with_lineno(hk):
                ln = re.sub(r"\s+", " ", ln).strip()
                if len(ln) >= 4 and not SKIP_LINE.match(ln):
                    out.add(ln)
    return out


def code_lines(patch_path):
    return production_lines(patch_path)


def failed_n(row):
    try:
        return int(row["failed"])
    except (ValueError, TypeError):
        return None


# ------------------------------------------------------------------ ledger --

def check_ledger(ledger, desc, tests, replays, solution=None, fpdir=None):
    """replays: [(path, patch_dir)] ; -> (errors, notes, rows)"""
    errs, notes = [], []
    heads, rows = tsv_rows(ledger)
    if rows is None:
        return ["missing %s - it exists from authoring on, header and zero rows when nothing was found" % ledger], notes, []
    ss = sentences_of(desc) or []
    sids = {x[0] for x in ss}
    fpdir = fpdir or os.path.dirname(ledger)
    seen_sids = set()
    for sid, _, text in ss:
        seen_sids = history_add(os.path.join(fpdir, "sentences.history.tsv"), sid, text)
    if not ss:
        seen_sids = history_add(os.path.join(fpdir, "sentences.history.tsv"), "")
    sol_seen = history_add(os.path.join(fpdir, "solution.history.tsv"), sha16_file(solution) if solution else "")
    added = added_lines(tests) or ""
    known = {}
    for path, pdir in replays:
        rf = replay_file(path, tests, solution, pdir)
        if rf:
            for k, v in rf["rows"].items():
                known.setdefault(k, (rf["why"], v, path))
    hay = "\n".join(read_text(x) or "" for x in (desc, tests, solution) if x)
    _, mrows = mutscan_rows(os.path.join(fpdir, "mutscan.tsv"))
    mh = header_of(tsv_rows(os.path.join(fpdir, "mutscan.tsv"))[0]) if mrows is not None else None
    mfresh = bool(mh) and mh("solution") == sha16_file(solution) and mh("test.patch") == sha16_file(tests) if solution else False
    muts = {m["mid"]: m for m in (mrows or [])}
    div = divergences_now(fpdir, solution, tests) if solution else {}
    byid = {}
    for r in rows:
        if len(r) >= 10:
            byid[r[0].strip()] = [x.strip() for x in r[:10]]
    counts = dict((x, 0) for x in STATUSES)

    def proven(lid, depth=0):
        """'' when the row's closure proves itself, else the reason it does not"""
        r = byid.get(lid)
        if not r:
            return "no such row"
        st, run, probe, clo = r[1], r[3], r[5], r[9]
        if st in ("WATCH", "UNFAIR"):
            return "" if len(clo.split()) >= 4 else "%s needs its measurement in the closure column (the command and what it printed)" % st
        if st != "CLOSED":
            return "it reads %s" % st
        kind, _, val = clo.partition(":")
        kind, val = kind.strip(), val.strip()
        if kind == "test" and val:
            names = [x.strip() for x in val.split(",") if x.strip()]
            for n in names:
                if not test_in(added, n):
                    return "test `%s` is not in test.patch" % n
            mids = [t[4:] for t in tokens(probe) if t.startswith("mut:")]
            if mids:
                if not mfresh:
                    return "the mutant scan is not on these bytes - `olympus.sh mutscan <PIN>`"
                for mid in mids:
                    m = muts.get(mid)
                    if not m:
                        return "mutant %s is not in the scan" % mid
                    if not m["result"].startswith("killed("):
                        return "mutant %s reads %s" % (mid, m["result"] or "?")
                    if not any(fails(m, n) for n in names):
                        return "mutant %s is killed, but not by `%s` (it fails: %s)" % (mid, val, m["failing"][:80])
                return ""
            if not run or run == "-":
                return ("a test closure is shown on a patch: write the wrong implementation the row names as fp/wrong/<name>.patch, "
                        "`olympus.sh replay-local <PIN> fp/wrong`, and put <name> in the run column")
            k = known.get(run)
            if not k:
                return "run `%s` is in no replay file (exact id) - replay it, so the closing test is shown red on that patch" % run
            why, row, path = k
            if why:
                return "%s: %s - replay again" % (path, why)
            if row["apply"] != "ok":
                return "patch %s does not replay (%s)" % (run, row["apply"])
            if not any(fails(row, n) for n in names):
                return "patch %s does not fail `%s` on the current suite (it fails: %s)" % (run, val, (row["failing"] or "-")[:80])
            return ""
        if kind == "cut" and val:
            if not re.match(r"^[0-9a-f]{8}$", val) or val not in seen_sids:
                return "cut:%s names no sentence this description ever held (ids come from `olympus.sh sentences`)" % val
            if val in sids:
                return "cut:%s - that sentence is still in the description" % val
            return ""
        if kind == "narrow" and ">" in val:
            old, new = [x.strip() for x in val.split(">", 1)]
            if not re.match(r"^[0-9a-f]{8}$", old) or old not in seen_sids:
                return "narrow:%s - the old id names no sentence this description ever held" % val
            if old in sids:
                return "narrow:%s - the old sentence is still in the description" % val
            if new not in sids:
                return "narrow:%s - the new sentence is not in the description" % val
            return ""
        if kind == "align" and val:
            if val != sha16_file(solution) and val not in sol_seen:
                return "align:%s is not a solution.patch this workspace has held" % val
            still = [t for t in tokens(probe) if t in div]
            if still:
                return "align: probe `%s` still diverges against the current reference" % still[0]
            if not tokens(probe):
                return "align: the row names no probe, so nothing shows the divergence is gone"
            return ""
        if kind == "relax" and val:
            # an alt (correct second design) failed a test that pinned the reference's design; the
            # test was relaxed: the alt patch now passes it on the current suite
            if not test_in(added, val):
                return "relax:%s - that test is not in test.patch (a test cut whole is cut:<sid> on its sentence)" % val
            k = known.get(run)
            if not k:
                return "relax:%s - run `%s` is in no replay file: `olympus.sh replay-local <PIN> fp/alt`" % (val, run)
            why, row, path = k
            if why:
                return "%s: %s - replay again" % (path, why)
            if row["apply"] != "ok":
                return "relax:%s - patch %s does not replay (%s)" % (val, run, row["apply"])
            if fails(row, val):
                return "relax:%s - patch %s still fails it (%s)" % (val, run, (row["messages"] or "-")[:100])
            return ""
        if kind == "sentence" and val:
            # the rule the alt broke is now stated: the alt is a wrong design by the description
            if not re.match(r"^[0-9a-f]{8}$", val) or val not in sids:
                return "sentence:%s names no sentence of the current description (ids: `olympus.sh sentences`)" % val
            return ""
        if kind == "build" and val:
            # a replayed run gave no report because its tree does not compile: read, not assumed
            if src_of(lid) != "harness":
                return "build: is a closure for a harness row only"
            k = known.get(run)
            if not k:
                return "build:%s - run `%s` is in no replay file" % (val[:40], run)
            why, row, path = k
            if row["apply"] == "ok":
                return "run %s now replays with a report (%s failed of %s): the build row is stale - delete it" % (run, row["failed"], row["total"])
            if row["apply"] not in ("harness", "no-report"):
                return "run %s does not apply (%s), it never reached the build" % (run, row["apply"])
            return "" if len(val.split()) >= 2 else "build: needs where it fails to compile (file and the error), not one word"
        if kind == "foreign" and val:
            # a finding pasted from another task: none of its terms occurs in this one
            terms = [t.strip() for t in val.split(",") if t.strip()]
            if not terms:
                return "foreign: needs the terms that were looked for, comma-separated"
            for t in terms:
                if t in hay:
                    return "foreign: `%s` occurs in this task's description, test.patch or solution.patch - the finding belongs here" % t
            return ""
        if kind == "dup" and val:
            if val == lid or depth > 8:
                return "dup: a row cannot stand for itself"
            t = byid.get(val)
            if not t:
                return "dup:%s - no such row" % val
            if t[9].startswith("dup:"):
                return "dup:%s points at another dup - point at the row that carries the proof" % val
            why = proven(val, depth + 1)
            return ("dup:%s - %s" % (val, why)) if why else ""
        return "CLOSED needs a proof in the closure column - test:<name> | cut:<sid> | narrow:<old>><new> | align:<solution sha16> | dup:<id> | relax:<test> | sentence:<sid> | build:<where> | foreign:<terms>; got \"%s\"" % clo[:40]

    def src_of(lid):
        r = byid.get(lid)
        return r[2] if r else ""

    for r in rows:
        if len(r) < 10:
            errs.append("ledger row %s has %d columns, 10 wanted" % (r[0], len(r)))
            continue
        lid, st, src, run, sent, probe = [x.strip() for x in r[:6]]
        if st not in STATUSES:
            errs.append("%s: status '%s' is not one of %s" % (lid, st, "|".join(STATUSES)))
            continue
        counts[st] += 1
        what = "%s [%s] run=%s  %s  ::  %s" % (lid, src, run, probe[:70], sent[:70])
        if st == "OPEN":
            errs.append("OPEN    " + what)
        elif st == "TRIAGE":
            errs.append("TRIAGE  " + what + "   <- measure it: build the wrong implementation, run the suite, then CLOSED / WATCH / UNFAIR / OPEN")
        elif st == "TRIAGE?":
            errs.append("TRIAGE? " + what + "   <- names nothing in this task: confirm it belongs (TRIAGE, then measure) or close it foreign:<the terms>")
        else:
            why = proven(lid)
            if why:
                errs.append("%s: %s" % (lid, why))
    # a replayed platform run that ran 0 tests is a bin of its own: the harness, or a tree that does
    # not build. It is never a solver failure until the log is read, so it is a row until it is
    for run, (why, row, path) in known.items():
        if why or row["apply"] != "harness" or not path.endswith(os.path.join("fp", "replay.tsv")):
            continue
        if not any(len(x) > 3 and x[2].strip() == "harness" and x[3].strip() == run for x in rows):
            errs.append("HARNESS run %s: 0 tests ran on replay (verdict there: %s). Not a solver failure until read: `olympus.sh replay <ID> <PIN> --runs %s --keep` "
                        "or --image; then a ledger row source=harness run=%s - TRIAGE until read, CLOSED build:<file: error> when the tree does not compile" % (
                            run[:14], row["verdict"], run[:12], run))
    notes.append("ledger: " + ", ".join("%d %s" % (counts[x], x) for x in STATUSES))
    return errs, notes, rows


def cmd_ledgercheck(a):
    errs, notes, _ = check_ledger(a.ledger, a.desc, a.tests, [(x, os.path.dirname(x)) for x in (a.replay or [])], getattr(a, "solution", None))
    for n in notes:
        print("  " + n)
    for e in errs:
        print("  LEDGER " + e)
    print("LEDGERCHECK: %s" % ("FAIL (%d)" % len(errs) if errs else "ok"))
    return 1 if errs else 0


def clean(s, n=400):
    return re.sub(r"\s+", " ", str(s or "")).strip()[:n] or "-"


IDENT = re.compile(r"\b[A-Za-z_][A-Za-z0-9_]*(?:[a-z][A-Z]|_[a-z0-9]|[a-z]\d)[A-Za-z0-9_]*\b")
STOP_IDENT = {"test_patch", "solution_patch", "false_positive", "false_acceptance", "wrong_impl", "failing_case"}


def terms_of(text):
    """what a finding quotes: backticked spans and identifiers (camelCase, snake_case, name1)"""
    text = text or ""
    out = []
    for m in re.finditer(r"`([^`\n]{3,80})`", text):
        t = m.group(1).strip()
        if t and t not in out:
            out.append(t)
    for m in IDENT.finditer(re.sub(r"`[^`\n]*`", " ", text)):
        t = m.group(0)
        if len(t) >= 5 and t.lower() not in STOP_IDENT and t not in out:
            out.append(t)
    return out


def belongs(terms, hay):
    """None when there is nothing to check; else the terms that occur nowhere in the task"""
    if not terms:
        return None
    return [t for t in terms if t not in hay and t.lower() not in hay.lower()]


def cmd_ledgersync(a):
    heads, rows = tsv_rows(a.ledger)
    existing = {r[0] for r in (rows or [])}
    new = []
    # the task's own text: a finding that names nothing in it was pasted from another task
    hay = "\n".join(read_text(x) or "" for x in (getattr(a, "desc", None), getattr(a, "tests", None), getattr(a, "solution", None)) if x)
    foreign = []

    def add(src, run, sentence, probe, status="TRIAGE", key=None):
        # key: a stable identity for a row whose text changes over time (a run's ruling gains "stale")
        lid = src[:2].upper() + hashlib.sha256((src + "|" + (key if key is not None else clean(sentence) + "|" + clean(probe))).encode()).hexdigest()[:8]
        if lid in existing:
            return
        existing.add(lid)
        if hay and status == "TRIAGE":
            terms = terms_of(clean(sentence, 1000) + " " + clean(probe, 1000))
            missing = belongs(terms, hay)
            if missing is not None and len(missing) == len(terms):
                status = "TRIAGE?"
                probe = clean(probe, 330) + " | not found in this task: " + ", ".join(terms[:5])
                foreign.append(lid)
        new.append("\t".join([lid, status, src, run or "-", clean(sentence), clean(probe), "-", "-", "-", "-"]))

    if a.snapshot:
        try:
            d = json.load(open(a.snapshot))
        except Exception:
            d = {}
        dc = (d.get("checks") or d).get("dynamicChecks") or {}

        def out(k):
            o = (dc.get(k) or {}).get("output")
            if isinstance(o, str):
                try:
                    o = json.loads(o)
                except Exception:
                    o = {}
            return o or {}

        vf = out("verifyFairness")
        for c in vf.get("coverageSuggestions") or []:
            if isinstance(c, dict):
                add("fairness", "-", c.get("requirement"), "%s | %s | %s" % (c.get("gapKind", "-"), c.get("sourceIfAdded", "-"), clean(c.get("suggestion"), 260)))
        for q in vf.get("requirements") or []:
            if isinstance(q, dict) and str(q.get("covered", "yes")).lower() not in ("yes", "true", "full"):
                add("fairness", "-", q.get("sourceQuote") or q.get("requirement"), "covered=%s | %s" % (q.get("covered"), clean(q.get("requirement"), 200)))
    flagged = []
    if a.fp:
        try:
            g = json.load(open(a.fp))
        except Exception:
            g = {}
        g = g if isinstance(g, dict) else {}
        rs = g.get("resultSummary") or (g.get("report") or {}).get("resultSummary") or []
        if isinstance(rs, dict):
            # the Trial QA report (an object since 2026-11-17): every graded run is classified, and
            # the adjudicator rules on every test a run failed. A wrong pass and an unfair fail are
            # both OPEN; a blocking finding is OPEN, any other finding TRIAGE; an unfair test OPEN.
            v4, rs = rs, []
            fn_runs = []
            for t in v4.get("trials") or []:
                if not isinstance(t, dict):
                    continue
                run = str(t.get("runId") or "-")
                cls = str(t.get("classification") or "")
                if cls == "FALSE_POSITIVE":
                    flagged.append(run)
                    add("trialqa-fp", run, t.get("reasoning") or t.get("error"), "wrong pass | %s" % clean(t.get("label"), 80), "OPEN")
                elif cls == "FALSE_NEGATIVE":
                    fn_runs.append(run)
                    add("trialqa-fn", run, t.get("reasoning") or t.get("error"), "unfair fail | %s" % clean(t.get("label"), 80), "OPEN")
            by_test = {}
            for fd in v4.get("findings") or []:
                if not isinstance(fd, dict):
                    continue
                loc = fd.get("location") if isinstance(fd.get("location"), dict) else {}
                where = "%s:%s%s" % (loc.get("path", "-"), loc.get("line", "-"), (" (%s)" % loc.get("symbol")) if loc.get("symbol") else "")
                runs_ = [str(x) for x in (fd.get("affectedRunIds") or [])]
                if fd.get("testId") and runs_:
                    by_test.setdefault(str(fd.get("testId")), runs_[0])
                add("trialqa", runs_[0] if runs_ else "-", fd.get("description"),
                    "%s | %s | %s | %s | test %s | change: %s | runs %s" % (
                        fd.get("owner", "-"), clean(fd.get("defectType") or fd.get("failureType"), 60).replace("_", " "), fd.get("severity", "-"), where,
                        fd.get("testId") or "-", clean(fd.get("requiredChange"), 160), ",".join(x[:12] for x in runs_) or "-"),
                    "OPEN" if fd.get("blocking") else "TRIAGE")
            for tr in v4.get("testRulings") or []:
                if isinstance(tr, dict) and tr.get("fair") is False:
                    tid = str(tr.get("testId") or "-")
                    add("trialqa-test", by_test.get(tid) or (fn_runs[0] if fn_runs else "-"), tr.get("alternative") or tr.get("assertion"),
                        "unfair test %s | asserts: %s | rejects: %s" % (tid, clean(tr.get("assertion"), 160), clean(tr.get("alternative"), 160)), "OPEN")
            # The shape the platform sends since late Nov 2026 (InvokeAI #10056): resultSummary = {summary,
            # authorReport: {blocking[], notBlocking[]}}, each item {severity, confidence, where, text[], fields[]};
            # no trials, findings or testRulings. The ruling on each run is runs[].verdict (--runs, below).
            ar = v4.get("authorReport") if isinstance(v4.get("authorReport"), dict) else None
            if ar is not None and not ((v4.get("trials") or []) or (v4.get("findings") or []) or (v4.get("testRulings") or [])):
                for key, status in (("blocking", "OPEN"), ("notBlocking", "TRIAGE")):
                    for it in ar.get(key) or []:
                        if not isinstance(it, dict):
                            continue
                        t = it.get("text")
                        sentence = " ".join(str(x) for x in t) if isinstance(t, list) else t
                        fl = " | ".join("%s: %s" % (fd.get("label", "-"), clean(fd.get("value"), 160)) for fd in (it.get("fields") or []) if isinstance(fd, dict))
                        add("trialqa", "-", sentence, "%s/%s | %s%s" % (it.get("severity", "-"), it.get("confidence", "-"), it.get("where", "-"), (" | " + fl) if fl else ""), status)
        # a list is the report of the check Trial QA replaced (an old problem): judges and adjudications
        for r in rs:
            if not isinstance(r, dict):
                continue
            run = str(r.get("runId") or "-")
            fs = str(r.get("finalSignal") or "")
            upheld = fs == "false_positive"
            if upheld:
                flagged.append(run)
            adj = r.get("adjudication") or {}
            pa = adj.get("panelAssessment") or {}
            said = set()
            for j in r.get("judges") or []:
                if not isinstance(j, dict):
                    continue
                if j.get("foundDiscriminator") or (j.get("nRequirementsFailed") or 0) > 0 or str(j.get("signal")) == "false_positive":
                    lab = str(j.get("label", "-"))
                    v = pa.get(lab) if isinstance(pa.get(lab), dict) else {}
                    said.add(lab)
                    fair = v.get("fairProbe")
                    add("fp-judge", run, "%s %s" % (clean(j.get("quickSummary"), 220), ("| adjudicator: " + clean(v.get("notes"), 160)) if v else ""),
                        "%s | tests: %s | fairness %s | fairProbe=%s" % (lab, ",".join(j.get("discriminatingTestNames") or []) or "-", j.get("fairness", "-"), fair),
                        "OPEN" if upheld and fair is not False else "TRIAGE")
            for k, v in pa.items():
                if k not in said and isinstance(v, dict) and v.get("discriminates"):
                    add("fp-note", run, v.get("notes"), "%s | fairProbe=%s" % (k, v.get("fairProbe")), "OPEN" if upheld and v.get("fairProbe") else "TRIAGE")
            if upheld:
                add("fp-note", run, adj.get("feedback") or adj.get("reasoning"), "adjudication | signal %s" % fs, "OPEN")
    # Trial QA's ruling on each run (runs view .runs[].verdict). Every run ever ruled a wrong pass is
    # flagged, stale or not: fp/flagged/ holds every patch ever ruled so, and pregate keeps each red.
    # A live ruling is OPEN; one on a stale run (an earlier round) is TRIAGE. The row's id is keyed on
    # the run and its verdict, so a ruling recorded live is not added again once a push stales its run.
    if getattr(a, "runs", None):
        try:
            rv = json.load(open(a.runs))
        except Exception:
            rv = {}
        for r in (rv.get("runs") or []) if isinstance(rv, dict) else []:
            if not isinstance(r, dict) or r.get("status") != "completed" or r.get("scratched"):
                continue
            o = r.get("output") if isinstance(r.get("output"), dict) else {}
            v = str(r.get("verdict") or o.get("verdict") or "")
            run, stale = str(r.get("id") or "-"), bool(r.get("stale"))
            lab = "%s%s" % (clean(r.get("label"), 80), " | stale" if stale else "")
            if v == "FAIL_FALSE_PASS":
                if run not in flagged:
                    flagged.append(run)
                add("trialqa-fp", run, o.get("summary") or "ruled a wrong pass by Trial QA", "wrong pass | " + lab, "TRIAGE" if stale else "OPEN", key="run|%s|%s" % (run, v))
            elif v == "FAIL_UNFAIR_TEST":
                add("trialqa-fn", run, o.get("summary") or "ruled an unfair fail by Trial QA", "unfair fail | " + lab, "TRIAGE" if stale else "OPEN", key="run|%s|%s" % (run, v))
    if rows is None:
        os.makedirs(os.path.dirname(a.ledger) or ".", exist_ok=True)
        with open(a.ledger, "w") as f:
            f.write(LEDGER_HEADER + "\n")
    if new:
        with open(a.ledger, "a") as f:
            f.write("\n".join(new) + "\n")
    print("ledger-sync: %d new row(s) in %s" % (len(new), a.ledger))
    for n in new:
        p = n.split("\t")
        print("  %-7s %s [%s] %s" % (p[1], p[0], p[2], p[5][:150]))
    if foreign:
        print("  %d row(s) read TRIAGE?: none of the names they quote occurs in Description.md, test.patch or solution.patch. "
              "A finding pasted from another task, or one in other words: confirm (TRIAGE) or close it foreign:<terms>" % len(foreign))
    for r in flagged:
        print("FLAGGED\t%s" % r)
    return 0


# ------------------------------------------------------------------ failmap --
# The unfair-fail half (2026-11-17). Trial QA reviews every graded run, the failing ones included,
# and rules on every test a run failed: fair when a sentence of the task grounds it, unfair when
# the test demands something the task never asks for. This is that review made first, from what is
# on disk: the runs view, the testLog cache olympus.sh keeps (fp/nearmiss.tsv: run, passed, total,
# missed, failing names) and the grid, which already says which sentence each test stands on.

def test_base(name):
    return (name or "").split("/")[0].split("::")[-1].split("[")[0].strip()


def same_test(cell, failed):
    """a grid cell's test name stands for a failing test of a log: literally, by its function
    (`TestX/case` -> TestX, `f.py::t[p]` -> t), or as the whole of a name the cache cut at 120"""
    a, b = (cell or "").strip(), (failed or "").strip()
    if not a or not b:
        return False
    if a == b or b.startswith(a + "/") or b.endswith("/" + a) or b.endswith("." + a) or b.endswith("::" + a):
        return True
    if len(b) >= 120 and a.startswith(b):
        return True
    ba, bb = test_base(a), test_base(b)
    return len(ba) >= 3 and ba == bb


def grid_tests(grid):
    """-> [(sid, test name)] for every `test` cell of the grid; None when there is no grid"""
    _, rows = tsv_rows(grid) if grid else (None, None)
    if rows is None:
        return None
    out = []
    for r in rows:
        if len(r) < 4 or r[2].strip().lower() != "test":
            continue
        for n in [x.strip() for x in r[3].split(",") if x.strip()]:
            if n.startswith("upstream:"):
                continue                # an upstream test is not one of the hidden tests
            if n.startswith("gen:"):
                n = n[len("gen:"):].rpartition(":")[0].strip()
            if n:
                out.append((r[0].strip(), n))
    return out


def failmap_data(runs_path, cache_path, grid=None, sentences=None, desc=None):
    """the live, unhinted, working runs that did not solve it, the tests each failed, and for every
    failed test the runs per codename and the sentence ids the grid grounds it in"""
    try:
        with open(runs_path) as f:
            view = json.load(f)
    except Exception as e:
        return {"error": "the runs file could not be read (%s): %s" % (runs_path, e)}
    runs = (view.get("runs") or []) if isinstance(view, dict) else view
    cache = {}
    for ln in (read_text(cache_path) or "").split("\n"):
        p = ln.split("\t")
        if len(p) >= 5 and p[0]:
            cache[p[0]] = p
    names3 = ("Orion", "Vega", "Nova")
    pool = [r for r in runs if isinstance(r, dict) and not r.get("stale") and not r.get("scratched") and not r.get("hinted")
            and r.get("status") == "completed" and r.get("verdict") and r.get("fault") not in ("infra", "cancelled")
            and r.get("taskAgentCodename") in names3]
    working = dict((k, sum(1 for r in pool if r.get("taskAgentCodename") == k)) for k in names3)
    rows, unread, tests = [], [], {}
    for r in pool:
        if r.get("fault") == "pass":
            continue
        rid, cn = str(r.get("id")), r.get("taskAgentCodename")
        c = cache.get(rid)
        missed = total = -1
        names = []
        if c:
            try:
                total, missed = int(c[2]), int(c[3])
            except ValueError:
                pass
            names = [] if c[4] in ("-", "") else [x for x in c[4].split(",") if x]
        whole = missed >= 0 and len(names) == missed
        rows.append({"run": rid, "codename": cn, "verdict": str(r.get("verdict") or "-"), "missed": missed, "total": total, "names": names, "whole": whole})
        if not whole:
            unread.append(rid)
        for n in names:
            tests.setdefault(n, dict((k, 0) for k in names3))[cn] += 1
    gt = grid_tests(grid)
    notes, sent = [], {}
    _, srows = tsv_rows(sentences) if sentences else (None, None)
    if srows is not None:
        sent = dict((x[0].strip(), x[2].strip() if len(x) > 2 else "") for x in srows if x)
    now = sentences_of(desc) if desc else None
    if now is not None:
        nowd = dict((sid, text) for sid, _, text in now)
        if srows is not None and set(nowd) != set(sent):
            notes.append("fp/sentences.tsv is not the description on disk (%d sentence id(s) differ): `olympus.sh sentences`. The description's own sentences are used here" % len(set(nowd) ^ set(sent)))
        sent = nowd
    out = []
    for name in sorted(tests, key=lambda n: (-sum(tests[n].values()), n)):
        hits, gone = set(), set()
        for sid, cell in (gt or []):
            if same_test(cell, name):
                (hits if (not sent or sid in sent) else gone).add(sid)
        out.append({"test": name, "counts": tests[name], "sids": sorted(hits), "gone": sorted(gone - hits)})
    return {"rows": rows, "tests": out, "working": working, "grid": gt is not None, "sent": sent, "unread": unread, "notes": notes}


def cmd_failmap(a):
    d = failmap_data(a.runs, a.cache, a.grid, a.sentences, a.desc)
    if d.get("error"):
        print("FAILMAP: " + d["error"])
        return 3
    rows, tests, names3 = d["rows"], d["tests"], ("Orion", "Vega", "Nova")
    if not rows:
        print("FAILMAP: nothing to map - no live, unhinted, working run that did not solve it on these bytes.")
        return 0
    print("every live working run that did not solve it, and the hidden tests it failed (cache %s; --fresh refetches):" % a.cache)
    print("  %-6s %-14s %6s %6s  %-24s %s" % ("CODE", "RUN", "FAILED", "OF", "VERDICT", "failing tests"))
    order = dict((k, i) for i, k in enumerate(names3))
    for r in sorted(rows, key=lambda r: (order.get(r["codename"], 9), r["missed"] if r["missed"] >= 0 else 10 ** 6, r["run"])):
        print("  %-6s %-14s %6s %6s  %-24s %s%s" % (
            r["codename"], r["run"][:12], "?" if r["missed"] < 0 else r["missed"], "?" if r["total"] < 0 else r["total"], r["verdict"][:24],
            (",".join(r["names"]) if r["names"] else "-")[:300], "" if r["whole"] else "   <- not read whole"))
    w = d["working"]
    print("")
    print("per failed test: the runs of each codename that failed it (working: %s) and the sentence(s) that require it%s:" % (
        ", ".join("%s %d" % (k, w[k]) for k in names3), " (fp/grid.tsv -> the description)" if d["grid"] else ""))
    ung = 0
    for t in tests:
        cnt = "  ".join("%s %d" % (k, t["counts"][k]) for k in names3)
        if not d["grid"]:
            ground = "(no grid)"
        elif t["sids"]:
            ground = "; ".join("%s \"%s\"" % (sid, (d["sent"].get(sid) or "")[:70]) for sid in t["sids"])
        else:
            ung += 1
            ground = "UNGROUNDED" + ((" (its grid row names a sentence no longer in the description: %s)" % ", ".join(t["gone"])) if t["gone"] else "")
        print("  %-44s %s   %s" % (t["test"][:44], cnt, ground))
    for n in d["notes"]:
        print("  note: " + n)
    tail = ""
    if d["unread"]:
        tail = "; %d run(s) not read whole" % len(d["unread"])
        print("  WARNING: %d run(s) could not be read whole (no testLog count in the cache, an unknown log format, or failures outside the hidden tests): %s. "
              "olympus.sh platform runs artifact <ID> <run> --key evalResult (its quick_failure_summary names the run's first failed assertion in one line; a run can miss more) "
              "and --key testLog, then ground their failed tests by hand in handoff.md. Test names reach the testLog only when test.sh prints them: "
              "behind a runner that prints none of its own (Maven/surefire behind a tail, Gradle), print one `FAILED <fully.qualified.Class>::<method> - <message>` line per failing case" % (len(d["unread"]), ", ".join(x[:12] for x in d["unread"])))
    if not d["grid"]:
        print("FAILMAP: %d failed test(s) across %d run(s)%s; no fp/grid.tsv - the grounding has to be done by hand in handoff.md (each failed test -> the sentence of the description that requires it)." % (len(tests), len(rows), tail))
        return 2
    if ung:
        print("FAILMAP: %d failed test(s) across %d run(s)%s, %d UNGROUNDED - a test a run failed that no sentence of the description requires is what Trial QA rules an unfair fail." % (len(tests), len(rows), tail, ung))
        return 1
    print("FAILMAP: %d failed test(s) across %d run(s)%s, every one read is grounded in a sentence of the description." % (len(tests), len(rows), tail))
    return 0


# ------------------------------------------------------------------ alt / repeat --

def check_alt(adir, tests, solution, ledger_rows):
    """fp/alt/: at least one patch that differs from the reference by design and passes the suite"""
    errs, notes = [], []
    pf = sorted(x for x in os.listdir(adir) if x.endswith(".patch")) if os.path.isdir(adir) else []
    if not pf:
        return ["no second correct design: write one on another design than the reference (claim rows with a column instead of "
                "a lock, a table instead of a chain of ifs, iteration instead of recursion) as fp/alt/<name>.patch, then "
                "`olympus.sh replay-local <PIN> fp/alt`. A test it fails pins the design, not the promise"], notes
    rf = replay_file(os.path.join(adir, "replay.tsv"), tests, solution, adir)
    if rf is None or rf["why"]:
        return ["%d alt patch(es) and no usable replay (%s) - `olympus.sh replay-local <PIN> fp/alt`" % (
            len(pf), rf["why"] if rf else "never replayed")], notes
    errs += rf["problems"]
    ref = production_lines(solution)
    green = 0
    for x in pf:
        name = x[:-6]
        row = rf["rows"].get(name)
        if not row:
            continue                    # listed by rf["problems"]
        mine = production_lines(os.path.join(adir, x))
        if len(ref) >= COPY_LINES and len(ref & mine) * 10 >= len(ref | mine) * 8:
            errs.append("alt %s shares %d of %d production lines with solution.patch: the same design, it shows nothing" % (name, len(ref & mine), len(ref | mine)))
            continue
        f = failed_n(row)
        if row["apply"] != "ok":
            errs.append("alt %s does not replay (%s): it is not a second design until it runs" % (name, row["apply"]))
        elif f == 0:
            green += 1
            notes.append("alt %s passes %s/%s (shares %d of %d production lines with the reference)" % (name, row["total"], row["total"], len(ref & mine), len(ref | mine)))
        else:
            covered = [r for r in (ledger_rows or []) if len(r) > 9 and r[2].strip() == "alt" and r[3].strip() == name]
            for t in failing_of(row):
                mine_rows = [r for r in covered if t in tokens(r[5])]
                if not mine_rows:
                    errs.append("alt %s fails `%s` (%s): the test pins a design or the alt is wrong - a ledger row source=alt run=%s probe=%s, "
                                "closed relax:%s (the test now accepts it) or sentence:<sid> (the rule is stated; move the patch to fp/wrong)" % (
                                    name, t, (row["messages"] or "-")[:100], name, t, t))
    if not green:
        errs.append("no alt patch passes the current suite: the false-negative check has not passed on these bytes")
    notes.append("%d alt patch(es), %d green" % (len(pf), green))
    return errs, notes


def check_repeat(path, tests, solution):
    """fp/repeat.tsv on these bytes: MIN_REPEAT green reference runs with one total, the pin all red"""
    errs, notes = [], []
    heads, rows = tsv_rows(path)
    if rows is None:
        return ["missing %s - `olympus.sh repeat <PIN>` (five reference runs, the pin all red; --image adds starved, uid 4242, uid 0)" % path], notes
    h = header_of(heads)
    if h("test.patch") != sha16_file(tests) or h("solution") != sha16_file(solution):
        return ["%s was run on other bytes - `olympus.sh repeat <PIN>`" % path], notes
    refs, totals, bad = 0, set(), []
    for r in rows:
        r = [x.strip() for x in (r + ["-"] * 7)[:7]]
        label, want, apply_, total, failed = r[0], r[1], r[2], r[3], r[4]
        if apply_ != "ok":
            bad.append("%s: %s" % (label, apply_))
            continue
        if want == "green":
            if failed != "0":
                bad.append("%s: %s of %s failed (%s)" % (label, failed, total, r[6][:80]))
            if label.startswith("reference-"):
                refs += 1
                totals.add(total)
        elif want == "red" and (total == "0" or failed != total):
            bad.append("%s: %s of %s failed, every test should be red at the pin" % (label, failed, total))
    for b in bad:
        errs.append(b)
    if refs < MIN_REPEAT:
        errs.append("%d reference run(s), %d wanted - `olympus.sh repeat <PIN> --n %d`" % (refs, MIN_REPEAT, MIN_REPEAT))
    if len(totals) > 1:
        errs.append("the reference runs report different totals (%s): a test that sometimes does not exist" % ", ".join(sorted(totals)))
    labels = [x[0].strip() for x in rows]
    extra = [x for x in ("starved", "uid4242", "uid0") if x in labels]
    notes.append("%d reference run(s) %s, pin %s, mode %s%s" % (refs, "green" if not bad else "with findings", "red" if "pin-new" in labels and not any(b.startswith("pin-new") for b in bad) else "?",
                                                              h("mode") or "?", (", " + ", ".join(extra)) if extra else " (no starved / uid runs: --image)"))
    return errs, notes


# ------------------------------------------------------------------ the report --

def cmd_report(a):
    """the FP report from the files on disk, as markdown; nothing is claimed that no file holds"""
    ws = a.ws
    P = lambda *x: os.path.join(ws, *x)
    tests, sol = P("deliverables", "test.patch"), P("deliverables", "solution.patch")
    missing = []
    out = ["## FP report  (%s; test.patch %s, solution.patch %s)" % (datetime.datetime.utcnow().strftime("%Y-%m-%d %H:%MZ"), sha16_file(tests), sha16_file(sol)), ""]
    _, lrows = tsv_rows(P("fp", "ledger.tsv"))
    lrows = [[x.strip() for x in r[:10]] for r in (lrows or []) if len(r) >= 10]

    def cell(x, n=70):
        return re.sub(r"\s+", " ", str(x or "-")).replace("|", "\\|")[:n]

    # 1. mutants and wrong designs
    out += ["### Mutants and wrong designs", "", "| mutant or design | result | caught by | why |", "| --- | --- | --- | --- |"]
    mh, mrows = mutscan_rows(P("fp", "mutscan.tsv"))
    if mrows is None:
        missing.append("fp/mutscan.tsv (no mutant scan)")
    else:
        h = header_of(mh)
        stale = h("solution") != sha16_file(sol) or h("test.patch") != sha16_file(tests)
        if stale:
            missing.append("fp/mutscan.tsv is from other bytes")
        for m in mrows:
            res = m["result"]
            if res == "SURVIVED":
                rows_ = [r for r in lrows if ("mut:" + m["mid"]) in tokens(r[5])]
                eq = [r for r in rows_ if r[1] in ("WATCH", "UNFAIR")]
                verdict = ("EQUIVALENT (%s: %s)" % (eq[0][1], cell(eq[0][9], 60))) if eq else "SURVIVED"
                out.append("| %s %s %s:%s %s | %s | - | - |" % (m["mid"], m["kind"], m["file"], m["line"], cell(m["what"], 50), verdict))
            elif res.startswith("killed("):
                names = failing_of(m)
                first = names[0] if names else "-"
                why = "-"
                for part in (m.get("messages") or "").split(" ; "):
                    if part.startswith(first + "="):
                        why = part[len(first) + 1:]
                        break
                out.append("| %s %s %s:%s %s | CAUGHT (%s) | %s%s | %s |" % (m["mid"], m["kind"], m["file"], m["line"], cell(m["what"], 50), res[7:-1], cell(first, 50), (" +%d" % (len(names) - 1)) if len(names) > 1 else "", cell(why, 90)))
            elif res.startswith("nobuild("):
                out.append("| %s %s %s:%s %s | NOBUILD (not a kill) | - | does not compile |" % (m["mid"], m["kind"], m["file"], m["line"], cell(m["what"], 50)))
            else:
                out.append("| %s %s %s:%s %s | %s | - | - |" % (m["mid"], m["kind"], m["file"], m["line"], cell(m["what"], 50), cell(res, 30)))
    wr = replay_file(P("fp", "wrong", "replay.tsv"), tests, sol, P("fp", "wrong"))
    if wr is None:
        missing.append("fp/wrong/replay.tsv (no complete wrong design replayed)")
    else:
        if wr["why"]:
            missing.append("fp/wrong/replay.tsv: " + wr["why"])
        for k, row in sorted(wr["rows"].items()):
            f = failed_n(row)
            if row["apply"] != "ok":
                out.append("| wrong design %s | %s | - | - |" % (cell(k, 40), "NOBUILD" if row["apply"] in ("no-report", "harness") else cell(row["apply"], 20)))
            elif f == 0:
                out.append("| wrong design %s | SURVIVED | - | the suite accepts it |" % cell(k, 40))
            else:
                names = failing_of(row)
                out.append("| wrong design %s | CAUGHT (%s/%s) | %s%s | %s |" % (cell(k, 40), row["failed"], row["total"], cell(names[0] if names else "-", 50),
                                                                           (" +%d" % (len(names) - 1)) if len(names) > 1 else "", cell((row["messages"] or "-").split(" ; ")[0].split("=", 1)[-1], 90)))
    out.append("")

    # 2. the correct second design
    out += ["### The correct second design (fp/alt/)", ""]
    ar = replay_file(P("fp", "alt", "replay.tsv"), tests, sol, P("fp", "alt"))
    if ar is None:
        missing.append("fp/alt/replay.tsv (no correct second design replayed)")
        out.append("not verified: no alt patch replayed on these bytes")
    else:
        if ar["why"]:
            missing.append("fp/alt/replay.tsv: " + ar["why"])
        for k, row in sorted(ar["rows"].items()):
            f = failed_n(row)
            if row["apply"] != "ok":
                out.append("- %s: does not replay (%s)" % (k, row["apply"]))
            elif f == 0:
                out.append("- %s: passes %s/%s" % (k, row["total"], row["total"]))
            else:
                out.append("- %s: fails %s of %s - %s (%s)" % (k, row["failed"], row["total"], cell(row["failing"], 120), cell(row["messages"], 160)))
    out.append("")

    # 3. replays and the projection
    out += ["### Replays of the platform's runs (fp/replay.tsv)", ""]
    rr = replay_file(P("fp", "replay.tsv"), tests, sol, P("fp", "patches"))
    if rr is None:
        missing.append("fp/replay.tsv (no platform run replayed)")
        out.append("not verified: no run replayed on these bytes")
    else:
        if rr["why"]:
            missing.append("fp/replay.tsv: " + rr["why"])
        out += ["| run | there | here | failing | why |", "| --- | --- | --- | --- | --- |"]
        n_ok = n_pass = n_h = 0
        seen = set()
        for k, row in rr["rows"].items():
            if row.get("same_as"):
                here = "same patch as %s" % row["same_as"][:12]
            elif row["apply"] == "harness":
                here = "HARNESS (0 tests ran)"
            elif row["apply"] != "ok":
                here = row["apply"]
            else:
                here = "pass" if failed_n(row) == 0 else "fails %s/%s" % (row["failed"], row["total"])
            out.append("| %s | %s | %s | %s | %s |" % (k[:14], cell(row["verdict"], 24), here, cell(row["failing"], 60), cell((row.get("messages") or "-"), 80)))
            if row["sha"] in seen:
                continue
            seen.add(row["sha"])
            if row["apply"] == "harness":
                n_h += 1
            elif row["apply"] == "ok":
                n_ok += 1
                if failed_n(row) == 0:
                    n_pass += 1
        out.append("")
        out.append("projected pass rate on these bytes: %d of %d distinct patches that ran (%s); %d harness row(s) left out" % (
            n_pass, n_ok, ("%.0f%%" % (100.0 * n_pass / n_ok)) if n_ok else "nothing ran", n_h))
    sr = replay_file(P("fp", "solvers", "replay.tsv"), tests, sol, P("fp", "solvers"))
    if sr is not None and not sr["why"]:
        ok_ = [r for r in sr["rows"].values() if r["apply"] == "ok"]
        out.append("local cohort (fp/solvers/): %d replayed, %d pass" % (len(ok_), sum(1 for r in ok_ if failed_n(r) == 0)))
    out.append("")

    # 4. determinism and the harness
    out += ["### Determinism and the harness (fp/repeat.tsv)", ""]
    rh, rrows = tsv_rows(P("fp", "repeat.tsv"))
    if rrows is None:
        missing.append("fp/repeat.tsv (no repeat run)")
        out.append("not verified: no repeat run on these bytes")
    else:
        h = header_of(rh)
        if h("test.patch") != sha16_file(tests) or h("solution") != sha16_file(sol):
            missing.append("fp/repeat.tsv is from other bytes")
        out += ["| run | wanted | result |", "| --- | --- | --- |"]
        for r in rrows:
            r = [x.strip() for x in (r + ["-"] * 7)[:7]]
            out.append("| %s | %s | %s %s/%s failed%s |" % (r[0], r[1], r[2], r[4], r[3], (" - " + cell(r[6], 80)) if r[4] not in ("0", "-") and r[1] == "green" else ""))
        out.append("")
        out.append("mode %s; starved / uid runs: %s" % (h("mode") or "?", ", ".join(x[0].strip() for x in rrows if x[0].strip() in ("starved", "uid4242", "uid0")) or "none (host mode)"))
    out.append("")

    # 5. closures
    out += ["### Ledger (fp/ledger.tsv)", ""]
    if not lrows and tsv_rows(P("fp", "ledger.tsv"))[1] is None:
        missing.append("fp/ledger.tsv")
    counts = {}
    for r in lrows:
        counts[r[1]] = counts.get(r[1], 0) + 1
    out.append(", ".join("%d %s" % (counts[k], k) for k in sorted(counts)) or "no rows")
    out.append("")
    closed = [r for r in lrows if r[1] in ("CLOSED", "WATCH", "UNFAIR")]
    if closed:
        out += ["| row | source | run | what | closure |", "| --- | --- | --- | --- | --- |"]
        for r in closed:
            out.append("| %s %s | %s | %s | %s | %s |" % (r[0], r[1], r[2], cell(r[3], 14), cell(r[5], 70), cell(r[9], 90)))
        out.append("")
    openish = [r for r in lrows if r[1] in ("OPEN", "TRIAGE", "TRIAGE?")]
    if openish:
        out.append("still open: " + "; ".join("%s %s [%s] %s" % (r[0], r[1], r[2], cell(r[5], 60)) for r in openish))
        out.append("")

    out += ["### Not verified", ""]
    out += ["- " + m for m in missing] or ["- nothing: every section above is read from a file written by a command on these bytes"]
    print("\n".join(out))
    return 0


# ------------------------------------------------------------------ the gate --

def cmd_gate(a):
    ws = a.ws
    P = lambda *x: os.path.join(ws, *x)
    desc, tests, sol = P("deliverables", "Description.md"), P("deliverables", "test.patch"), P("deliverables", "solution.patch")
    ledger, common = P("fp", "ledger.tsv"), P("fp", "panel", "common")
    bad = 0

    def section(title, errs, notes, tagname):
        nonlocal bad
        print("--- " + title)
        for n in notes:
            print("  " + n)
        for e in errs:
            print("  %-6s %s" % (tagname, e))
        if not errs:
            print("  ok")
        bad += len(errs)

    for f in (desc, tests, sol):
        if not os.path.isfile(f):
            print("  GATE   missing %s" % f)
            bad += 1
    if bad:
        print("%s: NO-GO (%d finding(s))" % ("PREGATE" if a.mode == "pre" else "TRIALQA-GATE", bad))
        return 1

    e, n = check_grid(desc, P("fp", "grid.tsv"), tests, P("repo"))
    section("1. every sentence x the twelve axes (fp/grid.tsv)", e, n, "GRID")

    replays = [(P("fp", "replay.tsv"), P("fp", "patches")), (P("fp", "solvers", "replay.tsv"), P("fp", "solvers")),
               (P("fp", "flagged", "replay.tsv"), P("fp", "flagged")), (P("fp", "wrong", "replay.tsv"), P("fp", "wrong")),
               (P("fp", "alt", "replay.tsv"), P("fp", "alt"))]
    e, n, lrows = check_ledger(ledger, desc, tests, replays, sol, P("fp"))
    section("2. the ledger: nothing OPEN, nothing untriaged, every closure proven (fp/ledger.tsv)", e, n, "LEDGER")

    e, n = check_mutscan(P("fp", "mutscan.tsv"), sol, tests, lrows)
    if a.mode == "pre" and getattr(a, "mutscan_deferred", False) and e and all(("missing" in x or "other bytes" in x) for x in e):
        # The scan runs once the problem reads HUMAN REVIEW (the user's order, 2026-10-28): before
        # review a missing or stale scan is deferred, not a finding. A scan that exists on these
        # bytes is still judged (its survivors must be explained).
        n = n + ["mutant scan deferred until HUMAN REVIEW (%s); required on these bytes from review on" % e[0].split(" - ")[0]]
        e = []
    section("3. mutants of the reference (fp/mutscan.tsv)", e, n, "MUT")

    e, n = [], []
    fdir = P("fp", "flagged")
    fl = sorted(x for x in os.listdir(fdir) if x.endswith(".patch")) if os.path.isdir(fdir) else []
    if fl:
        rf = replay_file(P("fp", "flagged", "replay.tsv"), tests, sol, fdir)
        if rf is None or rf["why"]:
            e.append("%d flagged patch(es) and no usable replay (%s) - `olympus.sh replay-local <PIN> fp/flagged`" % (
                len(fl), rf["why"] if rf else "never replayed"))
        else:
            e += rf["problems"]
            red = 0
            for x in fl:
                row = rf["rows"].get(x[:-6])
                if not row:
                    continue            # listed by rf["problems"]
                f = failed_n(row)
                if row["apply"] == "ok" and f is not None and f > 0:
                    red += 1
                elif row["apply"] == "no-report":
                    red += 1
                    n.append("flagged patch %s gives no report with the current tests (it does not build against them): red" % x)
                elif row["apply"] == "ok" and f == 0:
                    mine = [r for r in (lrows or []) if len(r) > 9 and r[3].strip() == x[:-6]]
                    gone = [r for r in mine if r[1].strip() == "CLOSED" and r[9].strip().split(":")[0] in ("cut", "narrow", "align")]
                    rest = [r for r in mine if r not in gone and not (r[1].strip() in ("UNFAIR", "WATCH") or r[9].strip().startswith("dup:"))]
                    if gone and not rest:
                        n.append("flagged patch %s passes: every row of that run was closed by a cut, a narrowed sentence or an aligned reference" % x)
                    else:
                        e.append("flagged patch %s PASSES the current suite again: a hole that was closed is open (a test cut with its sentence kept, a weakened assertion)" % x)
                else:
                    e.append("flagged patch %s does not replay (%s): it is not shown red" % (x, row["apply"]))
            n.append("%d flagged patch(es), %d red on the current suite" % (len(fl), red))
    else:
        n.append("no flagged patch on record")
    section("4. every patch a panel ever flagged stays red (fp/flagged/)", e, n, "FLAG")

    subjects, e, n = [], [], []
    if a.mode == "fp":
        # the live passes. Each must pass the LOCAL suite too: a live pass that fails it means the
        # closure sits on this disk and not on the platform - Trial QA there still reviews the hole.
        lines = [ln.split("\t") for ln in (read_text(a.subjects) or "").split("\n")] if a.subjects else []
        lines = [p for p in lines if len(p) >= 2 and p[0]]
        if not lines:
            e.append("no live pass was handed to the gate: there is nothing it could have checked")
        rf = replay_file(P("fp", "replay.tsv"), tests, sol, P("fp", "patches"))
        if rf is not None:
            e += [x for x in rf["problems"] if "never replayed" not in x]
        for p in lines:
            pf = p[1] if os.path.isabs(p[1]) else P(p[1])
            subjects.append((p[0], pf, ("A", "B", "C")))
            run = os.path.basename(p[1])[:-6] if p[1].endswith(".patch") else p[1]
            row = (rf or {"rows": {}})["rows"].get(run)
            if rf is None or rf["why"] or not row:
                e.append("%s: no usable replay (%s) - `olympus.sh replay <ID> <PIN>`" % (
                    p[0], (rf["why"] if rf and rf["why"] else "the run is not in fp/replay.tsv")))
            elif row["apply"] != "ok":
                e.append("%s: its patch does not replay (%s): a pass that cannot be replayed cannot be panelled" % (p[0], row["apply"]))
            elif (failed_n(row) or 0) > 0:
                e.append("%s: a LIVE pass that fails the local suite (%s). The closure is on this disk and not on the platform: "
                         "push it, re-eval, and the pass falls - firing Trial QA now reviews the old bytes" % (p[0], (row["failing"] or "")[:80]))
    if a.mode == "pre":
        seen = {}
        ref = production_lines(sol)
        need_lines = max(1, len(ref) // 4)
        for path, pdir, what in ((P("fp", "solvers", "replay.tsv"), P("fp", "solvers"), "local solver"),
                                 (P("fp", "replay.tsv"), P("fp", "patches"), "platform run")):
            rf = replay_file(path, tests, sol, pdir)
            if rf is None:
                continue
            if rf["why"]:
                if not (a.cohort and what == "platform run"):
                    e.append("%s: %s - replay again" % (path, rf["why"]))
                continue
            if what == "local solver":
                e += rf["problems"]
            else:
                e += [x for x in rf["problems"] if "never replayed" not in x]
            for k, row in rf["rows"].items():
                pf = os.path.join(pdir, k + ".patch")
                passed_there = what == "platform run" and row["verdict"] in ("PASS_LEGITIMATE", "PASS_VERIFIED", "PASS_UNVERIFIED")
                if row["apply"] != "ok":
                    if passed_there and not a.cohort:
                        e.append("platform run %s passed there and does not replay here (%s): it cannot be panelled - "
                                 "`olympus.sh replay <ID> <PIN> --runs %s --keep`, or --image" % (k[:14], row["apply"], k[:12]))
                    continue
                if row["sha"] in seen:
                    continue
                mine = production_lines(pf)
                if len(mine) < need_lines:
                    n.append("%s %s adds %d production line(s) where the reference adds %d: not a candidate, not counted" % (what, k[:14], len(mine), len(ref)))
                    continue
                if what == "local solver" and len(ref) >= COPY_LINES and len(ref & mine) * 10 >= len(ref | mine) * 8:
                    e.append("local solver %s shares %d of %d lines with solution.patch: it was written from the reference, not from the "
                             "description - it shows nothing a solver would do" % (k, len(ref & mine), len(ref | mine)))
                    continue
                seen[row["sha"]] = k
                if a.cohort and what == "platform run":
                    # the second five run on the bytes the first five ran on; the first batch's
                    # passes are panelled while the cohort runs, and trialqa-gate reads them before Trial QA
                    continue
                f = failed_n(row)
                if f == 0:
                    subjects.append(("%s %s (passes)" % (what, k[:14]), pf, ("A", "B", "C")))
                elif f is not None and f <= NEAR:
                    subjects.append(("%s %s (fails %d)" % (what, k[:14], f), pf, ("A", "C")))
        n.append("%d distinct candidate patch(es) replayed on these bytes" % len(seen))
        if len(seen) < MIN_COHORT:
            e.append("%d candidate patch(es) seen, %d wanted before a batch: blind local solvers given Description.md and the pin only "
                     "(fp/solvers/<name>.patch, then `olympus.sh replay-local <PIN> fp/solvers`), or the platform's earlier runs (`olympus.sh replay <ID> <PIN> --all`)" % (len(seen), MIN_COHORT))
        section("5. a cohort was seen before the platform's (fp/solvers/, fp/replay.tsv)", e, n, "COHORT")
        e, n = [], []
    # the false-negative check by construction: a CORRECT implementation written on another design
    # than the reference passes every test. A test it fails pins the reference's design, not the
    # promised behaviour - it is relaxed, or the rule is stated and the patch becomes a wrong design.
    ae, an = check_alt(P("fp", "alt"), tests, sol, lrows)
    section("%d. a correct second design passes (fp/alt/)" % (6 if a.mode == "pre" else 5), ae, an, "ALT")
    re_, rn = check_repeat(P("fp", "repeat.tsv"), tests, sol)
    section("%d. determinism and the harness (fp/repeat.tsv)" % (7 if a.mode == "pre" else 6), re_, rn, "REPEAT")
    done = set()
    for label, pf, need in subjects:
        sha = sha16_file(pf)
        if sha == "MISSING":
            e.append("%s: no patch file %s" % (label, pf))
            continue
        if sha in done:
            continue
        done.add(sha)
        pe, pn = check_panel(P("fp", "panel", sha), common if os.path.isdir(common) else None, desc, sol, tests, pf, lrows, need=need, label=label)
        e += pe
        n += pn
    if not subjects and a.mode == "pre":
        n.append("no candidate passes or comes within %d tests of passing: nothing to panel" % NEAR)
    section("%d. the shadow panel, executed (fp/panel/<patch sha>/)" % (8 if a.mode == "pre" else 7), e, n, "PANEL")

    if a.mode == "fp" and getattr(a, "runs", None) and getattr(a, "cache", None):
        # the unfair-fail half: every test a live run failed stands on a sentence of the description
        fe, fn = [], []
        d = failmap_data(a.runs, a.cache, P("fp", "grid.tsv"), P("fp", "sentences.tsv"), desc)
        if d.get("error"):
            fe.append(d["error"])
        else:
            for t in d["tests"]:
                if d["grid"] and not t["sids"]:
                    fe.append("failed test `%s` (%s) is UNGROUNDED: no sentence of the description requires it - state the requirement or relax the test (`olympus.sh failmap <ID>`)" % (
                        t["test"][:60], ", ".join("%s %d" % (k, t["counts"][k]) for k in ("Orion", "Vega", "Nova") if t["counts"][k])))
            fn.append("%d live run(s) that did not solve it, %d distinct failed test(s)%s" % (len(d["rows"]), len(d["tests"]), "" if d["grid"] else "; no grid to ground them in (section 1)"))
            if d["unread"]:
                fn.append("%d run(s) not read whole (%s): ground their failed tests by hand in handoff.md" % (len(d["unread"]), ", ".join(x[:12] for x in d["unread"])))
        section("8. no failed test is ungrounded (failmap: the unfair-fail half)", fe, fn, "FAIL")

    name = "PREGATE" if a.mode == "pre" else "TRIALQA-GATE"
    if bad:
        print("%s: NO-GO (%d finding(s))" % (name, bad))
        return 1
    print("%s: GO" % name)
    return 0


def main():
    ap = argparse.ArgumentParser(prog="fpwall.py")
    sp = ap.add_subparsers(dest="cmd")
    p = sp.add_parser("sentences"); p.add_argument("desc"); p.add_argument("--out")
    p = sp.add_parser("gridcheck"); p.add_argument("--desc", required=True); p.add_argument("--grid", required=True); p.add_argument("--tests", required=True)
    p.add_argument("--repo")
    p = sp.add_parser("mutgen"); p.add_argument("--repo", required=True); p.add_argument("--pin", required=True)
    p.add_argument("--solution", required=True); p.add_argument("--out", required=True); p.add_argument("--max", type=int, default=30)
    p = sp.add_parser("junit"); p.add_argument("xml")
    p = sp.add_parser("proberesults")
    p.add_argument("--probes", action="append", required=True); p.add_argument("--pin"); p.add_argument("--ref", required=True)
    p.add_argument("--cand", required=True); p.add_argument("--out", required=True)
    for k in ("patch-sha", "solution-sha", "test-sha", "probes-sha", "mode"):
        p.add_argument("--" + k, required=True)
    p = sp.add_parser("panelcheck")
    p.add_argument("--dir", required=True); p.add_argument("--common"); p.add_argument("--desc", required=True)
    p.add_argument("--solution", required=True); p.add_argument("--tests", required=True); p.add_argument("--patch")
    p.add_argument("--ledger", required=True); p.add_argument("--need")
    p = sp.add_parser("ledgercheck")
    p.add_argument("--ledger", required=True); p.add_argument("--desc", required=True); p.add_argument("--tests", required=True)
    p.add_argument("--replay", action="append"); p.add_argument("--solution")
    p = sp.add_parser("ledgersync"); p.add_argument("--ledger", required=True); p.add_argument("--snapshot"); p.add_argument("--fp"); p.add_argument("--runs")
    p.add_argument("--desc"); p.add_argument("--tests"); p.add_argument("--solution")
    p = sp.add_parser("report"); p.add_argument("--ws", default=".")
    p = sp.add_parser("mutcheck")
    p.add_argument("--mutscan", required=True); p.add_argument("--solution", required=True); p.add_argument("--tests", required=True); p.add_argument("--ledger", required=True)
    p = sp.add_parser("gate"); p.add_argument("--mode", choices=("pre", "fp"), required=True); p.add_argument("--ws", default="."); p.add_argument("--subjects")
    p.add_argument("--mutscan-deferred", action="store_true", help="pre mode before the rollout gate (the checks green): a missing or stale fp/mutscan.tsv is a note, not a finding")
    p.add_argument("--cohort", action="store_true"); p.add_argument("--runs"); p.add_argument("--cache")
    p = sp.add_parser("failmap"); p.add_argument("--runs", required=True); p.add_argument("--cache", required=True)
    p.add_argument("--grid"); p.add_argument("--sentences"); p.add_argument("--desc")
    a = ap.parse_args()
    fn = {"sentences": cmd_sentences, "gridcheck": cmd_gridcheck, "mutgen": cmd_mutgen, "junit": cmd_junit,
          "proberesults": cmd_proberesults, "panelcheck": cmd_panelcheck, "ledgercheck": cmd_ledgercheck,
          "ledgersync": cmd_ledgersync, "failmap": cmd_failmap, "mutcheck": cmd_mutcheck, "gate": cmd_gate, "report": cmd_report}.get(a.cmd)
    if not fn:
        ap.print_help()
        return 2
    return fn(a)


if __name__ == "__main__":
    sys.exit(main())
