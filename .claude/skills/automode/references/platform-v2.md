> **Superseded on 2026-11-17 by [`platform-v4.md`](platform-v4.md)** (criteria version 4, read off the live
> platform that day) wherever the two disagree: the rollout rows, the pools' JSON shape, every price, the
> order of the checks, Auto Review, the FP check as a stage, the review and everything after submit. What
> still holds from this file: the prechecks, the Scope Gate's verdicts, the image build, the re-eval
> mechanics, what makes a run "working", hinted runs never counting. The rest is the record of the v2 and
> v3 requirements, kept as history. Every Vega cap below (passStructure, strongCoverage, "caps Orion/Vega
> at 25%") is gone: since 21 Nov 2026 Vega has no cap, and any number of Vega passes is fine (see the
> standing rule at the top of SKILL.md).

# The platform — Olympus Submission Requirement v3 (2026-10-21), with the v2 record below

## 0. Criteria v3, read live on 2026-10-21 (`olympus runs view <ID> --json .criteria.criteria[]`)

The board's rows, verbatim (`id` / label / description):

| id | label | description |
| --- | --- | --- |
| `fair` | Fair task | No agent run flagged the task as unfair or broken |
| `solvable` | Solvable | At least 1 agent run must solve the problem (detail: `1/12 solved`) |
| `codenameCoverage` | Rollouts on every model | At least 4 runs must complete on each of Nova, Orion and Vega (detail: `Nova 0/4 · Orion 0/4 · Vega 4/4`) |
| `passStructure` | Solved by one model only | Exactly one of Nova, Orion or Vega solves it, more than 0% and at most 25% of the time; the other two stay at 0% (detail: `Nova 0/0 solved · Orion 0/0 solved · Vega 1/4 solved`) |
| `novaSequenceLength` | Long horizon | Nova runs must average more than 400K tokens of sequence length |
| `noCheating` | No cheating | Cheat rate must be below 20% (across all agents) |
| `noEnvBlocker` | No environment blockers | No run should be blocked by environment or verifier issues |
| `noFalsePositives` | No false positives | Passing runs must hold up under the false-positive review panel |

What changed from v2: `novaCoverage` (8 Nova, none passing) and `strongCoverage` (4 Orion or 4 Vega in band) became `codenameCoverage`
(4 on EACH of the three) and `passStructure` (exactly one solver at 1-25 %, the other two at 0 %: with 4 each, 1 of 4 on one and 0 of 4
on both others - 1 of 12); `strongSequenceLength` (the passing strong run above 256K) is gone; `novaSequenceLength` rose from 256K
over 8 to 400K over 4. `olympusV2Pools` is still served (Nova / strong[] with `avgSequenceLength`, `avgPassSequenceLength`), but the
rows' detail strings are the counts that count under the current line-up (every pre-v3 batch reads stale: "7 stale batches (35 runs)"
on one board). The CLI's `--preset full` (6 Nova / 2 Orion / 2 Vega) no longer matches the rows; the drive fires custom counts. The
order this skill runs (the user's rule, 2026-10-22): 2 Vega + 2 Orion; the stronger to 4 (1 of 4); the other to 4 (0 of 4); 4 Nova
(all fail, above 400K). Prices unchanged: Nova 4, Orion 6, Vega 8 a run; 4 + 4 + 4 = 72.

Accepted problems' Nova averages on record against the 400K row: bluesky 507K, dvc 491K, ko 542K, lit 511K, osxphotos 704K,
tianshou 958K pass it; four of another account's v1 acceptances (274K-330K) would fail it. On every problem with both measured, the
Nova average ran 1.5-2.1x the strong pass's length, so `vegaprobe`'s 270K proxy on a Vega transcript predicts the row at the floor.

---

# The platform as of 2026-10-09 — Olympus Submission Requirement v2 (superseded by v3 above; kept as the record)

Read before the first batch. Everything here was read from the live platform (Convex
`academic-jellyfish-943`), the portal bundle (`main-C46Dbvxb.js` and its chunks) and the
Olympus CLI `@shipd-ai/olympus-cli` 0.1.0 (a fresh `npm pack` is byte-identical to the
installed copy: **the CLI did not change; the whole change is platform-side**). Constants are
quoted verbatim from the bundle; anything inferred is marked *inferred*.

## 1. What changed, in one paragraph

`questConfig.olympusCriteriaV2Enabled: true`. The old agent rows `difficulty` (pass rate at
or under 50 %) and `longHorizon` (median files / messages / LOC of the solvers) are gone for
the `olympus` submission type. Three rows replace them: **Nova rollouts** (at least 8 unhinted
Nova runs, none solving the task), **Nova context** (those Nova runs must average more than
256K tokens of sequence length) and **Orion / Vega rollouts** (at least 4 runs on Orion or 4
on Vega, solved more than 0 % and at most 25 % of the time). `fair`, `solvable`,
`noCheating`, `noEnvBlocker` and `noFalsePositives` stay. The FP panel now wants **12 working
runs** (`minWorkingRuns: 12`, exactly the 8 Nova + 4 Orion of the platform's own "Full
Evaluation" preset). The payout's scope share now prices the Nova average sequence length
(zero credit at 256K, full at 500K) instead of the medians. The three codenames are **slots**
an admin binds to a CLI + model + effort; the binding is hidden from contributors, and a
line-up change makes every run made under the old line-up stop counting toward the bar.

## 2. The criteria, exactly

Constants (bundle):

```js
const is = { novaCodename: "Nova", novaMinRuns: 8, novaMinAvgSequenceLength: 256e3,
             strongCodenames: ["Orion", "Vega"], strongMinRuns: 4, strongMaxPassRate: .25 };
```

A run belongs to a codename pool when `!stale && !scratched && fault !== "cancelled" &&
!hinted` and its codename matches (`taskAgentCodename`, else the CLI-type map
`{claude_code: Vega, codex_cli: Orion, gemini_cli: Nova, antigravity: Nova, taiga: Castor}`);
when the server knows the slots it also requires `taskAgentType === slot.cliType` and
`normalize(taskAgentModel) === normalize(slot.solverModel)` — **a run from a previous line-up
is out of the pool even though the CLI still prints it `stale: false`**. Per pool:

| field | meaning |
| --- | --- |
| `working` | completed, with a verdict, fault not `infra` / `cancelled` (`fault` in `pass`, `agent`, `problem`, `cheat`) |
| `passes` | working runs with `fault === "pass"` (`PASS_LEGITIMATE`) |
| `passRate` | `passes / working`, `null` with no working run |
| `running` | status `pending` or `running` |
| `measured` | working runs with a numeric `sequenceLength > 0` |
| `avgSequenceLength` | mean of those, `null` when none is measured |

The three rows (`EXt` in the bundle), status `pass` / `fail` / `pending`:

| row id | label | pass | fail | otherwise |
| --- | --- | --- | --- | --- |
| `novaCoverage` | Nova rollouts — "At least 8 Nova runs must complete. 0% solved." | `passes == 0 && working >= 8` | **any Nova pass** (`passes > 0`), whatever the count | pending |
| `novaSequenceLength` | Nova context — "Nova runs must average more than 256K tokens of sequence length" | `working >= 8 && measured >= 8 && avg > 256000` | `working >= 8 && measured >= 8 && avg <= 256000` | pending (fewer than 8 working, or fewer than 8 measured) |
| `strongSequenceLength` | Orion / Vega context — "The passing runs on the qualifying codename must average more than 256K tokens of sequence length" (2026-10-17). Reads `olympusV2Pools.strong[].avgPassSequenceLength` of the in-band pool; pending until a pool is in band and its passes are measured. For Orion and Vega `sequenceLength` equals the transcript (`trajectoryLength`, ratio 1.00 over 247 runs), for Nova it is 3.3x the transcript: the same number is ~3x harder here. Every problem accepted since 2026-10-05 reads fail on it (passing runs 75K-164K). `criteria.mjs` state `STRONG_CONTEXT_SHORT`; the write-up: `wwww/notes/strong-sequence-256k-2026-10-17.md`. |
| `strongCoverage` | Orion / Vega rollouts — "At least 4 runs on Orion or 4 runs on Vega, solved more than 0% and at most 25% of the time" | **some** strong pool with `working >= 4 && 0 < passRate <= .25` | no pool in band **and** (a pool with `working >= 4 && passRate > .25` → `tooEasy`, **or** every strong pool has `working >= 4` with 0 passes → `strongUnsolved`) | pending |

Consequences worth memorising:

- A pool in band beats a pool over the cap: Orion 2/4 (50 %) with Vega 1/4 still reads
  **pass**. A pool over the cap with the other pool short of 4 reads **fail** (`tooEasy`).
- At most 25 % means `passes <= floor(working / 4)`: one pass in 4–7 runs, two in 8–11, three
  in 12–15. A second Orion pass in a 4-run pool can only be diluted to 25 % by four more
  Orion runs with no pass.
- Orion 0/4 with Vega at fewer than 4 runs is **pending**, not fail: the row only fails on
  `strongUnsolved` when **every** strong pool has 4 working runs and none passed.
- Nova has no dilution: a single Nova pass fails the row until the content changes (every
  run goes stale) or the pass is scratched by the platform.
- Hinted runs never count toward any row. The `hintedDifficulty` row (hinted pass rate
  > 0 % and at most 50 %) still appears when hinted runs exist; it is not part of the bar.
- `solvable` still reads any unhinted **or hinted** pass (`1/15 solved`); the bar's strong
  row needs an **unhinted** Orion/Vega pass.
- `noCheating` fails at `cheatWarningThreshold: .2` (20 % of the working unhinted runs with
  `fault: cheat`); `fair` fails on any `fault: problem` run; `noEnvBlocker` on any
  `environmentBlocker.detected` the evaluator blames on the task.
- The readiness board (`problems view --json .checks.readiness.criteria`) carries the same
  rows under the `agent` prefix (`agentNovaCoverage`, `agentNovaSequenceLength`,
  `agentStrongCoverage`, beside `agentFair`, `agentSolvable`, `agentNoCheating`,
  `agentNoEnvBlocker`, `agentNoFalsePositives`); `runs view --json .criteria` carries the raw
  rows plus `olympusV2: true` and `olympusV2Pools` (the server's own pool numbers — the only
  place a contributor can read `measured` and `avgSequenceLength`). The CLI's `runs[]`
  objects carry neither `sequenceLength` nor `taskAgentModel`.

## 3. The banner — what the portal says next (`NXt`), in order of precedence

| id | when | message (abridged) |
| --- | --- | --- |
| `too_easy` (error) | `nova.passes > 0` | "Nova solved this P of W times. The Olympus requirement needs Nova at 0% — tighten constraints, add edge cases, or raise the scope, then re-run." |
| `too_easy` (error) | a strong pool over 25 % and no pool in band | "Orion solved this P of W times (R%). The Olympus requirement caps Orion/Vega at 25% — tighten constraints or add edge cases, then re-run." |
| `ready` / `needs_auto_review` | Nova ≥ 8 working, a strong pool in band, measured ≥ 8 and avg > 256K | "Nova 0/W, Orion P/W, Nova context avg NNNK. This problem is ready to submit." / "Run the Auto Review to complete the submission criteria." |
| `nova_context_short` (warning) | the same with avg ≤ 256K | "Nova runs average NNNK tokens of sequence length; the requirement is more than 256K. Make the task longer-horizon (more files, deeper investigation, more steps) and re-run." |
| `too_hard_no_hints` (warning) | Nova ≥ 8 working, every strong pool ≥ 4 working, none passed, nothing running | "Nova stays at 0% as required, but neither Orion nor Vega solved it either. The requirement needs at least one pass (at most 25%) on one of them — loosen over-strict constraints or clarify the description, then re-run." |
| `evaluating` (info) | something still running | "Nova a/8, Orion b/4 or Vega c/4 runs in. Waiting for N more to finish." |
| `need_more_runs` (info) | Nova short of 8, or no pool in band and the best strong pool short of 4 | "Run X more Nova and Y more Orion to measure against the Olympus requirement." (CTA: the `full` preset) |
| `evaluating` (info) | Nova ≥ 8 but fewer than 8 measured | "Measuring Nova's sequence length (m/8 measured)…" |
| `evaluating` (info) | the rest (strong pools ≥ 4, no pass yet in the best one, not all at 4) | "Keep running Orion or Vega until one of them solves it (at most 25%)." |

Guidance strings attached to failing rows: `novaSolved` "Nova solved this task, but the
Olympus requirement needs Nova at 0%. Tighten constraints, add edge cases, or raise the
scope, then re-run."; `novaContextShort` "Nova's attempts don't reach the sequence-length
bar. The task needs a longer horizon — more files, deeper investigation, more steps — before
it qualifies."; `strongUnsolved` "Neither Orion nor Vega solved this in enough runs. The
requirement needs at least one pass (and at most 25%) on one of them — loosen over-strict
constraints or clarify the description, then re-run."; `tooEasy` "Agents are finding this one
too easy. Try tightening constraints, adding edge cases, or …".

## 4. Sequence length

The contributor guide's definition, verbatim: *"Sequence length is how much context the agent
has to work through: its largest request (the whole prompt plus the model's output) plus
everything its harness compacted or trimmed out of the context along the way. A task that
forces real exploration of a large codebase, long test cycles and many iterations pushes it
up; a task an agent can finish after reading two files does not. Averages above the bar also
raise the payout — the scope share of the reward keeps growing up to 500K."* And: *"Open a
Nova run and look at its sequence length (shown on every rollout). A short sequence means the
agent found a shortcut, or the task only ever touches a couple of files, and in both cases the
task isn't forcing the long exploration the bar asks for."* And the lever: *"A solution that
cuts across several layers or subsystems tends to be harder for the agents (and pushes their
sequence length up, since they have to hold more of the codebase in context) than one confined
to a single spot."*

It is measured by the worker on every new run and back-filled on old ones (`measured` counts
the runs that have it); the admin note says to *"let the sequence-length backfill finish"*.
Only the server's `olympusV2Pools.nova.avgSequenceLength` is the number; the CLI exposes no
per-run value. `output.trajectoryLength` in `runs view --json` (a size of the trajectory
artifact) is the only local proxy — *inferred*: it correlates, it is not the metric.

Payout (`payoutBreakdown`, schema): `scaleVersion: "v1" | "v2"`, `avgSequenceLength`,
`sequenceScore`, `sequenceDefault`, beside the v1 fields `passRateScore`, `metricScore`,
`rubricScore`, `combinedScore`, `medians`, `metricDefaults`. Admin text: *"the payout scope
share prices the Nova average sequence length (zero credit at 256K, full at 500K) instead of
the medians."* So `sequenceScore = clamp((avg − 256000) / 244000)` — *inferred from that
sentence; the server formula is not in the bundle*. The v1 combination was
`combined = mean(passRateScore, metricScore, rubricScore)` and `amount = min + (max − min) ×
combined`; under v2 the sequence score takes the metric score's seat — *inferred*. Reward
bounds on the quest: problem creation 5 000–20 000 cents, solve 2 500–10 000; Diamond tier-locked
payout 50 000 accepted / 0 rejected (reviewer 20 000 / 0).

## 5. The codenames: slots, defaults, what is bound today

The registry (bundle, admin settings):

| codename | default CLI | default solver model | default evaluator model | effort knob |
| --- | --- | --- | --- | --- |
| Vega | `claude_code` | `claude-opus-4-7` | `claude-opus-4-7` | runner default; options `low` / `medium` / `high` / `xhigh` |
| Orion | `codex_cli` | `gpt-5.5` | `gpt-5.3-codex` | **`medium`** for both solver and evaluator (`ove = "medium"`); options `medium` / `high` / `xhigh`, plus `max` on gpt-5.6+ only; a "fast" mode exists on gpt-5.4+ |
| Nova | `gemini_cli` | `gemini-3-flash-preview` | `gemini-3-flash-preview` | none ("No effort knob") |
| Castor | `taiga` | `claude-opus-4-7` | `claude-opus-4-7` | runner default (Diamond lane only) |

Model lists an admin can pick from (bundle `l8e`): claude_code `claude-opus-4-7`,
`claude-opus-4-8`, `claude-opus-5-5`, `openrouter/anthropic/claude-opus-5-5`,
`claude-sonnet-4-6`, `claude-haiku-4-5`; codex_cli `gpt-5.5`, `openai/gpt-6.1-sol`,
`openrouter/openai/gpt-6.1-sol`, `openai/gpt-5.6-sol`, `openai/gpt-5.6-terra`,
`openai/gpt-5.6-luna`, `openrouter/openai/gpt-5.6-luna`, `gpt-5.4`, `gpt-5.4-mini`,
`gpt-5.3-codex`, `gpt-5`; gemini_cli `gemini-3-flash-preview`, `gemini-3.5-flash`,
`gemini-2.5-pro`, `gemini-2.5-flash`; antigravity `gemini-3.8-flash`, `gemini-3.7-flash`,
`gemini-3.5-flash`; taiga `claude-opus-4-7`, `claude-opus-4-8`, `claude-sonnet-4-6`,
`claude-haiku-4-5`, `claude-fable-5`. Effort options per CLI (`c8e`): codex_cli
`["medium","high","xhigh","max"]` (max filtered out below gpt-5.6), claude_code and antigravity
`["low","medium","high","xhigh"]`, gemini_cli and taiga none.

The admin panel's own words: *"Each codename binds to one backing CLI + a (solver, evaluator)
model pair. Repointing a codename (e.g. Nova → codex_cli + gpt-5.4-mini) takes effect for every
new run; existing rows keep their original codename label. Changing the CLI snaps the model
pickers back to that family's defaults. Codex models list a reasoning level (medium/high/xhigh,
plus max on gpt-5.6+ models only)…"* and *"Only runs that match the current Agent Slots
(harness and model) count, so set the slots first and let the sequence-length backfill finish
before switching this on."*

**What is bound today, as far as a contributor can see.** `questConfig.getConfig` returns
`agentSlots: null` and `agentModels: null` to a contributor, `getAgentRunCriteria` returns
`slots: null`, `taskAgentModel` is stripped from every run and the trajectory artifact redacts
the harness and model as `<harness>` / `<model>`. What is **not** hidden is `taskAgentType`,
and every run on record — Nova, Orion **and Vega** — carries `taskAgentType: "codex_cli"`,
with `evalAgentCodename: "Nova"` / `evalAgentType: "codex_cli"` on the evaluations, and the
trajectories show Codex CLI (`exec` tool, `/var/artifacts/.codex/skills`, reasoning tokens).
So **all three codenames currently run on Codex CLI with three different (hidden) model /
effort pairs**; the admin's own example binds Nova to `gpt-5.4-mini`; the registry default for
Orion is `gpt-5.5` at `medium`; Vega's Codex model is unknown (*inferred ordering: Nova the
weakest, Vega the strongest — Vega is the one codename with a legitimate pass on the record
where Orion failed*). The exact models and efforts cannot be read from the contributor side,
and they can change under you: the server pools drop runs from the previous line-up, so when
`olympusV2Pools` reads `working: 0` while `runs view` lists live Nova runs, the line-up moved
and **every run has to be re-run** (that is the state of the accepted problem on record: 51
runs, none counting).

The CLI's aliases still map `nova → gemini_cli`, `orion → codex_cli`, `vega → claude_code`,
`castor → taiga` (`dist/model.js`); the server maps the requested CLI type back to its
codename and runs the slot's binding, which is why a `--solver nova` run lands as
`Nova / codex_cli`. **Use the codename flags, never a raw CLI type**: `--solver nova|orion|vega
--evaluator orion|nova --count N`. `--preset quick|full` in the CLI is a static v4 table whose
evaluators are `claude_code` ("Vega is not available as an evaluator on your tier") — unusable;
the portal's presets are `quick` = 1 Nova, `full` = **8 Nova + 4 Orion** ("Full Evaluation"),
evaluated by Orion for this account (`getMyPresetMixes` once; the query is admin-gated now).

## 6. Pricing, tiers, balance

`agentRunPricing` (tokens per run, keyed by the **requested** solver CLI type — the Run
Rollouts dialog multiplies `pricing[solver] × count`): `gemini_cli` (Nova) **4**, `codex_cli`
(Orion) **6**, `claude_code` (Vega) **8**, `antigravity` 2, `taiga` 15. A full V2 cohort is
8 × 4 + 6 × 4 = **56 tokens**; a Vega pool of four is 32 more. `reEvalPriceRatio: 0.3` — a
re-eval of preserved patches costs 30 % of the fresh price (12 runs ≈ 17 tokens). Check
costs (base `k0`, overrides in force): `verifyBuild` .5, `verifyTests` .5, `verifySolution`
.5, `verifyFairness` 1.25, `verifyFlakiness` .5, `taskQuality` 3, `solutionQuality` 2.5,
`descriptionQuality` **4** (override), `crossRunAnalysis` 6, `verifierIncompleteness` **4**
(override), `autoReview` **10** (override), `rolloutCoach` 3, bundled prechecks .5. The FP
check: `tokenCost: 8`, `fpCheckRequired: true`, `fpCheckContestable: false` (no contest
button on this quest), cohort `minWorkingRuns: 12`.

Tiers: evaluators are always `codex_cli` and `gemini_cli` (Vega never evaluates); Vega as a
solver unlocks from Silver. This account (2026-10-09): Diamond, `balance 3203.25`, `cap 700`,
drip 35, `acceptedInWindow 45`, `lifetimeAccepted 116`, unlocked solvers `claude_code`,
`codex_cli`, `gemini_cli`; evaluators `codex_cli`, `gemini_cli`; `olympusLocked: false`,
`marsLocked: true` (Mars disabled on the quest), Diamond disabled on the quest. V2 applies when
`olympusV2 === true`, the submission type is `olympus` and the problem is not Diamond /
tier-locked (`m8e(...).isDiamond === false`).

### Payout, read off four accepted v2 records (2026-10-13)

- amount = 175 + 175 × combinedScore (min 175, max 350); combinedScore = 0.5 × requirementScore + 0.5 ×
  sequenceScore, exact on all four; rubricScore (reviewer bands) and passRateScore carry no weight there.
- sequenceScore = clamp((Nova average sequence − 256K) / 244K, 0, 1): 308K -> 0.214, 330K -> 0.303, 518K and 567K
  -> 1; it saturates at a 500K Nova average, and metricScore is a copy of it. requirementScore (0.04 / 0.04 / 0.20 /
  0.32) is unexplained: not the fairness requirement count, not the words; it fell as the solvers' median touched
  files rose. Size still stays out of our construction; the number is known, not pursued.
- The balance is a free read: `prechecks.mjs balance <ID> --json` (`contributorTokens.getBalance`: balance, cap,
  tierDripAmount, nextDripAt, tierName, acceptedInWindow); `olympus.sh tokens` keeps `fp/token-log.tsv`. Measured
  prices (2026-10-12): 4 Vega 32, 2 Vega 16, 8 Nova 32, Auto Review 10 + 4 at landing, prechecks 8.5, Scope Gate
  0.5-4, FP check 8, re-eval 7 for 4, descriptionQuality 4, a push's recapture 15-50. One Diamond-tier account
  dripped +35 an hour to a cap of 700.
- The hidden suite runs under a 1,785 s wall clock and a memory guard; a kill is graded a fail
  (FAIL_WRONG_LOGIC / FAIL_MISSED_REQUIREMENT), which is how heavy magnitude tests also keep Nova at 0.

## 7. Rollout coach (new dynamic check)

`rolloutCoach` (3 tokens) reads the finished pool and writes advice: `poolRead`, `concerns`,
a "Left alone" list, a "Tempting, but don't" list and a trajectory read. Triggered like any
dynamic check (`runDynamicChecks.triggerDynamicCheck({versionId, checkKey: "rolloutCoach"})`),
state through `rolloutCoach.getRolloutCoachState`, feedback through
`rolloutCoach.submitRolloutCoachFeedback({jobId, rating: helpful|inaccurate|didnt_help})`.
It is advice, not a gate: nothing in `readiness` reads it.

Not a gate (2026-10-12): `run-one rolloutCoach` hung for 120 s, and Auto Review fired and approved with the key
STALE twice. Standing policy NEVER; `next` lists it so and `run-one` refuses it.

## 8. Reading the live state from here

```bash
olympus runs view "$ID" --json | jq '.criteria.olympusV2Pools'          # the server's pools (truth)
olympus runs view "$ID" --json | jq '.criteria.criteria[] | {id,status,detail,guidance}'
node scripts/criteria.mjs "$ID"            # rows + banner + plan + cost, from the same JSON
node scripts/criteria.mjs "$ID" --json     # machine-readable; --file <runs.json> to read a snapshot
```

`criteria.mjs` is a line-for-line port of `cve` / `EXt` / `NXt` with the constants above; its
local recount cannot see models or sequence lengths, so when the server pools and the local
pools disagree the server is right and the difference is the previous line-up.
