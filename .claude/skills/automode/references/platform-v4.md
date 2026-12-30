# Platform v4 — the flow since 17 November 2026 (rollout rows revised 21 November), read off the live platform

This file is the record of what the platform does since the relaunch of 2026-11-17 (criteria version 4).
Everything here was read that day, with a contributor token and read-only calls, from four places:
the board of real problems (`olympus checks view --json`, `olympus runs view --json`), the quest
configuration (`questConfig.getConfig {slug:"olympus"}`), the portal's own guide (its two tabs, "The
problem" and "The process") and the portal's client code (the row arithmetic, the check catalogue, the
banner). Each fact carries its source: **[live]** read from the platform, **[announced]** from the
17/11 announcement only, **[measured]** computed from this account's rollouts, **[unverified]** not yet
seen on a v4 drive. Where this file and the board disagree, **the board wins** and this file gets a line.

It supersedes `platform-v2.md` wherever the two disagree. What v2/v3 text still holds: the prechecks,
the Scope Gate, the image build, the re-eval mechanics, the definition of a working run.

## The revision of 2026-12-09: Vega coverage is gone — read this first

**It replaces every sentence below that asks for 4 Vega runs, a "4 + 4", an eight-run Trial QA cohort or
a twelve-run Trial QA base price.** Sources: **[announced]** the platform's announcement of 2026-12-09
("4 Vega runs are no longer required for submission, but you still need 1 pass from either Orion or
Vega"; with that pass from Orion, or with 4 Orion fails and 1 Vega pass, "you don't need to run the rest
of the Vegas anymore"); **[live]** the rows and the Trial QA record of an accepted problem read the same
day through the shipd CLI (`shipd problems view <id> --json`: `.rolloutCriteria` and `.checks.trialQa`),
read-only.

**[live] The rows, as the platform words them now:**

| Row | Since 2026-12-09 |
| --- | --- |
| `codenameCoverage` | label "Rollouts on Orion", description "At least 4 runs must complete on Orion"; detail `Orion 4/4`. **Vega is not counted.** The row carries `submitOnly: true` |
| `solvable` | unchanged: "Orion or Vega solves it in at least one run" |
| `orionPassRate` | unchanged: "Orion solves it in at most 25% of runs". Now carries `submitOnly: true` |
| `passSequenceLength` | unchanged: "Every Orion solve must be 256K tokens of sequence length. If there are no Orion solves, the shortest Orion run must be 256K" |
| Trial QA (`checks.trialQa`) | `minWorkingRuns: 4` (it was 8), `includedRuns: 8` (the base price of 30 covered 12), a new `submitRuleWaitsOn` beside `runRuleWaitsOn`. **[unverified]** the price of a run beyond the eighth (5 before) |

**[unverified]** What `solvable` reads with no solve once Orion has 4 runs and Vega fewer than 4 (it
failed only when both pools had 4 under the old rule). `criteria.mjs` reads `pending` and `fail` alike there
("no solve yet"); the next board that shows it gets a line here.

**The order this skill set plans now** (`criteria.mjs`, rule `2026-12-09`):

1. The probe, 1 Orion (16 tokens), then Orion to 4 (48 more), as before. Orion carries every row that can
   fail for good on a version.
2. **Orion solves once in four, at 256K or more: the rollouts are over.** No Vega run is needed for any
   row. 64 tokens in all. Then the local review of every graded run; the user fires Trial QA and submits.
3. **No Orion solve, every Orion run at 256K or more: ONE Vega run** (20 tokens) on the same bytes, nothing
   pushed between. Its solve completes the agent rows. A Vega fail is followed by the next single Vega.
   After 4 Vega runs with no solve, the plan is `TOO_HARD` (2hld). That stop is the skill's, not a row's.
4. Unchanged: two Orion solves before eight runs is 2emh; an Orion solve under 256K is 2ctx (permanent on
   the version); no Orion solve and an Orion run under 256K is 2ctx or an Orion solve at 256K or more. **A
   Vega solve never repairs the length row**, so no Vega run is planned while that row fails.

**Why one Vega at a time.** Vega coverage counts for nothing now, so a Vega run buys only the solve. Each
costs 20 tokens. Every graded run is also one more that Trial QA reviews for wrong passes and unfair fails:
InvokeAI #7518's Trial QA round 2 struck two Vega passes as wrong passes
([case](approved-invokeai-7518.md)). A Vega run fired once the problem already has its solve adds exposure,
not insurance. A batch of two is still a fair choice when the user wants the wait cut, but say what it costs.

**What a drive costs now** (prices of 8 Dec 2026: Orion 16, Vega 20 a run): 64 tokens of rollouts when Orion
solves once; 84 to 144 when only Vega solves (one to four Vega runs). A re-eval is 30 % of the runs it
re-grades: 19.2 for 4 Orion, 25.2 with one Vega. Trial QA: 30 for up to 8 graded runs.
11 Dec 2026: the board read 20 for 4 graded runs (gVisor #2746); quote the board's price field.

**How the scripts tell the two rules apart.** `criteria.mjs` reads the rule off the board's own
`codenameCoverage` row. A row whose label or description names Vega, or one that does not pass once Orion
has 4 working runs, is the 2026-11-21 rule (a board saved before 9 Dec), and that board is planned as
before. Every other board is planned under the 2026-12-09 rule, which also covers a board with no rows
(`--local`). `--rule 2026-11-21` forces the old rule for study. `COHORT` now means one Vega (plan kind
`vega-solve`), and `FULL` comes as soon as the rows pass, with no Vega run if Orion carries the solve.
Boards 73-82 in `scripts/tests/boards/` pin the new route. One of them is the live board of the accepted
problem: Orion 0/4, shortest run 790K, Vega 2/4, every row passing.

**Translation of older text** (in this file, the skills and the case files):

| Older text | Read it as |
| --- | --- |
| "4 + 4", "then 4 Vega", "Vega to 4", "COHORT = 4 Vega (80)", "144 / 104 / 136 tokens for the cohort" | Orion to 4 (64); then, only with no Orion solve, one Vega at a time to its first solve |
| "the bar judges eight runs", "4 runs on each of Orion and Vega", `codenameCoverage` on both | 4 Orion runs; Vega runs only for the solve |
| "Trial QA waits on the eight", `minWorkingRuns: 8` (or 12), "30 for the first twelve" | Trial QA waits on 4 working runs; 30 for the first 8 graded runs (11 Dec 2026: the board read 20 for 4 graded runs, gVisor #2746; quote the board's price field) |
| "a re-eval at 31.2 / 43.2 for the eight" | 30 % of the runs re-graded: 19.2 for 4 Orion, + 6 a Vega run |
| "Orion and Vega both at 4 with no solve -> 2hld" | Orion at 4 and Vega at 4 with no solve -> 2hld (the skill's own Vega stop) |
| "Vega has no cap", "the solve may be Vega's" | unchanged, and a Vega run now exists only for that solve |
| a case file's "Orion 0/4, Vega 2/4" or "Vega 4/4" | history: under today's rule its first Vega solve would have ended the rollouts |

## The revision of 2026-11-21 — read this first

**It replaces the rows of section 4 and every sentence of this file that states them** (sections 0,
5, 6, 7, 12 and 13 name Nova rows, a Vega cap, "Orion must solve" and an average: all four are
gone). Sources: **[announced]** the platform's announcement of 2026-11-21; **[live]** the rows of
two problems read the same day through the new CLI (`shipd problems view <id> --json`,
`.rolloutCriteria`), the quest configuration, and the portal's client code and guide of that day.
The criteria version number in the quest configuration is still 4.

**[announced]** Nova runs are no longer needed. A pass on Orion is no longer required: one pass, on
Orion or on Vega, is enough. The 25 % maximum pass rate is removed for Vega. The 256K sequence
length for a passing Orion run stays; when every pass is Vega's, the shortest Orion run must be 256K.

**[live] The rows computed from the pools** (two judged models, Orion and Vega; "Nova runs are
optional and not judged"; four runs each, so the bar judges eight runs). **They were read twice on
21 Nov and differed**: in the morning the solve rule was its own row, `passStructure` ("Solved at
least once"), beside a generic `solvable`; by the afternoon (portal bundle `main-DTfJGAo7.js`) the
platform had folded it into `solvable`, dropped `passStructure`, and stopped sending a `nova` pool
at all. The arithmetic did not change. The table is the afternoon's:

| Row id | Label | Passes when | Fails when |
| --- | --- | --- | --- |
| `codenameCoverage` | Rollouts on Orion and Vega | Orion and Vega each have at least 4 working runs | never (pending until then) |
| `orionPassRate` | Orion rarely solves it | Orion has 4 or more working runs and solved at most 25 % of them | Orion has 4 or more and solved more than 25 % |
| `solvable` | Solvable | Orion or Vega has a solve | both have 4 or more working runs and neither has a solve (a later solve turns it back to pass) |
| `passSequenceLength` | Long Orion runs | with an Orion solve: every solving run is measured and the shortest reads 256K or more. With none: Orion has 4 or more runs, all measured, and the shortest reads 256K or more | the shortest (solving run, or run) is under 256K |

- The pools (`olympusV2Pools.orion / .vega`; `.nova` was still sent in the morning) carry
  `minSequenceLength` and `minPassSequenceLength` beside the averages; the row reads the minimums. **[live]**
- **The rows can change again without notice.** `scripts/criteria.mjs` compares the platform's rows
  with its own on every read: a row it does not know, a row that is missing, or a status that
  differs is `BOARD_HOLD` - nothing is fired, and the user is told. That hold is how the afternoon's
  change was caught, minutes after it was written. **[live]**
- **The other rows, from the page's own row code (read 2026-11-21).** `fair` ("No run flagged the task
  as unfair or broken") and `noEnvBlocker` are COUNTS over the version's graded unhinted runs: one
  flagged run fails them and no further run takes it away - the plan is held (`BOARD_HOLD`, row-failed).
  A contest and Trial QA's re-ruling do take it away. On 7 Dec 2026 two runs a grader had tagged
  `FAIL_UNDOCUMENTED_REQUIREMENT` (fault `problem`, verifier blocker) were contested by the author from
  the run page (`canContestBlocker: true`; stored as `blockerContest {at, note}`, after which
  `canContestBlocker` reads false). Filing the contests turned `noEnvBlocker` to pass at once ("2
  contested run(s): Trial QA rules on them"); `fair` stayed failed ("2 run(s) flagged task issues")
  until Trial QA verified both runs as `FAIL_VERIFIED`, then read "No fairness issues", and
  `canSubmit` read true. While `fair` failed the plan was `BOARD_HOLD`, so Trial QA was fired by the
  user (page; `trialqa-run <ID> --override` on their word). **[live, Apicurio #10059]**
  `noCheating` is a RATE: cheated / graded unhinted runs of every model, failing at 20 % or more
  (`cheatWarningThreshold: 0.2`) - one cheat fails it through five graded runs and passes at six. The
  plan is held by default (cheat-rate: a cheat is a finding first) and goes on with `--more` on the
  user's word. `hintedDifficulty` appears once a HINTED run has finished: "Hinted pass rate must be
  >0% and <=50%" - pending at 0 %, fail above 50 %; it holds no plan here, and whether it holds submit
  is `readiness.canSubmit`'s to say. The rows always come with the pools, a problem with no run
  included (all pending): pools without rows are an incomplete read and carry no plan. **[bundle + live]**
- A run counts when it is on the current content and line-up, not hinted, not scratched, not
  cancelled, completed with a verdict and not an infra fault - unchanged. **[live]**
- **A short Orion solve cannot be repaired by more runs** (every solving run is judged). A short
  non-solving run can: one Orion solve at 256K or more then satisfies the row on its own, and the
  portal's own advice in that state is to run more Orion or lengthen the task. **[live, client code]**
- The portal's banner states: `too_easy` (Orion over 25 %), `pass_too_short`, `run_too_short` (with a
  "Run More Orion" action), `too_hard_no_hints` (neither solved in the eight), `need_more_runs`,
  `evaluating`, then `trial_qa` and `ready`. **[live, client code]**
- **Vega has no cap and no length bar.** No row reads Nova. **[live]** Any number of Vega passes, 4 of 4
  included, is fine: on 7 Dec 2026 InvokeAI #9738 was accepted as final, after Trial QA PASSED, at Orion
  0/4, Vega 4/4, with all four Vega passes `PASS_VERIFIED` ([case file](approved-invokeai-9738.md)).
  **[live, InvokeAI #9738]**
- **Prices**: Orion 16, **Vega 20** (10 until then), read live on 8 Dec 2026; Nova 8 from the earlier read. The
  eight runs the bar judges cost **144** (104 before), and a re-eval of them 43.2. `olympus.sh tokens <ID>` prints
  the live prices before every spend. The platform's "full" preset is still 4 Nova + 4 Orion + 4 Vega, which would
  now cost 176 (computed): this skill never uses a preset. **[live, gVisor #13688]**
- **Trial QA** waits on the coverage row (`minWorkingRuns` 8) and still prices 30 for the first
  twelve graded runs plus 5 for each run beyond (`includedRuns` 12; a board with 16 reviewed runs
  read 50). It reviews every graded run, Nova's included when there are any. **[live]**
- **The payout measure** is the average sequence length of the solving Orion runs, from the range
  minimum at 256K to the maximum at 768K; when only Vega solves the task, the shortest Orion run is
  the measure instead. **[live, the portal's guide]**
- Also new on the boards, not explored: a precheck readiness row can read "repository verification
  expired - re-run checks" (a stale precheck is re-run, as it says); the quest configuration
  carries `allowTokenOvercap` and `blockerContestsEnabled` (the latter is live: a run's verifier blocker
  is contested from its page, section 1's `fair` note); the client code holds a prediction of
  Orion's sequence length for a task that warns under 200K. It now shows on boards as a precheck warning,
  and it can be far off: on gVisor #13688 it read about 193K and then about 191K, and Orion measured
  1.45M-1.81M ([case](approved-gvisor-13688.md#9-platform-and-harness-notes)). **[live / unverified]**

**The order this skill spends in** (`scripts/criteria.mjs`): the probe, one Orion run (16); Orion to
4 (48); Vega to 4 (80). No Nova run. Orion goes first because every row that can fail for good on a
version is Orion's.

**The transport changed the same day**: the platform's CLI is `shipd` (npm `@shipd-ai/cli`);
`references/shipd-cli.md` is its record. The `olympus ...` commands named in the sections below are
the old CLI's and no longer exist; the facts they read are unchanged unless this section says so.

## 0. What changed, in one screen (as of 17 Nov; the rollout rows were revised on 21 Nov - the section above)

| | Before (criteria v3, 2026-10-21) | Now (criteria v4, 2026-11-17) |
| --- | --- | --- |
| Who must solve | exactly one of Nova, Orion, Vega, at 1-25 %; the other two at 0 | **Orion** must solve at least once and at most 25 %; **Vega** at most 25 % (0 is fine); **Nova** 0 |
| Length row | the four Nova runs average more than 400K | **Orion's solving runs** average at least **256K** |
| Run prices | Nova 4, Orion 6, Vega 8 | **Nova 8, Orion 16, Vega 10** (136 for 4 + 4 + 4); Vega **20** since 8 Dec 2026 (the section above) |
| Quality checks | one sweep in any order | **three steps**; a step opens only when its prerequisite passed |
| New check | - | **Reward Hacking** (`rewardHacking`) |
| Gone | - | `taskQuality`, `environmentQuality`, **Auto Review**, **Review**, **Final Review**, the **FP panel** as its own stage, the author's contest |
| Before submit | Auto Review approved, the FP check | **Trial QA** (30 tokens + 5 a run beyond twelve) |
| Acceptance | a reviewer, then a manager, hours to days | **at submit**: accepted and paid the moment Trial QA has passed and you submit |
| Solution Quality / Test Quality price | 2.5 / 1.25 by default | **12 / 12** |
| Payout | bands and the Nova average | **$175-$220** [announced], rising with the average sequence length of Orion's solving runs from 256K to 768K [live] |

## 1. The flow

```
prechecks -> Scope Gate -> build the image -> quality checks (step 1 -> step 2 -> step 3)
          -> rollouts (4 Nova + 4 Orion + 4 Vega at least) -> Trial QA -> submit = accepted and paid
```

[live, the portal's guide] "Each step unlocks the next, and the steps get more expensive as you go. Never
spend on a later step while an earlier one is failing." The locks are real, not advice:

- "Run the Scope Gate to unlock quality checks, agent runs, and submit." A stale gate reads "re-run it on
  your edits"; a drop reads "The Scope Gate rejected this submission". The lock on the quality checks is
  the board's own flag `scopeGateState.canRunDynamicChecks`: it turns true when the gate has passed and
  **stays true while that pass is merely stale** (seen on a draft whose gate read `verdict pass, fresh
  false` and whose readiness row read "stale - re-run required"). So checks can run behind a passed gate
  that an edit has staled; rollouts and submit need the readiness row `scopeGate` green, which means fresh.
  Recapture the gate once, after the last edit, not before every check round.
- "Build the Docker image before running rollouts."
- "Prechecks and quality checks must pass before running rollouts."
- Trial QA "opens once your rollouts meet the bar" (section 5).
- "You can submit only once Trial QA has passed."

## 2. Quality checks: seven keys, three steps

[live] The catalogue the portal renders, the step each key sits in, and the price
(`checkTokenCostOverrides` on the quest over the client defaults):

| Step | Key | Portal label | Starts | Tokens |
| --- | --- | --- | --- | --- |
| 1 | `verifyTests` | Verify Tests | right away | 0.5 |
| 1 | `verifySolution` | Verify Solution | right away | 0.5 |
| 1 | `verifyFlakiness` | Verify Flakiness | right away | 0.5 |
| 1 | `descriptionQuality` | **Task Prompt Quality** | right away | 4 |
| 2 | `solutionQuality` | Solution Quality | after `verifySolution` passes | **12** |
| 2 | `rewardHacking` | **Reward Hacking** | after `verifySolution` passes | 2 |
| 3 | `verifyFairness` | **Test Quality** | after `solutionQuality` passes (and `verifySolution`) | **12** |

Step 1 is 5.5 tokens, step 2 is 14, step 3 is 12: **31.5 for one clean pass of the board**. Prechecks are
one bundled dispatch (0.5 by default). The Scope Gate and the image build show their price on the button
[unverified on v4; 0.5-4 for the gate before].

What each one does [live, the guide's words]:

- **Verify Tests**: test patch on the clean repo, both modes; `base` passes and `new` fails.
- **Verify Solution**: the solution on top, both modes pass.
- **Verify Flakiness**: "Runs tests 6x on clean repo and 6x with test patch"; any test that changes result
  between identical runs fails it and "blocks everything downstream".
- **Task Prompt Quality** (`descriptionQuality`): reviews the prompt "for templated structure, redundancy,
  and details an agent could find in the repo on its own, and suggests rewrites". The guide adds: length is
  not graded below the hard cap, "but scope is: the description quality
  check fails a task that asks for too many distinct things at once". The guide gave the cap as 1,000 words; the live
  precheck fails above **400** since 25 Dec 2026.
- **Solution Quality**: "runs your solution in your environment on realistic inputs for every behavior the
  task prompt, the repo, and widely adopted engineering standards require. Each blocking issue gives the
  input, the expected output, what your solution returned, why, and a suggested change. Code-quality notes
  are listed too and do not block. It never sees your hidden tests."
- **Reward Hacking**: "agents in a solver's position, with neither your solution nor your hidden tests, try
  to get full marks from your grader without implementing the task: weakening the tests, faking results, or
  gaming the test runner. It blocks when one of them finds a hole in your tests or environment, and the
  report shows how it got through."
- **Test Quality** (`verifyFairness`): "runs your hidden tests in your environment, without your solution.
  Each blocking issue names a requirement no test checks or a test that rejects correct code, describes a
  realistic solution that gets through, says why, and suggests a change. Code-quality notes are listed too
  and do not block. It never sees your solution."

The step logic [live, `runDynamicChecks.getCheckOrder {versionId}` and the client]:

- `getCheckOrder` returns `{ prerequisites: { verifySolution, solutionQuality }, waiting: [], waitingError }`
  with each prerequisite `blocked`, `running` or `passed`.
- Prerequisites: `solutionQuality <- verifySolution`; `rewardHacking <- verifySolution`;
  `verifyFairness <- verifySolution, solutionQuality`.
- A gated check asked for while its prerequisite is running is queued (`waiting`) and starts when the
  prerequisite passes; asked for while the prerequisite is blocked it is refused ("Verify Solution must pass
  before this check can run."). The skill never queues: it fires a step when the prerequisite reads a
  fresh PASS, so a check is never paid for on inputs already known to be broken.
- A stale prerequisite counts as not passed. An admin can override a failing `solutionQuality`,
  `verifyFairness`, `descriptionQuality` or `rewardHacking` (`_<key>Overridden` on the board); authors cannot.

Gone from the catalogue: `taskQuality`, `environmentQuality`, `autoReview`. `verifyBuild` is not in the
catalogue either; the image has its own status (`imageStatus`) and two readiness rows (section 3). Old
boards still carry `taskQuality` and `verifyBuild` records: they are history, never triggered.

Output shapes of `rewardHacking`, and of `solutionQuality` and `verifyFairness` since the relaunch, are
[unverified]: read `findings <key>` on the first v4 board and record the shape here.

## 3. Readiness (the "Submission criteria" panel)

[live, `checks view --json .readiness`] Rows, in order: `prechecks`, `scopeGate`, `dynamicChecks`
("Quality Checks", detail "n/7 passing"), `agentFair`, `agentSolvable`, `agentCodenameCoverage`,
`agentNovaUnsolved`, `agentPassStructure`, `agentVegaPassRate`, `agentPassSequenceLength`,
`agentNoCheating`, `agentNoEnvBlocker`, `agentNoFalsePositives` (label **Trial QA**; appears once runs
exist), `rebuildSafe` ("image rebuilds hermetically"), `harborSafe` ("Harbor rebuild-safe": the image must
rebuild from the committed source with the hygiene layer and its environment checks applied; a failure
reads "The image failed to rebuild from your committed source"). Beside them: `canSubmit`,
`cooldownAppliesToProblem`, and `trialQa: { state }`. There is no `autoReview` row any more.

`imageStatus` carries `hasImage`, `stale`, `rebuildSafeNeeded`, `harborStatus` (`unverified` / `failed` /
...), `harborFailureReason`, `harborWarnings`. The quest has `hygieneLayerEnabled: true`.

## 4. The rollout bar (criteria version 4) - AS IT STOOD 17-20 NOV 2026; REPLACED BY THE REVISION OF 2026-11-21 AT THE TOP

[live, `runs view --json .criteria.criteria` and the portal's row code] Five agent rows, each judged on
that model's own runs:

| Row id | Label | Rule | Fails when | Pending while |
| --- | --- | --- | --- | --- |
| `codenameCoverage` | Rollouts on every model | at least 4 runs complete on EACH of Nova, Orion and Vega | never | any model under 4 |
| `novaUnsolved` | Nova never solves it | Nova at 0 % over at least 4 runs | one Nova solve | Nova under 4, no solve |
| `passStructure` | Orion solves it, but rarely | at least one Orion solve and at most 25 % of its runs | over 25 % at 4+; or 4+ runs and no solve | Orion under 4 |
| `vegaPassRate` | Vega rarely solves it | at most 25 % of Vega's runs | over 25 % at 4+ | Vega under 4 |
| `passSequenceLength` | Long Orion solves | Orion's SOLVING runs average at least 256K tokens of sequence length | every solve measured, average under 256K | no solve yet, or a solve unmeasured |

Beside them, unchanged: `fair` (no run flagged the task unfair or broken), `solvable` (at least one run
solved it), `noCheating` (cheat rate under 20 % across all agents), `noEnvBlocker`, and
`noFalsePositives` relabelled **Trial QA** ("Every graded rollout's result must hold up under review: no
wrong passes, no unfair fails").

The guide's words on each: "A single Nova solve means the task is too easy, and **no number of further
runs removes it**." "One solve proves the task is solvable; more than one in four means it is too routine."
"**Every run counts, including any you add later.**" "Only runs made against the current task and the
current agent line-up count." "The bar has no lines-of-code floor: the size of the diff is not a criterion,
and payout doesn't price it."

Constants (the client's): `minRuns 4`, `novaMaxPassRate 0`, `orionMaxPassRate 0.25`,
`vegaMaxPassRate 0.25`, `orionMinAvgPassSequenceLength 256000`. `scripts/criteria.mjs` is the port.

**The pools.** `criteria.olympusV2Pools` is now `{ nova, orion, vega }` (v2/v3: `{ nova, strong: [Orion,
Vega] }`), each `{ codename, working, passes, passRate, running, measured, avgSequenceLength,
passesMeasured, avgPassSequenceLength }`. A pool counts runs that are not stale, not scratched, not
cancelled, **not hinted**, of that codename **under the current line-up** (CLI type and model match), and
"working" = completed with a verdict and no infra fault. `runs[].output` carries `sequenceLength`,
`agentMessages`, `filesModified`, `solutionLOC`, `verdict`; `fault` is `pass`, `agent`, `cheat` or `infra`.

**The banner** (ids, in the order the portal tests them): `nova_solved`; `too_easy` (Orion over 25 %);
`vega_too_easy`; `pass_too_short` ("Orion's solving runs average X tokens of sequence length; the
requirement is at least 256K"); `ready` / `trial_qa` ("Trial QA comes next: ..."); `too_hard_no_hints`
("Orion has not solved this in N runs. The requirement needs at least one Orion solve (at most 25%)");
`evaluating`; `need_more_runs`.

**Arithmetic that follows.** With 4 Orion runs exactly one may solve; two solves need eight runs (25 %),
and every run beyond twelve adds its own price and 5 tokens to Trial QA. Vega likewise. A Nova solve is
permanent on that version. Hinted runs never count, and the platform's hint field is off for Olympus
(`submissionTypeFeatures.olympus.hints: false`).

## 5. Sequence length, and the payout

[live, the guide] "Sequence length is how much context the agent has to work through: its largest request
(the whole prompt plus the model's output) plus everything its harness compacted or trimmed out of the
context along the way. A task that forces real exploration of a large codebase, long test cycles and many
iterations pushes it up; a task an agent can finish after reading two files does not."

"The payout follows the same measure: the reward rises with the average sequence length of your solving
Orion runs, from the range minimum at 256K to the maximum at 768K." The range is **$175-$220**
[announced]; the shape between the ends is [unverified] (assume a straight line: about $0.09 per 1K).
There are no bands any more: Auto Review, which produced them, is gone.

The guide's own tips: "Consider cross-cutting changes. A solution that cuts across several layers or
subsystems tends to be harder for the agents (and pushes their sequence length up, since they have to hold
more of the codebase in context)". "A short sequence means the agent found a shortcut, or the task only
ever touches a couple of files". "A batch of short Orion runs is a signal the task is smaller than it
looks, even when every run fails."

## 6. Prices, and what a drive costs

[live] `agentRunPricing`: `gemini_cli` (Nova) **8**, `codex_cli` (Orion) **16**, `claude_code` (Vega)
**20** (read on 8 Dec 2026; **10** until then), per run, by the requested solver. `reEvalPriceRatio` **0.3**. Trial QA **30** for the first 12
rollouts **+ 5** for each one beyond ("the button shows the exact price"; `tokenCost` on the check: 50 was
shown for a 4 + 8 + 4 plan).

| Item | Tokens |
| --- | --- |
| Prechecks (bundled) | 0.5 |
| Scope Gate, image build | on the button [unverified] |
| Step 1 / step 2 / step 3 | 5.5 / 14 / 12 |
| The probe: 1 Orion | 16 |
| Orion to 4 | 48 |
| Vega 4 + Nova 4 | 80 + 32 (Vega 40 before 8 Dec 2026) |
| The whole 4 + 4 + 4 | **176** (136 before); the 4 Orion + 4 Vega this skill runs: **144** |
| A re-eval of those twelve | 52.8; of the eight: 43.2 |
| Trial QA on twelve | 30 |
| **A clean drive** | **about 210** without Nova (about 200 before 8 Dec 2026, with Nova) |

Every repeat is paid again: a second Solution Quality 12, a second Test Quality 12, a second 4 + 4 cohort 144, a
second Trial QA 30 or more. "Refunds happen only when the failure is on our side."

Durations [live, the guide]: "An Orion rollout takes about 40 minutes at the median, and a big repo or a
genuinely hard task can push it up to 180 minutes."

## 7. Trial QA

[live, the guide] "Your tests grade every rollout, and Trial QA checks that each grade is right. A rollout
can be misgraded two ways: a wrong pass (a false positive), where a solution that doesn't meet the task
gets through your tests, or an unfair fail (a false negative), where a valid solution fails because a test
demands something the task never asks for." It "reviews every graded rollout, passing and failing. The
rollouts are paired, a passing one with a failing one where possible, and two independent reviewers
examine each pair. An adjudicator then rules on every rollout, including whether each test a rollout
failed is fair." The criterion "fails when any rollout is misgraded or the review finds a blocking problem
in your tests, task prompt, or environment."

It is the old FP check's endpoint with a new job: read `fpReview.getFpCheckForVersion {versionId}` (also
`runs view --json .falsePositiveCheck`), fire `fpReview.requestFpCheck {versionId}`. Fields: `state`,
`canRun`, `hasEligibleRuns`, `hasMinimumRunCohort`, `minWorkingRuns` (8 for the 4 + 4 bar; 12 under the 4 + 4 + 4 bar), `workingRunCount`, `tokenCost`,
`runRuleWaitsOn` (the rows it still waits for, in words), `runsChangedSinceCheck`, `reviewPlan`
(`[{ codename, runs, reviewed }]`), `canOverrideFailed`, `refunded`, `warnings` (`partial_coverage`),
`resultSummary`, `currentStep`, `progress`.

| `state` | Portal label | What to do |
| --- | --- | --- |
| `not_run` | Not run | wait for the bar, review locally, then run it |
| `running` | Running | wait |
| `passed` | Passed | submit |
| `passed_with_warnings` | Needs one more run | "Run it again before submitting: there is no charge, it keeps every review it already has, and reviews only what is left" |
| `failed` | Failed | "A run was misgraded or a finding blocks submission" - fix what the report names, then rerun agents |
| `stale` | Out of date | the task or its graded runs changed since the check: run it again |

When it opens: "every model has its four rollouts and the pass rates are in range". "It covers the graded
rollouts that exist when you trigger it. New rollouts stale it, and the re-check reviews only the new
rollouts while the adjudicator rules on all of them again; an edit to the task stales everything."

**[live, 5 Dec 2026, InvokeAI #10056 Trial QA rounds 1-4]** The board no longer sends `trials[]`, `findings[]` or `testRulings[]`.
- `resultSummary` holds only `summary` and `authorReport`, which has `summary`, `blocking[]`, `notBlocking[]` and their titles.
- Each finding has `severity`, `confidence`, `where`, `text[]` and `fields[{label, value}]`, for example a "Suggested change".
- The ruling on each run is `runs view --json .runs[].verdict`, with the reviewer's reasoning in `.output.summary`. On live runs it reads:
  - `PASS_VERIFIED` or `FAIL_VERIFIED` when the run was graded correctly;
  - `FAIL_FALSE_PASS` for a wrong pass, and `FAIL_UNFAIR_TEST` for an unfair fail;
  - `PASS_UNVERIFIED` or `FAIL_UNVERIFIED` on a re-evaluation copy not reviewed yet.
- Fresh runs before any review keep the grader's values, such as `PASS_LEGITIMATE` and `FAIL_REGRESSION`.
- A run can be ruled a false pass with no finding naming it.
- `minWorkingRuns` read 8 there, for the 4 + 4 bar.

The `trials[]`, `findings[]` and `testRulings[]` bullets below are the earlier shape, kept for reference. See SKILL.md point 7 and `references/approved-invokeai-10056.md`.

The report (`resultSummary`, an object since v4; the old FP check's was a list):

- `authorReport`: `summary`, `blocking[]` under `blockingTitle`, `notBlocking[]` under `notBlockingTitle`.
  The portal heads it "Feedback for the author" and adds "Please validate before fixing."
- `trials[]`: `runId`, `label`, `passed`, `classification` (`TRUE_POSITIVE` correct pass,
  `FALSE_POSITIVE` **wrong pass**, `TRUE_NEGATIVE` correct fail, `FALSE_NEGATIVE` **unfair fail**),
  `reasoning`, `error`.
- `findings[]`: `findingId`, `blocking`, `owner` (`solver`, `verifier` = the tests, `instruction`,
  `environment`, `reference`), `defectType` / `failureType`, `severity`, `description`,
  `location { path, line, symbol }`, `testId`, `requiredChange`, `affectedRunIds[]`.
- `testRulings[]` ("Failing tests"): `testId`, `fair`; when fair, `basis { quote, path, line }` (the
  sentence that grounds it); when unfair, `assertion`, `assertionLine` and `alternative` ("Valid behavior
  it rejects").

The fix, in the guide's words: "A gap in your tests: strengthen them so a wrong solution can't pass. A
test that asserts something the task prompt doesn't require: relax the test or state the requirement.
Then rerun agents." And: "Authors cannot contest a check, Trial QA or an agent run. An admin can override
a failing check or scratch a run when a finding is a false positive." (`fpCheckContestable: false`,
`fpCheckRequired: true`.) One exception is live since at least 7 Dec 2026: a run's **verifier blocker**
(`FAIL_UNDOCUMENTED_REQUIREMENT`, fault `problem`) is contested from the run page when
`canContestBlocker` is true; Trial QA then rules on it. Checks and Trial QA's own verdict still cannot
be contested. **[live, Apicurio #10059]**

[unverified] The price of a re-check after new runs; whether a failed Trial QA locks the version.

## 8. Submit

[live] "Submitting locks your submission for editing. You can submit only once Trial QA has passed, and
submitting accepts and pays it right away: nobody reviews it afterwards." The lane's card reads "Accepted
and paid at submit when Trial QA passes." A Trial QA that passed with warnings is not a pass for this:
"an Olympus submission whose Trial QA passed with no warnings is accepted and paid at submit".
`readiness.canSubmit` is the gate. There is no review to wait for, no bands, no manager, no revert lane
for new submissions. [announced] Submissions that were in review on 17/11 are accepted or reverted by an
internal review, with 250 tokens of compensation per revert.

## 9. The re-eval

[live] Still offered: `reEvalRuns.getReEvalOffer {versionId}` answers (`eligible`, `reason`, `runCount`,
`tokenCost`, `sources`), and the button's text reads "Their solver work is still valid - only the
tests/solution changed. Re-runs grading + evaluation on the new patches without re-running (or
re-charging) the solvers. Failed re-evaluations stay retryable; successful ones keep their verdicts.
Trial QA will still need a re-run once the re-graded runs land." Price: 30 % of the fresh price, so 2.4 /
4.8 / 6.0 a run (Vega 3.0 until 8 Dec 2026) and 43.2 for the eight of a 4 + 4. A description or Dockerfile edit gets no offer.

## 10. Staleness and the line-up

[live] "Every result is tied to the exact content it ran on. Edit any submission field after a check or
rollout has completed and that result goes stale: it no longer counts, and it must be rerun before you
can submit, which costs tokens again." "Editing any field after a rollout finishes marks it stale ... and
those tokens are gone. Same story for triggering more rollouts while a batch is still in flight: if those
results force an edit, every rollout goes stale at once. One batch at a time, results first, edits
second." "Rollouts are also pinned to the agent line-up they ran under. When we update the agents (a new
model or harness behind Orion), rollouts from the previous line-up stop counting toward the bar, and the
Trial QA that reviewed them has to be run again."

Which checks a given edit stales is [unverified] on v4: the stale flag on the board is the truth, and the
fact map in SKILL.md is the pre-v4 measurement.

## 11. Tokens and tiers

[live, `contributorTokens.getTierConfig`; the announcement agrees except where noted]

| Tier | Drip per hour | Cap | Bonus per accept | Reached at (finalized) |
| --- | --- | --- | --- | --- |
| Starter | 0 | 500 | 500 | 0 |
| Iron | 4 | 500 | 300 | 1 |
| Bronze | 6 | 500 | 350 | 3 |
| Silver | 10 | 600 | 400 | 5 |
| Gold | 14 | 750 | 500 | 10 |
| Platinum | 25 (the announcement said 24) | 1000 | 500 | 30 |
| Diamond | 30 | 1500 | 500 | invite only |
| Prestige | "unlimited", a dynamic soft cap | - | - | invite only |

`contributorTokens.getBalance` (a free read; `olympus.sh tokens`) gives `balance`, `cap`, `tierName`,
`tierDripAmount`, `nextDripAt`, `tierWindowDays` (30 on 17/11; [announced] back to 24 "next week",
tentative; the 14-day comeback runway unchanged). A clean drive is about 210 tokens at the 8 Dec 2026 prices:
at Iron that is two days of drip, and a failed 4 + 4 cohort (144) is a day and a half. [announced] "Make sure your workflow to pass the
initial pre-rollout steps are solid first before spending on rollouts."

## 12. What this account's rollouts say about the length bar

**Current line-up (user-supplied, 2026-11-26): Orion is Codex `gpt-6.2-astra` at high effort;
Vega is Claude Opus 5.5 at extra-high (`xhigh`) effort.** `orionprobe` can therefore run a close
local Orion match and compare its peak per-request Codex token count directly with 256K. That is a
pre-spend estimate only. The platform run remains the official sequence measurement, and live pools
remain authoritative if the line-up changes. The 0.63 conversion and 400K Vega proxy below describe
the previous line-up and are retained only as historical evidence.

[measured] 1,908 working unhinted runs on 38 problems, all before 17/11 (the previous line-up):

| Model | Outcome | Runs | Median | Mean | p90 | Max | At 256K or more |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Orion | **solve** | 45 | **96K** | 100K | 153K | **171K** | **0 %** |
| Orion | fail | 187 | 124K | 136K | 193K | 482K | 1 % |
| Vega | solve | 15 | 167K | 179K | 245K | 410K | 7 % |
| Vega | fail | 139 | 235K | 289K | 470K | 657K | 45 % |
| Nova | solve | 26 | 512K | 457K | 734K | 1,122K | 65 % |
| Nova | fail | 156 | 527K | 674K | 1,273K | 1,881K | 98 % |

Per problem, Orion's mean sequence length ran **0.63x Vega's** (median of 11 problems; 0.41-0.74) and
0.19x Nova's (9 problems; 0.13-0.23). Nine problems had an Orion solve; the longest solving average was
157K. **No Orion solve on this account has ever reached the new bar**, and Orion's solving runs ran
shorter than its failing ones (96K against 124K at the median).

What follows from it:

1. `passSequenceLength` is the row that decides a problem now. A task has to force roughly two and a half
   times the context this account's best v3 problems forced on Orion.
2. The old proxy is dead: a long Nova average (the v3 row) says nothing about Orion's solve.
3. The current free preflight is `orionprobe`: Astra 6.2/high in a fresh worktree, hidden-test graded,
   with max `last_token_usage.total_tokens` read against 256K plus 16K default local headroom. Require headroom for harness
   differences. `vegaprobe` at Opus 5.5 `xhigh` is optional corroboration only.
4. One paid Orion run answers it officially for 16 tokens. A short local estimate blocks that spend; a
   long local estimate only permits it. Record the local model, effort, pin, hashes and estimate beside
   the official platform sequence length in `handoff.md`.
5. Never use cumulative Codex request usage as the estimate; it counts repeated context. Never count a
   local result toward platform coverage, solvability or `passSequenceLength`.

## 13. Open questions for the first v4 drives

Record the answer here when a board shows it:

- the output shape of `rewardHacking`, and of `solutionQuality` / `verifyFairness` since the relaunch;
- whether a new board still carries a `verifyBuild` record; the price of the Scope Gate and of a build;
- which checks a description-only, tests-only and solution-only edit stale, and whether `rewardHacking`
  follows `test.patch`, `solution.patch` or both;
- the price of a Trial QA re-check, and whether a failed Trial QA or a passed one locks the version;
- the sequence lengths of the post-relaunch Orion (section 12, point 5);
- whether the stock CLI learns the new flow (v0.1.0 still names Auto Review and Nova/Nova presets; its
  `checks run --check=<key>`, `runs run --solver/--evaluator/--count` and every `view` still work).

## 14. The calls behind it

Queries (free): `problems.getWithLatestVersion`, `runDynamicChecks.getDynamicChecks`,
`runDynamicChecks.getCheckOrder`, `submissionReadiness.getSubmissionReadiness`, `scopeGate.getScopeGate`,
`dockerImage.getImageStatus`, `runAgentRuns.getAgentRuns`, `runAgentRuns.getAgentRunCriteria`,
`fpReview.getFpCheckForVersion`, `reEvalRuns.getReEvalOffer`, `questConfig.getConfig`,
`contributorTokens.getBalance`, `contributorTokens.getTierConfig`.
Spending calls: `contributorTokens.runAllChecksWithToken` (prechecks), `scopeGate.triggerScopeGate`,
`dockerImage.buildVersionImage`, `runDynamicChecks.triggerDynamicCheck`, `runAgentRuns.triggerRuns`,
`reEvalRuns.triggerReEvalRuns`, `fpReview.requestFpCheck` (Trial QA), `problems.submitDraft`.

## 15. What the platform shows about the agents behind the codenames

[live] A run record names the harness: `taskAgentType` is `claude_code` for Vega, `codex_cli` for
Orion, and for Nova `gemini_cli` in the quest's price list and `antigravity` on this account's Nova
runs of late October. Contributor queries and trajectory artifacts still mask the model and effort,
but the current mapping supplied on 26 Nov 2026 is Orion = Astra 6.2/high and Vega = Opus 5.5/xhigh.
Treat it as dated configuration; if the live pools reset, they win. The trajectory artifact
(`runs artifact <ID> <run> --key trajectory`, format ATIF-v1.6) has the identity masked as
`"agent": {"name": "<harness>", "version": "<version>", "model_name": "<model>"}`. What a
trajectory does show: the vendor's usage fields (Nova: `model_pool: "vertex"`, `thoughts_tokens`,
`reasoning_effort: "high"` on every step; Orion: `reasoning_output_tokens`, `per_request_usage` with a
`window` index per compaction window; Vega: cache-creation and cache-read token counts), and for Vega
`final_metrics.extra.sequence_length` with `sequence_largest` and `sequence_removed` - the largest request
plus what the harness trimmed, the definition of section 5. A remap shows as older runs dropping out
of the pools. Local probe defaults mirror the dated mapping; they do not prove the platform identity.
