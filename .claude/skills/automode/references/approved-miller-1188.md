# Miller #1188 — each input file in the format that its name tells (`mlr --iauto`)

Accepted on 29 December 2026 at 18:21 UTC, 28 hours after the draft was created. The second Trial QA round passed with nothing blocking, at Orion 0/4 and Vega 1/1. [Submission](https://shipd.ai/quests/olympus/challenges/kh7bqshayqx3d0b4gb4s4ry6y58mynkb) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/b18c5d671efc0e44a89c9f19ec0d631fe6dd08b4/miller-1188/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/b18c5d671efc0e44a89c9f19ec0d631fe6dd08b4/miller-1188/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/b18c5d671efc0e44a89c9f19ec0d631fe6dd08b4/miller-1188/deliverables/test.patch) · [Recipe](../../author/references/miller.md)

The ask: today one format flag holds for all files of a command. With `--iauto` every file is read by its name, so CSV, JSON and XTAB can be mixed. The prompt has 398 words, the reference 438 changed lines in 28 files, about 40 of them documentation, and there are 30 tests in 386 lines with the runner. The final Orions took 322K to 342K tokens, the passing Vega 447K.

It cost about 505 tokens at list prices: 224 for agent runs, 60 for two Trial QA rounds and about 220 for checks. **About half of that was avoidable.** Solution Quality ran eight times and failed four times, Test Quality ran six times and failed four times, and the first cohort of seven runs ended in a failed Trial QA. Four of the findings stood in our own notes before Shipd named them.

## Do this next time

1. **Turn every row of the notes into a test, a fact in the prompt or a repair before the first cohort.** Trial QA struck the only pass over upper-case `.GZ`, `IFS` with `--barred-input`, and the flag in `.mlrrc` before `repl`. The first two stood in the notes as "not tested" and "a harmless quirk". They cost seven runs, a Trial QA round and seven hours. Four plain facts then settled everything ([item 64](../../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails)).
2. **Take each added line of the reference out once, before the first upload.** [`linecut.py`](../../author/scripts/linecut.py) does it in about ten minutes. It was written after the fifth Test Quality run, the fourth that failed, and the next one passed. Run later on the files of the first two fails, it names `nest` and `reshape` line for line, and the whole class of separators left over from an earlier flag. The other two fails were about what must stay as it is today, which no line of the reference shows. Write those rows from the prompt: one for the nearest neighbour of each rule.
3. **Measure time and memory of the reference against the pin, without the new flag, with it, and with ten thousand small files.** Three of the four Solution Quality fails had a cost in them: 2.9 times the time for `IFS`, 9 to 14 percent more memory in `reshape`, 711 MB instead of 135. The first stood in the notes as measured and not taken. The last came from the repair of another finding ([`bench.py`](../../author/references/miller-cli-harness/bench.py)).
4. **Do not add a test on your own initiative when the pin answers against it.** The notes said "two judges disagree" about unpaired records of a join. It became a test anyway, "to stop the next finding". Trial QA called it unfair, and it was the only thing that two of three Vegas failed.
5. **Before paying for a cohort, replay the saved solutions on each text you could go with.** Seven solutions, two versions of the tests, three minutes: with the prompt unchanged 0 of 7 would pass, so a re-evaluation could not help. With the rare cases ruled out it was Vega 3 of 3 and Orion 0 of 4. The new cohort read 1 of 1 and 0 of 4.

## What decided the grades

| Rule | Orion | Vega | In the final text |
| --- | --- | --- | --- |
| records that a verb holds until the end keep the shape of their own file (`rank`, `fraction`, `nest --implode`, `reshape` long to wide) | **0 of 9** | **4 of 4** | "each record would appear as it does now if its file were the only one given" |
| a name ending in `.GZ`, `.z` or `.md` is read as today | 0 of 4, then **4 of 4** | 1 of 3, then **1 of 1** | the second time: "All others, such as a.csv.GZ, a.csv.z or notes.md" |
| `IFS` with `--barred-input` | 1 of 4 | 0 of 3 | ruled out |
| unpaired left records of a join | 1 of 4 | 1 of 3 | ruled out, and the test was unfair |
| everything else: eleven formats, counters over the files, separators, `join -s`, in-place mode, the REPL | 4 of 4 | 1 of 1 | stated |

Nine Orions count the early one and two cohorts of four. Runs on older tests were graded again by replay.

**The separator: a setting that was one for the whole run becomes one for each record.** Every Orion saw that the shape of the output now depends on the record's file, gave each record a mark, and tested it with dozens of commands that pass records on. Four verbs keep all records until the input ends. They then build new ones and stamp them with the state at the end of the stream, which is the last file. The mark is lost there, and nothing looks wrong unless a CSV and a JSON file meet in such a verb. Every new record gets its state through one function, `NewRecordAndContext`, so a single `grep` lists the places to look at. All four Vegas repaired all four verbs. No Orion repaired one.

**The traps that were planned stopped nobody.** The shape by source file as such and the sorted join were left out of the prompt on purpose, and even the first Orion had both, because one command with an explicit flag shows the right answer. It passed all 27 tests that existed then. The deciding row came from running its solution beside the pin, verb by verb, one file at a time.

**Trial QA found the row fair** in all eight Orion rulings: one sentence of the prompt covers it, and the untouched program shows the answer for each file on its own.

**Naming the odd input moves a rule from hidden to free.** Six of seven solutions misread `.GZ` while the text said "upper and lower case". With `a.csv.GZ` in the sentence, five of five got it right. Do this for every rule that is not the separator.

**What stayed open and was not raised:** the accepted Vega nests the records of `seqgen` when JSON files are named after it, although `seqgen` reads none of them. Trial QA's one Low note asks how a record made from several files should look. The pin cannot answer either.

## From draft to accepted in 28 hours

| When (UTC) | What | Result |
| --- | --- | --- |
| 28 Dec, 14:10 | draft, placeholders, dedupe, Scope Gate | pass |
| 14:10 to 15:22 | reference, 27 tests, the pin as judge, 38 wrong versions | first real upload |
| 15:14 to 15:53 | Task Prompt Quality on the second text (Phrasly), Verify Solution, Verify Tests, Verify Flakiness | pass |
| 15:59 | one early Orion | solved, 297K |
| 16:48 to 21:50 | five Solution Quality and three Test Quality runs, seven uploads | board green |
| 29 Dec, 08:46 | the user started four Orions, then three Vegas | 0/4, 1/3 |
| 10:26 | Trial QA | failed: the pass was wrong, ten blocking findings |
| 11:14 to 15:35 | five repairs of the reference, four facts in the prompt, four uploads | board green |
| 17:03 | four Orions and one Vega together | 0/4, 1/1 |
| 17:53 | Trial QA | passed at 18:14 |
| 18:19 | submitted | accepted at 18:21 |

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 6 | 2 | the wording gate on the first text; then "can stay as they are", which leaves the result open |
| Solution Quality | 8 | 4 | the reference did what the text excluded; `seqgen`, a late error and slow `IFS`; memory and what counts as a URL; memory with many files |
| Test Quality | 6 | 4 | rows for `nest` and `reshape`; leftover separators; odd names and `NR` after `rank` without the flag; separator variables |
| Verify Solution, Verify Tests, Verify Flakiness, Reward Hacking | all passed | 0 | two flaky base directories were found under load and taken out before they could cost a run |
| Scope Gate | 3 paid | 0 | the standing note about newer commits upstream |
| Trial QA | 2 | 1 | above |

**One exclusion went round three checks.** "I don't want this to apply to URLs, the REPL, or `mlr script`" stood beside a reference that handled all three, and Solution Quality blocked. "Can stay as they are" was refused by Task Prompt Quality as undefined. "Should keep rejecting both", with a reference that does and a test that shows it, passed everything. Then Trial QA found that the flag in front of `repl` was still taken. Write an exclusion as what the program does, and make the reference do it, from the first day.

**A repair is new code.** The reader for each file, written for one Trial QA finding, caused the last Solution Quality fail. The context kept in `reshape`, written for a reviewer's finding, caused another. Run the cost check and the comparison again after every repair, and not only the tests.

**The length warning was wrong.** The prechecks predicted 198K tokens on the placeholders. Thirteen runs took 287K to 447K.

**Two mistakes of our own scripts.** A push was refused because the prompt had 405 words. The script read the exit code of `tail`, went on, and printed "fresh pass kept" seven times for the old files. And a list in the judge was named like another list in it, so one comparison ran nonsense for an hour and still reported "0 differ" most of the time. Stop on the push itself, and print the hash that a verdict is about.

## Sourcing

"One setting for the run becomes one for each input" is a good ask. The user's story is one line (`mlr --iauto cat sales.csv stock.yaml`), and the untouched program judges everything: one input at a time with the explicit setting. The work is spread by itself over parsing, readers, defaults, joins, output and in-place mode. The hard part is not the number of places. It is whatever keeps items and lets them go later, because the old program never had to remember where an item came from. Count those places in the pin before you offer the issue: two to six of them make a separator that the prompt never has to mention. The owner had a public plan for the feature. Nobody had built it, and neither the dedupe nor the Scope Gate objected.
