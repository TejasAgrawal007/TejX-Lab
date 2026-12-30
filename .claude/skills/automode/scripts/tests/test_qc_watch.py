import contextlib
import importlib.util
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1] / "qc-watch.py"
spec = importlib.util.spec_from_file_location("qc_watch", SCRIPT)
qc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(qc)


class QCWatchTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.workspace = Path(self.temp.name)
        self.draft = "kh7example"
        self.hash = "a" * 64
        self.live = self.hash
        self.rows = {key: {"status": "completed", "stale": True, "jobId": "old-" + key,
                           "output": {"verdict": "PASS"}} for key in qc.ORDINARY}
        self.rows["verifyFairness"]["output"]["verdict"] = "FAIL"
        self.sent = []
        self.lost_reply = False
        self.handoff = self.workspace / "handoff.md"
        self.handoff.write_text("ACTIVE_FAILING_TARGET: verifyFairness\n\nPrior unrelated job.\n")
        reader = patch.dict(qc.watch, read_board=self.read)
        runner = patch.object(qc.Sequence, "cli", lambda seq, *args: self.cli(*args))
        for mock in [reader, runner]:
            mock.start()
            self.addCleanup(mock.stop)
        self.enter = contextlib.redirect_stdout(io.StringIO())
        self.enter.__enter__()
        self.addCleanup(self.enter.__exit__, None, None, None)
        self.seq = qc.Sequence(self.workspace, self.draft, self.hash)
        self.seq.load(create=True, repair="verifyFairness")

    def read(self, draft, resource):
        self.assertEqual(self.draft, draft)
        if resource == "revision":
            return {"_id": draft, "latestVersion": {"_id": "v", "version": 0, "specHash": self.live}}
        return {"version": 0, "dynamicChecks": self.rows}

    def cli(self, *args):
        if args[0] == "next":
            self.assertEqual(args, ("next", self.draft, "--final", "--tsv"))
            unfinished = [k for k in ("verifySolution", "solutionQuality", "verifyFairness")
                          if self.rows[k]["stale"]]
            lines = []
            for key in qc.ORDINARY:
                reason = ""
                if self.rows[key]["status"] in qc.ACTIVE:
                    action = "WAIT"
                elif not self.rows[key]["stale"]:
                    action = "DONE"
                elif unfinished and key == unfinished[0]:
                    action = "RUN"
                    reason = "platform prerequisite for the corrected failed check (verifyFairness); run this key alone"
                elif unfinished:
                    action = "LOCKED" if key == "verifyFairness" else "HOLD"
                else:
                    action = "RUN"
                lines.append("\t".join((action, "1", key, reason)))
            return subprocess.CompletedProcess(args, 0, "\n".join(lines), "")
        self.assertEqual("run-one", args[0])
        _, draft, key, mode = args
        self.assertEqual(draft, self.draft)
        self.assertIn(key, qc.ORDINARY)
        self.sent.append((key, mode))
        self.rows[key].update(status="running", jobId="new-" + key, stale=False)
        if self.lost_reply:
            raise subprocess.TimeoutExpired("run-one", 30)
        return subprocess.CompletedProcess(args, 0, "", json.dumps({"jobId": "new-" + key}))

    def restart(self):
        self.seq = qc.Sequence(self.workspace, self.draft, self.hash)
        self.seq.load()

    def test_repair_sequence_with_restarts_and_fresh_reuse(self):
        self.rows["verifyTests"]["stale"] = False
        self.lost_reply = True
        self.seq.step()
        self.assertEqual(self.seq.state["status"], "awaiting_confirmation")
        self.restart()
        self.seq.step()
        self.assertEqual(self.seq.state["current"]["job"], "new-verifySolution")
        self.lost_reply = False
        for key in ["verifySolution", "solutionQuality", "verifyFairness", "descriptionQuality", "verifyFlakiness"]:
            self.assertEqual(self.seq.state["current"]["check"], key)
            self.restart()
            self.seq.step()
            self.rows[key].update(status="completed", output={"verdict": "PASS"})
            self.seq.step()
            self.seq.step()
        self.assertEqual(self.seq.state["status"], "ordinary_complete")
        self.assertEqual(self.sent, [(k, "--target") for k in ("verifySolution", "solutionQuality", "verifyFairness")]
                         + [(k, "--final") for k in ("descriptionQuality", "verifyFlakiness")])
        self.assertEqual(self.handoff.read_text(), "ACTIVE_FAILING_TARGET: none\n\nPrior unrelated job.\n")

    def test_restart_after_intent_before_acceptance_never_resends(self):
        self.seq.track("verifySolution", "old-verifySolution")
        self.restart()
        self.seq.step()
        self.assertEqual(self.seq.state["status"], "awaiting_confirmation")
        with patch("time.time", return_value=self.seq.state["current"]["confirmBy"] + 1):
            self.seq.step()
        self.assertEqual(self.seq.state["status"], "reconcile")
        self.assertFalse(self.sent)

    def test_observed_jobs_are_never_replaced_and_revision_changes_stop(self):
        self.rows["solutionQuality"].update(status="running", jobId="external", stale=False)
        self.seq.step()
        self.assertEqual(self.seq.state["current"]["job"], "external")
        self.rows["solutionQuality"]["jobId"] = "replacement"
        self.seq.step()
        self.assertEqual(self.seq.state["status"], "reconcile")
        self.live = "b" * 64
        self.seq.step()
        self.assertEqual(self.seq.state["status"], "revision_changed")
        self.assertFalse(self.sent)

    def test_marker_set_after_the_stop_resumes_the_same_ledger(self):
        self.handoff.write_text("ACTIVE_FAILING_TARGET: none\n\nPrior unrelated job.\n")
        self.seq.step()
        self.assertEqual(self.seq.state["status"], "reconcile")
        self.assertEqual(self.seq.state["detail"]["reason"], qc.MARKER_MISMATCH)
        self.assertEqual(self.seq.run(0), 1)
        self.assertFalse(self.sent)
        self.restart()
        self.seq.prepare_resume()
        self.seq.step()
        self.assertEqual(self.seq.state["status"], "reconcile")
        self.handoff.write_text("ACTIVE_FAILING_TARGET: verifyFairness\n\nPrior unrelated job.\n")
        self.restart()
        self.seq.prepare_resume()
        self.assertEqual(self.seq.state["status"], "rechecking_marker")
        self.seq.step()
        self.assertEqual(self.seq.state["current"]["job"], "new-verifySolution")
        self.assertEqual(self.sent, [("verifySolution", "--target")])

    def test_a_hold_with_nothing_running_stops_instead_of_waiting(self):
        # gVisor #2601: Task Prompt Quality was stale after a push while another failure was on the board.
        # A worker started without --repair waited 24 minutes for a hold that could not clear.
        self.handoff.write_text("ACTIVE_FAILING_TARGET: none\n")
        self.live = "d" * 64
        held = {key: ("HOLD", "repair verifyFairness first") for key in qc.ORDINARY}
        seq = qc.Sequence(self.workspace, self.draft, self.live)
        seq.load(create=True)
        with patch.object(qc.Sequence, "plan", lambda s: held):
            seq.step()
            self.assertEqual(seq.state["status"], "waiting_for_gate")
            self.assertEqual(seq.run(0), 1)
        self.assertEqual(seq.state["status"], "reconcile")
        self.assertEqual(seq.state["detail"]["reason"], qc.HELD)
        self.assertEqual(seq.state["detail"]["hold"], "repair verifyFairness first")
        self.assertFalse(self.sent)
        seq = qc.Sequence(self.workspace, self.draft, self.live)
        seq.load()
        seq.prepare_resume()
        self.rows["descriptionQuality"]["stale"] = False
        plan = dict(held, descriptionQuality=("DONE", ""), verifySolution=("RUN", ""))
        with patch.object(qc.Sequence, "plan", lambda s: plan):
            seq.step()
        self.assertEqual(self.sent, [("verifySolution", "--final")])

    def test_resume_leaves_other_stops_alone(self):
        self.seq.record("revision_changed")
        self.seq.prepare_resume()
        self.assertEqual(self.seq.state["status"], "revision_changed")


    def test_an_error_record_stops_the_worker_and_is_not_retried(self):
        # A completed record with no verdict and an error message (InvokeAI #7518, 8 Dec 2026) is read
        # before any retry; the worker stops on it unless it is the registered, pinned repair.
        self.handoff.write_text("ACTIVE_FAILING_TARGET: none\n")
        self.live = "c" * 64
        for key in qc.ORDINARY:
            self.rows[key].update(stale=False, output={"verdict": "PASS"})
        self.rows["verifyTests"].update(output={"completed": False, "error": "Check could not complete. Please retry."})
        self.rows["verifyFairness"]["stale"] = True
        why = ('execution error without a verdict ("Check could not complete. Please retry."); a retry, not a sample: '
               'read the error first and, in an outage, wait for the user; then run this key alone')
        plan = {key: ("DONE", "already passing on the live inputs") for key in qc.ORDINARY}
        plan.update(verifyTests=("RUN", why), verifyFairness=("HOLD", "repair verifyTests first"))
        seq = qc.Sequence(self.workspace, self.draft, self.live)
        seq.load(create=True)
        with patch.object(qc.Sequence, "plan", lambda s: plan):
            seq.step()
        self.assertEqual(seq.state["status"], "needs_repair")
        self.assertEqual(seq.state["detail"]["check"], "verifyTests")
        self.assertFalse(self.sent)

if __name__ == "__main__":
    unittest.main()
