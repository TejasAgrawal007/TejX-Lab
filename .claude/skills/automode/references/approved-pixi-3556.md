# pixi #3556 — take a conda environment file into the manifest each time it is loaded

Accepted as final on 30 December 2026 at 15:23 UTC, 30 hours and 13 minutes after the draft was created. The last Trial QA round had no finding, at Orion 0/4 and Vega 2/2. [Issue](https://github.com/prefix-dev/pixi/issues/3556) · [Submission](https://shipd.ai/quests/olympus/challenges/kh78339zmdgcq115qpgbqevkpx8n0k0m) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/55a9d1cf576d16eefa877714156eee5040637184/pixi-3556/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/55a9d1cf576d16eefa877714156eee5040637184/pixi-3556/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/55a9d1cf576d16eefa877714156eee5040637184/pixi-3556/deliverables/test.patch) · [Recipe](../../author/references/pixi.md)

The ask: `include = { conda-env = "environment.yml" }` under `[workspace]` or `[feature.<name>]`. Each time pixi loads the workspace, the packages and channels of that file count as if `pixi import` had just written them there. The commands that edit the manifest leave the file alone. The prompt has 309 words, the reference 445 changed lines (84 of them generated schema), and there are 33 tests in 710 lines, beside regression tests and a runner. All twelve Orions took 344K to 479K tokens, the nine Vegas 436K to 552K.

**It cost about 765 tokens at list prices. The last text and tests alone would have cost about 190: one board of checks, the early Orion, six runs and one Trial QA.** Agent runs took 372, two re-evaluations 34, four Trial QA rounds 120, and checks about 240. Three Trial QA rounds failed and struck six passes. [`cases.py`](../../author/references/pixi-include-harness/cases.py), written after the approval with the answers known, shows a fault for each of the six, and for all twelve Orions, in 14 seconds.

## Do this next time

1. **"As it does today" is no excuse for a sentence that you wrote yourself.** The prompt said that `pixi lock --check` passes right after `add`, `remove` and `upgrade`. Our own `upgrade` broke that when pixi.toml listed nothing and the file had changed. It stood in the WATCH table for six hours, with the note that the pin does the same after an edit by hand. Trial QA struck the only pass for it. A row whose sentence can be quoted is a bug of the reference, and it is repaired before the next upload.
2. **What every saved solution gets wrong goes out of the scope at once, as a plain fact.** `NumPy=1` in the file lost its place in `pixi list --explicit` in all 27 solutions, 21 graded runs and six stand-ins. Only the reference had it right. Trial QA found it in round 2, and with that no run of the cohort could pass. "Each package is listed only once, in lower case, and with at most a version and a build" ended it, together with archive URLs in brackets, which 26 of the 27 and the reference took without the check that the pin makes. Compare every build with the judge on **how one line of the input can be written**, and not only on random projects. Our random projects had only lower-case names.
3. **Do not let a hint lead into shared code.** See [the hints](#four-hints-and-one-exclusion). One sentence about channels sent seven of seven runs into the function that every environment shares, and six of them changed workspaces that never asked. Without that sentence none of the next six runs opened the file.
4. **Run each pass against the old program on projects that do not use the feature.** Two of the three failed rounds ended there: channels in a plain workspace, and `pixi upgrade python tool` in a plain `pyproject.toml`. [`plain.py`](../../author/references/pixi-include-harness/plain.py) shows the second one in 11 of 120 random projects.
5. **After every change of the prompt, run the prechecks first.** The example held a URL. `no_urls_in_description` came when all seven quality checks had passed, and about 38 tokens were spent twice.
6. **Have the probes ready before the runs land.** In round 3 Trial QA had started when the report on the weak pass was ready. Local blind reviewers had named its fault in `pyproject.toml` a few minutes after it landed.

## What decided the grades

All 21 graded runs, built again and run on the final tests. There is no single trap. Five ordinary rows are each right in most runs, and none of twelve Orions got all of them right. Three of nine Vegas did.

| Rule | Orion 1 | Orion 2 | Orion 3 | Vega 1 | Vega 2 | Vega 3 | In the prompt |
| --- | --- | --- | --- | --- | --- | --- | --- |
| the file changed and nothing is listed: `upgrade` updates the lock file | 4/4 | 4/4 | 4/4 | 1/4 | 3/3 | 2/2 | since cohort 2 |
| the same with `-f` of a feature that includes nothing | **0/4** | 4/4 | 4/4 | 1/4 | 3/3 | 2/2 | "right after any of them" |
| `upgrade` also updates the installed environment | 4/4 | **1/4** | 3/4 | 1/4 | 3/3 | 2/2 | no |
| a failed `remove` suggests no command that fails too | 3/4 | 2/4 | **2/4** | 3/4 | 2/3 | 2/2 | no |
| `upgrade python tool` in a plain `pyproject.toml` | 4/4 | 4/4 | 3/4 | 4/4 | 3/3 | 2/2 | no |
| **all final tests** | **0/4** | **0/4** | **0/4** | 0/4 | 1/3 | 2/2 | |

**A sentence for Vega moved Orion's fault, and did not remove it.** Without the sentence about "nothing to upgrade", all four Orions refreshed the lock file only when a *selected* feature included a file, so `-f` was wrong in four of four and the install came for free. With the sentence `-f` was right in eight of eight, and four of the eight forgot the install. Look at what the new wording makes them write, not only at whether the old fault goes.

**The tests for the last two rows came from Shipd itself.** Test Quality blocked until `remove` had its row, and Trial QA asked for the install. Local reviewers called both unfair at 20 to 35 percent. Trial QA found both fair.

## Four hints and one exclusion

The first cohort failed on a channel that an environment listed twice: a URL in the workspace, `URL::package` in a feature's file.

| Text | Stand-ins for Vega, final tests of that day | Agents |
| --- | --- | --- |
| nothing | 0 of 3 | 0 of 4 Orions, 1 of 4 Vegas had the rule |
| a fact: our lines start with the URL of our own server | 0 of 2 | |
| "spelled the way `pixi import` writes them" | 0 of 3. They copied how `import` compares | |
| an example with a private URL | 0 of 3, one spelling short | |
| an example with conda-forge by name and by URL | 2 of 3, and 1 of 3 after a change of its wording | **seven of seven had the rule, seven edited `features_ext.rs`, six broke other workspaces** |
| **ruled out: no `channel::package`, each channel is spelled the same way everywhere** | rule gone | **none of six opened that file. Two verified passes** |

- **"The way X does it" sends the solver to X, and it copies X with its faults.** `import` compares channels by spelling.
- **An example is a switch, and it also decides which file is edited.** The example could only be satisfied in the function that all environments share.
- **Three plain facts did in one cohort what four hints had not.** The user had offered to narrow the scope as the worst case. It should have been the first step after the first failed cohort, because the rule was not what the issue is about.

## Stand-ins are good for texts and bad for single rows

Twenty blind solvers with Vega's model chose between the texts for no tokens, and they were right about which text led where. On single rows they were off by a lot: a channel by name and by URL was right in 1 of 11 stand-ins and 4 of 4 real Vegas before the text named it, and the suggestion of `remove` in 2 of 9 against 7 of 9. So a row that all three stand-ins miss is no reason to change the prompt, when real runs have shown otherwise.

## From draft to accepted

| When (UTC) | What | Result |
| --- | --- | --- |
| 29 Dec 09:10 | draft, placeholders, dedupe, Scope Gate | pass |
| 11:53 | early Orion | 371K, 19 of 20 |
| 13:27 to 15:57 | two failed Test Quality runs repaired | 7 of 7, 23 tests |
| 17:03 to 19:53 | three Orions, the early one graded again, four Vegas | 0/4 and 1/4 |
| by 21:40 | Trial QA round 1 | the pass struck, and the reference with it |
| 21:40 to 30 Dec 04:39 | four texts on stand-ins, the reference repaired twice | 7 of 7, 31 tests |
| 06:30 | four Orions, three Vegas | 2/4 and 2/3 |
| by 08:28 | Trial QA round 2 | all four struck |
| 08:29 to 11:43 | the scope narrowed, one failed Test Quality | 7 of 7, 32 tests |
| 11:51 | four Orions, two Vegas | 1/4 and 2/2 |
| 12:55 to 13:31 | Trial QA round 3 | the Orion struck, both Vegas verified |
| 13:46 to 14:29 | two tests, nothing else changed | 7 of 7 |
| 14:31 | re-evaluation of the six runs | 0/4 and 2/2, as forecast |
| about 14:45 to 15:05 | Trial QA round 4 | passed |

**The last repair cost 79 tokens with Trial QA, because the prompt stayed.** A new cohort alone would have been 104. All six grades had been written down from the full graded procedure before the upload.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 8 | 4 | the wording gate each time, within seconds and without a finding on a rule |
| Verify Solution | 9 | 1 | a helper had gone into `toml/channel.rs`, which has unit tests of its own |
| Solution Quality | 4 | 0 | |
| Test Quality | 9 | 4 | each time another cell of a grid: a build string, a name against a URL, an unknown key, `requires-python` |
| Prechecks | 11 | 1 | a URL in the prompt |
| Reward Hacking, Verify Tests, Verify Flakiness, Scope Gate | 5, 6, 6, 6 | 0 | |
| Trial QA | 4 | 3 | above |

**The wording gate: keep the paragraphs that have passed byte for byte, and let only the changed one come from Phrasly,** with its rules put back by hand. That passed two times out of two. A single sentence put into a passed text passed once and failed three times.

**Test Quality passed at 01:55 and failed at 03:06 on the same tests, with one sentence of the prompt reworded.** After every blocking gap, fill the whole grid it belongs to. For `requires-python` that was 48 combinations, right in all 19 saved builds, so the tests cost nobody a pass.

**What stayed open.** `pixi remove python` in a `pyproject.toml` leaves the lock file out of date, in the pin and in the reference. All passes of the last cohort do better. Trial QA saw it in every round and called it old behaviour each time. The other way round, `remove core --platform linux-64 --platform osx-64` is refused by the pin when only one of the two lists `core`. Both verified Vegas now remove it from that one. No test has it, and Trial QA said nothing. The table was finished after the approval, so this was found too late to be a row, and the next task with `remove` should have it in `base`.

## Sourcing

**"There is a command that does it once, and I need it to stay true" is a good ask.** `pixi import` copies the file into the manifest, and from then on both drift apart. The command that exists is the judge: import the file with the untouched program, and compare. The size was right as well, 445 changed lines, and no Orion took less than 344K. The danger is the promise "as if the command had just run", because it covers every corner of that command. Put the exclusions into the first prompt: how a line may be written, what the file may contain, and which commands stay as they are.
