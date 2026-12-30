# pixi #5406 — features that extend other features (`extends = ["test", "docs"]`)

Shipd accepted version 0 on 27 December 2026, 14 minutes after it was submitted. Trial QA round 2 had passed two minutes before that with all seven grades verified, no blocking finding and one Low note, at Orion 0/4 and Vega 3/3. That was 42 hours after the draft was created. [Submission](https://shipd.ai/quests/olympus/challenges/kh7050cshh7qj280yxb6stj9wd8mvm3r) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/2183958524f3cdf575a937c31ef1c5af2377db51/pixi-5406/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/2183958524f3cdf575a937c31ef1c5af2377db51/pixi-5406/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/2183958524f3cdf575a937c31ef1c5af2377db51/pixi-5406/deliverables/test.patch) · [Recipe](../../author/references/pixi.md)

The ask: a feature in `pixi.toml` or `pyproject.toml` can pull in other features, at any depth, for everything a feature holds, and the commands that edit the file keep it intact. The prompt has 394 words, the reference 498 changed lines in 16 files, and there are 36 tests plus 4 regression tests in 1,609 lines with the runner. The shortest Orion run of all cohorts took 404K tokens, the passing Vegas 368K to 396K.

**It cost about 705 tokens at list prices: 377 for three cohorts, 60 for two Trial QA rounds and 268 for checks. The second cohort and the first Trial QA round, 154 tokens and seven hours, bought nothing.** All seven of its solutions broke rules that a one-hour comparison found afterwards.

## Do this next time

1. **Compare the reference with the pin and with two blind solutions on several hundred inputs before the first upload.** Compile each solution once into a small program that reads its cases from a file ([`compare_builds.py`](../../author/scripts/compare_builds.py), [example](../../author/references/pixi-manifest-harness)). Here it took an hour, and it showed both bugs in the reference that Trial QA had just named, a third one that Trial QA had missed, and which model misses which rule. It was built after the failed round. It belongs before the first one.
2. **Try each promise about a command that exists already on the pin, without the new feature.** If the pin gets it wrong there too, the promise is a bug fix of its own. Task Prompt Quality refused four texts for that, and Trial QA struck passes for missing it. Rule the case out with a plain fact on the first day: "(I never delete an environment's only feature)", "(ours don't include each other)".
3. **When the new feature makes something stay, test that it still goes without the feature.** That one row held Orion at 0 of 12. See [below](#what-decided-the-grades).
4. **Read every general word in the prompt as a number, and test at that number.** "At any depth" stood in the text for a day, and the deepest test had four features in a row. A recursive walk fails at 20,000, so Trial QA struck both Vega passes, and nobody had warned them. Then name the number in the text, and measure the reference at it in every direction: Solution Quality failed an update of a list with 20,000 names that took 8 seconds.
5. **Put every pass through the comparison before Trial QA.** It takes ten minutes. In the last cohort it cleared two passes and named the three weak spots of the third, all of them ruled out by the text or very rare.
6. **To save words, delete or fold, and keep the rest of the bytes.** Ten of twelve edits of the passed text got through the wording gate that way. One with four reworded sentences and one with a new clause of eight words failed in three seconds, and going back to the bytes of the last good text got through both times.

## What decided the grades

All solutions of the three cohorts and nine local copies of Vega. The numbers are right answers:

| Rule | Orion (12) | Vega (9) | Local Vega copies (9) | In the final text |
| --- | --- | --- | --- | --- |
| an extra or a group that nothing names goes when its last package is removed, as today | **0** | 9 | 9 | **not mentioned**, tested twice |
| a chain of 20,000 loads | 12 | 0 of 6, then 3 of 3 | 1 of 6, then 3 of 3 | hinted: "(we have a generated chain of 20,000)" |
| a feature keeps its place after its last task or package goes, when another one extends it | 12 | 0 of 3, then 6 of 6 | 8 | stated since the second text |
| an environment left with only `tasks = {}` still loads | 8 of 8 | 1 | 3 | ruled out |
| a group that nothing names but another group includes survives | 8 of 8 | 0 | 0 | ruled out |

**One line of code held every Orion.** The pin deletes an extra whose list has become empty. The new feature needs the list to stay when something still names the extra. All twelve Orions wrote `if array.is_empty() && table_parts == ["project"]`, so an emptied extra stays always, with a comment such as "An empty extra or dependency group still defines a feature". The Vegas thought of the same shortcut. One wrote: "that could change existing behavior for unreferenced cases, so I'm leaning toward [...] only applying it when the feature is still referenced".

- **The prompt gives the condition and not the reverse.** It says "a feature which another feature extends should leave that feature defined". Trial QA called the other half fair without a sentence for it, in every ruling: the pin has the code, and the change hits people who never use the new key.
- **Test it with and without the new feature.** The row without it sits in a file of its own that runs in `base` mode. The graders then wrote `FAIL_REGRESSION`, and no run was flagged as unfair.
- **Orion builds "keep" too wide.** On Nushell #16358 it built an exception too wide. It is the same habit: ask what the change does on the side that the text does not name.

## From six struck passes to a clean round

| When (UTC) | What | Result |
| --- | --- | --- |
| 26 Dec 00:26 | draft, placeholders, dedupe, Scope Gate | pass; an older problem on environments counted as distinct |
| 26 Dec 11:35 and 16:51 | first cohort | Orion 0/4, Vega 0/3. Orion missed two rules, Vega four others |
| 26 Dec 22:59 | second text: what held Orion is ruled out, what only the Vegas missed is stated | |
| 27 Dec 09:46 | second cohort | tests: Orion **4/4**, Vega 2/3 |
| 27 Dec 11:39 | Trial QA round 1 | **all six passes struck**, nine findings, two of them bugs in the reference |
| 27 Dec 12:05 | every solution compared on 895 edits, later 2,500 sequences | the table above |
| 27 Dec 16:28 | third text and tests, all checks green | under five hours after the user's message |
| 27 Dec 16:30 | third cohort | Orion 0/4, Vega 3/3 |
| 27 Dec 18:27 | Trial QA round 2 | passed |
| 27 Dec 18:43 | submitted at 18:29 | accepted |

- **A cohort at Orion 4/4 can still be a gap in the tests.** All four were wrong. Before you change the prompt to make a task harder, compare the passes with the pin.
- **A re-evaluation was ruled out in an hour with proof.** The tests that Trial QA asked for fail 7 of 7 saved solutions. No tokens went into it.
- **The local copies were right.** Three sealed Vegas on the new text all failed one single row. The row was ruled out, and on the final tests they stood at 3 of 3. The platform gave 3 of 3. The change after them only took something away, so no new local run was needed.
- **Blind reviewers named a real problem three times before a paid check did:** a walk that marks a feature as seen too early, two edits in a row that delete a feature still in use, an untested kind of extra ([`blind-review.sh`](../../author/scripts/blind-review.sh)). Give them the compiled probes, and they prove what they claim.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 15 | 10 | four times the wording gate; six times content, four of those the same: a hint about a bug that exists without the new feature |
| Verify Solution | 14 | 3 | a macro without `::std::`; stdout and stderr read from one file; base tests inside files that the solution changes |
| Solution Quality | 6 | 1 | quadratic work on a list, at the size that the prompt names |
| Test Quality | 8 | 5 | one or two missing rows each time. The third version passed at once, after two blind reviewers |
| Reward Hacking, Verify Tests, Verify Flakiness, Scope Gate | - | 0 | |
| Trial QA | 2 | 1 | see above |

**Two reviewers can ask for opposite things.** Trial QA wanted a test for an environment that is left with `tasks = {}`. Task Prompt Quality refused every text that asked for it: "fixes an existing bug that happens without `extends`, so it is a separate change". A plain fact that rules the case out satisfied both.

**Trial QA asked to run the unit tests of the changed files, and Verify Solution forbids it.** "196 base tests sit in files your solution patch changes, so the grader cannot protect them." The answer is a regression file of its own with a dozen edits that the pin judges. In round 2 the point came back as a Low note that did not block.

**A test that can end its program needs a program of its own.** A stack overflow takes all other tests of the file with it, and the report then shows a solution with one mistake as failing everything.

## Sourcing

The issue has one maintainer comment that settles the hard question: no merging of version constraints. The new key is quickly done. The work and nearly every finding came from one paragraph, the commands that edit the user's file: seven of the nine Trial QA findings and all four "separate change" fails. Where an issue touches such commands, list them first and decide for each what is in scope.

The size asked for was 300 to 500 lines. The reference came out at 498. The tests came out at 1,609, because every way to write a table, a list and an entry is another row.
