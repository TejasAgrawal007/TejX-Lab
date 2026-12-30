# xonsh #4020 — several commands inside `$( )`

Shipd accepted version 0 on 26 December 2026. Trial QA had passed 29 hours after the draft was created: eight runs reviewed, no wrong pass, no unfair fail, no finding. Final cohort: Orion 0/4, Vega 1/4. The pass is a Vega at 337K, and the shortest Orion run was 300K. [Submission](https://shipd.ai/quests/olympus/challenges/kh7dctx0dvygagfcz5htqhdt2n8ms83q) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/bb45f4ef5729eeab81088dddf964e6f7e2a9eb53/xonsh-4020/handoff.md) · [Deliverables](https://github.com/nabeel-source/Olympus-subs/tree/bb45f4ef5729eeab81088dddf964e6f7e2a9eb53/xonsh-4020/deliverables)

The ask: `$( )` takes several commands joined with `;`, `and`/`&&` or `or`/`||`, "the way I already can when typing them on a line of their own", and returns everything they print. The prompt has 298 words, the reference 233 changed lines in seven files, and there are 35 tests in 340 lines plus a 61-line runner. It is the first accepted case from a small Python repository, and the [xonsh recipe](../../author/references/xonsh.md) has the harness.

**It cost about 625 tokens at list prices: 360 for agent runs and re-evaluations, 90 for three Trial QA rounds and about 175 for checks. The first two steps below would have saved roughly half of that.**

## Do this next time

1. **Ask the judge about every `WATCH` note before the first upload.** The prompt names a judge here, the same line outside the brackets. A trailing `;` stood in the notes from the first day as "the prompt only speaks of joining commands", and one line in the untouched pin would have settled it. It blocked Trial QA and then turned out to be the rule that held Orion. The rule against this was in the skill already and was read past, so it is now [a table to fill in](../../author/SKILL.md#the-watch-table).
2. **When a feature joins things, sweep the joins.** [`seams.py`](../../author/references/xonsh-cli-harness/seams.py) compares 380 ways that two outputs can meet with one command that prints the same text. It takes 15 seconds a build and finds the bug that cost Trial QA round 2.
3. **When you take a test out as unfair, rule its case out in the prompt in the same edit.** The test of `$XONSH_SUBPROC_CMD_RAISE_ERROR` was removed because a docstring said the opposite of the documentation. Without a sentence in the prompt the case stayed in scope, and Trial QA blocked on it.
4. **Read a reviewer's non-blocking note as a gap when it names an input.** An independent reader of the tests had named the trailing `;` two hours before the first cohort, as a note that did not block.
5. **Do not forecast from subagents.** Two of two passed on the hinted prompt, the forecast was 3 of 4, and the platform gave 1 of 4.
6. **Measure a random failure in the pin before writing a test near it.** Three of the four failed Test Quality runs came from one test about a race. See [Checks](#checks).

## What decided the grades

| Rule | Orion | Vega | How it was handled |
| --- | --- | --- | --- |
| a trailing `;`, as in `$(echo a;)` | **0 of 8 right** | 8 of 8 right | tested, not mentioned |
| the text counts as printed, so `$(printf a; echo b)` is one line | 5 of 8 | 6 of 8 | tested, not mentioned |
| a form feed where two commands meet ends a line | 8 of 8 | 6 of 8 | tested after round 2 |
| `$(false && echo a) \|\| b` is rescued outside | 8 of 8 | 6 of 8 | tested, not mentioned |
| names of a class body inside `@(name)` | 8 of 8 | 2 of 4, then 4 of 4 | hinted for the last cohort |
| `$XONSH_SUBPROC_CMD_RAISE_ERROR` | 2 of 4 | 0 of 4 | ruled out for the last cohort |

These are the eight Orion and eight Vega solutions of all cohorts, graded on the final tests. The setting was graded on the version before the last.

**Every Orion tried the case that failed it.** The seven whose steps were read all typed `$(echo a;)` into their own build. They put it in a list of malformed inputs, beside `;;`, `; echo a` and `echo a &&`, got a SyntaxError and went on. None of them mentioned it. All eight Vegas raised it in their own words, 7 to 28 times each, and at least five compared it with a bare line.

- **A solver measures what it suspects, not everything it can.** One line in the shell would have shown the rule. gVisor #13176 taught that Orion gets every measurable rule right. That holds for what the prompt names. It does not hold for a legal form that looks like a mistake.
- **The failed Trial QA made the task.** Without the trailing `;` Orion would have been at 2 of 4 in the first cohort and 3 of 4 in the last. Nushell #13632 went the same way. A gap that Trial QA names is worth testing against the saved Orions before it is worth regretting.

## The hint: exclude, hint, keep quiet

After four Vegas and four Orions without a true pass, one table decided the new prompt:

| Who misses it | What to do | Here |
| --- | --- | --- |
| almost everybody, and the user's story never reaches it | rule it out as a plain fact | "I never turn on `$XONSH_SUBPROC_CMD_RAISE_ERROR`" |
| Vega alone | one sentence that gives the fact and not the danger | "where `name` is a variable from the function or the class body that the `$( )` is in" |
| Orion alone, or both | leave it out, and name it in the handoff as deliberate | the trailing `;`, the joining of text |

All four new Vegas got the class body right. One passed. Two failed a rule that no earlier Vega had missed, so a hint lifts the rule it names and not the rate you compute from it.

## Re-evaluations matched the local replay, 14 of 14

| Round | Forecast from the replay | Platform | What it was worth |
| --- | --- | --- | --- |
| 1, after two added rules, prompt unchanged | 0 of 6 | 0 of 6 | nothing: 29 tokens for a known zero |
| 2, after the form feed test | the verified Vega passes, the other 7 fail | the same | the acceptance |

For round 2 the finding named a wrong pass, and the reviewer had tried the same input on the other pass. All eight patches were replayed first, then the one good pass ran 13 times in the image, three at a time, before the upload. A re-evaluation gives that pass one try. The platform's first try on it stopped with "This run stopped on our side and was not charged", and running it again worked.

**One known difference stays.** When the bytes of one character, or `\r\n`, are split between two commands, the reference and every correct solution decode the halves separately. No sentence covers it and Trial QA did not raise it. It was reported to the user and not tested, because a test would fail the reference.

## Checks

| Check | Runs | Failed | Why |
| --- | --- | --- | --- |
| Test Quality | 8 | 4 | three times one test about a race, then two missing cases |
| Verify Solution | 10 | 2 | test names with a random home path; the race |
| Task Prompt Quality | 3 | 1 | the wording gate, in 3 seconds. The second Light rewrite passed, and two folded clauses later passed first try |
| Solution Quality, Reward Hacking, Verify Tests, Verify Flakiness, Scope Gate | - | 0 | |
| Trial QA | 3 | 2 | two findings, then one |

**A race in the pin.** With `$THREAD_SUBPROCS` on, two threads collect the exit status of a captured command, and the later one reads 0. A failed command then counts as a success, once in 3,435 on a quiet host and up to 9 times in 30 on a loaded grader. Test Quality first asked for a test of a real failing command with default settings, then found the test's allowance of 8 in 30 too strict, since "the task does not ask for that race to be fixed". The form it accepts: **at least one of 30 tries is right**, for each of three chains. Every other test with a failing command turns the threads off. With all exit statuses lost on purpose only that one test fails, and with 60 percent lost everything passes.

**The public history.** Scope Gate found a commit of 2016 in a merged pull request that handled `and`/`or`, 4 of 34 tests, and passed with a Medium note. The search before the build had covered open pull requests, recent numbers and branches. Search the merged history too: `git log --all -G'pattern' -- path`.

**The length forecast.** The precheck warned of 195K to 197K before every cohort. Orion measured 300K to 380K and Vega 296K to 409K. Larger repositories read 700K and more under the same warning, so in a small one buy the early Orion first.

## Sourcing

The issue asks for something that works on a line of its own and fails inside another construct. The program is its own judge, the user's sentence is short, and the work is in the grammar, in when arguments are evaluated, in how a failure travels and in how output is joined. The size asked for was 300 to 500 lines, and 634 came out, 401 of them tests.
