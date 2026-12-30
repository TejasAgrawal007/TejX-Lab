# Olympus CLI — complete reference

> **RETIRED on 2026-11-21.** The `olympus` CLI this file documents (`@shipd-ai/olympus-cli`) is gone from
> npm and its tokens are refused. The platform's CLI is `shipd` (`@shipd-ai/cli`): `references/shipd-cli.md`
> is its record and the map from each old command to the new one. This file stays as history: the JSON
> shapes it describes are still what `olympus.sh`'s board readers parse (`scripts/shipd-cli.mjs` converts).

> **Since 17 Nov 2026 (criteria v4).** `platform-v4.md` is the current record; where this file disagrees,
> that one wins. What changed for the commands:
>
> - **Triggers no longer go through the stock CLI.** Its `checks run` and `runs run` gate client-side, in at
>   least one build, on Auto Review and `taskQuality`, which no longer exist. The scripts call the platform
>   directly: `prechecks.mjs check-run <ID> <key>` (`runDynamicChecks.triggerDynamicCheck`) and
>   `prechecks.mjs runs-run <ID> --solver nova|orion|vega --evaluator orion --count N [--batch-name NAME]`
>   (`runAgentRuns.triggerRuns`). `olympus.sh run-one` and `rollouts-run` use them. Reads stay on the CLI
>   (`checks view`, `runs view`, `problems view`, all `--json`), and so do `problems edit`, `download`,
>   `version create` and `submit`.
> - **New reads:** `prechecks.mjs checkorder <ID>` (`runDynamicChecks.getCheckOrder`: the step locks) and
>   `prechecks.mjs config` (`questConfig.getConfig`: the live prices).
> - **Trial QA** is the old FP check's endpoint (`fpReview.getFpCheckForVersion`, `fpReview.requestFpCheck`):
>   `olympus.sh trialqa | trialqa-run | trialqa-wait | trialqa-gate | trialqa-verdict` (the `fp*` names are
>   aliases). The contest is gone.
> - **The pools** are `criteria.olympusV2Pools = { nova, orion, vega }` (before: `{ nova, strong: [...] }`).
> - **Prices:** a run costs Nova 8, Orion 16, Vega 20 (10 until 8 Dec 2026); a re-eval 30 % of that; Solution Quality 12, Test
>   Quality (`verifyFairness`) 12, Reward Hacking 2, Task Prompt Quality (`descriptionQuality`) 4, the three
>   verifiers 0.5 each; Trial QA 30 + 5 a run beyond twelve.
> - **Gone:** `autoReview`, `taskQuality`, `environmentQuality`, `autoreview-wait`, `fp-contest`, bands, the
>   review states. `OLYMPUS_READONLY=1` refuses every spending command (a dry session).

Everything the automode loop needs. Do not run `--help` to rediscover this; it is all here.

## Contents

- [Locating and invoking the binary](#locating-and-invoking-the-binary)
- [Command tree](#command-tree)
- [auth](#auth)
- [problems](#problems)
- [checks](#checks)
- [runs](#runs)
- [Check keys](#check-keys)
- [Precheck stages and their sub-checks](#precheck-stages-and-their-sub-checks)
- [Enum values for metadata fields](#enum-values-for-metadata-fields)
- [Reading CLI errors](#reading-cli-errors)
- [Reading `--json` payloads](#reading---json-payloads)
- [Known CLI limitations](#known-cli-limitations)

---

## Locating and invoking the binary

The package is `@shipd-ai/olympus-cli`, bin name `olympus`. It is frequently installed but **not on
`PATH`**. Resolve it once at the start of a session and reuse the resolved path:

```bash
command -v olympus \
  || ls ~/node_modules/.bin/olympus \
  || ls /usr/local/lib/node_modules/@shipd-ai/olympus-cli/dist/index.js
```

`~/node_modules/.bin/olympus` is the usual location. If nothing resolves, ask the user rather than
installing — a second copy can authenticate against a different account.

Credentials live at `~/.shipd/olympus/credentials.json`. Confirm with `olympus auth status` before
anything else; every other command fails opaquely when the session has expired.

Environment overrides, rarely needed: `OLYMPUS_URL` (default `https://shipd.ai/quests/olympus`),
`OLYMPUS_CONVEX_URL`.

## Command tree

```
olympus auth      login | logout | status
olympus problems  create | mine | queue | view | download | edit | version (create|list) | submit | lock | dump
olympus checks    view | run | run-all | wait | artifact | run-prechecks
olympus runs      view | show | presets | run | run-all | wait | artifact
olympus update
olympus view <id>                     # alias for `problems view <id>`
```

All read commands accept `--json`. Always prefer `--json` in automode — the human-readable output
truncates messages to 70–90 characters and silently drops the finding detail you need.

---

## auth

| Command | Purpose |
| --- | --- |
| `olympus auth status` | Show current auth state. Run this first. |
| `olympus auth login` | Browser sign-in flow. Needs a human. |
| `olympus auth logout` | Clear stored credentials. |

## problems

### `olympus problems view <id> [--json]`

The main read entrypoint. Returns the problem record, `latestVersion` (with `description`,
`testPatch`, `solutionPatch`, `dockerfile`, `githubRepoUrl`, `githubCommitHash`, `githubIssueUrl`,
`language`, `category`, `difficulty`, `estimatedLOC`, `testOutputMode`, `isLocked`, `version`),
readiness, prechecks, quality checks, rollouts, and review history.

Use it to verify a push: hash `latestVersion.testPatch` / `.solutionPatch` / `.dockerfile` /
`.description` and compare against the local files.

### `olympus problems download <id> [--out DIR] [--force] [--json]`

Writes the live version into `./olympus-<id>-v<version>/` (or `--out`):
`task.md`, `Dockerfile`, `test.patch`, `solution.patch`, `hint.md`, `solution-approach.md`,
`metadata.json`, `Makefile`.

Note the platform's file is **`task.md`**, which corresponds to the local `deliverables/Description.md`.

The generated `Makefile` targets: `clone`, `checkout`, `apply-test-patch`, `apply-solution-patch`,
`build-image` (builds `--platform linux/amd64` from the checked-out repo context).

Best use in automode: download into a throwaway directory to hash-verify a push, then delete it.
Use `--force` when reusing the directory.

### `olympus problems edit <id> [flags]` — the write path

| Flag | Reads from |
| --- | --- |
| `--title=<string>` | literal |
| `--description=<string>` | **literal text only — see the trap below** |
| `--description-file=<path>` | file, or `-` for stdin |
| `--test-patch=<path>` | file, or `-` |
| `--solution-patch=<path>` | file, or `-` |
| `--dockerfile=<path>` | file, or `-` |
| `--solution-approach-file=<path>` | file, or `-` |
| `--hint-file=<path>` | file, or `-` — **refused on this submission type** (`Hints are not enabled for this submission type`); hints go into the description and count against its word cap |
| `--repo=<url>` | literal |
| `--commit=<sha>` | literal |
| `--language=<slug>` | literal |
| `--category=<slug>` | literal |
| `--difficulty=<slug>` | literal |
| `--github-issue-url=<url>` | literal |
| `--json` | output result as JSON |

**The `--description` / `--description-file` trap.** `--description` takes literal text. Passing a
path to it **succeeds, exits 0, prints nothing unusual, and uploads the path string as the
description**:

```bash
olympus problems edit "$ID" --description deliverables/Description.md   # WRONG — uploads 27 chars
olympus problems edit "$ID" --description-file deliverables/Description.md   # right
```

The downstream signature looks nothing like an upload error. One run got `verifyFairness` **FAIL with
48/48 tests ruled unfair** — sample reason *"no repo documentation or code defines `&&` expression
semantics"* — because the panel had no description to trace anything to. Two check cycles were spent
on it, the second a blind re-run. **If every test is ruled unfair, suspect the upload before the
tests.** Read back after any description push:

```bash
olympus problems view "$ID" --json | jq -r '.latestVersion.description | length'
# under ~200 chars after a description push means you uploaded a path, not a file
```

**Paths must be absolute, or `cd` in the same invocation.** The Bash tool resets cwd between calls, so
a relative path resolves against the wrong directory:

```
Error: ENOENT: no such file or directory, open 'deliverables/test.patch'
    at readFileArg (.../dist/commands/problems.js:109:12)
```

**`edit` is not idempotent-safe under a transient failure.** One run saw `problems edit` print a
Convex stack trace while the remote hashes silently stayed at their previous values. The round-trip
hash check is the only thing that catches this — never trust the success message.

**A locked version cannot be edited, and the error does not say so.** Once a challenge goes
`accepted` + `isLocked: true`, every `edit` returns a bare `Server Error` with no mention of locking.
Check before you start writing a fix you cannot push:

```bash
olympus problems view "$ID" --json | jq '{status, v:.latestVersion.version, locked:.latestVersion.isLocked}'
```

`problems version create` is the way forward (`scripts/olympus.sh newversion <ID> --force` wraps it and
prints the old -> new pair); it is consequential on an accepted challenge — ask the user first. It is
also the mandated answer to an FP FALSE_POSITIVE (Phase 5).

All flags combine in one call. Pushing every changed deliverable in a single `edit` is both faster
and less likely to leave the draft in a half-updated state:

```bash
olympus problems edit "$ID" \
  --description-file deliverables/Description.md \
  --test-patch      deliverables/test.patch \
  --solution-patch  deliverables/solution.patch \
  --dockerfile      deliverables/Dockerfile
```

The file-reading flags are why the CLI beats the portal's CodeMirror editors: no manual transfer,
so no silent truncation or transcription corruption on multi-kilobyte patches.

### Other `problems` subcommands

| Command | Purpose |
| --- | --- |
| `olympus problems create [--title --description --repo --commit --language --category --difficulty --estimated-loc] [--json]` | New draft. Enum values must be **lowercase slugs**. |
| `olympus problems mine [--status S] [--limit N] [--json]` | Your challenges. Useful for resolving a half-remembered ID. |
| `olympus problems queue [--limit N] [--json]` | Challenges available for review. |
| `olympus problems version list <id> [--json]` | All versions. |
| `olympus problems version create <id> [--json]` | New version from the latest. |
| `olympus problems submit <id> [--json]` | Submit for review. Terminal action — never call without explicit user instruction. |
| `olympus problems lock <id> [--json]` | Lock the latest version. Also terminal — never call unprompted. |
| `olympus problems dump [--status S] [--out FILE] [--stdout]` | Bulk JSON export. |

## checks

### `olympus checks view <id> [--json]`

The single most important command in automode. `--json` returns:

```
{
  "prechecks":     [ { stageId, stageName, status, checks: [ {key, name, status, message} ] } ],
  "dynamicChecks": { "<checkKey>": { status, stale, jobId, output: {...}, error } },
  "readiness":     { criteria: [ {label, status, detail, stale} ], bypassNote },
  "version":       <n>
}
```

`dynamicChecks.<key>.output` is where the real findings live — verdicts, per-test fairness rulings,
coverage suggestions, per-criterion scores. The non-JSON view shows only a truncated one-liner.

Keys starting with `_` are metadata, not checks (e.g. `_descriptionQualityContested`).

### `olympus checks run-all <id> [--use-general-tokens] [--json]`

Triggers **only these six**:

```
verifyBuild  verifyTests  verifySolution  taskQuality  solutionQuality  descriptionQuality
```

**`verifyFairness`, `verifyFlakiness` and `environmentQuality` are NOT in the run-all set.** They
must be triggered individually with `checks run`. Forgetting this is the most common way to spend a
round staring at a stale fairness verdict.

**Prefer individual `checks run` calls over `run-all` entirely.** `run-all` covers only six checks,
ignores the probe rule (it re-fires DONE rows), and spends tokens on every one of them. Trigger keys
individually, one per call. `solutionQuality` runs independently of `verifySolution` now: fire it
after every `solution.patch` push, never while the solution is unchanged.

`--use-general-tokens` charges general tokens instead of revision tokens.

### `olympus checks run <id> --check=<key> [--json]`

Triggers one check by key. Works for any key the server accepts, including keys absent from the
CLI's own curated list.

**Exactly one key per call.** Repeated `--check` flags are **not** additive — only the last is
honoured, silently. This is why every trigger form in this skill is a shell loop of single-key calls;
condensing the loop costs a round to a stale verdict.

### `olympus checks wait <id> [--interval SECONDS] [--timeout MINUTES] [--json]`

Polls until no check is `pending`/`running`. Defaults: interval 10s, timeout 30 min. Exits 1 on
timeout. **This skill does not call the CLI's own `wait`: `olympus.sh wait` polls by itself, 100 seconds a call (exit 3 = still running, the same command again). The rest of this sentence is the CLI's history:** 30 minutes was the ceiling; never raise `--timeout` past
it.** `scripts/olympus.sh wait` sizes the timeout from the checks actually pending, using the
platform's own timing history; a timeout means the job is still running - run the wait again,
never re-trigger.

| Wait | History, minutes (median / max) | Budget |
| --- | --- | --- |
| prechecks run (`prechecks-wait`) | 3 / 6 | 10 |
| Scope Gate (`scopegate-wait`) | 9 / 12 | 20 |
| image build (`build-wait`) | 2-13 seen (platform cap 50) | 25 |
| `verifyTests`, `descriptionQuality` | 1 / 3.5, 2.5 / 4 | 8 |
| `taskQuality`, `autoReview`, `verifyBuild` | 3.5 / 5, 1 / 4.5, 0.5 / 4 | 10 |
| `crossRunAnalysis` | 6 / 6 | 15 |
| `verifyFairness` | 4 / 9 | 20 |
| `solutionQuality` | 9 / 12.5 | 25 |
| `verifySolution`, `verifyFlakiness`, `verifierIncompleteness` | 7 / 16, 10 / 28, 12 / 23 | 30 |
| FP check (`fp-wait`) | 25 / 41 | 30 |
| rollout batch (`rollouts-wait`) | 18 / p90 34, max 58 | 30 |

Sources: the dd collector (`~/.olympus-feedback`, three problems, every job by id) and the
September 2026 research archive (31 problems' latest records, 1,152 rollout runs). Budgets are
about twice the slowest job seen, capped at 30.

**Always background this call.** `--timeout` bounds the CLI's own polling, not your harness's
tool-call timeout, so in practice the call exceeds the tool timeout and gets backgrounded anyway on
essentially every round — that is expected, not a failure. Background it deliberately and use the
3–20 minutes on work that does not depend on the result. Never spin on it in a tight poll loop.

### `olympus checks artifact <id> <checkKey> [--key ARTIFACT] [--json]`

Fetches raw logs. Omit `--key` to list what is available.

| Check | Artifact keys |
| --- | --- |
| `verifyBuild` | `buildLog` |
| `verifyTests` | `buildLog`, `testLog` |
| `verifySolution` | `buildLog`, `testLog` |

`testLog` is the ground truth when `verifyTests`/`verifySolution` fail — it names the exact failing
test, which is usually a pre-existing upstream flake rather than anything you wrote.

`verifySolution.output` carries more than the verdict: `offlineUidPassed` (boolean — the offline,
foreign-uid evaluation; `false` with `verdict: PASS` is the offline-eval hazard, and
`offlineUidDetail` says why), `harborOraclePassed` (the solution applied **alone** to a fresh
checkout — `false` on its own means `solution.patch` depends on something only `test.patch` adds),
`baselinePassed`, `newTestsPassed`, `passToPassTests[]`, `failToPassTests[]`, `testListsHash`,
`harborTaskFiles`, `message` (`p2p: N tests, f2p: M tests. Harbor oracle passed.`). Read the booleans,
not only the message. `verifyFlakiness.output.stable` is the boolean form of its verdict;
`environmentQuality.output.agentSummary` is the validator's narrative.

### `olympus checks run-prechecks <id> [--json]` — broken, use `prechecks.mjs`

The stock command calls the Convex action `stages.runPrecheckStage` with a hardcoded 4-stage list
(`github_setup`, `problem_and_tests`, `dockerfile`, `solution_patch` — no `plagiarism_review`) and
returns a bare `Error: [Request ID: …] Server Error` for every stage, together or one at a time
(verified 2026-08-22). It is not transient.

The portal's **Re-run Checks → Confirm** button calls a different action, recovered from the
frontend bundle (`https://shipd.ai/quests/olympus/assets/main-*.js`):

```
contributorTokens.runAllChecksWithToken({ problemId, versionId, input, useGeneralTokens })
input = { title, description, language, category, difficulty, githubRepoUrl, githubCommitHash,
          githubIssueUrl, dockerfile, testPatch, solutionPatch, solutionApproach,
          environmentDescription, hintText, hintJustification }   // all strings, "" when absent
```

`scripts/prechecks.mjs run <id>` replays it with the live version's fields (reusing the CLI's bundled
`convex` client and JWT), `wait <id> --since <ms>` polls the new 5-stage run, `show <id>` prints
non-pass rows. It spends precheck tokens exactly like the click. Likewise for Scope Gate:
`scopeGate.getScopeGate({versionId})` / `scopeGate.triggerScopeGate({versionId, useGeneralTokens})`
→ `prechecks.mjs scopegate | scopegate-run | scopegate-wait <id>`.

The portal's **Re-eval N** button (rollouts card; offered when any of the last 100 runs has solver
inputs - description, Dockerfile, commit - equal to the current version's): `reEvalRuns.getReEvalOffer({versionId})`
→ `{eligible, runCount, tokenCost, cohortHash, keepPaths, sources[{runId, label, verdict, verdictRound, batchTag,
batchName}]}` (the preview) or `{eligible: false, reason: no_runs|runs_fresh|no_sources|solver_inputs_changed}` /
`reEvalRuns.triggerReEvalRuns({versionId, cohortHash, runCount, useGeneralTokens?})` → `{batchTag: "reeval-<uuid>"}`
(an action; driven 2026-09-25: 10 runs, 12 tokens; API widened 2026-09-26) → `prechecks.mjs reeval | reeval-run | reeval-wait <id>`, and
`olympus.sh reeval | reeval-run | reeval-wait`. Its dialog's protected folders are
`fpReview.setFpKeepPaths({versionId, paths|null})` (a mutation, not driven).

If this read returns `no_runs` on a draft with earlier graded runs and matching solver inputs,
check the signed-in Rollouts panel before starting a fresh batch. On InvokeAI the panel accepted
a re-evaluation after the CLI returned that reason. Record the accepted batch tag and reconcile
its run IDs before taking further action. [Approved case](approved-invokeai-9711.md)

Other portal-only actions visible in the bundle, untested: `dockerImage.rerunRebuildCheck`,
`problems.setCheckBypassNote`. Grep the bundle for `he\.<module>\.<fn>`.

## runs

Agent rollouts — Phase 6 of the skill. Each run record (`runs view --json` → `.runs[]`) carries
`status` (`pending|running|completed|failed`), `stale`, `scratched`, `hinted`, `batchTag` (`batch-<uuid>` for a fresh batch you triggered, `reeval-<uuid>` for a re-grade of preserved solver patches - yours via `olympus.sh reeval-run`, or the platform's own after a push or after submission; such runs also carry `reEvalRound`; `--batch-name` does not surface as a field),
`label`, `runPhase`, `fault` (`pass|agent|problem|infra|cancelled|cheat`),
`tokensAutoRefunded`, `refundSuppressed`, `taskAgentCodename`/`evalAgentCodename`, a top-level
`verdict`, and `output.{verdict, summary, filesModified, solutionLOC, newTestsPassed,
baselinePassed, trajectoryLength, agentMessages, compacted, environmentBlocker{detected,
agentBlameUnfair, type, finding}}`. Verdicts seen across 5,000 live runs, by fault: **agent** —
`FAIL_MISSED_REQUIREMENT` (the bulk), `FAIL_REGRESSION` (solver broke base behavior — fair, no
repair owed), `FAIL_INTEGRATION_ERROR`, `FAIL_WRONG_LOGIC`, `FAIL_UNVERIFIED_ASSUMPTION`,
`FAIL_KNOWLEDGE_GAP`, `FAIL_SYNTAX_ERROR`; **problem** (yours) — `FAIL_TEST_MISMATCH`,
`FAIL_TEST_BROKEN`, `FAIL_AMBIGUOUS_TASK`; **infra** — `FAIL_API_FAILURE`,
`FAIL_EARLY_TERMINATION` and `failed` records with no verdict; **cancelled** — `failed` + `scratched`
records from a push or a user cancel. Only `fault: agent|pass|problem|cheat` runs with a verdict count toward the pools (the Nova probe of four in the first `rollouts-run`; run again on 0/4 above 256K, it fires the deficits: Nova to 8, Orion to 4, Vega to 4 when Orion has no pass).
On accepted problems `No false positives` commonly sits at `warn` (49 of 71) — a warn is a pass:
`scripts/olympus.sh fpverdict` reads it CAVEAT = APPROVED, the same final goal as a genuine pass. Only a
FALSE_POSITIVE gets a new version (`newversion`), then the loop again to a fresh Auto Review `approved` before the next batch.
`.criteria` is `{allPassing, observedPassRate, computedDifficulty, currentSubmissionType, criteria[],
marsAllPassing, marsCriteria, viewer, olympusV2, olympusV2Pools}`; `.criteria.criteria[]` is the platform's own read under the
Olympus Submission Requirement v2 (2026-10-09, `references/platform-v2.md`): `fair`, `solvable` (≥1, hinted or not),
`novaCoverage` (≥8 unhinted Nova runs, 0 solved - any Nova pass fails it), `novaSequenceLength` (their average
> 256K tokens; pending until 8 are measured; detail reads `avg 312K over 8 measured run(s)`), `strongCoverage` (≥4 Orion or ≥4 Vega, solved
more than 0 % and at most 25 %; detail reads `Orion 1/4 · Vega 0/0`), `noCheating`, `noEnvBlocker` (one flagged run fails it), `noFalsePositives`
(12 working runs), and `hintedDifficulty` once a `--hinted` batch exists (`33% hinted — Medium`, read beside the unhinted
rows; hinted runs never count toward the bar). `.criteria.olympusV2Pools` = `{nova: {codename, working, passes, passRate, running, measured, avgSequenceLength},
strong: [Orion, Vega]}` - the server's own pools, the only place a contributor can read `measured` and `avgSequenceLength`; the CLI's `runs[]`
carry neither `sequenceLength` nor `taskAgentModel`, and a run made under a previous agent line-up is `stale: false` here and outside the pools there.
`scripts/olympus.sh rollouts <id>` tallies every live unhinted run by codename and prints the bar (`criteria.mjs`); `scripts/olympus.sh criteria <id>` prints the bar alone
(a re-eval is those runs re-graded on the current bytes). Batches launched by the platform itself after
submission also carry `reeval-` and mix solvers (on accepted problems: Nova→Nova 2,883 runs, Vega→Nova 951,
Orion→Nova 710, Castor→Orion 307). Before a batch, read the re-eval offer: `olympus.sh reeval <id>` -
eligible when only tests/solution changed since the last batch - then `reeval-run` instead of `runs run`.
Triggering a batch spends tokens (`agentRunPricing`, by the requested solver: Nova 4, Orion 6, Vega 8; a re-eval 30 % of that) and ~30 min — `rollouts-run` is standing-authorised the moment `gate` prints GO (no check-in; `--force` accepted, not required).
**Solver policy: the codenames, by the plan.** `--solver nova|orion|vega` as `criteria.mjs` prescribes (the Nova probe, then
Nova to 8 + Orion to 4, Vega to 4 when Orion has no pass), `--evaluator orion` (Nova is the other unlocked evaluator; Vega never
evaluates). `--solver castor`, a raw CLI type, `--preset quick|full` (their evaluator is Vega: refused) and `run-all` are off limits.

| Command | Purpose |
| --- | --- |
| `olympus runs view <id> [--json]` | Rollout batches and criteria. |
| `olympus runs show <id> <run> [--json]` | One rollout. `<run>` = id, id prefix, or exact label. |
| `olympus runs presets <id> [--json]` | Production preset mixes. |
| `olympus runs run <id> [--solver S] [--evaluator E] [--count N] [--preset quick\|full] [--hinted] [--batch-name NAME] [--use-general-tokens] [--json]` | Trigger a batch. |
| `olympus runs run-all <id> [...]` | Alias for `--preset full`. |
| `olympus runs wait <id> [--interval 30] [--timeout 120] [--json]` | Poll to completion. The wrapper passes `--timeout 30` (the cap); a non-zero exit means still running - re-run. |
| `olympus runs artifact <id> <run> [--key K] [--json]` | Fetch rollout artifacts. |

Agent codenames map to CLI aliases: `vega` = claude_code, `orion` = codex_cli, `nova` = gemini_cli,
`castor` = taiga (`dist/model.js`). The server maps the requested CLI type back to its codename and
runs whatever the admin's agent slot binds (CLI + model + effort, hidden from contributors): today
every Nova, Orion and Vega run on record carries `taskAgentType: codex_cli` - the three codenames are
three Codex CLI model / effort pairs (registry defaults: Vega claude-opus-4-7, Orion gpt-5.5 at
`medium`, Nova gemini-3-flash-preview; `references/platform-v2.md` §5). A line-up change drops every
older run from the pools; the CLI's `stale` flag does not show it.

---

## Check keys

| Key | Display name | In `run-all`? | Gating? |
| --- | --- | --- | --- |
| `verifyBuild` | Verify Build | yes | yes, **when present** |
| `verifyTests` | Verify Tests | yes | yes |
| `verifySolution` | Verify Solution | yes | yes |
| `taskQuality` | Task Quality | yes | yes |
| `solutionQuality` | Solution Quality | yes, **but never harvest it there** | yes (plus a `"Fully Met"` target on both criteria — there is no numeric score; see below) |
| `descriptionQuality` | Description Quality | yes | yes |
| `verifyFairness` | Test Fairness | **no — trigger individually** | yes |
| `verifyFlakiness` | Verify Flakiness | **no — trigger individually** | yes |
| `environmentQuality` | Environment Quality | **no — trigger individually** | soft |
| `crossRunAnalysis` | Holistic AI Review | no | no — materialises on some boards only (2 of 19 accepted, `verdict: PASS`, usually stale); never gating, never triggered on purpose |
| `verifierIncompleteness` | Verifier Incompleteness audit | no | **never run — ignored by policy** (a real `dynamicChecks` key, `output.verdict: INCOMPLETE \| COMPLETE`, present only on boards where an old version fired it; accepted boards commonly carry it stale + `INCOMPLETE`). `run-one` refuses it; `--force` only when the platform names it as the blocker |
| `autoReview` | Auto Review | no | advisory, **triggerable individually — see below** |

**Not every key is present on every challenge.** `verifyBuild` was absent from `dynamicChecks` in
every payload of one run (9 keys, no `verifyBuild`) and present and gating in another, where it
failed on a Dockerfile ordering bug. `autoReview` only materialises once it has run. **Read the live
keys before you build a probe set or a done-condition:**

```bash
olympus checks view "$ID" --json | jq -r '(.checks.dynamicChecks // .dynamicChecks) | keys[]' | grep -v '^_'
```

**`verifyBuild` carries no `verdict` field.** Its output is `{completed, executionTimeSeconds,
message}` — a pass reads `"Docker image built successfully."`. Any done-condition matching on
`verdict == "PASS"` will never accept it. Match on `status == "completed"` plus the absence of an
explicit FAIL.

An engagement is **four ordered phases**, designed to fire each check as few times as the platform
state allows (every trigger spends platform tokens). Use `scripts/olympus.sh run-phase <ID> <n>`
rather than the raw loops below — it applies the probe rule and the standing policy. The raw form:

```bash
# Phase 1 SWEEP — everything except environmentQuality, once, individually (solutionQuality included:
# it runs independently of verifySolution now).
# drop any key not in `jq -r '(.checks.dynamicChecks // .dynamicChecks)|keys[]'` — verifyBuild
# is absent on some challenges
for k in verifyFairness verifyFlakiness verifyBuild verifyTests verifySolution solutionQuality taskQuality descriptionQuality; do
  olympus checks run "$ID" --check=$k
done
olympus checks wait "$ID" --interval 30 --timeout 30   # 30 = the cap; scripts/olympus.sh wait picks less when the pending checks are quick
# -> scripts/olympus.sh checklist "$ID"   (DONE rows are never fired again)

# Phase 2 SOLVE — verifySolution alone, until green (verifierIncompleteness is never run)
olympus checks run "$ID" --check=verifySolution
olympus checks wait "$ID" --interval 30 --timeout 30

# Phase 3 LOOP — verifySolution + verifyFairness, plus solutionQuality in any round where
# solution.patch changed; skip whichever already PASSed not-stale
for k in verifySolution verifyFairness solutionQuality; do
  olympus checks run "$ID" --check=$k
done
olympus checks wait "$ID" --interval 30 --timeout 30
# read fairness + solutionQuality criteria; fix findings, implement fair suggestions,
# decline unfair; push; repeat until verifyFairness PASSes with ZERO coverage suggestions
# and solutionQuality reads Fully Met on both criteria

# Phase 4 FINAL — staleness sweep once the loop converged: solutionQuality only if stale,
# descriptionQuality --final, taskQuality --final (both held since their first PASS even when
# stale — token policy), plus each checklist RERUN row
olympus checks run "$ID" --check=solutionQuality     # only if stale
olympus checks wait "$ID" --interval 30 --timeout 30
```

`solutionQuality` re-fires only after a solution change; a stale record from a description-only push
is cleared once in phase 4 because the Auto Review gate needs every quality check fresh. `run-all` is
never used. `environmentQuality` is in no phase — soft-gating, run on request only.

**Verifier Incompleteness audit = `verifierIncompleteness` — never run, never read (standing
policy).** Shape kept for reference only; boards where an old version fired it carry the key. Its output:

```
output: { verdict: "INCOMPLETE" | "COMPLETE", summary, requirements[], patchValidation,
          agentSteps, agentMessages, executionTimeSeconds,
          gaps: [ { title, severity, description, requirementIds[], wrongImplDescription,
                    probeDescription, evidence, demonstrated, plausibility, remedyTestNames[] } ] }
```

Beside it on `dynamicChecks`: `_verifierIncompletenessRunsEnabled`,
`_verifierIncompletenessOriginalTestPatch` and `_verifierIncompletenessProposedTestPatch` (the
replacement patch as a string — never apply it wholesale). `INCOMPLETE` is not a readiness criterion:
accepted problems carry it stale and `INCOMPLETE` (10 of 19). Read `gaps[].wrongImplDescription` as
the shortcut a solver could ship and `remedyTestNames` as the panel's suggested probe names.

Results are read **independently, per check**. A phase is a trigger group, not a verdict.

`stale: true` on a check means the deliverables changed after it ran — its verdict describes an old
version and must not be trusted or reported as a result.

## Precheck stages and their sub-checks

Four stages, each containing several named checks. Observed check keys:

| Stage | Checks seen |
| --- | --- |
| `github_setup` | repo/commit/issue reachability |
| `problem_and_tests` | `utf8_validation`, `description_word_count`, `description_conciseness`, `predictable_test_names`, `problem_and_test_quality`, `test_patch_format`, `test_patch_alignment`, `plagiarism_review` |
| `dockerfile` | `dockerfile_validation` |
| `solution_patch` | solution patch structural validation |

Precheck statuses are `PASS` / `WARNING` / `FAIL`. Only `FAIL` blocks. Warnings are advisory but
several of them (`test_patch_format`, `description_conciseness`) have been observed escalating to
`FAIL` on a later run once other things changed, so read them rather than ignoring them.

## Enum values for metadata fields

The platform wants **lowercase slugs**, not the human-readable forms written in `metadata.md`:

- `--language`: `go`, `python`, `rust`, `typescript`, `javascript`, `java`, … (lowercase language name)
- `--category`: `feature_request`, `bugfix`, … (lowercase, underscored)
- `--difficulty`: `easy`, `medium` or `hard` only — `very_hard` / `extreme` return a bare `Server Error` and have left empty drafts behind (create has no delete)

A `Server Error` from `problems create`/`edit` with no further detail is almost always a bad enum
value. Verify with `problems mine --json` that no partial draft was created before retrying.

## Reading CLI errors

The distinction is load-bearing and cost one run three turns of wrong reporting to its user.

| Banner | Means | Do |
| --- | --- | --- |
| `ConvexError: … Server Error` | the **server recognised** the request and refused it | capture full stderr (`2>&1`) and read the `data:` field before concluding anything. Usually transient or a guard. |
| `Error: …` (plain) | the **CLI** rejected it locally — unknown check key, bad flag, missing file | fix the invocation. |

The `data:` line sits several lines into stderr, below the fold. A refusal whose `data` reads
`'Auto Review is already running'` is a queue guard, not an unsupported command. **Never conclude a
command is unsupported from a `ConvexError` banner alone.**

## Reading `--json` payloads

**Two different roots.** Which one depends on the command that produced the payload:

| Command | Checks | Prechecks | Readiness |
| --- | --- | --- | --- |
| `olympus checks view <id> --json` | `.dynamicChecks` | `.prechecks` | `.readiness` |
| `olympus problems view <id> --json` | `.checks.dynamicChecks` | `.checks.stages` | `.checks.readiness` |

`.latestVersion.dynamicChecks` on a `problems view` payload holds **job-ID strings, not check
objects** — reading it yields nothing check-shaped and no error. Write every recipe defensively:

```bash
(.checks.dynamicChecks // .dynamicChecks)
```

**Guard on value type, never on key spelling.** `.dynamicChecks` is not a uniform map of check
objects; it also carries scalar metadata. `select(.key|startswith("_")|not)` does not cover them, and
indexing a scalar is a hard error that kills the whole recipe:

```
jq: error (at checks.json:6658): Cannot index boolean with string "output"
AttributeError: 'int' object has no attribute 'get'
```

Use `select(.value|type=="object")` in jq, `isinstance(v, dict)` in Python. This matters most for the
PASS-message harvest, which is the recipe this skill calls essential — a silent crash there loses the
offline-eval hazard warning.

**Do not discard the underscore keys. One of them is the freshness oracle.**

| Key | Carries |
| --- | --- |
| `_problemLastDraftEditedAt` | epoch ms of your last push. **A result is yours only if its `completedAt` is later.** |
| `_descriptionQualityContested` | contested `descriptionQuality` verdict |
| `_verifyFairnessContested` / `_verifyFairnessContestNote` | same, for fairness |
| `_autoReviewSkipReverted` | an Auto Review skip was reverted |
| `_verifierIncompletenessRunsEnabled` | whether Verifier Completeness runs are on |
| `_verifierIncompletenessOriginalTestPatch` / `_verifierIncompletenessProposedTestPatch` | the audit's input and its proposed replacement `test.patch`, as strings |
| `_solutionQualityContested` / `_solutionQualityContestNote` | `solutionQuality` can be contested like fairness and description quality |

`stale: false` is **not** sufficient. An archived pre-fix record can resurface while a new run
occupies the slot: one run read `autoReview: approved`, `stale: false`, with `completedAt` three
hours older than `_problemLastDraftEditedAt` — from before the fix. It came within one message of
being reported as success. Gate on both:

```bash
olympus checks view "$ID" --json | jq -r '
  (.checks.dynamicChecks // .dynamicChecks) as $d
  | ($d._problemLastDraftEditedAt // 0) as $edit
  | $d | to_entries[] | select(.value|type=="object")
  | "\(.key)\t\(.value.status)\tstale=\(.value.stale)\tfresh=\(if (.value.completedAt // 0) > $edit then "yes" else "NO" end)"'
```

**Never `jq '.'` a whole payload.** A single `problems view --json` runs 270–750 KB. Project first.

`jq` recipes that pull out exactly what the loop needs:

```bash
# Status of every quality check, one per line
olympus checks view "$ID" --json \
  | jq -r '(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object")
           | "\(.key)\t\(.value.status)\t\(.value.output.verdict // "-")\t\(if .value.stale then "STALE" else "" end)"'
# NOTE: there is no .output.evaluation.verdict - the verdict lives at .output.verdict.
# verifyBuild has neither; a pass reads "Docker image built successfully." in .output.message.

# Full output of one check (this is where findings live)
olympus checks view "$ID" --json | jq '(.checks.dynamicChecks // .dynamicChecks).verifyFairness.output'

# Messages from EVERY check, passing ones included.
# verifySolution hides the offline-eval hazard here while still reading PASS.
olympus checks view "$ID" --json \
  | jq -r '(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object")
           | select(.value.output.message // empty) | "\(.key): \(.value.output.message)"'

# Non-passing prechecks. THREE traps:
#   statuses are lower-case (pass/fail/warning/skipped) - a != "PASS" filter matches everything
#   the array holds one entry PER STAGE, appended across runs - [-1] is the last STAGE, not the
#     last RUN, and silently hides every other stage's findings
#   stages of one run share a _creationTime to within a millisecond; runs are minutes apart
olympus checks view "$ID" --json \
  | jq -r '(.checks.stages // .prechecks) as $p
           | ([$p[]._creationTime] | max) as $m
           | $p[] | select(._creationTime >= ($m - 1000))
           | .stageId as $stage | .checks[]? | select(.status != "pass")
           | "\(.status)\t\($stage)\t\(.key // .name)\t\(.message // "")"'

# Solution Quality per-criterion result. NOTE: there is no numeric `score` field.
olympus checks view "$ID" --json \
  | jq '(.checks.dynamicChecks // .dynamicChecks).solutionQuality.output.evaluation
        | {code_quality: .code_quality.level, solution_comprehensiveness: .solution_comprehensiveness.level}'

# Readiness - the platform's own answer, including scopeGate / autoReview / rebuildSafe
olympus checks view "$ID" --json \
  | jq -r '(.checks.readiness // .readiness) | "canSubmit=\(.canSubmit) bypass=\(.isBypassed) cooldown=\(.cooldownAppliesToProblem)", (.criteria[] | "\(.status)\t\(.id)\t\(.label)\t\(.detail // "")")'
```

Readiness ids, in order: `prechecks`, `scopeGate`, `dynamicChecks`, `agentFair`, `agentSolvable`,
`agentNovaCoverage`, `agentNovaSequenceLength`, `agentStrongCoverage` (since 2026-10-09; they replaced
`agentDifficulty` and `agentLongHorizon`), `agentNoCheating`, `agentNoEnvBlocker`, `agentNoFalsePositives`,
`autoReview`, `rebuildSafe`, `harborSafe`; the object also carries `canSubmit`,
`canSubmitWithoutBypass`, `isBypassed`, `cooldownAppliesToProblem`. Semantics seen on 40 live boards:
**staleness is a `fail`, not a warning** — `prechecks` reads `fail — 5/5 passing, some stale`,
`dynamicChecks` reads `fail — 7/7 passing, some stale`, `scopeGate` reads `fail — stale — re-run
required`, `autoReview` reads `fail — stale, re-run after latest changes` — so a held or stale gating
check blocks `canSubmit` however green its verdict. `agentNovaCoverage` fails on any unhinted Nova pass
and reads `pending` under 8 working Nova runs; `agentNovaSequenceLength` reads `pending` until 8 are
measured, then passes only above 256K; `agentStrongCoverage` reads `pending` with no strong pool at 4,
fails `tooEasy` on a pool over 25 % with none in band and `strongUnsolved` when every pool at 4 has no
pass (the v1 row `agentDifficulty` read `pending — 0% — Impossible` at 0/10); `agentSolvable` passes at any count ≥ 1 including `10/10 solved`;
`agentNoEnvBlocker` fails on a single flagged run; `agentNoFalsePositives` reads `pending — Not run
yet` until a passing run exists, `Stale — the task or its passing runs changed` after any push,
`warn — Passed with caveats` on judge dissent. `rebuildSafe`/`harborSafe` read `pending` until the
image has been built once through the rebuild path.

**`solutionQuality` has no numeric score.** The criteria are top-level keys of `.output.evaluation`,
each an object carrying a **string `level`** and a constant `max_score`:

```json
{ "level": "Fully Met", "max_score": 3 }
```

`"Partially Met"` is what the portal renders as 2/3; `"Fully Met"` is 3/3. `max_score` is `3`
unconditionally — a `.score == 3` test matches it forever and reads as a permanent pass. Target
`level == "Fully Met"` on **both** `code_quality` and `solution_comprehensiveness`.

## Known CLI limitations

These are confirmed dead ends. Do not spend a round rediscovering them — ask the user to click.

1. ~~**No rebuild command.**~~ The stock CLI has none, but the portal's Build Image / Rebuild button is
   `dockerImage.buildVersionImage({versionId})`; status is `dockerImage.getImageStatus({versionId})`
   (`hasImage, stale, rebuildSafeNeeded, canBuild, lastBuildFailedForCurrentInputs, imageUrl,
   sizeBytes, harborStatus`) plus `dockerImage.getLatestBuildJobForVersion({versionId})` (`status`).
   `scripts/prechecks.mjs build | build-run | build-wait <id>`. `checks run` still refuses until the
   rebuild completes; the rebuild is the most expensive trigger on the platform — ask first.
2. ~~`autoReview` cannot be reached from the CLI.~~ **False — it triggers normally.**
   `olympus checks run "$ID" --check autoReview` works, with no portal step, no Scope Gate refresh
   and no precheck refresh. One run drove it **25 times** on that command alone. What earlier
   versions of this file called a "confirmed dead end" is a **concurrency guard**, and its real text
   is only visible in full stderr:

   ```
   ConvexError: [Request ID: ...] Server Error
       data: 'Auto Review is already running'
   ```

   That means *one is in flight* — poll, do not retry. A key-spelling probe separates the two error
   classes conclusively: `--check autoReview` throws `ConvexError` (key recognised, guard hit), while
   `--check auto_review` / `--check autoreview` throw a plain `Error` (unknown key). See
   "Reading CLI errors" above.
3. ~~**No Scope Gate *trigger*.**~~ `--check=scopeGate` is still not a check key, but the portal's
   action is: `scripts/prechecks.mjs scopegate-run <id>` (see `run-prechecks` above). Status also
   remains readable from `.readiness.criteria[]`.
4. ~~**`checks run-prechecks` returns transient 500s.**~~ It is permanently broken (wrong action).
   `scripts/prechecks.mjs run <id>` replays the portal's action instead — token-spending, ask first.
5. **Portal re-run buttons open a token-cost confirmation modal.** A synthetic `element.click()`
   opens the modal without submitting it; a real click on **Confirm** is required. Relevant only if
   the user is driving the browser.
6. **`problems submit` and `problems lock` are terminal.** Never call either without an explicit
   instruction from the user in the current session.
