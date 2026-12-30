"""finish-checks.py against a fake olympus.sh: no network, no tokens. python3 -m unittest test_finish_checks (from this folder)"""
import json, os, subprocess, sys, tempfile, unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "finish-checks.py")
ORDER = ["descriptionQuality", "verifySolution", "solutionQuality", "verifyFairness", "verifyTests", "verifyFlakiness"]
KEYS = ORDER + ["rewardHacking"]
WORKER = r'''
import json, os, sys
p = os.environ["FAKE_STATE"]; s = json.load(open(p)); s["log"].append("qc-watch " + " ".join(sys.argv[1:])); end = "ordinary_complete"
for k in ''' + repr(ORDER) + r''':
    if s["rows"][k] == "stale":
        s["log"].append("ordinary " + k); s["rows"][k] = s["fails"].get(k, "PASS")
        if s["rows"][k] != "PASS": print(json.dumps(dict(status="needs_repair", check=k))); end = None; break
json.dump(s, open(p, "w"))
if end: print(json.dumps(dict(status=end)))
sys.exit(0 if end else 1)
'''
FAKE = r'''
import json, os, sys
p = os.environ["FAKE_STATE"]; s = json.load(open(p)); a = sys.argv[1:]; s["log"].append(" ".join(a))
rows, gates = s["rows"], s["gates"]
def result(key): return s["fails"].get(key, "PASS")
if a[0] == "status":
    print("STATUS STEP CHECK VERDICT STALE FRESH")
    for k, v in rows.items():
        print("running 1 %s -" % k if v == "running" else "completed 1 %s PASS STALE ?" % k if v == "stale" else "completed 1 %s %s ?" % (k, v))
        if v == "running": rows[k] = result(k)
    if "board2" in s: rows.update(s.pop("board2"))
elif a[0] == "run-one":
    if a[2] in s["held"]: print(s.get("words", "NOT STARTED: Error: %s is HOLD: another check runs" % a[2])); s["held"].remove(a[2])
    else: rows[a[2]] = "running"; print("STARTED %s (balance 10 -> 9, spent 1)" % a[2])
elif a[0] == "findings": print(json.dumps(dict(authorReport=dict(summary="Found 1.", blocking=[dict(where="a.rs:1", text=["THE REASON"])], notBlocking=[]))))
elif a[0] in ("prechecks-run", "scopegate-run"): gates["prechecks" if a[0][0] == "p" else "scopeGate"] = "pass"; print("STARTED")
elif a[0] == "scopegate": print("scope gate: inFlight=false")
elif a[:3] == ["platform", "problems", "view"]:
    print(json.dumps(dict(latestVersion=dict(specHash="a" * 64), checks=dict(stages=[], readiness=dict(criteria=[dict(id=k, status="pass", stale=v == "stale") for k, v in gates.items()])))))
elif a[:3] == ["platform", "problems", "edit"]:
    for k, v in zip(("Task Prompt", "Dockerfile", "Test Patch", "Solution Patch"), s["upload"]): print(k, "pushed", v)
    rows.update({k: "stale" for k in ("verifySolution", "verifyFairness")}); gates["scopeGate"] = "stale"
elif a[0] == "reeval": print("re-eval v0: eligible=true runs=7 cost=34")
json.dump(s, open(p, "w"))
'''


class FinishChecks(unittest.TestCase):
    def run_it(self, *args, rows=None, gates=None, fails=None, held=(), upload=("yes",) * 4, **more):
        with tempfile.TemporaryDirectory() as d:
            state = dict(log=[], rows={**dict.fromkeys(KEYS, "PASS"), **(rows or {})}, gates=dict(prechecks="pass", scopeGate="pass", **(gates or {})) if not gates else gates,
                         fails=fails or {}, held=list(held), upload=list(upload), **more)
            os.makedirs(f"{d}/fp")
            with open(f"{d}/state.json", "w") as f: json.dump(state, f)
            with open(f"{d}/fake.py", "w") as f: f.write(FAKE)
            with open(f"{d}/olympus.sh", "w") as f: f.write(f'exec "{sys.executable}" "{d}/fake.py" "$@"\n')
            with open(f"{d}/qc.py", "w") as f: f.write(WORKER)
            env = dict(os.environ, QC_WATCH=f"{d}/qc.py", OLYMPUS_SH=f"{d}/olympus.sh", FAKE_STATE=f"{d}/state.json", FINISH_POLL_S="0")
            r = subprocess.run([sys.executable, SCRIPT, "kh7test", *args], cwd=d, env=env, capture_output=True, text=True, timeout=60)
            with open(f"{d}/state.json") as f: log = json.load(f)["log"]
            self.assertFalse([l for l in log if any(w in l for w in ("rollout", "reeval-run", "trialqa", "submit"))], "only the user starts these")
            return r.returncode, r.stdout + r.stderr, [l for l in log if l.split()[0] in ("ordinary", "run-one", "prechecks-run", "scopegate-run")], [l for l in log if l.startswith("qc-watch")]

    def test_a_green_board_starts_nothing(self):
        code, out, started, worker = self.run_it()
        self.assertEqual((code, started), (0, []), out)
        self.assertIn("GREEN", out)

    def test_stale_checks_run_in_the_standing_order(self):
        code, out, started, worker = self.run_it(rows={"rewardHacking": "stale", "verifyFairness": "stale", "verifySolution": "stale"}, gates=dict(prechecks="stale", scopeGate="stale"))
        self.assertEqual(code, 0, out)
        self.assertEqual([l.split()[2] if l.startswith("run-one") else l.split()[1] if l.startswith("ordinary") else l.split()[0] for l in started],
                         ["verifySolution", "verifyFairness", "rewardHacking", "prechecks-run", "scopegate-run"])

    def test_it_stops_at_the_first_failure_and_says_why(self):
        code, out, started, worker = self.run_it(rows={"solutionQuality": "stale", "verifyFairness": "stale"}, fails={"solutionQuality": "FAIL"})
        self.assertEqual(code, 1)
        self.assertEqual(len(started), 1)
        self.assertIn("THE REASON", out)
        self.assertIn("STOP qc-watch: needs_repair solutionQuality", out)

    def test_the_worker_gets_the_live_revision_and_the_repair(self):
        code, out, started, worker = self.run_it("--repair", "verifyFairness", rows={"verifyFairness": "stale"})
        self.assertEqual(code, 0, out)
        self.assertEqual(worker, ["qc-watch start kh7test --revision " + "a" * 64 + " --interval 5 --repair verifyFairness"])

    def test_a_running_check_is_waited_for_and_not_started_again(self):
        code, out, started, worker = self.run_it(rows={"rewardHacking": "running"})
        self.assertEqual((code, started), (0, []), out)

    def test_a_refusal_is_printed_and_tried_again(self):
        code, out, started, worker = self.run_it(rows={"rewardHacking": "stale"}, held=["rewardHacking"])
        self.assertEqual((code, len(started)), (0, 2), out)
        self.assertIn("not started: NOT STARTED: Error: rewardHacking is HOLD", out)

    def test_an_endless_refusal_stops(self):
        code, out, started, worker = self.run_it(rows={"rewardHacking": "stale"}, held=["rewardHacking"] * 9)
        self.assertEqual((code, len(started)), (1, 4), out)
        self.assertIn("STOP rewardHacking did not start", out)

    def test_an_unknown_outcome_is_never_tried_again(self):
        code, out, started, worker = self.run_it(rows={"rewardHacking": "stale"}, held=["rewardHacking"] * 9, words="OUTCOME NOT KNOWN: Error: the connection was cut")
        self.assertEqual((code, len(started)), (1, 1), out)

    def test_the_upload_comes_first_and_its_stale_checks_after(self):
        code, out, started, worker = self.run_it("--upload")
        self.assertEqual(code, 0, out)
        self.assertEqual([l.split()[1] for l in started if l.startswith("ordinary")], ["verifySolution", "verifyFairness"])
        self.assertEqual(started[-1].split()[0], "scopegate-run")

    def test_an_upload_that_does_not_come_back_identical_stops_everything(self):
        code, out, started, worker = self.run_it("--upload", rows={"verifyTests": "stale"}, upload=("yes", "yes", "NO", "yes"))
        self.assertEqual((code, started, worker), (1, [], []), out)

    def test_without_an_id_it_only_explains_itself(self):
        r = subprocess.run([sys.executable, SCRIPT], capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("never starts an agent run", r.stderr)


if __name__ == "__main__":
    unittest.main()
