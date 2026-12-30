# automode run summary — template

Copy this file to your workspace root as `summary.md` and fill it in at the **end of an automode
engagement** (converged, abandoned, or handed back — all three are worth reporting).

This is a defect report against the *skill*, not a status report on the *challenge*. `handoff.md`
already records what happened to the challenge. This records what the skill got wrong, what it got
right, and what it never told you.

## Rules for filling this in

- **Evidence or omit it.** Every claim needs a command, a verbatim error, a jq path that returned
  null, or a quoted line from the skill. "The docs were confusing" is noise; "`olympus.sh scores`
  printed `criteria: null` because `.output.evaluation.criteria` does not exist" is signal.
- **Cite the skill by file and line** — `SKILL.md:214`, `references/check-playbook.md:88`,
  `scripts/olympus.sh:337`. Line numbers make the fix mechanical. Quote the line too: the skill
  changes between runs, so a number alone may not point where you meant.
- **No praise sections.** "Section 5 was helpful" costs a line and changes nothing. Only report a
  section as load-bearing if you can name the round it saved.
- **Cost every defect in rounds or minutes.** A wrong instruction that cost nothing ranks below a
  vague one that cost two check cycles.
- **Report what you did instead.** If you ignored the skill and it worked, that is the strongest
  possible finding — say what you did and why.
- Leave a section empty rather than padding it. `none` is a valid answer.

---

# Run summary — `<challenge-id>`

## 1. Run header

| Field | Value |
| --- | --- |
| Challenge ID | |
| Repo @ commit | |
| Language / test runner | |
| Skill version (`git rev-parse --short HEAD` of the skill dir, or mtime) | |
| Date range | |
| Rounds run | |
| Wall-clock, first probe → last push | |
| Check-cycle minutes burned (sum of waits) | |
| Outcome | converged all-green / green but suggestions open / handed to user / abandoned |
| If not converged, the blocker | |

## 2. Round ledger

One row per round. `Trigger` = what you fired, `Cost` = wait minutes, `Net` = what actually changed.

| # | Trigger | Verdicts back | Root cause | Fix | Cost | Net |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | | | | | | |

Mark any row where the round produced **no new information** with `WASTED` in `Net`, and say why in
§3 — those are the rounds the skill exists to prevent.

## 3. Where the skill was wrong

The primary section. One entry per defect.

### D1 — `<one-line title>`

- **Skill says:** `<file:line>` — quote it.
- **Reality:** what actually happened, with the command and verbatim output.
- **Cost:** rounds / minutes / tokens, or `none — caught it before acting`.
- **Fix:** the concrete edit you would make to the skill.

Repeat as `D2`, `D3`, … Include, specifically:

- Commands in `scripts/olympus.sh` that returned empty, null, or wrong output (skip this bullet if
  the version you ran shipped no `scripts/` directory — say so in §1 instead).
- `jq` paths in `references/olympus-cli.md` that did not match the live payload.
- CLI flags or subcommands documented that do not exist, or that exist but were called impossible.
- Check keys, precheck stage names, or output field names that differ from the live JSON.
- Rules stated as absolute that turned out conditional (and vice versa).

## 4. Where the skill was silent

Things you had to work out yourself that the skill should have told you. Each with the evidence.

| Gap | How you resolved it | Where it belongs (`file`) |
| --- | --- | --- |

Include host quirks, repo-specific test invocations, harness conventions, and any panel behavior not
covered by `check-playbook.md`.

**Always answer these two**, since the skill admits it does not know:

- Verifier Incompleteness audit (`verifierIncompleteness`) — whether `run-one` triggered it after a
  fresh `verifySolution` PASS, how many gaps it produced per `test.patch` version, which were
  implemented / declined, and whether a stale or in-flight record ever blocked the rollout gate or
  `runs run`. Paste `olympus.sh audit` verbatim once.
- Token spend — checks fired per phase (1 / 2 / 3×N / 4), and any check that was fired while the
  checklist read DONE (each of those is a defect in either the skill or your run).

## 5. Dead weight

Sections you read and never used, or that were true but never load-bearing in this run. Cite them by
`file:line` and say whether you would **cut**, **move to a reference**, or **keep** (some rules earn
their place by being read once and preventing a class of error — say so if that is the case).

| Section | Verdict | Why |
| --- | --- | --- |

## 6. Load-bearing sections

Only sections you can tie to a specific round they saved or a mistake they prevented. Name the round.

| Section | Round | What it prevented |
| --- | --- | --- |

## 7. Panel behavior observed

Feeds `check-playbook.md`. Only things you can evidence from this run.

- **Unfair rulings received** — the assertion, the panel's stated reason, the repair that cleared it.
- **Coverage suggestions** — how many per run, how many implemented, how many declined and on what
  grounds, how many recurred after being declined.
- **Oscillations** — any check that flipped PASS → FAIL because of a fix to a different check. Name
  both checks and the edit that coupled them.
- **Non-determinism** — any check that changed verdict on unchanged content.
- **Contradictions between panels** — which two, on what, and how you resolved it.
- **Score drift** — `solutionQuality` per-criterion scores by round, and what moved each one.

## 8. Contract-proof outcomes

Per the local proof ritual. Report the actual hit rate, not the intent.

| Metric | Count |
| --- | --- |
| Tests added or changed this run | |
| …that were **not** red at baseline on the first attempt | |
| …that were red at baseline for the **wrong reason** (import error, fixture, unrelated path) | |
| …that passed against the solution vacuously (survived mutation check) | |
| Solution defects found *by* writing a suggestion test | |
| Local proof runs that disagreed with the platform verdict | |

If the fresh-worktree proof was skipped for cost, say so and say what it cost you.

## 9. Context and token notes

- Approximate context used by the skill body vs. references.
- Any file you loaded and wished you had not.
- Any point where you ran out of room and had to re-read something.
- Whether `handoff.md` stayed usable as it grew, and at what size it stopped being greppable.

## 10. Ranked recommendations

Highest expected value first. Each one actionable enough to implement without asking you a question.

| # | Change | File | Expected saving |
| --- | --- | --- | --- |
| 1 | | | |

## 11. Verbatim appendix

Paste, unedited:

- Every CLI error message you hit, in full.
- Any `jq` invocation that returned `null` or empty, with the payload keys that were actually present
  (`jq 'keys'` at that level).
- The exact incantation your repo needed to run a single test in isolation.
- Anything you would have to re-derive if you started this challenge again tomorrow.
