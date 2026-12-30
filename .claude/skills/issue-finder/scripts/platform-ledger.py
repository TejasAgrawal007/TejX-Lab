#!/usr/bin/env python3
"""platform-ledger.py - the team's problems on the platform, as a ledger the draw subtracts and a dedup check.

Why this exists: the issue ledgers under $SISSUE_STATE live on one machine. A cloud or Codex session
starts with none, so the same issues came back run after run, and two accounts built the same issue
twice (2026-10-28: "Page breaks honour orphans, widows and headings" exists as two drafts on one
account, the second failing the plagiarism precheck on byte-identical patches). The platform already
holds every problem the team made: five CLI accounts, about 650 problems on 2026-10-30. This script
reads them all with free reads (`problems mine`, `problems view`; it never triggers, edits or creates
anything) and writes two files next to sourced.txt:

  platform-ledger.tsv    one row per problem:
                         KEY  STATUS  ACCOUNT  ID  LANG  TITLE  REPO  ISSUE_URL  WORDS  UPDATED
  platform-sourced.txt   the same facts in sourced.txt's shape: `owner/repo#N` for every problem that
                         names an issue (issue-draw.sh subtracts these keys), then
                         `concept: <title> [<status>: owner/repo]` for every problem (the concept
                         dedup the hunt agents read).

Descriptions stay in the local cache ($SISSUE_STATE/platform/<account>/<id>.json); the committed files
carry titles and keys only. Commit the two files with the skill (the user's word) so a cloud session
reads the whole team's record; `check --live` adds the session's own account on top.

Usage:
  platform-ledger.py refresh [-A "olympus olym-k olym-ar"] [--jobs N] [--out DIR] [--cache DIR] [--full]
  platform-ledger.py check <issue-url | owner/repo#N | owner/repo> [--title "..."] [--live] [--ledger FILE]
  platform-ledger.py stats [--ledger FILE]

check prints one verdict per line and exits with the worst:
  DUP      the issue is already a problem on the platform                         exit 1
  SIMILAR  a title on the platform reads like --title (token Jaccard >= 0.5):
           judge the concept before taking the seed                               exit 2
  REPO     the repository already carries team problems (listed)                  exit 0
  CLEAR    nothing on the platform matches                                        exit 0

Accounts for refresh: -A, or $OLYMPUS_ACCOUNTS, else `olympus` plus every executable `olym-*` in
~/.local/bin (the HOME-swap wrappers). An account that is not logged in is reported and skipped.
Needs python3 and the olympus CLI. No token is read, printed or written by this script.
"""
import argparse
import concurrent.futures as cf
import datetime
import glob
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SKILL_DIR = os.path.dirname(HERE)
STATE = os.environ.get("SISSUE_STATE") or os.path.join(os.path.expanduser("~"), ".cache", "issue-finder")
ENV = dict(os.environ, NO_COLOR="1")
STOP = set("""a an the of to in on for and or with from by at as is are be this that into over under when while
without within per via its it their new add adds added support supports supported make makes allow allows
should must can could using use used not non should when than then""".split())


def sh(args, timeout=120):
    r = subprocess.run(args, capture_output=True, text=True, timeout=timeout, env=ENV)
    if r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout or "").strip()[:200] or f"exit {r.returncode}")
    return r.stdout


def accounts(arg):
    if arg:
        return arg.split()
    if os.environ.get("OLYMPUS_ACCOUNTS"):
        return os.environ["OLYMPUS_ACCOUNTS"].split()
    out = ["olympus"]
    for p in sorted(glob.glob(os.path.join(os.path.expanduser("~"), ".local", "bin", "olym-*"))):
        if os.access(p, os.X_OK) and os.path.basename(p) != "olympus-alt":
            out.append(os.path.basename(p))
    return out


def logged_in(acct):
    try:
        return "Logged in" in sh([acct, "auth", "status"], timeout=60)
    except Exception:
        return False


def repo_key(url):
    m = re.search(r"github\.com/([^/\s]+)/([^/\s#?]+)", url or "")
    if not m:
        return ""
    return (m.group(1) + "/" + re.sub(r"\.git$", "", m.group(2))).lower()


def issue_key(url):
    m = re.search(r"github\.com/([^/\s]+)/([^/\s]+)/(?:issues|pull)/(\d+)", url or "")
    return f"{m.group(1)}/{m.group(2)}#{m.group(3)}".lower() if m else ""


def stamp_of(p):
    return max(int(p.get("lastDraftEditedAt") or 0), int(p.get("lastTaigaContentEditedAt") or 0), int(p.get("_creationTime") or 0))


def extract(acct, p, view):
    lv = view.get("latestVersion") or {}
    repo = repo_key(lv.get("githubRepoUrl") or "") or (view.get("repoKey") or p.get("repoKey") or "").lower()
    issue_url = lv.get("githubIssueUrl") or ""
    desc = lv.get("description") or ""
    st = stamp_of(p)
    return {
        "id": p["_id"], "account": acct, "status": view.get("status") or p.get("status") or "",
        "title": (view.get("title") or p.get("title") or "").replace("\t", " ").replace("\n", " ").strip(),
        "language": view.get("language") or p.get("language") or lv.get("language") or "",
        "repo": repo, "issue": issue_key(issue_url), "issue_url": issue_url,
        "words": len(desc.split()), "updated": datetime.datetime.fromtimestamp(st / 1000, datetime.timezone.utc).strftime("%Y-%m-%d") if st else "",
        "stamp": f"{st}:{p.get('status')}", "description": desc,
    }


def refresh(a):
    cache = a.cache or os.path.join(STATE, "platform")
    out_dir = a.out or SKILL_DIR
    records, skipped = [], []
    for acct in accounts(a.accounts):
        if not logged_in(acct):
            skipped.append(acct)
            print(f"# {acct}: not logged in - skipped", file=sys.stderr)
            continue
        try:
            probs = json.loads(sh([acct, "problems", "mine", "--json", "--limit=5000"], timeout=180))
        except Exception as e:
            skipped.append(acct)
            print(f"# {acct}: problems mine failed ({e}) - skipped", file=sys.stderr)
            continue
        os.makedirs(os.path.join(cache, acct), exist_ok=True)
        todo, kept = [], 0
        for p in probs:
            cf_ = os.path.join(cache, acct, p["_id"] + ".json")
            stamp = f"{stamp_of(p)}:{p.get('status')}"
            if not a.full and os.path.exists(cf_):
                try:
                    rec = json.load(open(cf_))
                    if rec.get("stamp") == stamp:
                        records.append(rec)
                        kept += 1
                        continue
                except Exception:
                    pass
            todo.append(p)

        def one(p):
            try:
                view = json.loads(sh([acct, "problems", "view", p["_id"], "--json"], timeout=180))
            except Exception as e:
                return None, f"{p['_id']}: {e}"
            rec = extract(acct, p, view)
            json.dump(rec, open(os.path.join(cache, acct, p["_id"] + ".json"), "w"))
            return rec, None

        fails = 0
        with cf.ThreadPoolExecutor(max_workers=a.jobs) as ex:
            for rec, err in ex.map(one, todo):
                if rec:
                    records.append(rec)
                else:
                    fails += 1
                    print(f"# {acct}: {err}", file=sys.stderr)
        print(f"# {acct}: {len(probs)} problems ({kept} cached, {len(todo) - fails} read, {fails} failed)", file=sys.stderr)

    records.sort(key=lambda r: (r["repo"] or "~", r["issue"], r["account"], r["id"]))
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    accts = sorted({r["account"] for r in records})
    head = f"# platform-ledger refreshed {now} accounts={','.join(accts)} problems={len(records)}" + (f" skipped={','.join(skipped)}" if skipped else "")
    with open(os.path.join(out_dir, "platform-ledger.tsv"), "w") as f:
        f.write(head + "\n")
        f.write("KEY\tSTATUS\tACCOUNT\tID\tLANG\tTITLE\tREPO\tISSUE_URL\tWORDS\tUPDATED\n")
        for r in records:
            key = r["issue"] or r["repo"] or "-"
            f.write("\t".join([key, r["status"], r["account"], r["id"], r["language"] or "-", r["title"] or "-", r["repo"] or "-", r["issue_url"] or "-", str(r["words"]), r["updated"] or "-"]) + "\n")
    with open(os.path.join(out_dir, "platform-sourced.txt"), "w") as f:
        f.write("# Generated by scripts/platform-ledger.py refresh - every problem the team's accounts hold on the platform.\n")
        f.write("# Same shape as sourced.txt: issue-draw.sh subtracts the owner/repo#N keys; the concept lines are the\n")
        f.write("# dedup corpus a hunt agent reads. Regenerate, never edit by hand.\n")
        f.write(head + "\n")
        for r in records:
            if r["issue"]:
                f.write(f"{r['issue']}\n")
        for r in records:
            if r["title"]:
                f.write(f"concept: {r['title']} [{r['status'] or 'draft'}: {r['repo'] or '-'}]\n")
    print(head)
    print(f"wrote {out_dir}/platform-ledger.tsv and platform-sourced.txt; descriptions cached under {cache}")


def read_ledger(path):
    rows = []
    if not os.path.exists(path):
        return rows, ""
    head = ""
    with open(path) as fh:
        for line in fh:
            if line.startswith("#"):
                head = head or line.strip()
                continue
            c = line.rstrip("\n").split("\t")
            if len(c) < 10 or c[0] == "KEY":
                continue
            rows.append({"key": c[0], "status": c[1], "account": c[2], "id": c[3], "language": c[4], "title": c[5], "repo": c[6], "issue_url": c[7], "words": c[8], "updated": c[9]})
    return rows, head


def tokens(s):
    return {w for w in re.findall(r"[a-z0-9]+", (s or "").lower()) if len(w) >= 3 and w not in STOP}


def jaccard(a, b):
    if not a or not b:
        return 0.0
    return len(a & b) / len(a | b)


def parse_target(s):
    s = s.strip()
    k = issue_key(s)
    if k:
        return k.split("#")[0], k
    m = re.match(r"^([^/\s]+/[^/\s#]+)(?:#(\d+))?$", s)
    if m:
        repo = m.group(1).lower()
        return repo, (f"{repo}#{m.group(2)}" if m.group(2) else "")
    r = repo_key(s)
    return r, ""


def check(a):
    path = a.ledger or os.path.join(SKILL_DIR, "platform-ledger.tsv")
    rows, head = read_ledger(path)
    if a.live:
        try:
            live = json.loads(sh(["olympus", "problems", "mine", "--json", "--limit=5000"], timeout=180))
            for p in live:
                rows.append({"key": (p.get("repoKey") or "").lower() or "-", "status": p.get("status") or "", "account": "live", "id": p["_id"], "language": p.get("language") or "",
                             "title": (p.get("title") or "").strip(), "repo": (p.get("repoKey") or "").lower(), "issue_url": "", "words": "?", "updated": ""})
        except Exception as e:
            print(f"# live: problems mine failed ({e})", file=sys.stderr)
    repo, key = parse_target(a.target)
    if not repo:
        sys.exit("check: cannot read a repository from " + a.target)
    worst = 0
    if key:
        for r in rows:
            if r["key"] == key:
                print(f"DUP\t{key}\t{r['account']} {r['id']} {r['status']}\t\"{r['title']}\"")
                worst = max(worst, 1)
    if a.title:
        t = tokens(a.title)
        hits = []
        for r in rows:
            j = jaccard(t, tokens(r["title"]))
            if j >= a.threshold and r["key"] != key:
                hits.append((j, r))
        for j, r in sorted(hits, key=lambda x: -x[0])[:8]:
            print(f"SIMILAR\t{j:.2f}\t{r['account']} {r['id']} {r['status']} {r['repo']}\t\"{r['title']}\"")
            worst = max(worst, 2)
    same = [r for r in rows if r["repo"] == repo]
    if same:
        print(f"REPO\t{repo}\t{len(same)} team problem(s) on the platform:")
        for r in sorted(same, key=lambda r: r["updated"], reverse=True)[:12]:
            print(f"\t{r['status']:<18} {r['account']:<9} {r['id']}  {r['key']:<40} \"{r['title']}\"")
    if worst == 0 and not same:
        print(f"CLEAR\t{key or repo}\tnot on the platform ({len(rows)} problems; {head[2:] if head else 'no ledger file - run refresh'})")
    elif worst == 0:
        print(f"CLEAR\t{key or repo}\tthe issue itself is not on the platform; the repository is (above)")
    sys.exit(worst)


def stats(a):
    path = a.ledger or os.path.join(SKILL_DIR, "platform-ledger.tsv")
    rows, head = read_ledger(path)
    print(head)
    by = {}
    for r in rows:
        by.setdefault(r["account"], {}).setdefault(r["status"], 0)
        by[r["account"]][r["status"]] += 1
    for acct, st in sorted(by.items()):
        print(f"  {acct:<10} " + "  ".join(f"{k} {v}" for k, v in sorted(st.items())))
    repos = {}
    for r in rows:
        if r["repo"]:
            repos[r["repo"]] = repos.get(r["repo"], 0) + 1
    multi = sorted(((n, k) for k, n in repos.items() if n > 1), reverse=True)
    print(f"  repositories {len(repos)}, with more than one team problem {len(multi)}: " + ", ".join(f"{k} x{n}" for n, k in multi[:15]))
    dups = {}
    for r in rows:
        if "#" in r["key"]:
            dups.setdefault(r["key"], []).append(r)
    twice = {k: v for k, v in dups.items() if len(v) > 1}
    print(f"  issues built more than once: {len(twice)}")
    for k, v in sorted(twice.items())[:20]:
        print("    " + k + "  " + "; ".join(f"{r['account']} {r['id']} {r['status']}" for r in v))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("refresh")
    r.add_argument("-A", "--accounts")
    r.add_argument("--jobs", type=int, default=6)
    r.add_argument("--out")
    r.add_argument("--cache")
    r.add_argument("--full", action="store_true", help="re-read every view, ignore the cache")
    r.set_defaults(fn=refresh)
    c = sub.add_parser("check")
    c.add_argument("target")
    c.add_argument("--title", default="")
    c.add_argument("--threshold", type=float, default=0.5)
    c.add_argument("--live", action="store_true")
    c.add_argument("--ledger")
    c.set_defaults(fn=check)
    s = sub.add_parser("stats")
    s.add_argument("--ledger")
    s.set_defaults(fn=stats)
    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
