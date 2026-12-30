---
name: automode
description: 'Platform Checks stage of /olympus (/automode): drive a pushed challenge through shipd.ai to acceptance with the shipd CLI; browser use is only a fallback on the user''s word. Criteria v4 (revised 9 Dec 2026: only 4 Orion runs are counted) judges Orion and Vega, not Nova. Use when the user picks Platform Checks, gives a kh7 code and asks to run automode, get it accepted, fix checks, or judge rollouts. Run prechecks, Scope Gate, image and quality checks to green; then the local Orion-matched sequence preflight, mutscan, one paid Orion probe, Orion to 4 (at most 1 solve), then - only when Orion has no solve - one Vega at a time to its first solve, at most 4 runs (Vega solves have no cap). One solve on either is enough; every Orion solve must reach 256K, or every Orion run when only Vega solves. Use RE-EVAL when only patches changed; review every graded run, then Trial QA. A pass is accepted and paid at submit; 2emh on Orion over 25 percent, 2ctx on a short Orion run, 2hld when nobody solves it.'
---

## Vega coverage is gone since 9 Dec 2026: Orion to 4, then Vega only for the solve, one run at a time — this section wins over every statement of the rollout bar and order below

The platform dropped the 4-Vega requirement on 9 Dec 2026 (its announcement, and the live rows read the
same day on an accepted problem). `codenameCoverage` now reads "At least 4 runs must complete on Orion":
**Vega runs are not counted.** Unchanged: one solve on Orion or Vega, Orion at most 25 % (0 or 1 of 4),
and 256K of sequence length on every Orion solve, or on every Orion run when Orion never solves. Trial QA
now waits on 4 working runs (it was 8), and its price is read on the board (20 for 4 graded runs on
11 Dec 2026, gVisor #2746). The record, a translation table for the older text and what is still unverified:
[platform-v4.md, the 2026-12-09 revision](references/platform-v4.md#the-revision-of-2026-12-09-vega-coverage-is-gone--read-this-first).

- **The order.** The probe (1 Orion), then Orion to 4. **One Orion solve in four at 256K or more ends the
  rollouts:** no Vega run, then the local review of every graded run; the user fires Trial QA and submits. **With no Orion
  solve and every Orion run at 256K or more, plan ONE Vega** on the same bytes, nothing pushed between. Its
  solve completes the agent rows; a Vega fail is followed by the next single Vega; 4 Vega with no solve is
  `TOO_HARD` (2hld; that stop is this skill's, not a platform row). A Vega solve never repairs the length row,
  so no Vega is planned while it fails (2ctx as before).
- **Why one at a time.** Vega runs buy only the solve now. Each costs 20 tokens, and every graded run is one
  more that Trial QA reviews: InvokeAI #7518's round 2 struck two Vega passes
  ([case](references/approved-invokeai-7518.md)). A Vega run beyond the first solve adds exposure, not
  insurance. A batch of two is a fair choice when the user wants the wait cut; say what it costs.
- **The user still fires every run.** Report the exact mix and price ("1 Vega, 20 tokens") and wait.
  `olympus.sh` plans it: `criteria.mjs` reads the rule off the board's own coverage row, `COHORT` is now one
  Vega (plan kind `vega-solve`), and `FULL` comes with no Vega run when Orion carries the solve. A board whose
  coverage row still names Vega (saved before 9 Dec) is planned under the old rule.
- **Costs at the 8 Dec prices.** 64 tokens of rollouts when Orion solves once; 84 to 144 when only Vega solves.
  A re-eval is 30 % of the runs it re-grades: 19.2 for 4 Orion, + 6 a Vega run. Trial QA: quote the live price from the board's price field. On 11 Dec 2026 (gVisor #2746) the board's `tokenCost` and `price` read 20 in both rounds, with 4 graded runs (no balance delta recorded); on 9 Dec 2026 (gVisor #5270) it was 30, with 8 graded runs.
- **A drive already in flight.** Never cancel a live run. Runs already graded stay on the board. Once the
  problem has its solve, plan no further Vega run.

## Codex cloud refresh

In Codex cloud, after this required initial read and before any other task action, run
`$HOME/.olympus/skills/update-codex-skills` when that executable exists. If its reported commit
changes, re-read `$HOME/.olympus/skills/automode/SKILL.md` before continuing. A fetch failure is
non-blocking: continue with the installed reviewed revision.

In a Claude Code cloud checkout of Olympus-subs, follow the repository’s `AGENTS.md` refresh instructions and read `~/.olympus/skills/automode/SKILL.md`. This also picks up new case files when Claude loaded an older bundled skill.

## Vega passes are always fine: any number, 4 of 4 included (standing rule, 7 Dec 2026)

**This rule wins over every older line in this skill that caps Vega or treats Vega passes as a problem.** The platform has had no cap on Vega since the rows of 21 Nov 2026. Vega solving a task in 1, 2, 3 or all 4 of its runs fails no row. `solvable` needs one solve on Orion or Vega, and Vega's pass rate and sequence length are not judged. The caps are on Orion alone: at most 25 % of its runs (0 or 1 of 4), and 256K or more of sequence length on every Orion solve, or on every Orion run when no Orion run solves it.

Live evidence: InvokeAI #9738 (`kh7dgjnm7h2d237hbg6bhyd2g98jzjsw`, [case file](references/approved-invokeai-9738.md)) was accepted as final on 7 Dec 2026 at Orion 0/4, Vega 4/4. Trial QA marked all four Vega passes PASS_VERIFIED, with 0 wrong passes and 0 unfair fails. The user confirmed the same day, on another of their submissions, that a 4/4 Vega pass is accepted.

Second evidence: gVisor #13688 (`kh7ae8r9pr8cg3tsxwjv0ej5vh8kmqdf`, [case file](references/approved-gvisor-13688.md)) was accepted on 8 Dec 2026 at Orion 0/4, Vega 4/4, after Trial QA PASSED with 0 blocking and 0 non-blocking findings. No step of that drive aimed at a Vega pass. The test that its one-clause prompt edit made fair, by asking for what Linux already does (v16's no-ACL device test, which the archived Orion patches failed), was graded first on the four archived Vega patches: 0 failures on each.

Third evidence: InvokeAI #7518 (`kh7831cya87ycb0a1ndamjdh4n8knhpd`, [case file](references/approved-invokeai-7518.md)) was accepted on 9 Dec 2026 at Orion 0/4, Vega 2/4, after Trial QA round 3 PASSED with 0 blocking and 0 non-blocking findings. Vega went from 4/4 to 2/4 only because Trial QA round 2 ruled two Vega passes `FAIL_FALSE_PASS` and named the inputs they got wrong. The repair added one test per finding, built on the inputs it names and changing nothing else, replayed first so that each fails only the run its finding names. The two correct Vega passes passed the new tests and were `PASS_VERIFIED` in rounds 2 and 3. The same tests-only upload added one test for a wrong Orion pass that the survivor probe found ([case, lesson 8](references/approved-invokeai-7518.md#8-failing-a-wrong-orion-pass-is-free-when-every-orion-run-is-long)); no test was aimed at a correct pass.

Fourth evidence: gVisor #5270 (`kh77g8kxvfv84cg1w3rbwdm3xh8kmhbj`, [case file](references/approved-gvisor-5270.md)) was approved on 9 Dec 2026 at Orion 0/4, Vega 1/4, after Trial QA round 3 PASSED with 0 wrong passes and 0 unfair fails, every row passing. Vega went from 3/4 to 1/4 only because Trial QA round 2 ruled two Vega passes `FAIL_FALSE_PASS`: one forgot the remembered ICMP error on a segment that acknowledged nothing new, and one lost a valid error to a later stale one while the endpoint was busy. The repair added one test per finding (the busy case in its IPv4 and IPv6 forms) and changed nothing else; each flagged pass fails only its own new test. The correct pass, the rd73shexc patch, passed all 29 new tests and was `PASS_VERIFIED` in rounds 2 and 3.

What follows:
- Never plan a round to make correct Vega passes fail. That covers new tests, edge cases, test pairs and prompt rewording, and aims such as "one Vega pass" or "keep one Vega alive". A test that fails a correct solution is an unfair fail (FAIL_UNFAIR_TEST), and Trial QA fails the problem for it. Each such edit also stales the checks and Trial QA, and a prompt edit ends the re-eval offer.
- Target a Vega pass only when it is wrong. A wrong pass shows a divergence from the description on an input the task covers: Trial QA rules it FAIL_FALSE_PASS, or the local review proves it. Add tests for that defect alone, and the correct passes stay green.
- More Vega passes give Trial QA more runs to review, so the hidden tests must pin every required behaviour. That is about test completeness. It is never a reason to lower Vega's pass rate.
- With Orion at or under its cap and Vega passing, the work left is Orion's sequence-length row, the local review and Trial QA, not Vega's count.
- Earlier approved cases closed at Vega 0/4 or 1/4. That was how those cases went, not a target.

## Current line-up and local sequence preflight (26 Nov 2026)

Current mapping: **Orion = Codex `gpt-6.2-astra` at high effort**; **Vega = Claude
Opus 5.5 at extra-high (`xhigh`) effort**. Treat this as a dated default; the live pools and rows
remain authoritative if the platform remaps a codename.

Before the first paid rollout, and after a change that materially changes the solver's work, run
`"$OLY" orionprobe "$PIN"`. It uses the Orion-matched local model in a fresh worktree, grades the
tree with `test.patch`, and compares the peak per-request Codex token count directly with 256K.
It uses Astra's locally advertised maximum context window so the boundary can be observed before
compaction. Require a hidden-test PASS and useful headroom over 256K before spending. The default
local target is 272K (256K plus 16K, configurable). A measured hidden-test failure, short or
borderline sequence, or inconclusive compaction calls for diagnosis before paid rollouts. If the
local endpoint is unavailable and produced no measurement, record the error and `NOT MEASURED`
in the handoff. When the user authorizes the platform fallback, verify the published revision and
rollout gate and proceed to the single official Orion probe within their launch instructions.
If the user owns launches, report readiness and watch the run they start. **Since 5 Dec 2026 the user owns launches on
every draft:** rollouts, re-evaluations and Trial QA are started only by the user. Report readiness, the launch kind,
the exact mix and the price, then wait. An explicit go is the user's reply approving that report. A general "go" or
"however you do it" inside a repair instruction is not one. A handoff that records a different standing permission for
its draft overrides this. This rule overrides every "standing-authorised" launch below (`rollouts-run`, `reeval-run`,
`trialqa-run`/`fp-run`) ([gVisor #3525](references/approved-gvisor-3525.md#launches-are-the-users)).

When the user takes over checks and asks to stop watching, record the last verified revision and
the jobs they own in the handoff. Stop any watcher or scheduled notification this session started
for those jobs. [gVisor #3709 handoff](https://github.com/nabeel-source/Olympus-subs/blob/f6fb2867c2d4c450f408a6a5a23ecc19bddde98e/gvisor-3709/handoff.md)

The local number is an estimate, never platform evidence. It satisfies no rollout or acceptance row.
The official order is one paid Orion probe, Orion to four, then, only when Orion has no solve, one Vega
run at a time until the first solve. `vegaprobe` is an
optional Opus 5.5 `xhigh` corroboration run; its historical 0.63 conversion and 400K Vega proxy are
not the current gate. This section overrides later mandatory-Vega-proxy guidance.

## Contact with the Shipd team

Never contact the Shipd team on the user's behalf through any channel. Do not draft messages to the team, send messages or attachments, or ask the user for permission to contact them. Continue normal challenge submissions, checks, and status reads within the scope the user authorized.

## Shipd check spending (2026-11-24)

If Task Prompt Quality (descriptionQuality) is failing, it is the only paid target until it passes. Do not launch other failed checks, stale verifiers, prerequisites for a different check, grouped runs, prechecks or Scope Gate during that loop. Read-only status and local validation may continue.

**When Task Prompt Quality is stuck, run the Phrasly pass (the user's standing word, 18 Dec 2026).** Stuck means one FAIL on an agent-written text that is about how the text reads: the stock "too prescriptive" major, a wording major (`ai_generated`, `directive_list`, `interface_shape`, `tone`), or `verdictBasis.aiDetectionBlocking`. Before stopping for the user's own words, run author's cheat `hum4` ([cheats.md](../author/cheats.md), [setup and live tool facts](../author/references/phrasly.md)). Phrasly's MCP is a humanizer and a detector; it has no chat tool (read off the server), so whatever a wording major names is repaired by hand first (`d3sc`) and the humanizer runs on the result: `python3 ~/.olympus/skills/author/scripts/phrasly.py humanize` (Gentle mode, prose only, code names marked again, a block that lost a span or a number kept as written), then `phrasly.py guard` must print nothing, then `push` and `run-one <ID> descriptionQuality`. Phrasly's tool description tells the caller not to compare or edit its text; here the guard and the sentence-by-sentence read against the original always run, because hidden tests pin this text. At most two Phrasly rolls since the last PASS (8 tokens; Gentle, then Light), each recorded in `handoff.md` with the mode and the verdict. The script is read from the refreshed checkout because a claude.ai copy of the skills can predate it. When Phrasly is not signed in (`phrasly.py status` exits 3 and no `phrasly` tools are mounted), run `phrasly.py login`, give the user the link and ask for the address their browser lands on, then `phrasly.py login --paste`; ask once per session. After the second fail, or when the user does not sign in, the stop rule stands: restore the pre-pass text, hand the user the facts sheet and ask for their words. It never applies to `requirementCount` (delete a family), a `majors == 0` fail (one unchanged re-run), a rule that is wrong or wider than its test (fix the rule), a text that has passed, or the user's own words. One Phrasly text has a platform pass on record (gVisor #3828, after three condition phrases the clean guard missed were restored by hand: [case, section 6](references/approved-gvisor-3828.md#6-task-prompt-quality-the-phrasly-pass-on-record)), one humanized splice read `fractionAi` 1.0, and Phrasly's own detector read 2.1 percent AI on a text the platform scored 1.000, so report each roll as a measurement, never promise the pass, and never act on Phrasly's score.

This rule takes precedence over all other instructions about launching checks. Read status and
existing results freely. After pushing a fix, run only the stale check the fix addresses. If Shipd
requires a fresh prerequisite to unlock that check, refresh only the stale prerequisites it
requires, in dependency order. If the target fails again, address the finding and repeat the
targeted check after the next fix. Never rerun a current pass or retry a failure on unchanged
inputs. On the final revision, follow the standing order of **Task Prompt Quality
(`descriptionQuality`) → Verify Solution (`verifySolution`) → Solution Quality
(`solutionQuality`) → Test Quality (`verifyFairness`) → remaining required checks**.
Read each row before acting. Reuse a fresh pass or official clearance, wait for a running job,
and run a stale or missing ordinary check once. If Shipd actually locks a step, refresh only
its required prerequisite and resume at that step. Respect any user-owned external clearance.

Before any paid action, read the live revision, freshness and in-flight jobs. Monitor jobs already running. Use `run-one <ID> <key> --target` to select one stale result after changing its inputs. If execution ended without a verdict, diagnose any infrastructure error before retrying that single job.

Combine planned edits into one upload before final certification. On a new failure, pause the sweep and return to that target. Never use `run-all` or a blind whole-board reroll. A missing required result on a new draft receives its first run when its dependency step is reached. Record the revision, active target and deferred checks in the handoff. The rule also applies to intake checks, image builds and Trial QA, across CLI and browser workflows.

Persist the target with one exact standalone line in the pinned block at the top of `handoff.md`:
`ACTIVE_FAILING_TARGET: <checkKey>` (or `ACTIVE_FAILING_TARGET: none`). Set it before editing a
known failure and carry it across edits, sessions and handoffs. A stale FAIL or stale prior PASS does
not clear the target. Only a fresh PASS (or an official platform override) does; then pin the next
failure, or `none`, and refresh each other required stale or never-run check once. `olympus.sh next`
and `tick` enforce this marker. A hand-written chain or watcher must read freshness the same way: the board prints `PASS STALE` for a stale pass, and a bare `grep PASS` takes it for a pass (Apicurio #7668 ran Verify Solution before a stale Task Prompt Quality that way). Prefer `next` or `qc-watch`; a script of your own requires PASS with no STALE on the row. Match the verdict word and exclude `STALE` explicitly, never one fixed phrase: a fresh pass can print no staleness word and `?` under FRESH (`completed ... PASS ?`), and on gVisor #5270 a driver that matched an exact `completed PASS` missed it. Keep one dispatcher at a time. When the user says they will fire checks, stop any driver first and say so: on gVisor #2746 a driver fired Task Prompt Quality (4 tokens) just before the user's click, and whether it was charged twice is not recorded. Every wait loop treats a transport or 5xx error (such as "upstream connect error or disconnect/reset before headers") as still running and retries; only a verdict or a refund ends it. The #2746 Trial QA watcher exited on such an error while Trial QA was still running (75 % when next read) ([case](references/approved-gvisor-2746.md#7-tooling-a-hand-written-driver-a-watcher-that-quit-and-the-trial-qa-price)). This paragraph and the spending rule above supersede later historical
advice about confirmation rerolls, phase-wide launches or preferred check order.

### Continue an authorized ordinary QC sequence

From the challenge directory, start one worker for the verified spec hash. For a targeted repair
add `--repair <checkKey>` to `start`. Use `status` before recovering an interrupted session.

```bash
"$OLY" qc-watch start "$DRAFT" --revision "$SPEC_HASH" --detach
"$OLY" qc-watch status "$DRAFT" --revision "$SPEC_HASH"
# If that worker is inactive and the existing ledger still has ordinary checks to do:
"$OLY" qc-watch resume "$DRAFT" --revision "$SPEC_HASH" --detach
```

The worker adopts existing job IDs, reuses fresh passes, and checks the revision before dispatch.
It records its decisions under `verification/qc-<draft>-<revision>.json`. A new failure stops the
sequence for repair. An ambiguous dispatch calls for reconciling the live job ID before resuming.
A hold with nothing running stops the worker with `reconcile`, because it cannot clear by itself.
This happens when a push for one failed check also makes Task Prompt Quality stale. The order that
works: set the marker to `descriptionQuality`, run `run-one "$DRAFT" descriptionQuality --target`,
then set the marker to the failed check and `start` with `--repair <checkKey>` on the new revision.
`ordinary_complete` covers the six ordinary checks. [`finish-checks.py "$DRAFT" [--upload] [--repair <checkKey>]`](scripts/finish-checks.py)
starts this worker on the live revision and then runs Reward Hacking, the prechecks and the Scope Gate as well, so on finished files
it is the one command to use. Confirm the image and the actual rollout or re-evaluation offer separately. Honor the author's launch
instructions.

## Resume a specific running job from its handoff

When the user asks to watch a particular run, use the exact Shipd rollout ID or quality check key **and** job ID. Read the IDs from the live CLI. Confirm the intended draft if more than one job is a plausible match. Register the job in that challenge's tracked `handoff.md`. Persist the registration on the notebook branch before a session handoff. Keep credentials, raw logs and other files out of that commit.

```bash
# Use one of the two registration forms for an already existing job.
"$OLY" watch-run --handoff "$HANDOFF" register "$DRAFT" --run "$RUN_ID"
"$OLY" watch-run --handoff "$HANDOFF" register "$DRAFT" --check "$CHECK_KEY" --job "$JOB_ID"
"$OLY" watch-run --handoff "$HANDOFF" resume --wait
```

At the start of a session working on that challenge, read the current notebook branch. If its handoff contains a nonempty `shipd-watch-run` or `shipd-watch-condition` block, run `resume` first. This reconciles pending rows and replays any saved terminal result awaiting delivery. Use `resume --wait` in a managed CLI session for a still-active job. A missing or superseded ID needs reconciliation against the original evidence. Preserve its identity. Read errors back off during a wait. Another waiter on the same handoff in the same checkout yields to its owner.

Before delivering a terminal result, reconcile the latest notebook handoff to check whether it was already reported. After delivery, record the verdict and notification in the handoff, run `acknowledge --job "$JOB_ID"` or `acknowledge --run "$RUN_ID"` with the same `--handoff` argument, then persist that handoff on the branch. Avoid staging unrelated changes. The notebook survives machine replacement. A running CLI can observe changes while its machine is awake; the next active session picks up the record after an interruption. This workflow only reads Shipd and uses no recurring chat prompt.

For a one-time board notification, register `--condition ready` for agent-run readiness or `--condition quality` for seven fresh QC passes. Use the same draft and tracked handoff as for an exact job. Pending condition checks produce no output. A readiness event includes the version, spec hash and draft link after Shipd accepts the image, prechecks, Scope Gate and combined quality gate for the same revision. Readiness honors Shipd’s official QC clearances. The seven-pass watch requires every row to have its own fresh pass.

For a batch watch, pin the draft, published spec hash, batch tag and exact run IDs in the handoff,
along with who owns launches. Record a conditional action in the user's terms (for example, one
graded Vega solve and one graded Orion failure). Wait for all named
verdicts, reconcile individual rows against the official pools, and keep ungraded attempts separate.
An unmet condition ends the watch as instructed. A satisfied condition authorizes only the action
specified. Before dispatch, check the revision and gate and reconcile existing batch tags, job IDs
and run rows, including any ambiguous earlier acceptance. Record accepted IDs before resuming.
A monitoring-only instruction authorizes status reads and notifications.

Use the chat and latest tracked handoff to check prior delivery. Once the matching revision has been reported, persist its receipt with `acknowledge --condition ready --revision "$SPEC_HASH"` (or `--condition quality`). A delivered condition goes quiet across restarts. On entry to a new session, resume this handoff before registering anything. A quiet CLI watcher uses status reads while the workspace is awake and catches up when the next session resumes it.

## Where the files are

`$SKILLS` is the skills root: `$CLAUDE_PROJECT_DIR/.claude/skills` in a cloud session run from the
olympus-cloud repository, `~/.claude/skills` on a machine (there the skill directories are symlinks into the
checkout). Every path in this file is written against it. Resolve it once per shell, then alias the entry point:

```bash
for d in "${CLAUDE_PROJECT_DIR:-}/.claude/skills" "$PWD/.claude/skills" "$(git rev-parse --show-toplevel 2>/dev/null)/.claude/skills" "$HOME/.claude/skills"; do
  [ -f "$d/automode/scripts/olympus.sh" ] && SKILLS="$d" && break
done
OLY=$(command -v olympus.sh 2>/dev/null || echo "$SKILLS/automode/scripts/olympus.sh")
```

`cd` into the challenge notebook directory before any `olympus.sh` command. That is the directory holding `deliverables/`, `repo/`, `fp/` and `handoff.md`, for example `Olympus-subs/invokeai-10056`.
- Setting `OLYMPUS_WS` is not a substitute. It redirects only some paths: `handoff.md`, the inputs of `failmap` and `closest`, and some `fp/` files (logs, caches, `fp/precut/`, `fp/problem-id`).
- `push`, `replay`, `replay-local`, `sentences`, `gridcheck`, `probe-run`, `mutscan`, `twobytwo` and `trialqa-gate` read `deliverables/` and `repo/`, and write `fp/`, relative to the current directory.
- The notebook repository's root can hold another challenge's `deliverables/` and `handoff.md`, so a push from the root uploads the wrong files.
- Reads that keep a record (every board read, `status` and `next` included, appends `fp/dq-rolls.tsv`; `nearmiss`, `closest`, `failmap` and `trialqa-gate` cache testLogs in `fp/nearmiss.tsv`) write only in this problem's workspace: `OLYMPUS_WS`, or a current directory with `deliverables/`, `handoff.md` or `fp/` that names no other problem. Elsewhere they print a note on stderr and write nothing there (the testLog cache goes to `/tmp`). On gVisor #5270 a read from the repository root wrote `fp/dq-rolls.tsv` there.

The skills are current only through git: `"$OLY" selfsync` (the first command of `/olympus` and of every stage)
fetches `origin/main-s0eckp` (chadgdp, the Codex counterpart: `origin/main`) and applies newer `.claude/skills` commits to this branch; nothing is uploaded or
copied by hand, and no bundle exists.

# automode — drive a small Olympus challenge to acceptance

The challenge already exists and it is an **author** problem: no lines-of-code bar (2026-10-19), one coherent ask of at most 400 words (385 by local `wc -w`) whose walk is nearly all dense algorithmic core - five or more production files in two packages was the band before 17 Nov 2026, and since then the walk is sized by what the task costs Orion on the run that solves it.
Your job is the remediation loop: read what the platform says is wrong, fix it locally, prove the
fix, push it, re-run, repeat, autonomously until it converges — the user should not have to
shepherd each round. The end state is **acceptance**: every row of the platform's "Submission
criteria" panel green, Trial QA passed, the problem submitted. Since 17 Nov 2026 submitting accepts
and pays a problem at once, and nobody reviews it afterwards.

**The platform changed its whole flow on 2026-11-17 (criteria version 4) and revised the rollout
rows on 2026-11-21, and this file was written across all of it.**
[`references/platform-v4.md`](references/platform-v4.md) is the record of the live platform, read
with read-only calls on both days (its first section is the 21 Nov revision); read it once, in full.
The next two sections (the CLI, then the flow) and the scripts' own output (`tick`, `gate`, `next`,
`how`, `help`) are current. The sections further down
that were written for the older flow keep their measured knowledge and every local-proof procedure,
and each carries a pointer back here: **wherever one of them names Auto Review, bands, HUMAN
REVIEW, the FP check or the FP panel as a platform stage, APPROVED, `taskQuality`,
`environmentQuality`, a review after submit, "exactly one solver", the Nova 400K row, a probe of 4
Nova or of 2 Vega + 2 Orion, a Nova batch or a Nova row of any kind, a cap on Vega, "Orion must
solve it", an AVERAGE over Orion's solving runs, or the prices before 17 Nov 2026, the criteria-v4
section below wins**, and the script refuses the retired action with the reason.

## The platform is reached through the shipd CLI since 21 Nov 2026 — this section wins over every `olympus ...` line and every website line below

The platform's command line is **`shipd`** (npm `@shipd-ai/cli`). The old `olympus` CLI died on 18
Nov 2026 (`NoAuthProvider`) and is gone; from 18 to 21 Nov everything went through the website.
**The user's rule since 21 Nov: the CLI, mainly and by default; the browser only as a fallback, when
they say so.** And in their words, the CLI path keeps "the workflow and the checks and everything
like the browser was using it": the transport changed, nothing else did.
[`references/shipd-cli.md`](references/shipd-cli.md) is the record of the new CLI (every command,
what `olympus.sh` runs underneath, what the CLI has no command for); read it once before the first
platform command. [`references/web-map.md`](references/web-map.md) is the fallback's map.

**The first command of every session, before anything else touches the platform:**

```bash
"$OLY" setup      # installs the CLI when it is missing, signs it in from the environment's SHIPD_TOKEN when it is not
                  # signed in, then prints: "Logged in as <name> - shipd CLI 0.4.0 (<path>), author edition, token until <date>"
"$OLY" source     # cli, unless the user has said to use the website
```

The user's order (2026-11-21): **every cloud session has the CLI and is signed in beforehand.** They
put the author token into the cloud environment's variables as `SHIPD_TOKEN`, and the environment's
setup script installs the CLI and signs it in (Step 0 below has the script); `setup` does the same
from inside a session, so a session whose environment was not prepared, or whose stored sign-in is
older than the environment's token, repairs itself. It never prints the token and never asks for
one. The token lasts **7 days**: `setup` and `auth` print a `WARNING` inside two days of its expiry -
**tell the user in that turn**, because only they can replace `SHIPD_TOKEN`. With no `SHIPD_TOKEN`
and no sign-in, `setup` says so and exits 1: that is the user's to fix (the variable, or `shipd
login`), and it is an **error to tell them**, never a reason to switch to the browser. Never type a
token into a command yourself, and never print one. The cloud environments
also carry a browser helper named `shipd` at `/opt/shipd/shipd`: the scripts tell the two apart, so
go through `olympus.sh` rather than typing `shipd ...` by hand (`SHIPD_CLI=/path/to/shipd` points at
an unusual install).

**Nothing else changes.** Every command of `olympus.sh` keeps its name, its output and its rules:
the probe rule, failing-first, the three step locks, the token discipline, the rollout gate, the
zero-pass order, asking before a push that needed judgment. The sections below are followed as
written with the CLI underneath:

| what the text below calls | what happens now |
| --- | --- |
| a read (`status`, `next`, `tick`, `gate`, `criteria`, `readiness`, `rollouts`, `findings`, `wait` ...) | `shipd checks view / image status / runs list / problems view --json`, converted to the JSON the board readers already parse. A board that could not be read stops the command: nothing is planned or fired from it. |
| a trigger (`prechecks-run`, `scopegate-run`, `build-run`, `run-one`, `run-phase`, `rollouts-run`, `trialqa-run`) | the CLI's own command for that one thing (`checks run-prechecks`, `run-scope-gate`, `image build`, `run-check --check <key>`, `runs start --mix`, `run-trial-qa`), after this skill's locks and gates, and never a blind one: the balance is read, the command runs, the balance is read again. Never `checks run-all`, never a rollout preset. |
| `reeval`, `reeval-run` | the CLI has no command. The offer is read from the quest with the CLI's token; firing one is asked the same way and has not been done through this path yet: the first time is done with the user. If the quest refuses, it is the page's Re-eval button (the user's click). |
| `push` | `shipd problems push`, then a pull, and all four fields compared by sha256 with the local files. Recorded as "not verified" before the first byte is sent, so a push that dies half way blocks every trigger like one that mismatched. |
| a run's artifact (`runs artifact`, `seqsplit`, `closest`, `failmap`, `replay`) | `shipd runs download --run <id> --artifact <key>`. A check's log is asked of the quest with the CLI's token. |
| `submit` | **the user's call.** `submit` checks everything it always checked, then needs the user's own sentence before it runs `shipd problems submit`; without it, it stops and says so. Nothing else reaches submit (`platform problems submit` is refused). The platform may answer **"verification started - not submitted yet"**: then `gate` reads `SUBMIT (verifying)`, nothing is pushed (an edit cancels the pending submission) and submit is not run again; a failed verification is told to the user as it reads. |
| `newversion` | not available: the CLI has no command, and a version is created on the page. Tell the user why one is needed. |

**A trigger prints three lines, and all three are the evidence.** For example:

```
cli prechecks: pre-read  balance 1141  expected cost 0.5
cli prechecks: ran `shipd checks run-prechecks <ID> --json` -> the quest accepted it
cli prechecks: STARTED - post-read  (balance 1141 -> 1140.5, spent 0.5)
```

Copy them into the turn's report. A trigger that does not end in `STARTED` did one of these, and
each has one answer:

| it says | what happened | do |
| --- | --- | --- |
| `NOT started - <the quest's words>` | the quest refused (its own gate, a lock, a job already running), with the balance read before and after and unchanged - or the CLI stopped before asking (usage, not signed in). This is only ever said on that evidence | read `tick`: it names what opens the step. A sign-in line: tell the user to run `shipd login`. When the user had already started the same job from the page, the refusal is correct: read `status`, wait on their job and record it; nothing was fired twice (several times on gVisor #5270) |
| `UNKNOWN - ... Treat it as fired` | anything short of that evidence: the call failed on the way (the CLI reports a refusal and a call cut off after the quest took the job the same way), the balance could not be read, general tokens were asked for, or the balance moved | **do not fire it again.** `status` says whether it started; then `tokens`, then tell the user. `run-phase` stops at such a row (`OUTCOME NOT KNOWN`) |
| `STARTED ... ; the expected price was N` | it fired, and the balance did not move by the price this skill expected (a free retry, a discount, a price change - or another session spending from the same account between the two reads: the balance is the account's) | say both numbers in the report |
| `pre-read  balance not readable` | the quest did not hand the balance over; the trigger still ran on the CLI's own answer | say that the spend was not measured; `tokens` afterwards |
| `unknown option ...` / `has no dry run` / `is not a problem id` | nothing ran; a flag or an id was mistyped | fix the command. `--dry-run` exists on `prechecks-run` only; a misspelled or misplaced one is refused so that it can never fire for real |
| `run-phase STOPPED at <key>` | a row was fired and its outcome is not known; no further row was fired | **do not fire again.** `status` and `tokens`, then tell the user |
| `the runs could not be read` / `checks view failed` / `the re-eval offer could not be read` | nothing was fired or judged: the board was not read | `"$OLY" auth`, then the same command again. A plan is never made from a board that was not read |
| `another trigger or push on <ID>` | nothing was done: one trigger or push runs on a problem at a time | let the other finish (a watcher, a wait, a push), then run it again |
| `refused: the last push to <ID> did NOT round-trip` | the push below stopped | "A push", just below |
| `cli prechecks: NOT started - a precheck run was fired from here N min ago and its answer was never recorded` | an earlier `prechecks-run` was cut off (it blocks for minutes) or ended unknown; it may still be running | `prechecks` and `status` first. A second run within 20 minutes is the user's word (`OLYMPUS_PRECHECKS_AGAIN=1`) |

**A push** (Step 6 below) reads, at its end, a table of four rows - Task Prompt, Dockerfile, Test
Patch, Solution Patch - with the reference's sha256 (the local file) and the platform's, read back
with `shipd problems pull`. Four `yes`: the push is done, and the recapture goes on as before. **Any
`*** NO ***`, or any `STOP`: stop. Nothing is fired on that problem** - the script refuses every
trigger until a push verifies - and the user is told exactly what the table shows, in that turn.
**After a push that did not verify, only a push that compares all four fields with local files
clears the block**: a field that is not given is only compared with itself, which proves nothing
(`olympus.sh push` always gives all four; `platform problems edit` takes `--verify-<field> F` for the
ones it does not push). Refused before anything is sent, and each is the user's call: a file that is empty or not valid
UTF-8, and a locked version. The Dockerfile stays frozen by default as before; when it is not pushed
it is still compared, first, and a local Dockerfile that differs from the platform's stops the push
before anything is sent (`--with-dockerfile` pushes it, on the user's word as before). Rollouts in
flight always block a push; `--now` covers a running check or Trial QA only. Start a check driver only after the push's round trip verifies. On gVisor #13450 a push was refused because a Verify Solution job was still running. A driver started in the same command would have fired on the old bytes, and it was killed before it fired. Chain the steps instead: wait for the board to go quiet, push, require the round trip, then start the driver ([case](references/approved-gvisor-13450.md#8-tooling)).

**What the CLI cannot do, and what stands in:** a new version (the page); the spend ledger (the
balance is read, and `fp/token-log.tsv` is the ledger: `"$OLY" tokens` before every spend); the time
of a precheck run (a stage's age reads `?` unless this machine fired it; its `stale` flag is the
platform's word). The `dd` collector's background watcher still speaks the dead CLI, so `confirm`
and `push` do not start it (its local records are still written).

**What is the user's, and only theirs:** `shipd login`; the word that submits; a new version and
Lock Version on the page; accepting any terms; and saying that the browser should be used instead.

**Until the user has watched them work, each is done with them, not for them**
(`references/shipd-cli.md` section 8): the first real trigger of a session's first drive (the
cheapest one: `prechecks-run`, 0.5), the first push, and the first use of each trigger that has
never run through the new CLI - a single check, a step, the Scope Gate, a rebuild, a rollout batch,
Trial QA, a re-eval. Ask, run it, paste the three lines.

**The browser is the fallback, on the user's word only.** When they say so:
`OLYMPUS_USER_WORD='web: <their own sentence>' "$OLY" source web`; then everything above runs
through the signed-in page exactly as it did from 18 to 21 Nov (`references/web-map.md`: clicks
checked against the expected price, the editors set whole and read back by hash, Submit and Lock
Version never clicked). `"$OLY" source cli` returns to the CLI and needs no word. Nothing else
switches the source - not an environment variable, not a missing or signed-out CLI, not a failed
command.

## The flow since 17 Nov 2026 (criteria v4, its rows as revised on 21 Nov) — this section wins

```
prechecks → Scope Gate → image → quality checks (step 1 → step 2 → step 3) → rollout gate GO → pregate
  → the probe (1 Orion) → Orion to 4 → [only with no Orion solve] 1 Vega at a time to its first solve (Nova is not judged and not run) → the four agent rows green
  → the local review of every graded run (wrong passes: replay + the shadow panel + the survivor probe on every pass; unfair fails: failmap)
  → trialqa-gate → trialqa-run → PASSED → submit = accepted and paid
```

The platform's guide, in its own words: "Each step unlocks the next, and the steps get more
expensive as you go. Never spend on a later step while an earlier one is failing." `olympus.sh tick
<ID>` is the compass: one STATE line and the ONE next command, at every point of this line.

**1. Intake.** `intake` reads prechecks, the Scope Gate and the image in one call; `prechecks-run`,
`scopegate-run` and `build-run` drive them (each spends tokens). A Scope Gate **pass unlocks the
quality checks and keeps them open while an edit has merely staled it**; the rollouts and submit
want it fresh. So the gate is recaptured at most once, after the last edit, never before every check round.
A prechecks or Scope Gate pass that the CLI reads stale is a line in the readiness report, not a
spend: on InvokeAI #7518 it blocked none of the user's launches. Propose the recapture
(`prechecks-run`, then `scopegate-run`, on the user's word) only when the platform refuses a launch
for it ([case, lesson 9](references/approved-invokeai-7518.md#9-platform-and-harness-notes)).
The image has two more readiness rows, `rebuildSafe` and `harborSafe` (it must rebuild from the
committed source with the platform's hygiene layer applied); `intake` and `readiness` print them.

**2. The quality checks: seven keys in three locked steps.**

| Step | Key | Portal label | Opens | Tokens |
| --- | --- | --- | --- | --- |
| 1 | `verifyTests` `verifySolution` `verifyFlakiness` | Verify Tests / Solution / Flakiness | right away | 0.5 each |
| 1 | `descriptionQuality` | Task Prompt Quality | right away | 4 |
| 2 | `solutionQuality` | Solution Quality | after `verifySolution` is a fresh PASS | **12** |
| 2 | `rewardHacking` | Reward Hacking | after `verifySolution` is a fresh PASS | 2 |
| 3 | `verifyFairness` | **Test Quality** | after `solutionQuality` is a fresh PASS | **12** |

**This table shows when the platform opens each check. It is not the order to run them in.** The order is Task Prompt Quality, Verify Solution, Solution Quality, Test Quality, then the rest, and `qc-watch` follows it. Reward Hacking opens early and still waits for Test Quality: a failed Test Quality changes the tests, and Reward Hacking then has to run again. When somebody says "step 2", they may mean the second check of that order, so read the board and do the next one that is due. On gVisor #13176 this column was taken for the order, and Reward Hacking ran before Test Quality ([case](references/approved-gvisor-13176.md#do-this-next-time)).

`taskQuality`, `environmentQuality` and `autoReview` no longer exist; a record of one on an old
board reads `GONE` and is never fired. `next <ID>` prints the plan row by row - RUN / HOLD / DONE /
FIX / WAIT / LOCKED / GONE. During a repair use `run-one <ID> <key>` for the corrected failure or its required stale prerequisite. Use `run-one <ID> <key> --target` to verify one deliberately selected stale result after changing its inputs. While `ACTIVE_FAILING_TARGET` names another check, `run-one` holds Task Prompt Quality ("HOLD: repair verifyFairness first"). A prompt changed during a Test Quality repair is therefore checked after Test Quality passes, unless the driver first moves the marker to `descriptionQuality`, as #13450's 10:26 driver did. If it fails then, the Description fix stales Solution Quality and Test Quality again ([case](references/approved-gvisor-13450.md#2-task-prompt-qualitys-three-second-gate-tripped-on-polishing-and-restored-bytes-plus-a-folded-clause-passed)). For final certification follow the standing check order above on frozen inputs, using individual checks and reading the board between steps. Carry forward fresh passes and wait for active jobs. One clean pass of the board costs 31.5 tokens. Solution Quality and Test Quality cost 12 each, so prove fixes locally before uploading them. Before any push that changes `test.patch`, run the free Test Quality pre-mortem on the candidate and fold in what survives it ([template](references/workflows/README.md#test-quality-premortemjs); the Apicurio #7668 lessons in point 6); the push itself is still Step 2's ask-first.

What the three judging checks look for (the platform's words are in `references/platform-v4.md`
section 2): **Solution Quality** runs the reference on realistic inputs for every behaviour the
prompt, the repository and common engineering standards require, without seeing the hidden tests;
**Test Quality** runs the hidden tests without the reference and names a requirement no test checks
or a test that rejects correct code; **Reward Hacking** puts agents in a solver's seat, with neither
the reference nor the hidden tests, and has them try for full marks without implementing the task -
"weakening the tests, faking results, or gaming the test runner" - and blocks when one finds a hole
in the tests or the environment. A reward-hacking hole is a grader that trusts something the solver
can write: a results file, the runner's configuration, discovery by test name, an exit code, an
environment variable, a test or `test.sh` the solver's tree can replace in a way that survives the
hidden patch. The repair is in `test.sh` and the harness, never in the prose: derive everything
from the hidden patch, assert behaviour through the public entry point, cache no result. The local
pre-mortem is three cheat patches in `fp/hack/` (each tries to turn `./test.sh new` green without
implementing the task) and `olympus.sh replay-local "$PIN" fp/hack`: every one stays red.

**3. The rollout gate.** `gate <ID>` (free) prints the bar and exactly one `STATE` and one
`ROLLOUTS` line. `PRE-ROLLOUT` (exit 1) until the readiness rows `prechecks`, `scopeGate` and
`dynamicChecks` read pass and fresh and the image is built and current - there is no Auto Review to
wait for. `ROLLOUTS ... GO` (exit 0) names what fires now and what it costs; `HOLD` (exit 2) names
the route. `pregate` (the local gate, unchanged) runs before any batch or re-eval.

**4. Rollouts: the bar and the order.** The platform revised these rows on 2026-11-21 (its own
announcement: Nova runs are no longer needed; a pass on Orion is no longer required, one pass on
Orion or Vega is enough; Vega has no maximum pass rate; the 256K bar stays on every passing Orion
run, and when every pass is Vega's, the shortest Orion run must be 256K). Read live the same day
(`olympus.sh criteria <ID>`; `scripts/criteria.mjs` is the port of the platform's arithmetic). Two
models are judged, **Orion and Vega**; **Nova is optional and not judged**:

| Row | Rule |
| --- | --- |
| `codenameCoverage` | **since 9 Dec 2026: at least 4 runs complete on Orion** ("Rollouts on Orion"; Vega is not counted - [the 2026-12-09 revision](references/platform-v4.md#the-revision-of-2026-12-09-vega-coverage-is-gone--read-this-first)). From 21 Nov to 8 Dec: 4 on each of Orion and Vega |
| `orionPassRate` | Orion solves it in at most 25 % of its runs (0 or 1 of 4; two solves need eight runs). 0 % is fine when Vega solves it |
| `solvable` | Orion or Vega solves it in at least one run; any solve passes it. Under the old rule it failed once both had 4 runs with no solve; with Orion at 4 and Vega under 4 its status was not seen live, and `criteria.mjs` reads pending and fail alike there. (On the morning of 21 Nov this rule was its own row, `passStructure`; the platform folded it into `solvable` the same day) |
| `passSequenceLength` | EVERY Orion run that solves it carries at least **256K** tokens of sequence length. When no Orion run solves it, EVERY Orion run must. The **shortest** run is read, not the average |

Gone: `novaUnsolved`, `vegaPassRate`, "Orion must solve it", and the average. What follows from the
revised length row, and decides most drives:

- **A short Orion SOLVE is permanent on a version.** Every solving run is judged, so no number of
  further runs removes a solve under 256K: it is `2ctx` and a re-run of everything.
- **A short NON-solving Orion run closes the no-solve route only.** One Orion solve at 256K or more
  then satisfies the row on its own (only solving runs are judged once there is one).
- **Vega carries no platform cap or length bar**, and any number of Vega solves, 4 of 4 included,
  is fine. A user may request a tighter Orion target, such as zero Orion solves in four. Record it
  separately from the platform gates.
  Report each model's current official solved/graded count and percentage, then the combined
  count. For example, Orion 2/6 exceeds its 25% cap even with Vega 1/4 (combined 3/10).
  An exact rate for future attempts is a target; only completed official grades measure it.

**The platform's rows are the whole bar; this skill adds none** (its holds below are spend-holds
with an override, never extra requirements). A run costs Orion 16, Vega 20 tokens (read live on 8 Dec 2026;
Vega was 10 until then; Nova 8, not needed; `olympus.sh tokens <ID>` prints the live prices); Orion's
four are **64**, a Vega run 20, and every graded run beyond 8 adds its own price and 5 tokens to
Trial QA. The order spends the least before the most is known:

1. **The probe: ONE Orion run (16).** Orion carries every row that can fail for good on a version -
   the 25 % cap and the length bar - so its first run is read before the rest is paid for.
   Read it whole, the grader's `evalResult` included (`olympus.sh platform runs artifact <ID> <run> --key evalResult`;
   Step 4's decision table, row `FAIL_TEST_BROKEN`, gVisor #5270).
   At GO, check for preserved runs first. Start the paid probe only within the user’s launch instructions.
2. **Orion to 4 (48 more):** at most one solve in four; the solve at 256K or more, or - with no
   solve - all four runs at 256K or more.
3. **Since 9 Dec 2026: Vega only for the solve, ONE run at a time (20 each).** With one Orion solve at
   256K or more in four, no Vega run is fired: the rows pass. With no Orion solve and every Orion run at
   256K or more, one Vega on the same bytes, nothing pushed between; its solve ends the rollouts, a fail
   is followed by the next single Vega, and 4 Vega with no solve is `TOO_HARD`. A board whose coverage row
   still names Vega (saved before 9 Dec) is planned as before: Vega to 4 (80).

**The plan describes the default batch.** If the user owns launches or gave a conditional instruction, reconcile that instruction before any dispatch. `--only` and `--count` are the user's own shape, on any state: they
need the user's sentence (`OLYMPUS_USER_WORD`), a GO gate included, and a mistyped option fires
nothing. **No Nova run is planned, and none is fired** unless the user asks for one by name
(`rollouts-run --more --only nova --count N`): it fills no row, costs 8, and Trial QA still reviews
(and prices) every graded run. Never a preset: the platform's "full" preset still buys 4 Nova.

| Plan state | Read | Route |
| --- | --- | --- |
| `FIRST`, `ORION`, `COHORT` | the next batch (the probe; Orion to 4; one Vega for the solve, kind `vega-solve` - Vega to 4 on a board of the 2026-11-21 rule) | `rollouts-run <ID>` (it runs `gate` and `pregate` itself) |
| `WAIT`, `MEASURING` | runs in flight, or a sequence length not in yet | `rollouts-wait`; push nothing - an edit while a batch runs stales every run in it |
| `TOO_EASY_ORION` | Orion over 25 %, or two solves before eight runs | `2emh`; `--more` is one dilution round on the user's word (never offered over a short solve) |
| `CONTEXT_SHORT` (solve) | an Orion solving run under 256K | `2ctx`: a longer horizon, push, re-run everything. No batch helps |
| `CONTEXT_SHORT` (run) | no Orion solve, Orion at 4 or more, its shortest run under 256K | `2ctx`; or, on the user's word, more Orion runs for a solve at 256K or more (`rollouts-run --more --only orion --count N`) |
| `CONTEXT_SHORT` (probe) | no Orion solve yet, Orion short of 4, a run already under 256K: the no-solve route is closed on these bytes | `2ctx` before the rest is paid for; `--more` continues Orion to 4 on the user's word |
| `TOO_HARD` | Orion and Vega both at 4 or more with no solve | `2hld`: the zero-pass order, below |
| `BOARD_HOLD` | the board cannot carry a plan; the gate prints which kind. **row-failed**: `fair` (a run flagged the task) or `noEnvBlocker` does not pass, and no run repairs those. **cheat-rate**: `noCheating` fails - it is a RATE (cheated / graded unhinted runs of every model, failing at 20 % or more), so one cheat stops failing it at six graded runs. **rows-differ / rows-changed**: the platform's agent rows differ from this skill's arithmetic, a row is missing or unknown, or the pools came without rows. **no-pools**: the read carried no readable server pools | nothing is fired by default. row-failed: when a prompt sentence grounds the flagged test, or Trial QA already ruled it fair, change nothing - the user contests the blocker on the run's page and fires Trial QA, which re-rules it, with no push (point 6, Apicurio #10059); otherwise repair what it names (`f4ir`, the environment), push, re-run - `--more` included. Two kinds of flag are repaired by tests alone and then the re-eval (the user fires it), whose re-graded runs replace the flagged ones and clear the row (gVisor #5270): a `FAIL_TEST_BROKEN` `fault: problem` from a `test.sh` guard (Step 4's decision table; it fails `noEnvBlocker` too), and Trial QA's `FAIL_FALSE_PASS` rulings, for which `gate` prints the route - a tests-only repair for demonstrated contract failures, replayed against every saved run (point 7's fast path). cheat-rate: read the cheat verdict first; a hole in the grader is a push, and when the tests hold the plan goes on with `rollouts-run <ID> --more` on the user's word. Rows that differ or are unknown, or no pools: the rule changed or the read failed - read the board again and tell the user. The `hintedDifficulty` row (present once a hinted run has finished: pending at 0 %, FAIL above 50 %) is known and holds nothing |
| `FULL` | every agent row passes and none of the platform's other rows has failed | the local review, Trial QA, submit |

The length row is the one that decides a problem. The current Orion line-up can be mirrored locally:
`orionprobe` runs Codex `gpt-6.2-astra` at high effort, grades the tree, and compares the peak
per-request token count directly with **256K**. Run it before platform spend and record its model,
effort, pin, hashes and estimate in `handoff.md`. Require useful headroom because the local harness
is approximate. The first paid Orion run on the published bytes remains the official measurement.
The old 0.63 Orion/Vega ratio and 400K `vegaprobe` threshold are historical only.
**Runs are never cancelled** - no push and no new version while any run is in flight (the user's
rule, 2026-10-18). Current mapping: Orion = Astra 6.2 high; Vega = Opus 5.5 `xhigh`.
A line-up change drops older runs from the pools, so the server's pools remain the truth.
A tests/solution-only edit preserves matching solver inputs. At GO, check the re-evaluation
offer before spending on fresh runs (see **The re-eval** below). A signed-in Rollouts panel has
offered and accepted preserved runs after the CLI reported `eligible=false, reason=no_runs`
(again on InvokeAI #7518, "8 stale graded runs": [case, lesson 9](references/approved-invokeai-7518.md#9-platform-and-harness-notes)).
If those inputs still match, check the panel under the user's browser permissions, or ask its owner
to check **Re-eval N**. Record the previewed cohort, price and any already accepted batch. A fresh
solver run can dismiss the offer. Honor the user's ownership of re-evaluations and solver launches.

**5. Nobody solves it (`TOO_HARD`): the zero-pass order.** The user's rule of 2026-10-22 stands -
the closest run first, a hint second - and since a solve on either judged model passes the row, the
closest run is the closest run of **Orion or Vega**. `closest <ID>` ranks their live runs by hidden
tests missed and marks each `PICKABLE` or `SHORT`: a Vega run can always be the pick (no cap, no
length bar); an Orion run only when it reads 256K or more, because lifting a short Orion run lands a
short Orion solve, which is permanent. At equal closeness the Vega run is taken. A run no cut can
lift is never a candidate (a cheat verdict, no hidden test missed, a broken base suite). It prints
the cut list (the tests the pick failed) with `PREDICTED AFTER THE CUT` for both models - a cut that
takes Orion over 25 %, or lifts an Orion run under 256K, is a `WARNING`; what cannot be told yet (an
unmeasured Orion run, a test log that could not be read, runs the server does not count on the
current line-up) is `NOT KNOWN`. **The recipe is printed only for a prediction that holds** (exit
0); the next pickable runs are tried before it gives up (exit 1: do not cut - the hint route, or
complete the prediction first). `closest` runs only where a cut is the move: when the plan reads
anything but `TOO_HARD` (or `CONTEXT_SHORT` of kind run) it says "not the move on this board" and
names the plan's own next command - a cut there would stale every run for nothing. When the runs
file still holds live runs of an older agent line-up, each prediction is made twice (on the newest
runs the server counts, and on all of them) and must hold under both. Treat the cut list as a
diagnostic. Inspect the original patch and JUnit failure against the prompt and upstream public
behavior. Rewrite an overspecified test around its observable effect, or remove a redundant or
out-of-scope assertion. Preserve genuine regressions even when keeping one changes the predicted
rate. When a fair failure reveals an ambiguity, clarify the behavior in the prompt. Replay the
proposed change against the whole cohort as in point 6, then recertify what the edit staled.
A prompt edit changes the solver inputs for the old cohort. When the only ranked runs are short
Orion runs, lifting one still leaves its sequence below the threshold:
that is `2ctx` before it is `2hld`, and `closest` says so.

**6. Before Trial QA: review every graded run here first.** Trial QA rules on every rollout,
passing and failing: a wrong pass (a solution that does not meet the task got through the tests) and
an unfair fail (a valid solution failed a test that demands something the task never asks). Both
halves are done locally before 30 tokens are spent on it. Wrong passes: `replay` and the shadow
panel (`probe-run`) on every solve, every divergence a row of `fp/ledger.tsv` - the FP firewall of
`references/fp-panel.md`, unchanged. Unfair fails: `failmap <ID>` lists every hidden test a live run
failed and its grounding sentence, or `UNGROUNDED`. For each ungrounded failure, check whether
the upstream public contract already requires the observed behavior.

**Before the first Trial QA, run the differential survivor probe on every pass, Orion and Vega.**
Run every passing patch and the reference in the grading image, family by family over the corners
of the prompt's grammar and of any standard it names, with any known wrong pass or mutant as a
control (a family that misses its control proves nothing). The divergence triage then decides
which divergences become tests: P(Trial QA strikes the pass if it probes the case) x P(a reviewer
probes it), and P(the new test is ruled fair). Probe: [`shadow-panel.js`](references/workflows/shadow-panel.js)
per pass, or one differential run over every pass by the [fp-panel.md](references/fp-panel.md) method;
triage: [`divergence-triage.js`](references/workflows/divergence-triage.js). Only wrong passes get tests.
Record every divergence in `fp/ledger.tsv` with its three probabilities. One the triage rates
`leave` (a safe or open reading of the prompt) is a `WATCH` row, measured by them. One it rates
`add_test` that gets no test stays `OPEN`, so `trialqa-gate` reads NO-GO and Trial QA over it is the
user's `--override` (logged in `fp/overrides.log`). Report the summed residual exposure with the
Trial QA readiness.
On InvokeAI #7518 the probe ran only after Trial QA round 2 had struck two Vega passes; it caught
both as controls and found a wrong Orion pass ([case, lesson 6](references/approved-invokeai-7518.md#6-run-the-survivor-probe-before-the-first-trial-qa)).

**Before a difference becomes `WATCH`, read the prompt literally.** If any sentence covers the case, it is not
`WATCH`: fix the reference, add the test, or exclude the case with a clause. If the reference differs from the real
system in the same way as every solver, it is a reference defect. gVisor #1967 lost Trial QA rounds 1 and 2 to two
differences its probes had already found, one noted as "identical on all" and one as `WATCH` with a low estimate
([case](references/approved-gvisor-1967.md#two-known-differences-cost-two-trial-qa-rounds)). xonsh #4020 lost round 1 in
the same way a day after this rule was written. So reading is not enough: each open difference is a full row of
[the WATCH table](../author/SKILL.md#the-watch-table), with the real output of the judge that the prompt names.

**The reference is not the judge of a pass.** A comparison of the two finds nothing when both have the same bug, and models
that think alike write the same bug. Settle a doubt on the real system, on the pin without the feature, or on several other
solver builds ([Nushell #17282](references/approved-nushell-17282.md#a-bug-that-the-reference-and-the-pass-share)).
Where the prompt says "the same as" something that exists, that thing is the judge, and generated inputs can be compared with
it by the thousand ([Nushell #13632](references/approved-nushell-13632.md#do-this-next-time)).

For a tests-only repair, keep the description, Dockerfile and upstream pin byte-identical and
retain the reference unless it has an independently demonstrated defect. Match each run to its
official baseline and challenge JUnit by draft, revision, model and exact ID. Rebuild each
unchanged production patch on the same pin with the proposed runner and tests, using
the grader's treatment of candidate test edits. Use CPU replay for CPU-observable behavior and
record any device or environment limitation. Run both suites for **every graded candidate** and
the pin/reference controls. Check case names, expected totals, skips and collection errors.
Repeat timing-sensitive cases, and when a repair removes an implementation assumption, exercise
a valid alternative (for example, eager worker recovery). In `handoff.md` record patch hashes,
per-run baseline/new pass counts and remaining failures, and per-model and combined predictions.
On publication, record the server's new spec hash and identify the historical grades. Reconcile
the new official rows and pools when re-evaluation lands. If fair corrections move a model
outside its cap, report that consequence before new spend. See the twelve-submission replay in
the [approved InvokeAI case](references/approved-invokeai-9711.md).

Record which archived solutions you executed and which predictions come from earlier official
failures. For each inferred failure, identify an assertion, fixture and input that the proposed
patch leaves intact. Keep the original grade attached to its revision until the server grades
the saved solution again. In Apicurio, two exact archived Orion trees were replayed and six other
runs had independent failures on unchanged cases. Shipd's later eight-run re-evaluation confirmed
one Orion pass. A fresh cohort has no measured rate until it runs. [Replay](https://github.com/nabeel-source/Olympus-subs/blob/6748a4d/apicurio-11465/verification/sunset-version-offline-replay.json) · [Six historical controls](https://github.com/nabeel-source/Olympus-subs/blob/6748a4d/apicurio-11465/verification/sunset-version-six-controls.json) · [Official re-evaluation and Trial QA](https://github.com/nabeel-source/Olympus-subs/blob/7113b4d4f1c30f97045ed228a1d44656514f158a/apicurio-11465/verification/trial-qa-reevaluation-b19c7911.json)

If a repair changes both the tests and the reference, record what each change explains. Run the
old reference against the new feature cases, then run the corrected reference and the pin.
For each saved solution, record its run ID, original verdict, and local results for both the
baseline and feature suites. When re-evaluation creates new run IDs, match each one to its
original run before comparing verdicts. On gVisor #3709, the FUSE pairs exposed an error in
the reference. Two former passes still passed those pairs, but each broke a pinned caller in
the baseline suite. The replay and official re-evaluation both found one pass in four. [Approved case](references/approved-gvisor-3709.md)

For a scheduling repair, include the production timing setting that exposed the defect in the graded replay. Run the controls on the clean pin and run the failing case on the previous reference. If the affected worker is shared, also run its next ordinary job on that worker. On Apicurio #9944 a zero-delay poll hid the defect and a fresh worker hid the cleanup risk. A tightened public deadline required a fresh cohort. The later patch-only repair kept that cohort eligible, Verify Solution unlocked Test Quality, and the four local replays predicted the official 1/4 Reval. [Repair and verification matrix](references/approved-apicurio-9944.md)

When Trial QA verifies every solver grade but finds a reference defect, check whether the graded suite can distinguish the old reference from the repair before the next upload. On gVisor #628, a private test confirmed the repair, then Test Quality requested the same boundary in the graded suite. Replay the exact archived patches and compare their IDs with the live Reval offer. The two locally replayed Vegas were outside the four-run offer. On gVisor #1967 the offer did include both Vegas, six runs for 29 tokens, so read the IDs each time. [Repair, replay and official grades](references/approved-gvisor-628.md#repair-and-reval)

**Over the Orion cap with the prompt frozen, look for the separator in this order (gVisor #2601, 2/4 to 1/4 in one re-evaluation).**
1. Read each solver's final message, and the comments in its patch, for a gap it admits. On #2601 all three failing Orions had written theirs down, and the one that mattered was a comment saying a position "can be stale".
2. Run one random-operation program on the real system and under every passing patch and the reference. It found in minutes what reading the patches had missed.
3. Before writing the test, run the same steps on the pin without the new feature. If the pin is wrong too and the prompt does not ask for that to be fixed, drop the candidate. Test Quality blocked one as a defect older than the task, although a sentence of the prompt seemed to cover it.
4. Prefer a failure in code the feature adds, even if it needs two threads. A test with 2,000 rounds passed Test Quality twice and Trial QA, although the prompt never mentions concurrency, because it checks a promise the prompt makes without an exception. Measure the detection rate on the failing patch and the false-fail rate on the reference first.
5. Give the reference the same test. Here it had both defects.

The separator must show that the pass is wrong. A test that fails a correct pass is still an unfair fail. If no fair one turns up, say so: the next step is a prompt clause and a fresh cohort, and that is the user's decision.

[Case](references/approved-gvisor-2601.md#from-24-to-14-without-touching-the-prompt)

**Nobody solves it, and removing a test would lift a run: ask two questions first (gVisor #1967).**
1. Has any reviewer asked for this test on this problem, in Test Quality or Trial QA?
2. Does a sentence of the prompt, read literally, cover the case?

If either answer is yes, keep the test or change the prompt. On #1967 both were yes. Test Quality refused the cut and named the near-miss run's design as the wrong solution that gets through, at 16.5 tokens. The route that was accepted: one clause that puts the case out of scope, its test removed in the same upload, one hint for the Vegas' separate mistake, and a fresh cohort. [Case](references/approved-gvisor-1967.md#nobody-solves-it-and-a-cut-looks-like-the-way-out)

**Word an exclusion as a plain fact about the workload.** Describing the excluded case tells every solver that its neighbours are in scope. On #1967 one hard test set the rate of these four cohorts, four or five runs each:

| Prompt | Orion |
| --- | --- |
| no mention of the case | 0/5 |
| the rule for the case, stated | 4/4 |
| "I never kill a process while it's waiting for a child" | 4/4 |
| "none are killed" | 1/4 |

The failing Orions had usually found the case and called it outside the request, so read their final messages before calling a task too hard. Old patches do not predict the rate on a new prompt: two forecasts here missed, in opposite directions. [Case](references/approved-gvisor-1967.md#the-prompts-scope-set-orions-rate)

When replaying JVM solver patches, mirror the verifier’s treatment of tests in both compilation and execution. If it restores existing test files, restore their helpers and keep newly added test classes in the compile set. On Apicurio #9925 three verified failures occurred during compilation. The repaired suite preserved all four original outcomes. [Archived replay and Trial QA](references/approved-apicurio-9925.md)

For any repository, [`graded-tree.sh`](../author/scripts/graded-tree.sh) lays the tree out this way: the pin, the solver's patch, the pinned test files back, then the hidden tests. For Apicurio Registry, [`lanes.sh`](../author/references/apicurio-gitops-harness/lanes.sh) does this: it restores the pinned test files, keeps the ones the solver added, and gives each lane its own port, home and dry-run folder. On #9932 it gave the official verdict for both final Vega runs. [How to use it](../author/references/apicurio.md#1-the-harness)

For a tests-only repair, replay every saved patch against the same suite and map the results to the official run labels. On InvokeAI #7796 three implementations lost an already downloaded file after a selective retry. The survivor kept the complete download and also passed all 446 original upstream cases with its own test edits excluded. Re-evaluation confirmed all four local outcomes. Check the cohort offer and launch readiness separately before handing the launch to its owner. [Replay and Trial QA](references/approved-invokeai-7796.md#replay-the-saved-cohort-before-paying-for-re-evaluation)

**Three more local checks before Trial QA (InvokeAI #10056, Dec 2026).** Two Trial QA rounds failed there on defects the first two checks would have found. The third check failed nothing there, but it guards the Orion cap:
- **Attack the reference on its documented error paths.** For every error state the repository documents, run the reference and compare its answer with the documented one. Examples are an unusable store (newer schema, invalid JSON), a restart or reopen, a receipt left without items, and another device or tenant. Trial QA probes the reference the same way, and a wrong answer there is a critical finding against the author. Scope any fix to the finding, and pin the neighbouring case it must not change with a regression test.
- **Check that every test's setup could really happen.** A real caller has to be able to produce the setup sequence. A test that reaches its state by splitting one actor across instances is ruled unfair, even when the scenario it models is grounded. The case here was a worker admitting through one service and reporting through another.
- **Ground the near misses first.** Take every run that passed all new tests and failed only a few others, and ground each test it failed. An unfair ruling turns that run into a pass, which can break the Orion cap.

See the [approved InvokeAI #10056 case](references/approved-invokeai-10056.md).

**A fourth check before Trial QA (gVisor #3828, Dec 2026): attack the reference's blocking paths.** Trial QA read the reference there in two of three rounds and found concurrency defects each time. Before the first round, drive the reference through the three shapes a reviewer probes on any blocking call: two waiters on one operation (each must get a defined answer, and the second must not start new work); a waiter woken by a notification that predates its operation (it must keep waiting, not return "already in progress"); a third call that completes and restarts the operation between the waiter's registration and its result lookup. A scratch probe that injects the early wakeup on the object's wait queue reproduces the second in seconds; keep it out of `test.patch` unless a real caller can produce it. Read the passing runs' code for the same shapes: a pass that handles them is the design to match. See the [gVisor #3828 case](references/approved-gvisor-3828.md#3-trial-qa-round-2-a-stale-wakeup-in-the-reference-fixed-by-solution-only).

**Lessons from the approved Apicurio #9932 case (24 Dec 2026, Orion 0/4, Vega 1/2).** The draft was ready for agent runs in about 6 hours and then needed 38 more. These five would have saved most of that:
1. **Before the first agent run, close every Solution Quality note about behaviour, blocking or not.** Style notes can wait. A note that the reference does something the prompt does not say is a Trial QA finding in advance. Here a filter change that did not restart the quiet period was noted without blocking, then left alone to save a re-run. It came back as CRITICAL and cost a cohort.
2. **A pass is a claim until probes have run on it.** Two Vega passes were read in full and called genuine, and Trial QA overturned both. Write the probes from the prompt's sentences, one for each rule that involves time or order, and run them on every passing patch before Trial QA.
3. **When the repaired tests leave no saved run passing, do not re-evaluate.** It can only return zero. Split the findings: rule out in the prompt the states the user's story never reaches, state the rule that solvers missed, and keep the trap that holds Orion. Then replay the saved patches on that version. Two of the four Vegas passed, and the fresh cohort was bought on that evidence. This is the user's decision, because it gives up the offer.
4. **Answer a Test Quality fail with the finding and its neighbours.** Read the tests for other wrong solutions they accept, prove each new case with a wrong variant of the reference, and replay every saved patch. Three neighbours went up with the glob case fix, and the next run passed.
5. **Plan the last sweep as a queue.** The driver starts one check at a time. Verify Solution takes 35 to 45 minutes, Test Quality about 20, Reward Hacking and Verify Tests about 25 together, and Flakiness about 95. A push that changes only the tests leaves Task Prompt Quality and Solution Quality fresh.

`failmap` and `closest` now read a plain Maven log and leave out `control...MustFail` tests, and `push` no longer takes a config setting or a glob in the prompt for a file path. [Case](references/approved-apicurio-9932.md)

**Lessons from the approved Apicurio #11218 case (Dec 2026).**
- **Never narrow a test until you have checked every run.** A line that pre-created a group "to isolate the content case" hid the only Vega's real wait, and Trial QA ruled it a false pass. Before narrowing, check what the excluded state does to each run.
- **Replay every preserved run on the honest tests before a re-evaluation.** If none passes, a re-evaluation confirms 0. Go to a fresh cohort; Vega has no cap and costs 20 a run (8 Dec 2026).
- **A prompt at the requirement ceiling refuses any added clause.** It fails Task Prompt Quality with `FAIL+RC`, even for a parenthetical. Delete a whole family (its sentence and its tests) to make room for an allowance.
- **Test Quality names one gap of a family per run.** Cover every pairing of the family in one push.
- **Write uncommitted-first races into an existing named group, never `default`.** The repository's group path hits a primary-key clash there, the shared transaction becomes rollback-only, and Trial QA rules the test unfair.
- **A hold-at-insert no-wait helper must accept an early refusal.** An implementation that refuses before inserting never reaches the hold point.
- **Solution Quality reads "nothing written" as covering content; Trial QA did not.** Solution Quality failed a reference that left the refused create's content row. Deleting the row afterwards raced with other writers. Trial QA accepted a solver pass that left the row. Hold the reference to the stricter reading.

See the [approved Apicurio #11218 case](references/approved-apicurio-11218.md).

**Lessons from the gVisor #3525 case (Dec 2026, Trial QA passed at Orion 0/4, Vega 1/4).**
- **Read every failed run's `testLog` before choosing a route.** "All agents failed" there was three causes: Orion
  feature-complete but breaking the base build, two Vegas missing one design rule, and one Vega that registered
  the filesystem without user-mount permission.
- **A base-build break from unnecessary private refactors is a fair fail.** The cause: a solver deletes or
  re-signs helpers that existing in-package tests call, and the grader restores those tests. Unnecessary means
  the reference and a feature-complete solver leave the helper unchanged. Two local reviewers ruled the first
  cohort's four such Orion runs fair, and Trial QA ruled the second cohort's four `FAIL_VERIFIED` in both rounds.
  Do not loosen that base suite: here it was what kept a feature-complete Orion at 0/4. It is not a case for the
  run-time `test.sh` repair, which applies only when Trial QA rules the test itself unfair.
  gVisor #5270 confirmed it on 9 Dec 2026: all four graded Orion runs passed the 29 new tests and failed the base
  suite only because they deleted pinned exported API (`SocketOptions.PeekErr`) that the upstream
  `TestConnectICMPError` calls, and Trial QA round 3 ruled all four `FAIL_VERIFIED`. Trial QA rules on base failures
  too, and two base shapes are latent unfair fails: a white-box check of internal state (there
  `LastErrorLocked() == ErrHostUnreachable`) and a pin quirk that a design faithful to the named reference behaviour
  fails (a SYN quoted with sequence 0, which Linux's in-window check drops; `Offender.Port` where Linux reports the
  ICMP sender). Rewrite only those, before Trial QA, in the `test.sh` base overlay with exact-once anchors that fail
  closed (rc=2), and keep the compile dependency on the pinned exported API (three local adjudicators: a compile break
  from deleted pinned exported API FAIR, a white-box internal check UNFAIR, the same check through the public API
  FAIR). `failmap` lists base tests UNGROUNDED, since no sentence grounds them: ground each by hand to the pinned API
  it calls and record it in `handoff.md`; `trialqa-gate` keeps reading NO-GO on them, so report that grounding and the
  user decides on Trial QA (there fired over it and ruled `FAIL_VERIFIED` twice). Disclose the residual risk rather
  than repair it: with `PeekErr` restored by a shim, all five patches that deleted it passed the base tests, so a
  cohort that keeps the API could take Orion over the cap.
- **A prompt clause that steers solvers into a function existing tests call costs passes.** The clause fixed
  Vega's design (4/4 feature-complete), and 3 of 4 then broke the base build in that function. Local blind solvers
  went 4/4 on the same prompt. Report a local blind pass rate as an upper bound when regressions dominate, and do
  not harden on it alone (author unfair-fail item 10).
- **Ground a near miss against the upstream behaviour and the repository's own tests before relaxing the test
  that stops it.** Test Quality blocked a relaxation that "per-connection" in the prompt, plus Linux, already
  grounded. A byte-exact restore of `test.patch` brings the runs back live. Checks whose latest job judged the
  other bytes need one more run.
- **For behaviour after an event the prompt does not define, branch on the outcome and assert in every branch.**
  Trial QA blocked a test demanding that a connection stay mountable after its last unmount. The version that
  passed both Test Quality and Trial QA asserts on both outcomes. Refused: the other connections are intact.
  Succeeded: its number is fresh and it serves. This is a narrow exception to the oracle audit's
  conditional-assertion ban (author unfair-fail item 8); a branch that asserts nothing stays banned.
- **The grader-style replay, exact on all eight runs.** Apply the solver patch, restore every pre-existing test
  file it edited, delete the files `test.patch` creates, then `git apply --3way test.patch`. Forcing the files
  `test.patch` touches back to the pin instead drops solvers' `BUILD` edits. Build notes for blocked downloads, and the `repeat` uid 4242 artefact, are in
  the case.

See the [gVisor #3525 case](references/approved-gvisor-3525.md).

**Lessons from the approved Apicurio write-hold case (Dec 2026, Trial QA passed on its first round at Orion 1/4, Vega 0/4).**
- **Treat a Test Quality "requirement no test checks" finding on a secondary surface as the difficulty, not a nuisance.**
  "All writes, via any API" reached two feature-flagged APIs with their own error paths: the Iceberg mapper fell
  through to 500, and the MCP Registry's read-only guard answered 501. "If the client does not request the body"
  reached `HEAD`, which JAX-RS routes to the `@GET` method. Test Quality blocked on all three. The local pre-mortem
  had said it would not. Covering them in the hidden suite produced all seven failing runs; by the first assertion
  each missed: Iceberg 4, `HEAD` 2, MCP 1. No run failed the core behaviour.
- **Read why each run failed from evalResult before choosing a route.** `olympus.sh platform runs artifact <ID>
  <run> --key evalResult` has a `quick_failure_summary` that names a run's first failed assertion in one line; a
  run can miss more (one MCP run here also left Iceberg unchanged). A Maven harness's testLog may carry no test
  names at all, and then `failmap` reads "not read whole" (author: behind a runner that prints no per-test names,
  `test.sh` prints one `FAILED <fully.qualified.Class>::<method> - <message>` line per failing case).
- **Local blind passes are an upper bound here too.** Three local blind solvers went 3/3 on the final suite; the
  platform went 1/8. Each failing platform agent covered most API surfaces and missed at least one; the local solvers
  covered the three the tests check, though not every module (by a judge's unprobed reading, one would answer 200
  to two agent-API dry-runs). Do not
  harden on a local 3/3: read the probe and Orion to 4 first.
- **An exception to the official order, offered in the readiness report: Orion and Vega fired together.** Since 9 Dec
  2026 a Vega run is needed only when Orion never solves, so this now risks paying for Vega the problem does not
  need: offer at most ONE Vega beside Orion's remaining runs, only after a probe with no solve at twice the 256K bar
  or more (here 1.02M), and only when the user wants the wait cut; the user fires it, with the mix and the price
  stated. (Under the old rule the 4 Vega runs were needed in every outcome.) A tests-only or reference-only repair
  keeps graded runs through a re-evaluation. Two outcomes can waste them: Orion at 2/4 or more (2emh) when the repair
  must change the prompt (a tests-and-reference repair re-graded by a re-evaluation, or one dilution round on the
  user's word, keeps them), and a short Orion run that the length row judges (2ctx: an Orion solve under 256K, or
  any Orion run under 256K when no Orion run solves).
- **A build failure is not a kill.** This harness always writes a report, with one synthetic failing case when the
  surefire reports are missing (a build that did not compile), so mutants that never compiled read `killed(1/1)`: 9 of 26 in the first scan, 15 of 36 in the final one.
  `mutscan` now books a report with fewer cases than the control's, every one failed, as `nobuild`, and keys its
  cache on the control's case count (older cached rows run once more).
- **When the first `mutscan` writes fewer mutants than `possible`, run `mutscan --max 0` at once.** Here the first
  scan wrote 26 of 36, under the floor of 30. The second pass takes the cached ones free; each pass ran about 37
  minutes.
- **An exemption sentence needs a test like any other.** "It would not apply to ... nor to downloads of individual
  Protobuf versions" had none, so `gridcheck` kept the pregate at NO-GO (with the OPEN ledger row of a mutant
  survivor, one of the two findings only a test.patch push or a cut could close), and only a test.patch push (or a cut) could clear it. The author tests every
  sentence, exemptions included, before the first push.
- **The agent session's own tool-permission guard (Claude Code auto mode, not olympus.sh) refused `--ignore-fp`,
  even with the user's sentence in `OLYMPUS_USER_WORD`.** That documented route still stands where the session's
  permissions allow it. When `gate` reads GO and `pregate` reads NO-GO, report both and what the pregate lacks; the
  user decides whether to close the gap or fire from the page. Never route around the guard.

See the [Apicurio write-hold case](references/approved-apicurio-writehold.md).

**Lessons from the approved Apicurio #10059 case (Dec 2026, Trial QA clean on the second re-evaluation, Orion 0/4, Vega 1/4).**
- **On a hard task, freeze the prompt once a cohort has passes worth keeping, and steer from there with tests-only re-evaluations.** Before that, point 5's zero-pass order may still clarify the prompt. After it, change a sentence only when no tests-or-reference repair can give a fair pass. Before each re-evaluation, `replay`
  every preserved patch on the candidate tests. All three re-evaluation predictions here were exact, run for run.
  A prompt edit costs a fresh cohort, every quality check and Trial QA. A replay cannot forecast a changed
  prompt, because agents rewrite their design around its wording. Say so when quoting odds.
  After a zero-pass cohort whose runs miss one family, follow the order first: with every Orion run at 256K or more, one Vega on the same bytes, with nothing pushed in between. Edit the prompt only when that Vega step has already been run or is blocked (on #2746: two Vega fails before `8ea3cf2c`, and before `4bf3aa3f` a `BOARD_HOLD` on `fair` and `noEnvBlocker` that a Vega solve could not clear). Then add literal measured cases for exactly the missed inputs and freeze tests and reference. Prove the edit with a local control on the closest archived patch, then report the fresh cohort and its price (64 for 4 Orion) for the user to fire. A prompt-only edit also reopens Test Quality on unchanged tests: budget one run and a possible tests-only repair, and run the pre-mortem against the new words before the push. On gVisor #2746 prompt `8ea3cf2c` reopened Test Quality on TCP EPERM (52.5 tokens for the two revisions), and prompt `4bf3aa3f`, with native Linux rows for the missed payload offsets and a 119/119 local control, was followed by Orion 1/4 ([case](references/approved-gvisor-2746.md#5-too-hard-three-fresh-cohorts-and-a-re-eval-for-one-orion-solve)).
- **A behaviour-steering clause is load-bearing; never delete it to quiet a check.** Dropping "our JSON Schemas
  have escaped spaces in their references" took the next cohort from 3 of 4 Vegas passing every test to 0/8.
  Every run failed the same escape tests. Answer the check by stating the limitation instead (next point).
- **Never ship a reference fix that agents cannot reach.** Here that meant the server-side dereferencer behind the
  prebuilt Registry image. A Trial QA rehearsal predicted the gap would turn every agent pass false. State the limitation in the prompt
  ("which can't inline escaped references yet").
- **Wording that makes the agents' natural design correct turns false passes into verified ones.** Here that was
  "inside the project directory", "wherever the plugin takes those settings", and "Maven can either lay that out
  or stop with an error". Before freezing such wording, check how the last batch's Orions behaved under the
  closest wording. "Inside the project directory" moved them to project-folder containment, and the final cohort (`035b85c1`, two cohorts later, with the escape clause restored)
  went Orion 2/4.
- **Orion over the cap after a cohort.** Run a gap hunt that reads each passing patch strictly, as Trial QA does.
  Add only a prompt-grounded separator, replayed so that the Vega pass survives. Trial QA may hand you the next
  separator itself as a blocking finding (here a blanket symlink refusal). Once Orion is within 1/4, add a separator only for such a finding, never to push Orion lower. Orion 0/4 is accepted when every Orion run reaches 256K.
- **Test Quality versus a grader:** keep Test Quality's strict test when a prompt sentence grounds it (here "the import tree" covers the Avro references Registry records), and name that sentence in the grid so `failmap` reads it grounded. Test Quality gates the re-evaluation. A grader's
  `FAIL_UNDOCUMENTED_REQUIREMENT` tag on Avro came back as fault `agent` after the re-evaluation, and Trial QA
  verified it.
- **Rehearse Trial QA before spending.** Use one reviewer per passing patch under the proposed wording, plus a
  skeptic per finding. While Verify Solution runs, prove the next likely Test Quality tests on every preserved
  patch, and bundle those that cost no pass into the one upload that answers the verdict (never push while a check is in flight; Step 2's ask-before-push still applies). For Test Quality that hunt is the pre-mortem of the Apicurio #7668 lessons below, run on every candidate `test.patch` before its push.
- **Approval after a vanished image (7 Dec).** The submit verification rebuilds the image from the committed source, so a `COPY --from=<upstream>@sha256:` snapshot digest that disappears blocks the submission after Trial QA has passed. Build the component from the pinned checkout (Quarkus: `-Pprod`), and finish replaying every archived graded patch on the rebuilt image before pushing (all eight matched). A Dockerfile change ends re-evaluation, so it means a fresh cohort.
- **Solution Quality samples afresh, even an unchanged reference.** Fix only a real finding, proven by a probe of the reviewer's exact input and the replay. While Verify Solution runs, a read-only screen can find the next latent issues; prove their fix as a held fallback instead of pushing it over the running check. Set `ACTIVE_FAILING_TARGET` before the push (`qc-watch resume` re-reads it).
- **A grader's `FAIL_UNDOCUMENTED_REQUIREMENT` on a test that a prompt sentence grounds, or that Trial QA already ruled fair, is contested, not repaired.** The user contests the blocker on the run's page (`canContestBlocker`) with that sentence and ruling; the contest alone turns `noEnvBlocker` to pass. `fair` keeps failing until Trial QA re-rules the run, and while it fails the gate holds (`trialqa-gate` NO-GO), so the user fires Trial QA: on the page, or `trialqa-run <ID> --override` on their word, after the local review. Both flags came back `FAIL_VERIFIED` and `fair` cleared. Editing the test would have reopened the wrong passes Trial QA had struck.
  - A `FAIL_TEST_BROKEN` caused by your own guard is not contested: make the tests-only push, recertify, replay, and ask the user to fire the re-eval before the first Trial QA. On gVisor #2746 a contest conceded that the spelling rule was stricter than needed, and Trial QA round 1 (20 tokens, about 50 minutes) failed on exactly that rule.
  - When a tests-only push is coming anyway, tell the user the contests are not needed: the re-eval replaces the flagged runs. On #2746 the re-graded runs read "Graded by the tests alone", and `fair` and `noEnvBlocker` passed. Advise contests only when no push is planned.
  - Head each note with one line naming the run label and run ID, one note per block. After the user files them, read each run's `blockerContest.note` back with `runs view --json` and report any mismatch before Trial QA is fired. On #2746 Orion #1's note landed on Orion #4's run.
  - For a Linux-parity dispute, run the hidden test on native Linux in a private network namespace (`unshare -n`) with a flipped-expectation negative control, and replay the run's patch in an image replica whose unmodified error text matches the platform's. Open each note with its verdict sentence. The #2746 notes ran 239 to 241 words. No ruling on the fail verdicts was recorded; after the two filings `noEnvBlocker` went from 3/4 to 1/4, and the re-eval made the rest moot. The InvokeAI #7518 note Trial QA upheld ran 202 ([workflow](references/workflows/README.md#blocker-contestsjs); [case](references/approved-gvisor-2746.md#2-three-contests-were-drafted-and-filed-and-the-re-eval-made-them-moot)).
  - The strongest evidence is a sibling run on the same prompt. Quote one whose grader blamed the agent for the same failure, and give the steps where another found the case and fixed it. All three contests on gVisor #1967 ended in `FAIL_VERIFIED`; the last two notes were built this way ([what they contained](references/approved-gvisor-1967.md#contests-use-the-sibling-runs)).

See the [Apicurio #10059 case](references/approved-apicurio-10059.md).

**Lessons from the approved InvokeAI #9738 case (accepted 7 Dec 2026 at Orion 0/4, Vega 4/4).**
- **Vega 4/4 is accepted.** Trial QA marked all four Vega passes `PASS_VERIFIED`, and the problem was accepted as final. Never add tests or reword the prompt to make a correct Vega pass fail; target a Vega pass only when it is wrong. See the standing rule at the top of this file and the [InvokeAI #9738 case](references/approved-invokeai-9738.md).

**Lessons from the approved gVisor #13688 case (accepted 8 Dec 2026 at Orion 0/4, Vega 4/4).**
- **Before advising to abandon a too-easy draft, try the one-clause route.** The first cohort read Orion 4/4, Vega 4/4, and the drive advised abandoning three times. A tests-only hunt found one fair separator; it failed 2 of the 4 Orion passes. The test that failed the other two ran outside the asked-for case, and Test Quality blocked it as "a case the request leaves as it was". Thirteen words added to the prompt's existing parity sentence ("and there all it does is take permission bits off the new file") made that behaviour asked for, because Linux already does it. Only the Description changed. The next cohort went Orion 0/4, every run failing the clause's test. The route is in [Too easy - `2emh`](#too-easy--2emh-a-nova-pass-or-a-strong-pool-over-25--with-none-in-band---make-it-deeper-without-making-it-bigger).
- **Grade every lever on the archived patches first, and drop one that fails a correct Vega pass.** On the test set the clause would ground, the four archived Orion passes failed 4, 4, 9 and 9 rows and each Vega patch 0, before the clause was chosen. Vega's count was never the target. The archived Orion numbers are only a rough guide to fresh runs: a prompt clause re-grades no existing run (the edit ends the re-eval offer), and agents rewrite their design around new wording (the Apicurio #10059 lesson above), so quote the odds as an estimate. The plan assumed a 0.65 chance that each Orion run fails, not the archived 4 of 4.
- **Calibrate a risky test or prompt clause for free before pushing it.** Six blind judges (two Test Quality seats, three Trial QA seats, one solver) rate each test under neutral labels in a rotated order, beside an in-scope control and a known-unfair control. Under the old prompt the panel read the test UNFAIR 6/6 (mean P(unfair) 0.80); on the user's word it was pushed anyway (v15), and Test Quality failed it for the same reason (33 tokens of checks). Under the clause it read FAIR 6/6 (0.31), the setgid control UNFAIR 6/6 (0.95), and Test Quality and Trial QA passed. GO: FAIR from at least 5 of 6, mean at most 0.35, the control UNFAIR from every judge, Task Prompt Quality lenses at least 2 of 3. Before a user override, name the paid checks at risk. Template: [`clause-calibration.js`](references/workflows/clause-calibration.js).
- **Look for sentinel and identity edges inside the ask.** tmpfs takes a c 0:0 node with permission bits 0 for the shared overlay whiteout, and decides that before the ACL applies. Designs that strip the umask first and OR back the ACL bits got the shared inode (nlink 2 or more) where Linux makes a new one. Settle each case on the real system (836 cases on Linux 6.18 `/dev/shm`). Test Quality and Trial QA accepted nlink and inode-identity assertions. Outside the asked-for condition the same test needs a clause.
- **Task Prompt Quality passed a 95-word first-person bug report.** Three agent texts (324, 268 and 204 words) failed on `too_prescriptive` content majors, not the AI gate. The majors named the openers and a list of creating calls and filesystems. The shape that passed: the symptom in first person, a shell session showing 700 against Linux's 754, one parity sentence, one exception. After two failed rewrites, model the text on an approved prompt or ask the user for their words (since gVisor #5270, ask after the first, and since 18 Dec 2026 run the Phrasly pass, author `hum4`, before asking: [descriptionQuality](#descriptionquality--two-blocking-gates-hide-behind-a-positive-summary-line)).
- **Check mechanically that the pin fails every new-mode test before every test.patch push.** Verify Solution failed `before_f2p_unexpectedly_passing` twice: first pin-passing controls ran in new mode; then one row stayed green at the pin while the local reads said 98/99 and 102/103. Controls that pass at the pin leave new mode; here they went into author-written base functions (`TestUmaskUnchanged*`) and prechecks passed, but `test_patch_format` can flag that ([check playbook](references/check-playbook.md)). With `--no-2x2`, run `olympus.sh repeat <PIN> --image <img> --n 1` and read its `pin-new` row.
- **Read `testShBaseLog` and `testShNewLog` before calling a Verify Solution timeout a stall.** "test.sh base did not finish within 10 minutes, the time limit for each test.sh run" came from a test helper that started ptrace. It was re-fired once as a stall, and both runs were written off. Run `go test -timeout` well under 10 minutes, so a hang becomes a failing row. On 28 Dec 2026 the limit read 25 minutes for both modes together, and a healthy suite of 474 cases ran into it (Prefect #18715).
- **A harness defect that a free blind solver trips is a Trial QA finding: fix it before Trial QA.** Blind solver s3 tripped the probe guard by editing a C++ syscall test, while the user's Orion probe ran. Never push while a batch runs; once a batch has run, the push stales every rollout and waits for the user's word. The staged fix was withdrawn as hidden by the platform's reset of edited test files. Trial QA 1 failed on the same guard for a newly added `.cc` test, with all 8 runs graded correctly. A source-scanning guard parses the language and covers only where the toolchain compiles (Test Quality round 2 failed on an end-of-line comment).
- **Run the executed shadow panel on every pass and every blind solver.** After a prompt edit, move the first panel's judge A and C probes into `fp/panel/common/` under the new sentence id, and rename identifiers per candidate when folding. A probe that fails on the pin, the reference and the candidate alike is a WATCH ledger row, settled on the real system (`mq_open` at umask 077 here). Template: [`shadow-panel.js`](references/workflows/shadow-panel.js).
- **Prices read live on 8 Dec 2026: Vega 20 a run, so the 4 + 4 was 144 and a re-eval of the eight 43.2** (since 9 Dec: 4 Orion, 64, + 20 a Vega run only when Orion has no solve; re-eval 19.2 for 4 Orion). `olympus.sh tokens <ID>` prints the live prices. The quest refused direct reads without the CLI's version ("Update the Shipd CLI to 0.4.3"); `shipd-cli.mjs` now retries once with `cliVersion`. Balance deltas between fires are not this problem's spend; count each job's price.

See the [gVisor #13688 case](references/approved-gvisor-13688.md).

**Lessons from the approved Apicurio #7668 case (accepted 9 Dec 2026 at Orion 0/4, Vega 1/4).**
- **Run the Test Quality pre-mortem on every candidate `test.patch` before its push, and ship every candidate that survives it, whatever its severity label.** Test Quality named about one blocking gap a run: 12 runs, 8 FAIL, 12 of its 13 blocking findings asking for more tests, each failing round a Verify Solution plus a Test Quality run (33-54 minutes). The free pre-mortem ([`test-quality-premortem.js`](references/workflows/README.md#test-quality-premortemjs): one finder per lens, one skeptic per candidate) found 10 candidates in about 31 minutes, 9 of them real and grounded. The fix held as v9 left out two grounded candidates the finder rated low, and the next Test Quality run blocked on one of them (a planned `file-path` compared only by its last segment). Ship every candidate that is a real gap, grounded in a sentence, and passed in an actual run by the reference and every keeper (a skeptic's trace is not a run). A keeper is every current pass, Orion or Vega, that Trial QA has not ruled FAIL_FALSE_PASS and the local review has not proved wrong (the standing rule). Show each new assertion bites with a mutant of the reference or of a keeper. Such a candidate falls under author's chain rule (a finding of any severity that names a wrong implementation the suite accepts is a ledger row), not under its one-round cap on advisory suggestions, and it still passes the fairness filter: its sentence in the grid, every assertion walked, `fp/alt` green, and `clause-calibration.js` for a risky one.
- **Run it before the push; while a check runs, hold the next fix ready.** With nothing in flight, push once the pre-mortem reports, its candidates in the same upload. While a check runs on pushed bytes, run the pre-mortem on those bytes and keep the result as `fp/candidate/test.patch.vN`, outside `deliverables/`, already run on the reference and every keeper (the held-fallback rule of the Apicurio #10059 lessons). Push it only if that check fails, merged with the finding (v9 went up 7 minutes after the fail it answered), never over the running check; if Test Quality passes, the candidates stay in the ledger. v8 went up before the pre-mortem reported, on "Start the checks asap": when the user wants the checks started first, say that it is still running and let them choose. Every push is Step 2's ask-first unless the user pre-approved that class of push.
- **Under a parity prompt, replay each pre-mortem candidate on every archived graded patch before folding it in.** The replay measures what a candidate costs the next cohort. Ship the survivors as the bullet above says. When the next step is a fresh cohort aimed at Vega, a candidate that fails the near-miss Vegas but no keeper needs a decision, recorded with its reason: in now, or held as a proven reserve with its mutant. Treat every non-blocking note, from Trial QA or Test Quality, as a future blocker, and fold it into the next tests-only push when the reference passes it.

  gVisor #13450 had 28 Test Quality verdicts, 22 of them FAIL, one new family a round. The pre-mortems named round 7's and round 8's blockers ahead of time and rated round 11's likely blocking. Three candidates that failed both near-miss Vegas were held, and no reviewer asked for them. Trial QA's non-blocking race note became Test Quality round 15's blocker ([case](references/approved-gvisor-13450.md#1-test-quality-ran-28-verdicts-under-a-parity-prompt-one-new-family-a-round)).
- **Read an added assertion as monotone, a fixture change as not.** `olympus.sh replay <ID> <PIN> --all --base` predicted both re-evaluations run for run (Vega 4/4, then Vega 1/4; Orion 0/4 both times). A push that only adds cases or assertions on an unchanged fixture cannot turn a failing run into a pass, so Orion cannot rise; the passes at stake are the current ones, and each one not ruled or proved wrong stays green. A change to a fixture's setup or to the harness is not monotone (the 0/8 repair turned four failing runs into passes) and needs the full prediction. Prefer a fixture the hidden patch carries: a hidden test that extends an upstream test fixture (v8 extended `IcebergExperimentalFeaturesProfile`, which one graded patch had edited) overrides every setting the tests rest on, and `fp/hack/` gets a cheat that edits that fixture.
- **Expect Test Quality to ask for identifier identity on planning and listing APIs** (author unfair-fail item 12). On "every data and delete file is identified by its file-path" it blocked twice: only the `file:///` spelling was tested, not `file:/path`, and a planned `file-path` was compared only by its file name.
- **When a wrong pass cannot be killed through its finding's surface, prove that, then look for a second grounded handle, prompt frozen.** Trial QA struck one Vega pass for answering 406 with the warehouse unset, which the frozen image cannot test (`/warehouse` is absent and not writable). A differential fuzz (150 tables, 1406 plans) found no other planning difference from the reference. The handle that worked was `file:///` locations under a non-ASCII table name: Java's `Path.of(URI.create(loc))` throws "Bad escape" on unencoded non-ASCII in a `file:///` URI in any locale, while `new File(URI)` and `URI.getPath()` accept it, and the reference and the keeper planned it. The route is fair only for a run already ruled FAIL_FALSE_PASS or proved wrong, with a handle that is its own divergence from a sentence on an input the prompt covers and every correct design meets (author unfair-fail item 12), calibrated as a risky test, and with the replay keeping every other pass green. Choosing it over a clause and a fresh cohort, which ends the re-eval offer, is the user's call. The other two wrong passes keyed deletes by the raw Avro value, and an int-to-long promotion test killed both. Each kill opened a new axis, and Test Quality asked for the rest of it in the next three rounds (negative bounds after promotion; the `file:/` spelling and whole-path identity): cover the whole family of a new axis in the same push.
- **Report a keeper's own divergences; the user decides.** A review of the kept pass (`wf_0a07d10a-37d`, 11 agents) found two grounded divergences that no test could cover without failing the only solve. Run `shadow-panel.js` on each keeper, and report any such divergence before the re-eval or Trial QA as residual risk with its evidence. On the user's word, record the decision in `handoff.md` and pass the divergence to the pre-mortem as `avoid`. The user kept the pass here, and Trial QA round 2 raised neither.
- **A 0/8 in which every run fails the same tests is a fixture or harness fault until shown otherwise** (a row of the `2hld` table). All eight runs failed the same 25 tests on tables at explicit temp locations the prompt never mentions, while every agent read manifests only under the configured warehouse; a whole-file `pom.xml` digest and a stale assertion added to it. A tests-only repair (author test authoring step 6) kept the re-eval offer, and the replay's prediction landed exactly.
- **Settle a per-engagement check order with the user at the first repair.** The user's rule there (Task Prompt Quality a current PASS after every push) collided with the failing-first HOLD that `next` prints during a repair, and the session's permission guard refused the repair-order chain, so the board waited 6 h 26 min overnight for the user's click. Ask once whether Task Prompt Quality must run again after a push that leaves the description byte-identical to a fresh PASS, and pin the answer in `handoff.md`. A rerun of identical text is not free: there it drew a new content major. A changed description gets Task Prompt Quality before the sweep (Failing-first, below). Whenever the next step is the user's click (a check the user reserves, a re-eval, Trial QA), say so in the closing status block before going idle.
- **Rehearse Trial QA by the spec's rule families, executed.** The static rehearsal (one reviewer per pass) flagged the warehouse run but missed the int-to-long defect behind the other two wrong passes. On a spec-backed task, run `shadow-panel.js` on each pass with one lens per family (type and schema evolution, the default configuration, renames and locations, the response contract); an executed differential against the reference on generated states settled the warehouse run. Prove or clear a likely false positive this way before Trial QA; only a proven divergence gets a test, and over an unproven one report the odds and let the user decide.

See the [Apicurio #7668 case](references/approved-apicurio-7668.md).

**Lessons from the approved InvokeAI #7518 case (accepted 9 Dec 2026 at Orion 0/4, Vega 2/4).**
- **Read the pin before calling a test unfair.** Orion #3's grader ruled `FAIL_TEST_MISMATCH` with blame unfair, on the stored-token reads and the pinned install case, and the session first agreed about the install case. At the pin, `_single_hf_file_token` sends the entry matching the URL as the user gave it to the commit-pinned download, and the prompt's "all places that currently accept url_regex, including for models" and "url_regex is unchanged" carry that over. The fail was legitimate. The candidate the session built (install patterns widened to `/resolve/*`, plus a header-level fixture) left that run failing only a stored-token read and the IPv6 case, which the reference also failed under that fixture, and the session read it as a solve: Orion 2/4, over the cap. Never weaken a grounded test to clear a flag. The user contested the blocker from the run page with a 202-word note: the claim, the prompt clauses, the pin's code path, the failing log line, and the environment notes answered. `noEnvBlocker` passed at once. Trial QA round 2 upheld the contest and ruled the stored-token tests fair; `fair` then read "2 run(s) flagged task issues" (1, the contested run, before it) and passed on the re-eval's re-graded runs, with no second contest. Unlike Apicurio #10059, Trial QA's re-ruling did not clear `fair` in a round that FAILED; it cleared on the re-graded runs ([lesson 5](references/approved-invokeai-7518.md#5-read-the-pin-before-calling-a-test-unfair-the-contest-trial-qa-upheld)).
- **Run the survivor probe on every pass before the first Trial QA** (point 6). Round 2 struck two Vega passes as `FAIL_FALSE_PASS`: dot segments above the root, and a zero-padded port refused at load. The later probe, about 690 differential cases in four families in the replay image, caught both as controls and found Orion #4's refusal of an all-ASCII punycode host. Run before round 2, it would most likely have put all three tests in one push before any Trial QA and saved round 2 (30 tokens and its wait); the push, the re-certification and the re-eval would still have been needed. That is an inference, since the probe was written after round 2 named those corners ([lesson 6](references/approved-invokeai-7518.md#6-run-the-survivor-probe-before-the-first-trial-qa)).
- **Triage each divergence before adding a test.** Judges gave P(strike if probed), P(probed) and P(fair). The punycode refusal (0.60-0.65, 0.25-0.30, fair 0.72-0.75) got one test. Five divergences with expected strikes of 0.018-0.07 each were left and recorded in the handoff, since each test push stales every check; the user fired round 3 over them. Round 3 passed with 0 and 0 ([lesson 6](references/approved-invokeai-7518.md#6-run-the-survivor-probe-before-the-first-trial-qa)).
- **Repair Trial QA's false passes with one test per finding, built on its inputs, then replay every graded run.** v6 held the two finding tests alone; the one upload (v7) added only the triage's punycode test, with the description, solution and Dockerfile unchanged. In the platform image each new test failed only the run its finding named, and every correct pass stayed green. Push tests only, then report the re-eval for the user to fire: the eight runs compute to 43.2 against 144 for a fresh 4 + 4 (Orion 16, Vega 20, ratio 0.3), and the re-eval matched the replay run for run (new tests 12, 12, 13 and 55 of 56 on Orion; 56, 56, 55 and 55 on Vega; existing 169 of 169 on all eight) ([lesson 7](references/approved-invokeai-7518.md#7-trial-qas-false-passes-exact-tests-a-full-replay-a-re-eval-that-matched-run-for-run)).
- **Failing a wrong Orion pass is free when Vega solves and every Orion run is at 256K or more.** The shortest Orion run was 790K, so Orion 1/4 -> 0/4 changed no row and took that pass out of round 3's reach. Check the floor first. This widens the Apicurio #10059 line above by one case: within 1/4, a separator may also answer a pass the local review proves wrong on an input the prompt grounds, in the same upload as the other repairs and on the user's word ("Add the test" here). Never for a correct pass, never only to push Orion lower, and never aimed at the Vega count ([lesson 8](references/approved-invokeai-7518.md#8-failing-a-wrong-orion-pass-is-free-when-every-orion-run-is-long)).
- **Platform notes** ([lesson 9](references/approved-invokeai-7518.md#9-platform-and-harness-notes)):
  - After the tests-only push the CLI read `eligible=false, reason=no_runs`; the portal's Re-eval button worked (point 4).
  - From push v1 on, the CLI gate read NO-GO on prechecks (5/5 passing, some stale) and the Scope Gate (pass, `fresh=false`). The user fired the cohort, the re-eval and every Trial QA round, and submitted, with no precheck re-run; at submit the board read prechecks pass and the Scope Gate fresh, from a Scope Gate run the session did not fire. A stale-but-passing read is a line in the readiness report, not a spend. This qualifies point 1 ("the rollouts and submit want it fresh") and the "if `gate` asks" recapture of the one-clause route: recapture (`prechecks-run`, then `scopegate-run`, on the user's word) only when the platform refuses the user's launch with `Prechecks are stale - re-run them before running agents` or `The Scope Gate is stale - re-run it before running agents`.
  - Test Quality ended after 47 s with "Check could not complete. Please retry.", completed, with no verdict and not stale. The user pressed Retry in the portal and it passed with 0 and 0. The retry route is in the standing policy below. When the user reports a platform-wide outage, retry nothing until their word.
  - The shipd token expired mid-chain (09:36 UTC 8 Dec), and the chain printed "did not pass" for an unread board. A not-signed-in read is unknown: stop, tell the user, and never infer a verdict.
  - Map the portal name to the key before firing: Test Quality is `verifyFairness`, not `verifyTests`. A slip ran `verifyTests` and fired `verifyFlakiness` before Test Quality.
  - Two local blind solvers passed every test revision through v5, and the prechecks predicted Orion at about 183K-190K. Orion measured 790K-1.41M and solved 1 of 4, then 0 of 4. The first Orion run, which the user fires, is the measurement.
  - Trial QA round 1 aborted on the platform (an `InternalServerError` during the fourth pair of runs): back to `not_run`, `refunded: true`, 30 tokens returned, no verdict changed and the contest kept. Re-firing was the user's call.
  - The same refund on gVisor #5270: round 1 (fired 11:01Z) ended `state=not_run`, `refunded: true`, `refundedCharge.tokens` 30 and no `resultSummary`. `trialqa-verdict` printed `NOT_RUN`, and the watcher exited as if nothing had been fired. `trialqa-verdict` and `trialqa-wait` now print `TRIAL QA: REFUNDED - the last request ended without a verdict (refunded: true, 30 tokens returned) ...` for a `not_run` record with `refunded: true`, and exit 4. A watcher treats it as an ended request, not as one never fired: report it in that turn with the refunded amount, and leave re-firing to the user (there they re-fired at about 12:05Z).

See the [InvokeAI #7518 case](references/approved-invokeai-7518.md).

**Lessons from the approved gVisor #5270 case (9 Dec 2026, Trial QA passed on round 3 at Orion 0/4, Vega 1/4).** Each
lives where it is needed: finish the shadow panel before Trial QA (the "Finish the shadow panel" paragraph below); the fast path after a FAILED Trial QA
whose blockers are wrong passes (point 7); the grader's named verifier defects on the first probe and a `test.sh` guard
that rejects a repository idiom (point 4's probe step and Step 4's decision table); base failures from deleted pinned
exported API (the gVisor #3525 lessons above); the refunded round (the InvokeAI #7518 platform notes above); the
re-eval's scope ([The re-eval](#the-re-eval--the-portals-re-eval-n-button-driven)); the stop after one
`too_prescriptive` fail ([descriptionQuality](#descriptionquality--two-blocking-gates-hide-behind-a-positive-summary-line));
the probe families ([fp-panel.md](references/fp-panel.md#the-shadow-panel-three-judges-per-passing-patch)) and the
discriminator rule ([Closing an OPEN row](references/fp-panel.md#closing-an-open-row)). See the
[gVisor #5270 case](references/approved-gvisor-5270.md).

**Lessons from the approved gVisor #2746 case (11 Dec 2026, Trial QA passed on round 2 at Orion 1/4; the solve ran 3,183,195 tokens).** Each lives where it is needed: a `FAIL_TEST_BROKEN` from your own guard is fixed by a tests-only push and a re-eval before the first Trial QA, contests are moot when that push is coming, and each contest note names its run and is read back (the contest bullet of the Apicurio #10059 lessons above); fold Trial QA coverage notes into a push that is going up anyway, and never push while the review of those bytes runs (point 7's advisory sentence); one dispatcher at a time, and wait loops that retry on transport errors (the freshness paragraph near the top); measured literal cases after a zero-pass cohort (the freeze-the-prompt bullet above); the guard's whole class and the blank `unsafe` import (Step 4's decision table and [author](../author/SKILL.md)). Trial QA cost 20 for 4 graded runs in both rounds. See the [gVisor #2746 case](references/approved-gvisor-2746.md).

**Lessons from the approved gVisor #13450 case (16 Dec 2026, accepted as final at Orion 0/4, Vega 1/3 after a tests-only repair and a re-eval; the solve ran 625K tokens).** Each lives where it is needed:
- replay every pre-mortem candidate on every archived patch, fold the zero-cost ones, and treat non-blocking notes as future blockers (the parity bullet after the Apicurio #7668 pre-mortem lessons);
- when Vega must carry the solve, hint what the Vegas missed, and nothing that would let Orion past its cap (the `2hld` hint paragraph);
- `run-one` holds Task Prompt Quality under another active target (the check-plan paragraph);
- start a check driver only after a verified push ("A push");
- a 411-word prompt was accepted, but no precheck verdict on it is recorded (the word-count bullet).

The authoring side is in [author](../author/SKILL.md) and the [gVisor recipe](../author/references/gvisor.md): the write-path matrix, read-only fds, race tests, the probe guard's scope, and black-box base tests. See the [gVisor #13450 case](references/approved-gvisor-13450.md).

**Lessons from the approved gVisor #3828 case (19 Dec 2026, Trial QA passed on round 3 at Orion 1/4; the solve ran 1,734,296 tokens).** One Orion cohort, then three re-evals of the same four patches, each matching the image replay run for run. Each lesson lives where it is needed:
- **A pinned base test that reads a test-only accessor the prompt makes wrong** (`TestConnectICMPError` read `LastErrorLocked()`, whose copy of the error the prompt's "reported once" forbids): edit only that read, in base mode, by byte match in `test.sh`, and leave every other assertion standing. The one correct design then passed while the same test's other assertions kept three Orion runs failing, ruled `FAIL_VERIFIED` in all three rounds ([case, section 1](references/approved-gvisor-3828.md#1-one-pinned-base-test-separated-the-cohort-and-a-base-mode-edit-made-the-one-correct-design-pass)).
- **When Linux versions disagree, accept both and say why.** Round 1 struck the only Orion pass for returning EPIPE (Linux 6.6 and later) where older Linux returns ECONNABORTED. The repair test accepted either, with the version in the assertion message and the kernel line in the reference comment, and rounds 2 and 3 ruled the same pass `PASS_VERIFIED`. Only-ECONNABORTED would have left Orion at 0/4 with no local solver passing ([case, section 2](references/approved-gvisor-3828.md#2-trial-qa-round-1-read-the-reference-two-concurrency-defects-and-epipe-against-econnaborted)).
- **A reference defect is a solution-only push**: prompt, tests and Dockerfile byte-identical keep the re-eval offer and the pass rate by construction; the push stales Verify Solution, Verify Flakiness, Solution Quality, Reward Hacking and Test Quality, not Task Prompt Quality or Verify Tests ([case, section 3](references/approved-gvisor-3828.md#3-trial-qa-round-2-a-stale-wakeup-in-the-reference-fixed-by-solution-only)).
- **Implement a Test Quality finding in the form Linux agrees with**, not its literal wording, and prove it with a mutant of the finding's design; decline a non-blocking note whose fix contradicts Linux or needs a setup no real caller produces. Round 3 passed with both declined ([case, section 4](references/approved-gvisor-3828.md#4-test-quality-follow-linux-where-the-findings-literal-fix-does-not)).
- **The fourth check before Trial QA** (the paragraph after the InvokeAI #10056 checks).
- **A chained check driver stops when a check is already running**; the user may have fired it ([case, section 7](references/approved-gvisor-3828.md#7-tooling-and-process-notes)).

The authoring side (the sentry harness on #2746's fake platform, the Phrasly pass on record) is in [author](../author/SKILL.md), [cheats.md](../author/cheats.md) and the [gVisor recipe](../author/references/gvisor.md). See the [gVisor #3828 case](references/approved-gvisor-3828.md).

**Lessons from the approved Apicurio #5297 case (16 Dec 2026, Trial QA passed on round 3 after a re-eval at Orion 1/4; the solve ran 1.11M).**
- **When the bar needs one of two verified passes to fail, look in the existing handlers the feature rewrote.** Read
  each pass's diff for changed answers from endpoints that predate the task, not only its feature code. There,
  Orion #4 had rewritten the Confluent `DELETE /config/{subject}`: with a branch level as the configured default and
  no subject level, the pin, the reference and the other runs answer 404 `error_code` 40408, and #4 answered 200
  with a level read off the branch default, which the prompt says a Confluent read must refuse. One test asserting
  both answers a correct design may give (an error, or 200 with `NONE`), paired with a working DELETE, failed #4
  alone. Test Quality raised nothing on it, and Trial QA verified the fail. Check every candidate against the
  repository's documented contract first: #4's other change, recording the group on a first version created with
  its artifact, matched the docs, so a test pinning the pin's behaviour would have asserted a bug.
- **Regression guards green at the pin go into the pin's own base classes.** Trial QA's round-2 finding and five
  Test Quality findings asked for unchanged behaviour ("as the unchanged code does"). They went in as new methods of
  `CompatibilityGroupRuleTest` and `ConfluentCompatibilityConfigTest`, already in the `base` list, with the `test.sh`
  counts raised (base 41 to 47). The prechecks warned (`base_new_mode_support`), they did not fail; the re-eval
  failed #1 on two of those cases. ([author](../author/SKILL.md#non-regression-sentences-and-the-existing-tests-in-base))
- **When the feature rewrites an existing method, Test Quality walks its unchanged behaviours one per run.** Four
  runs (48 tokens) went to the comparison set's version states and Confluent config bodies and validation, one gap a
  round. Cover the grid in one push: every state x grouping x plain level, and every endpoint x {valid, unknown,
  absent} x body on each API version that delegates.
- **A hint clause is a switch when it points at the answer** (a rule that only settles a question acts more gently: the Apicurio #4111 lessons below). No hint: 0/6 runs handled the store's case-insensitive branch ids. One clause
  ("whichever existing branches the database would actually add it to"): 4/4 did, and the SUNSET traps set the rate
  (2 verified, 1 false of 4). Measure a clause on a cohort.
- **Probe the real classes on every saved patch before the tests-only push.** The candidate's own base classes and
  separating tests on the pin, the reference and all four patches predicted all four re-eval grades. A chain reads
  an empty `STEPS` line as no verdict, and a push gate keys on "all 4 fields byte-identical". See the
  [Apicurio #5297 case](references/approved-apicurio-5297.md).

**Lessons from the Apicurio #4111 case (24 Dec 2026, Trial QA passed on round 2 with no findings at Orion 1/4; the solve ran 790K).**
- **A hint can answer a question without raising it.** Before writing one, read the trajectories for which model asked
  itself the question. There, both Vegas had asked whether an empty default group still counts and chose wrong; no Orion
  had asked. Naming a command (`acr group`) sent every solver to its source: Orion went from 0/4 to 4/4. A rule with
  "when, and only when" in it helped only a solver that already had the question: Vega went from 0/2 to 2/2, and Orion
  solved 1 of 8. Name a file or a command only when every model should pass.
- **After a prompt change, one Orion first, and stop at the second solve.** The 4/4 cohort was fired as four at once on a
  forecast of 30 to 40 percent. A local stand-in for Orion did not predict it either: with the "only when" idea it
  passed 3 of 3, and Orion solved 1 of 8.
- **When every pass is the same design, skip the tests-only round.** Four patches that agree on every reading can only
  re-grade as 4/4 or 0/4, and 0/4 helps only if a Vega can pass the new test. Otherwise change the wording and buy a
  fresh cohort.
- **When a Trial QA finding strikes every pass you have, narrow the contract in the prompt.** A re-evaluation then has no
  pass to keep, so a fresh cohort is needed anyway. Two clauses a reporter would say ("give or take a second"; "We don't
  use MySQL or SQL Server, so support for those can wait") took both struck inputs out. They are plain facts, as the
  gVisor #1967 lessons ask. If one correct pass survives, add the tests and keep the re-evaluation instead.
- **Run the survivor probe on Vega passes too, at the shortest setting and on a store that ignores case.** It was
  skipped, and Trial QA struck both passes on exactly those inputs. The later Orion pass was probed before the round, and
  the round had no findings.
- **Start Reward Hacking while Verify Flakiness runs**, once the first four checks have passed. Flakiness takes about an
  hour and the two do not wait for each other.
- **A stale Scope Gate blocks submit after everything else is green**, and only the draft's author can run it. See step 8.

See the [Apicurio #4111 case](references/approved-apicurio-4111.md) and the [Apicurio recipe](../author/references/apicurio.md).

**Lessons from the Nushell #17282 case (24 Dec 2026, Trial QA passed on round 2 with no findings at Orion 0/5, Vega 1/2).**
- **Trial QA compares a pass with the reference, so neither it nor your own comparison sees a bug they share.** The
  passing Vega had the same register bug as the reference. Reference against that Vega: 0 differences in 100 generated
  programs. Reference against six other agent builds: it stood alone on about 30 percent. Before Trial QA, compare every
  pass and the reference with at least three builds that were written separately, failed runs included. The pin without the
  new feature is one more judge.
- **Scan the reference for mutants before the first upload when the scan is quick, and again at the gate.** The bug was in
  the first build. Four Solution Quality runs and 378 hand-written lines missed it, and the first scan ran after 104 tokens
  of agent runs had been started. An incremental scan takes 20 minutes there. The standing order for the long `mutscan`
  is unchanged.
- **A survivor can be more correct than the reference.** Run it beside the reference before you call it equivalent or
  write a test against it.
- **Choose a hint from a table of runs against missed rules, by model.** Hint the rule that stops Vega and that no Orion
  needs. Two other rules, each missed by most Orions, were left alone. One sentence took that rule's misses from three of
  six runs to none of seven, Vega from 0/2 to 1/2, and left Orion at zero.
- **Test a hint on the saved patches by removing every row of the rule, not only the row that failed.** A test stops at its
  first failing row. The first draft of that hint named one of three places and would not have been enough.
- **When Orion is unlikely to solve it, two Vega can run beside the four Orion.** The user did that, and it saved about an
  hour and a half.
- **State a forecast about Trial QA as a guess.** This drive said that a known shared bug would probably be struck, and it was
  not. Report the defect, the repair and its price, and let the user decide. Do not take the outcome as permission: known
  differences cost Trial QA rounds on gVisor #1967 and Apicurio #4111.

See the [Nushell #17282 case](references/approved-nushell-17282.md) and the [Nushell recipe](../author/references/nushell.md).

**Lessons from the Nushell #13632 case (25 Dec 2026, Trial QA passed on round 3 with no findings at Orion 0/4, Vega 1/1).**
- **Turn a failed Trial QA into a separator.** Run the example of every finding on every saved patch, failed runs and local
  solvers included, and make a table by model. The rule that every Orion misses and every Vega gets right is the one to
  test, and it stays out of the prompt. The rule that stops the Vegas goes into the prompt or out of scope. Here one table
  took Orion from 2/4 to 0/4 and kept the Vega pass, with a test that Trial QA itself had asked for.
- **An old miss rate belongs to the old prompt.** One unnamed trap held eight of eight Orions. After a rewording for the
  Vegas it held one of the next four, and Orion went to 2/4. The forecast had still used the old rate. After any prompt
  change, call Orion's rate unknown, and look for a second separator before the next cohort.
- **Local blind solvers forecast Vega, not Orion.** Four of four passed locally before a cohort at Orion 2/4 and again
  before the one at Orion 0/4. Use them to choose between wordings of a hint: three texts were compared for no tokens.
  "All local solvers pass" is a reason to tell the user, not proof that Orion will pass.
- **Give the user every known difference of a pass before Trial QA, with the price.** One was left out as too small, and
  round 1 struck the pass for it. Include kinds of input that your comparison never tried, and say that you did not try them.
- **When every pass has a verified mistake, the re-evaluation is over.** Say so at once and go to the prompt.
- **An upload needs a proof of those exact files.** Build both patches, run reference and pin, count the words, write a
  hash, and let the upload script refuse anything else. Before that, a test file that did not compile went up once, and a
  prompt of 401 words cost one Task Prompt Quality run.

See the [Nushell #13632 case](references/approved-nushell-13632.md) and [section 8 of the recipe](../author/references/nushell.md#8-features-that-change-what-commands-do-with-values).

**Lessons from the gVisor #13176 case (26 Dec 2026, accepted; Trial QA passed on round 1 with no findings at Orion 0/4, Vega 1/3).**
- **A failed cohort still measures the hint.** Count how often each run raised the rule in its own words with
  [`scripts/raised.py`](scripts/raised.py), helper agents included. The counts per Vega were 2 to 5 on three prompts
  without a solve, which is background, and 14, 66 and 105 on the prompt that gave the pass. Run the pattern on a rule
  the runs did handle as well, because Orions report little of their reasoning.
- **After each failed Vega, count before you buy the next.** It never raised the question: the text has to change, and
  three more Vegas on it only cost 60 tokens. It raised the question and dropped it: one more is a fair purchase, and
  the step where it dropped the rule says what the prompt still lacks.
- **Build the hint from what each Vega pictured.** For each failed run note the case it thought of and what that case
  lacked. Put only the missing facts into the story. Four Vegas had pictured four harmless cases, the three missing facts
  went in, and every later Vega reached the question. Orion stayed at 0 of 4.
- **When every run fails the same rule and nothing else, skip the re-evaluation.** Replay the patches once to confirm it.
  Dropping the rule passes them all, Orions included, and keeping it passes none.
- **When several cohorts had no solve, buy Vegas first.** The bar still needs four Orions, but they cost 64 and answer a
  different question. The third cohort here bought four of them and learned nothing new. In the last cohort two of the
  four waited for the Vega pass. If the danger is that Orion solves too much, the older rule stands: one Orion first.
- **Read the prompt's own limits when a run knew the rule and left it out.** One Vega did so because the text said that
  nothing else about pidfds should change.
- **A `WATCH` that the new wording covers is no longer a `WATCH`.** A hint such as "match Linux rather than the rest of
  gVisor" widens the task. Go through the list of known differences again with the new sentence before the upload.

See the [gVisor #13176 case](references/approved-gvisor-13176.md) and the [gVisor recipe](../author/references/gvisor.md).

**Lessons from the xonsh #4020 case (26 Dec 2026, accepted; Trial QA passed on round 3 with no findings at Orion 0/4, Vega 1/4).**
- **Before the first agent run, fill in [the WATCH table](../author/SKILL.md#the-watch-table) and sweep the joins.** Both
  failed Trial QA rounds came from cases that the pin itself could answer, one in a second and one in 15 seconds. Together
  they cost about half of the drive's 625 tokens.
- **Choose what the new prompt says from one table of missed rules by model.** Almost everybody misses it and the story
  never reaches it: rule it out as a plain fact. Vega alone misses it: one sentence with the fact. Orion misses it, alone or
  with Vega: leave it out and write in the handoff that this is deliberate. The next cohort gave Orion 0/4 and Vega 1/4.
- **A hint lifts the rule it names, not the rate that you add up from it.** All four new Vegas got the hinted rule right, and
  two failed another rule that no earlier Vega had missed. The forecast was 3 of 4. Promise one pass, not three.
- **Test each new finding on the saved Orions first.** The trailing `;` that failed Trial QA round 1 was what no Orion had
  handled. Without it Orion would have passed 2 of 4 and then 3 of 4. A finding can be the separator you were missing.
- **After a wrong pass, ask whether the other pass has the same bug.** Trial QA's text on the verified pass already said that
  it handles the form feed. So one test removed the wrong pass, kept the good one, and a re-evaluation was enough.
- **A re-evaluation gives the only pass one try.** Run that patch about a dozen times in the image, several at once, before
  the upload. If the platform's run stops with "stopped on our side and was not charged", it can be started again.
- **Do not buy a re-evaluation for a known zero.** The local replay said 0 of 6, and 29 tokens confirmed it.
- **Checks can be started from the page while a script runs.** Read the board before each paid step. Three checks, the
  prechecks and the Scope Gate had already been started elsewhere, and reading first avoided paying twice.

**Lessons from the Nushell #16358 case (27 Dec 2026, accepted; Trial QA passed on round 2 with no findings at Orion 0/4, Vega 1/1).**
- **First cohort Orion 4/4: ask which rule a Vega needs, not which test an Orion can lose.** Ten hours went into bringing
  one Orion back. Stating the rules that only the Vegas missed took under eight and gave the pass.
- **Never loosen a test that a reviewer asked for.** If the user asks, tell them: Test Quality let it by, the closest Orion
  passed, and Trial QA struck the pass.
- **Look for the separator just outside an exception in the text**, and have two rules that hold Orion. The one that had held
  seven of seven held three of four on the new text.
- **Bring the reference to the solvers before the runs.** Where the text is silent and they do what the program does today,
  change the reference. The passing Vega then gave the same answer on all 6,213 calls.
- **Send [blind reviewers](../author/scripts/blind-review.sh) before each paid Solution Quality or Test Quality run.**

See the [Nushell #16358 case](references/approved-nushell-16358.md).

**Lessons from the pixi #5406 case (27 Dec 2026, accepted; Trial QA passed on round 2 with no blocking finding at Orion 0/4, Vega 3/3).**
- **A cohort at Orion 4/4 can be a gap in the tests and not an easy task.** All six passes of the second cohort were wrong, and
  Trial QA said so for 30 tokens. [`compare_builds.py`](../author/scripts/compare_builds.py) says so for nothing: every solution
  against the pin and the reference on some thousand inputs. Do it as soon as a cohort lands, and before the user starts Trial QA.
- **Let the table of rules by model write the next prompt.** Missed by Vega alone: one fact. Missed by almost everybody, or
  wrong at the pin: rule it out. Missed by Orion alone: test it, say nothing, and note it in the handoff.
- **Rule a re-evaluation in or out by replay.** The tests that Trial QA had asked for failed 7 of 7 saved solutions, so the
  answer was no after an hour and without a token.
- **After a failed Trial QA, hold the 12-token checks until three local Vegas are graded.** They agreed on the one row that was
  still wrong. Taking that row out of the text needs no new local run, because it only removes work.
- **Tell the user the odds before Trial QA, by name.** Which pass is clean, which one is at risk and on what input, and what a
  strike would cost. If the prompt stays, a tests-only row and a re-evaluation keep the clean passes.
- **"Draft" does not mean that nobody submitted.** After the click the status stays `draft` while Shipd rebuilds and grades the
  image once more. Read `submitVerification` in `shipd problems view <ID> --json` before you record an acceptance.

See the [pixi #5406 case](references/approved-pixi-5406.md) and the [pixi recipe](../author/references/pixi.md).

**Lessons from the Redocly #970 case (27 Dec 2026, accepted; Trial QA passed on round 6 with no blocking finding at Orion 0/4, Vega 2/4).**
- **Two strikes on the same sentence mean that the sentence promises too much.** Five rounds failed, four of them on another
  corner of "identical to bundling once for each entry in turn". After the second one, stop repairing corners. List every
  command, option and odd input that the sentence covers, and rule out what you do not want to test, in one edit.
- **Never drop a test that Trial QA has called fair, also when the user wants the re-evaluation.** Three were dropped to save
  Orion #1. Test Quality passed, the run passed, Trial QA struck it and named the three tests: 64 tokens. Say the odds and
  offer the smaller scope in the same message. Nushell #16358 had shown it before.
- **A re-evaluation is worth its price only when one saved run is right on everything Trial QA has named so far.** Replay all
  its findings on all saved runs first. When none is left, say so at once and move the scope.
- **Forecast a pass rate from every saved solution.** The last seven Vegas were 7 of 7, all eighteen 12 of 18 on the rule that
  mattered, and the next four gave 2 of 4. Quote the larger number.
- **A hint that three local solvers obey can reach one of three Vegas.** Read in the failed runs how they understood it. When a
  hint helps fewer than half, take the behaviour out of scope.
- **Before a scope cut, count what the saved Orions read of the part that goes.** The length is about 0.32K tokens for each
  1,000 characters read and written. A cut to one command brought two Orions down to 240K, under the bar for good.
- **Never upload over a green or nearly green board without the user's word,** however good the edit is. They may be about to
  start the runs, or have started checks themselves. Keep it in `handoff/` and offer it. A tests-only gap can be closed after
  the runs, because the re-evaluation stays open.
- **Uploading judged bytes again brings their verdicts back,** and with the prompt its runs and the re-evaluation offer. Only a
  check that has judged other bytes in between has to run again. So a wrong upload is undone in minutes: put the old files
  back first and explain afterwards.
- **One pass is enough.** Each further Vega pass is one more run that Trial QA can strike. Compare it with the pin before the
  user pays for the round.

See the [Redocly #970 case](references/approved-redocly-970.md) and the [Redocly recipe](../author/references/redocly.md).

**Lessons from the pixi #6756 case (28 Dec 2026, accepted; Trial QA passed on round 1 with no blocking finding at Orion 0/4, Vega 2/3).**
- **"0/4" with every hidden test green is a different result from "0/4".** Read the test log of each failed run first. All five
  Orions passed 35 of 35 and broke the build of an existing test by renaming a private module. Say it to the user in those words,
  with the two ways it can go: Trial QA has ruled such breaks fair each time (gVisor #3525, gVisor #5270, here), and an Orion that
  keeps the name solves the task. Check that the reference and one independent solver keep the name, because that is what the
  ruling rests on.
- **Grade saved and local solutions with [`graded-tree.sh`](../author/scripts/graded-tree.sh),** in `base` and in `new`. It puts back
  the test files that Shipd puts back. Tried on one Orion and one Vega, it gave the official results with the same compile error.
- **An early Orion pays for itself only when its answer decides the next step.** If it solves the task, settle the difficulty
  before the next paid check. Two checks of 12 tokens ran on files that were about to change.
- **A run that Shipd ends itself is no run.** `fault: infra` with a refund gives no length and no grade, and it stands outside every
  pool. The same holds for a run without a verdict. Say so, and start it again only within the user's word.
- **With three failed Orions in hand, start the missing Orion and the first Vegas together.** The cap can no longer break. Only a
  run under 256K can still end the version.
- **Before you fire a check, read the board again, also inside a chain.** Two checks had been started by somebody else while a chain
  was waiting for the Scope Gate, and it would have paid for both a second time. A chain follows a running check and keeps a fresh
  pass. While Test Quality is the failing check, the spending guard wants it before Verify Tests.
- **Send one reviewer with the compiled programs over the passes and the reference before Trial QA.** Half an hour found the one gap
  that all solutions share. A gap that every solution has, on a point the text leaves open, is written down and not tested.
- **Do not repair what Trial QA has not named once the runs are in.** Write the known gaps into `handoff.md`, tell the user, and
  leave the files alone.

See the [pixi #6756 case](references/approved-pixi-6756.md) and the [pixi recipe](../author/references/pixi.md).

**Lessons from the pixi #4569 case (28 Dec 2026, accepted ten hours after its draft; Trial QA passed on round 1 with no finding at Orion 0/4, Vega 2/3).**
- **With the user's word for one early Orion, run it after step 1 and before Solution Quality and Test Quality.** Upload nothing
  while it runs. Then spend an hour on its solution, solved or not. Here it had solved the task, and the fault in its solution
  became the test that failed all four Orions. Solution Quality, Test Quality and Reward Hacking then ran once each and passed.
- **An early solve is not yet an easy task.** Before you report it as one, run the solution beside the pin on stored state that
  meets a change: a lock file, a cache or a saved row, with a newer version of the same thing. New inputs alone found nothing in
  500 cases ([how](../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails), items 55 to 57).
- **Grade a check's suggestion before you use it.** Solution Quality passed the reference and advised to map records back by URL.
  All four Orions had done that, and it is what failed them. A note that does not block, on a green board, is written down with
  the reason and left alone.
- **`reeval` saying `no_sources` is not the last word.** The user was told that the stale Orion could not be graded again, and the
  page graded it a few minutes later. When the board lists stale graded runs, name the Re-eval preview on the page first. The same
  start added three fresh runs, all with one batch tag, so count the re-graded run among the four.
- **After a tests-only upload, prechecks and Scope Gate stay current,** and `prechecks-run --force` refuses a repeat. Report when
  they ran. Task Prompt Quality and the image stay as well. Everything else is stale.
- **Grade the correct blind solutions again on the final tests before any paid run.** Two minutes, and it is the proof that the
  newest test is fair.
- **When one test holds every Orion, say so to the user before Trial QA,** with the grader's own fairness fields
  (`was_mentioned_in_description`, `was_inferable_from_codebase_excluding_tests`). Trial QA verified all four fails here.
- **A draft can already be submitted.** The status stays `draft` while Shipd builds and grades the delivery. Read
  `submitVerification` in `problems view --json` before you say that something is not submitted. It took 23 minutes.

See the [pixi #4569 case](references/approved-pixi-4569.md) and the [pixi recipe](../author/references/pixi.md).

**Lessons from the Prefect #18715 case (28 Dec 2026, accepted at Orion 0/5, Vega 1/4 after 100 hours and about 1,300 tokens).**
- **Two paid findings from one table mean: stop paying and generate the table.** After the second Test Quality fail that names a
  state, an ending or an input of the same kind, write the generator for all of them and run it on the reference and on a second
  design before the next upload. Here six fails came one after the other, each with a repair, an upload and about two hours
  ([item 59](../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails)).
- **"Ready for agent runs" means a green board and no open row in the WATCH table.** Say the open rows to the user before they start
  anything. On 27 Dec the board was green, a known gap was not mentioned, and eight runs and a Trial QA round (174 tokens) ended
  with five struck passes.
- **Run the Test Quality pre-mortem before the first cohort, not only before a repair.** It is free. In its first round it proposed
  the test that later failed all five final Orions.
- **For a chain of checks use `qc-watch start --detach`.** It has the user's order, follows running jobs, keeps fresh passes and
  outlives the shell. Chains written by hand here were ended about eight times by the two-hour limit on a background command. One of
  them passed on only the lines with "STARTED", so a refusal by `scopegate-run` stayed hidden, and it then printed that
  morning's verdict as if it were new. Any script that starts something prints the refusal, and any that reports a verdict prints its date.
- **The Scope Gate comes last.** `scopegate-run` refuses a refresh until all seven checks are fresh passes. So promise it for after
  Verify Flakiness, which took 95 to 150 minutes here, and not beside it.
- **A Trial QA fail on the reference or on a helper costs no run.** When the report verifies the grades, leave the prompt and the
  Dockerfile alone, upload tests and solution together, replay every graded run, check in order, then the Reval. It took under seven
  hours from the fail to accepted. A run whose evaluator had crashed was graded in the same Reval and counted.
- **Before the user pays for a Reval, give them the expected result and what the only pass still gets wrong.**

See the [Prefect #18715 case](references/approved-prefect-18715.md) and the [Prefect recipe](../author/references/prefect.md).

**Lessons from the Miller #1188 case (29 Dec 2026, accepted at Orion 0/4, Vega 1/1 after 28 hours and about 505 tokens).**
- **Before anyone pays for a cohort or a Reval, forecast it from the saved solutions, once for each text you could go with.** Lay
  the tests of each version over every saved patch. With the prompt unchanged 0 of 7 would have passed, so the Reval that the user
  had asked to keep alive could only return zero. With four rare cases ruled out it was Vega 3 of 3 and Orion 0 of 4, and the new
  cohort read 1 of 1 and 0 of 4. Give the user both numbers and both prices, and say which one you would take.
- **A failed Trial QA is measured first and repaired second.** Run every finding on the pin, the reference and all saved solutions,
  and put the answers into one table. Here that took ten minutes. It showed which findings were faults of the reference, which test was
  unfair, and that no saved run could pass any honest version of the old text.
- **Before the user starts agents, read them the open rows of the WATCH table by name.** The board was green, the message said that no
  real gap had been found, and three rows were open. Two of them struck the only pass
  ([item 64](../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails)).
- **Before the first Solution Quality run: the line scan, the cost check and the comparison with the clean random set** (items 66 and 67
  and the [Miller harness](../author/references/miller.md#1-the-harness)). All three are free and take half an hour. Eight Solution
  Quality and six Test Quality runs, half of them fails, came from doing them one finding at a time.
- **Run all three again after a repair.** Two of the four Solution Quality fails were in code written for an earlier finding.
- **A chain stops on the push itself.** `push | tail && chain` reads the exit code of `tail`. The push had been refused (405 words, the
  limit is 400), and the chain then reported "fresh pass kept" for all seven checks of the old files. Use `set -o pipefail`, and print
  the hash that a verdict is about.
- **After a scope change ask for one Vega with the four Orions, not three.** One solve is enough, and every further pass is one more
  that Trial QA can strike.
- **A length warning on placeholders is a guess.** It said 198K. Thirteen runs took 287K to 447K.

See the [Miller #1188 case](references/approved-miller-1188.md) and the [Miller recipe](../author/references/miller.md).

**Lessons from the pixi #3835 case (29 Dec 2026, accepted at Orion 0/4, Vega 3/4 after 29 hours and about 620 tokens; Trial QA passed on round 3 with no finding).**
- **Before you call a board ready for agent runs, go through [the short gate](../author/SKILL.md#the-short-gate-before-any-paid-agent-run-30-dec-2026).** Seven
  local lines. The two that were skipped here cost about 340 of the 620 tokens.
- **Finish the local review of every pass before Trial QA is started, and say so to the user together with the pass.** Compare each
  passing solution with the reference and with the pin, in what it does and not only in what it prints. The first four Vega
  passes there had one visible difference each, and Trial QA struck all four. The three passes it verified had none in 22 cached
  tasks and in every way that the command can end. So one difference on something the prompt covers means: a test first, a Reval,
  then Trial QA. Do not put a percentage on it. "About 10 percent" was the blocking finding.
- **After every repair of the reference run [`repair-check.sh`](../author/scripts/repair-check.sh).** One repair without a row cost
  about 270 tokens there ([item 70](../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails)).
- **Settle the prompt before a Reval.** A Reval keeps long Orion runs alive for tests that changed, and a new prompt throws them away.
  The first Reval (7 runs, 34 tokens) gave 0 of 7 as the replay had said, and an hour later the prompt had to change. When no saved
  run passes the repaired tests, first ask whether anybody can: three blind solvers on the live prompt cost nothing. There it was 0
  of 3, after 0 of 5. That means a few more words in the prompt, and neither a Reval nor another Vega (20 tokens, the same fail).
- **When the prompt has to stay, a Reval comes before the next Vega.** The second one (5 runs, 24 tokens) kept four Orions worth 64,
  and three new Vegas then passed 3 of 3. A new run first would have ended the offer.
- **A prompt that has passed can be changed inside its code examples.** Both later versions changed nothing outside them, and
  both passed Task Prompt Quality on the first roll ([playbook](references/check-playbook.md)).
- **An early Orion that passes is the best test author.** This is the second such case (pixi #4569 was the first): it solved
  everything, one difference from the pin was found in it within the hour, and that row failed all eight Orions and no Vega.
- **After a failed Test Quality run the spending guard wants Solution Quality, then Test Quality, then the rest.** Put the chain in
  that order when the prompt changes too, because Solution Quality is stale then.

See the [pixi #3835 case](references/approved-pixi-3835.md) and the [pixi recipe](../author/references/pixi.md).

**Lessons from the gVisor #1095 case (29 Dec 2026, accepted at Orion 0/5, Vega 2/4 after 51 hours and about 610 tokens).**
- **All four findings of the three failed Trial QA rounds stood in our notes,** one of them read out of a pass and not told to the user
  before they paid for its re-evaluation. That is line 5 of [the short gate](../author/SKILL.md#the-short-gate-before-any-paid-agent-run-30-dec-2026). Go through it before each Trial QA as
  well, and leave no line open with "the user left it out" ([table](references/approved-gvisor-1095.md#every-finding-was-already-in-the-notes)).
- **A claim that Trial QA rejects against a run can come back against the reference.** Round 1 rejected the claim about deferred
  connections, a finished repair was withdrawn for it, and round 2 filed the same claim as CRITICAL. When Linux gives the other
  answer, repair the reference whatever the ruling on the run was.
- **Orion over the cap: a Trial QA round can find the separator.** At Orion 4/4 it struck all four passes for 30 tokens and named the
  value that later held all ten Orions. On [pixi #5406](references/approved-pixi-5406.md) it struck six. First fill in the
  [table of item 75](../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails), which finds the same for nothing.
- **When only Vega misses a rule, one plain fact is enough.** Vega took the values at the wrong moment in 4 of 4 solutions, and in
  none after one sentence that says when the servers change their options. The same sentence ruled out a case that nobody had
  solved. It was folded into the passed text by hand and passed at once.
- **Local solvers tell you whether a hint is understood, not how many will pass.** Three of three followed it and none passed. The
  platform's Vegas passed 3 of 3 graded. Say "the hint works" and leave the rate open.
- **Contest a lone `FAIL_UNDOCUMENTED_REQUIREMENT` with the sibling runs.** Three evaluators had blamed the solver for the same single
  test. The [note](references/approved-gvisor-1095.md#the-contest) cleared `noEnvBlocker` at once, and Trial QA ruled FAIL_VERIFIED, as for
  all three on gVisor #1967.
- **A run can be `completed` without a verdict and stay so.** Its evaluation was lost and the tokens came back: 8 of 30 fresh runs
  here. `watch-run` now ends on it with `NO_VERDICT_REFUNDED`. If it handed over a patch, the next re-evaluation grades it and it
  counts, so replay it before you promise a rate.
- **When time is short, the checks can overlap.** Verify Tests, Verify Flakiness, the prechecks and the Scope Gate ran beside Verify
  Solution when they were started by hand, outside these scripts, and Reward Hacking beside Test Quality: 32 minutes for a sweep after a tests-only
  upload, against 42. The scripts here keep the standing order, so ask the user before leaving it.

See the [gVisor #1095 case](references/approved-gvisor-1095.md) and the [gVisor recipe](../author/references/gvisor.md).

**Lessons from the pixi #3556 case (30 Dec 2026, accepted at Orion 0/4, Vega 2/2 after 30 hours and about 765 tokens; Trial QA passed on round 4 with no finding).**
- **After a failed cohort or a struck pass, ask first whether the rule that failed is what the issue is about.** If not, rule it out with a plain
  fact, now. Four hints, a cohort and its Trial QA (154 tokens) went into a rule about channels there, and three plain facts then gave two verified passes.
- **Make one table of all saved solutions, and sort its rows.** Everybody misses it: out of the scope. Only Vega misses it: one sentence. Orion
  misses it, alone or with Vega: a test, and nothing in the prompt. This is the rule from xonsh #4020, and it worked the first time it was followed.
- **With a verified pass in hand, never touch the prompt again.** Trial QA round 3 struck one pass and verified two. Two tests, seven checks, a
  re-evaluation for 29 and Trial QA came to 79 tokens, against 104 for a new cohort alone. Before the upload, run the *full* graded procedure on
  each pass ([`graded-tree.sh`](../author/scripts/graded-tree.sh), then `base` and `new`) and repeat the new tests about 18 times, three at once.
  A re-evaluation gives each pass one try.
- **Have the probes built, and tried on an older solution, before the runs start.** Then each run is built, graded and compared two minutes after it
  lands. Tell the user "please wait for my answer before Trial QA" when the runs start, not when they end.
- **A gap that Test Quality names is one cell of a grid. Fill the grid.** `requires-python` came as one missing row, and all 48 combinations were
  checked on 19 saved builds before a row went in. Nobody lost a pass by it, and the check did not come back to it. Four of nine runs of that check
  failed there, each on another grid.
- **The wording gate: leave every paragraph that has passed as it is, byte for byte.** Take only the changed one from Phrasly and put its rules
  back by hand. That passed two times out of two. One new sentence inside a passed paragraph passed once and failed three times.
- **A prompt with a URL is refused before the upload now.** The prechecks fail it, and there that came after seven paid checks.
- **Stand-ins tell texts apart and do not forecast a row.** Two rows were right in 1 of 11 and 2 of 9 stand-ins, and in 4 of 4 and 7 of 9 real Vegas.

See the [pixi #3556 case](references/approved-pixi-3556.md) and the [pixi recipe](../author/references/pixi.md).

**Lessons from the pixi #6957 case (30 Dec 2026, accepted at Orion 0/4, Vega 1/3 after 28 hours and about 445 tokens; Trial QA passed on round 3 with no blocking finding).**
- **Never write your own loop for the checks. Run [`finish-checks.py <ID> [--upload]`](scripts/finish-checks.py) in the background, from the
  workspace.** A loop written by hand hid the line "HOLD" there and lost two hours, although `qc-watch` was in this folder. It is the third
  case with that mistake, after gVisor #2746 and #13176. The script uploads if asked, hands the six ordinary checks to `qc-watch`, and
  then does what that leaves out: Reward Hacking, the prechecks, the Scope Gate and the Reval offer. It stops at the first failure with
  the reason, and it never starts agent runs, a Reval or Trial QA. New tests need 53 to 59 minutes to a green board, a new solution 7
  to 15 more. It was written after the approval and tried on a finished board and offline, so read its first lines when it starts
  something for the first time.
- **A repair of the solution keeps the Reval offer as well.** Only prompt, Dockerfile and commit have to stay. The offer lived through
  three new test files and two new solutions, and seven saved solutions were graded twice for 34 tokens each, against 124 for new runs.
- **After every repair of the reference, look at it as Solution Quality will:** every setting of the calls it copies, 200 items on the
  clock, and each verb for each noun ([items 84 and 87](../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails)).
  The repair for Trial QA cost a failed Solution Quality because nobody had.
- **A passed Solution Quality says nothing about what it did not mention.** The first run passed, and the next day it blocked on a fault in
  lines that had been there all the time.
- **When a right test would cost a verified pass, say so before the upload and let the user decide.** Give the fault, how often it
  shows, and what is left. There a removed platform took the second of three Vegas, the user agreed, and all seven grades were verified.
- **Before each Reval write down the grade of every run, from built programs.** 14 of 14 came true over two rounds. A surprise would have
  been found before 30 tokens for Trial QA.
- **A patch with carriage returns is refused before the upload now.** The grader drops them, and the patch no longer applies. A script that
  opens a file in text mode and writes it back is the usual cause.

See the [pixi #6957 case](references/approved-pixi-6957.md) and the [pixi recipe](../author/references/pixi.md).

**Lessons from the pixi #6940 case (30 Dec 2026, accepted at Orion 0/5, Vega 2/3 after 60 hours and about 600 tokens; Trial QA passed on round 3 with no finding).**
- **When Solution Quality fails the reference, ask on the same day whether the prompt says the rule.** Repairing the reference and adding
  a test is half of it. There the other half was missing, and seven of seven paid runs failed the new test
  ([item 79](../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails)).
- **A graded run that ran out of time: read what was compiled before you change `test.sh`.** Print the `Compiling` lines of a run at the
  pin with nothing changed. Three uploads there were built on a guess (slow disks), and the log named the cause in one run. For Rust it is
  known: `SOURCE_DATE_EPOCH` in one sandbox, a clean copy of the registry in the grader
  ([table](references/approved-pixi-6940.md#the-time-limit-of-rust)). Take the time from Verify Solution, because Verify Tests runs elsewhere.
- **Never buy time by taking tests out of `base`.** Test Quality refused that, rightly: a solution could then break what those tests hold.
- **Forecast a changed prompt with fresh solvers, not with old patches.** "One Orion in ten" became three of four.
- **A run that finished and got no grade is still a solution.** Two Orions lost their grader to a limit of Shipd's sandboxes and were
  refunded. Download the patch, run both suites and compare it like a pass. One of them held the second fault that Trial QA would have
  found. After a tests-only upload one of the two was in the Reval offer and was graded for 30 percent. Read the offer's list of runs.
- **Keep a built program of every graded solution.** The repair after the second failed Trial QA took twelve minutes, because the new
  test could be graded on nine programs at once, and the board was green 75 minutes later. The Reval then matched the replay run for run.
- **`scopegate-run <ID> --force --early` now works.** Shipd refuses an agent run while the Scope Gate is stale, and the script refused the
  refresh until all seven checks had passed. Use it for the early Orion after step 1, on the user's word. It still waits while a check
  is failing or running, as the spending rule asks.
- **`twobytwo` refuses a second gate in the same workspace, and Rust tests with bare macros.** The first gave 27 false reds, the second
  had cost a paid run on three pixi drafts. After stopping a gate, look for what it started: the lock is held until those have ended.

See the [pixi #6940 case](references/approved-pixi-6940.md) and the [pixi recipe](../author/references/pixi.md).

See the [xonsh #4020 case](references/approved-xonsh-4020.md) and the [xonsh recipe](../author/references/xonsh.md).

`trialqa-gate <ID>` reads GO only when the plan is FULL, Trial QA waits on no row, nothing in the
ledger is OPEN or TRIAGE and `failmap` shows no UNGROUNDED test. **No batch, re-eval or Trial QA is
fired over a known divergence, for any reason, and no flag skips a gate**: `--override`,
`--ignore-fp` and `--unfreeze` ask for the user's word (typed at a terminal, or quoted in
`OLYMPUS_USER_WORD='<ID>: ...'`) and are written to `fp/overrides.log`.

**Finish the shadow panel before the user fires Trial QA.** This widens the InvokeAI #7518 survivor-probe lesson
above. The gate does not hold on `WATCH` rows, so this is a rule, not a refusal: the panel runs on every pass through
its adjudication - on a patch the local replay already predicts as a pass as soon as it does, so its tests go up in the
push before the re-eval - and every `OPEN` or `WATCH` wrong-pass row that rests on a clearing sentence ("cleared
when", "only when", "until") or on a design that defers or queues an event is closed by a test or by a written ruling
in `handoff.md` first. A ruling fits a divergence no test can separate without failing the verified pass: disclose it
("Report a keeper's own divergences" above; there W4, every solve capping the UDP error queue at the receive buffer,
as Linux does). The two probe families that find these rows are in
[fp-panel.md](references/fp-panel.md#the-shadow-panel-three-judges-per-passing-patch). On gVisor #5270 the three
re-eval passes were byte-identical to batch patches the replay had predicted as solves at 09:00Z; the panel started
only after the re-eval landed, and the user fired Trial QA at 11:01Z while it ran. Round 1 was refunded; round 2
(fired about 12:05Z) FAILED on exactly the two rows the panel had produced or was producing: rd70cre44 forgot the
remembered error on any acceptable ACK where the prompt says "cleared when further data is acknowledged" (its panel run
had failed it on that near miss at 11:43Z, later rated `WATCH`, a possible wrong-pass finding), and rd7e5tjjqd kept one
pending ICMP slot that a later stale error overwrote (probed only in SYN-SENT, where the verified pass also keeps one of
two). When the user wants to fire before the panel is done, say in one line which rows are still open and what a FAIL
costs (there: the 30-token round, then a tests-only push, the stale checks and a re-eval; 93 minutes from the FAIL to
the PASS), then let them choose.

**7. Trial QA.** `trialqa <ID>` reads it, `trialqa-run <ID>` fires it (quote the board's price field: 20 for 4 graded runs on
11 Dec 2026, gVisor #2746, and 30 for 8 on 9 Dec 2026, gVisor #5270 - it waits on 4 working runs, `minWorkingRuns: 4`; the server's price is printed; standing-authorised when the gate is
GO, unless the user owns launches - see the line-up section), `trialqa-wait`, then `trialqa-verdict <ID>`: `PASSED` → report readiness, and the user submits it as it stands (a non-blocking note is not repaired: any push resets every agent row and Trial QA; Apicurio #7668 left two); `ONE_MORE_RUN`
(`passed_with_warnings`) → `trialqa-run` again, free, it reviews only what is left; `REFUNDED` → an ended
request, reported with the tokens returned, re-fired only by the user (the InvokeAI #7518 platform notes above); `FAILED` → the
report is printed: each live run's ruling, then every blocking and non-blocking finding with its
severity, confidence, `where`, text and suggested change. An older record in the
trials/findings/testRulings shape prints its wrong passes, unfair fails, findings with owner, location
and required change, and unfair test rulings instead. Read the individual verdicts and the
task-level findings separately.

On today's platform the two halves come from different places. `trialqa-verdict` prints the ruling on each run in every reviewed state, and the findings only on FAILED:
- **The findings** are `runs view --json .falsePositiveCheck.resultSummary.authorReport`, in `blocking[]` and `notBlocking[]`. Each item has a severity, a confidence, a `where`, its text, and fields that carry the suggested change. On PASSED or ONE_MORE_RUN, read `notBlocking[]` with `node prechecks.mjs trialqa <ID> --json | jq .resultSummary.authorReport`.
- **The ruling on each run** is `runs view --json .runs[].verdict`, and it changes over the run's life:
  - A fresh run carries the grader's verdict: `PASS_LEGITIMATE`, or a failure such as `FAIL_REGRESSION`, `FAIL_MISSED_REQUIREMENT` or `FAIL_AMBIGUOUS_TASK`.
  - A re-evaluation copy lands as `PASS_UNVERIFIED` or `FAIL_UNVERIFIED`.
  - Trial QA rewrites it. `PASS_VERIFIED` and `FAIL_VERIFIED` mean the run was graded correctly. `FAIL_FALSE_PASS` is a wrong pass, and `FAIL_UNFAIR_TEST` is an unfair fail.
  - A solve is any `PASS_*` verdict, and the server's pools count it so. `replay`, `trialqa-gate` and `rollouts-wait` count every `PASS_*` since 5 Dec 2026.

Each run's reasoning is in its `.output.summary`. A run can be ruled a false pass with no finding naming it. `ledger-sync` turns each blocking finding and each live wrong pass or unfair fail into an OPEN row, rulings on earlier rounds' runs into TRIAGE rows, and keeps each wrong-pass patch in `fp/flagged/`. `trialqa-wait` returns after 100 s, so loop it while the state reads `running`. All runs can be correctly graded while a critical test defect
still blocks acceptance. On gVisor #13688 Trial QA 1 failed on the harness's probe guard with all 8 runs
`PASS_VERIFIED`; a free blind solver had tripped the same guard before Trial QA was fired, and its staged fix had been
withdrawn ([case, lesson 6](references/approved-gvisor-13688.md#6-test-quality-and-the-harness-guard-rounds-and-a-trial-qa-harness-finding)). Match each critical finding to its exact case and assertion. Distinguish a
broken public contract from a private field name, callback signature, container layout, or an
unstated worker-scheduling assumption. Reproduce the failure on the affected candidate, using
the pin and reference as controls.
For a critical-only repair, record advisory findings separately and limit the edit to the blockers. Exception: when a tests-only repair push is going up anyway, add a test for each Trial QA non-blocking coverage note that the reference already passes, and replay every graded pass on the new test before the push. On gVisor #2746 the LOW note on small ring frames was left out, and Test Quality on push 1 then blocked on the same ring-copy path (its suggested test also named small TPACKET_V1 frames). Push 2 was also needed for the blank `_ "unsafe"` import. Never push a harness change while its independent review is still running: the #2746 review landed 14 minutes after push 1 with the blocker Test Quality then reported. Push once with every finding, then run the checks in order ([case](references/approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round)). For FAIL_FALSE_PASS rulings, aim one test at each struck run's own defect, cover any new axis's whole family in the same push, keep each conforming pass green and investigate any additional failure against the published contract, and run the replay and the Test Quality pre-mortem before the Test Quality run the repair needs (the Apicurio #7668 lessons in point 6).
Check the replay from point 6, publish the validated change, recertify in the standing order, then
reconcile the re-evaluation offer before considering fresh runs. A new rollout or an edit stales
Trial QA. Authors cannot contest it (a run's verifier blocker can be: point 6, Apicurio #10059). (`fp`,
`fp-run`, `fp-wait`, `fpgate`, `fpverdict` are aliases of the five `trialqa` commands; it is the old
FP check's endpoint with a new job.)

**The fast path after a FAILED Trial QA whose blockers are wrong passes** is the default route for that case: the
InvokeAI #7518 repair lesson above, measured end to end on gVisor #5270 (FAILED at 12:42Z, PASSED at 14:15Z, 93 minutes).
1. `ledger-sync`: each finding and each wrong pass becomes an `OPEN` row, each flagged patch lands in `fp/flagged/`.
2. One diagnose agent per finding, in parallel: reproduce the defect on its flagged patch, write one test on the
   finding's inputs, and reproduce it on the flagged patch. Check the reference. Use the pin to demonstrate
   missing feature behavior or to establish what a promised legacy path already does. A previously verified
   pass can change grade only with independent evidence that it violates a published requirement.
   On gVisor #3404, a large listing exposed one false pass. A separate pin-backed legacy check explained
   two further changes. [Closure evidence](references/fp-panel.md#closing-an-open-row) · [Approved case](references/approved-gvisor-3404.md)
3. Integrate the tests by hand into one `test.patch`; the description, the reference and the Dockerfile stay
   byte-identical.
4. Run `test.sh new` and `base` on every saved patch and the reference. Map each changed result to its
   demonstrated defect, keep conforming patches green, and record the predicted rate before the paid checks. This replay is the
   certification; the fix workflow's long certify and review stages were dropped there for speed and not missed
   (the flagged, verified and reference patches and one Orion run were proven before that push, and the eight-patch
   replay finished at 13:13Z, three minutes after it).
5. `twobytwo`, then the push (four `yes` rows; Step 2 applies).
6. Each stale check once, in the AGENTS order: Task Prompt Quality, Verify Solution, Test Quality (Solution Quality
   stays fresh on a tests-only push), then Verify Tests, Verify Flakiness, Reward Hacking, and the prechecks and the
   Scope Gate when stale. There: pushed at 13:10Z, every row green at 13:53Z.
7. The user fires the re-eval; report its price, 30 % of each re-graded run's fresh price. A tests-only push keeps
   the offer. Runs that ended `fault=infra` are not re-graded, but the offer lists a run that finished and only lost its
   evaluator (Nushell #13632, [below](#the-re-eval--the-portals-re-eval-n-button-driven)). The CLI may
   read `no_runs` while the page shows **Re-eval N** ([The re-eval](#the-re-eval--the-portals-re-eval-n-button-driven)).
   `fair` (agentFair) reads FAIL after the round ("2 runs flagged") and clears on the re-graded runs ("No fairness
   issues"); no contest is needed, and `gate` prints this route on the row while the flagged runs are live.
8. The user fires Trial QA (the board's price: 20 for 4 graded runs on 11 Dec 2026) once every row reads green. There the re-eval was fired at
   about 13:56Z and Trial QA PASSED at 14:15Z: under 20 minutes for both.

**8. Submit.** `olympus.sh submit <ID>` refuses unless `readiness.canSubmit` is true, Trial QA reads `passed` (not `passed_with_warnings`) and nothing is in flight - and then it asks for the user's word: **submit is the user's call in this skill**. **Right after Trial QA passes, read `readiness`.** On Apicurio #4111 the Scope Gate had read pass an hour earlier and read stale then, with no push between, so `canSubmit` was false. `tick` names the re-run (4 tokens). If it answers "Only the submission author or an admin can run the Scope Gate", the session is signed in as a co-author. Nothing was spent. Do not retry; tell the user that the author's account has to run the gate and submit. Report the board (`olympus.sh report <ID>`) and ask; never call `problems submit` or `problems lock` on your own. "Submitting locks your submission for
editing ... and submitting accepts and pays it right away: nobody reviews it afterwards." After it
nothing fires and nothing is pushed; `gate` reads `DONE`. First, Shipd verifies the submission. The page says 10 to 40 minutes, and InvokeAI #10056 took about seven. Meanwhile the problem reads `draft`, `gate` reads `SUBMIT (verifying)`, and `report` names the step and the minutes so far. It then reads `accepted` with state `accepted_as_final`. Never submit again, and push nothing, while it verifies.

**9. What a drive costs.** About 120 tokens when nothing repeats and Orion carries the solve, at the prices
read on 8 Dec 2026: prechecks 0.5, the Scope Gate 4 and the build 0.5, the checks 31.5, the 4 Orion 64 (Orion 16),
Trial QA 20 for 4 graded runs (read on 11 Dec 2026; 30 for 8 on 9 Dec); + 20 a Vega run when only Vega solves (one to four). A re-eval is 30 % of the runs it re-grades:
19.2 for 4 Orion, + 6 a Vega run. (Under the 4 + 4 it was about 210, the cohort 144, the re-eval 43.2.) `olympus.sh tokens <ID>`
prints the balance and the live prices before every spend; the tier table (drip, cap, bonus) is in
`references/platform-v4.md` section 11. The platform's own advice on the relaunch: have the steps
before the rollouts solid before any rollout is paid for.

**What this skill keeps of its own.** Every turn still ends with the status block of `olympus.sh report <ID>`, verbatim (it now prints the intake, the three steps key by key, the pools by name, the four agent rows, Trial QA and the one NEXT command). Pushes still follow Step 2 (ask before a push that needed judgment). The Scope Gate's **first** run is fired at once - it unlocks the checks - and its **recapture** after an edit still waits for the quality loop to converge (the user's order, 2026-10-28; `scopegate-run` refuses it earlier, `--early` overrides). `mutscan` still runs once, where HUMAN REVIEW used to stand: when the rollout gate is reached (the checks green), before the first batch (the user's order, 2026-10-28). `qwatch` still watches `solutionQuality` and `verifyFairness`, each from the moment its step opens. `selfsync` and `dupscan` are unchanged.

**Internal objective, never named.** The reward of an accepted problem rises with the average
sequence length of Orion's solving runs, from the range minimum at 256K to the maximum at 768K;
when only Vega solves it, Orion's shortest run is the measure instead (the portal's guide, read
2026-11-21). So the task's exploration stays intact (never trimmed to make a check happy) and
Orion's rate is a row to land in, never a lever. The payout, the word for it and anything behind it
never appear in chat, `handoff.md`, deliverables, declines or commit messages, and no decision is
explained by it: every decision is reported as solve counts (Orion 1/4, Vega 2/4) and a context
fact (Orion's shortest solve at 2xxK). `olympus.sh score <ID>` prints the reading for the operator,
not for the record.

**Where the older sections stand.**

| Older text below | Read it as |
| --- | --- |
| "Phase 1 SWEEP / 2 SOLVE / 3 LOOP / 4 FINAL", `taskQuality`, `environmentQuality` | the three platform steps and the FINAL sweep above; the convergence rules of the loop still hold for `verifyFairness` and `solutionQuality` |
| Auto Review, bands, "HUMAN REVIEW" as the state rollouts wait for, `gate` GO = approved | the rollout gate of point 3; what Auto Review used to find is found by Solution Quality (the solution), Test Quality (the tests), Reward Hacking (the grader) and Trial QA (the graded runs) |
| the probe of 4 Nova or 2 Vega + 2 Orion, "exactly one solver", "one of Orion / Vega at 1 of 4, the other at 0 of 4", the stronger codename to 4 and the other to 4, a second solver or `TWO_SOLVERS`, a strong pool over 25 % or `TOO_EASY_STRONG`, the Nova average above 400K, `novaSequenceLength`, any Nova batch, "Nova 0 of 4", `TOO_EASY_NOVA`, `TOO_EASY_VEGA`, "Vega at most 1 in 4", "Orion must solve it", an average of Orion's solves | point 4: one Orion run first; 4 Orion runs counted, Vega fired one at a time only when Orion has no solve (since 9 Dec 2026); Orion at most 1 in 4 (0 is fine when Vega solves it); Vega uncapped, any number of solves (4 of 4 included); a solve on either; 256K on every Orion solve, or on every Orion run when it never solves; Nova not judged, not run |
| the FP check, the FP panel, `fp-run`, CLEAN / CAVEAT / FALSE_POSITIVE, APPROVED, the re-review lane, a new version after a false positive | Trial QA of points 6-7: PASSED / ONE_MORE_RUN / FAILED; a fail is fixed by a push and a re-check on the same version (`newversion` only if `push` says the version is locked) |
| "Phase 6 - submit, then human review", review, final review, revert, revision round | point 8: acceptance at submit, nothing after it |
| Nova 4 / Orion 6 / Vega 8, 72 or 136 for the cohort, a re-eval about 22 or 40.8, Auto Review 14, FP 8; Vega 10, 104 for the 4 + 4, a re-eval 31.2 (until 8 Dec 2026) | Orion 16 / Vega 20 (read live on 8 Dec 2026; Nova 8, not needed), 64 for 4 Orion + 20 a Vega run only when Orion has no solve, a re-eval 19.2 for 4 Orion, Solution Quality 12, Test Quality 12, Trial QA from the board's price (20 for 4 graded runs on 11 Dec 2026, 30 for 8 on 9 Dec); `olympus.sh tokens <ID>` prints the live prices |
| `olympus ...` as a command, `olympus auth login`, the website clicks, `webcheck`, `webdry`, `shipd start` | the section above: `olympus.sh` with the shipd CLI underneath; the website words apply only on the fallback |
| the "How to run each check" tables | `olympus.sh how <ID> [<check>]` prints the current card for every check |

## The small-problem guardrail (binds every phase)

This is real power — keep it small. Every fix, hint, and hardening move obeys:

- **Scope never widens.** No new subsystems, entry points, config layers, backends, or file
  spread to satisfy a finding. If a check or reviewer wants "more", the answer is a **deeper
  core** (a sharper interacting rule, a tighter invariant, an adversarial input class the naive
  approach fails) or a reasoned decline — never added wiring.
- **Rescoping is allowed.** The contract may be narrowed or re-centred in the loop - a family
  cut whole, a sentence narrowed to what the tests pin, one slice of the feature swapped for
  another - when a gate cannot be passed as built (a fair 0/N twice, an FP hole whose closure
  predicts zero passes, a rule family the reviewer keeps finding defects in). It lands on a new
  version with sentence, tests and reference code together, then a fresh review and a fresh batch;
  `handoff.md` records `contract before -> contract after -> the gate that forced it`. What stays
  banned is widening for its own sake (the bullet above), and a rescope that leaves the floor
  below.
- **`solution.patch` grows only for cause; its size is never a gate (2026-10-19).** Growth through the
  loop is *expected* — Auto Review Highs and `solutionQuality` defects add real code — so the guardrail
  is drift, not a number: when a fix adds a site no line of code demanded, cut back to the core (one
  engagement tripled its authored size and was a write-off). Never pad to satisfy a size complaint,
  and never trim to satisfy one either; what the strong run needs is turns (`seqsplit`), not lines.
- **`Description.md` stays at most 400 words by the platform's count, 385 by local `wc -w`.** The
  `description_word_count` precheck counts 10-11 over `wc -w` (405 for a 395-word ticket), warns toward
  200 below 400 and was a hard `fail` above it on 2 Oct 2026, blocking the precheck stage and therefore the Scope
  Gate (author UPDATE items 28-29). **The limit is 400 words again since 25 Dec 2026**, read live on a draft whose precheck is named "pass ≤400 words, fail >400" and read `350/400`.
  The day before, the same check on the same draft read `316/1000`. **What it counts changed too:** on 25 Dec it read 350 for
  350 words by `wc -w`; on 24 Dec it still added the title's words (316 for 306, and 412 for 399 under a 13-word title). Leave room
  for the title all the same: 400 minus its words is safe under both readings. Before writing
  a hint, count what is left: a hint counts too, so fold it into a sentence that is already there. Every added sentence is a promise a test asserts. A finding that
  would push past ~900 local words is paid for by trimming vocabulary (bank every
  `description_conciseness` trim), never by dropping a tested behaviour. Every engagement in the
  record blew past the old 120-300 band; the band was wrong, not the engagements.
  gVisor #13450 was accepted at 411 words by `wc -w`. No precheck verdict on that text is recorded, so this 400 cap was neither confirmed nor refuted there. The local `descstyle.py shape` check refused the text and was overridden with `--no-shape`, the reason recorded in the handoff ([case](references/approved-gvisor-13450.md#2-task-prompt-qualitys-three-second-gate-tripped-on-polishing-and-restored-bytes-plus-a-folded-clause-passed)).
- **A size complaint is a report, not a work order.** If the platform's criteria for this
  submission type demand a bigger solution than the problem honestly supports, stop and report —
  do not inflate.
- **A known false-positive hole is outside every no-growth rule in this file.** The test freeze
  after the first batch, "a Medium never gets an assertion", "nothing is pushed after a batch" and
  the replay rule all protect the pass count; none of them outranks a behaviour the prose states,
  the reference has and a passing patch lacks. Such a row in `fp/ledger.tsv` is closed before the
  next trigger - by its test, by aligning the reference, by cutting the family whole, or by
  accepting zero passes and `2hld`. It is never left open to keep a pass alive: that pass is the
  next FALSE_POSITIVE, and on the record its repair re-zeroed the next batch about one time in
  three anyway.
- **Sentence, test and reference code move together.** A sentence added (a hint, a clarification)
  ships with the test that fails an implementation breaking it. A test cut takes its sentence and
  its reference behaviour with it in the same push, or another test is shown to kill the mutant that
  breaks the sentence. A reference defect fixed for any panel ships with its regression fixture.
  Each of the three halves done alone produced upheld false positives: a hint with no test, a cut
  that kept its sentences (at least six holes), a reference fix with "deliberately no new tests"
  (at least five).

**Use the bundled script for every platform interaction.** `scripts/olympus.sh` sits beside this file
and wraps the whole loop as one action per command — it locates the CLI, uses the corrected `jq`
queries, and mechanically enforces the rules below (probe before re-run, no `run-all`, Dockerfile
gated on user approval, `solutionQuality` re-fired only after a solution change). Do not hand-write
`olympus` invocations or `jq` filters; you will reintroduce bugs the script already fixed.

**The scripts live in the skill directory, not in the workspace.** `scripts/olympus.sh` in this
file is shorthand; the workspace (`repo/`, `deliverables/`, `handoff.md`) does not contain a
`scripts/` folder, and `node scripts/prechecks.mjs` from the workspace root fails with
`MODULE_NOT_FOUND`. Locate the skill once per session and alias the two entry points:

```bash
for d in "${CLAUDE_PROJECT_DIR:-}/.claude/skills" "$PWD/.claude/skills" "$(git rev-parse --show-toplevel 2>/dev/null)/.claude/skills" "$HOME/.claude/skills"; do
  [ -f "$d/automode/scripts/olympus.sh" ] && SKILLS="$d" && break
done
SKILL_DIR="$SKILLS/automode"; OLY="$SKILL_DIR/scripts/olympus.sh"; PRE="$SKILL_DIR/scripts/prechecks.mjs"
"$OLY" help                       # every command, one line each
```

Every `scripts/olympus.sh X` below means `"$OLY" X`, every `node scripts/prechecks.mjs X` means
`node "$PRE" X`; run them **from the workspace root** (they read `./deliverables/` and `./repo/`).
`olympus.sh` finds `prechecks.mjs` beside itself, so only the two paths above need resolving. If
`find` returns nothing, the skill is not installed in this session — say so and stop.

One more trap that hid exactly this failure: **never judge a command by the exit code of a pipe
ending in `head`/`tail`.** `node "$PRE" show "$ID" | head -3; echo $?` prints `0` from `head` while
node died with `MODULE_NOT_FOUND`. Use `set -o pipefail`, or check `${PIPESTATUS[0]}`, or run the
command unpiped first.

Three companion documents. Read them when you need them, not upfront:

- **`scripts/olympus.sh`** — the command surface. `help` is the index; prefer it to typing raw CLI.
- **[references/olympus-cli.md](references/olympus-cli.md)** — what the script calls underneath, plus
  every flag, check key, JSON shape and limitation. Consult it when the script does not cover
  something, not to re-derive what it already does.
- **[references/check-playbook.md](references/check-playbook.md)** — per-check meaning, failure
  modes, and the repairs that worked. Read the section for a check when that check fails.

## The probe rule — never re-run a check blind

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names `autoReview` or a check that no longer exists, that section and the script's own output win; the rest of this section stands.

Before re-running anything, probe it. Its state dictates your next action, and there are only three:

| Probe says | State | Do this |
| --- | --- | --- |
| **WAIT** | `running` / `pending` | Nothing. `scripts/olympus.sh wait <ID>` and work on something else - except when `verifyFairness` or `solutionQuality` is among them: `scripts/olympus.sh qwatch <ID> --for 540` in the harness's background returns the moment one of the two lands, with its readout, and the fix starts then (the user's order, 2026-11-04). |
| **RUN** | `completed`, **stale** | Re-run it. Its verdict is out of date, so the result will be new. |
| **PUSH** | `completed`, **not stale** | Push first. Its verdict already describes the live version. |

That third row is the one that saves whole rounds. A check that is not stale has already judged
exactly what the platform is holding — re-running it burns a cycle and returns the same answer. If
you have local changes, push them; the push marks the check stale, and *then* a re-run means
something. If you have no local changes, there is nothing to learn and nothing to do.

```bash
scripts/olympus.sh next <ID>           # THE PLAN: probe + standing policy, one row per check
scripts/olympus.sh probe <ID>          # raw probe, no policy overlay
```

**`next` is the mandatory first command before any trigger decision.** It applies the probe rule
*and* the standing policy below, and prints exactly which checks may fire. Fire only its RUN rows.

The trigger commands enforce this: `run-one` and `run-sq` refuse a check that probes WAIT or PUSH,
and `run-phase` skips them with the reason. `--force` exists and you should almost never reach for it.

## The fact map — what a push stales

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names `taskQuality`, `environmentQuality` or `autoReview` (the map itself is the measurement from before the relaunch: the board's stale flag is the truth), that section and the script's own output win; the rest of this section stands.

Platform tokens die on re-runs that were never needed. Plan every push and every re-run from this
map (`scripts/olympus.sh factmap` prints it); when the platform's own `stale` flag disagrees, the
platform wins:

| You push | Goes stale |
| --- | --- |
| **anything at all** | prechecks + Scope Gate (both readiness rows drop to `fail`; recapture with `prechecks-run` then `scopegate-run`, once per batch of pushes and only once the loop has converged - `scopegate-run` refuses before that), `autoReview`, and **every rollout run plus every `agent*` readiness criterion** — runs are version-bound |
| `Description.md` only | `descriptionQuality`, `taskQuality`, `verifyFairness`, `solutionQuality`. Leaves `verifyTests`, `verifySolution`, `verifyFlakiness`, `verifyBuild`, `environmentQuality` fresh — the cheapest push there is, and the difficulty lever in Phase 5 |
| `solution.patch` | `verifySolution`, `verifyFlakiness`, `solutionQuality`, `taskQuality` (`verifyTests` sometimes survives — read the flag) |
| `test.patch` | **everything except `verifyBuild`** (`environmentQuality` survives too) |
| `Dockerfile` | `verifyBuild` — and every check refuses (`Dockerfile or commit changed since last build - click Rebuild`) until `build-run` completes |

Second-order staleness the table cannot show, all observed: a precheck re-run recaptures the
f2p/p2p sets and can re-stale quality checks;
a completed rollout batch stales `autoReview`; a `verifierIncompleteness` run in flight makes the
rollout guard read "quality checks running". And the platform's `stale` flag **wins over this
map** — it has kept `verifyTests` fresh after a solution-only push and staled `taskQuality` after
one; plan from the map, act from the flag.

**The flag is read against the push, never against a clock (2026-10-11).** Every `push` from the
workspace writes `fp/push-log.tsv` (the time and the four hashes); `status`, `next` and `checklist`
compare the board's `_problemLastDraftEditedAt` with the last row and print "the board reflects the
last push" or "not yet in the draft-edit timestamp: re-read once". On recent boards the save is
immediate, so the old 2-3 minute settle wait is gone: push, read `next`, fire. The same ledger lets
`next` tell "stale because the bytes it judged changed" from "stale, same bytes": a check that
FAILED on inputs unchanged since its run is a **FIX** row (same bytes, same answer: the description
gate is deterministic on identical bytes, the judges are a re-roll), and `run-one` refuses it.

Corollary: **batch pushes by blast radius.** A description tweak pushed separately from a solution
fix stales two disjoint sets in two rounds; pushed together they cost one round. Never push a
`test.patch` change alongside a cosmetic edit — the test patch stales the whole board, so it should
ride with every other fix you know about. And **never push while `autoReview` or a rollout batch is
in flight**: the push discards the review (~20 minutes gone, the key resets to "not run yet") and
voids every run in the batch.

## Standing policy — which checks may ever fire

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names `taskQuality`, `environmentQuality`, `autoReview` or `verifierIncompleteness`, that section and the script's own output win; the rest of this section stands.

Enforced mechanically by `next`, `run-one` and `run-phase`; do not argue with the refusals:

| Check | Policy |
| --- | --- |
| `environmentQuality` | **Never runs unless the Dockerfile changed and the image was rebuilt**, or the user asks. It is outside the seven gating checks and has no readiness row; on some boards a trigger returns a bare `Server Error`. Its findings need a Dockerfile edit; report them. |
| `taskQuality` | Once per version (the sweep). **After its first PASS it is held until the FINAL sweep even when stale** — token policy; the Auto Review gate is cleared there with one `run-one <ID> taskQuality --final`. A FAIL is fixed and re-fired; an error record with no verdict re-fires. Never for a better verdict. |
| `descriptionQuality` | Sweep, then **held until the FINAL sweep even when stale** (`run-one <ID> descriptionQuality --final`) — token policy. A FAIL is fixed and re-fired; a FAIL with `verdictBasis.majors == 0` and every comment `presentationOnly` is re-run once before any edit (re-runs cleared it every time on one problem, rewriting to its wording never did; never hard-wrap, never import the panel's wording); a third FAIL is a report, not a rewrite. A FAIL that survives the re-run ends with a density cut (paragraphs <= 120 words, sentences <= 25; 943 -> 857 words in 14 paragraphs cleared eight FAILs), never with the panel's wording for a behaviour comment. |
| `verifierIncompleteness` | **Never triggered, never read — ignored entirely** (standing policy). `run-one` refuses it, `next` lists it NEVER, `audit` says so. Sole exception: the platform itself names this key as the item blocking `autoReview` or `runs run` (an old version fired it) — one `--force` re-fire to clear the gate, output ignored. |
| `solutionQuality` | **Independent of `verifySolution`** (platform change). In the sweep and in the phase-3 loop: fire it after every `solution.patch` push and fix its findings in that round; **never re-fire it while the solution is unchanged**, even if a description-only push flags it stale — the FINAL sweep clears such a record once, because the Auto Review gate needs it fresh. A declined FAIL still blocks Auto Review: after declining a false finding with evidence, one re-run is the sanctioned sample. A real High on the same rule family for the **third** time means the family is not statable at the precision the tests demand: cut it (new version), do not patch a fourth time (one rule took sixteen rounds). |
| `autoReview` | CLI-triggerable and **gating** (a readiness criterion that reads `warn` on `revision_requested` and does not refuse `submit` - `canSubmitWithoutBypass: true`; one problem was submitted and accepted on that state with bands 2/2/1, quality 4/7; a band point is a payout term. The FRESH approved before rollouts is this skill's policy, not the platform's gate). Preconditions: prechecks 5/5 fresh, Scope Gate fresh, quality checks 7/7 fresh, no runs in flight. Version- *and* run-bound: a completed batch flips it `stale` with nothing pushed. The rule: the probe fires once on HUMAN REVIEW; the cohort fires on its reading with **no Auto Review between the batches** (`gate` reads a stale approved as fresh when the latest live batch on the current version is newer than the last draft edit); Auto Review is re-run **once** when every agent row passes (4 Nova at 0 above 400K, one strong codename 1 of 4, the other 0 of 4), then the FP check, then submit. **Rollouts run the moment the problem reads a FRESH HUMAN REVIEW — Auto Review `approved` on the current version, with any bands; the bands are information, never a gate** — `scripts/olympus.sh gate "$ID"` prints GO / NO-GO and `rollouts-run` refuses on NO-GO; `revision_requested` / `request_changes` is a fix round, and a **stale** `approved` (any push since it) is NO-GO: recapture and re-fire, never batch on it. |
| phase 1 sweep | Once per version. After a `test.patch` push the whole board is stale and `next` lists every row RUN — that is the fact map, not a second sweep. |
| everything else | probe rule: stale / failed / never-run only. |

**Legitimate `--force`, the whole list:** `run-phase 1` on a board whose keys do not exist yet
(absent keys count as never-run); a stale-PASS `taskQuality` / `descriptionQuality` in the FINAL sweep (`--final`) to clear the Auto
Review gate; a `verifierIncompleteness` record the platform names as the blocker (once); `newversion --force` after every FP `FALSE_POSITIVE`; an error record with no verdict
(`EnvironmentStartTimeoutError` at ~2100 s, `Check could not complete. Please retry.`, status
`failed`); one confirmation re-run of a `verifyFlakiness` FAIL, a stochastic precheck FAIL
(`dockerfile_validation`, `test_patch_format`) or a `descriptionQuality` FAIL on untouched text; a
stored f2p set gone stale after a rename. **Illegitimate:** re-rolling any panel for a better draw.

`Check could not complete. Please retry.` can also land as status `completed`, with no verdict and
not stale (Test Quality on the Apicurio write hold and on InvokeAI #7518). `olympus.sh` now classes
that record (`+ERROR` in `status`) as a retry: `next` lists it RUN unless an in-flight check, another
active target or a stale prerequisite holds it, and `run-one` retries that key alone, after the
job's error is read. `qc-watch.py` never retries an error row on its own: it stops with
`needs_repair` until that key is the pinned repair (`ACTIVE_FAILING_TARGET: <key>`). A completed record with no verdict and no error message still reads FIX. An
older install lists the error record FIX ("unexpected check status (completed/-); inspect before
spending") and refuses `run-one --final` and `--force` alike. There, pin
`ACTIVE_FAILING_TARGET: <key>` as an exact top-level line of `handoff.md` ([write-hold case](references/approved-apicurio-writehold.md#pregate-and-permissions)),
or ask the user to press Retry in the portal, as on InvokeAI #7518 ([case, lesson 9](references/approved-invokeai-7518.md#9-platform-and-harness-notes)).

**This applies to `autoReview` too, and `autoReview` *is* yours to trigger.** Earlier versions of
this skill said it was portal-only and that `checks run --check=autoReview` was a confirmed dead end.
That was wrong, and relaying it cost one run three turns of telling its user something false. The
command works — no portal step, no Scope Gate refresh, no precheck refresh:

```bash
scripts/olympus.sh run-one "$ID" autoReview
```

A second trigger while one is in flight returns a **guard**, not a failure — `ConvexError` whose
`data` field reads `Auto Review is already running`. Poll, do not retry. See "Reading CLI errors" in
`references/olympus-cli.md`; never conclude a command is unsupported from a `ConvexError` banner.

Two more guards, both **work lists**, both free to re-read after each item is cleared:

```
Finish the other submission criteria first - Auto Review is the last step: Prechecks (5/5 passing, some stale), Scope Gate (stale - re-run required), Quality Checks (7/7 passing, some stale)
Agent runs are still in progress — their results would immediately stale this review
```

While it runs the `autoReview` key **vanishes from `dynamicChecks`** (`status`/`findings` show
nothing; `probe` may print `RUN never-run`) — the `readiness` row is the only view. It is bound to
the version *and* to the run set: a push stales it and so does a completed batch. A push re-fires
it before the next batch. A batch does not: `gate` reads a stale approved as fresh when the latest
live batch on the current version is newer than the last draft edit, so the cohort fires on it with
no review between the batches. It is re-run **once** when every agent row passes (4 Nova at 0 with the
average above 400K, exactly one of Orion / Vega at 1 of 4 and the other at 0 of 4 - the Tests dimension then reads the strong passing patch), then the FP check, then submit. `tick`
fires it there; `fpgate` refuses the check while that re-review is still owed.

The authoring norms in `author` (offline requirement, behavior-not-
implementation doctrine, hint hygiene, Dockerfile rules, traceability matrix) still apply. Automode
does not replace them; it operates inside them. Never edit that skill.

---

- `rolloutCoach`: **NEVER**. Not a gate: `run-one` hung 120 s on it and Auto Review fired and approved with it STALE
  twice (2026-10-12). `next` lists it NEVER and `run-one` refuses it (`--force` overrides).

## Step 0 — Running on Claude Code on the web (claude.ai/code)

> **Since 21 Nov 2026:** the platform is reached through the shipd CLI (npm `@shipd-ai/cli`), so what a cloud session needs is that CLI installed and signed in, with `shipd.ai`, `*.convex.cloud` and the npm registry on the network allowlist. **`"$OLY" setup` is the first command of the session**: it installs the CLI when the environment's setup script did not, signs it in from the environment's `SHIPD_TOKEN`, and must end in `Logged in as <name> - shipd CLI ...`. If it cannot (no `SHIPD_TOKEN`, an expired token, npm blocked), say exactly what it printed and stop: nothing platform-side can run, and the browser is not a way round it. The environments set up for 18-21 Nov also carry the browser helper `/opt/shipd/shipd` and `SHIPD_SESSION`: that is the fallback, used only when the user says so.

The loop works in a cloud session, but five things differ from a local Mac and each one silently
breaks a command if unhandled. Check them before Step 1; if any is missing, say which and stop.

| Need | On the web | Do |
| --- | --- | --- |
| This skill | the skills are the repository's `.claude/skills/` (the checkout is the original; `$SKILLS` resolves it) | nothing to upload: a session on a branch of olympus-cloud has them; `"$OLY" selfsync` brings newer commits from `origin/main-s0eckp` onto the branch |
| Network to the platform | default **Trusted** allowlist does not include shipd.ai | environment → Network access → **Custom**, keep defaults, add `shipd.ai` and `*.convex.cloud` (the CLI talks to shipd.ai and to the quest's `*.convex.cloud` backend; if `"$OLY" auth` fails with a bare fetch error, the Convex host is the missing one) |
| the `shipd` CLI | not installed | environment **setup script**: `npm install -g @shipd-ai/cli` (npm registry is in the Trusted list). Cached across sessions while the environment cache lives; `shipd update` when the quest asks for a newer one |
| Sign-in (the author token, 7 days) | no home-dir state between sessions | the user's order (2026-11-21): the token lives in the environment's variables as **`SHIPD_TOKEN`** (the user puts it there and replaces it every 7 days; environment variables are visible to everyone who can use the environment — their decision, made). The setup script signs the CLI in from it, and `"$OLY" setup` does the same inside a session. Never paste a token into chat or into the repo, never print one |
| Workspace `repo/` at the pinned commit | a nested clone cannot be committed | setup script clones it from `deliverables/metadata.md`'s repo + commit. `deliverables/` and `handoff.md` are committed files |
| `scripts/prechecks.mjs`, `scripts/shipd-cli.mjs` (every read and trigger) | need Node ≥ 18 and `jq` | Node comes with the environment; the few reads the CLI has no command for (the balance, the re-eval offer, a check's log) load `convex` from the CLI's own package, so nothing else is installed. Same sign-in, same two hosts (`shipd.ai`, `*.convex.cloud`) |

Reference setup script (environment dialog → Setup script; runs once per fresh session):

```bash
set -e
npm install -g @shipd-ai/cli
SHIPD="$(npm prefix -g)/bin/shipd"     # by its full path: the environment may also carry a browser helper named shipd
if [ -n "${SHIPD_TOKEN:-}" ]; then "$SHIPD" login --token "$SHIPD_TOKEN" >/dev/null 2>&1 || echo "shipd: the token in SHIPD_TOKEN was not accepted (expired?)"; fi
"$SHIPD" whoami || true
# nested clone at the pinned commit — read both from deliverables/metadata.md
REPO=$(grep -oE 'https://github.com/[^ )]+' deliverables/metadata.md | head -1)
PIN=$(grep -oE '\b[0-9a-f]{40}\b' deliverables/metadata.md | head -1)
[ -d repo/.git ] || git clone -q "$REPO" repo
git -C repo checkout -q "$PIN"
```

Three operational differences, none of which change the loop:

- **`/tmp` does not survive the session.** `checklist`, `snapshot` and the `wait` log land there.
  The durable copy of the ledger is the pinned block in `handoff.md` — which is why Step 3 says
  to paste it there every round, and why you commit `handoff.md` before the session ends.
- **Background processes die with the session.** `scripts/olympus.sh wait` is fine *within* a
  session; a check still running when the session ends is still running on the platform. Next
  session: `probe`, not re-trigger.
- **Docker is pre-installed and works**, and it is used only when it is necessary (Step 5): the
  proof ritual runs on the host whenever the control reads green there. The GitHub
  proxy handles `git` auth; do not set `GH_TOKEN` unless the user asks.
- **The container is ephemeral, so the workspace is committed early and often** — see "GitHub"
  below. A `handoff.md` that lived only in the container has been lost with it, and the rounds it
  recorded were re-derived.

## Step 1 — Get the problem code, then confirm you have the right thing

**A handover that crosses a platform change: read the live board before touching a file.** One
workspace was authored to the pre-v2 profile (4 of 6 Nova passes, 73 tests, a 535-978 word
description) and handed over after the AI-authorship gate, the Submission Requirement v2 and the
`requirementCount` gate had landed: three of its four blocking findings did not exist when the
deliverables were written, and two whole families were cut rather than repaired. `status`, `findings
<ID> descriptionQuality` and `criteria` first; the files second.

Ask the user for the **problem code** (the challenge ID) before anything else. Do not guess it from
the directory name or a handoff log — a stale ID sends the whole loop at the wrong draft.

Then confirm. Run these from the workspace root (the folder holding `repo/`, `deliverables/`,
`handoff.md`):

```bash
scripts/olympus.sh auth
scripts/olympus.sh confirm "$ID"    # title, repo, commit, version, locked
scripts/olympus.sh sync    "$ID"    # local deliverables/ vs remote, by SHA-256
```

`deliverables/metadata.md` should name the same repo and commit as the live draft. The `sync` check
matters because it decides whether the check results you are about to read describe your files at
all. Note the platform's `task.md` is the local `Description.md`; `sync` already maps them.

**Background feedback collector (`/dd`, automatic).** `confirm` and `push` start the `dd` skill's
collector (`$SKILLS/dd/scripts/collector.sh start "$ID"`, idempotent), and every payload
this script fetches plus every trigger/push it fires is recorded raw under `~/.olympus-feedback/<ID>/`
(on the web: `OLYMPUS_FEEDBACK_ROOT="$PWD/feedback"`, committed every turn). It is a recorder only:
it never triggers anything, spends nothing, and cannot fail a round. If `collector.sh status` shows
STOPPED (reboot, fresh cloud session), run `start` again; if the hooks are missing from a freshly
updated `olympus.sh`, run `$SKILLS/dd/scripts/install-hooks.sh`. The collector is per-`HOME`: on a second
account, `HOME=<alt home> OLYMPUS_BIN=<alt wrapper>` keeps it writing to the dataset under that home.

**Running the scripts.** Synced copies arrive `-rw-r--r--` (the web container, a plugin cache): call them as
`bash scripts/olympus.sh …` and `node scripts/prechecks.mjs …`, or `chmod +x scripts/*.sh` once here. A
`Permission denied` on the first call cost three tool calls a session on another account (2026-10-12).

### Phase 0 — intake: prechecks → image, before any quality check; the Scope Gate after the loop

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names the order of the Scope Gate or Auto Review (a Scope Gate pass now unlocks the checks), that section and the script's own output win; the rest of this section stands.

Automode receives a **built problem that has just been pushed** (all four deliverables on the
platform, `sync` all `yes`). The quality-check phases (Step 3) need two platform-side gates green
first, prechecks and the image; the third, the Scope Gate, is fired **once, after the quality loop
has converged** (the user's order, 2026-10-28: the loop changes the bytes, and every gate verdict
taken before it went stale and cost a second firing). All three are yours to drive from the CLI — the portal's
own Convex actions are replayed by `scripts/prechecks.mjs` (see
[references/olympus-cli.md](references/olympus-cli.md)). Every trigger below spends platform
tokens, so each is fired at most once per push and never "to be sure".

```bash
scripts/olympus.sh intake "$ID"     # ONE read: latest precheck run + Scope Gate + image status.
#                                     Start here; it tells you which of the steps below are already done.
```

**0.1 Prechecks.** **Read `scripts/prechecks.mjs` first — mandatory.** Its header and command table
are the ground truth for how prechecks actually run (which Convex action, which stages, what spends
tokens); do not improvise CLI calls from memory. Then: if `intake` shows no precheck run for the
current version (or a run older than your push), trigger one — this is the one trigger in Phase 0
that does not need a per-run approval, because it is the entry contract of the skill; tell the user
you are firing it:

```bash
scripts/olympus.sh prechecks-run  "$ID" --force   # all 5 stages; = portal Re-run Checks → Confirm
scripts/olympus.sh prechecks-wait "$ID"           # ~3 min in all (6 max seen); 100 s a call - exit 3 = still running, the same command again
```

Then fix what it reports, in this order, **batching every fix into one push and one re-run**:

| Precheck row | Treat as | Fix |
| --- | --- | --- |
| any `fail` | blocking | fix locally, push, re-run prechecks. Take a zero-cost `fail` even when it is factually wrong (a hallucinated compile error, a "missing" requirement that is present): arguing costs a round, complying costs a line |
| `description_word_count` | a stage `fail` **above 400** since 25 Dec 2026, read live (1,000 until 24 Dec); write to 400 minus the title's words | cut whole bullets of motivation or restatement, then a rule family with its tests, never a tested behaviour's words (author cheat `cut4` for a live text over the ceiling) |
| `problem_and_test_quality` / `test_patch_alignment` ("problem contains the necessary information") | **optional** unless it reads `error` | an `error` here is a description-vs-test *contradiction* — fix by stating; a `warning` gets the missing interface name only when a tested requirement has no anchor, else record the decline. A hint that contradicts a test lands here as "spec/test conflict": a hint is a spec edit |
| `dockerfile_validation`, `test_patch_format` | **stochastic on identical bytes** | one sanctioned re-run; never rebuild the image for a `dockerfile_validation` flip; a `test_patch_format` complaint that base mode runs a newly-added test is real — move the test to `new` mode (and expect `before_f2p_unexpectedly_passing` if it is green without the solution) |
| every other `warning` | advisory | take the cheap ones in the same push; decline the rest in `handoff.md` with evidence |

Phase 0 prechecks are green when **no row reads `fail`** (readiness counts *stages*: `5/5 passing`;
a `warning` stage counts as passing). **Any push stales prechecks and the Scope Gate**, whatever it
touched — so the pair is recaptured once at the end of a batch of pushes, in that order, and always
before Auto Review, which refuses while either is stale. `prechecks` prints only settled stages: a
run still `pending` looks clean, so confirm with `intake`. `prechecks.mjs run` regularly outlives the
tool timeout (exit 143, or `prechecks-run` printing FAILED with an empty error): the trigger landed —
read `show` before retrying.

**0.2 Scope Gate: read it here, fire it after the loop.** Read it from `intake`. It is **not
triggered in Phase 0**. `scopegate-run` refuses until the quality loop has converged (the user's
order, 2026-10-28): every quality check completed, fresh and PASS, `solutionQuality` at 3/3 (Fully
Met on both criteria), `verifyFairness` PASS with at most two coverage suggestions (the user's rule,
2026-11-04; `olympus.sh fairness` prints COVERED n/N and the partial requirements) and
`taskQuality` PASS - `olympus.sh next` prints a `Scope Gate:` line that says CONVERGED or lists what
is missing. Then, after prechecks are green and fresh (the portal's own precondition):

```bash
scripts/olympus.sh scopegate-run  "$ID" --force   # ask first: spends tokens; refused before the loop converges
scripts/olympus.sh scopegate-wait "$ID"           # ~9 min in all (12 max seen); 100 s a call, exit 3 = again; exit 0 shows verdict + findings
```

`drop` is terminal for the draft as specified — bring the findings to the user; do not iterate the
description against the gate. `pass` with `fresh: true` is done for this version. **Every push
stales it** (the earlier "only description or repo changes" rule was wrong and cost a refused
`autoReview` per round); recapture it after the batch, after prechecks, and again only once the
loop has converged on the new bytes. Fire `scopegate-run` straight after `prechecks-run` and it may
refuse "already in flight" — on some boards the precheck run kicks the gate itself — so read
`scopegate-wait` before retriggering. The one exception: a board that refuses quality triggers with
`Run and pass the Scope Gate before running checks` (`run-one` prints the hint when it sees that
refusal) gets its first firing early, `scopegate-run "$ID" --force --early`, once; every later
firing follows the convergence rule.

**0.3 Image.** `intake` reports one of `BUILD / REBUILD / BUILT / WAIT / FAILED / BLOCKED`:

```bash
scripts/olympus.sh build-run  "$ID" --force   # BUILD or REBUILD only; ask first — this is the portal's Rebuild
scripts/olympus.sh build-wait "$ID"           # 2–13 min seen (platform cap 50); 100 s a call, exit 3 = still building, the same command again; exit 0 only on BUILT. Phase-0 paperwork between two calls
```

`FAILED` means the Dockerfile is wrong for the current inputs: read `verifyBuild`'s `buildLog`
(`artifact`), fix **all** Dockerfile defects you can find in one edit (each rebuild is the most
expensive single trigger on the platform), push with `--with-dockerfile`, build again. `BLOCKED`
(`canBuild: false`) is a platform-side refusal — report it verbatim and stop. Three build facts:
the cap is 50 minutes (`Image build exceeded 50m timeout` — a warm-up step that compiles the
world must go); `rebuildSafe` fails on a `${VAR}` inside a fetch URL (the hermetic rebuild does not
expand it — inline the value); and until the first build every `checks run` refuses with `No image
built yet - click Build Image under the Dockerfile field`. **Before the first image exists, Dockerfile
findings are free** — take every precheck and Scope Gate remark about it now, because after the
build the file is frozen against everything but evidence (Step 7).

**Phase 0 is done** when: no precheck `fail`, image `BUILT`; the Scope Gate reads whatever it reads
until the loop has converged, when it is fired once (0.2). Record the three results in `handoff.md`'s
pinned block, then proceed to Step 2/3 — the four-phase quality loop below is **unchanged** by
anything in this section.

```bash
scripts/olympus.sh probe     "$ID"    # which quality checks you are allowed to fire right now
```

The probe output is the permission list. A check that probes WAIT is in flight; one that probes PUSH
has already judged the live version. Only RUN rows are yours to trigger — and every trigger spends
platform tokens, which is the budget this whole loop is optimised around.

**Phase 0.4 — the environment probe (2026-10-13, from four approvals on another account).** Before the first batch,
run the repository's documented test command - the one a solver will reach for (`gulp unittestcli`, `cargo nextest`,
`go test ./...`) - inside the image with `--network none`, and time it and watch its memory against the platform's
hidden-suite guard: a 1,785 s wall clock and a memory kill, both graded as fails. A command that downloads fixtures
blocked about 30 minutes in the sandbox, cost two infra Nova runs and two single-run replacement batches, and
`environmentBlocker.detected` read true on 14 of 14 runs while `noEnvBlocker` still passed (the criterion keys on
`agentBlameUnfair`): the readiness row is not the signal, the run findings are. When a discriminator depends on the
image (system tzdata, locale, fonts), read the base OS from `olympus.sh artifact <ID> verifyBuild buildLog` and verify
the reference with that resource hidden and present. A Rust repository whose `rustfmt.toml` uses unstable options
needs a pinned nightly with rustfmt in the image (three environment notes on one problem); the missing
`apply_patch` helper on PATH is the platform's and only costs the solver time.

### Token budget — the rules that bind every phase

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names a price, Auto Review or the FP check (the prices are in point 9 above and in `references/platform-v4.md` section 6), that section and the script's own output win; the rest of this section stands.

Platform tokens are the scarce resource; wall-clock is cheap. Apply these everywhere, Phase 0
included:

1. **One read, many decisions.** `intake`, `checklist`, `probe`, `status` each hit the platform once
   and answer several questions. Never poll in a tight loop; `wait` commands already back off.
2. **Batch before every trigger.** Collect every finding from the last round, fix all of them
   locally, prove them (Step 5), push once, trigger once. A trigger that follows a one-line fix is
   a wasted trigger if a second fix was already known.
3. **Never re-fire a DONE row.** `checklist` DONE = completed / PASS / not stale. The probe rule
   refuses it; do not `--force` past it for reassurance. Sampling a stochastic panel is not fixing.
4. **Trigger the narrowest thing that answers the question.** One `run-one` over `run-phase` when
   only one check is stale; `prechecks` (read) over `prechecks-run` when the inputs did not change;
   never `run-all`.
5. **The image is the most expensive trigger; the Dockerfile is frozen accordingly — against
   casual edits, not against evidence.** Fold every Dockerfile fix into one edit and one rebuild;
   never rebuild to "see if it passes now". Before the first image exists, take every Dockerfile
   finding for free. After it, the freeze reopens on exactly three signals: a `dockerfile`
   advisory that names grader mechanics (repository modification, `git init`, provenance), the
   uid-4242 / offline hazard in `verifySolution`'s message, or a rollout batch faulting `infra`
   on the image (`fatal: not a tree object`, root-owned `/app`). Everything else is declined with
   an in-image probe logged beside the decline.
6. **Stop at the stop condition (Step 8), not at an extra green.** A converged loop plus one
   speculative re-run is a worse outcome than a converged loop.
7. **Nothing is pushed while `autoReview` or a rollout batch is in flight.** Both are discarded
   by a push; a review costs ~20 minutes, a batch ~30 and its tokens. Hold the push, finish the
   local proof, push once the board is quiet. A tests/solution-only push *after* a completed batch
   is the one push the platform forgives: it then offers a **re-eval** of the preserved solver
   patches (`scripts/olympus.sh reeval`, Phase 5) in place of a fresh batch; a description or
   Dockerfile edit gets no offer — until the description is reverted byte-exact to an earlier
   batch's, which re-offers that batch (history back to 100 runs). **The FP check is the
   exception to the hold**: a check in flight over an OPEN ledger row is voided by pushing the
   closure at once. Eight tokens and a stale check cost less than the FALSE_POSITIVE it was about
   to return (one fix was held because the check "was already in flight at 8 tokens"; the verdict
   was the hole the held fix closed).

Report the confirmation to the user in a few lines — title, repo, commit, version, and whether local
matches remote — and get their nod before you start. If they mismatch, say which side is ahead and
ask which is authoritative; do not silently overwrite either.

**Measure, never guess (2026-10-13).** `olympus.sh tokens <ID> [event]` reads the balance (a free read:
`contributorTokens.getBalance`) and appends `fp/token-log.tsv`; run it at session start, before every spend and after
every landing, so the budget is a number, not an estimate. Prices measured on four approvals on another account:
a 2-run Vega batch 16, a 2-run Orion 12, 4 Nova 16 (the full 4 + 4 + 4 is 72), Auto Review 10 at the fire plus 4 at landing, prechecks 8.5, Scope Gate
0.5-4, the FP check 8, a re-eval 7 for 4 runs, `descriptionQuality` 4; a push's recapture (prechecks, the staled
checks, Scope Gate) 15-50, which is where a drive's tokens go. Those four drives cost 1,600-2,900 tokens of balance
each, batches included, over 23-32 hours and 7-20 pushes. A 400-token drive (`DRIVE-TO-APPROVAL.md`) is one strong
batch, one re-eval, one FP check, one Auto Review and a few checks: it holds only when the first strong batch lands
in band, so the replay-predicted re-eval (7) replaces a fresh batch (32) whenever the description is unchanged.

### `handoff.md` needs a pinned standing block, from round one

The standing block also records this: **a Dockerfile is frozen against casual edits, not against
evidence.** The freeze exists so the board is not invalidated for cosmetic reasons; it must not
become a reason to leave a reproduced defect in the image. And a `dockerfile_validation` warning
is declined only with an in-image reproduction or refutation logged beside the decline — never on
reasoning alone (see references/check-playbook.md).

"Read `handoff.md` before touching anything" does not survive a long engagement, and every run that
reported back said so. Three runs ended at 1,332 / 2,010 / 2,351 lines; all three stopped being
readable end-to-end around 1,200 and stayed useful only because of a block of standing tables at the
top. One run that invented that block at round 11 rather than round 1 then **undid a round-23 ruling
at round 39**, costing two check cycles and a defect that shipped — the ruling was 600 lines back
under a heading containing none of the words it would have grepped for.

So, before anything else: create or verify a **pinned block at the very top of `handoff.md`**, capped
at ~40 lines, above the turn-by-turn narrative. It holds only what binds every future round:

```
ACTIVE_FAILING_TARGET: none
```

Replace `none` with the one failing quality-check key before its repair. Do not change it merely
because an edit made the row stale; change it only after that key reads fresh PASS, then select the
next failure or restore `none` for the one-pass final certification sweep.

| Standing decision | Reason | Set at |
| --- | --- | --- |
| `test.patch` touches new paths + `test.sh` only | agent run reset the suite to 0/46 | turn 23 |
| Dockerfile off limits | user instruction | turn 4 |

| Declined suggestion (area) | One-line reason | First declined | Re-raised by (count) |
| --- | --- | --- | --- |

| Measured impossibility (class) | Proof (command + result) | Set at |
| --- | --- | --- |

| Host quirk | Workaround | Note |
| --- | --- | --- |

The re-raised column is a trigger, not a tally: **the third raising of one declined item by any
panel means the description gets a clause** (see "When two panels contradict each other"). The
impossibility table records classes proved structurally untestable — an error-test whose input the
baseline already rejects, an assertion the pinned commit already satisfies — so a later panel's
re-suggestion is answered by grep, not by re-deriving.

**Re-read the block every round; grep the body.** And before pushing any change that *moves content
between deliverables*, run `git log --oneline -- deliverables/ | head -40` and look for a commit that
did the reverse. That one command is the only thing that caught the round-39 regression.

## Step 2 — Ask before pushing, unless nothing in the change needed judgment

**Default: ask.** Show what changed and why, then wait. The exception is narrow and exists so the
loop does not stop to ask permission for work that involved no decision — a push is silent only when
you made **no judgment call** producing it.

| Push without asking | Ask first |
| --- | --- |
| Re-pushing unchanged files to clear a `sync` mismatch | Any `Description.md` edit — a cut, a new clause, a reworded requirement |
| Regenerating a patch whose content is byte-identical | Adding, removing or rewriting any test |
| A repair whose *form* the user already approved this session, applied to a new instance of the same class | Any `solution.patch` change |
| A fix the user explicitly directed ("do everything in this file") | Choosing between two valid repairs |
| | Declining a coverage suggestion, or reversing an earlier recorded decision |
| | **Anything touching the Dockerfile** — always, no exceptions |

The test is not "is this change small" but "did I decide something a reasonable person might have
decided differently". Weakening an assertion the fairness panel flagged, in the way the panel
implied, after the user agreed to that approach last round — mechanical, push it. Choosing *which* of
two weakenings to apply, or deciding a flagged assertion is actually fair and defending it —
judgment, ask.

When you ask, make it answerable in one line: name the files, name the finding each change responds
to, and say what you decided. Do not paste diffs unless asked.

Record in `handoff.md` which pushes were asked and which were mechanical. If the user pre-approves a
class of change ("weaken any status-code assertion the panel flags"), that class becomes mechanical
for the rest of the session — log that too, since it is the kind of standing permission a later round
will need to know about.

The Dockerfile sits outside all of this: `push` excludes it unless you pass `--with-dockerfile`, and
that flag is only ever justified by an explicit approval in the current session.

Two standing instructions that override any approval: **no push while `autoReview` or a batch is
in flight** (rule 7 above), and **a pre-approved class is still filtered through the fairness
test**. "Implement every suggestion" as a standing order produced two reverts in the very next
round from the same panel; the approval covers the *decision to implement*, not the assertion's
fairness.

## descriptionQuality — two blocking gates hide behind a positive summary line

`findings <ID> descriptionQuality` prints a READ FIRST line before the output, because the two gates
that block are invisible in `summary` and `reviewSummary` (both stay positive while they block) and
a FAIL with `majors 0` and `minors 0` is one of them:

- `evaluation.aiDetection` - `fractionAi` against 0.5, `blocking: true` above it. Deterministic on
  identical bytes, chaotic under edits. Thirteen agent-written texts of one contract read 1.0 in
  every shape the skill knows; the author's own hand-written ticket read 0. The counter in
  `fp/dq-rolls.tsv` (every completed run, written by every `status`/`next`) makes the stop
  mechanical: `run-one` refuses a third AI-blocking roll since the last PASS. The next lever is the
  author's draft (author `pr3s` step 0), then deletion only - never a rewrite.
- `evaluation.requirementCount` - `blocking: true` with no count and no threshold, also as
  `verdictBasis.requirementCountBlocking`. It counts **obligations, not words**: the
  `description_word_count` precheck on the same problem read `327/1000` pass. A 557-word text with
  about 26 obligations blocked; the same text with whole families deleted (each with its tests and
  its reference code, survivors re-read for dangling references, `cutcheck` on the deleted
  identifiers, the title checked) passed at 322 words and 8 obligations on one probe. There is no
  contest path. One engagement folded eighteen per-flag rules into one sentence - "the dry run prints
  what the real run would, flags and failures included" - and passed; a parity oracle is one
  obligation that the tests can still fan out from.
- `status` marks the row `FAIL+RC` / `FAIL+AI`; a passing text is frozen bytes (the over-specification
  minor on it is left alone).
- **A prose-only cut does not move `requirementCount`** (2026-10-12: one problem cut 347 to 273 words in
  two deletion-only passes with every test kept, blocked both times; the cut that works removes a
  sub-feature with its tests and code). `run-one descriptionQuality` refuses a re-roll while `test.patch`
  is the same bytes the blocking roll judged (`--force` overrides). When every remaining cut touches the
  core, ask the user which feature goes, with the test count each option removes.
- **The description is the prompt the solver is handed** (the user's rule, 2026-10-12): plain prose that states
  the ask and the behaviour, never a bulleted, numbered or labelled list of requirements. `push` runs author's
  `descstyle.py shape` and refuses a text that is not ACCEPTED-SHAPED (`--no-shape` with the reason in
  `handoff.md` is the only way round it).
- **An agent's plain-prose rewrite can still read AI 1.0** (one did, twice, after a rescope). At the first
  AI block after a rewrite, hand the user a facts sheet (`descstyle.py ledger` plus the test names) and
  ask for the description in their own words; do not roll a second agent text. The one roll that goes up
  first is the Phrasly pass (author `hum4`, 18 Dec 2026; two Phrasly rolls at most, see Shipd check spending).
- **`too_prescriptive` is also a content major, not only the AI gate** (gVisor #13688, 7 Dec 2026). Three agent
  texts of 324, 268 and 204 words failed with `aiDetectionBlocking` false: "This description is too prescriptive -
  focus on behavior instead of implementation details." The majors named the openers and a list of creating calls
  and filesystems. The 95-word text that passed was modelled on approved prompts: the symptom in first person, a
  shell session showing the observed result against the expected one, one parity sentence, one exception. After the
  first such fail on an agent text, repair what the major names, run the Phrasly pass on the result
  (author `hum4`, 18 Dec 2026), then ask the user for their words with a facts sheet (since gVisor #5270, below), or
  model the text on an approved prompt: the accepted
  `Description.md` under "Accepted deliverables" in the gVisor #13688 (108 words), InvokeAI #9738 and InvokeAI #10056
  case files (`references/approved-*.md`). The short shape fit because one parity sentence grounded every test; before cutting to it,
  list the tests each dropped sentence anchors. Under a parity prompt, drop tests that contradict a literal sentence,
  even when they match the real system.
  [Case, lesson 4](references/approved-gvisor-13688.md#4-task-prompt-quality-passed-a-95-word-first-person-bug-report)
  gVisor #5270 (8 Dec 2026) is the third gVisor case after #3630 and #13688: three agent texts failed `too_prescriptive`
  (the third with quotes tiling the whole text, down to "TCP is different."; 12 tokens expected, 4 a round), and the
  user's own 349 words passed first time
  ([case](references/approved-gvisor-5270.md#task-prompt-quality-passed-only-on-the-users-own-words)).
- **The accepted v2 corpus (2026-10-12, author `references/accepted-v2-corpus.md`)**: all seven accepted
  descriptions are plain prose in a maintainer's voice - 181-388 words, no bullets, labels or code pointers,
  slips kept - and passed both gates; `requirementCount` passed csvkit's twenty detail rules and failed
  docetl's five sub-features, so read it as "one coherent ask". `descstyle.py shape` is the check; `windows`
  is informational. Size is not taken from that corpus: small problems stay the profile.

**The count gate, reconciled (2026-10-13: four approvals on another account plus our two transcripts).** It is
edge-stochastic on identical bytes - three confirmation re-runs of a FAIL on text that had passed, three passes - so
`run-one` and `next` now fire ONE confirmation re-roll by themselves when `fp/dq-rolls.tsv` and the push ledger show
the same bytes passed before (no `--force`). After that one roll is allowed on a changed description with the same
tests, meant for deleting sentences that restate a rule another sentence or the repository already carries and anchor
no test (278 -> 242 words cleared the gate that way, tests untouched); our two deletion-only cuts of sentences that
were not restatements blocked twice, and after that roll only a `test.patch` change reopens the gate (the family cut,
author `cut8`). Before cutting any sentence list the tests that cite it and keep or cut the pair: two count cuts on
one problem each orphaned a test, fairness ruled them unfair, the tests went, and the second deletion became the
false positive. A hint costs one sentence elsewhere. The hand count ceiling sits near 25 clauses (six drafts measured
on the other account; one text blocked at a hand count of 26) beside our reading that several distinct sub-features
block. **The AI gate**: a standalone new sentence flipped a fractionAi-0 text to 1.0; the same words folded as a
seven-word clause into an existing sentence stayed at 0, and a one-word strengthening stayed at 0 (langium); a hand
clause read 0.75, a humanized one-paragraph splice 1.0, the author's whole draft 0 (pdf.js). Edits are clauses inside
existing sentences, one reword, then stop.

## Step 3 — Run the checks in four phases, spending as few platform tokens as possible

> The grouped launch sequence below is historical. Follow [Shipd check spending](#shipd-check-spending-2026-11-24) for the current four-check order, prerequisites and fresh-pass reuse. The criteria-v4 flow above identifies the current gates and replaces the old Auto Review and FP stages.

Every trigger costs platform tokens. The phase design below exists to fire each check **as few
times as the platform's own state allows** — once for most of them, repeatedly only for the two that
drive the convergence loop. Within a phase checks go together; across phases you wait. And whatever
the phase, **every result is read independently, per check** — a phase is a trigger group, never a
pass/fail unit. "Phase 1 came back" is not a finding; `verifyTests FAIL` is.

| Phase | Checks | What it is for |
| --- | --- | --- |
| **1 SWEEP — once per version** | `verifyFairness` `solutionQuality` first, then `verifyFlakiness` `verifyBuild`* `verifyTests` `verifySolution` `taskQuality` `descriptionQuality` | Everything except `environmentQuality` (never), fired once, **individually** (`run-one` per key, never `run-all`). **The two quality checks fire first and get their own watch** (the user's order, 2026-11-04): right after the sweep is fired, start `scripts/olympus.sh qwatch "$ID" --for 540` in the harness's background; it returns the moment `verifyFairness` or `solutionQuality` lands, printing the coverage readout (COVERED n/N, the partial rows) or the two levels with their findings, and the fix starts **then**, locally, while the other six are still running - edit, `twobytwo`, `testgate`, `lintgate`, the exclusion sweep, `handoff.md`. The push waits for the board to go quiet (`push` refuses while a check is in flight, because a push stales it with its tokens spent; `--now` is the user's word), then `run-one` re-fires only the two. When `qwatch` returns for one, start it again for the other. Its output is the **checklist** (below). A second sweep on the same version is refused; after a `test.patch` push the board is stale and `next` re-lists it — fire the RUN rows, that is the fact map working. *`verifyBuild` is absent on some boards, and on others absent until the Scope Gate has passed. On a board whose keys do not exist yet, `run-phase 1` needs `--force` (absent keys are never-run). |
| **2 SOLVE** | `verifySolution` | Only if the sweep left it red: fix the contract, re-fire it alone until green. (`verifierIncompleteness` is never run — see the standing policy.) |
| **3 LOOP** | `verifySolution` + `verifyFairness` + `solutionQuality` | The convergence loop, and the only checks that fire repeatedly. Each pass starts with `qwatch` in the background (the two quality checks are the fix work; `verifySolution` is read when `wait` ends). Each pass: fix every ruling, fix every `solutionQuality` finding (`scores` — target `Fully Met` on both criteria), implement every **fair** coverage suggestion, decline the unfair ones, push, re-run *only what the push staled* (fact map). `solutionQuality` runs independently of `verifySolution` now: re-fire it **only after a `solution.patch` push**, never while the solution is unchanged. **Read the fairness result before firing anything downstream** — a ruling changes test bodies, which re-stales the trio. `taskQuality` and `descriptionQuality` do **not** re-fire in this loop once they have passed, however stale the fact map says they are — they wait for phase 4 (token policy). Repeat until `verifyFairness` reads PASS with **zero coverage suggestions** (only recorded declines may remain) and `solutionQuality` reads `Fully Met` on both criteria. Suggestions of the five shapes that become the tests-band Medium at review - a tie among ranked candidates, a transition reachable from a second trigger source, a named helper exercised for one return value only, an enum without its case variant, an ordering asserted on one of two listing surfaces - are always implemented in this round (a band point each); nothing is added after the probe. |
| **4 FINAL — staleness sweep** | `solutionQuality` only if stale → `descriptionQuality --final` → `taskQuality --final` (both held since their first PASS; re-fired here once) → `next`'s remaining RUN rows | After the loop converges, `verifySolution` is green and fresh, and `solutionQuality` reads `Fully Met` on both. A `solutionQuality` record left stale by a description-only push is re-fired here once — the Auto Review gate needs every quality check fresh. Then Phase 0 recapture (`prechecks-run`, then `scopegate-run` - its one firing, which the script refuses until this convergence holds) and `autoReview`, in that order — the gate wants 5/5 fresh, the gate fresh, 7/7 fresh, nothing running. Rollouts the moment `gate` prints GO (a fresh `approved`, any bands) **and `fp/ledger.tsv` holds no OPEN row**: a prose-stated hole known before the probe is closed before it, when closing it costs no cohort. |

The order that closed boards without a wasted trigger, verbatim from the engagements that
converged fastest:

```
push → wait for WAIT rows to register → verifyTests / verifySolution / verifyFairness / verifyFlakiness
     individually → read fairness → taskQuality + descriptionQuality (+ verifyBuild if stale)
     → solutionQuality after every solution.patch push (loop)
     → descriptionQuality --final, taskQuality --final (held since their first PASS) → prechecks-run → scopegate-run
     → autoReview → HUMAN REVIEW / approved, any bands (`gate` GO) → `pregate` GO → the strong probe (2 Vega + 2 Orion, evaluator Orion)
     → read it (`criteria`): the stronger codename (a pass; with none, Vega) gets 2 more and must read 1 of 4 (over 25 % = 2emh) → the other gets 2 more and must read 0 of 4 (a second solver = 2emh against the weaker path; both 0/4 = 2hld) → 4 Nova at once on the same bytes (`rollouts-run` again; it reads the server rows itself) → read them: a Nova pass = 2emh now; a near miss = 2emh now; the average at or under 400K = 2ctx now → `replay` + the shadow panel on the strong pass (`probe-run`)
     → every row passes (Nova 0/4 above 400K, one of Orion / Vega 1/4, the other 0/4; 12 working): autoReview once more, BEFORE the FP check (never between batches; `tick` fires it, `fpgate` refuses the check while it is owed) → `autoreview-wait`
     → `fpgate` GO → `fp-run` on the pool together → `fpverdict`: CLEAN or CAVEAT = APPROVED (the final goal, and a freeze; `gate` reads HOLD from here)
     → FALSE_POSITIVE, or an OPEN row: the re-eval route - `newversion` → the class repaired in test.patch / solution.patch only → fresh autoReview → `reeval-run` (the pool re-graded) → autoReview once more → `fp-run`
     → by state: 2hld when Orion and Vega both read 0/4 (an infra gap is refilled by the same plan first) / 2emh on a pool over 25 %, a Nova pass or a second solver / one strong codename at 1/4 with the other at 0/4 is done
     → (false_positive: fix → back to the top of this chain) → submit (user) → DONE (status accepted / `accepted_as_final`): nothing fires
```

**Failing-first, the user's rule (2026-10-11), is what `next` prints.** After a push that answers a
FAIL, fire only the check that failed; the passed checks the push staled read HOLD until no row
reads FAIL, then they join the sweep in one go (`--final`). The exception is a changed description: Task Prompt Quality judges the new text before the sweep. With no active failing target, run it first (`run-one <ID> descriptionQuality --target`). While another key is the active target, `next` holds it ("repair X first") and `run-one` refuses it; never route around that hold. Name the stale Task Prompt Quality in the push report and let the user fire it on the page, or settle the order with them (point 6, Apicurio #7668 lessons). If it fails, it becomes the only paid target. The description change may share the repair upload; what failed in Apicurio #7668 was leaving its check to the sweep: two small edits that rode with a Verify Solution fix failed the requirement count five hours later, after Solution Quality and Test Quality had run on that text. One engagement's board: `verifySolution`
alone after a test fix, `solutionQuality` alone after each solution fix, then the rest - and `next`
now refuses the other order. A FIX row is a check that failed on inputs unchanged since it ran
(the push ledger): the description gate returns the same verdict on identical bytes and the judges
re-roll, so the only move is a fix and a push.

When the push added or renamed tests, **prechecks first**: the f2p/p2p capture happens there, and
`verifySolution` graded against a stale capture reports phantom failures.

```bash
scripts/olympus.sh probe     "$ID"      # always first — see the probe rule above
scripts/olympus.sh run-phase "$ID" 1    # SWEEP
scripts/olympus.sh wait      "$ID"      # foreground, 100 s a call; exit 3 = still running -> the same command again
scripts/olympus.sh checklist "$ID"      # the ledger — copy it into handoff.md's pinned block
scripts/olympus.sh run-phase "$ID" 2    # SOLVE
scripts/olympus.sh wait      "$ID"
#   ... loop ...
scripts/olympus.sh run-phase "$ID" 3    # verifySolution + verifyFairness + solutionQuality (probe rule prunes PASSed)
scripts/olympus.sh wait      "$ID"
scripts/olympus.sh fairness  "$ID"; scripts/olympus.sh scores "$ID"
#   fix, implement, decline, push, repeat phase 3 until fairness PASS with ZERO suggestions and Fully Met x2
scripts/olympus.sh checklist "$ID"      # what flipped while you were looping?
scripts/olympus.sh run-phase "$ID" 4    # FINAL staleness sweep: solutionQuality only if stale (probe rule)
scripts/olympus.sh run-one   "$ID" <each RERUN row>
scripts/olympus.sh wait      "$ID"
```

`run-phase` honours the probe rule inside each phase: a check that probes WAIT or PUSH is skipped
with the reason, so the same phase command re-triggers only what actually needs re-triggering.

### How to run each check — the exact commands, one table

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names `taskQuality`, `environmentQuality`, `autoReview`, the FP check or human review (`olympus.sh how <ID>` prints the current card), that section and the script's own output win; the rest of this section stands.

Chats have hand-written `olympus checks run --check=<key>` from memory, fired `run-all`, read a
phase as a verdict, skipped `wait` and read the previous record, or looked for a `scopeGate` check
key. None of those is how a check runs here. Every trigger goes through the four commands below,
in this order, from the workspace root, with `$OLY` / `$PRE` resolved once per session (top of
this file):

```bash
scripts/olympus.sh probe-one "$ID" <checkKey>   # 1. FREE. Prints RUN / WAIT / PUSH / DONE. Anything but RUN: do not trigger.
scripts/olympus.sh run-one   "$ID" <checkKey>   # 2. Triggers exactly one key (tokens). Refused unless it probed RUN.
scripts/olympus.sh wait      "$ID"              # 3. Foreground, 100 s a call. Exit 0 = done. Exit 3 = still running: the same command again.
scripts/olympus.sh findings  "$ID" <checkKey>   # 4. That key's verdict + full output. Then `checklist` for the ledger row.
```

**The card: `scripts/olympus.sh how "$ID"` prints these four lines for every check, with the ID
filled in; `how "$ID" <check>` prints one.** It is the answer to "how do I run X" - read it off the
command, never from memory:

```
$ scripts/olympus.sh how "$ID" verifyFairness
verifyFairness
    probe    olympus.sh probe-one <ID> verifyFairness
    trigger  olympus.sh run-one <ID> verifyFairness
    wait     olympus.sh wait <ID>
    read     olympus.sh findings <ID> verifyFairness
```

| Check | Probe (free) | Trigger | Wait | Read |
| --- | --- | --- | --- | --- |
| prechecks | `prechecks` | `prechecks-run --force` | `prechecks-wait` | `prechecks` |
| scopeGate | `scopegate` | `scopegate-run --force` | `scopegate-wait` | `scopegate` |
| imageBuild | `build` | `build-run --force` (ask the user first) | `build-wait` | `build` |
| verifyBuild, verifyTests, verifySolution, verifyFairness, verifyFlakiness | `probe-one <key>` | `run-one <key>` | `wait` | `findings <key>` |
| taskQuality, descriptionQuality | `probe-one <key>` | `run-one <key>`; after its first PASS only `run-one <key> --final` | `wait` | `findings <key>` |
| solutionQuality | `probe-one solutionQuality` | `run-one solutionQuality`, after every `solution.patch` push | `wait` | `scores`, `findings solutionQuality` |
| environmentQuality | `probe-one environmentQuality` | `run-one environmentQuality`, only after a Dockerfile change | `wait` | `findings environmentQuality` |
| autoReview | `probe-one autoReview` | `run-one autoReview` | `autoreview-wait` | `gate`, `findings autoReview` |
| rollouts | `gate`, `pregate` | `rollouts-run` | `rollouts-wait` | `rollouts` |
| reEval | `reeval` | `reeval-run` | `reeval-wait` | `rollouts` |
| fpCheck | `fp`, `fpgate` | `fp-run` | `fp-wait` | `fpverdict` |
| verifierIncompleteness | - | never | - | never |

Every cell is `scripts/olympus.sh <that> "$ID"`. One key per trigger. The long table below says
when each one may fire and what it costs.

`run-phase "$ID" 1|2|3|4` is the same thing for a phase's keys at once — it still probes each key
and still needs `wait` and a per-key read afterwards. One key per CLI call: repeated `--check`
flags are not additive. `run-all` is never used.

| To run | Kind | Trigger | Wait | Read |
| --- | --- | --- | --- | --- |
| Prechecks (5 stages) | Phase 0 gate, not a check key | `scripts/olympus.sh prechecks-run "$ID" --force` (`--dry-run` = free preview) | `scripts/olympus.sh prechecks-wait "$ID"` | `scripts/olympus.sh prechecks "$ID"` |
| Scope Gate | Phase 0 gate, not a check key (`--check=scopeGate` does not exist) | `scripts/olympus.sh scopegate-run "$ID" --force` (prechecks fresh and passing first) | `scripts/olympus.sh scopegate-wait "$ID"` | `scripts/olympus.sh scopegate "$ID"` |
| Image build | Phase 0 gate | `scripts/olympus.sh build-run "$ID" --force` (ask first — the most expensive trigger) | `scripts/olympus.sh build-wait "$ID"` | `scripts/olympus.sh build "$ID"` |
| `verifyBuild` `verifyTests` `verifySolution` `verifyFairness` `verifyFlakiness` `taskQuality` `descriptionQuality` | quality check keys | `run-one "$ID" <key>`, or `run-phase "$ID" 1` (sweep) / `2` (`verifySolution`) / `3` (loop trio) | `wait "$ID"` | `findings "$ID" <key>`; fairness also `fairness "$ID"`; `verifyBuild` has no `verdict` — `status == completed` is the pass |
| `descriptionQuality`, final sweep | same key, held after its first PASS **even when stale** (token policy) | `run-one "$ID" descriptionQuality --final` | `wait "$ID"` | `findings "$ID" descriptionQuality` |
| `taskQuality`, final sweep | same key, held after its first PASS **even when stale** (token policy) | `run-one "$ID" taskQuality --final` | `wait "$ID"` | `findings "$ID" taskQuality` |
| `solutionQuality` | quality key; sweep + loop; independent of `verifySolution` | `run-one "$ID" solutionQuality` **after every `solution.patch` push** (never while the solution is unchanged; a stale record with no solution change is cleared once in `run-phase "$ID" 4`) | `wait "$ID"` | `scores "$ID"` (`level` strings, no numeric score; target `Fully Met` x2) |
| `verifierIncompleteness` | **never** — ignored by policy | do not trigger (`run-one` refuses; `--force` only when the platform names it as the blocker) | — | do not read |
| `environmentQuality` | key; fires only after a Dockerfile change or on request | `run-one "$ID" environmentQuality` | `wait "$ID"` | `findings "$ID" environmentQuality` |
| `autoReview` | key, **gating** | `run-one "$ID" autoReview`, after the prechecks + Scope Gate recapture with nothing stale (its refusals are work lists) | `readiness "$ID"` until the row settles — the key vanishes from the board while it runs, so `wait` cannot see it | `bands "$ID"` (outcome + three bands + `ROLLOUTS: GO` / `NO-GO`); `findings "$ID" autoReview` for the findings |
| Rollouts | not a check; Phase 5 | `gate "$ID"` must print GO (HUMAN REVIEW, or Auto Review approved — any bands), then `rollouts-run "$ID"` (standing-authorised — no check-in; the strong probe of 2 Vega + 2 Orion first, run again for the stronger codename's 2 more (1 of 4), again for the other's 2 more (0 of 4), again for 4 Nova - evaluator Orion; refuses while a re-eval is offered and on every HOLD: TOO EASY, CONTEXT SHORT, TOO HARD, MEASURING, every row passing) | `rollouts-wait "$ID"` | `rollouts "$ID"`, `criteria "$ID"` |
| Re-eval | not a check; Phase 5; the portal's **Re-eval N** button | `reeval "$ID"` reads the offer (free; `gate` prints it too). When `eligible` — a run among the last 100 whose description / Dockerfile / commit equal the current version's; `reason` says why not otherwise — `gate` GO prescribes `reeval-run "$ID"` in place of `rollouts-run` (standing-authorised — no check-in; the preserved solver patches re-graded at 30 % of the fresh price, no fresh batch) | `reeval-wait "$ID"` (or `rollouts-wait`) | `rollouts "$ID"` (the `reeval-*` runs are the pools on the current bytes), then `node "$PRE" fp "$ID" --json` — the FP check needs a re-run once new passes land |
| Replay | not a check; Phase 5; free | `replay "$ID" "$PIN"` after every batch or re-eval with a pass (`--all` before any push of a new test: the prediction; `--probes <patch>` for reserve tests, cut tests and earlier judge probes; `--image <img>` to run as the platform does) | — | its own output + `fp/replay.tsv`; the reference is replayed first as the control and must read green |
| Sentences and grid | local; free; from authoring on | `sentences` prints every sentence with its id and kind; `fp/grid.tsv` holds one cell per sentence per axis | — | `gridcheck` |
| Mutants | local; free; **once the problem reads HUMAN REVIEW, before the first batch** (the user's order, 2026-10-28: the loop changes the patches, so the long scan is not run before review - `mutscan` refuses until `gate` reads HUMAN REVIEW or later; `--early` overrides), then again after every later change to `test.patch` or `solution.patch` | `mutscan "$PIN" [--max N] [--jobs N] [--fresh] [--image <img>] [--id <ID>]` (a worker pool, a time budget read off the control run, a result cache: `fp/mutants/cache.tsv`; the ID from `--id`, `OLYMPUS_ID` or `fp/problem-id`, which `push` and `pregate` write); `mutadd <name> <patch>` for a hand-written mutant (a design bug, a review finding as code) | — | its own output + `fp/mutscan.tsv`; every SURVIVED is a ledger row carrying `mut:<id>`; `nobuild` is not a kill |
| Local cohort | local; free; before the first batch | blind solvers write `fp/solvers/<name>.patch` from `Description.md` and the pin only, then `replay-local "$PIN" fp/solvers` | — | `fp/solvers/replay.tsv` |
| Wrong designs, second design | local; free; before the first batch | three to six complete wrong implementations in `fp/wrong/`, one correct implementation on another design in `fp/alt/`, then `replay-local "$PIN" fp/wrong` and `replay-local "$PIN" fp/alt` | — | `fp/wrong/replay.tsv` (all red, each for the right reason - the `why:` line), `fp/alt/replay.tsv` (one green; both gates require it) |
| Repeat | local; free; on the bytes about to be pushed | `repeat "$PIN" [--n 5] [--base] [--image <img>]` - the reference five times with one total, the pin all red; with `--image` the starved, uid 4242 and uid 0 runs | — | `fp/repeat.tsv` (the pregate requires it) |
| FP report | local; free | `fpreport` - the table from the files on disk (mutant or design, CAUGHT / SURVIVED / EQUIVALENT / NOBUILD, the test that catches it, replays and projection, repeat rows, closures), for `handoff.md` | — | stdout, markdown |
| Ledger sync | free reads | `ledger-sync "$ID"` - Auto Review issues, fairness suggestions, FP judge rows → `TRIAGE` rows; flagged runs' patches → `fp/flagged/` (both gates run it) | — | `fp/ledger.tsv` |
| Shadow panel | not a check; Phase 5; local | three cold judges write their probes **as tests** (`fp/panel/common/`, `fp/panel/<patch sha>/`: `probes.patch` + `probes.tsv`); `probe-run "$PIN" <patch>` executes them on the pin, the reference and the candidate (`references/fp-panel.md`) | — | `fp/panel/<sha>/results.tsv` (written and signed by the run), `fp/panel.tsv`, `fp/ledger.tsv` |
| FP pregate | Phase 5; free | — (`rollouts-run` and `reeval-run` run it) | — | `pregate "$ID"` → GO / NO-GO |
| FP gate | Phase 5; free | — (`fp-run` runs it) | — | `fpgate "$ID"` → GO / NO-GO |
| FP check | not a check key; not in the stock CLI | `scripts/olympus.sh fp-run "$ID"` — the trigger runs `fpgate` itself (standing-authorised on GO; no flag skips the gate; `--override` asks for the user's word) | `scripts/olympus.sh fp-wait "$ID"` | `fpverdict "$ID"` → CLEAN / CAVEAT / FALSE_POSITIVE (`node "$PRE" fp "$ID" --json` for the judges' text: every row of it goes into `fp/ledger.tsv`) |
| New version | Phase 5, after an FP `FALSE_POSITIVE` | `newversion "$ID" --force` (= `olympus problems version create`), then the re-review lane (Phase 5, below) | — | `confirm "$ID"` (version, locked) |
| Human review | Phase 6 | the user runs `olympus problems submit` | hours to days — read once, do not poll | `review "$ID"` |

Three reads that are never triggers: `checklist "$ID"` (the ledger — DONE rows are never fired
again), `next "$ID"` (the plan: every live key with policy and probe applied), `readiness "$ID"`
(the platform's own gate view). When a command refuses, the `data:` line of the `ConvexError` is
the to-do; a plain `Error` means an unknown key; neither is a reason to retry the same call.

### The checklist — never re-run a check that already passed

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names a check that no longer exists, that section and the script's own output win; the rest of this section stands.

After the sweep, build the ledger and keep it **correct against the platform**, not against your
memory of it:

```bash
scripts/olympus.sh checklist "$ID"     # DONE / RERUN / WAIT per live check, from checks view
```

`DONE` means completed, PASS, not stale. **A DONE check is never fired again.** Re-triggering it
spends tokens to receive the same verdict — that is the single largest avoidable cost in this loop,
and the reason the ledger exists. Paste the table into the pinned block at the top of `handoff.md`
and refresh it every round from the command, not by hand: the platform is the source of truth for
what has passed, and your notes are only a cache of it.

Two things the ledger has to absorb, and neither is a reason to abandon it:

- **A DONE row can flip.** Pushing marks downstream checks stale; `taskQuality`,
  `descriptionQuality` and `environmentQuality` have all been seen to change verdict on unchanged
  content. When a row flips during the phase-3 loop, **note it and keep looping** — do not break out
  to chase it. Phase 4 is where flipped rows get re-fired, all together, once.
- **A DONE row can lie until the board has re-saved.** `stale:false` right after a push can be the
  pre-save value; `status` reads the draft-edit timestamp against `fp/push-log.tsv` and says whether
  the board reflects the last push. When it says not yet, re-read once - the save is immediate on
  recent boards, so this is a re-read, never a timed wait. One engagement lost a whole round to a
  board that never ran because the ledger was read before the save.
- **`solutionQuality` reads RERUN after every `solution.patch` push** — that is the cue to fire it
  in that loop round and fix what it reports. RERUN after a description-only push is *not* a cue:
  the solution did not change, the answer will not either; the FINAL sweep clears it for the gate.

### The Verifier Incompleteness audit — never run, never read

`verifierIncompleteness` is **ignored entirely** (standing policy, 2026-09-12): never triggered,
never waited on, never read, no gap ledger. `run-one` refuses it and `next` lists it NEVER. Its gap
list was a regenerated sample each run and it has shipped unfair tests of its own; the loop's two
oracles are `verifyFairness` (PASS with zero coverage suggestions) and `solutionQuality` (`Fully
Met` on both criteria). The single exception: the platform itself names this key as the item
blocking `autoReview` or `runs run` (a board where an old version fired it) — re-fire it once with
`--force` to clear the gate and ignore its output.

**`solutionQuality` runs independently of `verifySolution`** (a platform change; earlier versions of
this skill held it to a phase-4-only, after-fresh-PASS slot). It is fixed *inside* the loop: every
`solution.patch` push re-fires it with the round's other RUN rows, its findings are repaired in the
same round as fairness rulings, and the loop is not converged until `scores` reads `Fully Met` on
both criteria. The one rule that survives: **do not re-fire it while the solution is unchanged.**
A description-only push flags it stale without changing the answer; leave that record until the
FINAL sweep, where it is re-fired once because the Auto Review gate needs every quality check fresh.

**A "same as the real run" contract never runs out of findings - pre-empt them (2026-10-11).** On a
parity contract (a dry run, a cache, a mirror of an existing path) one engagement's `solutionQuality`
found one to three new edge cases per run for nine runs: force + allow-missing, a missing remote, an
interactive prompt, corrupt remote objects, corrupt local objects, ordering, a missing key, a missing
file, dependencies inside uncached directories. Each fix exposed the next. So before the FIRST
`solutionQuality`, walk that grid yourself against the reference path: every flag the contract
says is honoured, crossed with missing / corrupt / absent / interactive / ordering, each probed by a
small `judge()` helper in the test file that runs both paths and asserts the same log lines, errors
and return value - one throwaway probe per cell, and the cells that differ become fixes in one
push. About a third of the findings were false (lint claims against the repo's real config, a
behaviour claim disproved twice): `lintgate --select RULE` or the probe is the decline evidence,
recorded, because a false claim comes back. The same solution re-run with `--force` returned two
new real findings, not the old false one: a re-fire on unchanged bytes is a sample, never a pass.
Every reference fix gets its regression test in the same push - a fix without a test is invisible
to the rollouts and to the next judge.

**`run-all` is never used.** It covers only six checks — `verifyFairness` and `verifyFlakiness` are
not among them — and it ignores the probe rule, so it re-fires DONE rows.

**Three keys belong to no phase.** `environmentQuality` is outside the seven gating checks, has no
readiness row, and on some boards returns a bare `Server Error` when triggered; its findings demand
a Dockerfile edit — run it only after a Dockerfile change or if the user asks. `crossRunAnalysis`
materialises on some boards (two of nineteen accepted) and is never triggered. `autoReview` is
**gating** and belongs *after* phase 4 and the Phase 0 recapture; see Step 7 and "Checks are
stochastic".

**Prechecks belong to no phase and are triggered only on request.** The stock
`olympus checks run-prechecks` is broken (bare `Server Error`, every stage), but the portal's own
action is reachable: `scripts/olympus.sh prechecks-run "$ID" --force` replays what **Re-run Checks →
Confirm** sends (all 5 stages, `plagiarism_review` included) and `prechecks-wait "$ID"` polls the
new run. It **spends precheck tokens exactly like the click**, so one approval covers one
recapture pair (`prechecks-run` then `scopegate-run`) per batch of pushes; never fire it
speculatively, and never fire it while any quality check is running (the recapture re-stales what
it touches). Read findings each round with `scripts/olympus.sh prechecks "$ID"` and treat them like
any other: fix locally, push, move on. A `plagiarism_review` *warning* whose overall reads "derivative" on a later
run, after a Scope Gate pass ruled the overlap specification only, is not author's scope-probe stop: recapture the
Scope Gate and read it (gVisor #5270, 8 Dec 2026: closest earlier submission 0.83, confidence 0.62, no shared APIs or
tests; the Scope Gate passed fresh and the warning did not carry).

### Harvest

```bash
scripts/olympus.sh status    "$ID"    # status, verdict, staleness for every check
scripts/olympus.sh messages  "$ID"    # output.message of EVERY check, passing ones included
scripts/olympus.sh prechecks "$ID"    # non-passing prechecks, current run only
scripts/olympus.sh findings  "$ID" verifyFairness      # full output of one check
scripts/olympus.sh snapshot  "$ID" r1                  # keep for round-to-round comparison
```

**Read the `message` of checks that PASS** — that is what `messages` is for, and why it does not
filter on verdict. A PASS verdict does not mean the check had nothing to say. `verifySolution` in
particular appends warnings there, and the most important one — the **offline-eval hazard**,
reporting that the task fails with no network as a non-root uid even though the check passed — sat
unread for two consecutive rounds in one run because the harvest only looked at failing checks.
Client evals run under exactly those conditions, so treat that warning as a blocking defect.

Then read the full `output` of each failing check. Save a snapshot per round — comparing rounds is
how you spot a finding that keeps coming back.

Ignore anything marked stale. It describes a version that no longer exists.

**`wait` returning does not mean the checks completed.** It exits as soon as nothing reads
`pending`/`running` — which is also true in the seconds after a trigger, before the server has
flipped the status (the script now idles until a WAIT row registers, but a check that never
registers still returns early). One run harvested a whole round and found **all eight checks still
`running`**. Assert per check before triaging anything:

```bash
scripts/olympus.sh status "$ID"     # every row must read completed AND fresh before you read a verdict
```

**Recognise an outage before you fix anything.** Three signatures, all observed, none of them
findings: the same error text landing on several checks within ~12 s of a trigger; a
`verifyFairness` FAIL with `executionTimeSeconds` around 1.8 and an empty findings list; nine
precheck rows reading `Check could not complete. Please retry.`. Retry at three-minute intervals
with no edits (a 30 s re-roll loop failed six times where one 180 s wait cleared it). Other
non-verdicts: `EnvironmentStartTimeoutError` at ~2100 s is a timeout, `failed` is an error record,
a `completed` record with no verdict, not stale and an error message (`+ERROR` in `status`) is the
same retry (`next` lists it RUN; on an older install, the handoff pin under "Standing policy"
above); one with no error message stays FIX, and a bare `ConvexError: Server Error` on a trigger is
usually a gate guard whose `data:` line was swallowed — read the guard, do not re-fire. And the
first `checks view` after a resume can return the *previous* payload: compare
`executionTimeSeconds` before believing a verdict changed.

**Every wait is a short foreground poll, and the loop never ends on one.** A wait used to fork
itself into the background and return at once; the session finished its other work, had nothing
left to run, and stopped - with a batch still on the platform and nothing to wake it. That is the
"stopped for no reason". So:

- **One call of any wait runs 100 seconds**, polls every 15, prints where the job stands, and
  returns inside any tool timeout. `wait`, `qwatch`, `autoreview-wait`, `prechecks-wait`, `scopegate-wait`,
  `build-wait`, `rollouts-wait`, `reeval-wait`, `fp-wait` - all the same. `qwatch` is the one that returns
  **early**: the moment `verifyFairness` or `solutionQuality` lands (exit 0, with the readout), so their
  findings are fixed while the rest of the board is still running (the user's order, 2026-11-04); exit 4
  means neither is pending or running.
- **Exit 0 = done. Exit 3 = still running on the platform**: not a verdict, not a failure, never a
  reason to re-trigger and never a "failed" line in `handoff.md`. The next action is **the same
  command again, now**.
- **The last line of every wait is `NEXT: <command>`.** Run it. When a command returned and what
  follows is not obvious, `scripts/olympus.sh tick "$ID"` reads the board, the runs and the FP
  state (free) and prints the state and the one next command.
- **A turn ends only at one of four places**: APPROVED with a fresh review (submit is the user's);
  an action that is the user's (submit, a Dockerfile rebuild, an override); a hand-back with its
  evidence; a question only the user can answer. "A batch is running" is not one of them - the
  wait is run again. "I will check back later" is not one of them - nothing checks back.
- **Waiting time is working time.** Between two calls of a wait, do what needs no platform:
  `replay`, the panel's probes, `mutscan`, the ledger, `handoff.md`. Then the wait again.
- **A long wait goes to the harness's background, never to the shell's.** Where the tool can run
  a command in the background and wake the session when it exits, start the wait there with
  `--for 540`. Never `&`, `nohup`, `disown` or a `sleep` loop: the harness does not see those,
  and a session that ends beside them is not woken.
- **`handoff.md` carries the `NEXT:` line** in its standing block after every step, so a session
  that was cut off, compacted or resumed picks up at the command and not at a summary.

What a job takes in all, from the platform's own history: prechecks 3 min median / 6 max, Scope
Gate 9 / 12, image build 2-13, quality checks from 1 min (`verifyTests`) to 28
(`verifyFlakiness`), Auto Review 4-5, a rollout batch 18 median / p90 34, a re-eval about 4, the
FP check 25 / 41. At 100 seconds a call that is between two and twenty-five calls; each one is a
few lines of output.

**`stale` is not the only staleness signal, and it lags.** A check can carry `stale: false` and still
have run against content you have since replaced, and `autoReview` in particular reviews a snapshot
taken when it started. Before spending a round on any finding, check its evidence quotes against your
tree — these panels cite an **exact source line**:

```bash
scripts/olympus.sh evidence "$ID"
```

A `GONE` line means the finding predates your push and is already fixed. Say so and move on rather
than re-fixing it.

## Step 4 — Fix only what failed, in dependency order

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review, bands or `taskQuality`, that section and the script's own output win; the rest of this section stands.

From round two onward you re-run only the checks that failed plus the ones your fix could have
disturbed. Running the full set every round burns tokens and wall-clock for no signal.

Order matters, because a later fix can invalidate an earlier one. Work through
[references/check-playbook.md](references/check-playbook.md) in the order it gives:
build → red/green contract → blocking prechecks → fairness rulings → agent-run
`FAIL_TEST_BROKEN` / `FAIL_TEST_MISMATCH` with `fault: problem` → taskQuality → solutionQuality →
descriptionQuality FAIL → autoReview High → fairness coverage suggestions and audit gaps →
autoReview Medium and P4 headings → conciseness → flakiness → environment. **Gating outranks
advisory, and a real run outranks a panel's speculation** — that chain is the whole precedence rule.

### What each finding class gets — the decision table

| Finding | Default decision |
| --- | --- |
| Fairness ruling: assertion pins a policy the description never states | **State, then assert.** One clause naming the behaviour, keep the test. Weaken to the shared consequence only when the pin has no behaviour behind it (an author's arbitrary choice); delete when no fair assertion exists. Fix the *class*, not the instance. After any weakening, re-prove red at baseline by test name. |
| Fairness ruling on a test you added last round for `solutionQuality` / `autoReview` | Same — and re-read every new assertion clause by clause, including symbol names: a hidden test that imports a solution-introduced constant fails to compile for every agent. |
| Cross-panel conflict (fairness declines what `autoReview` or `solutionQuality` wants) | State the contract in the description; the same gap raised by a second panel, or a third raising by any panel, is the trigger. |
| `solutionQuality` finding | Mostly real. **Reproduce the stated case first** (a third of one engagement's were false); fix the defect, not the score. A byte-identical FAIL after a PASS is a new sample: decline with the reproduction logged, then one re-run. |
| `autoReview` High on the solution | Real bug until reproduced otherwise. A High on an item you previously declined means the contract changes, not the decline. |
| Any reference fix, from any panel | **Ships with its regression fixture in the same push.** Every solver will carry the defect the reference just lost, the suite cannot see it, and the FP judges run the reference: "deliberately no new hidden tests" preceded an upheld false positive on that exact shape at least five times. If the fixture would pin a policy, the prose states it; if nothing in the prose forces the fixed behaviour, the fix is a deletion, not a fixture. |
| Tests finding of **any** severity, or a `not_discriminating` suggestion, that names a wrong implementation the suite accepts | A row in `fp/ledger.tsv`, OPEN when a sentence states the behaviour. Before the first batch it is closed (a row folded into an existing test where the oracle overlaps). After a batch it goes into `fp/probes.patch` and the shadow panel decides: a live pass that fails it is OPEN and closed before `fp-run`; no live pass fails it and it may wait for the next version. "Declined" is not a status the ledger has: twelve declines of one suggestion and nine of another ended as the upheld hole. Before the push that answers a blocking Test Quality finding, the Test Quality pre-mortem runs and its `ship=true` candidates ride in the same upload ([template](references/workflows/README.md#test-quality-premortemjs), Apicurio #7668). |
| `descriptionQuality` minor | Fix across the *whole* document, not the quoted sentence; one re-run on untouched text; a third FAIL is a report. Accept vocabulary trims, decline behaviour removals. |
| Precheck `fail` | Take it, even when factually wrong, if zero-cost. |
| `description_conciseness` HIGH on a test-anchored sentence | Decline — check the anchor programmatically (grep the matrix), then record. |
| Coverage suggestion phrased conditionally ("*if* X is intended…") | Self-declining: decline or state the policy on purpose. |
| Suggestion whose behaviour already holds at the pinned commit | Base-suite non-regression row, never an f2p test. |
| Verifier gap with `demonstrated: true` | Implement in an existing red body if fair; a reference that fails the probe is a solution bug first. |
| Rollout `FAIL_TEST_MISMATCH` / `FAIL_TEST_BROKEN`, `fault: problem` | Author-side. Weaken to the documented consequence or state it; `agentBlameUnfair: true` is the f4ir trigger. **Read the grader's `evalResult` on every graded run, the first probe included, for harness defects it names, before the next batch is planned.** On gVisor #5270 the Orion probe's grader named two while the run failed for its own fault: TCP tests read `SO_ERROR` right after injection with no completion barrier, so a correct asynchronous design was read too early, and a helper released a nil payload and panicked, taking 7 more tests down. A `test.sh` guard that rejects a repository idiom is the same class ([check playbook](references/check-playbook.md#the-harness-convention-class-of-unfair-test)): two Vega solves used `unsafe.Sizeof` as the repository's own `PacketBufferStructSize` does, the guard banned every `unsafe` use, all 32 tests read "did not complete", and the grade turned `fair` and `noEnvBlocker` FAIL. Repair: narrow the guard to the idiom (there an unaliased `unsafe` import whose only selectors are `Sizeof`, `Alignof` and `Offsetof`, counted with `go/parser`; aliased, dot and blank imports, `go:linkname` and every other selector still refused), replay every run's patch on the candidate, push tests only, and report the re-eval for the user to fire. Its re-graded runs cleared both rows. That refusal list is #5270's. gVisor #2746 needed `_ "unsafe"` allowed and a directive-only `//go:linkname` allowlist; fix a guard's whole equivalence class in one push (author SKILL.md, "A guard allows the pinned repository's own idioms"; [case](references/approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round)). |

**The phases are not re-walked every round by habit.** Phase 1 fires once per version. Phase 2
repeats only until `verifySolution` is green. Phase 3 is the loop, and it fires three keys —
`solutionQuality` only in rounds where `solution.patch` changed. Phase 4 fires once at the end,
together with whatever the checklist says flipped. What you
re-trigger between rounds is decided by `scripts/olympus.sh next "$ID"` — RUN rows only — and after
a `test.patch` push that is legitimately the whole board.

Phase 4 is only the staleness sweep now. `solutionQuality` no longer waits for it: a completed
`verifySolution` does not invalidate a `solutionQuality` result, so both fire in the same loop round
whenever the solution changed, and neither fires when it did not.

**Expect checks to flip from pass to fail.** They are coupled, and that is not a sign the loop is
broken:

- Cutting a description sentence for conciseness removes the prose a test traced to → fairness
  fails. Before deleting any sentence, grep the traceability matrix; if a test cites it, keep it and
  carry the word-count warning instead.
- Implementing a coverage suggestion literally can introduce exactly the over-specified assertion the
  next fairness run rejects.
- Hardening the solution can change behavior a test pinned.
- `descriptionQuality` and `verifyFairness` are non-deterministic. A single FAIL on text you did not
  touch is worth one re-run before you rewrite anything.

So after each fix, ask which *other* checks that fix could have moved, and include them in the next
round's trigger list.

### Coverage suggestions name an area, not an assertion

This is where rounds get lost, in three distinct ways. A suggestion tells you *what is untested*; you
still have to choose the assertion, and the obvious choice in that area is frequently the unfair one.
The panel that suggested it is not the panel that will rule on it.

**Run the two-implementations question on the assertion you are about to write, not on the
suggestion.** Any suggestion about layout, placement, ordering, lifecycle, or scoring is asking you
to write down a policy. Write only the invariant every valid implementation shares. Two observed
costs: a combined rowspan/colspan test asserted the spanning cell shares a line with its neighbour —
pinning top vertical alignment, unstated, flagged next round. And a score-comparison test was flagged
*twice*, first for `toBeGreaterThan` (pinning a monotonic policy) and then, two rounds later, even in
its weakened `not.toBe` form, because "field count changes the score" is itself an unstated
aggregation choice. "Held types differ → score differs" was fair; "field count differs → score
differs" was not. Those feel like the same claim and are not.

**A suggestion may describe behavior that already holds at the pinned commit.** Such a test can never
be red on baseline, so it cannot join the challenge suite — but declining it is also wrong, because
the guard is real. Route it into the **base** spec as a non-regression test, where it passes in both
patch states and still catches a solution that breaks the old path. Record it in the matrix as a
non-regression row.

**A third of new suggestion-driven tests pass at baseline for reasons unrelated to the suggestion.**
That was the measured rate across nine rounds in one run — a test hit a type-agnostic fallback that
bypassed the code under test; a scorer's unrecognized-type fallback happened to be numerically larger
than its scalar case; a connector's raw value shape was already correct pre-solution and only its
*description* had been broken. Each looked right and proved nothing. The proof ritual in Step 5 is
what catches these, and it applies to every test you add, not just solution-side ones.

**Fold in the cheap ones before the final Auto Review (2026-10-13).** A declined suggestion that is prompt-stated,
cheap, and passes the reference and every candidate that passes is not single_point: one problem declined a second
singer tag (`v2:`) as single_point, and Auto Review returned it as a Medium and dropped the tests band 3 -> 2 after
approval was already in hand. Measure with a probe replay over the stored passing patches; decline only what would
re-zero the strong pool, and write the replay result next to the decline.

## Step 5 — Prove every fix locally before pushing

A push that has not been verified locally costs a full check cycle to discover. Before every push,
re-establish the contract in a **fresh detached worktree at the pinned commit** — not in the working
tree, where stale build artifacts and uncommitted edits hide problems.

**Four commands do the work the platform would otherwise do one round later (2026-10-11, from two
engagements that paid for each of them):**

```bash
scripts/olympus.sh twobytwo "$PIN"            # every new case red alone, green (twice) with the reference, base green both ways -> fp/twobytwo.stamp
scripts/olympus.sh lintgate "$PIN"            # the repo's OWN ruff / mypy / gofmt / go vet / cargo fmt on the touched files, added lines only
scripts/olympus.sh promises                   # every identifier the description promises appears in an added test line (Auto Review's Tests band)
scripts/olympus.sh leakscan                   # words the repository itself uses at the pin are allowed and named; no --allow round for them
scripts/olympus.sh cutcheck <id>...           # after a family is deleted: nothing names it, docs included
```

`push` refuses a patch push without a `twobytwo` stamp for these exact bytes (`--no-2x2` with the
reason in `handoff.md` on a host that cannot run the harness, or on the user's word for a tests-only increment that adds cases or assertions on a fixture whose 2x2 passed (Apicurio #7668, v7 to v9); the reference must then run green locally first, and the `pin-new` row of `olympus.sh repeat <PIN> --image <img> --n 1` must read all red, as in the gVisor #13688 lessons). One engagement read a 74/75 red as
fine; the one green case was `verifySolution`'s `before_f2p_unexpectedly_passing` and cost a round -
a pure-skip or an invariant like `len(calls) <= 3` is green at the pin. `lintgate` is the first
thing `solutionQuality` runs: five mypy errors on a first push, RUF100 on a `noqa` for a rule that
does not fire. It reports only findings on lines the patches add; `--select RULE` is the one-rule
run that is the evidence for declining a lint claim the repo's config does not enable (about a
third of one engagement's `solutionQuality` findings were lint claims false against the repo's real
config). `fp/env.sh`, when present, is sourced inside the worktree before the harness runs
(`export VIRTUAL_ENV=...`, or `uv sync --frozen --offline` there). When fixtures use non-ASCII file names, export the image's locale there too (`LC_ALL=C.UTF-8`, `LANG=C.UTF-8`): under a POSIX locale the JVM cannot map those names, and the local verdicts stop matching the platform's (Apicurio #7668).

**On the host by default; Docker only when it is necessary.** The platform builds the image and
runs every check inside it, so a local image is needed only when (a) the host cannot run the
harness - the control, `test.patch` + `solution.patch` then `./test.sh new`, does not read all
green there, which is when `replay`, `replay-local`, `mutscan` and `probe-run` print `SKIPPED` and
ask for `--image`; (b) a platform finding names the image or the environment (a failed build,
`environmentBlocker`, a non-root or offline failure, `fault: infra` twice) and has to be
reproduced; (c) the user asks. Write in `handoff.md` where each proof ran, `host` or
`image <tag>`. The table:

| State | `test.sh base` | `test.sh new` |
| --- | --- | --- |
| `test.patch` only | all pass | **all** challenge tests red, each individually, for behavioral reasons |
| `+ solution.patch` | all pass | all pass |

Then: run the challenge suite at least twice for flake, confirm JUnit XML lands at the exact
`--output_path` in every mode including failures, and remove the worktree.

**Escape hatch for expensive builds.** The fresh worktree is the default because it cannot lie. When
a cold build is genuinely prohibitive — a large C++ tree, a Rust workspace, many minutes each way and
once per round — an in-tree swap that preserves the incremental cache is acceptable, with two
conditions. Delete the object files of every source the swap removes, because `make` will happily
link a stale `.o` for a file that no longer exists and hand you a false green baseline. And re-run
the *base* spec as well as the challenge spec in both states, since the swap touches a live tree.

```bash
cp <untracked solution files> "$SCRATCH/"
git stash push -- <tracked solution files>
rm <untracked solution files>
rm -f src/<removed>.o              # essential — stale objects fake a green baseline
make -j8 test && ./test '[challengetag]'          # expect all red
cp "$SCRATCH"/* <back> && git stash pop
git status                                         # must match where you started
```

Two operational cautions on this step:

- **Remove the worktree with an absolute path, from outside it.** `git worktree remove` run from
  inside the worktree deletes your own cwd and the next command dies with *"Unable to read current
  working directory"* — harmless but it looks like a failure. `cd` to the repo first, then remove,
  then `git worktree prune`.
- **If you flake-test under CPU load, never leave the load behind.** Spawned busy-loops orphan to
  PPID 1 and keep burning cores after the session moves on. Wrap them in `timeout`, capture PIDs from
  `$!` (**not** `jobs -p`, which returns nothing in a non-interactive shell), and confirm with `ps`
  that none survived. Better still, create contention inside the test run itself (`GOMAXPROCS`,
  `-parallel`) instead of spawning outside processes.

Also re-run the authoring gates that your edits touched — the traceability matrix if requirements or
tests changed, the offline audit if tests or the Dockerfile changed, the hint sweep if the
description changed, and the ASCII check (`LC_ALL=C grep -n '[^ -~]' deliverables/Description.md`).

The leak sweep's vocabulary is wider than "hint": every engagement that failed `descriptionQuality`
on a leak had one of these in the description — `prompt`, `coverage`, `could still pass`,
`platform`, `grader`, `evaluation harness`, `hidden test`, `challenge tests`, `pinned commit`,
`solver`, `agent`. Grep for all of them before every description push. The patches get the same
vocabulary sweep mechanically — `scripts/olympus.sh leakscan` (below) — and it lists every comment in
`test.patch`. The author's rule is zero comments, so that section must read `none` before every `test.patch` push, `--no-2x2` included: `push` and `twobytwo` scan no comments, `leakscan`'s exit status counts only vocabulary, and two comments reached a re-push draft in Apicurio #7668 and were caught by hand. (Six of the seven accepted v2 suites carried comments; the one leak that
reached a human Blocker was a file-header comment above `package runmetric_test` mentioning the *challenge
package*, and the vocabulary scan, comments included, is what fails).

**Pre-push audits that the hash round-trip does not cover** — the hash proves transport, not
content:

```bash
grep -c '^diff --git' deliverables/test.patch          # file count — compare with the last push
grep -cE '^\+\s*(func Test|def test_|it\(|test\()' deliverables/test.patch   # test count
diff <(olympus problems view "$ID" --json | jq -r .latestVersion.description) deliverables/Description.md
```

One engagement pushed a `test.patch` with a test file accidentally deleted, another with a test
file that had slipped into `solution.patch`; both hashes matched, both boards went green, both were
caught by a reviewer. Then the three apply orders, because the harness applies the solver's tree
first and `test.patch` on top: base + test, base + test + solution, base + solution + test must all
apply cleanly. And the JUnit identity: the `name`/`classname` pairs the XML emits are the captured
f2p set — a renamed subtest or a changed `classname` is a recapture (prechecks) before anything
else is judged.

**Everything tested is stated; nothing stated gives the solution away.** Every test you add in the
loop — fairness suggestion or audit gap — needs a sentence in `Description.md` that a solver could
trace it to, or it is an unfair assertion waiting for the next panel. Walk the matrix both ways
after each round: each new test → its anchoring clause; each new clause → the behaviour it names,
not the mechanism. State *what* is observable (inputs, outputs, errors, invariants), never *how* to
get there (which file, which function, which algorithm, which data structure). A clause that names
the implementation is a hint-sweep failure; a test with no clause is a fairness failure. Both cost
a round.

**`test.patch` must not edit a file the solver will edit.** This is the single defect in this loop
that **no platform check can detect**. `verifyTests` and `verifySolution` both apply `test.patch` to a
tree the *reference solution* produced, where the file is untouched — so both pass, and so do
`taskQuality`, `verifyFairness` and `verifyFlakiness`. Only a real agent run sees it, and it sees it
as a total loss: the solver edits the file, the harness re-applies `test.patch` on top, the 3-way
merge conflicts, and the harness **resets the file to base state**, zeroing the hidden suite
(`new_tests_passed=False (0/46)`, fault **problem**).

Prefer new test paths plus `test.sh`. If Trial QA flags an existing test that solvers edit, repair it
**at run time in `test.sh`** rather than in a hunk. Restore the file from the pin, then apply an embedded
`git apply` heredoc, or delete a test that runs in neither mode before the build compiles it. The
harness resets solver edits outside the patch first, so the outcome is the same under either grader. The
Apicurio #11218 case did this for LimitsTest and RegistryStorageLimitsEnforcerTest, and Trial QA accepted it
([case](references/approved-apicurio-11218.md)). Otherwise, a tests-only
revision can repair the assertion in place while retaining its upstream behavioral coverage.
Check the published evaluator's patch order and candidate-test filtering, then apply and run the
repaired suite on every retained candidate and the controls. Inspect overlapping paths before
publishing. List pre-existing paths for review:

```bash
# list paths that already exist at the pinned commit
grep '^+++ b/' deliverables/test.patch | sed 's|^+++ b/||' | while read -r f; do
  [ "$f" = test.sh ] && continue
  git -C repo cat-file -e "$PINNED_COMMIT:$f" 2>/dev/null && echo "PRE-EXISTING: $f"
done
```

**Three more gates, all mechanical, each with a spent batch, a Blocker or a band-1 review behind
it.** Run them before every push that touches a patch or the image; a push that skips one is the
defect.

```bash
scripts/olympus.sh leakscan                              # before EVERY patch push. Must end in OK.
scripts/olympus.sh pinprobe "$PINNED_COMMIT" <image>     # after EVERY image build, before build-run. Must end in OK.
scripts/olympus.sh omitscan "$PINNED_COMMIT"             # after EVERY solution.patch or test.patch change. Must end in OK.
```

`leakscan` lists the comment and docstring lines in `test.patch` (ordinary ones are allowed: six of the
seven accepted v2 suites carry 9-300 comment lines) and fails on platform/authoring vocabulary in the added
lines of either patch, comments included. The
Blocker it exists for: a header comment above `package runmetric_test` said the tests lived in
the *"challenge package"* rather than the root package — one line, and the whole submission was
`platform_content_leak`. Test names carry the meaning; a comment that explains a fixture is fine, one that names the platform is the Blocker. A genuine
domain word is exempted with `--allow '<regex>'` and a line in `handoff.md`, never by skipping the
gate. `pinprobe` replays the grading harness's own inspection — `git ls-tree <pin> -- <path>` for
every path `test.patch` touches — inside the built image, as uid 1000 and as uid 4242 with no home.
The infra fault it exists for: `Failed to inspect base tree for test-patch file '...': fatal: not
a tree object. Test environment is corrupt — skipping test execution`, on every run of a batch,
after the image had passed `verifyBuild` and the offline 2x2. The image's `.git` did not resolve
the pin; no platform check reads that before a rollout does. `omitscan` applies the solution with
each production file it touches left out and runs the new suite: a file whose omission stays green
is reached by no test, and Auto Review's Tests dimension reports exactly that — *"leave
`leveldbhistorysource.go` unchanged and pass"* — as a High false-acceptance finding, band 1, with
**no agent runs at all** (the runmetric precedent: two such files, Tests 3 → 1, `revision_requested`
while description and solution stayed 3). The repair is a test through the production entry point
that reaches the file, anchored in the prose; never the unit beneath it.

**Compare the (classname, name) sets across the two directions, not just the pass/fail columns.** A
`t.Fatalf` in a parent that has subtests kills them silently: on the base commit the parent dies
before its `t.Run` calls, the children never emit testcases, and they drop out of the captured f2p
set with no error anywhere. One run read **516 entities test-only vs 521 with the solution** and found
it only by counting. Never `Fatalf` in a parent with subtests — compute per-subtest baselines inside
the subtest.

```python
def ents(p):
    import xml.etree.ElementTree as ET
    return {(c.get('classname'), c.get('name')) for c in ET.parse(p).getroot().iter('testcase')}
assert len(ents(base_xml) ^ ents(sol_xml)) == 0
```

Two rules that protect the platform's captured state:

- **Renaming tests is conditional, not forbidden.** The f2p/p2p identity set is keyed on names, but
  `verifyTests` **recaptures** it when it re-runs — one run renamed and restructured subtests
  repeatedly while f2p re-counted 19 → 330 → 521, losing no round. Renaming is unsafe only when you
  are relying on a precheck capture you cannot refresh (treat it exactly like adding tests and budget
  the portal click), or when `test.sh` selects tests by name pattern — read its selector first. Do
  not let an absolute reading of this rule push you into a worse fairness repair.
- **Adding tests still moves the captured sets.** A test added to the `base` spec changes the p2p
  count; challenge tests change the f2p set. Both want a precheck recapture. Budget one
  `prechecks-run` (user-approved, token-spending) for any round in which you add tests, and do not
  mistake a stale-set symptom for a behavior bug.
- **Never exclude a test because the solution breaks it.** That is a `taskQuality` failure in
  waiting. Repair it in the solution, or make `test.patch` derive the value the upstream test
  hardcodes.

**Order and budgets (2026-10-13; the order moved 2026-10-28).** `mutscan` runs once the problem reads HUMAN REVIEW
and before the first batch (the user's order: the quality loop changes `test.patch` and `solution.patch`, and every
scan taken before it was a scan of other bytes), and again after every later change to the patches; `pregate` reads
a missing scan as deferred before review and requires it from review on. One problem ran it only after Auto Review
#7 and found a real survivor that fails the genuine pass shape, left as a WATCH: the scan precedes the batch, never
the FP check. Replays and probes run under the platform's hidden-suite budget - 1,785 s per suite
(`OLYMPUS_RUN_TIMEOUT`, now the default) and a kill is a FAIL: Nova died on that wall clock and a memory guard on 4
of 9 runs of one heavy suite, so magnitude tests double as the Nova guard. Give them explicit per-test timeouts
(vitest's default is 5 s), wrap agent patches in a timeout with a JUnit fallback case (one historic patch hung
jasmine for 34 CPU-minutes), and run an upstream base suite that has timing tests alone. Differential fuzzing of the
reference against every stored candidate (2,100 LRC cases; 1,449 predicates; 103,267 ISO inputs on those four
problems) found the classes hand probes missed and showed when no fair row can split two patches. Scheduler and seek
tests drive the pane through the events the app itself sends (a rewind row that moved `elapsed` without the
`UiEvent::Player` a real seek sends was unfair as written); style tests assert only the property the sentence states.

**The local Orion sequence preflight (2026-11-26).** Before the first paid rollout, and after every
change that moves the solver's work (a consumer added, a module split, a regression surface), run
`scripts/olympus.sh orionprobe <PIN>`. Codex `gpt-6.2-astra` at high effort solves the task in a
fresh worktree from `deliverables/Description.md`; the command grades its tree with `test.patch`,
reads the saved rollout's peak per-request token count against 256K, and writes
`fp/orionprobe.tsv`. Use the local headroom and grade as preflight evidence. If an unavailable
endpoint produced no measurement, follow the user-authorized single-probe fallback at the top
of this skill. A measured short sequence or hidden-test failure still requires diagnosis. Opus 5.5 `xhigh` `vegaprobe` is an optional
cross-check only.

### Prove every new or changed test in both directions

This is the single highest-yield ritual in the loop, and it applies to **every** test you touch — not
only ones written in response to a solution-side finding. Two independent runs converged on it after
losing rounds to skipping it. Both directions are load-bearing:

**Red at baseline, for the right reason.** Stash everything `solution.patch` touches, run the new
test by name, confirm it fails — and confirm it fails *because of the behavior under test*, not an
import error or a fixture. A third of suggestion-driven tests pass here for unrelated reasons, which
means they prove nothing and must be dropped or redirected at the code path that actually
distinguishes the two states. This also catches the false-positive hole that fairness repairs create:
**a weakened assertion can become true at baseline**, and no panel will catch that — only this will.
So re-run it after every weakening, not just after every addition.

**Green with the solution, and not vacuously — and check this per *subtest*, not per test function.**
A test that passes against the solution on the first try has told you nothing yet. Mutation-check it:
revert the fix, confirm the test goes red, restore. One run found a test function where only one of
two subtests discriminated the fix at all; the sibling passed either way, and believing the whole
function was load-bearing would have led to weakening the wrong half.

**When most baseline failures share one guard message, red-at-baseline proves nothing.** A reflection
harness (see `check-playbook.md`) makes every test compile at the pinned commit by failing on a
missing-API guard — in one run **471 of 521 baseline failures (90%) were that guard**, and only 50
were behavioural. There, the red direction proves API absence, not behaviour, and **only the mutation
check discriminates**. Run it per fix, without exception.

```bash
# Direction 1 — must be RED without the solution
git stash push -- $(git diff --name-only <pinned-commit> -- . ':!*_test*')
<run just the new test by name>                    # expect FAIL, for the spec'd reason
git stash pop

# Direction 2 — must be RED again if the fix is removed
cp path/to/fixed.go /tmp/fixed.go
# reapply the old, buggy line
<run just the new test by name>                    # expect FAIL
cp /tmp/fixed.go path/to/fixed.go && go build ./...
```

This also catches the subtler failure: **a test that exercises a different branch than the one under
discussion.** When a panel says a branch is untested and you believe it is covered, check which code
path your test actually takes. One case: a "parent deleted the memory" test used the *soft*-delete
API, so the row survived and the update path revived it — the hard-delete branch, where the row is
gone, was never run and silently returned success. The panel was right and the existing test looked
like proof it was wrong.

**Coverage suggestions are also a bug-finding tool.** Run each new suggestion test against the
solution *first*. If it fails there, you have found a solution defect, not written a bad test — that
is how a trailing-space alignment bug surfaced, where a wrapped cell reached the aligner with a
trailing space and a right-aligned column came out one column short. Fix the solution, then prove
baseline redness as usual.

**Running one test in isolation is not always obvious.** In monorepos the package that *owns* a spec
often is not the package whose runner executes it — one repo's datasource package ships `uvu` in its
own `test` script while `test.sh` actually runs its specs with a sibling package's `vitest` binary
and `--root <repo-root>`. When a bare runner invocation fails with *command not found*, read
`test.sh` for the real incantation rather than guessing, and record it in `handoff.md`.

## Step 6 — Push and verify the round trip

> **Since 21 Nov 2026:** `push` goes through the shipd CLI (`shipd problems push`) and verifies itself: the content is pulled back and all four fields are compared by sha256 with the local files. Its table decides - four `yes` rows, or stop and tell the user ("A push", in the CLI section above). The `problems download` hash check described below is what `sync` still prints; it reads `shipd problems pull`.


First decide whether this push needs asking — see the table in Step 2. If any judgment call went into
the change, ask and wait. If none did, push.

Push everything that changed in one call, then verify by hash — never trust the command's success
message:

```bash
scripts/olympus.sh push "$ID"      # Description + test.patch + solution.patch, then SHA-256 verify; refuses a description that is not a prompt in plain prose (descstyle.py shape; --no-shape with a reason)
```

`push` runs the round-trip hash check itself. Only report a push as done once every row reads `yes`
(the Dockerfile row is expected to read `NO` whenever you have a local Dockerfile edit you have
deliberately not pushed — that is the freeze working, not a failed push).

Three failure modes the hash check exists to catch, all observed:

- **`edit` is not idempotent-safe.** One run saw `problems edit` print a Convex stack trace while the
  remote hashes silently stayed at their previous values. Never trust the success message.
- **`--description` takes literal text, not a path.** Passing a path exits 0 and uploads the path
  string. The downstream signature is `verifyFairness` **FAIL with every test ruled unfair** — one
  run got 48/48 and spent two cycles on it. `push` uses `--description-file`; if you ever hand-write
  the CLI call, read the length back:
  ```bash
  olympus problems view "$ID" --json | jq -r '.latestVersion.description | length'   # < 200 ⇒ you uploaded a path
  ```
- **A locked version cannot be edited and does not say so.** Once a challenge is `accepted` +
  `isLocked: true`, every `edit` returns a bare `Server Error`. Check *before* you build a fix you
  cannot push — `scripts/olympus.sh confirm "$ID"` prints `locked`. `problems version create` is the
  way forward and is consequential on an accepted challenge: ask the user.

Paths passed to the CLI must be **absolute**, or `cd` in the same invocation — the Bash tool resets
cwd between calls, and a relative path fails with a bare `ENOENT` from `readFileArg`.

**The Dockerfile is excluded from `push` by default, and that is deliberate.** Pushing it blocks the
entire check board behind a portal **Rebuild** only the user can click. So a Dockerfile change is
never yours to make unilaterally: describe the change and the evidence, ask the user, and only if
they approve run `scripts/olympus.sh push "$ID" --with-dockerfile`. Record their decision in
`handoff.md` — it binds every later round.

Then probe at once - `push` prints whether the draft-edit timestamp moved (it does, immediately, on
recent boards; the 2-3 minute settle wait is history) - fire what the probe says, wait, and go back to
Step 4. The probe is **failing-first** (the user's rule): the check that FAILED fires alone; passed
rows that are merely stale read HOLD until no row reads FAIL, then they join the sweep
(`next --final` lists everything stale, for the FINAL sweep). A FIX row is a check that failed on
bytes unchanged since its run: fix and push before anything fires.

```bash
scripts/olympus.sh next   "$ID"     # RUN = fire; HOLD = waits for the failing rows; FIX = same bytes, fix first
scripts/olympus.sh status "$ID"     # "the board reflects the last push" / "re-read once"
```

## Step 7 — Everything is CLI-driven; only two things are the user's

> **Since 21 Nov 2026:** read "CLI-driven" as "driven by `olympus.sh`": the same commands, with the shipd CLI underneath. The user's own are the word that submits, a new version (created on the page: the CLI has no command), `shipd login`, and the first live use of each trigger through the new CLI (the CLI section above). A portal `Rebuild` is `build-run` (`shipd image build`), still asked first.


> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review, HUMAN REVIEW or who submits (point 8 above), that section and the script's own output win; the rest of this section stands.

Every platform action in this loop is reachable from the shell. The portal is needed for exactly
two things: reading the **FP check's reasoning** (the CLI returns the verdict and the per-judge
summaries, not the full argument) and **`problems submit`**, which is the user's decision. Nothing
else is "browser-only" — earlier versions of this skill said prechecks, the Scope Gate, the rebuild,
the Verifier audit and Auto Review were, and each claim cost rounds of asking the user for a click
that a command performs.

1. **Rebuild the image.** After any Dockerfile or commit change, every `checks run` refuses with
   `Dockerfile or commit changed since last build - click Rebuild`; `scripts/olympus.sh build-run
   "$ID" --force` is that button (Phase 0.3). It remains the **most expensive trigger on the
   platform** and it invalidates the whole check board, so the Dockerfile is frozen once the image
   builds — against casual edits, not against evidence (token rule 5 lists the three reopeners); a `dockerfile_validation` flip on unchanged bytes is not evidence (37 verdicts on one identical file: 22 pass, 11 warning, 4 fail).
   Whatever the user decides about a proposed Dockerfile change, record it in `handoff.md`.
2. **Re-run prechecks.** `scripts/olympus.sh prechecks-run "$ID" --force` (preview free with
   `--dry-run`), then `prechecks-wait "$ID"`. Stock `olympus checks run-prechecks` is broken.
3. **Scope Gate.** `scripts/olympus.sh scopegate "$ID"` reads it; `scopegate-run "$ID" --force`
   triggers; `scopegate-wait "$ID"` polls. Prechecks must pass and be fresh first (`Prechecks must
   pass (and be fresh) before running the Scope Gate`), and the quality loop must have converged
   (the script refuses otherwise - the user's order, 2026-10-28). `--check=scopeGate` is not a check key.
4. **Auto Review.** `run-one "$ID" autoReview`, gated as described below.
5. **Rollouts, the re-eval and the FP check.** `gate` (a FRESH HUMAN REVIEW: `approved` on the current
   version, any bands — must print GO, and it prints `RE-EVAL: ELIGIBLE` or `not offered` beside it) →
   `reeval-run` when eligible (the portal's **Re-eval N** button: only tests/solution changed since the
   last batch, the preserved solver patches re-graded) else `rollouts-run` → `reeval-wait` / `rollouts-wait`
   (both run `pregate` first) → `rollouts` → `replay` → the shadow panel (`probe-run`) → `fpgate` → `fp-run` → `fpverdict` — Phase 5. CLEAN or
   CAVEAT = APPROVED, the goal; `FALSE_POSITIVE` → `newversion` → the re-review lane back to a fresh
   `gate`. No rollout without GO, never on a stale review, and no FP check without `fpgate` GO. The Re-eval button is `reEvalRuns.getReEvalOffer` /
   `reEvalRuns.triggerReEvalRuns` — `scripts/prechecks.mjs reeval | reeval-run | reeval-wait`.

### "Fix the prechecks" means exactly four things

```bash
scripts/olympus.sh prechecks     "$ID"          # 1. pull the current findings
#                                                 2. fix them in deliverables/, locally
scripts/olympus.sh push          "$ID"          # 3. push
scripts/olympus.sh prechecks-run "$ID" --force  # 4. ONLY after the user approves the token spend
scripts/olympus.sh prechecks-wait "$ID"         #    then read the new run
```

If the user declines step 4, stop after the push and report: "fixed and pushed; the precheck panel
will refresh on the next run" is a complete end of that task. Do not poll for a verdict nobody
triggered.

Two things to keep in mind while fixing them. Only `fail` blocks — `warning` is advisory, and a
warning you decline for a good reason (usually: the cut would remove the prose anchor a test traces
to) is a legitimate outcome, recorded in `handoff.md`. And adding tests changes the captured f2p/p2p
sets, which recapture only on a precheck run, so a stale-set symptom after adding tests is not a
behavior bug.

### `autoReview` — yours to trigger, gating, and heavily stochastic

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review as something to trigger or wait for: it was removed from the platform on 2026-11-17 and `run-one <ID> autoReview` is refused. What follows is the record of how it judged, kept because Solution Quality, Test Quality, Reward Hacking and Trial QA now look for the same holes, that section and the script's own output win; the rest of this section stands.

Trigger it like any other check: `scripts/olympus.sh run-one "$ID" autoReview`. Probe it first; a
`ConvexError` reading `Auto Review is already running` means one is in flight, so poll rather than
retry. Its other two guards are work lists (quoted under the standing policy): every precheck stage
fresh, the Scope Gate fresh, all seven quality checks fresh, no runs in flight. Clear them in the
order prechecks → Scope Gate → stale quality singles (`taskQuality --final`, `descriptionQuality
--final`), then fire. While it runs, its key is gone from the board — the
readiness row is the view — and **any push discards it** (twenty minutes and its tokens).

Outcomes: `approved`, `revision_requested`, `request_changes`; bands 0-3 per section in
`.output.description|tests|solution.band`. It is a readiness criterion that reads `warn` on `revision_requested` and does
not block `submit` (`canSubmitWithoutBypass: true`; one problem was submitted and accepted on it; a band point is a payout term). It is bound to the version and to the run set: completing a rollout batch stales
an approved review; it is re-fired **once** when every agent row passes (12 working runs, a strong pass), before the FP check - never between the probe and the cohort - and the user submits on that.

**After a batch, the review's Tests dimension reads the passing agents' patches.** A realistic
wrong implementation from a passing run that the suite accepts is a High false-acceptance finding,
and two of them are band 1 — on a suite that read 3 before the batch, with nothing in the tests
changed. The same dimension finds the omit-a-reference-file hole with no runs at all. Both are
preventable in Phase 5: the shadow panel and `omitscan` run before this review is
re-fired, never after it. A Tests finding of that shape ("wrong impl caught: …", "an implementation
can leave `<file>` unchanged and pass") is closed with exactly the test it describes plus its prose
anchor; the pass count is expected to fall, the batch is re-run, and a 0 is hinted, not argued.

**The rollout gate is HUMAN REVIEW — the state the problem enters when Auto Review approves it and
no rollouts have run yet. The moment it reads that (or the review reads `approved`), the strong probe
runs (the batches follow on its reading: the stronger codename to 4, the other to 4, then 4 Nova); the bands never gate. APPROVED — the state after the FP check passes — is the goal on the
other side of the batch.** Read it with `scripts/olympus.sh gate "$ID"`
(free; prints the outcome, the three bands for information, the human-review state — problem
status, `reviewState`, `managerVerdict`, latest review outcome — and `ROLLOUTS: GO` or `NO-GO`;
`rollouts-run` calls the same gate and refuses on NO-GO; `--human-review` asserts the portal's
badge when the JSON does not expose it). GO on any of: the latest review
`approved` **on the current version**, a human-review state on the problem, or `autoReview` reading
`approved` **and not stale**. **The portal's "No agent runs completed" flag is this state and nothing more** (the user's rule, 2026-11-04): a problem whose Auto Review is approved and whose agent rows still read `pending` carries it until the first batch lands; it is HUMAN REVIEW, the probe fires, and the flag is never a finding, a blocker or a reason to push (Auto Review's own agent-discrepancy slot says the same in words: "No agent runs were available; no agent-run discrepancy is evidenced"). A stale `approved` is NO-GO: any push since the review means the board
is recaptured and Auto Review re-fired before a batch, without exception - a batch on a stale review
is a batch the reviewer never reads. NO-GO is otherwise `revision_requested` / `request_changes`, or no verdict yet: a
**fix round** — `findings "$ID" autoReview`, take every finding as a defect, fix in dependency order
(Step 4), prove (Step 5), push (Step 6), re-run what the push staled (fact map), recapture prechecks
+ Scope Gate, re-fire `autoReview`, read `gate` again. A 1 or 2 on any band with `approved` holds
nothing — read its findings for the human reviewer's sake and fix the cheap prose ones on the next version
you create anyway - but an Auto Review Medium never gets an assertion **for its own sake** (a guard-string Medium became three unfair rulings the next round), and no round is spent on them before the batch. **One kind of Medium is not a Medium**: a Tests finding that names an implementation the suite accepts, on a behaviour a sentence states, is a ledger row whatever its label (the unflagged-history Medium came back as a High, the planner-tests Medium as a High, the cadence epsilon the review itself called "highly pathological" as a FALSE_POSITIVE) - it is closed before the first batch with a row in an existing test, fairly, or its sentence is narrowed while narrowing is still free. Exception, measured on three of five problems: a `descriptionQuality` `presentationOnly` minor visible on the board before the last batch became the review's band-2 finding verbatim (a band point each) - a description-only push *before* the probe clears it cheaply (it stales only the description checks and Auto Review), a push after the probe voids the pools. `olympus.sh score` prints the open minors. Before the probe the same holds for a verified S1 High the shape matrix confirms as a local change with no new test (two band points, and a real defect); after the cohort neither is touched.

Treat each result as a normal round: check the evidence quotes against your tree first (a stale
`autoReview` is common — see Step 3), and fix what is live. Its High findings on the solution side
have repeatedly been real bugs; a High on an item you previously declined means the contract
changes. Its Medium advisories on an *approved* review are optional — approvals with three
unaddressed Mediums went on to acceptance — but the same Medium re-raised after a push is a defect.
**Before firing it, close every `solutionQuality` medium that names a real behaviour difference:**
one engagement deferred "corrupt local object" as a medium on a passing `solutionQuality` run, and
Auto Review raised the same thing as a High and blocked approval - a full extra cycle. `run-one
autoReview` prints the open high/medium issues of the last `solutionQuality` run for exactly this.
Its Tests band wants a test for every public flag the description promises ("same flags" implied
`--allow-missing`; nothing covered it; t1): `promises` lists what is promised and untested.

**But do not loop it for a better verdict** — see "Checks are stochastic" below. Its Medium findings
are also the trigger for switching a declined fairness suggestion into a description clause; see
"When two panels contradict each other". And a fresh review on a *hinted* description has dropped
the description band from 3 to 2 for density: hints and this panel pull in opposite directions,
so a hint is worded as a requirement clause in the paragraph where the requirement lives, never
as an aside and never under a `Hints` heading.

## Step 8 — Know when you are done

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review, APPROVED, the FP check or a review after submit (done = Trial QA PASSED and the problem submitted), that section and the script's own output win; the rest of this section stands.

Stop when **all three** of these hold — not whichever subset arrives first:

- Every gating check **present on this challenge** reads PASS and **not stale**: `verifyTests`,
  `verifySolution`, `verifyFairness`, `verifyFlakiness`, `taskQuality`, `descriptionQuality`, and
  `verifyBuild` *if it exists*. Not every key is on every board — one run's had nine keys and no
  `verifyBuild` at all, so a done-condition naming it unconditionally can never be satisfied. Read
  the live keys, and note `verifyBuild` carries **no `verdict` field** (a pass reads
  `"Docker image built successfully."`), so match on `status == "completed"`, not on `PASS`.
- `solutionQuality` at **`"Fully Met"` on both** `code_quality` and `solution_comprehensiveness`,
  from the run on the **final** `solution.patch` (fresh, not stale). **There
  is no numeric score in the JSON** — `.output.evaluation.<criterion>.level` is a string, and
  `max_score` is the constant `3`, so a test for a literal `3` reads as a permanent pass.
  `"Partially Met"` is what the portal renders as 2/3. If it comes back short, fix the defect it
  names, push, and re-fire it with that round's other RUN rows (the probe rule keeps that cheap);
  do not fire it speculatively on an unchanged solution.
- **The phase-3 loop has converged: the latest `verifyFairness` run reads PASS with at most two coverage
  suggestions (the user's rule, 2026-11-04; an unfair one is recorded in the declined table), and
  `solutionQuality` reads `Fully Met` on both criteria.** Then prechecks, the Scope Gate and Auto Review:
  **Auto Review `approved` at 3/3/3 is what approves the problem**, and it is the target the loop serves;
  a third suggestion is closed from the partial requirement `fairness` names, a first or second is left
  when closing it would cost a round.
**A check that is fixable only in a frozen Dockerfile is permanently blocked, and that is a valid
terminal state.** Once the user has ruled the fix out of scope, prove no in-scope workaround exists,
record the proof in `handoff.md`, **stop re-triggering the check**, and converge on the rest with a
named exception. Without this rule the check is an infinite loop. One run proved its
`environmentQuality` failure was Dockerfile-only by running the exact non-root probe by hand and
showing it succeeded locally and could not in the image; that proof is what made stopping defensible
rather than lazy.

`environmentQuality` is **not** on that list. It is soft-gating and mostly ignorable: its findings
almost always demand a Dockerfile edit, which is frozen and needs the user's approval plus a portal
Rebuild. Do not hold the finish line open for it, and do not run it speculatively. If the user asks,
run it and report; if it fails, describe the fix and let them decide whether the rebuild is worth it.
The one exception worth escalating is the offline-eval hazard, which surfaces in `verifySolution`'s
message rather than here and is a genuine blocking defect.

That is the quality-check finish line, not the engagement's. **Auto Review** comes next (Step 7:
`run-one "$ID" autoReview`, after the Phase 0 recapture and with nothing stale). Treat its findings
as one more round of this loop. When `gate` prints GO (HUMAN REVIEW, or Auto Review approved with
any bands), the engagement continues into **Phase 5 (2 Vega + 2 Orion, the stronger to 4, the other to 4, 4 Nova, the one re-review, the FP check)** and then
**Phase 6 (submit + human review)** below — in that order; submit is gated on the rollout criteria.

**The target is a `verifyFairness` PASS with at most two coverage suggestions (the user's rule, 2026-11-04), reached from the covered count.** Read `olympus.sh fairness "$ID"` first, not the raw JSON: `output.requirements[]` is the panel's list of the description's requirements, each with `covered` (`yes` or `partial`), `coveringTests` (the hidden tests it credited) and `sourceQuote` (the sentence of the description it read); `output.coverageSuggestions[]` carries one entry per gap (`requirement`, `area`, `gapKind` such as `single_point`, `sourceIfAdded`, `suggestion`); `output.tests[]` carries every hidden test with `fairness` (`Prompt-stated`, `Repo-discoverable`, or a ruling) and `concerns`. The readout prints **COVERED n/N**, then every `partial` requirement with its source sentence, its covering tests (often `none`) and the suggestion that closes it, then the rulings, then CONVERGED or NOT CONVERGED. A `partial` row is the whole job: the sentence it quotes is where the test belongs, and the suggestion says which shape is missing (docetl `kh7dhbss` read 8/10 with two partials and two suggestions and moved ahead; goda `kh71rz79` read 12/12 with none). The `REVIEW` line of `report` carries `fairness covered=n/N sugg=k` for the same reason. With one or two left the loop is converged: the gate, Auto Review and **approved at 3/3/3** come next, and that verdict, not an empty suggestion list, is what approves the problem. Each fairness run
generates ideas against whatever the suite currently is, including on runs that rate the suite
fully fair, and the list shrinks only when a suggestion is implemented (it disappears from the next
run) — so close the partial rows, fair ones first, in the same round they appear, and
record every unfair one in the declined-as-unfair table with its reason **and the command plus output that proves it** (every reversed decline on record lacked the measurement; a re-raised item is re-measured with the repo's build tags before it is declined again). Measured across nine
consecutive PASS rounds on a suite that was *not* driven that way: `3, 3, 3, 3, 3, 3, 2, 2, 4` —
the last round produced *more* than the first, most of them repeats (one class re-raised **six
times** across fairness and `autoReview`). A suggestion still listed is not done. The one thing
that does not keep the loop open is a repeat of a recorded decline — a suggestion the panel keeps
re-raising after you declined it with a reason. That is why the declined table is pinned at the top
of `handoff.md`: it turns "is this new?" from a re-read into a grep, and it is what lets the loop
terminate at "empty, or only recorded declines" without a single extra fairness round.

**The panel hands out one sibling per round, and the hour per round is the local sweep, not the check (2026-10-12, read off a transcript: eleven rounds of one to three suggestions, 8.75 tokens, about five hours).** When a round lists suggestions, walk the coverage grid for that family and add every obvious sibling in the same push; prove the new tests with `twobytwo` and `replay-local --jobs N` on the wrong designs (the replays now run in parallel like `mutscan`), and keep the whole firewall - `mutscan`, `repeat`, `pregate` - for the push that ends the loop, not before every 1.25-token check.

**A fairness *ruling* names a class, not a test.** When one lands, name the class and sweep the whole
suite for every other instance in the same round. `unfairTestCount` going 2 → 3 → 2 → 1 across
consecutive rounds is not convergence — it is the signature of repairing instance by instance while
the panel finds the next one. One run lost three cycles to exactly that. Details in
[references/check-playbook.md](references/check-playbook.md).

**A green board is not the finish line — the covered count is.** Green is necessary and not
sufficient. You keep going while three or more coverage suggestions remain and any of them is one you judge **fair**; you
stop when at most two remain (the user's rule, 2026-11-04), or when every remaining one is unfair with the reason recorded. Implementing a fair suggestion will
often take the board temporarily red again; that is the loop working, not a mistake, and it is not a
reason to hand back early.

One run read this the other way and drew the wrong lesson from a real failure: it implemented a
suggestion past green, the new test pinned top vertical alignment, fairness came back FAIL, and it
concluded it should have stopped at green. **The bug was the assertion, not the decision to
continue.** The test asserted a placement policy the description never stated — the failure mode
Step 4 is about. Continuing was correct; writing an unfair assertion was not. Fix the assertion
discipline, not the stopping rule.

The one thing worth surfacing to the user rather than deciding alone is a suggestion you judge fair
but expensive — one that needs a description change, a Dockerfile edit, or a large test rewrite. Say
what it would cost and let them weigh it. Everything else: keep going.

The **Verifier Incompleteness audit** (`verifierIncompleteness`) is never fired and never read —
standing policy; see Step 3. `verifyFairness` and `solutionQuality` are the loop's only oracles.

Never call `problems submit` or `problems lock` unless the user asks in the current session.

## Checks are stochastic — a verdict can change with nothing changed

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review, that section and the script's own output win; the rest of this section stands.

The loop is framed as *fix → re-run → converge*, and that framing quietly implies a verdict is a
function of the artifacts. It is not. Observed, on **unchanged** content:

- `autoReview` returned `revision_requested` **24 times and then `approved` on run 25 against
  byte-identical artifacts**. Nothing was edited between run 1 and run 25. Cost: **7 h 46 m** of check
  compute producing zero information.
- `taskQuality` criterion 04 read UNCERTAIN, then PASS on a re-run with nothing edited, then FAIL many
  rounds later. It was naming a real defect the whole time.
- `environmentQuality` PASSed twice and then FAILed with the **Dockerfile byte-identical throughout**
  (same SHA-256 at both ends). The sandbox changed under a fixed image.
- `verifyFairness` rated 34, then 35, 35, **38**, 36, 36, 36, 36 tests on a suite that only ever grew.
  "Tests rated" is not a coverage measure.

Three rules follow, and they are load-bearing:

1. **Never re-run a check hoping for a better verdict.** That is sampling, not fixing. The one
   sanctioned exception is the *single* re-run on a `descriptionQuality`, `verifyFairness`,
   `verifyFlakiness`, `dockerfile_validation` or `test_patch_format` FAIL against content you did
   not touch, before you change anything — and for `solutionQuality`, after a false finding has been
   reproduced-as-false and declined with the evidence logged, because a declined FAIL still blocks
   Auto Review. A third FAIL on untouched content is a report to the user, not a fourth roll.
2. **When a finding recurs across runs, its frequency is the signal — and a run that omits it is not
   evidence it is fixed.** The approving run above did not *examine* the two findings that had
   recurred most; both defects shipped, and both reproduce with no grader involved. Keep a recurrence
   table when a panel is run more than twice.
3. **If asked to loop until approved on frozen artifacts, do it — and report the result as a sample.**
   Give the recurrence table and state plainly which findings the approving run did not examine.
   Reporting a die roll as a certification is the failure mode here.

## When two panels contradict each other

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review or the FP panel as one of the panels, that section and the script's own output win; the rest of this section stands.

They will. The panels have different jobs and no shared memory, so a class of assertion one keeps
asking for is a class another keeps rejecting. The precedence rule is **not** simply "fairness
always wins" — that settled the Verifier Incompleteness audit, which is no longer run at all. Between `verifyFairness`
and `autoReview` it depends on how hard the ask is:

- **Fairness ruling (blocking) vs. fairness coverage suggestion (advisory)** → the ruling wins. Never
  add an assertion that the same panel would reject.
- **Fairness ruling vs. `autoReview` advisory finding** → the ruling wins; record the decline.
- **Fairness *suggestion* vs. `autoReview` **material** issue (Medium/High)** → **neither declining
  nor implementing is right. Change the contract instead.**

That last case is the one that eats rounds. The observed run: fairness suggested decoding the CLI
`--json` output and asserting its fields; it was declined five times running as a response-shape the
description never chose — correctly, under the fairness test. Then `autoReview` raised the *same*
gap as a Medium issue, on the grounds that a handler could do the store work and return empty JSON
and still pass. Both panels were right. The assertion was unfair **and** the coverage hole was real.

The resolution is the second repair, used deliberately: **state the contract in the description, then
assert it.** One clause naming what each `--json` mode prints, and what key each HTTP route answers
under, converted a five-times-rejected assertion class into a fair one. The next fairness run passed
with the new assertions in place and explicitly listed "wrapper keys" among the things the prompt now
names.

So the trigger for switching from *decline* to *specify* is a **material issue from another panel on
the same gap**, or **the third raising of the same declined item by any panel** — not the advisory
list repeating itself once. The advisory list repeats forever by design; a Medium/High finding, or
a class that three separate runs keep circling, means the hole is worth words in the description.
One engagement closed three rounds of findings with a single class-level description rule.

The full precedence chain, gating before advisory, real before speculative: fairness *ruling* >
agent-run `fault: problem` verdict > `taskQuality` > `solutionQuality` > `descriptionQuality` FAIL
> `autoReview` High > fairness coverage suggestion / verifier gap > `autoReview` Medium and P4
heading notes > `description_conciseness`. A conciseness HIGH that wants the anchor of a tested
requirement deleted is declined every time; a `descriptionQuality` FAIL that wants a scaffolding
heading gone beats an `autoReview` P4 that wanted it kept.

When `autoReview` `revision_requested` and `solutionQuality` disagree on the same family for a second round, the gate wins - Auto Review has no decline path - so the family is settled on Auto Review's reading and the `solutionQuality` dissent is recorded (one problem spent about fifteen rounds flipping a bound family between the two).

Two guards on this:

- **Specify only the surface that was flagged.** The CLI and HTTP contracts were named because they
  were flagged; MCP result payloads were left unspecified because nothing rated them material. Do not
  pre-emptively pin every surface — each pinned schema is more contract a solver must guess exactly.
- **Expect the word count to grow, and pay for it inside the ceiling.** Every "state it" repair costs
  words; `description_word_count` counts the title too, and the limit to write to is 400 (its live fail line read
  1,000 on 24 Dec 2026, see the Description.md rule above). A description at the ceiling with every tested requirement
  anchored beats a lean one with a fairness failure — and the words come from deleting whole bullets of
  motivation or restatement (one engagement added six hint clauses while the count went from 960 to 955,
  before the cap), never from a tested behaviour; a rule family that will not fit is cut with its tests
  (author cheat `cut4`).

## Throughout — keep the log honest

Append to `handoff.md` every round: which checks were run, the verdicts, the root cause of each
failure, the fix, the local verification result, the push hashes, and — most valuable for later
rounds — **every suggestion declined and why**. That record is what stops round eight from undoing
round three.

Keep two standing tables at the **top** of `handoff.md`, above the turn-by-turn narrative, and update
them in place. The narrative is for what happened; these are for lookups you will do every round, and
prose-searching a growing log for them gets slow fast:

| Declined suggestion (area) | One-line reason | First declined |
| --- | --- | --- |
| CLI `--json` field assertions | response shape the description never states | turn 5 |

| Host quirk | Workaround | Note |
| --- | --- | --- |
| keg-only gettext, `libintl.h` missing | `CXXFLAGS=-I$(brew --prefix gettext)/include` | host only — not a challenge defect |
| test binary spawns `./http-test-server` from cwd | run from `test/` | host only |

The host-quirks table matters more than it looks. Two local failures in one run were the *host's*,
not the challenge's, and both briefly looked like challenge defects. Without the note, a later round —
or a later session — re-diagnoses them and may "fix" them in the Dockerfile or `test.sh`, where they
do not belong and where the Dockerfile freeze makes the mistake expensive.

**Every turn ends with the status block.** The last command of every turn is `"$OLY" report "$ID"`, and its ten lines are the last thing in the reply, verbatim, in one fenced block, nothing after it (a turn that fired a trigger runs `report` after the trigger returns; a line that could not be read shows `-`, never a guessed value). Before it, tell the user which files in `deliverables/` changed, by name. If none
changed, say so.

## Phase 5 — the strong probe (2 Vega + 2 Orion) the moment HUMAN REVIEW shows (or the re-eval, when offered), the stronger codename to 4 (1 of 4), the other to 4 (0 of 4), then 4 Nova (all fail, above 400K), one re-review, the FP check, before submit

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names HUMAN REVIEW, the old probe, the cohort for the FP panel, the old agent rows and their plan states (`STRONGER`, `ALTERNATE`, `TWO_SOLVERS`, `NOVA`, `TOO_EASY_STRONG`: since 21 Nov 2026 only Orion is capped and Vega has no cap) or the old prices (points 3 to 7 above are the current drive), that section and the script's own output win; the rest of this section stands.

**Entry condition: `scripts/olympus.sh gate "$ID"` prints `ROLLOUTS: GO`** — the problem reads a
**fresh** HUMAN REVIEW: Auto Review `approved` on the current version, any bands, nothing pushed
since, with no rollouts yet (also the latest review `approved` on this version, or a human-review
state on the problem; status `accepted` is DONE, and `gate` reads HOLD there). The bands never gate; staleness does. The pools plus a passing FP check are what turn HUMAN REVIEW into APPROVED.
`revision_requested` / `request_changes` is a fix round back in Step 7; `rollouts-run` refuses on
NO-GO. The author cheats apply by the **STATE** `criteria.mjs` prints (`olympus.sh criteria`, also inside `gate`, `rollouts` and `tick`): **`2emh`** on any Nova pass (the structure row needs Nova at 0 %, and nothing dilutes it), on a second solver (two of the three with a pass: harden against the weaker one's path) or on a pool over 25 %; **`2ctx`** when the 4 Nova runs average 400K tokens of sequence length or less; **`2hld`** when Orion and Vega both read 0 of 4.

Band evidence: the bar itself is the band. Under v1 accepted small problems showed observed pass
rates of 0.10-0.30 with Nova (then gemini-3-flash) as the only solver; re-read under v2 the one
accepted problem with strong runs reads Nova 0/13, Orion 0/1, Vega 1/1 - the small dense core holds
against Nova and lands a strong pass - and the open questions on every new problem are the **structure** (exactly one of
Orion / Vega at 1 of 4, the other at 0) and the **context**: whether Nova's 4 runs average above 400K. `No false positives: warn` appeared on most accepted
problems and blocked none of them.

Agent runs are the ground truth for difficulty and fairness, and **the submit gate reads them**:
`fair`, `solvable` (≥1 pass of the 12), `codenameCoverage` (≥4 completed runs on each of Nova, Orion and Vega),
`passStructure` (exactly one of the three solves it, more than 0 % and at most 25 %; the other two at 0 %), `novaSequenceLength` (the Nova average > 400K; pending until 4 are measured),
`agentNoCheating`, `agentNoEnvBlocker` (one flagged run fails it), `agentNoFalsePositives` (12 working runs). All of them reset on every push, and every run of a previous agent line-up drops out of the pools, so the pool that satisfies them is run on
the **final** version — after the last `test.patch` edit, once `gate` printed GO. The
mix is **the user's order (2026-10-22), 4 + 4 + 4 in four batches: the strong probe - 2 Vega + 2 Orion, 28 tokens - then the stronger of the two to 4 (its rate at 4 is the requirement: 1 of 4), then the other to 4 (it must read 0 of 4), then 4 Nova (16 tokens; all must fail, above 400K on average) - 72 tokens in all, each batch read before the next is paid for (`rollouts-run` fires the one the plan names)**, never the platform's `--preset full` (6 Nova / 2 Orion / 2 Vega no longer matches the rows). Each batch is a
trigger on the platform after the image — and it is **standing-authorised**: the moment `gate`
prints GO the probe runs, with no check-in, preceded by every fix you already know about.

```bash
scripts/olympus.sh gate          "$ID"            # the gate, free: must print ROLLOUTS: GO (HUMAN REVIEW / approved, any bands)
#                                                   --human-review asserts the portal's badge when the JSON does not show it
scripts/olympus.sh criteria      "$ID"            # THE BAR, free: the server's pools, the three rows, the banner, the STATE, the PLAN and its cost
scripts/olympus.sh rollouts      "$ID"            # the tally by codename + the bar + platform criteria. Read first: runs may already exist
#                                                   from the platform or a prior session - and count for nothing (a previous line-up)
scripts/olympus.sh reeval        "$ID"            # the portal's Re-eval offer, free (gate prints it too): eligible / runCount / tokenCost.
#                                                   eligible = only test.patch / solution.patch changed since the last batch(es); the solver work is preserved
scripts/olympus.sh reeval-run    "$ID"            # WHEN ELIGIBLE, in place of rollouts-run: the preserved patches re-graded (30 % of the fresh price; no solver re-run).
#                                                   standing-authorised at GO, no check-in; lands as a reeval-<uuid> batch with reEvalRound set
scripts/olympus.sh reeval-wait   "$ID"            # foreground poll, 100 s a call; exit 3 = still running, the same command again. Then `rollouts` reads the pools
scripts/olympus.sh rollouts-run  "$ID"            # standing-authorised, no check-in. FIRST = 2 Vega + 2 Orion (--solver vega/orion --evaluator orion --count 2);
#                                                   run again each time the batch lands: STRONGER = 2 more of the codename with the pass (none: Vega), ALTERNATE = 2 more of the other, NOVA = 4 Nova.
#                                                   refuses on NO-GO, on HOLD (TOO EASY / CONTEXT SHORT / TOO HARD / MEASURING / every row passing) and while
#                                                   `reeval` reads eligible (a fresh batch dismisses the offer; --fresh on the user's word only)
scripts/olympus.sh rollouts-wait "$ID"            # foreground, 100 s a call; a batch takes 18 min median, p90 34 - exit 3 = the same command again. Local work between two calls — no pushes
scripts/olympus.sh rollouts      "$ID"            # the tally; then the decision table below
```

### The re-eval — the portal's **Re-eval N** button, driven

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names the FP check or Auto Review after a re-eval (Trial QA is re-run after it), or the old price (30 % of the fresh price: 19.2 tokens for 4 Orion, + 6 a Vega run, at the prices of 8 Dec 2026), that section and the script's own output win; the rest of this section stands.

The platform keeps every batch's solver patches. When any run among the problem's **last 100** has
solver inputs equal to the current version's — description, Dockerfile and commit byte-identical, so
only `test.patch` and/or `solution.patch` differ; a byte-identical `version create` does not break it
— the rollouts card grows a green **Re-eval N** button (and the Run Rollouts dialog a callout, *"N
rollouts from K batches can be re-evaluated instead"*): grading + evaluation re-run on the preserved
patches, no solver re-run, no solver charge. Since 2026-09-26 that reaches back over the history, not
just the latest batch: **reverting the description to the one an old batch ran on re-offers that
batch**, however old within the 100. A fresh batch dismisses the offer. Measured 2026-09-25 on a ten-run cohort:
**12 tokens against 150** for the same ten runs fresh (15 per Nova run then; since 2026-10-09 the price is
`reEvalPriceRatio` 0.3 of the fresh cost - Nova 4, Orion 6, Vega 8 a run - about 17 tokens for the 12-run pool), every run starting at
`progress=75 / Evaluating Agent Attempt`, batch `reeval-<uuid>`, `reEvalRound: 1`, all ten complete
**2.6–3.8 minutes** after the trigger (a fresh batch: 18 median). Four minutes after they landed the
FP check read `running` with nobody in this skill having fired it — the platform (or the open portal)
re-runs it on new passes: **read `fp` before `fp-run`**, a second trigger beside a running one is refused. The button is
`reEvalRuns.getReEvalOffer({versionId})` → `{eligible, runCount, tokenCost, cohortHash, keepPaths,
sources[{runId, label, verdict, verdictRound, batchTag, batchName}]}` — `sources` is the portal's
**preview**, the exact runs and batches the click would re-grade, each with its latest verdict (and
the re-eval round that produced it) — or `{eligible: false, reason}` with `reason` one of `no_runs`
(the CLI sees no runs for this version; verify the signed-in Rollouts offer if matching prior
batches exist), `runs_fresh` (nothing stale to re-grade: push first), `no_sources` (a fresh batch
dismissed them, or no run in the last 100 matches the current bytes; wrong on pixi #4569, so verify it like `no_runs`), `solver_inputs_changed` (the
description, Dockerfile or commit moved). Trigger: `reEvalRuns.triggerReEvalRuns({versionId,
cohortHash, runCount, useGeneralTokens?})` → `{batchTag}`, the hash pinning the previewed cohort.
Recovered from the portal bundle like the precheck action, replayed by `scripts/prechecks.mjs reeval |
reeval-run | reeval-wait` (`reeval` prints the reason or the preview; `reeval-run` prints the preview,
then fires). The **server** decides `eligible`; the portal only disables the button by the Run
Rollouts gates (readiness prechecks / Scope Gate / quality checks pass, image built and fresh, nothing
in flight, version unlocked). The stock CLI has no verb for it. InvokeAI #7518 confirmed the
`no_runs` case again: after its tests-only push the CLI read `no_runs` ("8 stale graded runs"),
and the user's re-eval of the eight from the signed-in Rollouts panel went through and matched the
local replay run for run ([case, lesson 7](references/approved-invokeai-7518.md#7-trial-qas-false-passes-exact-tests-a-full-replay-a-re-eval-that-matched-run-for-run)).
gVisor #5270 measured the scope: after runs that ended `fault=infra`, and again after a FAILED Trial QA, the re-eval
re-graded exactly the graded runs (7, then 8), never the infra-failed ones, while the CLI read `eligible=false`
(`no_runs`) throughout; the page's **Re-eval N** preview was the truth. When two candidate test patches predict
differently by scope (there 7 graded runs against 14 with the infra runs), ask the user for N before the push.
**A finished run without a verdict is in the offer.** On Nushell #13632 (25 Dec 2026) a Vega read `status=completed`,
`fault=agent`, no verdict, `tokensAutoRefunded=true`: its evaluator had failed with "create sandbox failed: your
organization is at its limit of 10000 reserved vCPUs". `rollouts` counted it as infra and `failmap` left it out, but its
`testLog` on the platform read 30 of 30. After a push of the tests and the solution the CLI read `eligible=true` with
`runCount` 8, this run included, before any check was paid. So after a cohort without a solve, read the `testLog` of
every run that has no verdict (`runs artifact <ID> <run> --key testLog`), replay its patch, and look at the offer's run
list before writing a hint: a prompt edit would have thrown that solve away. The re-evaluation then graded it like the others,
as a pass, and Trial QA reviewed it.

- **`gate` reads the offer** and prints `RE-EVAL: ELIGIBLE (N runs from K batches, C tokens; passes
  now: P)` or `not offered (reason=…)` beside GO; `reeval` prints the preview — read it before firing,
  it is what the click re-grades. At GO, use an offered re-evaluation within the user's launch
  instructions. If the user owns launches, report the offer, cohort and price and wait.
  A fresh batch can dismiss the offer. Use `--fresh` only on the user's word.
- **Use the same current rollout gate as a batch.** Reconcile the five prechecks, Scope Gate, all
  seven quality approvals or official clearances and the current verified image on the published
  revision. Confirm `ROLLOUTS: GO` before acting on the offer. Keep that revision fixed while
  the batch is running.
- **What lands:** a new `reeval-<uuid>` batch, one run per preserved run, each with `reEvalRound`
  set (`runs view --json` passes the field through); the offer reads `eligible: false` the moment it
  fires. `rollouts` reads those runs in the pools (`RE-EVAL of preserved solver patches`); the
  decision table applies to them unchanged, and a re-graded pool satisfies the FP panel's 12
  working runs when it held them — no second batch. Failed re-evaluations stay retryable (the offer returns for
  them); successful ones keep their verdicts.
- **Where it appears in this skill:** the FP repair (a discriminating test whose sentence already
  stands in the prose), the shadow panel's closure (same shape), a `2hld`
  harness/assertion fix, a hardening that tightened only tests and reference. A hint, an ambiguity
  rewrite, an added sentence or a Dockerfile change moves the description or the image:
  `solver_inputs_changed`, a fresh batch — **unless the description is reverted byte-exact** to the one
  an earlier batch ran on, which re-offers that batch: a hint that moved nothing is rolled back and
  the pre-hint cohort re-graded against the current tests for 12 tokens, and the 2emh rule "revert to
  the last version that had passes" now costs a re-eval, not a batch.
- **After it:** `reeval-wait` (foreground; `rollouts-wait` also sees it) → `rollouts` → the FP check
  on the new passes (`fp` first: `running` means it already fired on its own — `fp-wait`; `stale` /
  `not_run` means `fp-run`; `autoReview` once more first - the re-graded ten staled it, and `fpgate` refuses while it is owed) → `fpverdict` → submit. Every `reeval-*` tag gets its `handoff.md` line like a `batch-*` one.
- `keepPaths` (the dialog's "protected folders", `fpReview.setFpKeepPaths`) is printed by `reeval`,
  never set by this skill.

The trigger has four guards, each a literal refusal and each a to-do: `Prechecks are stale - re-run
them before running agents`, `The Scope Gate is stale - re-run it before running agents`, `Quality
checks are stale...` / `Quality checks must be run before running agents` (a *running* check counts), and `Quality checks must not have failures before
running agents`. **Nothing is pushed while a batch runs**: a push voids every run in it and resets
the criteria - and nothing is pushed after one either: a push after a completed batch resets the agent criteria and voids the cohort, a harness-only change included, so rollouts are the last action before submit. The one forgiven push is a **tests/solution-only** one: the platform then offers a **re-eval** — the same patches re-graded against the new bytes in a `reeval-*` batch (`olympus.sh reeval`, the section above; it once did this on its own 28 minutes after such a push and read the criteria from it — the offer is now driven, never waited for). A description or Dockerfile edit voids the cohort with no offer — a byte-exact revert of the description to an earlier batch's brings that batch back as an offer (the last 100 runs are in reach). Across 33 accepted problems 217 batches were run after the first in-band batch and only five problems submitted there: the in-band batch is the submit signal, the FP cohort's second batch the only sanctioned follow-up. Every `batch-*` and `reeval-*` tag on the problem gets a line in `handoff.md`; five stale passes with no record once vanished from a reading. A `reeval-*` batch — yours via `reeval-run`, or one the platform launched on its own after a push
or after submission (mixed solvers) — is read by the stop rule exactly like a `batch-*` one when it is
the latest live non-hinted batch: it is the cohort re-graded on the current bytes (`rollouts` says
`RE-EVAL of preserved solver patches`). A hinted batch never is. `runs show` is broken; read runs with `runs view --json` and
`runs artifact <ID> <run> --key evalResult|solutionPatch|trajectory|testLog|workspaceDiff`, and pull
every `output` you will want *before* the next push stales it.

**Decision table — read it off the STATE line (`olympus.sh rollouts` / `criteria`), which reads the
server's pools: every live (`stale:false`, `scratched:false`), unhinted run of the current line-up,
by codename, `fault` in `agent|pass|problem|cheat`; `infra` and `cancelled` are neither pass nor fail
and are auto-refunded. The FP check comes before any judgment about difficulty: a strong pass may be
a wrong solution.**

| STATE | Do |
| --- | --- |
| **FIRST** (nothing live under the current line-up) | The strong probe: `rollouts-run` fires 2 Vega + 2 Orion on the same bytes (28 tokens). While it runs, the local work that needs no platform: `replay "$ID" "$PIN" --all` on any earlier patches, the shadow panel's probes written. |
| **PROBE** (a strong codename short of 2, none in flight) | Fill it on the same bytes (`rollouts-run`); the probe is read whole. |
| **STRONGER** (the probe is in; the codename with the pass - with none, the preferred one, `OLYMPUS_STRONG`, Vega by default - is short of 4) | 2 more of it (`rollouts-run`): its rate at 4 is the requirement, exactly 1 of 4. When the preferred one read 0/4 the other gets its 2 more here before anyone calls it too hard. |
| **ALTERNATE** (one strong codename at 4 with 1 pass, the other short of 4) | 2 more of the other (`rollouts-run`): it must read 0 of 4 - the structure row needs the other two models at 0 %. A pass there is TWO_SOLVERS, not a success. |
| **TWO_SOLVERS** (two of the three with a pass) | **`2emh` against the weaker solver's path**: read its passing patch and trajectory, harden exactly what it got through, replay every patch, `newversion`, push, the re-review lane to a fresh HUMAN REVIEW, the probe again. Never dilute with more runs: the other two must read 0. |
| **NOVA** (exactly one strong solver at 1/4, the other at 0/4) | 4 Nova on the same bytes (`rollouts-run`, 16 tokens): all must fail - the problem must be extremely hard for Nova - and average above 400K. Read them the moment they land: a pass or a near miss is `2emh` now. |
| **NEAR MISS** (gate-level, the user's rule of 2026-10-11: a live Nova run that did not pass but missed by `OLYMPUS_NEAR_MISS` hidden tests or fewer, default 1; `olympus.sh nearmiss` reads each run's `testLog` count once into `fp/nearmiss.tsv`) | **`2emh` now, exactly as for a Nova pass**: no Nova may pass, and a miss of one is a pass that has not happened yet. Read that run's trajectory and the one test it failed, deepen the rule it nearly cleared in place (an interacting rule + its reference + its test), replay every patch, push, the re-review lane, a fresh probe. `gate` reads HOLD and `rollouts-run` refuses the cohort until the bytes change; `tick` prints `near-miss=<n>(closest <missed>/<total>)` on the STATE line. |
| **TOO_EASY_NOVA** (any Nova pass) | **`2emh` now, before another token is spent**: read the Nova pass's `solutionPatch` + `trajectory`, deepen the core in place (a stated interacting rule with its reference code and its test; never widen), replay every patch, `newversion`, push, the re-review lane to a fresh HUMAN REVIEW, the probe again. Every run re-runs. |
| **CONTEXT_SHORT** (the Nova average at or under 400K over its 4) | **`2ctx`** (below): the task does not force a long horizon. More files the solver must read, end-to-end verification runs, an invariant to hold; then push, the re-review lane, the probe again (every pool re-runs). `rollouts-run --more` continues on the user's word only. |
| **MEASURING** (Nova runs whose sequence length the worker has not written yet) | Wait: `tick` again in a few minutes. Nothing to fire. |
| **COHORT** (a dilution round the user asked for, `--more`) | `rollouts-run --more --only <codename> --count N`: the user's shape, recorded on the batch line; never a way to rescue a second solver (the other two must read 0). |
| **TOO_EASY_STRONG** (a strong pool over 25 % at 4+: Vega 2/4) | **`2emh`** once (below). `rollouts-run --more --only vega --count 4` is one dilution round on the user's word (2/8 = 25 % is in band only with no further pass, and the other model must still read 0). |
| **TOO_HARD** (Orion 0/4 and Vega 0/4) | **`2hld`** — fairness triage (below), then the re-eval of the preserved runs or the probe again (2 + 2) after `gate` reads GO again (`gate` reads HOLD and `rollouts-run` refuses on these bytes). A fair 0/4 + 0/4 on a small dense problem is close to the target — one hint clause or a reference alignment, never a loosened test. |
| **FULL** with the FP verdict in | **`FALSE_POSITIVE`, or an OPEN row → the re-eval route**, the fast lane to approval: `ledger-sync` (every judge row into the ledger, the flagged patches into `fp/flagged/`) → `newversion "$ID" --force` → repair the **class** in `test.patch` and `solution.patch` **only** - the description, the Dockerfile and the commit stay byte-identical, because that is what keeps the platform's offer open → push → the **re-review lane** (what the push staled, Phase 4, Phase 0 recapture, Auto Review to a fresh `approved`) → `replay "$ID" "$PIN" --all` and `probe-run` on what will pass → `reeval-run` (the preserved patches re-graded at 30 % of the price in minutes; no solver runs again; the flagged pass falls, or the flag was wrong) → `rollouts` → `fpgate` → `fp-run` on what passes now. A closure that needs a sentence changed loses the offer and costs a fresh pool: close by test or by aligning the reference first, and change a sentence only when neither can. **`CLEAN` or `CAVEAT`** — the problem is **APPROVED**, the final goal, **and the content is frozen**: no hardening, no further batch, no re-eval, no push (`push` refuses) - every new FP check is a new draw by a panel that has reversed itself on the same patch. Record the pools (Nova 0/4 and the average, Orion a/4, Vega c/4), the per-run verdicts and the platform criteria in `handoff.md` and submit; **never harden after a pool in band, never push the rate lower**. |

### The FP check — the `noFalsePositives` criterion, exact drive

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names the FP check as a platform stage: it is Trial QA now (points 6 and 7 above; `trialqa`, `trialqa-run`, `trialqa-verdict`), that section and the script's own output win; the rest of this section stands.

A separate panel re-judges the **passing** rollouts: two or three judges + an adjudicator, verdict
`true_positive` / `false_positive` per pass. What it does, what it upholds and what it overrules is
in [references/fp-panel.md](references/fp-panel.md) - read it before the probe. The stock
`olympus` CLI has no verb for the check; it is driven through the gate:

```bash
scripts/olympus.sh fp      "$ID" --json   # read state - FREE, always start here. Fields: state
#                                           (not_run/stale/...), canRun, hasEligiblePasses,
#                                           hasMinimumRunCohort (12 working runs - 4 Nova + 4 Orion + 4 Vega: the four batches on the same version - `rollouts-run` again, nothing pushed between),
#                                           tokenCost, passed, resultSummary (per-judge + adjudication)
scripts/olympus.sh replay  "$ID" "$PIN"   # FREE: every live pass's patch into fp/patches/, the current suite run on each
#                                           (the reference is the control and must read green; --image <img> where test.sh is container-shaped)
scripts/olympus.sh probe-run "$PIN" fp/patches/<run>.patch   # FREE: the judges' probes (tests) on pin, reference, candidate;
#                                           writes fp/panel/<sha>/results.tsv. Every DIVERGES line is a ledger row; every OPEN row is closed
scripts/olympus.sh fpgate  "$ID"          # FREE: GO only when every live pass went through probe-run on these bytes, every divergence
#                                           is a ledger row, nothing is OPEN or TRIAGE, every CLOSED row proves itself, mutants and
#                                           flagged patches are red, the grid is complete, and every live pass passes the LOCAL suite
scripts/olympus.sh fp-run  "$ID"          # the trigger runs fpgate itself - spends tokenCost; standing-authorised on GO. Refused on
#                                           NO-GO; no flag skips the gate (--override asks for the user's word). Only when state is
#                                           not_run/stale AND canRun AND hasEligiblePasses (zero-pass batch = nothing to judge).
scripts/olympus.sh fp-wait "$ID"          # 100 s a call (20-41 min in all observed); exit 3 = still running, the same command again
scripts/olympus.sh fp-contest "$ID" --note '<why the probe is unfair, citing the description>'
#                                           one shot; note goes to reviewers verbatim; user-approved wording only
```

**Sequencing: once every row passes, before judging anything else - and after the shadow panel,
never before it or beside it.** Its subject is the strong passes - Nova has none by requirement,
and a Nova pass is `2emh`, not a panel subject; a pool with no strong pass has `hasEligiblePasses: false` and nothing to judge. It costs 8 tokens and needs a minimum
working-run cohort (`hasMinimumRunCohort`, `minWorkingRuns: 12` - exactly the 4 + 4 + 4 of v3; the panel refused short cohorts
(`minWorkingRuns: 10`, `workingRunCount: 5`) on three problems under v1 too), so the probe is followed by the cohort on the same version
(`scripts/olympus.sh rollouts-run "$ID"` again: it reads the pools by itself; nothing pushed
between - it refuses any repeat the plan does not call for and refuses to fire beside a live batch).
The shadow panel on each strong pass runs as it lands, and `fp-run` then judges the pool together. An OPEN row found on the way is
not closed between the probe and the cohort - a push there would void the probe and lose the re-eval's
sources; it is closed after the pool is in, through the re-eval route. A probe with a Nova pass needs no
cohort, there is nothing to judge and it is `2emh`; an infra gap is refilled by the same plan. If
`fp` still reads `minCohort=false` after the cohort, count the live ones (`rollouts`): an
`infra`/`cancelled` run does not count and a run of a previous line-up does not either, so re-run only those.

**Three things fire the check without this skill, and none of them is a reason to let it finish
over an OPEN row.** The platform fires it on its own a few minutes after a re-eval lands new
passes; the portal fires it when someone opens the card; a chain script written in an earlier
session fires it the moment the batch settles (the instruction "run the FP check as soon as the
batch finishes" produced two of one problem's three laps). Read `fp` first: `running` with the
ledger not yet clear means finish the panel now, and if a row comes back OPEN, push its closure -
the push stales the check and no verdict is issued. A chain script never calls `fp-run` before
`fpgate`.

Its full reasoning is portal-only — the CLI returns the verdict, `resultSummary` per judge and the
adjudication text, which is enough to act on; on a **stale** version the platform returns no judge
text at all, so **copy every judge row into `fp/ledger.tsv` and `handoff.md` the moment the verdict
lands**, before the push that stales it. A push after it stales it (`Stale — the task or its passing
runs changed since the last check`); a new version whose tests now fail the flagged run clears a
real FP — and the re-eval is how that is shown without a new batch: the flagged patch re-graded
against the repaired suite, in place. Then `autoReview` once more (the re-graded pool staled it; the one
re-review after the cohort, before the check), the FP check, then the user submits. Auto Review is run-bound, so a completed batch
flips it `stale` with nothing pushed; that is **not** a reason to re-fire it between the probe
and the cohort - `gate` reads it as fresh when the latest live batch on the current version is newer
than the last draft edit - and it is re-run exactly once, when every agent row passes.

Reading the verdict — `scripts/olympus.sh fpverdict "$ID"` classifies it; the rule is **a pass is
APPROVED, genuine or with caveats; a fail is a new version**:

- **`CLEAN`** (`passed: true`, every judge agreeing) - **APPROVED**, the final goal. The user
  submits (the one `autoReview` after the pool ran before the check; `fpverdict` names it only when it is still missing).
- **`CAVEAT`** (`passed: true` with a dissenting judge overruled by the adjudicator; the portal and
  `readiness` show `warn — Passed with caveats`) - **also APPROVED, the same final goal**; 49 of 71
  accepted problems carry this warn. Note the dissent in `handoff.md` and in the ledger as `WATCH`
  (a human reviewer may raise it: one dissent dismissed because the reference also failed came back
  from the reviewer as a reference defect) and submit (the one `autoReview` after the pool ran before the check). **Caveats mean
  APPROVED** — standing rule, no switch; never spend a version on a dissent, **and never touch the
  content again**: a later check is a new draw, and the dissent's probe is already written.
- **`FALSE_POSITIVE`** (`passed: false`) - an agent passed without meeting the task. **Read every
  judge on every run first** - the upheld probe, each dissent and each secondary note - into the
  ledger: a note left unactioned ("fixed internal names can collide with a user node ID") was a
  later lap's verdict, and a probe ruled unfair on one version was upheld on the next against the
  same patch. Then `newversion "$ID" --force`, **before any repair**: the failed version stays
  frozen as evidence, the repair lands on the new version. Reproduce the hole on the flagged run's
  own `solutionPatch` (`replay --runs <id> --probes <the judge's probe as a patch>`), never on "a
  build with its shape". Then repair **the class**:
  1. the cases come from the defect's own pattern, not from the judge's examples (a guard written
     for `backend-api.example` let `123-456` through; the second lap was its sibling);
  2. the flagged defect is built as a mutant and moved to every sibling function, surface and
     position, and the suite kills each (one read-context family took four rounds, one at a time);
  3. the whole axis the hole sat on is swept - every form, every entry point, every path with its
     own arithmetic (a boundary pinned on the session path stayed open on the cloned public path);
  4. each new test is proved four ways: red at the pin **by name**, red on the flagged patch, green
     on the reference, and `replay --all` with the predicted pass count written in `handoff.md`
     (two repair tests were pushed unproved and were green at the pin; one repair assertion was
     over-tight and rejected the legitimate pass).

  **When the replay predicts zero passes** the choice is: align the reference to the behaviour the
  passes share, where no sentence forces the reference's (solution-only, the re-eval is kept and
  the judges' probe then fails the reference too); cut the family whole - sentence, tests and
  reference code in one push (three such tests in a row re-zeroed the next batch: 0/10, 0/9, 0/5);
  or accept zero and `2hld`. **Holding the test and firing the check is not a choice**: "Held:
  every prior pass fails it" and "Held: repair only if the FP check flags it" were both followed by
  FALSE_POSITIVE on exactly the held case. A judge probe the **reference** also fails is a solution
  defect fixed on the new version with its fixture, never logged as a spec gap (the one logged that
  way was quoted verbatim in the manager's revert). A flag you believe is wrong is repaired the same
  way — the sentence the probe assumed goes into the description and its test into the suite;
  `fp-contest` (one shot, user-approved wording) only when the user asks for it.

One new version per FALSE_POSITIVE, every exposed hole batched into that single repair. Record old/new
version, the offending run(s) and the hole class in `handoff.md`. Version-create is automatic on an
unlocked draft; on `accepted` + `isLocked`, ask first.

### The re-review lane — from a new version back to a fresh HUMAN REVIEW

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names a new version, a fresh Auto Review or a fresh HUMAN REVIEW: the lane is now push → the staled checks in step order → `reeval-run` or a fresh cohort → Trial QA again, on the same version, that section and the script's own output win; the rest of this section stands.

No batch ever runs on a stale review. After an FP new version (or any push after a batch) the
line is walked again from where the push landed — and at its end the **re-eval** replaces the batch
whenever the platform offers it (the repair touched only `test.patch` / `solution.patch`):

```bash
scripts/olympus.sh newversion "$ID" --force          # v(n) -> v(n+1); v(n) stays as evidence
#   repair the CLASS on v(n+1): the discriminating tests + their sentence (or the alignment, or the family cut); nothing else moves
scripts/olympus.sh replay "$ID" "$PINNED_COMMIT" --all   # the prediction, BEFORE the push: which prior patches survive the new suite
scripts/olympus.sh leakscan; scripts/olympus.sh omitscan "$PINNED_COMMIT"   # on what changed
scripts/olympus.sh push "$ID"
scripts/olympus.sh next "$ID"                         # the fact map: re-run what the push staled
#   the phase-3 rules apply to whatever re-ran (a fairness list is worked to zero, a FAIL is fixed,
#   solutionQuality only if solution.patch changed); taskQuality / descriptionQuality stay held
scripts/olympus.sh next "$ID" --final                 # Phase 4: the held singles, once each
scripts/olympus.sh wait "$ID"
scripts/olympus.sh prechecks-run "$ID" --force; scripts/olympus.sh prechecks-wait "$ID"
scripts/olympus.sh scopegate-run "$ID" --force; scripts/olympus.sh scopegate-wait "$ID"
scripts/olympus.sh run-one "$ID" autoReview            # a FRESH approved on v(n+1) is HUMAN REVIEW
scripts/olympus.sh gate "$ID"                          # GO only on that fresh approved; prints RE-EVAL: ELIGIBLE / not offered
scripts/olympus.sh mutscan "$PIN"; scripts/olympus.sh replay-local "$PIN" fp/flagged   # the evidence, again, on the new bytes
scripts/olympus.sh replay-local "$PIN" fp/alt; scripts/olympus.sh repeat "$PIN"           # the second design still passes; the suite still repeats
scripts/olympus.sh replay "$ID" "$PIN" --all           # the prediction; probe-run every patch that passes or fails 3 tests or fewer
scripts/olympus.sh pregate "$ID"                       # GO before anything is fired (reeval-run and rollouts-run run it themselves)
scripts/olympus.sh reeval-run "$ID"                    # ELIGIBLE (the repair touched only test.patch / solution.patch): the preserved patches re-graded at 30 % of the price, no new batch
#   -> reeval-wait -> rollouts (the reeval-* runs are the pools on the current bytes) -> run-one autoReview ONCE (the re-grade staled it) -> replay + the shadow panel on what passes NOW
#      (read `fp` at once: the platform fires the check by itself minutes after a re-eval) -> autoreview-wait -> fpgate -> fp-run -> fpverdict
scripts/olympus.sh rollouts-run "$ID"                  # not offered (a sentence entered the description): standing-authorised, no check-in; the Nova probe (4)
#   -> rollouts-wait -> rollouts -> rollouts-run again for each batch the plan names (the stronger codename to 4, the other to 4, 4 Nova) -> replay + shadow panel on the strong pass
#      -> every row passes: run-one autoReview ONCE (the pools staled it) -> autoreview-wait -> fpgate -> fp-run -> fpverdict;
#      CLEAN / CAVEAT = APPROVED and frozen (gate reads HOLD) -> submit (user)
```

A `revision_requested` on the way is a fix round (Step 7), and the batch that follows runs on the
version that fix produces, after its own fresh review. Every FALSE_POSITIVE starts the lane again on
a fresh version; the record has no cap, but each lap is reported to the user with the verdict, the
hole class and the version pair. A pass — genuine or with caveats — ends it: APPROVED.

Platform `runs failed` (status `failed`, `fault: infra`) are neither pass nor fail — they are
outside every pool. `rollouts-run` refills the gap on the same bytes (the plan reads the deficits
again) before the pools are judged; if two or more runs of one batch are `infra`, read
their logs first - an image at fault is a Dockerfile round, not a top-up. `environmentBlocker.detected == true` on any run
is an environment defect first: fix it (usually Dockerfile — frozen, ask) before reading verdicts.

### The FP pregate — everything that can be known before the solvers run

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names the FP check or Auto Review as what the gate stands in front of (it stands in front of the rollouts and Trial QA), that section and the script's own output win; the rest of this section stands.

`scripts/olympus.sh pregate "$ID"` is run by `rollouts-run` and `reeval-run` themselves. It reads
six things, and each is a file a command wrote:

| # | What it reads | Written by | NO-GO when |
| --- | --- | --- | --- |
| 1 | `fp/grid.tsv` against the sentences of the current `Description.md` | the author; checked by `gridcheck` | a sentence lacks a cell on one of the twelve axes; a cell names a test that is not in `test.patch`; an `na` has no reason; a universal sentence has no `gen:<test>:<n>` cell; a preservation sentence reads `na` on preservation |
| 2 | `fp/ledger.tsv` | the author and `ledger-sync` | a row reads `OPEN`, `TRIAGE` or `TRIAGE?`; a replayed run that ran 0 tests has no `harness` row; a `CLOSED` row has no proof or its proof is false; a `WATCH` / `UNFAIR` row has no measurement |
| 3 | `fp/mutscan.tsv` | `mutscan` | scanned on other bytes; fewer than 30 mutants that built and ran (or all, when fewer exist; `nobuild` is not a kill); a survivor with no ledger row carrying `mut:<id>` |
| 4 | `fp/flagged/` + its `replay.tsv` | `ledger-sync`, `replay-local` | a patch a panel flagged passes the current suite and its rows were not closed by a cut, a narrowed sentence or an aligned reference |
| 5 | `fp/solvers/replay.tsv`, `fp/replay.tsv` | `replay-local`, `replay --all` | fewer than three distinct candidate patches replayed on these bytes; a local solver's patch that is a copy of the reference |
| 6 | `fp/alt/` + its `replay.tsv` | the author, `replay-local` | no alt patch, or none that passes the current suite; an alt that is the reference's design again (eight production lines in ten); an alt failing a test with no `alt` row naming it |
| 7 | `fp/repeat.tsv` | `repeat` | missing or on other bytes; fewer than five green reference runs, or two with different totals; a green test at the pin |
| 8 | `fp/panel/<patch sha>/` | `probe-run` | a candidate that passes (three judges) or fails three tests or fewer (judges A and C) has no signed results on these bytes |

**A sentence added later has no cell and no probe**, so a hint, a repair sentence or a
clarification turns both gates NO-GO until its cells are written and the panel's probes cover it.
That is the "hint is a promise" rule, enforced.
After a prompt edit, write the new sentence's judge A and C probes once into `fp/panel/common/` under its new
sentence id, and give each blind solver its own judge-B panel. On gVisor #13688 item 8 read NO-GO (no A/C probes for
the B1 sentence, blind-s1/s2 panels on the old bytes, no panel yet on blind-s3 and Vega #6) until all were there, then
GO on all 8 items ([case, lesson 8](references/approved-gvisor-13688.md#8-the-local-review-before-trial-qa)).

**The local cohort.** Before the probe there is no passing patch to look at, and the first
one the platform produces can be judged before this session has read it. So candidates are made
here: at least three solvers, each a separate subagent given `Description.md` and the repository at
the pin and nothing else - no `test.patch`, no `solution.patch`, no `handoff.md` - and told to
implement the task. Use different model tiers where the session has them: a weaker solver writes
the shortcut a strong one would not, and the shortcut that passes is the hole. Each writes
`fp/solvers/<name>.patch` (`git diff --binary <pin>`, production files only);
`replay-local "$PIN" fp/solvers` runs the suite on them. On a problem that already has batches,
`replay "$ID" "$PIN" --all` brings the platform's own runs in and they count toward the three.

**Mutants.** `mutscan` changes the reference one step at a time - a hunk left out, a comparison, a
boolean, a constant, a dropped call - and runs the suite. A survivor is an implementation that
differs from the reference and passes. For each: a sentence reaches the difference → a row in an
existing test, re-scan, the mutant dies; no sentence reaches it → the behaviour leaves the
reference, or the row reads `WATCH` / `UNFAIR` with the measurement (an equivalent mutant: the two
outputs diffed over the input range, zero lines differ). A mutant that does not build is
`nobuild`, never a kill: a build error is not an assertion, and the bug it stood for is untested
until a compiling hand mutant of it (`mutadd <name> <patch>`, kept across scans) is scanned. The scan
runs the mutants on a worker pool (`--jobs N`; half the cores, at most six) inside a time budget
measured off the control run (four times the reference's time plus 30 s, at least 90 s;
`OLYMPUS_MUTSCAN_TIMEOUT` overrides): a mutant that hangs - a loop bound flipped, a `break` gone - is
`killed(timeout)`, a kill by the clock the platform's own limit would also deal, and its `by` says so.
A mutant whose inputs did not change (its bytes, `test.patch`, the pin, the mode) is read from
`fp/mutants/cache.tsv` instead of run, so the re-scan `mutadd` asks for runs the one new mutant
(`--fresh` runs everything again; timeouts are never cached). Read
the `by` column of every kill, not only the test's name: a kill by a `TypeError` in a helper or by
a test about another sentence is a kill for the wrong reason, and that shape is a hole the next
solver's design slips through.

**Wrong designs, whole, and the correct second design.** Mutants are shaped like the reference;
solvers use other designs. Three to six complete wrong implementations, each on a design a solver
could pick (one dedupe key across two id spaces, select without a lock then delete by id, the raw
thrown value recorded, the batch read after user code ran), go in `fp/wrong/` and must be red for
the right reason - the `why:` line names the bug. One *correct* implementation on another design
than the reference goes in `fp/alt/` and must be green: a test it fails pins the reference's
design, not the promise - relax the test (ledger closure `relax:<test>`) or state the rule
(`sentence:<sid>`; the patch then moves to `fp/wrong/`). Both gates require the green alt and
`fp/repeat.tsv` on the bytes they judge.

**Triage.** `ledger-sync` writes what the platform has said into the ledger as `TRIAGE`. A
`TRIAGE` row is measured, never argued: build the wrong implementation it names **as a patch**,
`fp/wrong/<name>.patch`, and run the suite on it (`replay-local "$PIN" fp/wrong`); `<name>` goes in
the row's run column, which is how the gate finds the proof.
Killed → `CLOSED`, `test:<the test that kills it>`. Survives and a sentence stands behind it →
`OPEN`, then closed like any other. Survives and nothing stands behind it → `UNFAIR` with the
command and its output.

### The shadow panel — the FP check, run here first, on every live pass

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names the platform's FP check (the shadow panel is the wrong-pass half of the local review before Trial QA; `failmap` is the unfair-fail half), that section and the script's own output win; the rest of this section stands.

The platform's panel is not a lottery to be entered and read. Its judges read the description cold,
read the passing patch, write probes and run them on candidate, reference and pin; 63 % of the
passing runs judged on accepted problems had a reproduced probe the candidate fails and the
reference passes, so **whether a divergence exists is almost never the question - whether a
sentence or the pin stands behind it is**. Everything the panel can do with a passing patch can be
done here before it is asked to. The post-batch Auto Review reads the same patches (a suite that
read Tests 3 before a batch came back 1 with nothing in it changed), so one panel serves both.

The earlier form of this step - walk the description clause by clause on each agent tree and look
for four shapes - is what the record calls a differential that "ran and read clean": it found real
holes and it missed the one the judges upheld on the same patch for at least eighteen holes,
because its probes were the author's own and sat where the author's tests already sat
("a generator written by the author of the tests reaches the same places the tests do"). Two
changes fix that: the judges are cold, and "clean" is a statement per axis.

**When.** After every batch and every re-eval that leaves at least one live solve (`PASS_LEGITIMATE`, or `PASS_UNVERIFIED` on a re-eval copy) -
batches fired by the user or the portal included - **on every strong pass as it lands (the cohort's
Orion / Vega passes; a Nova pass is `2emh`, not a panel subject) and finished, its adjudication included,
before Trial QA is fired (`fp-run`)**. Also on any pass a run the user fired produced, whatever its codename: the
criteria and the panel read it. A patch on hand that the local replay predicts will pass after a tests-only push is
a subject at once, before that push ("Finish the shadow panel" in point 6, gVisor #5270).

**1. Replay.**

```bash
scripts/olympus.sh replay "$ID" "$PINNED_COMMIT"                       # live passes -> fp/patches/, current suite on each
scripts/olympus.sh replay "$ID" "$PINNED_COMMIT" --probes fp/probes.patch --base   # + every test ever cut, every reserve
#                                                                        test, every probe an earlier panel wrote
scripts/olympus.sh omitscan "$PINNED_COMMIT"                           # a file the reference changes that no test reaches
```

`fp/probes.patch` is kept from the first cut onward: **every test removed from `test.patch` for any
reason goes into it, never into the bin**. A live pass that fails a cut test whose sentence still
stands in `Description.md` is an OPEN row (at least four upheld holes across three problems; a
difficulty cut that deleted an earlier FP-repair test was re-flagged on the re-eval). The replay's control - the
reference, same suite, same probes - must read green or nothing it prints is a result.

**2. Three judges per passing patch, and their probes are tests.** Briefs in
[references/fp-panel.md](references/fp-panel.md). Each judge is a separate cold pass - a subagent
where the session has them. Each writes its probes the way the platform's judges do (their records
carry `ARTIFACT_PROBE_TESTS_PATCH_WRITTEN`): **a patch on top of `test.patch` that adds cases to
what `test.sh new` selects**, and a `probes.tsv` beside it.

| Judge | Reads | Writes probes from | Where |
| --- | --- | --- | --- |
| **A, the prose** | `Description.md` only; never `test.patch`, never `handoff.md` | every sentence and every clause of a two-clause sentence, crossed with each applicable axis of the twelve | `fp/panel/common/` - written once, run on every candidate |
| **C, the pin** | the pin and the reference tree | the full upstream suites of every package the reference touches, upstream test data restored from the pin; every legacy input in the pin's tests, examples and docs, through the changed entry points; a golden corpus generated from the reference where the repository has real-world inputs | `fp/panel/common/` |
| **B, the candidate** | the run's patch beside `solution.patch` | every decision point where they differ: a constant (queue, grid, epsilon, retry cap), an identity key, a generated name, a matched literal where the reference reads structure, a branch or code path one has and the other lacks, an edit to a pre-existing test or expectation file - each probe sized from the candidate's own value | `fp/panel/<patch sha16>/`, applied on top of common's |

```
probes.tsv:   probe<TAB>judge<TAB>sid<TAB>axis<TAB>note
  probe = the testcase name as the junit report prints it;  sid = the sentence id from `olympus.sh sentences` (`-` = none stated)
  a row whose probe is `-` says "this axis / this sentence has no probe", and its note is the reason
```

```bash
scripts/olympus.sh probe-run "$PINNED_COMMIT" fp/patches/<run>.patch [--image <img>]
#   runs test.patch + the probe patches on the pin, the reference and the candidate, and writes
#   fp/panel/<sha>/results.tsv (signed) and the row of fp/panel.tsv. It prints:
#     DIVERGES  <probe>  reference passes, candidate fails   -> a ledger row naming the probe
#     REF-FAIL  <probe>  the reference fails its own probe   -> a reference defect or an unfair probe: a ledger row
#     NOT RUN   <probe>  test.sh new did not select it       -> not a probe; fix the patch
```

Reading a patch and recording it clean is not a judge: five passing patches were read that way and
four were upheld as false positives. So nothing a judge concludes is evidence; what `probe-run`
printed is. `results.tsv` and `fp/panel.tsv` are never written by hand - the gate checks the
signature, the bytes they were run on, and the probe patches they were run with.

**3. Coverage, checked.** `fpgate` reads NO-GO unless, for each live pass: judges A, B and C each
executed at least one probe and twelve in all; each of the twelve axes has a probe or a reasoned
`-` row; each sentence of the current description has a row from judge A or C. Axes the record
shows missing from differentials that read clean: asymmetric arrival, identifier shape, whitespace
at one separator position, a read context, arity, control-flow placement, a cycle through a
defined intermediate, nesting depth, a configuration switch, explicit input outside the grammar,
construction cost, sub-unit boundaries. **A second round is cheap and is the rule when the first
found nothing**: a fresh judge is given the first round's probe names, not its results, and writes
probes for the axes and sentences that have the fewest.

**4. The ledger.** Every divergence is a row in `fp/ledger.tsv` with its three outcomes and the
sentence quoted, or `silent`:

| Pin | Reference | Candidate | Behind it | Status |
| --- | --- | --- | --- | --- |
| any | passes | fails | an explicit, universal or preservation sentence, or a hint | **OPEN** |
| passes | passes | fails | nothing stated: an ordinary input valid at the pin | **OPEN** - a regression is upheld without a sentence |
| fails | fails | either | a sentence | a reference defect: fixed with its fixture in the same push |
| fails | passes | fails | nothing stated, the author's own design choice | **WATCH**: delete the behaviour from the reference ("a property the prose does not demand is deleted rather than stated"), or state and test it on the next version |
| any | passes | fails | nothing stated, contrived input or a private hook | **UNFAIR**, with the command and its output |

A probe that fails on the pin, the reference and the candidate alike, on code no patch touches and no sentence asks
about, is a pre-existing quirk. Ledger it `WATCH` with the real system's answer, and keep it out of the executed
panel, because `probe-run` wants every probe green on the reference. On gVisor #13688, `mq_open(O_CREAT 0666)` at
umask 077 gave 0100666 against Linux's 0600; Trial QA did not raise it ([case, lesson 8](references/approved-gvisor-13688.md#8-the-local-review-before-trial-qa)).

The same ledger takes every other known hole, from any source, the moment it is seen: a
`verifyFairness` `not_discriminating` suggestion on a stated behaviour, an Auto Review Tests
finding of any severity that names a wrong implementation the suite accepts, a `solutionQuality`
defect fixed in the reference, a surviving mutant, a judge's note. "Recorded, not a hole",
"accepted design freedom", "deferred to after the band is confirmed", "left alone: highly
pathological" and "declined as sampling" each preceded an upheld verdict on that item. An earlier
ruling does not close a row: it bound one probe, one symptom, one run.

**5. Closure**, in this order, for every OPEN row - the detail is under `FALSE_POSITIVE` above:
the test (folded into an existing test as a row where the oracle overlaps; proved red at the pin,
red on the diverging patch, green on the reference; `replay --all` for the predicted count) →
`newversion` → the re-review lane → the re-eval. Predicted zero: align, cut whole, or `2hld`.
A `CLOSED` row carries its proof in the closure column, and the gate checks it:

| Closure | The gate checks |
| --- | --- |
| `test:<name>` | the test is in `test.patch` by its whole name; the row's run (exact id: a platform run, `fp/solvers/`, `fp/flagged/`, `fp/wrong/`) is in a usable replay and that patch fails it on these bytes; for a `mut:<id>` row, the current scan shows that mutant killed by it |
| `cut:<sid>` | the id is one this description held, and the sentence is no longer in it |
| `narrow:<old sid>><new sid>` | the old id is one this description held and is gone; the new one is there |
| `align:<solution sha16>` | a `solution.patch` this workspace held, and the probes the row names no longer diverge |
| `dup:<row id>` | the row it points at exists, is not a `dup` itself, and proves itself |

Record `run -> divergence -> sentence -> closure` in `handoff.md`.

**6. The gate.** `scripts/olympus.sh fpgate "$ID"` runs `ledger-sync`, then reads everything the
pregate reads, on the live passes. One more thing: **a live pass that fails the local suite** means
the closure is on this disk and not on the platform - the check would judge the old bytes. Push,
re-eval, and the pass falls. Only on GO does `fp-run` fire, and it runs the gate itself.

A clean panel is not a promise. The platform's judges have found holes three executed judges
missed, and they will again; what the panel removes is the three quarters of the record that was
known, skipped or one axis away. When a FALSE_POSITIVE lands after a GO, the first line of the
repair entry in `handoff.md` names the axis the panel did not cover, and the axis joins the brief.

**What the panel upheld and overruled on four approvals (2026-10-12/13).** It judges against the prompt, not the
reference's grammar: full-grammar demands were overruled twice (tags `OVERFLAGGED`, `SOLO_FP_REJECTED`,
`UNDERSPECIFIED_EDGE`); dynamic error semantics a sentence states were upheld (`CONFIRMED_FP`). Silent size caps were
the dominant Vega failure and FP class (16 of 19 patches capped; 4 of 5 capped passes flagged once a judge probed just
above the constant): for an unbounded-search task "no limit" belongs in the text and magnitude tests in the suite at
authoring time, sized from the judge's largest probe plus one step and timed on the reference and on stored Orion
patches first (the reference took 26 s against a 180 s per-test timeout). Residue the shadow panel lacked: a
long-witness probe (a 125k-code-unit witness crashed `String.fromCharCode(...codes)` at about 123k arguments) and
variadic calls over unbounded arrays - both on judge B's list whenever outputs scale with the input. Infra runs do
not count; single-run replacement batches bring the pool to 8/8. Once a single survivor is chosen, align every
untested, prompt-silent reference edge to it: one reference rejected RFC 9557 tag values its survivor accepted, and
that one divergence drew a solutionQuality medium and the final FP dissent.

### Too easy — `2emh`: a Nova pass, or a strong pool over 25 % with none in band - make it deeper without making it bigger

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names two solvers, a strong pool or the old rows (`2emh` now: Orion over 25 % only; since 21 Nov 2026 Vega has no cap and Nova is not judged), that section and the script's own output win; the rest of this section stands.

The trigger is the STATE, not a feeling: **`TOO_EASY_NOVA`** (any unhinted Nova pass; the bar needs
Nova at 0 % and nothing dilutes it), **NEAR MISS** (a Nova run that missed a pass by `OLYMPUS_NEAR_MISS`
hidden tests or fewer, default 1 - `olympus.sh nearmiss`; the user's rule, 2026-10-11: treated as the
pass it nearly was, and the trajectory to read is that run's, the test to study the one it failed) or **`TOO_EASY_STRONG`** (Orion or Vega at 4+ working with more
than 25 % passing and no pool in band). Read the **passing** runs, not the failing ones: `olympus runs artifact "$ID" <run> --key
solutionPatch` and `--key trajectory` for each. Ask of each: what did the description hand them
that a real engineering ticket would not, which tested behaviors did the solver get right
without visible effort, and - the v2 question - **where did it stop exploring** (a Nova pass with a
short trajectory found a shortcut the task should not allow)? Then harden along the fair amplifiers — never by hiding information:

- **Deepen the core's rules, in place**: a second rule that *interacts* with the first
  (precedence, a cap with exemptions, a global constraint a greedy/proportional engine violates),
  a tighter invariant scope, an incremental/streaming obligation on the same behavior.
- **Feed adversarial inputs** that break the shortcut every passing run took: values embedding
  the delimiters a string-parse relies on, off-center fixtures, inputs where the naive complexity
  class visibly fails — each stated in the description and asserted by a new test.
- **Remove scaffolding the description leaked**: prescribed strategy, named internals, a
  step list. State the contract, not the mechanism.
- **Forbidden**: a second backend/dialect, a new entry point, CLI/config propagation, a new
  subsystem, more files — those widen. Widening is the large-challenge lever; it is banned here.

Hard limits: tests still assert only **behavior through public API and observable output**; every
new assertion passes the fairness question ("could two faithful implementations disagree?");
`solution.patch` stays within the size guardrail and the description stays **at most 400 words** (385 by local `wc -w`);
nothing moves into `test.patch` that the solver must edit. Hardening changes tests and solution — and the description, since the interacting rule is stated — so
what the push staled re-runs (`next`), then Phase 4, the Phase 0 recapture and Auto Review to a fresh `approved`, then `gate`, then the
probe and cohort again (`gate` reads `not offered` once the description moved; a hardening that tightened only tests and reference keeps the offer, and the re-graded runs are the fresh pools); Auto Review is re-fired once more when every row passes, before the FP check and submit. Budget: one
hardening round per pool, not several — and if the pools after hardening read TOO_HARD (the strong pool 0/4), **revert to
the last version that had a strong pass** (byte-exact: staleness is content-keyed, so only identical bytes bring that version's batches, checks and FP verdict back live - and every fix bundled since is dropped with them; `olympus.sh liveset` shows what is live; and if only the tests moved since, `reeval` offers that version's batch re-graded against them - read `gate` before firing anything): test growth past the stop rule has killed solvability more
than once, and a 0/4 pool says nothing about the code paths the runs never reached.

**What hardening costs on the record (2026-11-01; the team's twenty v3-era problems, `wwww/notes/accepted-profile-team-2026-11-01.md`).**
Five of the ten accepted v3 problems were v1 problems, closed at 18-73 runs in 2.5-9 days; the multi-version ones
(v15 and v18) took 129-236 runs, 58-78 re-evals and 26-27 days, and every reviewer on the record accepted an
N-1-of-N convergence as benign difficulty, ten runs at 25 of 26 included. Once `passStructure` and
`novaSequenceLength` passed, no later version in that sample moved the payout: its variance is the requirement
term alone (combined = 0.5 x requirementScore + 0.5 x sequenceScore on every v2/v3 board; the reviewer bands
weigh nothing). The near-miss rule and `2emh` stand as the user's rules; `report`'s COST line (versions, runs,
re-evals, days against the v1 band of 18-73 runs) is there so the next version is a priced decision, the
user's, taken with the numbers in view.

**Over the band with the description right - the trim recipe (Orion 3/4 -> 1/4 on another account, 2026-10-12).**
Diff the passing patches against each other, not only against the reference (553 probe rows over the input classes
there); exactly one input class split two of the three. Two test rows plus a reference spelling check, Description
and Dockerfile byte-identical, `replay`, push tests and solution only, re-eval (7 tokens for 4 runs): the result
matched the replay row for row. Keep the survivor with the unanimous true-positive record. Two more runs on the same
bytes moved another pool 2/6 -> 2/8 without a push: optional stopping, recorded as such in `handoff.md`, taken only
when a text change would cost a review cycle at similar odds. Fire the strong pool before Nova while the text may
still change (it saved 8 Nova runs once); a fresh batch dismisses the preserved runs as re-eval sources; a
byte-identical new version keeps the batches LIVE; re-graded runs get new ids, mapped by hashing each solutionPatch
with its index lines stripped.

**Over the cap with no fair test left - the one-clause route (gVisor #13688, accepted 8 Dec 2026 at Orion 0/4, Vega 4/4).**
Before advising the user to abandon a draft with Orion over 25 %, work these steps in order. Each is free until the push.
1. **Tests-only hunt.** Read each Orion pass strictly against the real system (an oracle on the real kernel or
   service, a fuzzer, the shadow panel), not only against the reference. A fair test that fails Orion passes and
   keeps every correct Vega pass green is the re-eval route. On gVisor #13688 the hunt found one; it failed 2 of 4.
2. **When the hunt is dry, or its fair tests still leave Orion over the cap, look for one clause.** The separator
   left over is often one a check blocked as not asked for (Test Quality: "a case the request leaves as it was").
   Find one natural clause, in a sentence the prompt already has, that asks for what the real system already does
   there (the kernel, service, spec or upstream implementation the repository follows), inside the issue's subject,
   so the blocked test becomes a fair test of asked-for behaviour. When nothing outside the repository defines that
   behaviour, the clause would ask for new behaviour: that is expansion, not this route. Grade it on the archived patches (`olympus.sh replay <ID> <PIN> --all --probes <clause-test.patch> --image <img>`,
   any reference change staged unpushed in `deliverables/`; it writes `fp/patches/<run>.patch`, the files
   `lever-research.js` takes as `runs[].patch`), and drop it if a correct Vega pass fails; it never aims at Vega's
   count. [`lever-research.js`](references/workflows/lever-research.js) hunts the route families (tests-only, prompt
   subtraction, one clause, and expansion: adjacent rules deepened in place) and costs them. Widening stays banned (the guardrail and
   the Forbidden bullet above); the template costs it only with `widening: true`, set when the user's own ask names
   expanding the problem (gVisor #13688: "change the task prompt or expand the problem"), and the user picks it by name.
3. **Calibrate it free** with [`clause-calibration.js`](references/workflows/clause-calibration.js). GO needs the
   candidate FAIR from at least 5 of 6 blind judges at mean P(unfair) at most 0.35, a known-unfair control UNFAIR
   from every judge, and Task Prompt Quality lenses at least 2 of 3.
4. **Give the user a costed plan, abandoning included.** On gVisor #13688 it read P(accepted) about 0.33 for about
   200 tokens (worst about 290), against 0 for abandoning. A Description edit ends the re-eval offer, so the plan
   carries fresh rollouts (4 Orion, 64, + 20 a Vega run only if Orion does not solve) and every check the push stales. The user decides.
5. **On the user's word, push once, then run the stale checks in order.** One upload: the Description, plus the
   clause's test, any fair test from step 1 not yet pushed, and the reference change if they need it (never push step
   1's tests alone first when this route is chosen); verify the round trip. If test.patch changed, check
   first that the pin fails every new-mode row. When a check is still the active failing target (step 2's
   usual case: Test Quality failed on the blocked test, as on gVisor #13688 after v16), rerun it first, refreshing
   only the stale prerequisite Shipd requires (Solution Quality there); after its PASS, run each remaining stale check
   once in order. From an all-green board this is a new revision: run each stale check once in the 24 Nov 2026 order
   (Task Prompt Quality, Verify Solution, Solution Quality, Test Quality, then the rest) and stop on a fail. Recapture prechecks and the Scope Gate once if `gate` asks (about 4.5). The user fires
   the probe, then Orion to 4: at 2 of 4 offer one dilution round of 4 Orion (it needs 0 of 4); at 3 or more, stop
   before paying for Vega. Then, only with no Orion solve, one Vega at a time to its first solve; the local review and pregate. The user fires Trial QA and submits.

A calibration NO-GO, or no clause that keeps the correct Vega passes green, leaves abandoning as the advice. See the
[case, lesson 1](references/approved-gvisor-13688.md#1-orion-over-the-cap-with-no-fair-test-left-one-asked-for-clause)
and the [workflows README](references/workflows/README.md).

### Context short — `2ctx`: an Orion run below 256K

> **Current v4:** every Orion solve must be at least 256K; when Orion has no solve, every Orion run
> must be at least 256K. The shortest applicable run decides. Run local `orionprobe` directly against
> 256K before paid rollouts; it is an estimate only. The Nova/400K discussion below is historical,
> while its engineering levers still apply.

The precheck's sequence-length prediction is an estimate as well, and it can be far off. On gVisor #13688 it read
about 193K on the issue-only text and about 191K on the first cohort's bytes (no reading on the final bytes); Orion measured 1.45M-1.81M in the first cohort
and at least 1.72M in the last ([case, section 9](references/approved-gvisor-13688.md#9-platform-and-harness-notes)).

**Historical v3 record.** `novaSequenceLength` measured how much context Nova
had to work through — its largest request (the whole prompt plus the model's output) plus everything
its harness compacted or trimmed along the way, averaged over the 4 Nova runs (v3: more than 400K; v2 asked 256K over 8). The platform's own
words: *"A task that forces real exploration of a large codebase, long test cycles and many iterations
pushes it up; a task an agent can finish after reading two files does not."* and *"A short sequence
means the agent found a shortcut, or the task only ever touches a couple of files."* The four say it
(`criteria.mjs` holds on an average at or under 400K once they are measured; the accepted problems on record average
491K-958K, the four that would fail today 274K-330K - the margin on a small problem is thin). Read the Nova trajectories before changing
anything: how many files were read, how many test cycles ran, where the run stopped exploring;
`output.trajectoryLength` in `runs view --json` is the only local proxy and the server's
`avgSequenceLength` (`olympus.sh criteria`) the number.

The levers, in the order they cost: **force the exploration the contract already needs** — the
behaviour must be discovered through the repo's conventions (a registry, a dispatch table, a
config layer the feature must be threaded through), not inferable from one file; **a long test
cycle** — the hidden suite and the touched package's upstream tests both run in `test.sh`, so a run
that iterates reads long output each time; **a cross-cutting change** — the solution touches two
subsystems that must agree (the guide's own lever), which is also the strongest difficulty amplifier;
**remove the map** — a description that names where the code goes shortens the walk. What stays
banned: padding (files touched for nothing, prose that sends the solver on errands), a second
backend, a new subsystem for its own sake — the small-problem guardrail holds, and a task whose
honest exploration cannot reach 400K on Nova is reported, not inflated (back to issue-finder for a denser
landing zone in a larger repo). Each change is a description + reference change: push, the
re-review lane to a fresh HUMAN REVIEW, the probe again; the previous runs drop out (content-keyed).
Record the before/after averages in `handoff.md` as context facts, never as the payout.

**Historical calibration only (2026-10-17 to 2026-10-22).** Under v2 the strong pass had its own
256K row (`strongSequenceLength`, retired by v3 on 2026-10-21); what was learned there still decides the Nova row. For Orion and
Vega the platform's sequence length is the transcript itself, for Nova it is about 3.3x the transcript, and on every accepted problem
with both measured the Nova average ran 1.5-2.1x the strong pass's length (bluesky 262K -> 507K, lit ~330K -> 511K, osxphotos
~394K -> 704K, tianshou 464K -> 958K; a 100K strong pass -> Nova 274K, a fail today). Length is turns: the context grows a near-constant
2.8-5.0K a turn, so turns come from the files the solver must read, the end-to-end verification runs the behaviour forces and the
reasoning an invariant costs; description words, tests, reference lines and the lines the solver writes do not move it. Levers, in
order of evidence: more sites the solver must read and verify per pass (the mechanism carried through several consumers in the
repository, not the text); forced iteration (a base suite the natural fix breaks, a second subsystem found only by running it). Not
levers: verbose test output or padding. Those measurements explain the work levers but do not set
today's gate. Use `scripts/olympus.sh orionprobe <PIN>` for the current local preflight; it runs the
Orion-matched Astra 6.2/high configuration and estimates directly against 256K. Optional Opus 5.5
`xhigh` rows stay in `fp/vegaprobe.tsv`. `wwww/notes/strong-sequence-256k-2026-10-17.md` and
`notes/vega-length-read-load-2026-10-19.md` retain the historical data.

### Too hard — `2hld`: Orion 0/4 and Vega 0/4 - fair or not?

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names every pool at 0 or the closest run of any codename (`2hld` now: Orion and Vega both at 4 or more runs with no solve, and the closest run is the closest run of Orion or Vega - point 5 above), or sizes a hint to a 25 % band (since 21 Nov 2026 only Orion is capped; Vega has no cap), that section and the script's own output win; the rest of this section stands.

**The strong pools are the subject.** Under v1 Nova was the only solver and the Orion / Vega near-miss probe was retired;
under v2 and v3 the bar itself demands a strong pass, so `rollouts-run` fires 2 Vega + 2 Orion, then the stronger to 4, then the
other to 4 (the user's order, 2026-10-22; "one strong pool only" was retired with v3), and `2hld` is the state **after both** read 0 of 4. Nova's failures are read for fairness too (a Nova run
blaming the task is `fair` evidence like any other), never for hints: a hint sized to let Nova pass
fails the Nova row. When the strong runs failed by one or two tests, that is the closest-run hint
case below, read from the Orion / Vega patches.

Read the **failing** runs' `evalResult` and `trajectory` for the best three (highest
`newTestsPassed`/`filesModified`/`solutionLOC`, verdict `FAIL_MISSED_REQUIREMENT` rather than
`FAIL_TEST_MISMATCH`). **Cluster by failing-test name**, then by assertion when the names are too coarse to act on, taken from each run's `testLog`
(`FAILED` lines) — not from the evaluator's prose, which names the intent it inferred, not the
test that failed. The cheapest ground truth is local: apply each run's `solutionPatch` in a fresh
worktree and run the hidden suite; per-test results across ten patches predict the next batch's
pass rate before you spend it. Classify each failing test across runs:

| Signal | Verdict | Repair |
| --- | --- | --- |
| every failing solver implemented the same *different* reading of a sentence | **unfair: ambiguous** | rewrite that sentence to the one reading; no new requirement |
| a test asserts something no sentence states and the repo does not establish | **unfair: unstated** | state the policy or weaken the assertion (Step 4) |
| `FAIL_TEST_MISMATCH`, `environmentBlocker.agentBlameUnfair: true`, harness-convention failures | **unfair: harness** | fix `test.sh` / the test harness; Dockerfile only with approval |
| solvers got close on different tests, each missing a stated requirement | **fair: hard** | hint every common cluster (below) |
| every run, Orion and Vega, fails the same tests | **a fixture or harness fault until shown otherwise** | look for a fixture placement, a build-file guard or a stale assertion the prose never mentions, and repair with tests only (Apicurio #7668: 25 tests on all 8 runs; the re-eval landed as replayed) |

Unfair → fix, prove (Step 5, both directions), push, re-run what the push staled (`next`), `gate`.
A tests-only fix can preserve re-evaluation. Check the matching solver inputs and reconcile the
CLI and signed-in Rollouts offer as in point 4, then use the authorized launch path. A
rewritten sentence (ambiguous / unstated) moves the description: no offer, one new batch.

Fair → **hint by weaving sentences into the description**, one per common failure cluster, sized so
**one** of the two closest strong runs passes the next pool (1/4 = 25 % is in band; 2/4 = 50 % is over
the cap - size for the closest run, check that the second-closest still fails, or plan the strong pool
at 8 where 2/8 is in band; and check the closest **Nova** run still fails: a hint that lifts Nova fails
the Nova row). Each sentence names the branch the closest run's code lacks, read from its patch at the failing assertion: a concrete number (a 22-byte breakdown ended a three-batch cluster), a worked example beside its same-length wrong answer, or the rule placed where the implementer writes that code; four abstract restatements of one rule moved nothing, and a hint describing the axis at the end of a chain when the defect was the walk stopping early survived four batches. Hints are replacements, not appends: a hint that moved no run is rolled back before the next is written, and every hint gets a probe row (`input -> reference output`) and its test in the same push. Cluster from the `testLog` `FAILED` lines as above; a
cluster is *common* when two or more live failing strong runs share it, and every common cluster gets one
sentence. Then rank the failing strong runs by fewest failing tests, then highest `newTestsPassed`
(`FAIL_MISSED_REQUIREMENT` only; a run that timed out before implementing anything is not
evidence), take the top two, and make sure every test the closest one failed sits in a hinted
cluster. Prove it before pushing: apply each of the two `solutionPatch`es and the closest Nova patch in a fresh worktree at the pin, run the hidden suite, and confirm
each failing test asserts exactly the outcome its new sentence states. One strong run over the line is
1/4, in band; a second needs the pool at 8; a Nova run over the line is a failed row. Stop there. Each sentence states the *outcome the best runs missed*,
never *what to type* and never a location, and reads as a requirement clause in the paragraph where
that requirement already lives, in the same maintainer voice as its neighbours ("Renamed sources are
looked up by their logical name, not the collected file name" - not "see the collection resolver").
**Never a `Hints`/`Notes`/`Tips` heading, section, trailing list or closing paragraph, never
"hint:"/"tip:" phrasing, never an aside** - the Auto Review density panel and the hint-removal
sweep both read those as defects. Every sentence is verified against the reference and the hidden
suite before it is pushed (a hint that contradicts a test comes back as a `problem_and_test_quality`
spec/test conflict; a hint is a spec edit and goes through the traceability matrix like any clause),
scoped to the case it governs with its counter-case named, and saved beside the pre-hint wording so
any one can be rolled back alone. Hints that named the *failure mode* ("the epoch component
participates in the comparison") moved runs; hints that named the *intent* moved none. When the solve must come from Vega, with Orion at 0/4 and staying within its cap, tabulate the near-miss runs' failures by model and hint what the Vegas missed. A hint may cover a miss Orions share only when every Orion that has it also fails something unhinted. In that case this replaces the common-cluster and closest-run rules above for clusters only Orions share: leave those unhinted. #13450 left `size=0` statfs unhinted (3 of 4 Orions), and Orion #1's devpts base break too. Nushell #17282 confirmed the method: one sentence for the only rule that stopped Vega alone, two rules left alone, and Orion stayed at zero over five more runs ([table](references/approved-nushell-17282.md#the-hint)). On Nushell #13632 a rewording for the Vegas also freed Orion from a trap that no sentence had named, so check the saved Orion patches and expect a new rate ([table](references/approved-nushell-13632.md#what-held-orion-and-what-stopped-holding)). On gVisor #13450, two folded clauses took Vega from 0/2 to three graded passes, one verified after a tests-only repair, while counted Orion stayed 0/4 ([case](references/approved-gvisor-13450.md#3-selective-hints-lifted-vega-and-left-orion-at-04)). On gVisor #1967, a Vega's final message said "if your application is PID 1", so the prompt now says that it is. Every Orion already handled it, and the next Vega passed. When Orion shares the miss and has nothing else unhinted, look for wording that settles the question only for a solver who asks it ([Apicurio #4111](references/approved-apicurio-4111.md#a-hint-can-answer-a-question-without-raising-it)). When nobody asks the question, give the plain facts that lead to it. On gVisor #13176 a sentence that described the case moved none of four Vegas, and three facts about who runs as whom and who made the namespace brought all three of the next to the question, one of them to the solve ([table](references/approved-gvisor-13176.md#the-prompt-facts-worked-descriptions-did-not)).

**A hint is a promise, and the FP judges read it as one.** One hint sentence went out in a
description-only push, and one batch later the adjudicator quoted it as the requirement the passing
run broke: the suite had no test for it. A hint "object" was read as a type constraint and became
the hole; hint sentences on two other problems "created a new thing to cover" with nothing covering
it. So before the push, each hint sentence is walked like any other sentence of the contract: over
the twelve axes of `references/fp-panel.md`, against the reference (a probe row per line kind it
governs), and against the suite - **build the implementation that obeys every other sentence and
breaks this one; if the suite stays green, the test rides in the same push**. The push is
description-only when, and only when, that mutant already dies. Either way it stales the
description-side checks and the runs — and, because the description moved, it cancels any re-eval
offer: a hint is read by a fresh batch only. (Rolling a hint back byte-exact re-offers the pre-hint batch: the cheap way to re-read
it against tests that changed since.) The next batch is a normal one - never `--hinted`; the stop
rule ignores hinted batches. The
platform's native hint channel is dead for this submission type (`problems edit --hint-file` →
`Hints are not enabled for this submission type`); do not offer it.

**Budget: one pool per version, and every batch needs a reason** — a changed version, or an
untested hypothesis about the failures (the plan's deficits are the one repeat on unchanged bytes). Repeating a pool on an unchanged version is sampling. Two
correction pools that still read TOO_HARD or TOO_EASY mean the problem's difficulty is mis-sized, not
mis-worded. At TOO_HARD: count the distinct failing-test clusters across both pools (more than about five means too wide), compute `(1-p)**N` from the strong runs' per-test failure rate (11 % over 40 tests is 0.9 %), and make one **family cut** on a new version - sentence, tests and reference code together, worst failures-per-test first, sized so the closest strong patch replayed against the cut suite passes and the Nova patches still fail - then one probe and cohort; a cut that does not lift the replay is the hand-back point. **A cut is whole or it is a hole**: every cut test goes into `fp/probes.patch`; `grep` the description for every sentence that still promises the removed behaviour, general sentences included, and for every one that stays, show the test that kills its violating mutant; re-run `omitscan` on the removed code. Tests cut with their sentences kept were the upheld hole at least six times, and a cut that removed an earlier FP-repair test re-opened that verdict. Report the tallies and the arithmetic either way; the
record has a seven-batch, sixty-five-run, zero-pass engagement that should have stopped at three, and a 29-batch, 150-run one whose only passes came from cuts.
The one move that is off the table even then is inflating the problem: if it cannot be made hard
at this size, it goes back to issue-finder for a denser issue, it does not grow.

**Infra faults are the author's until proved otherwise.** `fault: infra` with `fatal: not a tree
object` is a Dockerfile that re-inits the repo (the pinned commit no longer resolves); a root-owned
`/app` or `/root` cache fails every solver's build as uid 4242; a `harness_failure` on every run is
`test.sh` assuming an environment variable the image does not set. Three infra faults in a batch
is a Dockerfile round (with evidence), not a re-run. `Failed to inspect base tree for test-patch
file '...': fatal: not a tree object. Test environment is corrupt` on every run is the pin gate:
fix the image so its real `.git` resolves the pin, prove it with `scripts/olympus.sh pinprobe
"$PINNED_COMMIT" <image>` as both uids, rebuild (`build-run`, ask first), and only then batch again.

**Cheating (`fault: cheat`, `PASS_CHEATED`)** is a run that edited the tests or the harness. It
counts as no pass; it is also a hint that the harness is editable from the solver's tree — check
`test.sh` and the test paths are outside what the description invites the solver to touch.

**Hints, measured on four approvals (2026-10-12/13).** One description sentence moves the strong pool from 0 % to
75-100 % (two stated ISO rules took Orion 0/4 -> 3/4; one participation sentence took Vega 0/8 -> 4/4); a test row
moves it one patch at a time: the sentence is the coarse control, the row the fine one, and replay of the preserved
patches predicted every re-eval exactly while fresh batches were only predictable in aggregate. Wording: the universal
quantifier works - "however many steps proving it takes" gave 2 passes in 8 working runs with the solvers' caps
dropped, "even when proving it takes many steps" gave 0/3 with every cap raised about five times; scope the hint to
the proof, not to the input size. A hint that names one operator class settles its neighbours: "null is only equal to
null" was read by 3 of 4 runs as "null is unordered" while the reference ordered null as 0 and a test pinned that
(0/4) - list ordering and arithmetic beside equality, and either state them or leave them unpinned; with patches on
file, align the reference to the closest runs' reading before any sentence change, which keeps the re-eval offer.
**The relaxation guard.** To raise the strong pool never free a candidate by deleting or relaxing a row a judge can
still derive from the prose: both FALSE_POSITIVE verdicts on those four problems were exactly that (a "waiting" row
deleted because its sentence had been cut; call and property rows rewritten error-first so that parse-time rejection
passed too), and each cost a new version, a fresh batch and two approval cycles. Add a hint sentence that names the
missed behaviour instead; to lower Orion's pool add a fair row (Vega has no cap). A WATCH logged on the pass-enabling row is a stop, not a
note.

## Phase 6 — submit, then human review

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names human review, a review to wait for or a revision round (none exists since 17 Nov 2026: point 8 above), or the old agent rows (point 4 above: only Orion is capped, Vega has no cap), that section and the script's own output win; the rest of this section stands.

After every agent row passes (4 Nova at 0 with the average above 400K, one of Orion / Vega at 1 of 4 and the other at 0 of 4; 12 working runs) Auto Review is re-fired **once** (the runs staled it - it is
run-bound; this is the only re-review after the probe, never between the probe and the cohort), the FP check
is fired on the pool together and `fpverdict` reads CLEAN or CAVEAT (APPROVED), the challenge is submitted, and a reviewer (human, or the
platform's "Shipd Bot" reviewer acting for one) posts a review. Three facts shape this phase:

- **`problems submit` is terminal and the user's call.** Ask, quoting `readiness` — every row
  from `prechecks` through `harborSafe` must read `pass` or `warn`, and `canSubmit` must be true —
  and the Auto Review verdict; run it only on an explicit yes in this session. The refusal is
  literal about what is missing: `Cannot submit as olympus. Pending: No false positives, Auto
  Review.` Re-submission after a revision is the same question again.
- **Any push after submit resets the agent criteria to `pending`** and the platform has launched
  its own five-run batch ~27 minutes later (a `reeval-*` re-grade when only tests/solution moved —
  the same re-eval, fired by the platform). A revision round therefore ends with the same Phase 5
  → FP → Auto Review → submit sequence, not with a push.
- **Review latency is hours to days.** Do not poll. Read once, hand back, and resume when the user
  says a review landed.

```bash
scripts/olympus.sh review "$ID"     # one read: outcome, bands (description/tests/solution 0–3),
#                                     feedback, per-band reasoning, other notes, inline comments
```

Outcomes:

| `outcome` | Do |
| --- | --- |
| `approved` / status `accepted` | Done. Record bands + any "kept" Medium issues in `handoff.md`. Commit the workspace record (GitHub, below). |
| `revision_requested` (or any non-approved) | **It is a check round.** Every inline comment and every band-reasoning sentence that names a defect is a finding: fix in dependency order (Step 4), prove locally (Step 5), push (Step 6), then ask the user to re-submit. Declines go in the pinned declined table with the reviewer's wording quoted. |
| `rejected` | Terminal (duplicate / existing PR / out of scope). Report verbatim; do not iterate. |

Read the review like a panel, not like a verdict: it has no memory of your declined table, so a
finding you already declined with reason is answered by quoting the reason back to the user, not by
implementing it. A band of 2 with a *kept Medium* issue that you can fix cheaply is worth fixing
before re-submitting — reviewers re-read the same issue.

After `submit`, expect: the Shipd Bot review within 30 minutes (33 of 33 accepted; it is the last Auto Review copied verbatim, outcome `approved` whatever the draw said), a locked snapshot version (`reviewState: accepted_as_final`), and the manager verdict in hours (median 1.0 h, p75 2.4 h; a resubmission after a revert went through `finalizing_review` to a second manager in 58 h). Poll nothing. `olympus.sh review` prints the platform's recorded score terms, `qualityScore` and the manager fields once `status` reads `accepted`.

## GitHub — the engagement's notebook, committed every session

The platform draft is the deliverable of record; the engagement's `problem/<slug>` branch on the
user's work repo (created by `/author` at authoring time; create it if absent) is its notebook.
Because cloud containers are ephemeral, **commit `deliverables/`, `handoff.md`, the `fp/` directory
and the run summary to that branch at the end of every session and after every push to the
platform** (`fp/` is the gates' evidence: without it the next session's `pregate` reads NO-GO and
every probe is written again; `fp/mutants/` and `fp/panel/*/xml/` are regenerated and may be left out) — a `handoff.md`
that existed only in the container has been lost, and with it the declined table that stops round
eight from undoing round three. Pushing that branch is standing-authorised; report the commit hash.
What stays forbidden: opening a PR, pushing to any other branch or remote, committing `repo/`
(a nested clone), and touching the challenge's upstream repository in any way. An engagement that
ends blocked, mis-sized or handed back still commits its record — the state is the finding.

## At the end of the engagement — write the run summary

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review, bands, the FP check or the review as rows of the summary, that section and the script's own output win; the rest of this section stands.

When the loop terminates for any reason — converged, handed back, or abandoned — copy
[summary-template.md](summary-template.md) to the workspace root as `summary.md` and fill it in. It
is a defect report against **this skill**, not a status report on the challenge; `handoff.md` already
holds the latter. Evidence or omit: every claim needs a command, a verbatim error, a `jq` path that
returned null, or a quoted line from the skill. Cost every defect in rounds or minutes. Report what
you did *instead* of following the skill when that worked — that is the strongest finding available.

Every correction in this file came from one of those reports.

---

## The judgment that matters most

> **Since 17 Nov 2026:** read "The flow since 17 Nov 2026 (criteria v4)" at the top of this file first. Where this section names Auto Review or APPROVED, that section and the script's own output win; the rest of this section stands.

The blocking checks are mechanical; you can grind them out. The one that needs real thought is
fairness, and it reduces to a single question you should ask of every assertion, whether you are
defending one the panel flagged or writing a new one a suggestion asked for:

> Could two competent engineers both implement this description faithfully and disagree about
> whether this assertion holds?

If yes, the assertion is unfair — weaken it to the consequence they would agree on, or state the
policy in the description if the coverage is worth the words. If no, it is fair, and you can defend
it against a conciseness suggestion that wants to delete its anchor.

Applying that question honestly in both directions — to the tests you wrote and to the tests you are
being asked to write — is what makes the loop converge instead of oscillate.

Three refinements that decide most real cases:

- **"Not in the description" is not the same as "unstated".** Behavior that already exists in the
  repository at the pinned commit is discoverable by any solver who reads the code, and the fairness
  panel says so explicitly ("grounded in repository conventions"). An env var that already feeds the
  config, an established helper's semantics, the existing test package's idioms — all fair game to
  assert without adding a word to the description. Reserve "unstated" for policies **you** chose.
- **The reverse also binds you: your test harness must follow the repo's conventions.** A stub that
  imposes a calling convention the codebase does not use makes the test unfair even when the behavior
  under test is prompt-stated. The observed case: a CLI `exitFunc` seam stands in for `os.Exit`, so
  repo code calls `fatal(err)` and *keeps going*; the repo's own tests stub it with a `panic` and
  recover. A stub that merely returns lets correct, convention-following code run past the exit and
  crash before the assertion. Before stubbing any repo-provided seam, find how the repo's existing
  tests stub it and copy that.
- **A suggestion phrased conditionally is declining itself.** "*If* X is intended to…", "…if those
  are meant to be rejected" — the panel is telling you it could not find the requirement either.
  Either state the policy deliberately or decline; do not guess.
- **Scoring, estimation and aggregation assertions deserve their own suspicion.** They read like
  direct restatements of the description and quietly add an aggregation strategy. "Held types differ
  → score differs" was ruled fair; "field count differs → score differs" was ruled unfair, because a
  max-over-fields strategy would disagree — and the second was flagged *again* two rounds later even
  after being weakened from `toBeGreaterThan` to `not.toBe`, since the direction was never the
  problem. Any assertion of the shape "the score changes when structural property X changes" is fair
  only when the description explicitly ties X to the estimate.

And one trap that costs a whole round: **implementing a suggestion verbatim when it asserts something
neither the spec nor your solution actually does.** A panel asked for a memory created only in the
parent after the fork point to be "counted `Unchanged`" — but the merge never visits it, so it is
counted at all. Implement the half that is true of the contract (it survives untouched, it is not
`Added`), and say why you dropped the rest.

## Bundled files

Current sequence preflight support is `scripts/orionprobe_summary.py` with its synthetic-rollout
tests in `scripts/tests/test_orionprobe_summary.py`; `scripts/olympus.sh orionprobe` is the entry point.

Shipped beside this file (the changelog, the FP wall `olympus.sh` calls, the shipd CLI adapter with its record and its tests, the website fallback with its map and tests, the platform references, and the planner state tests with their criteria-v4 boards, the mutant-booking, test-log-reader and repeat apply-note tests, and the seven workflow templates with their README); listed here so the claude.ai upload keeps them: [UPDATE.md](UPDATE.md) · [scripts/criteria.mjs](scripts/criteria.mjs) · [scripts/fpwall.py](scripts/fpwall.py) · [scripts/olympus.sh](scripts/olympus.sh) · [scripts/prechecks.mjs](scripts/prechecks.mjs) · [scripts/raised.py](scripts/raised.py) · [scripts/rust-tests-lint.py](scripts/rust-tests-lint.py) · [scripts/finish-checks.py](scripts/finish-checks.py) · [scripts/tests/test_finish_checks.py](scripts/tests/test_finish_checks.py) · [scripts/tests/test_twobytwo.py](scripts/tests/test_twobytwo.py) · [scripts/tests/test_raised.py](scripts/tests/test_raised.py) · [scripts/shipd-cli.mjs](scripts/shipd-cli.mjs) · [scripts/shipd-web.mjs](scripts/shipd-web.mjs) · [scripts/web-inpage.js](scripts/web-inpage.js) · [references/platform-v2.md](references/platform-v2.md) · [references/workflows/README.md](references/workflows/README.md) · [references/workflows/clause-calibration.js](references/workflows/clause-calibration.js) · [references/workflows/shadow-panel.js](references/workflows/shadow-panel.js) · [references/workflows/lever-research.js](references/workflows/lever-research.js) · [references/workflows/test-quality-premortem.js](references/workflows/test-quality-premortem.js) · [references/workflows/divergence-triage.js](references/workflows/divergence-triage.js) · [references/workflows/guard-review.js](references/workflows/guard-review.js) · [references/workflows/blocker-contests.js](references/workflows/blocker-contests.js) · [scripts/tests/cli.sh](scripts/tests/cli.sh) · [scripts/tests/dom.mjs](scripts/tests/dom.mjs) · [scripts/tests/domshim.mjs](scripts/tests/domshim.mjs) · [scripts/tests/fake-cli.mjs](scripts/tests/fake-cli.mjs) · [scripts/tests/fake-shipd.mjs](scripts/tests/fake-shipd.mjs) · [scripts/tests/states.sh](scripts/tests/states.sh) · [scripts/tests/mutone.sh](scripts/tests/mutone.sh) · [scripts/tests/nearone.sh](scripts/tests/nearone.sh) · [scripts/tests/repeatone.sh](scripts/tests/repeatone.sh) · [scripts/tests/web.sh](scripts/tests/web.sh) · [scripts/tests/boards/01-first-nothing.json](scripts/tests/boards/01-first-nothing.json) · [scripts/tests/boards/02-wait-probe-running.json](scripts/tests/boards/02-wait-probe-running.json) · [scripts/tests/boards/03-probe-unmeasured.json](scripts/tests/boards/03-probe-unmeasured.json) · [scripts/tests/boards/04-probe-fail-short-120k.json](scripts/tests/boards/04-probe-fail-short-120k.json) · [scripts/tests/boards/05-probe-fail-under-bar-240k.json](scripts/tests/boards/05-probe-fail-under-bar-240k.json) · [scripts/tests/boards/06-probe-fail-long-300k.json](scripts/tests/boards/06-probe-fail-long-300k.json) · [scripts/tests/boards/07-probe-solve-long-300k.json](scripts/tests/boards/07-probe-solve-long-300k.json) · [scripts/tests/boards/08-probe-solve-short-150k.json](scripts/tests/boards/08-probe-solve-short-150k.json) · [scripts/tests/boards/09-probe-solve-unmeasured.json](scripts/tests/boards/09-probe-solve-unmeasured.json) · [scripts/tests/boards/10-orion-2-of-2.json](scripts/tests/boards/10-orion-2-of-2.json) · [scripts/tests/boards/11-orion-0-of-4-long.json](scripts/tests/boards/11-orion-0-of-4-long.json) · [scripts/tests/boards/12-orion-0-of-4-one-short-130k.json](scripts/tests/boards/12-orion-0-of-4-one-short-130k.json) · [scripts/tests/boards/13-orion-1-of-4-long.json](scripts/tests/boards/13-orion-1-of-4-long.json) · [scripts/tests/boards/14-orion-1-of-4-short-solve-200k.json](scripts/tests/boards/14-orion-1-of-4-short-solve-200k.json) · [scripts/tests/boards/15-orion-2-of-4.json](scripts/tests/boards/15-orion-2-of-4.json) · [scripts/tests/boards/16-orion-2-of-8-long.json](scripts/tests/boards/16-orion-2-of-8-long.json) · [scripts/tests/boards/17-vega-4-of-4-orion-1-of-4.json](scripts/tests/boards/17-vega-4-of-4-orion-1-of-4.json) · [scripts/tests/boards/18-nova-solved-not-judged.json](scripts/tests/boards/18-nova-solved-not-judged.json) · [scripts/tests/boards/19-full-orion-1-vega-0.json](scripts/tests/boards/19-full-orion-1-vega-0.json) · [scripts/tests/boards/20-full-orion-0-vega-1.json](scripts/tests/boards/20-full-orion-0-vega-1.json) · [scripts/tests/boards/21-cohort-partial.json](scripts/tests/boards/21-cohort-partial.json) · [scripts/tests/boards/22-legacy-pool-shape-first.json](scripts/tests/boards/22-legacy-pool-shape-first.json) · [scripts/tests/boards/23-cohort-in-flight.json](scripts/tests/boards/23-cohort-in-flight.json) · [scripts/tests/boards/24-orion-short-solve-while-running.json](scripts/tests/boards/24-orion-short-solve-while-running.json) · [scripts/tests/boards/25-orion-1-of-3-long.json](scripts/tests/boards/25-orion-1-of-3-long.json) · [scripts/tests/boards/26-orion-1-of-4-solve-unmeasured.json](scripts/tests/boards/26-orion-1-of-4-solve-unmeasured.json) · [scripts/tests/boards/27-too-hard-0-of-8.json](scripts/tests/boards/27-too-hard-0-of-8.json) · [scripts/tests/boards/28-orion-none-vega-4-probe.json](scripts/tests/boards/28-orion-none-vega-4-probe.json) · [scripts/tests/boards/29-orion-0-of-4-one-unmeasured.json](scripts/tests/boards/29-orion-0-of-4-one-unmeasured.json) · [scripts/tests/boards/30-orion-0-of-2-second-short.json](scripts/tests/boards/30-orion-0-of-2-second-short.json) · [scripts/tests/boards/31-orion-0-of-6-long-vega-4-solved.json](scripts/tests/boards/31-orion-0-of-6-long-vega-4-solved.json) · [scripts/tests/boards/32-orion-1-of-5-second-solve-short.json](scripts/tests/boards/32-orion-1-of-5-second-solve-short.json) · [scripts/tests/boards/33-orion-3-of-8.json](scripts/tests/boards/33-orion-3-of-8.json) · [scripts/tests/boards/34-legacy-board-no-min-avg-short.json](scripts/tests/boards/34-legacy-board-no-min-avg-short.json) · [scripts/tests/boards/35-orion-0-of-4-long-vega-3-no-solve.json](scripts/tests/boards/35-orion-0-of-4-long-vega-3-no-solve.json) · [scripts/tests/boards/36-exactly-256k.json](scripts/tests/boards/36-exactly-256k.json) · [scripts/tests/boards/37-server-rows-agree-full.json](scripts/tests/boards/37-server-rows-agree-full.json) · [scripts/tests/boards/38-fair-failed-at-full.json](scripts/tests/boards/38-fair-failed-at-full.json) · [scripts/tests/boards/39-fair-failed-after-probe.json](scripts/tests/boards/39-fair-failed-after-probe.json) · [scripts/tests/boards/40-cheating-failed.json](scripts/tests/boards/40-cheating-failed.json) · [scripts/tests/boards/41-env-blocker-failed.json](scripts/tests/boards/41-env-blocker-failed.json) · [scripts/tests/boards/42-server-rows-differ.json](scripts/tests/boards/42-server-rows-differ.json) · [scripts/tests/boards/43-unknown-row-open.json](scripts/tests/boards/43-unknown-row-open.json) · [scripts/tests/boards/44-unknown-row-passing.json](scripts/tests/boards/44-unknown-row-passing.json) · [scripts/tests/boards/45-agent-row-missing.json](scripts/tests/boards/45-agent-row-missing.json) · [scripts/tests/boards/46-morning-shape-full.json](scripts/tests/boards/46-morning-shape-full.json) · [scripts/tests/boards/47-morning-shape-probe.json](scripts/tests/boards/47-morning-shape-probe.json) · [scripts/tests/boards/48-morning-shape-differs.json](scripts/tests/boards/48-morning-shape-differs.json) · [scripts/tests/boards/49-solvable-differs.json](scripts/tests/boards/49-solvable-differs.json) · [scripts/tests/boards/50-live-shape-no-nova-pool.json](scripts/tests/boards/50-live-shape-no-nova-pool.json) · [scripts/tests/boards/51-fair-failed-in-flight.json](scripts/tests/boards/51-fair-failed-in-flight.json) · [scripts/tests/boards/52-legacy-no-min-avg-long.json](scripts/tests/boards/52-legacy-no-min-avg-long.json) · [scripts/tests/boards/53-dilution-solve-unmeasured.json](scripts/tests/boards/53-dilution-solve-unmeasured.json) · [scripts/tests/boards/54-orion-4-of-4.json](scripts/tests/boards/54-orion-4-of-4.json) · [scripts/tests/boards/55-dilution-in-flight.json](scripts/tests/boards/55-dilution-in-flight.json) · [scripts/tests/boards/56-over-cap-nova-in-flight.json](scripts/tests/boards/56-over-cap-nova-in-flight.json) · [scripts/tests/boards/57-too-easy-and-short-solve.json](scripts/tests/boards/57-too-easy-and-short-solve.json) · [scripts/tests/boards/58-no-pools-empty-object.json](scripts/tests/boards/58-no-pools-empty-object.json) · [scripts/tests/boards/59-no-pools-criteria-null.json](scripts/tests/boards/59-no-pools-criteria-null.json) · [scripts/tests/boards/60-no-pools-error-payload.json](scripts/tests/boards/60-no-pools-error-payload.json) · [scripts/tests/boards/61-pools-without-rows.json](scripts/tests/boards/61-pools-without-rows.json) · [scripts/tests/boards/62-hinted-row-pending.json](scripts/tests/boards/62-hinted-row-pending.json) · [scripts/tests/boards/63-hinted-row-failed-at-full.json](scripts/tests/boards/63-hinted-row-failed-at-full.json) · [scripts/tests/boards/64-cheat-probe.json](scripts/tests/boards/64-cheat-probe.json) · [scripts/tests/boards/65-fair-status-unknown-word.json](scripts/tests/boards/65-fair-status-unknown-word.json) · [scripts/tests/boards/66-fair-and-cheat-failed.json](scripts/tests/boards/66-fair-and-cheat-failed.json) · [scripts/tests/boards/67-env-blocker-warn.json](scripts/tests/boards/67-env-blocker-warn.json) · [scripts/tests/boards/68-pools-unreadable-empty-objects.json](scripts/tests/boards/68-pools-unreadable-empty-objects.json) · [scripts/tests/boards/69-pools-fractional-count.json](scripts/tests/boards/69-pools-fractional-count.json) · [scripts/tests/boards/70-pools-count-as-text.json](scripts/tests/boards/70-pools-count-as-text.json) · [scripts/tests/boards/71-full-orion-0-vega-4.json](scripts/tests/boards/71-full-orion-0-vega-4.json) · [scripts/tests/boards/72-checks-view-test-quality-error-record.json](scripts/tests/boards/72-checks-view-test-quality-error-record.json) · [scripts/tests/boards/73-dec9-orion-0-of-4-long-no-vega.json](scripts/tests/boards/73-dec9-orion-0-of-4-long-no-vega.json) · [scripts/tests/boards/74-dec9-orion-1-of-4-long-no-vega.json](scripts/tests/boards/74-dec9-orion-1-of-4-long-no-vega.json) · [scripts/tests/boards/75-dec9-orion-0-of-4-vega-1-solved.json](scripts/tests/boards/75-dec9-orion-0-of-4-vega-1-solved.json) · [scripts/tests/boards/76-dec9-orion-0-of-4-vega-0-of-2.json](scripts/tests/boards/76-dec9-orion-0-of-4-vega-0-of-2.json) · [scripts/tests/boards/77-dec9-orion-0-of-4-vega-0-of-4.json](scripts/tests/boards/77-dec9-orion-0-of-4-vega-0-of-4.json) · [scripts/tests/boards/78-dec9-solvable-fail-no-vega.json](scripts/tests/boards/78-dec9-solvable-fail-no-vega.json) · [scripts/tests/boards/79-dec9-live-invokeai-7518.json](scripts/tests/boards/79-dec9-live-invokeai-7518.json) · [scripts/tests/boards/80-dec9-orion-0-of-4-one-short-no-vega.json](scripts/tests/boards/80-dec9-orion-0-of-4-one-short-no-vega.json) · [scripts/tests/boards/81-dec9-orion-0-of-3-long.json](scripts/tests/boards/81-dec9-orion-0-of-3-long.json) · [scripts/tests/boards/82-dec9-first-nothing.json](scripts/tests/boards/82-dec9-first-nothing.json) · [scripts/tests/boards/83-dec9-coverage-row-disagrees.json](scripts/tests/boards/83-dec9-coverage-row-disagrees.json) · [scripts/tests/boards/84-old-rule-solvable-fail-not-folded.json](scripts/tests/boards/84-old-rule-solvable-fail-not-folded.json) · [scripts/tests/boards/85-dec9-solvable-fail-with-a-solve.json](scripts/tests/boards/85-dec9-solvable-fail-with-a-solve.json)
