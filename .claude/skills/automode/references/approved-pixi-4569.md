# pixi #4569 — leave out a package that others depend on (`exclude-dependencies = ["qt"]`)

Accepted as final on 28 December 2026 at 18:15 UTC, 10 hours and 13 minutes after the draft was created. Trial QA passed on its first round with no finding of any kind, at Orion 0/4 and Vega 2/3. [Submission](https://shipd.ai/quests/olympus/challenges/kh7eejtnmssazce2xpn20h4q9h8myafv) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/68bd762e683e0c036fd857133de6066046387e09/pixi-4569/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/68bd762e683e0c036fd857133de6066046387e09/pixi-4569/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/68bd762e683e0c036fd857133de6066046387e09/pixi-4569/deliverables/test.patch) · [Recipe](../../author/references/pixi.md)

The ask: a list in `pixi.toml` names conda packages, and pixi solves as though nothing depended on them. The records in the lock file keep saying what the channel says. The prompt has 313 words, the reference 296 changed lines in 25 files (81 of them generated schema), and there are 17 tests in 390 lines with the runner. The Orions took 321K to 378K tokens, the passing Vegas 310K and 330K.

**It is the fastest and cheapest approval among these cases: about 205 tokens at list prices,** 129 for agent runs, 30 for one Trial QA round and about 48 for checks. pixi #6756 cost 275 and pixi #5406 705. The recipe and the harness from those two saved most of the difference, and so did a short test file.

**One test decided every Orion, and it was written from an Orion that had passed.** Before that test, the first Orion and two blind solvers had solved everything, and the task looked too easy. Read [that section](#what-decided-the-grades) first.

## Do this next time

1. **When a solver passes, look for the fault in its solution before you call the task easy.** The early Orion passed 16 of 16. 500 random cases against the pin found nothing. Then the channel changed under an existing lock file, and `pixi lock --check` refused the lock file that `pixi lock` had just written. The test for it was ready eleven minutes after the grade. It failed all four Orions, and no correct solution.
2. **What the reference takes trouble over is a test.** The notes of the first hour say that "the old lock and the channel can hold different records under one URL", and the reference compares whole records for that reason. No test pinned it until an Orion got it wrong. For each such place, write the simple version as a wrong design before the first upload. If the tests pass it, a row is missing.
3. **Run one early Orion between step 1 and step 2 of the checks.** It cost 16 tokens and changed the tests before Solution Quality and Test Quality were paid for, so each of them ran once. On pixi #6756 it ran, and the expensive checks ran before its answer was used.
4. **Compare over time, not only over inputs.** A new lock from nothing agreed everywhere. The faults sit where something stored meets something new: [`corrected.py`](../../author/references/pixi-solve-harness/corrected.py) and [`fuzz_locked.py`](../../author/references/pixi-solve-harness/fuzz_locked.py) change the channel between two locks.
5. **Do not take a check's suggestion without grading it.** Solution Quality passed the reference and advised it to "map solver results back by `url` (records are unique per URL in a solution)". That is the mistake that failed all four Orions.

## What decided the grades

| Rule | Orion | Vega | Blind Opus | Blind Sonnet | In the final text |
| --- | --- | --- | --- | --- | --- |
| the dependencies put back are those of the record that was solved, not of another one with the same URL | **0 of 4** | 3 of 3 | 1 of 1 | 1 of 1 | only "`pixi lock --check` should of course pass right after a `pixi lock`" |
| asking for `qt` directly does not switch the list off for the other packages | 4 of 4 | **2 of 3** | 1 of 1 | 1 of 1 | "as though there were no dependencies on `qt` at all" |
| the other thirteen tests: levels, adding up, extras, solve groups, the check, schemas | 4 of 4 | 3 of 3 | 1 of 1 | 1 of 1 | stated, extras only through "no dependencies at all" |

The seven graded runs had the final text. The blind solvers had an earlier wording of the same rules.

**The separator is a key that does not tell two versions apart.** To solve as though nothing depended on `qt`, everybody gives the solver altered copies and puts the originals back afterwards. All four Orions kept the originals in a map from URL to dependencies, and filled it from the old lock file and then from the channel. The two nearly always agree. When a channel corrects a build under the same name, the second entry overwrites the first, and the solver may still choose the first. The Vegas and the blind solvers compared whole records, or let each copy lead back to its own original. The blind Opus wrote the reason into its code: "the URL alone does not identify the original".

**Why Trial QA found it fair,** in all four rulings: a sentence of the prompt covers it without naming it, the untouched pin does it right without the new setting, and so does the reference. The test asserts only the promise. It does not say whether the locked record or the corrected one should win, so both are accepted. Bring the same three things to every test of this kind.

**The traps that were planned stopped nobody.** Extras, the check in a solve group where one environment excludes, and an existing lock file as such were left out of the prompt on purpose, as things a solver might forget. Nobody forgot them, and two had been the first choice for hints. An existing lock file only counted once the channel had changed as well.

**What stayed open and was not raised:** `install --skip-with-deps` and `pixi tree` still follow an excluded dependency. A strict reviewer gave that 35 and 20 percent. For the first, the pin does the same on that manifest without the setting, and the prompt promises nothing about either. It stood in the [WATCH table](../../author/SKILL.md#the-watch-table), and the reference was left alone.

## From draft to accepted in ten hours

| When (UTC) | What | Result |
| --- | --- | --- |
| 08:02 | draft, placeholders, dedupe, Scope Gate | pass |
| 08:08 to 11:13 | reference, tests, two comparisons with the pin, three blind reviewers | first real upload |
| 11:13 to 11:31 | wrong designs, two cheats, two blind solvers | both solvers right |
| 11:37 to 12:31 | step 1: Task Prompt Quality on the second roll, Verify Solution on the second run, Verify Tests, Verify Flakiness | pass |
| 12:37 | one early Orion, on the user's word | solved, 321K |
| 13:06 to 13:46 | the fault in it, one more test, one sharper test, four more wrong designs | two tests-only uploads; the second replaced the first while Verify Solution ran on it |
| 13:46 to 14:48 | Verify Solution, Solution Quality, Test Quality, Reward Hacking, and the other two beside it | 7 of 7, each on the first run |
| 15:14 | the user started three Orions, and the page graded the early one again in the same batch | 0/4 |
| 16:11 | three Vegas together | 2/3 |
| 16:54 | Trial QA | passed at 17:44 |
| 17:52 | submitted | accepted at 18:15 |

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 2 | 1 | the wording gate, in 3 seconds, on the first sentence. One gentle Phrasly rewrite with five phrases put back by hand passed |
| Verify Solution | 4 | 1 | `env!`, `format!` and `vec!` without the full path. The recipe said so, and only the asserts had it |
| Solution Quality, Test Quality, Reward Hacking | 1 each | 0 | |
| Verify Tests, Verify Flakiness | 2 each | 0 | |
| Scope Gate | 2 | 0 | |
| Trial QA | 1 | 0 | no finding, also none that does not block |

**Every hidden test but one runs the real program.** `crates/pixi/tests/` gets the built binary as `env!("CARGO_BIN_EXE_pixi")`. A channel needs nothing but `repodata.json`, so `pixi lock` takes 0.06 seconds, and all 17 tests take under three. Test Quality had four notes on style and nothing on helpers or internals.

**A gap reviewer found that a test proved less than it said.** The rows for "too many or too few packages" also changed which environments exist, and that alone fails the check. In such a test change one thing between the two states.

**Older tasks on Shipd are close.** One replaces versions of conda dependencies and one skips packages at install time. The dedupe said "similar idea" at 0.72 on the real files, and the Scope Gate then found 10 percent overlap at most and passed. Anything that rewrites `depends` before the solve will meet both.

**The re-evaluation offer was read wrongly.** The command line said `no_sources`, and the user was told that the early Orion could not be graded again. The page did it in the same start. The scripts now point to the page in that case.

## Sourcing

"Act as though X were not there, and still show it" is a good ask. The user's story is two sentences. The judge is perfect: the untouched program on an input without X. The walk is long, because the reader, the solver, the lock file, the split of a group and the check all have to agree. The difficulty is not in the number of those places. It is in the way back: something is altered for a while and has to be restored, and two versions of it can share a name. Look for that pair before you offer such an issue, and hand it to Author as the first wrong design.
