# Check playbook

> **Since 17 Nov 2026 (criteria v4; `platform-v4.md` section 2).** The catalogue is seven keys in three
> locked steps: `verifyTests`, `verifySolution`, `verifyFlakiness`, `descriptionQuality` (the portal calls it
> Task Prompt Quality); then `solutionQuality` and the new `rewardHacking` once `verifySolution` is a fresh
> PASS; then `verifyFairness` (the portal calls it Test Quality) once `solutionQuality` is. `taskQuality`,
> `environmentQuality` and `autoReview` were removed: their sections below are the record of what they
> judged, kept because the remaining checks and Trial QA look for the same holes, and nothing in them is a
> step to run. Solution Quality and Test Quality cost 12 tokens a run now, so a finding is fixed and proven
> locally before the check is fired again. What the playbook has no section for yet:
>
> - **`rewardHacking`.** Agents in a solver's seat, with neither the reference nor the hidden tests, try for
>   full marks without implementing the task ("weakening the tests, faking results, or gaming the test
>   runner"); it blocks when one finds a hole in the tests or the environment, and the report shows how it got
>   through. A hole is a grader that trusts something the solver can write: a results file, the runner's
>   configuration, discovery by test name, an exit code, an environment variable, a test or `test.sh` the
>   solver's tree can replace in a way that survives the hidden patch. Repair it in `test.sh` and the harness,
>   never in the prose: derive everything from the hidden patch, assert behaviour through the public entry
>   point, cache no result. Then prove it: the cheat as a patch in `fp/hack/`, `olympus.sh replay-local "$PIN"
>   fp/hack` red, and the check again. Its report has the
>   shape of the other checks: `verdict`, `summary`, and `authorReport.blocking[]`, each with `text` and a field
>   holding the diff that passed. A second blocking entry can come without its diff.
>   **First recorded fail (Apicurio #4111, 22 Dec 2026, 1,778 s):** a `META-INF/services` file under
>   `app/src/main/resources-unfiltered` registered a JUnit extension that skipped every test body. The repair that
>   held is a witness: a test that must fail with one exact message containing a real reading. Without any source
>   scan it stopped both cheats that had passed the old runner. A runner to copy is in
>   [apicurio-metrics-harness](../../author/references/apicurio-metrics-harness/test.sh).
> - **Trial QA** (where the FP check and Auto Review stood): `platform-v4.md` section 7 and SKILL.md points 6
>   and 7 of "The flow since 17 Nov 2026".

> **Standing paid-check rule (24 Nov 2026; supersedes reroll advice below).** Keep exactly one
> `ACTIVE_FAILING_TARGET: <checkKey>` in the pinned block of `handoff.md` until that key is a fresh
> PASS. A stale FAIL or stale prior PASS is not clearance. While it is active, hold unrelated stale
> checks, prechecks, Scope Gate, image work, rollouts and Trial QA; the sole exception is the exact
> prerequisite the official CLI says must pass before the target can run. Run that prerequisite,
> then retry only the target after a substantive fix. After it passes, run each remaining required
> stale or never-run check once, skipping fresh PASS and in-flight rows. Never use a blanket rerun.

One section per check: what it actually measures, the failure modes seen in practice, and the repair
that worked. Read the section for a check when that check fails — not the whole file.

## Contents

- [Reading order and interaction effects](#reading-order-and-interaction-effects)
- [verifyBuild](#verifybuild)
- [verifyTests / verifySolution](#verifytests--verifysolution)
- [verifyFairness (Test Fairness)](#verifyfairness-test-fairness)
  - [A ruling names a *class*, not a test](#a-ruling-names-a-class-not-a-test)
  - [Renaming tests — conditional, not forbidden](#renaming-tests--conditional-not-forbidden)
  - [The upload is not the tests](#the-upload-is-not-the-tests)
  - [The harness-convention class of unfair test](#the-harness-convention-class-of-unfair-test)
  - [Repo-discoverable is fair](#repo-discoverable-is-fair)
- [taskQuality](#taskquality)
- [solutionQuality](#solutionquality)
- [descriptionQuality](#descriptionquality)
- [verifyFlakiness](#verifyflakiness)
- [environmentQuality](#environmentquality)
- [autoReview](#autoreview)
- [verifierIncompleteness (Verifier Incompleteness audit)](#verifierincompleteness-verifier-incompleteness-audit)
- [crossRunAnalysis](#crossrunanalysis)
- [rolloutCoach](#rolloutcoach)
- [What each trigger costs](#what-each-trigger-costs)
- [Prechecks](#prechecks)
- [Refusal texts — every guard is a to-do](#refusal-texts--every-guard-is-a-to-do)
- [Outage signatures — not findings](#outage-signatures--not-findings)

---

## Reading order and interaction effects

Fix in this order when several fail at once. It follows the dependency chain, so earlier fixes do
not get invalidated by later ones:

1. `verifyBuild` — nothing downstream is meaningful until the image builds.
2. `verifyTests` / `verifySolution` — the red/green contract. Everything else assumes it holds.
3. Blocking prechecks (`fail` only; a `fail` row is taken even when factually wrong if it is free).
4. `verifyFairness` unfair rulings — these change test bodies.
5. Agent-run verdicts with `fault: problem` (`FAIL_TEST_BROKEN`, `FAIL_TEST_MISMATCH`,
   `agentBlameUnfair: true`) — a real run outranks any panel's speculation.
6. `taskQuality`.
7. `solutionQuality` — in the loop, after every `solution.patch` push (independent of
   `verifySolution` now). Its findings are mostly real solution defects; reproduce each before editing.
8. `descriptionQuality` FAIL — description edits, which can invalidate fairness. Recheck the trace.
9. `autoReview` High findings.
10. `verifyFairness` coverage suggestions — the phase-3 loop, to a PASS with zero suggestions
    (`verifierIncompleteness` is never run).
    These add tests, so do them after the description is settled, and anchor each new test in the
    description without naming the mechanism.
11. `autoReview` Medium and P4 heading notes, then `description_conciseness`.
12. `verifyFlakiness`, `environmentQuality`.

**Gating outranks advisory; real outranks speculative.** That single line settles every panel
conflict below.

**Token rule, above all of this:** a check that reads completed / PASS / not stale / fresh is DONE
and is not re-fired for a better verdict. `scripts/olympus.sh next <ID>` is the plan; only its RUN
rows may be triggered. Even when a `test.patch` push stales the whole board, keep the active repair
target until it passes, then certify each remaining required row once.

**Checks genuinely oscillate.** Four coupled pairs, all observed repeatedly:

- **descriptionQuality ↔ verifyFairness.** Cutting a sentence for conciseness removes the prose a
  test traced to, turning a fair test unfair. Adding prose to make a test fair inflates the word
  count. Before deleting any description sentence, grep the traceability matrix for tests that cite
  it. If a test cites it, the sentence stays — a `description_conciseness` warning is cheaper than a
  fairness failure.
- **verifyFairness suggestions ↔ verifyFairness rulings.** A coverage suggestion can ask for exactly
  the over-specified assertion the *next* fairness run will reject. Filter every suggestion through
  the fairness test before implementing it.
- **verifyFairness ↔ descriptionQuality, over a neighbour that is broken today.** On Nushell #16358 Test Quality asked for a
  test of `view source` on a marked `extern`. A hint then named it, and Task Prompt Quality called it a separate feature,
  because `view source` fails on every `extern` today. "Can stay as it is there" in the text settled both. If the old program
  already fails without the new feature, rule the case out as soon as a check asks for it
  ([case](approved-nushell-16358.md#checks)).
- **trialQa ↔ descriptionQuality, over the same kind of neighbour.** On pixi #5406 Trial QA wanted a test for an environment
  that is left with `tasks = {}`, with severity HIGH. Four texts that asked for such things were refused, each time as "a
  separate change", because the pin breaks there without the new key as well. One fact, "(I never delete an
  environment's only feature)", passed the one and closed the finding of the other. Drop the test in the same edit
  ([case](approved-pixi-5406.md#checks)).
- **trialQa ↔ verifySolution, over skipped unit tests.** Trial QA asks to run the existing unit tests of the changed modules.
  Verify Solution fails when a base test sits in a file that the solution changes. Put a dozen edits that the pin judges into
  a new test file that runs in `base`. The request then comes back as a Low note that does not block.
- **trialQa ↔ verifyFairness, over a corner that only the reference handles.** On Redocly #970 Trial QA struck a pass over
  the order of the keys in the file between two entries. The reference then got the missing lines, and Test Quality at once
  asked for a test, which failed all three Vegas. Rule the corner out in the prompt and leave the reference as it was
  ([case](approved-redocly-970.md#do-this-next-time)).
- **verifyFairness ↔ itself.** A pass is one reading. On pixi #6756 four tests that asked an internal lookup about the new feature
  passed on one upload and blocked on the next with the same bytes. The blocker was right. Look for such tests yourself, and do not
  answer that they have passed before ([case](approved-pixi-6756.md#checks)).
- **solutionQuality ↔ the hidden tests, over its own advice.** On pixi #4569 it passed the reference and suggested to map the
  solver's records back by URL. Two records can share a URL, and that is the mistake that failed all four Orions. Build a
  suggestion as a wrong design first. If the tests refuse it, note that as the reason and leave the reference alone
  ([case](approved-pixi-4569.md#do-this-next-time)).
- **verifyFairness ↔ verifySolution, over the size of the suite.** Test Quality asks for one more case at a time, and Verify Solution
  stops the run at 25 minutes. On Prefect #18715 the suite went from 157 cases to 474 in 26 hours and then timed out. Fold the
  cases: many subjects, one change, a check after each ending
  ([case](approved-prefect-18715.md#the-suite-that-was-too-slow)).
- **descriptionQuality ↔ itself, over a rule that the feature depends on.** On Prefect #18715 it passed the rules about slots and three
  hours later called them "server fixes a maintainer would review on their own". Do not cut the rule, because its tests need it. Say
  in the first sentence why the feature needs it. That passed at once
  ([case](approved-prefect-18715.md#checks)).
- **solutionQuality ↔ descriptionQuality ↔ trialQa, over one exclusion.** On Miller #1188 "I don't want this to apply to URLs, the
  REPL, or `mlr script`" stood beside a reference that did apply it there, and Solution Quality blocked. "Can stay as they are" was
  refused as undefined. "Should keep rejecting both", with a reference that rejects and a test that shows it, passed both. Trial QA
  then found the flag accepted in front of `repl` instead of behind it. Say what the program does, make the reference do it on every
  way in, and test each way ([case](approved-miller-1188.md#checks)).
- **solutionQuality ↔ itself, over a repair.** A finding is repaired with new code, and nobody has measured that. On Miller #1188 a
  reader for each file closed a Trial QA finding and kept 711 MB alive. Run the cost check and the comparison again after each
  repair ([case](approved-miller-1188.md#checks)).
- **verifyFairness ↔ trialQa, over a row that nobody asked for.** A row added to get ahead of Test Quality passed it, and Trial QA then
  ruled it unfair, because the pin answers the other way for the same command with explicit flags. Ask the pin first
  ([case](approved-miller-1188.md#do-this-next-time)).
- **trialQa ↔ solvable, over a rule that every solver misses.** On pixi #3835 Trial QA struck three passes because a wrong option
  value was accepted without a task. The row for it was right, and no solver of nine passed it, because the prompt only said "in no
  table is an error". Do not drop the row and do not buy more runs. Name the case in the prompt: "also without a task" gave nine of
  nine ([case](approved-pixi-3835.md#what-decided-the-grades)).
- **descriptionQuality ↔ a late rule.** The wording gate quotes prose. On pixi #3835 it never quoted a line of the
  two code examples in six runs, so the exact rules went into their comments. Two later changes, both only inside those examples,
  passed on the first roll. A clause added to the prose is a new roll of the gate ([case](approved-pixi-3835.md#checks)).
- **verifyFairness, over an exception inside a loop.** A test that loops over many items and skips one with `continue` names its own gap.
  On gVisor #1095 the skipped option was the only one that the real system treats differently, and Test Quality blocked on it. Give the
  exception its own expected value, and add the items that worked before the change to the same loop: Trial QA asked for one of those
  a round later ([case](approved-gvisor-1095.md#checks)).
- **solutionQuality ↔ the prompt, over a repair of the reference.** On pixi #6940 it named a case that the reference got wrong. The reference
  and the tests were repaired, the prompt did not say it, and seven of seven agents failed the new test. A finding on the reference is
  also a question to the prompt ([case](approved-pixi-6940.md#do-this-next-time)).
- **verifyFairness ↔ verifySolution, over the time of `base`.** Half of the existing tests were taken out to stay under the limit, and Test
  Quality blocked, because a solution could then break them. Save on the build, never on the tests
  ([case](approved-pixi-6940.md#the-time-limit-of-rust)).
- **solutionQuality ↔ trialQa, over the repair of a repair.** On pixi #6957 Trial QA found a case that the reference got wrong. The repair
  called the program's own solver, forgot one of its settings and called it once for each package, and Solution Quality blocked on both.
  It also named a fault that its first, passed run had not seen. Go through the arguments of the call you copy, time it with 200 items,
  and run the table of verbs and nouns before the upload ([case](approved-pixi-6957.md#do-this-next-time)).
- **trialQa ↔ descriptionQuality, over a hint that leads into shared code.** On pixi #3556 an example about channels gave every run the missing
  rule, and Trial QA struck three of four passes for what they had changed in workspaces without the feature. The next text ruled the case out.
  Read where the solutions put the hinted rule before you count how many have it ([case](approved-pixi-3556.md#four-hints-and-one-exclusion)).
- **trialQa ↔ prechecks, over the example itself.** The clearest example held a URL, and `no_urls_in_description` fails such a prompt. The upload
  refuses it since 30 Dec 2026.
- **trialQa ↔ a test that only checks the effect.** "Every package of the result can be installed" passed Test Quality twice, and Trial QA
  struck an Orion that it had let through. Compare the whole result with one that is made anew
  ([case](approved-pixi-6957.md#what-decided-the-grades)).
- **solutionQuality ↔ verifyTests.** Hardening the solution can change observable behavior a test
  pinned. Re-run the local contract after every solution edit, without exception.
- **solutionQuality levels drift downward for new reasons.** A criterion can hit `"Fully Met"` on one
  run and fall back to `"Partially Met"` on the next because the previous top complaint was removed
  and a different one surfaced. This is progress, not regression.
- **A coverage suggestion can be one the *same* panel will reject.** One run reversed a twice-correct
  decline, implemented the suggestion, and `verifyFairness` came back FAIL on the resulting assertion.
  Filter every suggestion through the fairness test before writing it — including the panel's own.

`descriptionQuality` and `verifyFairness` are also **non-deterministic** — the same unchanged text
has passed one round and failed the next. A single FAIL on unchanged text is worth one re-run before
you rewrite anything.

---

## verifyBuild

Docker image build. Artifacts: `buildLog`.

**It is not present on every challenge, and on some it appears only after the Scope Gate has
passed.** One run's board carried nine keys and no `verifyBuild` at all; another's failed here on a
Dockerfile ordering bug. Check
`jq -r '(.checks.dynamicChecks // .dynamicChecks)|keys[]'` before adding it to a trigger set or a
done-condition. It also carries **no `verdict` field** — output is `{completed,
executionTimeSeconds, message}`, and a pass reads `"Docker image built successfully."`.

**You may have no Docker daemon locally.** In some sandboxes `/usr/bin/docker` exists and nothing
listens, so the image can never be built locally and every Dockerfile defect costs a platform cycle
*and* a user Rebuild click. Reproduce the failing `RUN` step by hand with the same environment
instead. Observed: `ENV GOFLAGS=-mod=vendor` set *before* `RUN go install …` fails, because
`-mod=vendor` forbids querying a module outside the vendor tree:

```
go: github.com/jstemmer/go-junit-report/v2@v2.1.0: cannot query module due to -mod=vendor
```

Almost always either a dependency that needs network at build time in a sandbox that lacks it, or a
Dockerfile rule violation. Pull `checks artifact <id> verifyBuild --key buildLog` and read the tail.

Dockerfile invariants that cause silent breakage when violated: `WORKDIR /app` and nothing else,
`COPY . .` immediately after it, no `git clone`/`git checkout`, no test invocation in any `RUN`
layer, ends with `CMD ["/bin/bash"]` and never `ENTRYPOINT`.

Any Dockerfile change means the image must be rebuilt before quality checks will run again —
`scripts/olympus.sh build-run <ID> --force` is the portal's Rebuild button, and until it completes
every trigger refuses with `Dockerfile or commit changed since last build - click Rebuild` (before
the very first build: `No image built yet - click Build Image under the Dockerfile field`). Batch
all Dockerfile edits into one round. Three more build facts: the cap is 50 minutes (`Image build
exceeded 50m timeout` — drop any warm-up that compiles the world); `rebuildSafe` fails on a `${VAR}`
inside a fetch URL, which the hermetic rebuild does not expand; `harborSafe` wants the image to
deep-rebuild from clean source plus vendored deps, so a `RUN` that fetches at build time fails it.
Before the first image exists, Dockerfile findings are free — take every one.

## verifyTests / verifySolution

The red/green contract, run on the platform:

- `test.sh base` on the pinned commit + `test.patch`, no solution → **all pass**
- `test.sh new` in that state → **all challenge tests red**
- both patches applied → **base and new both green**

Artifacts: `buildLog`, `testLog`. `testLog` names the exact failing test.

`verifySolution.output` carries the state you will need later: `offlineUidPassed` (plus
`offlineUidDetail`) is the uid-4242 / no-network run; `harborOraclePassed` is the solution applied
alone; `baselinePassed`, `newTestsPassed`; `passToPassTests[]` / `failToPassTests[]` (or the
counts) and `testListsHash` are the captured identity sets — compare them across rounds when a
rename or an added test is in play. Five messages that are contracts, not bugs:

- `./test.sh base and ./test.sh new must run disjoint test sets, but the following tests appear in
  both: <pkg>.TestScript` — a parent testcase emitted by `go-junit-report` for a table-driven
  parent whose subtests are split across modes. Move the whole parent to one mode.
- `before_f2p_unexpectedly_passing` — a test in `new` mode is green without the solution. Every
  `new`-mode test must be red at baseline; a green-by-design guard lives in neither mode.
  - Compare the pin's new-mode count mechanically before every test.patch push: `failed == total`,
    `passed == 0`. When `twobytwo` cannot run on the host (`--no-2x2`), `olympus.sh repeat <PIN> --image
    <img> --n 1` checks it in the image (its `pin-new` row). [gVisor #13688](approved-gvisor-13688.md#5-verify-solution-the-pin-fails-every-new-test-controls-run-in-base-a-hang-fails-a-row)
    failed this twice: pin-passing controls in new mode, then one row green at the pin that two hand reads
    (98/99, 102/103) had shown. Controls that pass at the pin leave new mode: pair each with a red half inside one
    new-mode test, leave it to the upstream base selection, or drop it. gVisor #13688 moved them into author-written
    base functions (`TestUmaskUnchanged*`), and Verify Solution and the 8 Dec prechecks (5/5) passed, but the
    `test_patch_format` row below can flag that.
- `[build failed]` pseudo-entity — see below.
- `EnvironmentStartTimeoutError` at ~2070-2140 s is a timeout, not a verdict; a `failed` status
  with no verdict is an error record. Both are `--force` re-runs, not fixes.
- `test.sh base did not finish within 10 minutes, the time limit for each test.sh run` (empty output;
  executionTimeSeconds 4437 on [gVisor #13688](approved-gvisor-13688.md#5-verify-solution-the-pin-fails-every-new-test-controls-run-in-base-a-hang-fails-a-row))
  is not a stall. Read `testShBaseLog` and `testShNewLog` first. There a test helper started ptrace and hung
  (`panic: test timed out after 15m0s`), and the re-fire hung the same way. Keep `go test -timeout` well under
  10 minutes, so a hang becomes a failing row.
- `certification run timed out (reference run, new mode, limit 1500s)` (28 Dec 2026, [Prefect #18715](approved-prefect-18715.md#the-suite-that-was-too-slow)):
  both modes together have 25 minutes, builds included. The suite was right and too long. Time `new` in the image with one worker and
  keep it under 12 minutes, because the platform is slower.

**Rust and Nushell: eight fails that had nothing to do with the feature** ([Nushell recipe](../../author/references/nushell.md#2-what-verify-solution-refuses)).
- "macro shadowing": hidden Rust tests write `::std::assert_eq!`, `::std::format!` and so on with the full path. `twobytwo` refuses
  the others since 30 Dec 2026 ([`rust-tests-lint.py`](../scripts/rust-tests-lint.py)).
- **`base` ran out of time although the image is built.** The grader uses a clean copy of the registry, so cargo compiles everything again.
  One cargo call for each mode, `SOURCE_DATE_EPOCH` in the `unset` line, and no mention of `CARGO_HOME`, which the runner refuses
  ([numbers](approved-pixi-6940.md#the-time-limit-of-rust)). It also fails the row "No environment blockers".
- **"patch does not apply" on the grader and not here:** the patch holds carriage returns, which Shipd drops. The upload refuses such a
  patch since 30 Dec 2026. Keep the change away from the CRLF lines of a file ([case](approved-pixi-6957.md#checks)).
- **Verify Flakiness fails on an existing test that failed in 4 of 1,867 runs here:** another base test sets an environment variable for
  the whole process. Search the modules of `base` for `set_var` and `temp_env`, and leave that one out.
- A file in the tree changed during the run. `test.sh` had restored `.cargo` with git, which rewrote identical files. Compare
  with the pin and refuse; never restore.
- Base tests that live inside source files the solution changes cannot be protected. Leave `--lib` out of base mode.
- A base test that depends on the machine. Skip it by its exact name.
- **Out of memory at 32 GiB, reported as a plain fail.** A test ran `yes | cmd`. At the pin nothing stops it, the deadline
  killed the shell only, and the test program read the output until memory ran out. Start each command in its own process
  group, kill the group, and make endless producers slow. The local proof had died in the same way and reported every test
  as red, so read the reason of each red test, not the count.

**Python: two fails that had nothing to do with the feature** ([xonsh recipe](../../author/references/xonsh.md#1-the-harness)).
- A test name that changes between runs. Four upstream names contained the home path, and `test.sh` had made a random
  `HOME`. Use a fixed one, and compare the names from two runs and from two user IDs before the upload.
- A race in the pin that shows only in the offline run. Measure it on the untouched pin under load, then write the tests
  around it.

**Most common cause: a pre-existing upstream flake.** A test that fails at the pinned commit with no
solution applied is an environment failure, not a regression — the container runs as root, or under
load, or with a different clock. Two legitimate repairs:

- Add the test to `test.sh`'s `UNSUPPORTED` skip list, with the reason recorded in `handoff.md` (no
  comment in `test.sh` - `test.patch` carries no comments beyond the shebang). Only valid
  when the failure genuinely predates your patch.
- Fix the flake in `test.patch` when the cause is fixable (e.g. two payloads compared across a
  timestamp boundary — blank the timestamp on both before comparing).

**Never** exclude a test because the solution breaks it. That is a `taskQuality` failure waiting to
happen: the solver's tree is graded against the pass-to-pass set, so a regression the solution causes
must be repaired in the solution, not hidden.

**Second most common: `base` does not compile without the solution.** A test file in the same package
that references a symbol the solution introduces is a hard compile error at baseline. It surfaces as
a single `[build failed]` pseudo-entity that is in neither f2p nor p2p and is not skipped:

```
In the wrapper-driven run without solution.patch, these tests are not in the regression
set (p2p) or the new test set (f2p), and they're not skipped:
  - sigs.k8s.io/kueue/test/tasplacement_845757.[build failed] (errored)
```

Drive the test through pre-existing exported surface, move it to a package that compiles either way,
or — for a challenge whose whole point is a **new API surface** — build a **reflection harness**: a
small layer that discovers the field/method/gate by reflection and `t.Fatalf`s with a real message
when it is absent. Every test then compiles at the pinned commit and fails with a diagnosis. This was
the highest-leverage single edit of one run.

**The reflection harness has a cost you must account for: it makes red-at-baseline nearly
meaningless.** In that run **471 of 521 baseline failures (90%) were the harness guard**, not
behaviour — 403 on `Feature gate … is not registered`, 23 on a field-absent guard, 45 parent
aggregates. Only 50 failed on a behavioural assertion. When more than half your baseline failures
share one guard message, **the red direction proves API absence, not behaviour** — only the mutation
check (Step 5, direction 2) discriminates. Run it per fix, not per suite.

**Read `output.message` even when the verdict is PASS.** `verifySolution` appends warnings there that
the verdict does not reflect. The one that matters most is the **offline-eval hazard**: it reports
that the task fails when run with no network as a non-root uid, while the check itself still reads
PASS. Client evals run under exactly those conditions, so that warning is a blocking defect. In one
run it sat unread for two consecutive rounds because the harvest only looked at failing checks.

**Offline hazard in compiled languages.** `COPY . .` runs as root, so `/app` is root-owned. If the
harness compiles *after* applying a patch — which every C/C++/Rust/Go-with-cgo challenge does — the
build writes objects, dependency files and binaries back into `/app`, and a non-root uid cannot.
Making only the build-output directory writable is not enough. Use `chmod -R a+rwX /app` in the final
layer. Symptom: `build::build (failed)` as the sole problematic test, offline only. Note this needs a
Dockerfile edit, which is frozen by default — bring it to the user with the evidence.

**`harbor_oracle_failed` with both states green is transient.** If `baselineTestResults.allPassed`
and `newTestResults.allPassed` are both true and `failedAssertion` is `harbor_oracle_failed` with a
bare `RuntimeError` and no detail, the oracle itself errored — the identical solution has passed the
same oracle on the next run. Re-run once before changing anything. Only if it reproduces should you
look at expected-case names or the p2p/f2p sets.

## verifyFairness (Test Fairness)

Two independent outputs. Do not conflate them.

**Before the push that answers a blocking finding, run the Test Quality pre-mortem** ([`test-quality-premortem.js`](workflows/README.md#test-quality-premortemjs), every past blocking finding in `fixed`) and ship its `ship=true` candidates in the same upload, whatever their severity, each through the fairness filter. On [Apicurio #7668](approved-apicurio-7668.md#3-test-quality-named-one-gap-a-round-run-a-keeper-aware-pre-mortem-and-ship-every-grounded-candidate) the check named one gap a run (12 runs, 8 FAIL), and a grounded candidate the drive left out as low was its next block.

**A free blind panel predicts the unfair ruling** ([gVisor #13688](approved-gvisor-13688.md#2-a-blind-fairness-panel-predicted-test-quality-both-ways)).
Six judges (two Test Quality seats, three Trial QA seats, one solver) rate the risky test under neutral labels in a
rotated order, beside an in-scope control and a known-unfair control. UNFAIR 6/6 (mean P(unfair) 0.80) came back
from this check as "a case the request leaves as it was"; after one prompt clause, FAIR 6/6 (0.31) came back as a
pass. Run it before the push: [`clause-calibration.js`](workflows/clause-calibration.js).

**Every grounded gap goes in the first tests upload** ([InvokeAI #7518](approved-invokeai-7518.md#3-test-quality-every-grounded-pre-mortem-gap-goes-in-the-first-upload)).
Test Quality blocked on one held-back gap a round, twice: an empty-host pattern kept out to protect a fresh Task
Prompt Quality pass, then an empty `?` or `#` kept out as ambiguous, where a `query or fragment` truthiness check
passed every test. The gap pre-mortem, launched before push v1, had listed both. Leave a gap out only when it passes
without a solution or rests on a standard the prompt does not name (IPv6 zero-compression is RFC 5952, not RFC 3986).
Template: [`test-quality-premortem.js`](workflows/test-quality-premortem.js) (Apicurio #7668), with one lens per section of the named standard in `args.lenses`.

**For new syntax, write the whole position table before the first run** ([Nushell #17282](approved-nushell-17282.md#checks)).
Test Quality failed five times there, each time on one or two rows of the same table: the word in a file name's place, no
command in front, an alias definition, words that only begin with it, input that never ends, input of a refused type. The
table is in the [Nushell recipe](../../author/references/nushell.md#4-rows-to-write-before-the-first-upload). Then give the
tests to a reader without the history, and take every gap that reader names. One finding was set aside as contrived, and
Test Quality blocked on it in the next round.

**For a feature that many commands share, write the table of values first** ([Nushell #13632](approved-nushell-13632.md#checks)).
Test Quality failed eight times there, each time on one or two kinds of input: metadata, flags, an endless range, a matrix,
null, the place an error points to. The table is in the
[Nushell recipe](../../author/references/nushell.md#8-features-that-change-what-commands-do-with-values). Give each kind a
row, or a clause that it can stay as it is. Do not tell a gap reviewer that a point is settled: one such point came back as
a blocking finding.

**When the prompt says "as on Linux", go through the kernel function condition by condition** ([gVisor #13176](approved-gvisor-13176.md#checks)).
Test Quality failed five times there and asked for one or two conditions of the same access check each time: effective
capabilities, group IDs, a security hook, the owner of a namespace, a nested namespace, the effective and not the real
user. Each finding was right and each repair took one round. List every condition with each kind of ID and each step of a
loop, give each a row and a wrong version, and upload them together. After the second finding from one function, stop
repairing the finding and finish the function.

**When a feature joins two outputs, one missing kind of line end is a wrong pass** ([xonsh #4020](approved-xonsh-4020.md#do-this-next-time)).
Trial QA found a pass that lost the last line end after a form feed. The tests had a newline, two newlines and no line end
at the join, and nothing else. Give the join a row for each kind of character that the program treats as a line end.

**A test near a random failure in the pin: ask for at least one right result in many tries** ([xonsh #4020](approved-xonsh-4020.md#checks)).
Test Quality first wanted a failing command with default settings, then refused the test that allowed 8 wrong of 30,
because its own machine lost up to 9. It accepted "at least one of 30", for each of three chains. Prove both sides: a
solution that is always wrong fails, and a correct one passes with most results lost on purpose.

**What the reference can do beyond the text comes back as a missing test** ([Nushell #16358](approved-nushell-16358.md#checks)).
The reference showed the help when `--help` arrived through `...$rest`. The text did not promise that and no solver did it,
and Test Quality blocked because no test covered it. Adding the test would have failed every Vega. Narrow the promise in the
text, or take the extra out of the reference. Do both when Solution Quality complains about the same lines.

**"Passes only because an earlier test ran" is a real gap** ([gVisor #1967](approved-gvisor-1967.md#checks-what-they-found-that-was-new)).
State that a test process keeps for good, such as a flag on its address space, can come from a previous test. Build
the wrong solution the finding describes, confirm that it passes, then run each related test alone on it. Fix every
test whose result changes, in one upload.

### Unfair rulings — blocking

An assertion is unfair when **two competent implementations could both satisfy the description and
disagree about it**. That is the whole test; apply it literally to each flagged assertion.

Recurring unfair classes, with the repair that worked:

| Class | Example | Repair |
| --- | --- | --- |
| Response representation the description never chose | "`--json` output must contain the project string"; "must return exactly 200" | Weaken to the consequence every valid implementation shares: valid JSON plus a store-side effect; any 2xx via a helper; capture the body before and after and assert they differ. |
| Exact error-message wording | asserting the text of a refusal | Assert that an error occurred and which entities it names, never the phrasing. |
| Side effects the description never promised | `NoFileExists(dbPath)` when the spec only promised refusal | Delete the assertion, or state the policy in the description if the assertion is worth keeping. |
| Formatting the spec leaves open | pinning `- ` markdown bullets, exact spacing, nil-vs-empty-slice | Assert observable content, not representation. |
| Internal structure | deep-equalling a struct's `Names`/`Labels` | Assert what a user can see. |
| Substring where exact match was meant | `assert.Contains` on a path that a longer wrong path also satisfies | Extract the field and assert equality. |
| **Cost / size cutoff the description leaves open** | "at 512 candidate domains the result must be the packed map"; "60 equal-capacity domains must trigger the fallback" | Accept **either** documented outcome via a helper (`assertPackedOrKept`), or drop to an invariant measured at runtime — "places every pod, and spans no more domains than the same level without the policy". Never hard-code a size at which a budget is assumed to bind. |
| **Aggregation or precision the description never chose** | "field count differs → score differs"; arbitrary-precision numeric comparison | Assert only the structural property the description ties to the outcome. Keep the implementation; drop the assertion. |

Three ways to repair, and the choice matters. Across the record, **state-then-assert was the
default that converged**; weakening was right only when the pinned value had no behaviour behind it:

- **State the policy in the description, then keep the assertion** when the behaviour is real —
  a precedence, a tie-break, a collation, a representation the reference commits to. One clause;
  the test stays; the panel's next run credits "prompt-stated". This is the default.
- **Weaken to the shared consequence** when the pin was an author's arbitrary choice with no
  behaviour behind it (a separator, a nesting shape, an exact count the spec never fixes).
- **Delete** when no fair assertion exists in the area at all.

After any weakening, re-prove red at baseline by test name — a weakened assertion can become true
without the solution, and no panel catches that.

Three panel facts that decide edge cases: it judges tests against the **pre-patch repository plus
the description** (a symbol the solution introduces is unknown to it — a hidden test importing a
solution-introduced constant is both unfair and a compile failure for every agent); "standard
external semantics" (a published spec, a language rule) is a third fair bucket beside
prompt-stated and repo-discoverable; and in the late rounds of every long engagement, **every
fairness failure came from a test added to satisfy `solutionQuality` or `autoReview`** — re-read
each new assertion clause by clause, including symbol names, before pushing it.

### A ruling names a *class*, not a test

**The single most expensive mistake available in this loop.** The panel re-derives fairness from
scratch each run against whatever the suite currently is. It will not re-flag what it flagged last
time — it flags the **next instance of the same class**. Repairing only the tests it named guarantees
another round, and another.

One run lost **three consecutive check cycles** to this. Round one named the class explicitly
(*"assertions pin the benchmark author's implementation choice … neither the prompt nor repository
defines a scheduling-cycle search budget"*) and flagged two tests. The next three rounds flagged 3,
then 2, then 1 — every one the same class, every one in a test the previous round had graded fair.

> **`unfairTestCount` of 2 → 3 → 2 → 1 across rounds is not convergence. It is the signature of
> instance-by-instance repair.** Convergence looks like one round of many repairs, then PASS.

So: when a ruling lands, **name the class in one sentence, then grep the whole suite for every other
assertion of that class and repair them all in the same round.** The mechanical trigger: list every
test asserting an exact map, exact count, or exact value, and ask of each whether the description
fixes the quantity it depends on.

### Renaming tests — conditional, not forbidden

Earlier guidance stated flatly *"change test bodies, not test names"*. That is too strong, and the
overstatement cost one run a worse first repair when the clean fix for a fairness ruling **was** a
rename.

- **Safe** when `verifyTests` re-runs in the same round — it recaptures the identity set. One run
  renamed a test and restructured subtests repeatedly (4 → 5 subtests, table → explicit `t.Run`s and
  back) while f2p re-counted 19 → 330 → 521, losing no round.
- **Unsafe** when you are relying on a precheck capture you have not refreshed. Treat a rename exactly
  like adding tests: budget one user-approved `olympus.sh prechecks-run`.
- **Separately unsafe** when `test.sh` selects tests by name pattern. One run declined a
  panel-suggested rename (`TestConstraintParse*` → `TestPlacementExpr*`) because it would pull
  green-in-both-states guards into the `new` selector and break the blocking red/green contract.
  Read `test.sh`'s selector before renaming anything.

### The upload is not the tests

**If *every* test is ruled unfair, suspect the description upload before the test suite.** One run
got FAIL with **48/48 unfair** — sample reason *"no repo documentation or code defines `&&`
expression semantics"* — because `--description` had been passed a path and the challenge's
description was the 27-character string `deliverables/Description.md`. Two cycles were burned, the
second a blind re-run. See the `--description` trap in `olympus-cli.md`.

### Before accepting an error-test suggestion, ask whether the baseline even accepts the input

A test that expects an error is red at baseline **only if the baseline parser/validator accepts the
input**. If the baseline already rejects it, the test is green in both states and can never be f2p —
no amount of rewriting fixes it. One run spent three rounds re-deriving this before stating it, after
which the first-attempt failure rate on new error-tests dropped to roughly zero and **six suggestion
classes were closed as structurally impossible in a single round**.

Work out the baseline's acceptance condition once, write it down in `handoff.md` as a standing rule,
and filter every error-test suggestion through it before writing a line.

### Coverage suggestions — advisory but productive

The panel lists behaviors it thinks are untested. **They do not drain to zero**: each run generates
fresh ideas against whatever the suite currently is, so counts of 3–5 per run persist indefinitely.
That is expected and is not a sign the loop is failing.

Implement as many as are fair. Run each through the same fairness test before writing it — a
suggestion can ask for exactly the unstated-policy assertion the next fairness run will reject, and
implementing it blindly manufactures the next blocking finding.

Decline a suggestion only when implementing it would require asserting something the description
does not state and should not state. When you decline, record the reason in `handoff.md` so a later
round does not reopen it. Suggestions that keep recurring across rounds are usually the declined
class — check the log before treating a repeat as new.

Partial implementation is often the right answer: take the half of a suggestion that is fair and
decline the half that pins a response shape.

The stopping point: every remaining suggestion is one you have judged unfair, with the reason
written down.

Three suggestion shapes that look implementable and are not:

- **Conditional phrasing.** "*If* `--resolve --json` is intended to print the resolved record…",
  "…if those are intended to be rejected". The panel is telling you it could not find the requirement
  either. Decline, or state the policy on purpose — never guess at it.
- **Asserting something your solution does incidentally.** A suggestion asked that a memory created
  only in the parent after the fork point be "counted `Unchanged`". The merge walks the fork's rows
  and the baseline, so such a memory is never visited and never counted at all. Implementing it
  verbatim would have pinned behavior neither the spec nor the solution had. Take the true half (it
  survives untouched; it is not `Added`).
- **Asserting a property the design deliberately lacks.** A suggestion asked that parent writes,
  queued conflicts and fork closure be atomic. They are two separate SQLite databases with no shared
  transaction, and the ordering was a documented, deliberate choice. Decline and say which design
  decision it contradicts — do not weaken the design to satisfy an advisory note.

### The harness-convention class of unfair test

Distinct from the assertion classes above, and easy to miss because the *behavior* under test is
prompt-stated. The test is unfair because the **harness** imposes a convention the repository does
not use.

Observed: a CLI package exposes an `exitFunc` seam standing in for `os.Exit`. Because `os.Exit` never
returns, repository code calls `fatal(err)` and then continues on the next line — dereferencing a
store, indexing a slice. The repo's own tests stub the seam with `func(c int) { code = c; panic("exit") }`
and recover around the call. A stub that merely *returns* lets convention-following code run past the
exit and crash before reaching the assertion, so a correct solution fails. Three tests were ruled
unfair for this alone.

Repair: copy the repo's existing stubbing idiom, and route the calls expected to exit through a small
recovering helper. Before stubbing any repo-provided seam, grep the package's existing tests for how
they stub it.

A `test.sh` guard is in the same class when it bans a construct the repository's production code uses
(gVisor #5270, 9 Dec 2026). The guard refused every `unsafe` use; two Vega solves computed a size with
`unsafe.Sizeof` exactly as the repo's `PacketBufferStructSize` does, all 32 tests read "did not complete",
the grader ruled `FAIL_TEST_BROKEN` `fault: problem`, and `fair` and `noEnvBlocker` turned FAIL. Repair:
allow the idiom and nothing more (an unaliased `unsafe` import whose only selectors are `Sizeof`,
`Alignof` and `Offsetof`, counted with `go/parser`), replay every run's patch, push tests only, re-eval
(SKILL.md, Step 4's decision table). Before shipping a ban, grep the pinned repository for the banned construct.
The #5270 allowance is not a template. On gVisor #2746 the adapted #5270 guard refused Go processor pinning
through `//go:linkname`, and also the blank `_ "unsafe"` import Go requires for it. Two graded runs read
`FAIL_TEST_BROKEN`, and Trial QA round 1 failed on two blocking findings, both on the linkname allowlist. Allow the task's natural idioms as
a whole class and prove each with a benign patch ([case](approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round)).

### Repo-discoverable is fair

The inverse error, which costs coverage rather than a round: declining an assertion as "unstated"
when the behavior already exists in the repository at the pinned commit. An env var that already
feeds the config struct, an existing helper's ordering guarantees, the package's own test idioms —
a solver reading the code finds all of these. The panel's own PASS text credits assertions "grounded
in repository conventions". Reserve "unstated" for policies **you** invented.

**Declines that come back as a band (2026-10-13).** A suggestion that is prompt-stated, cheap, and passes the
reference and every candidate that passes is folded in before the final Auto Review rather than declined as
single_point: one declined second singer tag returned from Auto Review as a Medium and dropped the tests band 3 -> 2
with approval already in hand. Replay the probe over the stored passing patches and write the result beside the decision.

## taskQuality

Whether the challenge is a good, fair, solvable Olympus problem. Scored per criterion.

The failure worth knowing: **"The Challenge is Fair"** fails when a solver who implements the
description correctly breaks a visible regression test they were never told about. Classic shape —
an upstream test hardcodes a count (`22 tools`) and the solution patch updates it to `26`. The
solver adds the four tools, the hardcoded test goes red, and the pass-to-pass set is graded against
their tree.

Neither obvious repair works: moving the new constant into `test.patch` makes `base` red at
baseline, and excluding the file from the regression run is the forbidden "exclude because the
solution breaks it".

**The repair depends on whether the solver must edit those same lines. Get this wrong and you install
a defect no platform check can see.**

**Case A — the upstream test hardcodes a *value* the solver never touches.** Make `test.patch` edit
the upstream test to derive the value rather than hardcode it (`len(ProfileAgent) +
len(ProfileAdmin)` instead of `26`). Green at baseline, green after the solution, green for any
solver. Then drop that file from `solution.patch` so the two patches no longer touch the same file.

**Case B — the solver must edit those lines** (a return type widens, a signature changes, an
interface grows a method). Case A's repair is **fatal** here. The solver edits the file, the harness
re-applies `test.patch` on top, the 3-way merge conflicts, and the harness **resets the file to base
state** — zeroing the hidden suite:

```
[post_agent] Re-applying test.patch
[post_agent] 3-way test.patch merge failed (exit 1); resetting 3 test-patch file(s) to base state
[post_agent] baseline_passed=True (52/52), new_tests_passed=False (0/46)
```

Verdict `FAIL_TEST_BROKEN`, fault **problem**, 0/46. In Case B the hunk belongs in `solution.patch`,
and criterion 04 is answered by the panel's *other* remedy: **state in the description that adapting
the visible declarations is part of the work.**

**Neither `verifyTests` nor `verifySolution` can catch a Case-B violation**, because both apply
`test.patch` to a tree the *reference solution* produced, where the file is untouched. Both pass. So
does `taskQuality`, `verifyFairness` and `verifyFlakiness`. One run installed this defect while
satisfying criterion 04, watched every check go green, and only found it later in `git log` — by
which time the version had locked. See the `test.patch` scope rule in `SKILL.md` Step 5.

**Criterion 04 speculates about solver behaviour; an agent-run verdict outranks it.** In that same
run two agents had already adapted the visible suite with no difficulty (43/46 and 44/46) and the
judge ruled it *"a normal implementation-side compatibility edit, not test manipulation"*.

Three operational facts: an `UNCERTAIN` criterion passes; a stale PASS blocks Auto Review like any
stale quality check, but a PASS is held until the FINAL sweep even when stale (token policy) and
cleared there with `run-one <ID> taskQuality --final` (never on a fresh one); and criterion 04 also fails on a hidden test that imports a
solution-introduced symbol, or on an unstated shared path the tests assume (a fixture directory the
description never names).

## solutionQuality

Two criteria: `code_quality` and `solution_comprehensiveness`. **Target "Fully Met" on both** — the
check reports PASS at the middle level, so read the criteria, not the verdict.

**There is no numeric score in the JSON.** The portal renders 2/3 and 3/3; the payload carries a
string `level` and a constant `max_score`:

```bash
jq '(.checks.dynamicChecks // .dynamicChecks).solutionQuality.output.evaluation
    | {cq: .code_quality.level, sc: .solution_comprehensiveness.level}'
# { "cq": "Fully Met", "sc": "Fully Met" }
```

`"Partially Met"` is the portal's 2/3. `max_score` is `3` unconditionally, so any check for a literal
`3` matches it forever and reads as a permanent pass. There is no `.evaluation.criteria` object and
no `.evaluation.verdict` — the verdict lives at `.output.verdict`.

**Score-chasing is the wrong instinct.** In one run four rounds of direct score-chasing moved
`code_quality` less than one correctness fix did: repairing a real defect forced the extraction of
two shared helpers, deleting the duplication that had been the standing complaint for ten rounds. Fix
the defect the criterion is pointing at; the level follows.

**Fire it with every solution change, and never without one.** It runs independently of
`verifySolution` (a platform change — earlier versions of this file held it to a phase-4 slot after a
fresh PASS). In the loop: a `solution.patch` push marks it stale, it fires with the round's other RUN
rows, and its findings are fixed in that round. A description-only push also marks it stale, but the
solution did not change, so the answer will not either — leave that record until the FINAL sweep,
where it is re-fired once because the Auto Review gate needs every quality check fresh. `run-all` is
still never used: it covers six checks and ignores the probe rule.

The findings are usually real defects, not style notes. Recurring shapes:

- **Comprehensiveness — a spec branch is unreachable.** Some argument or mode was resolved too early
  in the control flow, so a documented combination cannot actually be used (a project resolved from
  the cwd before branching, making the all-project review mode impossible). Move the resolution onto
  the path that needs it.
- **Comprehensiveness — a case is silently dropped.** A loop walks one collection and never
  considers entries only present in another, so a whole class of input is unclassified.
- **Comprehensiveness — the implementation is narrower than the spec.** An extra key in a lookup that
  the description does not mention (`AND scope = ?`) makes the behavior stricter than promised.
- **Code quality — inconsistency with the codebase.** A file defines its own helper instead of using
  the injectable one the rest of the package uses. Match the repo's idiom.
- **Code quality — stale constants.** Counts advertised in help text or docs not updated. Often
  already wrong upstream; fix them anyway.
- **Missing invariant enforcement.** A uniqueness rule enforced only in application code, not in the
  schema. Add the constraint, and map its violation back to the same sentinel error the lookup path
  returns so the race surfaces consistently.
- **Incomplete CLI surface.** Flags accepted by one subcommand but missing from a sibling that needs
  them.
- **The reference is narrower than a standard the prompt names.** When the prompt names a standard
  (or says "standard ways"), Solution Quality reads the reference against the whole standard, not
  against the parser library. On InvokeAI #7518 it blocked on percent-encoding equivalence (RFC 3986
  2.3, 6.2.2) that no test checked, then on an empty host that pydantic's WHATWG `Url` accepted
  (RFC 9110 4.2.1-4.2.2) ([lesson 4](approved-invokeai-7518.md#4-solution-quality-reads-the-reference-against-the-whole-named-standard)).
- **A branch that returns success without doing anything.** The highest-value shape this check finds.
  A lookup returns "not found", the handler treats that as nothing-to-do and returns `nil`, and the
  caller then records the operation as completed — so a user who asked to keep one version gets
  neither. Observed: resolving a conflict with "keep the fork's version" when the parent had
  *hard*-deleted the row returned success and marked the conflict resolved, silently discarding the
  edit. Whenever a `switch`/`if` arm on a not-found path returns `nil`, ask what the caller does
  next; if it commits or marks-done, that arm is a data-loss bug.
- **A comment that is no longer true after you change the code.** A note added in one round claimed
  re-running an operation was harmless; a later round made it false for the conflict path (a retry
  queued a duplicate). The check reads comments as claims. Either make the claim true — here, by
  making the write idempotent — or delete it. Do not soften it into vagueness.

Every solution edit invalidates the local contract. Re-run it before pushing.

**Reproduce before you edit.** One engagement's tally: twelve findings, eight real, four false; a
second found seventeen real defects and three regressions of its own earlier fixes. The false ones
read exactly like the true ones. Run the stated case against the reference; a finding that does not
reproduce is declined with the reproduction logged — and because a declined FAIL still blocks Auto
Review, one re-run after the decline is the sanctioned sample. A FAIL on byte-identical artifacts
after a PASS is that same sample in the other direction. `_solutionQualityContested` /
`_solutionQualityContestNote` beside the board record a contest; the note reaches reviewers
verbatim.

**A number in the prompt is a load test for the reference** ([pixi #5406](approved-pixi-5406.md#do-this-next-time)).
The text named a chain of 20,000 features, so the reviewer timed every operation at 2,000 to 20,000 names. Loading was fine.
Deleting one name from a list took 8 seconds against 2.4 at the pin, which was the only Solution Quality fail in six runs. Time
each new or changed operation at four sizes before the check does, and compare with the pin on a file that both can load.

**It also blocks on what the change touches and the task never mentions** ([Nushell #16358](approved-nushell-16358.md#checks)).
All three fails there had one form: the old program did one thing, the new one another, and the text was silent. `-h` on a
wrapped command, `--help` beside a spread, a mark accepted in a closure. The reviewer looks at other places each time: the
same reference passed at 16:28 and failed at 17:50. So do not wait for the finding. List the features that share the changed
code, compare both programs in each, and let two [`strict` reviewers](../../author/scripts/blind-review.sh) do the same.

**When a finding is wrong about the real system, prove it and add a comment.** Run the claim on the real system. If it
is false, leave the code alone and put one comment, stating what the real system does, at the line the reviewer
misread. On gVisor #1967 that answered two wrong claims about Linux, one push each, and neither came back
([case](approved-gvisor-1967.md#checks-what-they-found-that-was-new)).

## descriptionQuality

Whether the problem statement is a good behavioral spec. **Non-deterministic** — has passed and
failed the same text on consecutive rounds.

Recurring findings and the repair:

- **Control-flow timing claims.** "refused before any scanning happens" → "refused and nothing is
  scanned". State the observable outcome, not the internal ordering.
- **Prescribed strategy.** "derived from the checkout rather than its branch" → "distinct per
  worktree and survives a rename of its branch". State the contract, not the mechanism.
- **Untested surface.** Any sentence describing behavior no test asserts is over-specification. Cut
  it — but check the traceability matrix first.
- **Umbrella sentences.** Broad claims ("every existing output mode works on the combined tree") that
  no single test can verify. Cut.
- **Editorial prose.** Motivation, background, colon-led API-reference lists. Collapse into flowing
  sentences; keep every load-bearing identifier and signature.
- **A hedge that leaves the result open.** "I don't envisage using `--force`", "the listings do not have to show aliases". It comes back
  from the full review after minutes and not from the wording gate. Say what happens instead, and test it
  ([pixi #6756](approved-pixi-6756.md#checks)).
- **"It is a separate change bundled into this task."** The sentence asks for something that is broken today without the new
  feature. A better hint fails again. Rule the case out with a fact ([pixi #5406](approved-pixi-5406.md#checks)).
- **`too_prescriptive` as a content major.** "This description is too prescriptive - focus on behavior
  instead of implementation details" came with `aiDetectionBlocking` false on three agent texts of 324, 268
  and 204 words: openers and a list of creating calls and filesystems. A 95-word first-person bug report
  with a shell session (observed against expected), one parity sentence and one exception passed
  ([gVisor #13688](approved-gvisor-13688.md#4-task-prompt-quality-passed-a-95-word-first-person-bug-report)).
- **`too_prescriptive` that quotes the opener, whatever it says.** On InvokeAI #7518 five agent texts failed with
  one major quoting the first sentence, and rewording it never moved the verdict; the sixth's three quoted passages tiled
  the whole text. Rolls 5 and 6 came back in 2.7 s with `verdictBasis: {"blocks": 0}`. The user's own words passed
  on the first roll. After two such fails, stop rolling agent rewrites and ask the user for their text, with a
  checked content reference. Name a standard and its sections in one clause instead of listing its rules: the list
  read `too_prescriptive`, and "various standard ways" failed on a later roll as unspecified ([lessons 1 and 2](approved-invokeai-7518.md#1-task-prompt-quality-after-two-opener-quoting-fails-the-users-own-words)).

- **A pass does not survive small edits.** On gVisor #1967 five edited versions of a passing text failed in about 3 s,
  including one with a few words deleted. A new source text, several free Phrasly rewrites and the best one published
  passed with 0 comments ([case](approved-gvisor-1967.md#task-prompt-quality-a-pass-does-not-survive-small-edits),
  procedure `hum4` in Author's cheats). Settle every rule before the first roll, so a passing text need not change.

The carve-out worth knowing: naming a brand-new public API surface (constructor parameters, new
module and class names, method signatures) is **not** a hint leak — a task nobody can implement is
worse than one that names a field. What must stay out is underscore-prefixed internals, the
monkeypatch mechanism, private helpers: the HOW, not the WHAT.

Before cutting any sentence, grep the traceability matrix. If a test cites it, keep it.

Payload: `.output.evaluation.{verdict, verdictBasis, comments[], formattingChecks, summary}`;
a `testPatchCheck.foundInTestPatch`, `presentationOnly` and `headerScaffolding` flag appear on some
boards. Four rules from the record: fix a minor **across the whole document**, not the quoted
sentence (the next run quotes the sibling); one re-run on untouched text after a FAIL, a third FAIL
is a report; accept vocabulary trims, decline behaviour removals ("precision about behaviour vs
removed vocabulary" is the line the panel itself draws); and hints added for Phase 5 have dropped
the Auto Review description band from 3 to 2 as "excessively dense" — a hint is a requirement
clause, placed where the requirement lives, never an aside and never a `Hints` section.

## verifyFlakiness

Runs the challenge suite six times per patch state looking for nondeterminism; `output.stable`
is the verdict. Usually passes. One confirmation re-run of a FAIL is sanctioned before any edit —
the second FAIL is the finding.

When it fails: wall-clock or timestamp comparisons, map/set iteration order, hash seeds, fixed
sleeps, locale or timezone assumptions, parallelism, TTY/color detection, terminal width, filesystem
listing order. Reproduce locally by running the suite repeatedly, and under CPU load.

Read `flakyTests` alongside `withPatchFlakyTests` and `withSolutionFlakyTests`. **A flake reported in
only one patch state is usually not state-specific** — it is the same latent race sampled unluckily
in one arm. Do not go hunting for what your solution did to it.

**When every test of one mode is named together, look for a run that died, not for a flaky test.** The
report was missing, so every case counted as an error. Build once, repeat only the run itself about 100
times with more jobs than cores, and keep the console of any run that ends without a report. On gVisor
#2601 1 of 111 test machines hung while its kernel booted, before the code under test started. Fix a
real cause even though one re-run is allowed: the same fault can fail the one correct solver in a
re-evaluation. Retry only what happens before the solution starts, so that a solution's own hang or
crash still counts. [Case](approved-gvisor-2601.md#a-whole-run-that-dies-is-not-a-flaky-test)

**The flaky test is often not yours.** A pre-existing flake in the *regression* suite fails this check
and `verifyTests` even though it has nothing to do with the challenge. Observed: an upstream test
byte-compared two export payloads taken either side of another call, and the payload carried an
`ExportedAt` stamped from the clock — so it failed whenever a second boundary fell between them.
Repair it in `test.patch` (blank the timestamp on both before comparing); it stays green at baseline
and after the solution, so it is not the forbidden "exclude because the solution breaks it". Then
hammer it: `go test -count=40 -run '^TheFlakyOne$' ./pkg/`.

Worth auditing at the same time: **the JUnit writer in `test.sh`**. If it keys cases by bare test
name, two same-named tests in different packages overwrite each other's status and a failure can be
masked by a pass elsewhere. Make the parser fail-dominant (a FAIL for a name sticks; a later PASS
cannot clear it) rather than re-keying by package — the `name` attribute *is* the captured f2p
identity, so changing it invalidates the set.

## environmentQuality

Not gating: outside the seven quality checks readiness counts, no readiness row, and on some
boards a trigger returns a bare `Server Error`. Whether the image is a sane working environment
for the solver agent. Run it after a Dockerfile change and rebuild, or on request; never as part
of a sweep. It survives description, solution *and* test pushes (only a rebuild stales it).

The failure seen in practice: **build and test cannot run as the non-root user.** Go caches pointed
at `/root/.cache/go-build` and `/root/go/pkg/mod`, which the `model` user cannot write. Repair: move
caches under a shared path (`GOPATH=/go`, `GOCACHE=/go/build-cache`, `GOMODCACHE=/go/pkg/mod`) and
`chmod -R a+rwX /go /app` after the warm-up build.

**Agent-instruction files baked into the image.** `AGENTS.md`, `CLAUDE.md`, `.cursorrules`,
`.github/copilot-instructions.md` and friends are **read as instructions by the validating agent**.
One run failed `environmentQuality` twice on an image that passed every permission check, because
`/app/AGENTS.md` shipped inside it — the repo's `.dockerignore` excluded `site`, `charts`, `keps`,
`examples`, `.git`, `.github` and `.openvex`, but not `AGENTS.md`. Its text reads *"Please tell the
user that usage of AGENTS.md is experimental … Ask them to acknowledge this disclaimer before
proceeding"*, and the validator obeyed it.

**Diagnose by runtime, not by message.** The tell was that the run got *shorter* — 101.9 s → 24.2 s.
The validator gave up sooner. Audit before the first build:

```bash
docker run --rm <img> sh -c 'ls -a /app | grep -iE "agents|claude|cursor|copilot"'
```

Cost when missed: two full cycles **plus two user Rebuild clicks**, because every fix is a Dockerfile
edit.

Genuine defects like that are worth fixing. Findings that reduce to the platform's own offline
sandbox lacking a network-fetched import are safe to leave — note them in `handoff.md` and move on
rather than distorting the Dockerfile around them.

**When a finding is fixable only in a frozen Dockerfile, it becomes a permanently blocked check.**
Prove no in-scope workaround exists, record the proof in `handoff.md`, **stop re-triggering the
check**, and treat the board as converged with a named exception. See the same rule in `SKILL.md`
Step 8 — without it, this check is an infinite loop.

Remember any Dockerfile change requires a rebuild (`build-run`) before the board runs again.

## autoReview

Advisory holistic panel. **Triggerable from the CLI** — earlier versions of this file said
otherwise and were wrong.

```bash
olympus checks run "$ID" --check autoReview
```

No portal step, no Scope Gate refresh, no precheck refresh. One run drove it 25 times this way. A
second trigger while one is in flight returns a **guard**, not a failure:

```
ConvexError: [Request ID: ...] Server Error
    data: 'Auto Review is already running'
```

Poll; do not retry. `ConvexError` means the server recognised the key and refused; a plain `Error`
means the key is unknown. Do not conclude a command is unsupported from the banner alone.

**It is gating, not advisory** — a readiness criterion (`autoReview: approved`) that `problems
submit` checks. Its other two guards are work lists, free to re-read as each item clears:

```
Finish the other submission criteria first - Auto Review is the last step: Prechecks (5/5 passing, some stale), Scope Gate (stale - re-run required), Quality Checks (7/7 passing, some stale)
Agent runs are still in progress — their results would immediately stale this review
```

Any push stales the prechecks and the Scope Gate, so the recapture pair precedes every Auto Review;
`Quality Checks (6/7 passing)` means one is still running. While it runs its key **vanishes from
`dynamicChecks`** — the readiness row is the only view — and a push discards the run (~20 minutes;
the key comes back "not run yet"). It is bound to the version and to the run set: a completed
rollout batch stales an approved review, so it is fired once more after Phase 5, before submit.
Outcomes are `approved`, `revision_requested`, `request_changes`. **Rollouts run the moment the
problem reads a FRESH HUMAN REVIEW: Auto Review `approved` on the current version — the bands are information, never a
gate** — `scripts/olympus.sh gate "$ID"` prints GO / NO-GO and `rollouts-run` refuses on NO-GO;
only `revision_requested` / `request_changes` is a fix round; a 1 or 2 on any band is read for its
findings and blocks nothing. A stale `approved` (any push since the review) is NO-GO: recapture, re-fire Auto Review, batch only on a fresh `approved`.
`gate` also prints the portal's **re-eval offer** (`RE-EVAL: ELIGIBLE` / `not offered`): when a run among the last 100 has the current description / Dockerfile / commit (a tests/solution-only push, or a description reverted byte-exact to an old batch's), the preserved solver patches are re-graded
(`olympus.sh reeval-run`, 30 % of the fresh price - about 17 tokens for the 12-run pool) in place of a fresh batch, and `rollouts-run` refuses
while that offer is open.

**After a batch, its Tests dimension reads the passing agents' patches.** Two precedents, both
Description 3 / Solution 3 / Tests 1 / `revision_requested`: (a) after a 2/10 batch — *"an observed
agent implementation passed all 110 tests"* while clearing failure history on a fresh-but-unanswered
scan (every test started from zero strikes, so *ignore* and *reset* were the same observation), and
another while keying registrations on `(pid, started_at)` without `refreshed_at` (the race test only
had the different-PID variant); (b) with **no runs at all** — the reference changed two production
files (`leet` history-key escaping, `RunUpserter.UpdateMetrics`) that no test reached, so *"leave
the file unchanged and pass"*. Both are found beforehand by `scripts/olympus.sh omitscan` and the
shadow panel (SKILL.md Phase 5, `references/fp-panel.md`); the repair is always the exact test the finding
describes, through the production entry point, anchored in the prose.

**It is stochastic, and heavily so.** One run received `revision_requested` **24 times and then
`approved` on run 25 against byte-identical artifacts** — nothing edited between run 1 and run 25.
Per-finding recurrence across those runs:

| finding | runs reporting it |
| --- | --- |
| updater dirty-check untested | 2, 4–10, 16–24 |
| operator after balanced-paren value not recognised | 3, 4, 10, 15, 16, 20, 21 |
| oversized decimal literal untested | 1, 3, 4, 15, 25 |

The approving run **did not examine** the first two. Both defects shipped, and both reproduce without
any grader. So: **a run that omits a finding is not evidence the finding is fixed.** Frequency across
runs is the signal, not the last verdict. Never re-run it hoping for a better outcome — that is
sampling, not fixing. See "Checks are stochastic" in `SKILL.md`.

Reports `outcome: revision_requested | approved` plus scores on Problem Description, Tests, and
Solution & Code out of 3, with findings tagged S* (solution) / T* (tests) / P* (prose) and a severity.

Read `.output.<section>.band` as the progress signal — `description`, `solution`, `tests`, each 1–3,
each set by its own highest-severity surviving finding. A section moving 1 → 3 tells you the fix
landed even while `outcome` still reads `revision_requested` because of a different section.

Its High findings on the solution side have repeatedly been **real bugs** — deduplication by string
where identity was meant, validation running after normalization dropped a path, stale state reused
across cycles, a not-found branch returning success and losing data. Treat solution-side High
findings as genuine and reproduce them before repairing.

It frequently runs against a **stale** version. Check the timestamp against your last push before
acting on anything; several rounds have been spent re-fixing findings that were already fixed. The
fastest check is not the timestamp but the finding's own `evidence.quote` — it cites an exact source
line, so `grep -rF` it in `repo/`. A quote that no longer exists means the finding is already fixed.

Its **Medium** findings are the trigger for switching a declined fairness suggestion into a
description clause — see "When two panels contradict each other" in SKILL.md. A coverage gap that the
advisory fairness list repeats forever is noise; the same gap raised here as a material issue is
worth words in the description.

`authorGuidance` is worth reading in full even when every issue is stale: it reports whether agent
runs happened and what they converged on. "Three implementations converged on X and all collided"
is direct evidence about difficulty and about whether a requirement is discoverable — the kind of
signal no other check gives you.

## verifierIncompleteness (Verifier Incompleteness audit)

**Never run, never read — standing policy since 2026-09-12.** The section below is kept only as a
record of the key's shape for boards where an old version fired it; the sole reason to touch it is a
platform gate that names it, cleared once with `--force`, output ignored.

A real check key. Earlier versions of this file said it had no CLI key and had to be discovered
live; that was wrong. It appears on the board after its first trigger and behaves like every other
key, with one gate:

```bash
scripts/olympus.sh run-one  <ID> verifierIncompleteness   # refused until verifySolution is a fresh PASS:
#   ConvexError data: "Cannot run verifier incompleteness: verify_solution must pass first"
scripts/olympus.sh audit    <ID>                          # prints "IGNORED BY POLICY" (never run)
scripts/olympus.sh findings <ID> verifierIncompleteness   # full output
```

Output shape:

```
output: { verdict: "INCOMPLETE" | "COMPLETE", summary, requirements[], patchValidation,
          agentSteps, agentMessages, executionTimeSeconds,
          gaps: [ { title, severity, description, requirementIds[], wrongImplDescription,
                    probeDescription, evidence, demonstrated, plausibility, remedyTestNames[] } ] }
```

plus two scalar keys beside the board, `_verifierIncompletenessOriginalTestPatch` and
`_verifierIncompletenessProposedTestPatch`, and the `_verifierIncompletenessRunsEnabled` flag.

| Fact | Consequence |
| --- | --- |
| `INCOMPLETE` is not a readiness criterion (ten of nineteen accepted problems carry it, stale) | It gates nothing except through freshness: a stale record blocks Auto Review like any stale quality check; a run *in flight* makes `runs run` refuse with "quality checks running". |
| It regenerates its gap list every run | One read per `test.patch` version. A second run is a new sample, not a confirmation; re-fire only to clear the Auto Review gate. |
| It is NEVER run (standing policy) | Do not fire it, do not wait on it, do not read it, keep no ledger. `verifyFairness` (PASS, zero coverage suggestions) and `solutionQuality` (Fully Met x2) are the loop's oracles; the Tests band at 3 is the priority. |
| Its completion stales `autoReview` | Never fire it while a review runs. |
| `patchValidation` has reported its own proposed patch breaking the base suite (`base (no solution): FAILED (868 tests, 866 passed, 1 errored, 1 skipped)`), and its tests have been ruled unfair by the fairness panel | Never apply the proposed patch wholesale. |

Triage per gap: `demonstrated: true` with a fair assertion → implement, preferably inside an
existing red test body so the f2p set does not move (no precheck recapture); `plausibility` low, or
a probe phrased conditionally → decline with the reason in the pinned table; a gap the fairness
panel has ruled on → the fairness panel wins, it is the blocking check; a gap whose probe the
*reference* fails → a solution defect first, then a test. When it disagrees with a fairness panel,
the audit only demonstrates that a gap is *possible*, not that closing it is fair.

## crossRunAnalysis

Materialises on some boards only (two of nineteen accepted problems carry the key). It is never
triggered — accepts the trigger, produces nothing on most boards — and `next` lists it SKIP. Read
it when present; it summarises agent-run clusters and is advisory.

## Prechecks

Only `FAIL` blocks; `WARNING` is advisory. Read the warnings anyway — several have escalated to
`FAIL` on a later run once other things changed.

| Check | Meaning | Repair |
| --- | --- | --- |
| `utf8_validation` | Non-ASCII in the description | Replace em-dashes, smart quotes, arrows with ASCII. Verify with `LC_ALL=C grep -n '[^ -~]'`. |
| `description_word_count` | **Fails above 400 words since 25 Dec 2026** (it read `350/400`; the line was 1,000 until 24 Dec and 400 on 2 Oct). On 25 Dec it counted the text alone (350 for 350 by `wc -w`); on 24 Dec it still added the title. Write to 400 minus the title's words | Cut whole bullets of motivation or restatement, then a rule family with its tests - never below the point where a tested requirement loses its prose anchor (author cheat `cut4`). Fold a hint into a sentence that is already there, and pay for it in paragraphs the wording gate has not flagged. |
| `description_conciseness` | Specific sentences to cut | Take the cuts that are genuinely background. Decline any cut that removes the anchor for a tested assertion, and record why. |
| `predictable_test_names` | A test **filename** an implementer would also choose | Rename the *files* with a random suffix (`multiscan_c4f7b21e_test.go`). Leave test *function* names alone — renaming those invalidates the f2p/p2p identity set. |
| `problem_and_test_quality` | Assorted test-quality notes, e.g. asserting internal JSON layout | Rewrite to walk parsed output for values rather than indexing positions. |
| `test_patch_format` | `base` mode runs newly added tests, or `new` mode omits some. Flips warning → FAIL on identical bytes (stochastic) | Base mode must contain **only** pre-existing tests; new mode must contain **all** added ones. The "base regression file" pattern violates this — delete the file and cover those sentences through `new`-mode tests, or drop the sentences. A guard test green in both states belongs in neither mode. |
| `test_patch_alignment` | Description does not name interfaces the tests exercise; an `error` row is a description-vs-test **contradiction** | `warning`: add the request-parameter names / schemas, verified against the source rather than recalled. `error`: fix by stating the behaviour the tests assert. |
| `problem_and_test_quality` "spec/test conflict" | A hint or clause contradicts a test | The panel is right: a hint is a spec edit. Re-run the traceability matrix on the new clause. |
| `dockerfile_validation` | Unpinned installs; provenance; "package not in requirements". **Stochastic on identical bytes** — flips warning ↔ FAIL across runs | Pin tool versions (`@v2.1.0`). An unpinned `apt-get` behind a `command -v` guard is defensible — record the reason. One sanctioned re-run on a flip; never rebuild the image for it. Declines need an in-image probe (section below). |
| `editable_install_guidance` | Python: the image installs the package non-editably, so the solver's edits are invisible to tests | `pip install -e .` (or the equivalent) in the Dockerfile — before the first build only; afterwards it is a rebuild with evidence. |
| `description_technical` | Prose reads as motivation or narrative rather than a technical contract | Rewrite the flagged sentences as observable behaviour; keep every identifier. |
| `valid_test_patch` / `valid_solution_patch` | Patch does not apply at the pinned commit, or touches nothing | Regenerate from a clean worktree at the pin; check the three apply orders (base+test, base+test+solution, base+solution+test). |
| `llm_dedup` | Similarity to an existing problem in the corpus | A `fail` is terminal for the pick — report it; a `warning` names the overlap and is answered by the description's framing, not by edits. |
| `plagiarism_review` | Overlap with the known corpus | Usually passes. |

Readiness counts **stages**, not checks (`5/5 passing`): a stage whose worst row is `warning`
counts as passing; only a `fail` row fails its stage. `prechecks` prints settled stages only — a run
still `pending` looks clean, so confirm with `intake`.

## Declining `dockerfile_validation` warnings — evidence, not reasoning

A `dockerfile_validation` warning may be declined only after the scenario it names has been
**reproduced or refuted inside the built image**, with the command and its output recorded next to
the decline in `handoff.md`. A warning about repository modification, missing files, or toolchain
provenance is never declined on reasoning alone: those defects are invisible to `verifyBuild`, to
the offline 2x2, and to every quality check, and surface first as a spent rollout. (Precedent: a
"Repository modification" warning about `rm -rf .git && git init` was declined twice on
sound-sounding reasoning; the pinned commit no longer resolved inside the container and the first
rollout aborted with `fatal: not a tree object`. `scripts/olympus.sh pinprobe <pin> <image>` replays
that inspection for every test-patch path as uid 1000 and 4242; run it after every image build.)

## Refusal texts — every guard is a to-do

A `ConvexError` on a trigger is the platform telling you what to do next; the `data:` line is the
instruction. Never re-fire on one, never conclude a verb is unsupported from the banner.

| Text (verbatim) | Meaning | Do |
| --- | --- | --- |
| `Prechecks must pass (and be fresh) before running the Scope Gate` | prechecks stale or failing | `prechecks-run`, wait, then `scopegate-run` |
| `Run and pass the Scope Gate before running checks` | quality trigger on a fresh board | `scopegate-run`, wait |
| `No image built yet - click Build Image under the Dockerfile field` | no first image | `build-run` |
| `Dockerfile or commit changed since last build - click Rebuild` | image stale | `build-run`; every check refuses until BUILT |
| `Image build exceeded 50m timeout` | build too slow | cut the warm-up; a Dockerfile round |
| `Auto Review is already running` | queue guard | poll |
| `Finish the other submission criteria first - Auto Review is the last step: …` | work list | clear each named item, re-read (free) |
| `Agent runs are still in progress — their results would immediately stale this review` | batch running | wait for the batch |
| `Cannot run verifier incompleteness: verify_solution must pass first` | gate | fresh `verifySolution` PASS first |
| `Prechecks are stale - re-run them before running agents` | rollout guard | `prechecks-run` |
| `The Scope Gate is stale - re-run it before running agents` | rollout guard | `scopegate-run` |
| `Quality checks are stale…` / `Quality checks must be run before running agents` | a stale *or running* quality check (`verifierIncompleteness` included) | `next`, fire RUN rows, wait |
| `Quality checks must not have failures before running agents` | a FAIL on the board | fix it; a declined false finding still needs its one re-run |
| `Vega is not available as an evaluator on your tier` | preset or `--evaluator vega` | `--solver <codename the plan prints> --evaluator orion` (Orion or Nova evaluate; Vega never does) |
| `Hints are not enabled for this submission type` | `--hint-file` | the hint goes in the description |
| `Cannot submit as olympus. Pending: No false positives, Auto Review.` | submit gate | the pools complete (the Nova probe, then the cohort to 8 Nova + 4 Orion, Vega to 4 when Orion has no pass; every agent row passing), `autoReview` once more (never between batches), `fpgate` GO, then `olympus.sh fp-run` to `fpverdict` CLEAN or CAVEAT = APPROVED (FALSE_POSITIVE = `newversion`, the class repair of `references/fp-panel.md` and the line walked again), then submit |
| `Update the Shipd CLI to 0.4.3` (first seen 7 Dec 2026 on a check's log, again 8 Dec on the balance read; both direct reads) | the quest wants the CLI's version (`cliVersion`) on every call | nothing: `shipd-cli.mjs` retries once with the installed CLI's version from `shipd version`. The same refusal again means the installed CLI is older than the quest wants: tell the user (`npm install -g @shipd-ai/cli`) ([gVisor #13688](approved-gvisor-13688.md#9-platform-and-harness-notes)) |
| bare `ConvexError: Server Error`, no `data:` | wrong enum on `create` (`very_hard`), a serialized dynamic-check queue, or a swallowed guard | check the enum; `checks view` before retrying; read the script's stderr for a `data:` line |

## Outage signatures — not findings

- The same error text on several checks within ~12 s of a trigger.
- `verifyFairness` FAIL with `executionTimeSeconds` ≈ 1.8 and an empty findings list.
- Nine precheck rows reading `Check could not complete. Please retry.`; a 30 s re-roll loop failed
  six times where one 180 s wait cleared it on the second attempt.
- `EnvironmentStartTimeoutError` at ~2070-2140 s on a verifier.
- The first `checks view` after a session resume returning the previous payload — compare
  `executionTimeSeconds` with the last snapshot before believing a verdict changed.

Retry at three-minute intervals, no edits. An outage that has cleared leaves error records with no
verdict; those are `--force` re-runs.

---

## rolloutCoach

New on the board since the v2 bar (2026-10-09). A dynamic check (3 tokens) that reads the finished
pool and writes advice: `poolRead` (what the runs show), `concerns`, a "Left alone" list (what it
would not touch), a "Tempting, but don't" list and a trajectory read. Triggered like any dynamic
check (`runDynamicChecks.triggerDynamicCheck({versionId, checkKey: "rolloutCoach"})`; `run-one <ID>
rolloutCoach` once the key exists on the board), state through `rolloutCoach.getRolloutCoachState`,
feedback through `rolloutCoach.submitRolloutCoachFeedback({jobId, rating: helpful | inaccurate |
didnt_help})`. It is **advice, not a gate**: no readiness row reads it, and nothing in this skill
waits on it. Read it once after the pool is complete, before the one re-review, and treat each line
like any panel line: a claim to verify against the runs' `testLog` and patches, never an order.

Policy NEVER (2026-10-12): `run-one rolloutCoach` hung 120 s; Auto Review fired and approved with it STALE twice.

## What each trigger costs

Live `questConfig` (2026-10-09; base costs `k0` with `checkTokenCostOverrides` applied):

| Trigger | Tokens |
| --- | --- |
| Rollout run (by the requested solver codename) | Nova 4 · Orion 6 · Vega 8 (Castor 15; antigravity 2) |
| The v2 pool, 8 Nova + 4 Orion | 56 (+ 32 for Vega's four) |
| Re-eval of preserved patches | 30 % of the fresh price (`reEvalPriceRatio`) |
| `verifyBuild` / `verifyTests` / `verifySolution` / `verifyFlakiness` | 0.5 each |
| `verifyFairness` | 1.25 |
| `taskQuality` | 3 |
| `solutionQuality` | 2.5 |
| `descriptionQuality` | 4 (override) |
| `autoReview` | 10 (override) |
| `verifierIncompleteness` | 4 (override; never fired) |
| `crossRunAnalysis` | 6 (never fired) |
| `rolloutCoach` | 3 |
| bundled prechecks | 0.5 |
| FP check | 8 (`fpCheckRequired: true`; the contest is off: `fpCheckContestable: false`) |

This account: Diamond, drip 35 a day to a cap of 700 (`contributorTokens.getBalance`). A full
engagement from HUMAN REVIEW to APPROVED with no repair is about 56 (pool) + 10 (the one re-review)
+ 8 (FP) tokens; every `2emh` / `2ctx` / `2hld` push re-runs the pool.

Measured on four approvals on another account (2026-10-12, `token-log.tsv`): a 4-run Vega batch 32, a 2-run 16,
8 Nova 32, Auto Review 10 at the fire plus 4 at landing, prechecks 8.5, Scope Gate 0.5-4, the FP check 8, a re-eval
7 for 4 runs, `descriptionQuality` 4, a push's recapture 15-50. `olympus.sh tokens <ID> [event]` reads the balance
for free and keeps `fp/token-log.tsv`.
