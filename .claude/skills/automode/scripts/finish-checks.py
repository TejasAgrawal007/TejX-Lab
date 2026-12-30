#!/usr/bin/env python3
"""finish-checks.py <ID> [--upload] [--repair <checkKey>]     from finished files to a green board, unattended

Run it from the workspace, in the background, on files that will not change any more. It stops at the first failure.

1. --upload: wait until nothing runs, upload deliverables/ (the Dockerfile is only compared), and stop unless all four fields
   come back identical.
2. qc-watch runs the six ordinary checks in the standing order. It keeps fresh passes, follows running jobs by their ID and has
   a ledger, so nothing is paid twice. --repair is passed on to it.
3. Then what qc-watch leaves out: Reward Hacking, the prechecks and the Scope Gate, each only when it is missing or stale.
4. The readiness rows and the re-evaluation offer.

Every start and every refusal is a line of its own, and each step has a time limit, so a silent script means a running check.
It never starts an agent run, a re-evaluation or Trial QA, and it never submits. Exit 0: green. Exit 1: the last line says why.
"""
import json, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
OLY = os.environ.get("OLYMPUS_SH", f"{HERE}/olympus.sh")
POLL = float(os.environ.get("FINISH_POLL_S", 20))
QC_WATCH = os.environ.get("QC_WATCH", f"{HERE}/qc-watch.py")
MINUTES = 50  # for Reward Hacking
BUSY = ("running", "pending", "queued")


def say(*words):
    print(time.strftime("%H:%M:%S", time.gmtime()), *words, flush=True)


def stop(*words):
    say("STOP", *words)
    sys.exit(1)


def oly(*args, limit=170):
    try:
        r = subprocess.run(["bash", OLY, *args], capture_output=True, text=True, timeout=limit)
        return r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        return f"no answer within {limit} seconds"


def board(problem):
    """check -> running | fresh | stale | failed | missing"""
    for _ in range(5):
        rows = {}
        for line in oly("status", problem).splitlines():
            if m := re.match(r"(\S+)\s+[123]\s+(\w+)\s*(.*)", line):
                state, key, rest = m.groups()
                rows[key] = ("running" if state in BUSY else "missing" if state != "completed" else "stale" if "STALE" in rest
                             else "fresh" if re.match(r"PASS\b(?!\+)", rest) else "failed")
        if rows:
            return rows
        time.sleep(POLL)
    stop("the board could not be read five times in a row")


def started(name, out):
    """An outcome that is not known is never tried again: the job may run, and a second start would be paid twice."""
    if re.search(r"NOT KNOWN|UNKNOWN|Treat it as fired|Do NOT click again", out):
        stop(name, "may have started or not. Read the board before anything else:", reasons(out))
    return bool(re.search(r"(?<!NOT )STARTED", out))


def reasons(text):
    lines = [l.strip() for l in text.splitlines() if re.search(r"error|hold|held|lock|refus|wait|stop|fail", l, re.I)]
    return " | ".join(lines[:2] or text.strip().splitlines()[-2:])[:400]


def findings(problem, key, full):
    text = oly("findings", problem, key)
    if os.path.isdir("fp"):
        with open(f"fp/{key}-latest.txt", "w") as f:
            f.write(text)
    try:
        report = json.loads(text)["authorReport"]
        print(report["summary"])
        for x in report["blocking"] + report["notBlocking"]:
            print(" -", x.get("where", "")[:110], "|", (x.get("text") or ["-"])[0][:4000 if full else 300])
    except (ValueError, KeyError, TypeError):
        if full:
            print(text[:7000])


def ordinary(problem, repair):
    """The six ordinary checks, by the maintained worker. Its own lines are passed on as they come."""
    version = (view(problem).get("latestVersion") or {}).get("specHash") or stop("the revision could not be read")
    say("qc-watch runs the ordinary checks on revision", version[:12])
    command = [sys.executable, QC_WATCH, "start", problem, "--revision", version, "--interval", str(max(5, int(POLL)))]
    worker = subprocess.Popen(command + (["--repair", repair] if repair else []), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    last = {}
    for line in worker.stdout:
        print(line, end="", flush=True)
        if line.startswith("{"):
            last = json.loads(line)
    if worker.wait() or last.get("status") != "ordinary_complete":
        if last.get("status") == "needs_repair":
            findings(problem, last["check"], True)
        stop("qc-watch:", last.get("status", "no result"), last.get("check", ""), last.get("reason", ""))


def check(problem, key):
    began, limit = time.time(), MINUTES * 60
    for _ in range(4):
        state = board(problem).get(key, "missing")
        if state == "fresh":
            return say(key, "is already a fresh pass")
        if state == "running":
            say(key, "already runs")
            break
        out = oly("run-one", problem, key, "--final")
        if started(key, out):
            say(key, "started", *re.findall(r"balance [^)\n]*", out)[:1])
            break
        say(key, "not started:", reasons(out))
        time.sleep(POLL)
    else:
        stop(key, "did not start")
    while True:
        time.sleep(POLL)
        state = board(problem).get(key, "missing")
        if state != "running":
            break
        if time.time() - began > limit:
            stop(f"{key} has been running for more than {MINUTES} minutes")
    say(key, "passed" if state == "fresh" else state)
    findings(problem, key, state != "fresh")
    if state != "fresh":
        stop(key, state)


def view(problem):
    for _ in range(5):
        try:
            return json.loads(oly("platform", "problems", "view", problem, "--json"))
        except ValueError:
            time.sleep(POLL)
    stop("the problem could not be read five times in a row")


def gate(problem, name, command, minutes):
    """The prechecks or the Scope Gate: the readiness row says whether it is a fresh pass."""
    def row():
        checks = view(problem)["checks"]
        c = next(c for c in checks["readiness"]["criteria"] if c["id"] == name)
        busy = any(s["status"] in BUSY for s in checks["stages"]) if name == "prechecks" else "inFlight=true" in oly("scopegate", problem)
        return "running" if busy else "fresh" if c["status"] == "pass" and not c.get("stale") else "stale"
    state = row()
    if state == "fresh":
        return say(name, "is already a fresh pass")
    if state != "running":
        out = oly(command, problem, "--force")
        if not started(name, out):
            stop(name, "did not start:", reasons(out))
        say(name, "started")
    end = time.time() + minutes * 60
    time.sleep(POLL)
    while (state := row()) == "running":
        if time.time() > end:
            stop(f"{name} has been running for more than {minutes} minutes")
        time.sleep(POLL)
    say(name, "passed" if state == "fresh" else "has not passed")
    if state != "fresh":
        print(oly("scopegate", problem)[:3000] if name == "scopeGate" else reasons(oly("intake", problem)))
        stop(name)


def upload(problem):
    while busy := [k for k, s in board(problem).items() if s == "running"]:
        say("the upload waits for", *busy)
        time.sleep(max(POLL, 1) * 3)
    d = os.path.abspath("deliverables")
    out = oly("platform", "problems", "edit", problem, "--description-file", f"{d}/Description.md", "--test-patch", f"{d}/test.patch",
              "--solution-patch", f"{d}/solution.patch", "--verify-dockerfile", f"{d}/Dockerfile", limit=300)
    rows = [l for l in out.splitlines() if re.search(r"\s(yes|NO|no)\s*$", l)]
    print("\n".join(l[:150] for l in rows))
    if len([l for l in rows if l.rstrip().endswith("yes")]) != 4:
        stop("upload:", reasons(out))
    say("uploaded, all four fields are identical")


def main():
    args = [a for a in sys.argv[1:] if a != "--upload"]
    repair = args.pop(args.index("--repair") + 1) if "--repair" in args[:-1] else None
    args = [a for a in args if a != "--repair" or not repair]
    if len(args) != 1 or args[0].startswith("-"):
        sys.exit(__doc__)
    problem = args[0]
    if "--upload" in sys.argv:
        upload(problem)
    ordinary(problem, repair)
    check(problem, "rewardHacking")
    say("all seven quality checks are fresh passes")
    gate(problem, "prechecks", "prechecks-run", 15)
    gate(problem, "scopeGate", "scopegate-run", 25)
    for c in view(problem)["checks"]["readiness"]["criteria"]:
        print(f"  {c['id']:24} {c['status']}{' STALE' if c.get('stale') else ''}  {c.get('detail') or ''}")
    print("\n".join(oly("reeval", problem).splitlines()[:16]))
    say("GREEN: every check is a fresh pass. Agent runs, the re-evaluation and Trial QA are the user's to start.")


if __name__ == "__main__":
    main()
