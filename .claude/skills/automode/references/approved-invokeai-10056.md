# What Shipd approved for InvokeAI #10056

Shipd accepted problem `kh778yv10de5ycxdehc7053h5x8kaknw` as final (`accepted_as_final`, version 1) on 5 Dec 2026, after the fourth Trial QA round passed with no findings. The official pools were **Orion 1/4 (25%) and Vega 0/4**. The solving Orion reached 2,068,595 tokens against a 256K floor. The drive used 56 graded runs, 32 of them re-evaluations, and four Trial QA rounds at 30 tokens each. A Claude session took the draft over from a Codex session midway. [Final handoff](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md) · [Accepted deliverables](https://github.com/nabeel-source/Olympus-subs/tree/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/deliverables) · [Issue](https://github.com/invoke-ai/InvokeAI/issues/10056)

The task: a reset working-memory calibration run keeps its key refused (404) while its receipt can still be replayed or any of its queue items survives, including across a restart. The key is available again once both are gone. A later normal calibration frees the space the reset used.

## Keep the bytes that make a re-evaluation possible

The Codex session rewrote the description, which made the old graded batch ineligible for re-evaluation. The old 905-character prompt was recovered byte for byte from the trajectories of four old Orion runs, which all quoted the same text. A fresh cohort on an interim 588-character prompt then solved Orion 4/4. The author replayed both batches against the revised tests. Only the old batch could reach the target, so the old prompt was restored at 906 bytes, its trailing newline included. Its eight runs became eligible again. [Re-eval lost and prompt recovered](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L17-L34) · [Fresh cohort, Orion 4/4](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L59-L63) · [Replay and restore decision](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L110-L131)

- A re-evaluation needs the description, Dockerfile and upstream pin to be byte-identical to the graded batch. `test.patch` and `solution.patch` may change.
- **The category is not part of eligibility.** The `category_alignment` precheck moved between `bugfix` and `feature_request` as the prompt changed.
  - `olympus.sh platform problems edit` refuses `--category`, and its refusal names the CLI's own command. Call the CLI by the full path `"$OLY" source` prints, because a bare `shipd` in a cloud shell can reach the browser helper. Push only while nothing is in flight: the raw push skips the guards of `olympus.sh push`.
  - Then confirm the four hashes are unchanged. Every quality check stayed fresh here, but the prechecks and the Scope Gate must run again: `category_alignment` stays FAILED until they do. Ask the user, then run `"$OLY" prechecks-run <ID> --force` and `"$OLY" scopegate-run <ID> --force`. [The push to bugfix](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L89-L90) · [and back](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L137-L139)
- The CLI offer read `eligible=false, reason=no_runs` throughout. The user started every re-evaluation from the signed-in Rollouts panel.
- Never start fresh agents while a re-evaluation is the plan, because a fresh batch can dismiss the offer.
- **What grounds a test follows the exact prompt bytes.** Under the interim 588-character prompt, which promised key reuse only "on a healthy SQLite installation", one candidate split was rejected as ungrounded: reusing a forgotten key while a non-default queue integration is configured. The restored 905-character prompt has no SQLite qualifier. After the restore, Test Quality required the related case: a reset run's items keep its key refused through an existing queue integration, and the key is reusable once they are deleted.

## Every re-evaluation landed as the replay predicted

There were four re-evaluations, and each one's verdicts landed as predicted, run by run. The prediction came from a grader-style replay of every archived patch:

1. Apply the solver's patch at the pin.
2. Reset every test file to the pin. That means each file `test.patch` touches and each base-mode target `test.sh` runs. The platform restores the pin's test files, so a solver's edit to an upstream test is discarded.
3. Apply `test.patch`.
4. Run `test.sh base` and `test.sh new`.

Run the pin and the reference as controls. The replay here reset only the files `test.patch` touches, and that missed one failure. In round 1, Vega #5 had edited an upstream runner test that base mode runs. The platform restored the file, and that base test failed. The run's verdict still matched, because Vega #5 failed grounded new tests too.

**Matching runs.** Several runs can share one label. In `runs view --json .runs[]`, three runs read `Orion #1 · re-eval 1`, and two each read `re-eval 2` and `re-eval 3`. N is each run's own `reEvalRound`, so the handoff's rounds r2 to r4 show on the board as re-eval 1 to 3. Match each copy to its archived patch by `.output.filesModified`, `.output.solutionLOC` and `.output.sequenceLength`, never by label.

Predictions and landings: [r1](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L80-L96) · [r2](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L127-L141) · [r3](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L155-L163) · [r4](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L184-L189)

Every test that split the solvers in the final pools had a stated basis, and the bases differed:

- **Pin behaviour, in base mode.** A previous GPU's unreadable store file must not block keyed calibration on this GPU, nor turn a reset on this GPU into a 409. These split Orion #2, Orion #3 and Vega #5. An existing queue integration still receives asynchronous submissions, which the old prompt also states. That split Orion #3 and the Orion probe.
- **A prompt sentence, in new mode.** Leftover retry work of a reset run must not count for its replacement: "An old calibration item waiting to be retried still counts. None of these items should be accepted when calibrating." The pin fails these tests. They split Vega #5 to #7.
- **A contract the repository documents, in new mode.** A keyed repeat beside this GPU's own unusable store file answers 409, not a reset 404. This is the only test Vega #4 failed, so it is what kept Vega at 0/4. It also failed Vega #6 and #7. (Vega 0/4 was how this case went, not a target: the test pins a documented contract, and Vega has no cap. See the standing rule at the top of SKILL.md.)

## Each Trial QA round found a new class of defect

| Round | Verdict | What it found | Repair |
| --- | --- | --- | --- |
| 1 | FAILED | Three test gaps. The race test deleted committed retries before the key was asked again; no test covered unrecorded items, or cleanup through a measurement save. Vega #6 was ruled `FAIL_FALSE_PASS`. | Tests for the first two. The old prompt promises cleanup only "on a subsequent normal calibration", so restoring it dropped the third. |
| 2 | FAILED | One critical unfair test. A worker test admitted the held item on one service instance and reported its windows through another that never admitted it. No real caller splits a worker that way, and a restart cancels in-progress items. Vega #4 was ruled `FAIL_UNFAIR_TEST`. | The worker reports through the instance that admitted the item. The reset and the replacement go through a second instance on the same store root, modelling a worker process that outlives another process's reset. |
| 3 | FAILED | A critical defect in the **reference**, plus a test gap. When the current GPU's own store file was unusable (newer schema or invalid JSON), a keyed repeat got 404 "was reset". The repo documents 409 for an unusable store: `_find_run` skipped the unreadable file, the run looked gone, and a surviving receipt read as a reset. Vega #4, which gave the same 404, was ruled `FAIL_FALSE_PASS`. | The reference answers 409 and leaves the file untouched. A new test covers the running and reopened service, two unusable forms, and either an item or only the receipt kept. |
| 4 | PASSED | Nothing. Orion #1 was `PASS_VERIFIED` for the third time, and the seven other runs were `FAIL_VERIFIED`. | — |

The round-three repair overreached once. The first fix checked every device class's file, so another GPU's unreadable file turned this GPU's genuine reset 404 into a 409. Solution Quality caught it. The fix was narrowed to the current class, and a base-mode regression test pinned the 404 beside another class's unusable file. Test Quality then asked for the receipt-only case. Each repair was replayed against Orion #1 before the push, so the verified solve was never lost. [Trial QA rounds 2-4 and repairs](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/handoff.md?plain=1#L148-L196)

## What would have saved rounds 2 and 3

Both defects were findable locally before 30 tokens were spent:

- **Test realism.** For every test, ask whether a real caller can produce its setup sequence. Here the same process admits, records and observes an item, and a restart cancels in-progress items. A test that reaches its state only by splitting one actor across instances is unfair even when the scenario it models is grounded. The author had rated this test low risk after checking only the grounding sentence.
- **Attack the reference on its error paths.** For every error state the repository documents, run the reference and compare with the documented answer. Here that means an unusable store (newer schema, invalid JSON), restart and reopen, and receipt-only versus item-only leftovers. Do it for the current device class and for another class separately. Trial QA probes the reference the same way, and a wrong answer there is a critical finding against the author.
Two more lessons cost no Trial QA round here:

- **Scope a reference fix to the finding.** Add a regression test for the neighbouring case the fix must not change, in base mode when the pin already has that behaviour. The round-3 fix overreached, and Solution Quality caught it before the next re-evaluation.
- **Ground the near misses.** This check caused no failure here, but it guards the cap. Orion #2 passed all 45 new tests and failed only two base tests. Had Trial QA ruled those base tests unfair, Orion #2 would have become a pass, and Orion 2/4 breaks the 25% cap. Before firing Trial QA, ground every test that such a near-miss run fails.

## Reading Trial QA on today's platform

- **The findings** are in `runs view --json` at `.falsePositiveCheck.resultSummary.authorReport`. It holds `blocking[]` and `notBlocking[]`; each item has `severity`, `confidence`, `where`, `text[]` and `fields[]`, where a field such as "Suggested change" carries the repair. `.trials`, `.findings` and `.testRulings` are no longer sent.
  - Before 5 Dec 2026 the drivers counted only those missing fields. Over the failed round-3 report, `trialqa` printed `0 wrong pass(es) and 0 unfair fail(s) of 0 run(s); 0 blocking finding(s) of 0`, while its summary line, read from `authorReport.summary`, said "Found 2 blocking issues". `ledger-sync` wrote no rows at all.
  - `trialqa-verdict`, `trialqa` and `ledger-sync` now read `authorReport`.
- **The ruling on each run** is `.runs[].verdict`. The value changes over the run's life:
  - A fresh run carries the grader's verdict: `PASS_LEGITIMATE`, or a failure such as `FAIL_REGRESSION`, `FAIL_MISSED_REQUIREMENT` or `FAIL_AMBIGUOUS_TASK`.
  - A re-evaluation copy lands as `PASS_UNVERIFIED` or `FAIL_UNVERIFIED`.
  - Trial QA then rewrites it. `PASS_VERIFIED` and `FAIL_VERIFIED` mean the run was graded correctly. `FAIL_FALSE_PASS` is a wrong pass, and `FAIL_UNFAIR_TEST` is an unfair fail.
  - A solve is any `PASS_*` verdict (fault `pass`), and the server's pools count it so. Before 5 Dec 2026, `replay`, `trialqa-gate` and `rollouts-wait` counted only `PASS_LEGITIMATE`, so after a re-evaluation they found no solve.
- `trialqa-verdict` lists every live run (completed, not stale, not scratched) with its verdict and sequence length. It prints the findings only on FAILED. `ledger-sync` turns each blocking finding and each live wrong pass or unfair fail into an OPEN row, rulings on earlier rounds' runs into TRIAGE rows, and keeps each wrong-pass patch in `fp/flagged/`. Each run's reasoning is in its `.output.summary`. A run can be ruled a false pass with no finding naming it, so read both lists.
- `trialqa-wait` returns after 100 seconds. Loop it until the state is no longer `running`.
- `platform runs view <ID>` takes the problem ID, not a run ID.

## Platform mechanics observed

- **After submit:** the problem kept reading `draft` while Shipd verified the submission. An early read named the step "Assembling bundle". The watch log then recorded "Building the delivery recipe" and "Building + grading the delivery bundle". The status then read `accepted` with state `accepted_as_final`. Verification took about seven minutes here, though the page says 10 to 40. Do not submit again or push while it verifies. [Watch log](https://github.com/nabeel-source/Olympus-subs/blob/70ba65cae2eb6fbef3f9c67be7fe20496dd46bc2/invokeai-10056/fp/submit-verify.log)
- **The precheck's sequence prediction** (about 199K here) is an estimate. The four measured Orion runs on the 905-character prompt read 1.45M to 2.07M.
- **Working directory:** `cd` into the challenge notebook directory before any `olympus.sh` command. Most commands read `deliverables/` and write `fp/` relative to the current directory, and `OLYMPUS_WS` redirects only a few of them. Run from the repository root, they drop stray `fp/` files there or act on the root's unrelated `deliverables/`.
