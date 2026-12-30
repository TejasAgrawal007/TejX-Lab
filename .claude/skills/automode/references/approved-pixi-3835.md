# pixi #3835 — variables for tasks (`[vars]` in `pixi.toml`, `pixi run --var name=value`)

Accepted as final on 29 December 2026 at 21:49 UTC, 29 and a half hours after the draft was created. The last Trial QA round had no finding of any kind, at Orion 0/4 and Vega 3/4. [Issue](https://github.com/prefix-dev/pixi/issues/3835) · [Submission](https://shipd.ai/quests/olympus/challenges/kh79jsda1w7whzmmpfx7knjqzd8mzy6c) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/16ddd3a9347673960ee577ad8958cb291ff0ff72/pixi-3835/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/16ddd3a9347673960ee577ad8958cb291ff0ff72/pixi-3835/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/16ddd3a9347673960ee577ad8958cb291ff0ff72/pixi-3835/deliverables/test.patch) · [Recipe](../../author/references/pixi.md)

The ask: a table of names and text values, at the top level and in each feature, that tasks use as `{{ name }}` in the command, `env`, `inputs`, `outputs` and the `args` of an entry. `--var` replaces a value for one run. The prompt has 373 words, the reference 518 changed lines in 29 files (171 of them generated schema), and there are 22 tests and 4 regression tests in 1,101 lines beside a runner of 165. The Orions took 338K to 374K tokens, the passing Vegas 335K to 363K.

**It cost about 620 tokens at list prices, and about 340 of them were avoidable.** About 440 went into 16 agent runs, two Reval rounds and three Trial QA rounds, and about 180 into checks. The board was green six hours after the draft was created. Two missing tests then took until the next evening, and both faults already stood in the notes when Trial QA named them. Without them it would have cost what the other pixi cases did (205 to 275).

## Do this next time

1. **After every repair of the reference, grade the reference from before the repair on the finished tests.** On the first evening a strict reviewer found that the reference accepted `pixi run --var wrong=x` when no task was given. It was corrected, the note says "fixed", and nobody wrote the row. The next morning Trial QA struck three of three Vegas for exactly that. The price: a Trial QA round, a Reval that could not help, four Vegas, four new Orions and the checks for a new prompt, together about 270 tokens. [`repair-check.sh`](../../author/scripts/repair-check.sh) finds it with one build. Tried afterwards on the files of that evening, the old reference passes all 21 tests, and on the final tests it fails.
2. **Review a pass before Trial QA starts, and let one difference be enough.** Before the second round the comparison had already shown that the passing Vega ran a cached task again without need. The output was right, two reviewers and the author gave it 10 to 20 percent, and it was the one blocking finding. The test took minutes to write. Trial QA was already running when the review ended, so tell the user together with the pass that the review comes first.
3. **Compare what each program does with stored results before the first upload.** [`cache.py`](../../author/references/pixi-task-harness/cache.py) shows 22 cached tasks in 20 seconds, one letter for each run. It shows the row that failed every Orion, the row that struck the Vega, and that two of three blind Opus solutions had the second fault as well, before anything was paid.
4. **Ask the same of every new option: in which ways can this command end without doing its main work?** `pixi run` can list the tasks, print a dry run, skip dependencies or find no task. Nine of nine Claude solvers checked the name only where a task runs.
5. **When all blind solvers miss a row, change the prompt before the first cohort.** Both blind solvers of the first evening had the missing check as well, so the row would have shown 0 of 2 at once.

## What decided the grades

| Rule | Orion | Vega | Blind Opus | Blind Sonnet | In the final text |
| --- | --- | --- | --- | --- | --- |
| a cached task with `{{ pixi.init_cwd }}` in `env` is skipped from another folder, in a file without `[vars]` | **0 of 8** | 8 of 8 | 6 of 6, and 0 of 3 with [the hint](#the-hint-that-made-it-worse) | 1 of 1 | only "if there's no `[vars]` section everything should work as normal" |
| the same beside a `[vars]` table that the task does not use | 0 of 8 | **7 of 8** | 1 of 3 | 1 of 1 | not named |
| a wrong name behind `--var` is an error without a task too | 7 of 8 | **0 of 4, then 4 of 4** | 0 of 4, then 5 of 5 | 0 of 1 | "also without a task" since the second text |
| a value from `--var` that only `env` uses makes a cached task run again | 8 of 8 | 8 of 8 | 3 of 6 | 1 of 1 | not named |
| a dry run prints a command with an unknown name as it stands | 5 of 8 | 8 of 8 | all | 1 of 1 | "it fails like it does today" |

Counted over the graded runs of both texts and the local solvers beside them. Where a blind solver's program was not kept, the count is smaller.

**The separator is a cache key that takes in too much.** Before the change, pixi compared the command, the inputs and the outputs of a cached task, and not `env`. A variable can now change `env` alone, so something has to be added. All eight Orions put the whole rendered `env` of every task into the comparison, most of them with the line `command: task.as_script()?`. The folder from which pixi was started is often in there, so a task that was skipped yesterday runs again, in files that have no variables at all. All eight Vegas added only the entries that use a variable, or added nothing when the file has none. Several wrote the reason into a comment: tasks without variables keep the key they had.

**It came from an Orion that had passed.** The early Orion solved 21 of 21 at 345K, and the task looked too easy. One hour with its solution beside the untouched pixi showed the difference. The row for it runs in `base`, because the pin answers it, and it then failed every Orion. This is the second case after [pixi #4569](approved-pixi-4569.md#what-decided-the-grades) in which an early pass wrote the deciding test.

**Why Trial QA found it fair,** in all three rounds: a general sentence of the prompt covers it, and the untouched program shows the answer in a second.

**The passes that were struck and those that were verified.** The comparison was run on all eight Vegas. The four passes that Trial QA struck had one fault each, and a script shows it. The three that it verified had no difference in the 22 cached tasks, in 17 calls with right and wrong names, and in 100 random files each. What they did have was never raised: other words in the errors, and two of the three refuse a variable called `pixi`, about which the prompt says nothing.

## The hint that made it worse

The second text got two additions: "also without a task", and a task with the comment `# cached, its mode comes from env`. The second one was the user's own hint, kept for the case that nobody solves it. Three blind Opus solvers had the new text before any paid run:

| Text | A wrong name without a task | The folder row |
| --- | --- | --- |
| no additions, five blind solvers | 0 of 5 | 5 of 5 |
| "also without a task", two | 2 of 2 | 2 of 2 |
| both additions, three | 3 of 3 | **0 of 3** |

"Its mode comes from env" reads as "the cache has to follow `env`", which is the mistake of the Orions. The line went out again, and that text passed. The trial took under an hour and no tokens.

## From draft to accepted

| When (UTC) | What | Result |
| --- | --- | --- |
| 28 Dec 16:20 | draft, placeholders, dedupe, Scope Gate | pass. An older text on the same issue is on Shipd, without a working solution |
| 17:16 | reference, tests, 1,300 random files against the pin, two blind solvers | first real upload |
| 17:52 to 18:56 | step 1 of the checks, four rolls of Task Prompt Quality | pass |
| 19:09 | one early Orion, on the user's word | solved, 345K |
| 19:45 to 22:35 | its fault as a regression test, four blind reviewers, one failed Test Quality | 7 of 7 |
| 29 Dec 08:46 | three Orions, and the early one graded again in the same batch | 0/4 |
| 09:31 | three Vegas | 3/3 |
| 10:04 | Trial QA round 1 | failed at 11:00: a wrong name without a task |
| 12:15 | Reval of 7 runs, one new Vega | 0 of 8, as the replay had said |
| 13:04 to 15:27 | "also without a task" in the text, one failed Test Quality | 7 of 7 |
| 17:03 | four Orions and one Vega | 0/4 and 1/1 |
| 17:54 | Trial QA round 2 | failed at 18:42: a task that uses no variable runs again |
| 18:55 to 20:01 | one more test, five checks | 7 of 7 |
| 20:10 | Reval of 5 runs | 0/5, the four Orions kept |
| 20:22 | three Vegas | 3/3 |
| 21:00 | Trial QA round 3 | passed at 21:34, submitted a minute later |

**The first Reval bought nothing.** 34 tokens confirmed 0 of 7 on tests that no saved run passed, and the new prompt then ended those runs. The second one was worth its 24, because the prompt stayed and four Orions worth 64 stayed with it. So settle the prompt first.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 6 | 3 | the wording gate each time, in 3 to 5 seconds |
| Verify Solution | 7 | 1 | macros without the full path, for the second time after pixi #4569. The recipe says so |
| Solution Quality | 3 | 0 | |
| Test Quality | 6 | 2 | an argument against a variable in the `args` of an entry; `--var` without an equals sign and with nothing behind it |
| Reward Hacking | 5 | 0 | |
| Verify Tests, Verify Flakiness | 6 each | 0 | |
| Scope Gate | 6 | 0 | the older text was called "borderline" each time |
| Trial QA | 3 | 2 | above |

**Exact rules in the comments of the code examples, a story in the prose.** The first three texts failed the wording gate. Two of them were Phrasly rewrites with rules put back by hand, and each time the gate quoted a sentence that had been edited by hand. Then every exact rule became a comment in one of the two code examples, which the gate never quoted and Phrasly never gets. The prose carried only the story and was used as Phrasly returned it, in Max mode on the user's word. It passed with no comments. Both later versions changed only lines of those examples and passed on the first roll.

## Sourcing

"The same word stands in many entries, and I change it everywhere and back" is a good ask. The judge is the untouched program on the same file with the values written out, and it can judge random files. The walk is long although the template engine was there already. The difficulty was not in the feature. It was in the store beside it, where a result is kept under a key that has to grow by exactly one thing.

**The advice was not to build it, and that was wrong.** The precheck forecast 199K, below the bar of 256K, and pixi #4287 on the same code had been solved at 204K. The user decided to go on to the first Orion, which took 345K. The local solvers had read 383K and 290K. Trust that measurement over a forecast and over a similar task.
