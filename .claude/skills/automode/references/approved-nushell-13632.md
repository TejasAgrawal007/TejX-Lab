# Nushell #13632 — row numbers in the cell paths that commands take (`str reverse 1.name`)

Trial QA round 3 passed on 25 December 2026 with zero findings, at Orion 0/4 and Vega 1/1. It was accepted as final the next day. It took 56 hours from the draft to that pass and roughly 940 tokens: about 455 for agent runs, 90 for three Trial QA rounds and 390 for checks. [Submission](https://shipd.ai/quests/olympus/challenges/kh704bdwxehy59cyynwhxawbxn8mnmjv) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/c680780036a408835fee144a59140eaa9577ce42/nushell-13632/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/c680780036a408835fee144a59140eaa9577ce42/nushell-13632/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/c680780036a408835fee144a59140eaa9577ce42/nushell-13632/work/row_paths_8b41c6e3.rs)

The ask: every command that changes the values at its cell paths also accepts a row number, and then does what `update <path> { cmd }` does. The prompt has 400 words. The reference has 481 added and 179 removed lines in 24 files. There are 31 graded tests in 893 lines, and 883 base tests. The final Orion runs took 331K to 396K tokens, the passing Vega 305K.

**This drive was far too expensive.** Eight of 13 Test Quality runs and two of three Trial QA rounds failed, nearly always on a kind of input that nobody had tried. The existing command `update` and the untouched pin could have answered most of those questions on the first day.

## Do this next time

1. **If an existing command, or the pin, already gives the right answer, generate programs against it before the first upload.** The [harness](../../author/references/nushell-inprocess-harness) does this in about two minutes. Run on the saved builds afterwards, it found the mistakes of two passes that Trial QA struck, and the typing defect that the reference shared with both Vegas.
2. **Put null, errors, nested values, several arguments and `let` into the generator from the start.** Both failed Trial QA rounds struck something that the comparisons here had left out or that was found and played down.
3. **Write the list of what may stay as it is before the first upload.** See [Scope](#scope-each-missing-line-cost-a-paid-round).
4. **After a prompt change, treat Orion's old miss rate as unknown.** See [Orion](#what-held-orion-and-what-stopped-holding).
5. **Before Trial QA, give the user every known difference of each pass**, small ones too, with the price of a strike.
6. **To change a text that has passed, fold a few words into it.** Count with `wc -w` before the upload.

## The route

| When (UTC) | What | Result |
| --- | --- | --- |
| 23 Dec 16:04 | draft created | |
| 24 Dec 05:48 | first cohort | Orion 0/4, Vega 0/2 |
| 24 Dec | hints for what the Vegas missed, chosen with local blind solvers | |
| 24 Dec 19:00 | second cohort | Orion 0/4, Vega 0/3, and one Vega without a verdict that had passed every test |
| 25 Dec 08:37 | re-evaluation on repaired tests | Orion 0/4, Vega 1/4, as the local replay predicted |
| 25 Dec | Trial QA round 1 | failed: that pass skipped a null cell under `0?.a` |
| 25 Dec 14:38 | third cohort, on a new prompt | Orion 2/4, Vega 2/2 |
| 25 Dec | Trial QA round 2 | failed: all four passes struck |
| 25 Dec 16:58 | last prompt change, 31 tests | |
| 25 Dec 19:49 | fourth cohort, five runs fired together | Orion 0/4, Vega 1/1 |
| 25 Dec 23:59 | Trial QA round 3 | passed, five of five grades verified |

## What held Orion, and what stopped holding

| Rule | Cohorts 1 and 2 | Cohort 3 | Cohort 4 | Vega and similar local solvers |
| --- | --- | --- | --- | --- |
| A path without a row number keeps refusing what it refuses today (`str trim a` on a record) | 8 of 8 Orions miss it | 1 of 4 | 0 of 4 | 1 of 9 platform Vegas misses it |
| `into string a?` still changes a null cell that is present | right in cohort 2, not tried in 1 | 4 of 4 miss it | 4 of 4 miss it | 13 of 13 right |

Both are the same sentence of the prompt: "Paths with only column names still change every row". Neither trap is named there.

- **The first trap held eight Orions and then nearly vanished** after the prompt was reworded for the Vegas. No sentence had named it. The forecast for cohort 3 still used the old rate (10 to 25 percent a run) and two of four passed. An old miss rate belongs to the old text.
- **The second trap appeared with a new sentence.** "An optional part that's missing, for example in `9?.name`, changes nothing" and the line about null cells came in, and Orion began to write `if cell.is_nothing() && path has an optional part { return }`. That treats a null that is present like a missing cell. The cause is a guess, the counts are not.
- **It is fair because the pin does it.** Trial QA round 2 asked for the missing test, and round 3 called it fair under the sentence above.
- **How it was found.** Take each finding of a failed Trial QA, run its example on every saved patch, and make a table by model. The rule that every Orion misses and every Vega gets right is the separator. It needed no hint and no new scope.
- **Keep the sentences around a separator byte for byte** when the prompt changes again.

## Trial QA: three rounds

| Round | Struck for | Known here before? |
| --- | --- | --- |
| 1 | `[[a]; [null] [ab]] \| str reverse 0?.a` skipped the null | Yes. It was in the comparisons and was left out of the report to the user as too small. That cost 30 tokens |
| 2 | both Vegas: `let c = ['1' '2' '3'] \| into int 0` fails on the declared output type. The reference had the same defect | Yes, and the user had been told |
| 2 | one Vega: with several paths, a later missing row is reported before an earlier failure. The other: rows are read up to the furthest one | No |
| 2 | two Orions: `into string a?` no longer changes null | No, the comparisons had left null cells out |
| 3 | nothing | |

- **When every pass has a verified mistake, a re-evaluation is over**, whatever the offer says. Changing the tests cannot make any of them a proper pass.
- **Repair order after such a round:** rule the reference's own defect out of scope or fix it, state the rule that stopped the Vegas, and test but do not hint the rule that stops Orion.
- **A scope sentence rejected a strike in round 3.** One reviewer called the pass false because of `{t: [ab cd]} | str reverse t.9?`. The final reviewer answered with "`t.1.name` on a record behaves as at present".

## Scope: each missing line cost a paid round

The final text ends with "Matrices, ranges, databases, output types and null cells in the picked row can stay as they are." Every item was added after a check or a Trial QA round had asked about it:

| Item | What it cost |
| --- | --- |
| Matrices | two Test Quality fails, and a repair for them that broke null database cells, which failed Solution Quality |
| Ranges | two Task Prompt Quality fails: their declared type is a separate fix |
| Null cells in the picked row | Trial QA round 1, a Solution Quality fail, half of a Test Quality fail |
| Output types | the main strike against both Vegas in Trial QA round 2 |
| Databases | the Solution Quality fail above, and two of four local solvers |

**Say that a kind "can stay as it is".** "Null cells don't matter" failed Task Prompt Quality, because it leaves the result open.

For a feature that touches many commands, list the kinds of value the language has. For each one decide before the first upload: tested, or named as staying.

## The hints

Only rules that stopped a Vega were hinted, one clause each: `str trim 0.a` trims a whole record or list but refuses numbers, a missing row is an error at once, and errors come "one path after the other". Local blind solvers measured each wording for free:

| Text | Local solvers that passed | Platform |
| --- | --- | --- |
| first hint | 0 of 3 | not run |
| second | 1 of 3 | not run |
| third | 2 of 3 | Vega 0/3 and one ungraded pass, Orion 0/4 |
| sixth | 0 of 4 | not run |
| ninth | 4 of 4 | Vega 2/2, **Orion 2/4** |
| twelfth (final) | 4 of 4 | Vega 1/1, **Orion 0/4** |

**The local rate follows Vega and says nothing about Orion.** The last two rows are the same locally and opposite for Orion. A rule to stop when every local solver passes would have stopped the version that was approved.

**Three solver runs were void.** They were subagents of the author's session and had the author's brief in their context, with the shared function and the planned tests. Use [`blind-solver.sh`](../../author/scripts/blind-solver.sh), which starts a separate process and audits its log.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Verify Solution | 20 | 0 | the runner in the [harness](../../author/references/nushell-inprocess-harness) |
| Solution Quality | 11 | 2 | null cells, both after a repair of the reference |
| Test Quality | 13 | 8 | one or two missing kinds of input each time; no test was ever called unfair |
| Task Prompt Quality | 14 | 6 | four times the wording gate, twice content |
| Trial QA | 3 | 2 | see above |

**Test Quality.** Gap reviewers with their own build helped more than guesses: 16 proven gaps in one round. Two items they or the author had declined came back as blocking findings (an endless range, the place an error points to). What the reviewers were told not to report was one of them. Take each proven gap, or put it out of scope in the prompt.

**The reference was wrong, and no paid check until then had seen it.** A walk of its own through the path differed from `update` on 238 of 630 comparisons with nested tables, nulls and lists. Three independent solutions agreed with `update`. The repair was to do what `update` does: read the cell, run the command, write it back.

**Two errors are not the same answer.** The first version of the comparison test counted any two errors as equal, and 13 of its 18 matrix rows compared nothing.

**Task Prompt Quality.** A text with nine edits failed in three seconds. The passed bytes with four short folds passed. It happened twice (hints 6 and 7, hints 10 and 11). One upload had 401 words, which the precheck refuses, and cost a second run.

**A pass proves only the files it saw.** One upload held a test file that did not compile. After that a script rebuilt both patches, ran reference and pin, counted the words and wrote a hash, and nothing else could be uploaded. Rebuild the wrong-design patches as well whenever the reference changes, or they fail for the old reason.

## Known defect

The submitted reference still fails `let x = (['1' '2'] | into int 0)`: the declared output type stays `list<int>`. The prompt puts output types out of scope, and round 3 accepted that. Two Orions repaired it in the type checker, so it can be done.

## Sourcing

The issue is one sentence with one comment. What made it work is that about 57 commands share the behaviour and a second command defines the right answer. What made it expensive is the same thing: 57 commands times every shape of path times every kind of value is too much to test by hand. Take such an issue only with the generator and the scope list ready.
