"""Offline integration tests for the resumable Shipd watcher."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest


WATCH = Path(__file__).resolve().parents[1] / "watch-run.py"
DRAFT = "draft-one"
ORIGINAL = "# Submission handoff\n\nTarget 256,000 tokens.\n\nKeep this line — including the dash.\n"

# Each read takes the next prepared response. The last response repeats.
FAKE_CLI = '''#!/usr/bin/env python3
import fcntl
import json
import os
from pathlib import Path
import sys
import time

root = Path(os.environ["WATCH_TEST_DIR"])
args = sys.argv[1:]
with (root / "fake.lock").open("a") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    with (root / "calls.jsonl").open("a") as log:
        log.write(json.dumps(args) + "\\n")
    assert len(args) == 4 and args[-1] == "--json", args
    assert args[:2] in (["runs", "list"], ["checks", "view"], ["problems", "view"], ["image", "status"]), args
    data = root / ("responses-" + "-".join(args[:3]) + ".json")
    queue = json.loads(data.read_text())
    response = queue[0]
    if len(queue) > 1:
        data.write_text(json.dumps(queue[1:]))
if response.get("pause"):
    (root / "entered").touch()
    deadline = time.monotonic() + 10
    while not (root / "release").exists():
        if time.monotonic() >= deadline:
            sys.exit("test did not release fake read")
        time.sleep(0.01)
if response.get("error"):
    sys.exit(response["error"])
print(json.dumps(response["result"]))
'''


def run_row(run, status="running", verdict=None, length=None):
    return {
        "id": run, "status": status, "verdict": verdict, "stale": False,
        "output": {"sequenceLength": length},
    }


def check_row(job, status="running", verdict=None):
    return {"jobId": job, "status": status, "stale": False, "output": {"verdict": verdict}}


class WatchRunTests(unittest.TestCase):
    def prepare_gates(self, *hashes, stale=False, override=False, image_ready=True):
        keys = ("verifyTests", "verifySolution", "verifyFlakiness", "descriptionQuality",
                "solutionQuality", "rewardHacking", "verifyFairness")
        checks = {key: check_row(key, "completed", "PASS") for key in keys}
        checks["verifyFairness"]["stale"] = stale
        checks["_verifyFairnessOverridden"] = {"note": "cleared"} if override else None
        board = {"version": 0, "dynamicChecks": checks, "scopeGate": {"freshPass": True},
                 "readiness": {"criteria": [{"id": k, "status": "pass", "stale": False}
                                            for k in ("prechecks", "scopeGate", "dynamicChecks")]}}
        self.prepare("checks-view", {"result": board})
        self.prepare("problems-view", *({"result": {"_id": DRAFT, "latestVersion": {
            "_id": "version-a", "version": 0, "specHash": h}}} for h in hashes))
        self.prepare("image-status", {"result": {"version": 0, "gate": {"ready": image_ready},
                     "image": {"hasImage": True, "imageId": "built-image", "stale": False}}})

    def test_readiness_stays_quiet_and_receipt_survives_restart(self):
        self.invoke("register", DRAFT, "--condition", "ready")
        self.prepare_gates("a", stale=True)
        self.assertEqual(self.observe(), [])
        self.assertEqual(self.calls(), [["checks", "view", DRAFT, "--json"]])
        self.prepare_gates("a", image_ready=False)
        self.assertEqual(self.observe(), [])
        self.prepare_gates("a", "b")
        self.assertEqual(self.observe(), [])
        self.prepare_gates("b", stale=True, override=True)
        ready, = self.observe()
        self.assertEqual((ready["revision"], ready["version"], ready["terminal"]), ("b", 0, True))
        self.assertTrue(ready["link"].endswith(DRAFT))
        self.invoke("acknowledge", "--condition", "ready", "--revision", "a", code=1)
        self.invoke("acknowledge", "--condition", "ready", "--revision", "b")
        reads = self.calls()
        self.invoke("register", DRAFT, "--condition", "ready")
        self.assertEqual(self.observe(), [])
        self.assertEqual(self.calls(), reads)

    def test_quality_requires_seven_fresh_passes_even_after_an_override(self):
        self.invoke("register", DRAFT, "--condition", "quality")
        self.prepare_gates("c", stale=True, override=True)
        self.assertEqual(self.observe(), [])
        self.prepare_gates("c")
        done, = self.observe()
        self.assertTrue(done["terminal"])
        self.prepare_gates("d", stale=True)
        self.assertEqual(self.observe(), [])
        self.invoke("acknowledge", "--condition", "quality", "--revision", "c", code=1)

    def test_conditions_do_not_enter_older_clients_exact_job_block(self):
        self.invoke("register", DRAFT, "--check", "solutionQuality", "--job", "job-a")
        self.invoke("register", DRAFT, "--condition", "ready")
        self.prepare_gates("c", stale=True)
        text = self.handoff.read_text()
        jobs = text.split("<!-- shipd-watch-run:start -->")[1].split("<!-- shipd-watch-run:end -->")[0]
        conditions = text.split("<!-- shipd-watch-condition:start -->")[1]
        self.assertNotIn('"condition"', jobs)
        self.assertIn('"job": "job-a"', jobs)
        self.assertIn('"condition": "ready"', conditions)

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.handoff = self.root / "handoff.md"
        self.handoff.write_text(ORIGINAL)
        fake = self.root / "shipd"
        fake.write_text(FAKE_CLI)
        fake.chmod(0o755)
        self.env = {
            **os.environ, "PATH": str(self.root) + os.pathsep + os.environ["PATH"],
            "SHIPD_CLI": str(fake), "WATCH_TEST_DIR": str(self.root),
        }
        self.prefix = [sys.executable, str(WATCH), "--handoff", str(self.handoff)]

    def invoke(self, *args, code=0):
        p = subprocess.run(
            [*self.prefix, *args], env=self.env, capture_output=True, text=True, timeout=12
        )
        self.assertEqual(p.returncode, code, (args, p.stdout, p.stderr))
        return p.stdout

    def observe(self, *args, code=0):
        return [json.loads(line) for line in self.invoke("resume", *args, code=code).splitlines()
                if line.startswith("{")]

    def prepare(self, command, *responses, draft=DRAFT):
        path = self.root / ("responses-" + command + "-" + draft + ".json")
        path.write_text(json.dumps(responses))

    def calls(self):
        path = self.root / "calls.jsonl"
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def test_run_survives_restart_and_acknowledgement_preserves_handoff(self):
        self.invoke("register", DRAFT, "--run", "run-a")
        self.assertEqual(self.calls(), [])
        self.invoke("acknowledge", "--run", "run-a", code=1)
        self.prepare("runs-list", {"result": [run_row("run-a")]})
        running, = self.observe()
        self.assertEqual((running["run"], running["status"], running["terminal"]),
                         ("run-a", "running", False))
        # Simulate actual handoff notes written between monitoring sessions.
        note = "\n## Quality checks\n\nKeep this later note.\n"
        with self.handoff.open("a") as stream:
            stream.write(note)
        self.prepare("runs-list", {"result": [
            run_row("other", "completed", "PASS_LEGITIMATE", 300000),
            run_row("run-a", "completed", "FAIL_MISSED_REQUIREMENT", 201535),
        ]})
        done, = self.observe("--wait", "--interval", "0.01")
        self.assertEqual((done["draft"], done["run"], done["verdict"], done["sequenceLength"],
                          done["terminal"]), (DRAFT, "run-a", "FAIL_MISSED_REQUIREMENT", 201535, True))
        count = len(self.calls())
        self.assertEqual(self.observe(), [done])
        self.invoke("acknowledge", "--run", "run-a")
        self.assertEqual(self.observe(), [])
        self.assertEqual(len(self.calls()), count)
        self.assertIn(ORIGINAL, self.handoff.read_text())
        self.assertIn(note, self.handoff.read_text())

    def test_missing_run_never_borrows_another_runs_verdict(self):
        self.invoke("register", DRAFT, "--run", "wanted")
        self.prepare("runs-list", {"result": [run_row("other", "completed", "PASS_LEGITIMATE", 310000)]})
        observed = self.observe("--wait", "--interval", "0.01", code=1)
        self.assertFalse(any(row.get("terminal") or row.get("verdict") for row in observed))
        self.invoke("acknowledge", "--run", "wanted", code=1)
        self.assertEqual(self.calls(), [["runs", "list", DRAFT, "--json"]])

    def test_replaced_check_never_borrows_another_jobs_verdict(self):
        self.invoke("register", DRAFT, "--check", "solutionQuality", "--job", "old")
        latest = {"solutionQuality": check_row("replacement", "completed", "PASS"),
                  "testQuality": check_row("old", "completed", "FAIL")}
        self.prepare("checks-view", {"result": {"dynamicChecks": latest}})
        observed = self.observe("--wait", "--interval", "0.01", code=1)
        self.assertFalse(any(row.get("terminal") or row.get("verdict") for row in observed))
        self.invoke("acknowledge", "--job", "old", code=1)
        self.assertEqual(self.calls(), [["checks", "view", DRAFT, "--json"]])

    def test_transient_read_errors_do_not_consume_subscription(self):
        self.invoke("register", DRAFT, "--check", "testQuality", "--job", "job-a")
        self.prepare("checks-view", {"error": "temporarily unavailable"})
        self.observe(code=1)
        self.invoke("acknowledge", "--job", "job-a", code=1)
        complete = {"dynamicChecks": {"testQuality": check_row("job-a", "completed", "PASS")}}
        self.prepare("checks-view", {"error": "temporarily unavailable"}, {"result": complete})
        observations = self.observe("--wait", "--interval", "0.01")
        end = observations[-1]
        self.assertEqual((end["check"], end["job"], end["verdict"], end["terminal"]),
                         ("testQuality", "job-a", "PASS", True))
        self.invoke("acknowledge", "--job", "job-a")
        self.assertEqual(len(self.calls()), 3)

    def test_independent_subscriptions_are_deduplicated_and_acknowledged_individually(self):
        for _ in range(2):
            self.invoke("register", DRAFT, "--run", "first")
        self.invoke("register", "draft-two", "--check", "solutionQuality", "--job", "second")
        self.prepare("runs-list", {"result": [run_row("first", "completed", "PASS_LEGITIMATE")]})
        self.prepare("checks-view", {"result": {"dynamicChecks": {
            "solutionQuality": check_row("second", "completed", "FAIL"),
        }}}, draft="draft-two")
        rows = self.observe()
        self.assertCountEqual([(r["draft"], r.get("run") or r.get("job"), r["verdict"]) for r in rows],
                              [(DRAFT, "first", "PASS_LEGITIMATE"), ("draft-two", "second", "FAIL")])
        self.invoke("acknowledge", code=1)
        self.invoke("acknowledge", "--run", "first")
        remaining, = self.observe()
        self.assertEqual(remaining["job"], "second")
        self.invoke("acknowledge", "--job", "second")
        self.assertEqual(self.observe(), [])
        self.assertEqual(len(self.calls()), 2)

    def test_wait_for_two_runs_reads_one_board_per_poll(self):
        self.invoke("register", DRAFT, "--run", "a")
        self.invoke("register", DRAFT, "--run", "b")
        a_running, b_running = run_row("a"), run_row("b")
        a_done = run_row("a", "completed", "PASS_LEGITIMATE", 275000)
        b_done = run_row("b", "completed", "FAIL_MISSED_REQUIREMENT", 260000)
        self.prepare("runs-list", {"result": [a_running, b_running]},
                     {"result": [a_done, b_running]}, {"result": [a_done, b_done]})
        reports = self.observe("--wait", "--interval", "0.01")
        self.assertCountEqual([(r["run"], r["status"]) for r in reports],
                              [("a", "running"), ("b", "running"), ("a", "completed"), ("b", "completed")])
        self.assertEqual(len(self.calls()), 3)

    def test_wait_recovers_after_a_longer_status_outage(self):
        self.invoke("register", DRAFT, "--run", "delayed-read")
        complete = run_row("delayed-read", "completed", "FAIL_MISSED_REQUIREMENT", 270000)
        self.prepare("runs-list", *[{"error": "service unavailable"} for _ in range(5)],
                     {"result": [complete]})
        rows = self.observe("--wait", "--interval", "0.01")
        terminal = [row for row in rows if row["terminal"]]
        self.assertEqual([(r["run"], r["verdict"], r["sequenceLength"]) for r in terminal],
                         [("delayed-read", "FAIL_MISSED_REQUIREMENT", 270000)])
        self.assertEqual(len(self.calls()), 6)

    def test_replaced_check_does_not_interrupt_an_independent_running_job(self):
        self.invoke("register", DRAFT, "--check", "solutionQuality", "--job", "old")
        self.invoke("register", DRAFT, "--run", "healthy")
        self.prepare("checks-view", {"result": {"dynamicChecks": {
            "solutionQuality": check_row("replacement", "completed", "PASS"),
        }}})
        self.prepare("runs-list", {"result": [run_row("healthy")]}, {"result": [
            run_row("healthy", "completed", "FAIL_MISSED_REQUIREMENT", 268000),
        ]})
        rows = self.observe("--wait", "--interval", "0.01", code=1)
        old = [record for record in rows if record.get("job") == "old"]
        self.assertTrue(old)
        self.assertFalse(any(record["terminal"] or record.get("verdict") for record in old))
        healthy = [record for record in rows if record.get("run") == "healthy" and record["terminal"]]
        self.assertEqual([(r["verdict"], r["sequenceLength"]) for r in healthy],
                         [("FAIL_MISSED_REQUIREMENT", 268000)])
        self.invoke("acknowledge", "--run", "healthy")
        self.invoke("acknowledge", "--job", "old", code=1)

    def test_completed_run_stays_pending_until_its_verdict_is_published(self):
        self.invoke("register", DRAFT, "--run", "late-result")
        pre_result = {"result": [run_row("late-result", "completed")]}
        self.prepare("runs-list", pre_result)
        before, = self.observe()
        self.assertIsNone(before.get("verdict"))
        self.assertFalse(before["terminal"])
        self.invoke("acknowledge", "--run", "late-result", code=1)
        self.prepare("runs-list", pre_result, {"result": [
            run_row("late-result", "completed", "PASS_LEGITIMATE", 260100),
        ]})
        rows = self.observe("--wait", "--interval", "0.01")
        published = [row for row in rows if row["terminal"]]
        self.assertEqual([(r["verdict"], r["sequenceLength"]) for r in published],
                         [("PASS_LEGITIMATE", 260100)])
        self.invoke("acknowledge", "--run", "late-result")

    def test_refunded_run_without_a_verdict_ends_the_wait(self):
        self.invoke("register", DRAFT, "--run", "lost")
        lost = run_row("lost", "completed", None, 4210711)
        lost["output"]["error"] = "Post-agent/eval phase failed: create sandbox failed"
        self.prepare("runs-list", {"result": [lost]})
        self.assertFalse(self.observe()[0]["terminal"])
        lost["tokensAutoRefunded"] = True
        self.prepare("runs-list", {"result": [lost]})
        rows = self.observe("--wait", "--interval", "0.01")
        self.assertEqual([(r["verdict"], r["sequenceLength"]) for r in rows if r["terminal"]],
                         [("NO_VERDICT_REFUNDED", 4210711)])
        self.invoke("acknowledge", "--run", "lost")

    def test_simultaneous_waiters_share_one_poll(self):
        self.invoke("register", DRAFT, "--run", "race")
        self.prepare("runs-list", {"pause": True, "result": [
            run_row("race", "completed", "PASS_LEGITIMATE", 280000),
        ]})
        args = ["resume", "--wait", "--interval", "0.01"]
        with subprocess.Popen([*self.prefix, *args], env=self.env, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as first:
            try:
                deadline = time.monotonic() + 5
                while not (self.root / "entered").exists():
                    self.assertIsNone(first.poll(), "first waiter ended before reading Shipd")
                    self.assertLess(time.monotonic(), deadline, "fake CLI never received the poll")
                    time.sleep(0.01)
                self.invoke(*args)
            finally:
                (self.root / "release").touch()
            stdout, stderr = first.communicate(timeout=5)
            self.assertEqual(first.returncode, 0, (stdout, stderr))
        self.assertEqual(len(self.calls()), 1)
        final, = self.observe()
        self.assertEqual((final["run"], final["sequenceLength"]), ("race", 280000))


if __name__ == "__main__":
    unittest.main()
