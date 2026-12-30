#!/usr/bin/env python3
"""Run an authorized ordinary QC sequence on one verified revision, resuming by job ID."""

import argparse
import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
watch = runpy.run_path(str(HERE / "watch-run.py"))
ORDINARY = ("descriptionQuality", "verifySolution", "solutionQuality", "verifyFairness",
            "verifyTests", "verifyFlakiness")
ACTIVE = {"running", "pending", "queued", "waiting", "in_progress", "requested"}
STOP = {"ordinary_complete", "needs_repair", "revision_changed", "reconcile"}
MARKER = re.compile(r"^ACTIVE_FAILING_TARGET: (\S+)[ \t]*$", re.MULTILINE)
MARKER_MISMATCH = "repair marker differs from the registered plan"
HELD = "the next check is held for a repair and nothing is running"


def replace(path, body):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            handle.write(body)
            handle.flush()
            os.fsync(handle.fileno())
            if path.exists():
                temp.chmod(path.stat().st_mode & 0o777)
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)
    directory = os.open(path.parent, os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)


class Sequence:
    def __init__(self, workspace, draft, revision):
        self.workspace = workspace.resolve()
        self.path = self.workspace / "verification" / f"qc-{draft}-{revision}.json"
        self.log = self.path.with_suffix(".log")
        self.draft = draft
        self.revision = revision
        self.state = {}

    def load(self, create=False, repair=None):
        if self.path.exists():
            self.state = json.loads(self.path.read_text())
            if (self.state["draft"], self.state["revision"], self.state["order"]) != (
                    self.draft, self.revision, list(ORDINARY)):
                raise ValueError("QC ledger identity or check order changed")
            if create and repair != self.state["repair"]:
                raise ValueError("A different repair is already recorded for this revision")
        elif create:
            self.state = dict(draft=self.draft, revision=self.revision, order=list(ORDINARY),
                              repair=repair, results={}, current=None, events=[])
            self.record("armed", repair=repair)
        else:
            raise ValueError(f"No sequence registered at {self.path}")

    def record(self, status, **detail):
        if (self.state.get("status"), self.state.get("detail")) == (status, detail):
            return
        self.state.update(status=status, detail=detail)
        event = dict(at=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), status=status, **detail)
        self.state["events"].append(event)
        replace(self.path, (json.dumps(self.state, indent=2) + "\n").encode())
        print(json.dumps(event), flush=True)

    def cli(self, *args):
        return subprocess.run([str(HERE / "olympus.sh"), *args], cwd=self.workspace,
                              env={**os.environ, "NODE_USE_ENV_PROXY": "1",
                                   "OLYMPUS_WS": str(self.workspace), "OLYMPUS_QC_REVISION": self.revision},
                              capture_output=True, text=True, timeout=160)

    def live_version(self):
        problem = watch["read_board"](self.draft, "revision")
        version = watch["revision"](problem or {}, self.draft)
        if not version:
            raise OSError("could not read the draft revision")
        if version[2] != self.revision:
            self.record("revision_changed", live=version[2])
            return None
        return version[0]

    def rows(self):
        version = self.live_version()
        if version is None:
            return None
        board = watch["read_board"](self.draft, "checks") or {}
        if board.get("version") != version or not isinstance(board.get("dynamicChecks"), dict):
            raise OSError("could not read the checks for the current version")
        return board

    def plan(self):
        result = self.cli("next", self.draft, "--final", "--tsv")
        if result.returncode:
            raise OSError("could not read the check plan")
        rows = {}
        for line in result.stdout.splitlines():
            fields = line.split("\t", 3)
            if len(fields) == 4:
                action, _, key, reason = fields
                rows[key] = (action, reason)
        if any(key not in rows for key in ORDINARY):
            raise OSError("incomplete check plan")
        return rows

    def repair_marker(self, cleared=False):
        path = self.workspace / "handoff.md"
        with watch["lock"](path, "state"):
            original = path.read_bytes()
            first = b"".join(original.splitlines(keepends=True)[:80]).decode()
            marker = MARKER.search(first)
            if not cleared:
                return marker.group(1) if marker else None
            if not marker or marker.group(1) != self.state["repair"]:
                return marker.group(1) if marker else None
            changed = MARKER.sub("ACTIVE_FAILING_TARGET: none", first, count=1)
            if path.read_bytes() != original:
                raise OSError("handoff changed while clearing the repair marker")
            replace(path, changed.encode() + original[len(first.encode()):])
            return "none"

    def track(self, key, previous, job=None):
        self.state["current"] = {"check": key, "previousJob": previous, "job": job,
                                 "confirmBy": time.time() + 180}
        self.record("watching" if job else "dispatch_intent", check=key, job=job, previousJob=previous)

    def follow(self, row, overridden=False):
        current = self.state["current"]
        key, expected, previous = current["check"], current["job"], current["previousJob"]
        job = row.get("jobId")
        overdue = time.time() >= current["confirmBy"]
        if not expected:
            if not job or job == previous:
                self.record("reconcile" if overdue else "awaiting_confirmation", check=key, previousJob=previous,
                            reason="no new job ID visible for the recorded intent")
                return
            self.track(key, previous, job)
            expected = job
        if expected != job:
            if job == previous or not job:
                self.record("reconcile" if overdue else "awaiting_visibility", check=key, job=expected,
                            reason="accepted job ID is absent from the board")
            else:
                self.record("reconcile", check=key, job=expected, observed=job)
            return
        status = row.get("status")
        if status in ACTIVE:
            self.record("watching", check=key, job=expected, stage=status)
            return
        output = row.get("output")
        if isinstance(output, str):
            try:
                output = json.loads(output)
            except ValueError:
                output = None
        verdict = (output or {}).get("verdict") if isinstance(output, dict) else None
        verdict = verdict or row.get("verdict")
        if status == "completed" and (verdict == "PASS" or overridden) and row.get("stale") is False:
            self.state["results"][key] = {"job": job, "verdict": "overridden" if overridden and verdict != "PASS" else verdict}
            self.state["current"] = None
            self.record("passed", check=key, job=job)
        elif status in watch["TERMINAL"] | {"error", "errored"}:
            self.record("needs_repair", check=key, job=job, verdict=verdict, outcome=status,
                        stale=row.get("stale"))
        else:
            self.record("reconcile", check=key, job=job, outcome=status)

    def step(self):
        board = self.rows()
        if board is None:
            return
        rows = board["dynamicChecks"]
        current = self.state["current"]
        if current:
            key = current["check"]
            self.follow(rows.get(key) or {}, rows.get("_" + key + "Overridden") is not None)
            return
        plan = self.plan()
        if self.live_version() is None:
            return
        repair = self.state["repair"]
        marker = self.repair_marker()
        if repair and plan[repair][0] == "DONE" and marker == repair:
            marker = self.repair_marker(cleared=True)
            self.record("repair_cleared", check=repair)
        if marker not in {None, "none", repair} or (repair and plan[repair][0] != "DONE" and marker != repair):
            self.record("reconcile", reason=MARKER_MISMATCH, marker=marker)
            return
        for key in ORDINARY:
            if plan[key][0] == "DONE":
                row = rows.get(key) or {}
                if row.get("status") != "completed" or row.get("stale") is not False:
                    self.record("refreshing_board", check=key)
                    return
                if key not in self.state["results"]:
                    self.state["results"][key] = {"job": row.get("jobId"), "verdict": "cleared"}
                    self.record("reused", check=key, job=row.get("jobId"))
            elif key in self.state["results"]:
                self.record("reconcile", check=key, reason="previous clearance changed on the same revision")
                return
        if len(self.state["results"]) == len(ORDINARY):
            self.record("ordinary_complete")
            return
        for key, row in rows.items():
            if isinstance(row, dict) and row.get("status") in ACTIVE:
                if key in ORDINARY and row.get("jobId") and row.get("stale") is False:
                    self.track(key, None, row["jobId"])
                else:
                    self.record("waiting_for_existing", check=key, job=row.get("jobId"))
                return
        if (board.get("scopeGate") or {}).get("inFlight"):
            self.record("waiting_for_existing", check="scopeGate")
            return
        # An error record (no verdict) is read before any retry, and in an outage waits for the user:
        # the worker stops on it unless it is the registered repair, pinned in handoff.md.
        errored = next((name for name in ORDINARY if name != repair and plan[name][0] == "RUN"
                        and plan[name][1].startswith("execution error without a verdict")), None)
        if errored:
            self.record("needs_repair", check=errored, reason=plan[errored][1])
            return
        target = repair if repair and plan[repair][0] != "DONE" else next(
            key for key in ORDINARY if plan[key][0] != "DONE")
        key = target
        action, reason = plan[key]
        if target != repair:
            failed = next((name for name, (act, _) in plan.items() if act == "FIX"), None)
            if failed:
                self.record("needs_repair", check=failed, reason=plan[failed][1])
                return
        if repair == target and action == "LOCKED":
            key = next((candidate for candidate in ORDINARY
                        if plan[candidate][0] == "RUN" and
                        f"platform prerequisite for the corrected failed check ({repair})" in plan[candidate][1]), target)
            action, reason = plan[key]
        # No job is active here, so a hold cannot clear by itself: only the marker or --repair moves it.
        if action == "HOLD" and self.state["status"] == "waiting_for_gate":
            self.record("reconcile", check=key, reason=HELD, hold=reason)
            return
        if action != "RUN":
            self.record("needs_repair" if action == "FIX" else "waiting_for_gate",
                        check=key, action=action, reason=reason)
            return
        # Persist an intent BEFORE run-one. An interrupted or ambiguous write can only
        # attach to a new job for this check; it never creates a second request.
        previous = (rows.get(key) or {}).get("jobId")
        self.track(key, previous)
        try:
            sent = self.cli("run-one", self.draft, key, "--target" if target == repair else "--final")
        except (OSError, subprocess.SubprocessError):
            sent = None
        ids = set(re.findall(r'"jobId"\s*:\s*"([A-Za-z0-9_.-]+)"', sent.stdout + sent.stderr)) if sent else set()
        if len(ids) == 1 and next(iter(ids)) != previous:
            self.track(key, previous, next(iter(ids)))
        else:
            # A definite CLI refusal still gets one board reconciliation. A transport
            # failure receives a bounded visibility window with the intent intact.
            if sent and "NOT started - " in (sent.stdout + sent.stderr):
                self.state["current"]["confirmBy"] = time.time()
            self.record("awaiting_confirmation", check=key, previousJob=previous)

    def prepare_resume(self):
        """Let a resumed worker re-read what made it stop for reconciliation.

        An exact job is re-read on the board; a repair-marker mismatch or a held check with no job in
        flight is re-read from handoff.md, so setting the marker and resuming continues the same ledger.
        """
        if self.state["status"] != "reconcile":
            return
        if self.state["current"]:
            self.record("rechecking_exact_job", check=self.state["current"]["check"])
        elif (self.state.get("detail") or {}).get("reason") in {MARKER_MISMATCH, HELD}:
            self.record("rechecking_marker")

    def run(self, interval):
        while self.state["status"] not in STOP:
            try:
                self.step()
            except (OSError, subprocess.SubprocessError) as exc:
                self.record("read_error", reason=type(exc).__name__)
            if self.state["status"] not in STOP | {"passed", "repair_cleared", "reused"}:
                time.sleep(interval)
        return 0 if self.state["status"] == "ordinary_complete" else 1


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("action", choices=["start", "resume", "status"])
    p.add_argument("draft", type=watch["identifier"])
    p.add_argument("--revision", required=True)
    p.add_argument("--repair", choices=ORDINARY, help="pinned repair target for start")
    p.add_argument("--workspace", default=os.environ.get("OLYMPUS_WS") or ".", type=Path)
    p.add_argument("--interval", default=30, type=watch["interval"])
    p.add_argument("--detach", action="store_true", help="elect one background worker in this workspace")
    args = p.parse_args()
    if not re.fullmatch("[0-9a-f]{64}", args.revision):
        p.error("--revision requires the full verified SHA-256")
    if args.action != "start" and args.repair or args.action == "status" and args.detach:
        p.error("only start takes --repair; only start/resume take --detach")
    seq = Sequence(args.workspace, args.draft, args.revision)
    if args.action == "status":
        seq.load()
        with watch["lock"](str(seq.path), "qc-ledger", nonblocking=True) as free:
            print(json.dumps({**seq.state, "workerActive": not free,
                              "ledger": str(seq.path), "log": str(seq.log)}, indent=2))
        return 0
    if os.environ.get("OLYMPUS_READONLY", "").lower().strip() not in {"", "0", "false", "no", "off"}:
        p.error("OLYMPUS_READONLY is set")
    if os.environ.get("OLYMPUS_WEB_DRY", "").lower().strip() not in {"", "0", "false", "no", "off"}:
        p.error("OLYMPUS_WEB_DRY is set")
    if not (seq.workspace / "handoff.md").is_file():
        p.error("--workspace must contain the challenge handoff.md")
    # This lock is per draft on this host, including across worktrees and revisions.
    with watch["lock"](args.draft, "ordinary-qc", nonblocking=True) as owner:
        if not owner:
            print("An ordinary QC worker already owns this draft.")
            return 0
        seq.load(create=args.action == "start", repair=args.repair)
        if args.detach:
            argv = [sys.executable, str(Path(__file__).resolve()), "resume", args.draft,
                    "--revision", args.revision, "--workspace", str(seq.workspace), "--interval", str(args.interval)]
            # Start after releasing the election lock so the child may take it.
        else:
            with watch["lock"](str(seq.path), "qc-ledger"):
                seq.prepare_resume()
                return seq.run(args.interval)
    with seq.log.open("a", encoding="utf-8") as log:
        child = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=log,
                                 stderr=subprocess.STDOUT, start_new_session=True, close_fds=True)
    for _ in range(40):
        with watch["lock"](str(seq.path), "qc-ledger", nonblocking=True) as free:
            if not free:
                print(f"QC watcher active. Ledger: {seq.path}")
                return 0
        if child.poll() is not None:
            print(f"Watcher exited with {child.returncode}. Ledger: {seq.path}, log: {seq.log}")
            return child.returncode
        time.sleep(0.05)
    print(f"Watcher PID {child.pid} starting. Ledger: {seq.path}, log: {seq.log}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError) as exc:
        sys.exit(str(exc))
