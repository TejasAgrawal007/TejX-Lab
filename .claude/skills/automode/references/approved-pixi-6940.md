# pixi #6940 — build a source package with what its environment receives

Accepted as final on 30 December 2026 at 07:43 UTC, 60 and a half hours after the draft was created. The last Trial QA round had no finding of any kind, at Orion 0/5 and Vega 2/3. [Issue](https://github.com/prefix-dev/pixi/issues/6940) · [Submission](https://shipd.ai/quests/olympus/challenges/kh77yjvg1xtmsaw4b5eacf8j2d8mwzt2) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/9ad9038dcf3be05f72cb253fcf49ea4b6f532e4b/pixi-6940/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/9ad9038dcf3be05f72cb253fcf49ea4b6f532e4b/pixi-6940/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/9ad9038dcf3be05f72cb253fcf49ea4b6f532e4b/pixi-6940/deliverables/test.patch) · [Recipe](../../author/references/pixi.md)

The ask: a library in the workspace is compiled once with the newest compiler and installed into three environments, two of which hold the older one. Each environment should get a build made with the versions and builds that it receives itself. The prompt has 396 words, the reference 572 changed lines in 9 files, and there are 34 tests in 1,025 lines beside a runner of 161. The Orions took 436K to 540K tokens, the Vegas 855K to 1,092K.

**It cost about 600 tokens at list prices, and about 250 of them were avoidable.** Agent runs took about 230, two Reval rounds 76, three Trial QA rounds 80, and checks about 210. Three things cost the most: a rule that the prompt did not name although a check had just found it in our own reference, a kind of input that no script of ours could write, and six hours on a time limit whose cause stood in the build log.

## Do this next time

1. **What a check finds wrong in your own reference goes into the prompt before the first agent runs.** Solution Quality failed the reference around 05:00 because it took the build variant of the wrong compiler. It was repaired and got a test, and the prompt stayed silent about variants. Then seven of seven runs failed that test, 104 tokens and eight hours. One sentence that names variants, and two half sentences for the other two misses, gave 9 of 9 on all three. What the author misses after a day in the code, every solver misses.
2. **List everything the input format can say, and let a script write all of it, before the first cohort.** Both failed Trial QA rounds were one missing word in such a list. The first: a compiler whose run export names *another* package. The second: a range with `when = "__win"`. Our random workspaces had neither, so 320 of them came out clean and said nothing about either. Go through the schema of the manifest key by key.
3. **Keep the deciding cases as a table that runs in a minute.** [`cases.py`](../../author/references/pixi-build-harness/cases.py) was written after the approval, with the answers known: 15 small workspaces, one letter for each solution. It shows a fault in all six Orions and in the Vega that Trial QA struck, and none in the reference or in the two verified Vegas.
4. **In Rust, read which packages the grader compiles before you change anything.** Two of eight graded runs ran out of time. The first guess was slow disks, and three uploads were built on it. The log of one run at the pin, with nothing changed, showed 80 packages being compiled again: [the cause and the numbers](#the-time-limit-of-rust).
5. **Let the script hold what the recipe says.** Two faults here stood in the pixi recipe already: macros without the full path, for the third time on a pixi draft, and a test target that a new struct field breaks. `twobytwo` now refuses the first. Read section 2 of the recipe with the finished `test.sh` open.

## What decided the grades

| Rule | Orion | Vega | In the final text |
| --- | --- | --- | --- |
| with both compilers under `[workspace.build-variants]`, the variant of the environment's compiler | 0 of 4, then 6 of 6 | 0 of 3, then 3 of 3 | named since the second text |
| a host compiler pinned to the build compiler follows as well | all | 1 of 3, then 3 of 3 | named since the second text |
| a version that another build requirement rules out stays, for that package only | 2 of 4, then 6 of 6 | 0 of 3, then 3 of 3 | named since the second text |
| **the compiler's run export pins a package that the library does not list** | **1 of 6** | 6 of 6 | "via the run exports of the compiler itself", and versions "pulled in as dependencies of other packages" |
| **a library on a library, under a compiler that pins itself and its runtime** | **1 of 6** | 6 of 6 | the same, and "the identical compilation of those libraries" |
| a range that only counts on Windows does not limit a build on Linux | 5 of 6 | 5 of 6 | not named. "the package's own range for compiling" |

The first three rows count the graded runs of both texts. The others count the final text for Orion, and both texts for Vega. No Orion got both rows in bold right.

**The separator is what a provisional answer leaves behind.** To find the environment's compiler, a solution first solves with the default, compiler 2. That answer brings requirements with it: the run exports of compiler 2. All of them have to go before the real solve. Five of six Orions kept a `runtime >=2` that nobody had listed, and the environment with the older runtime could not be solved. Three of them have the same line: a derived requirement goes only `if compiled.contains_key(&name)`, that is, when its package is in the table at hand. All six Vegas got it right. It is the habit of [pixi #4569](approved-pixi-4569.md#what-decided-the-grades) again: Orion restores and cleans by looking up the names it has.

**Trial QA found it fair** in three rounds. A sentence of the prompt covers it, the reference installs the workspace, and the grader rebuilt each solution and saw the same conflict.

**Trial QA named the first rule. Random workspaces found the second,** in an Orion that had passed everything here and had no official grade. Compare such a run before you count on it.

## The hint that worked, and the forecast that did not

The first cohort read Orion 0/4, Vega 0/3 on the first text. Three facts were added, for exactly what the Vegas had missed. All nine later runs got all three right.

The forecast for Orion was "one in ten", made by reading the seven old patches as if the hinted rules were solved. Then three of the next four graded Orions passed every test. Naming variants had also made them careful about the variant of a library, which three of four had missed before. **An old patch shows what was missed. It does not show what a new text changes besides.** Keep a rule in hand that the new text does not name, or expect Orion to pass.

## The time limit of Rust

`test.sh` stops itself at 570 seconds, and `base` ran out in 2 of 8 graded runs, which also failed the row "No environment blockers". Two causes, and only one can be removed:

| Where | What happens | `base` |
| --- | --- | --- |
| Shipd's ordinary sandbox (Verify Tests, Verify Flakiness) | it sets `SOURCE_DATE_EPOCH`. The build scripts of ring, aws-lc-sys, zstd-sys, bzip2-sys and libdbus-sys watch that variable, so cargo compiles them and everything above them again, with nothing changed | 192 s |
| the same, with the variable in the `unset` line of `test.sh` | cargo uses the image's build | **13 s** |
| the grader (Verify Solution, every agent run) | it points `CARGO_HOME` at its own clean copy of the registry, and cargo compiles all 1,122 packages again. This is a guard against tampering. Leave it alone; a `test.sh` that names the variable is refused | 230 s |
| the grader, with one `cargo test` in place of two | two calls choose features differently and compile 1,416 units, one call 1,122 | 206 s |

Over the 16 re-graded runs `base` then took 152 to 288 seconds and `new` 8 to 30. No run timed out again.

**How to see it in one step:** print the lines with `Compiling` from a run at the pin with nothing changed. `cargo test --no-run -v` with `SOURCE_DATE_EPOCH` set says "the env variable SOURCE_DATE_EPOCH changed" on any machine. **Read the seconds from Verify Solution,** because Verify Tests runs in the other sandbox. `test.sh` prints them in its last line, and the logs of all runs carry it.

**What was tried on the wrong theory:** reading the libraries into memory first (no effect, twice), and moving the slow half of `base` out. Test Quality refused the second, rightly: a solution could then have broken existing behaviour unseen.

## From draft to accepted

| When (UTC) | What | Result |
| --- | --- | --- |
| 27 Dec 19:04 | draft, placeholders, dedupe, Scope Gate | pass |
| 19:26 to 20:02 | reference, 16 tests, random workspaces, 11 wrong designs | first real upload |
| 28 Dec 03:28 | the prompt, reworded with Phrasly | Task Prompt Quality passed on the second roll |
| 04:40 | the one approved Orion | stopped by Shipd after three minutes, not charged, and not started again |
| 05:00 to 08:16 | one failed Solution Quality, two failed Test Quality runs | 7 of 7, 30 tests |
| 10:34 to 13:41 | four Orions, three Vegas | **0/4 and 0/3** |
| 13:52 to 16:23 | three facts in the prompt, one failed Test Quality | 7 of 7, 31 tests |
| 16:37 to 20:36 | six Orions, two of them without a grade | 3 of 4 passed the tests |
| overnight | Trial QA round 1 | all three passes struck: the export of another package |
| 29 Dec 09:48 to 11:54 | three Vegas | 3/3 |
| 10:00 to 18:26 | two more tests, then the time limit | 33 tests |
| 19:51 | Reval of 8 runs | Orion 0/5, Vega 3/3, no timeout |
| 20:11 to 21:26 | Trial QA round 2 | failed: one Vega pass struck, the range for Windows |
| 21:38 to 22:53 | one more test, and the checks | 7 of 7, 34 tests |
| 30 Dec 06:30 to 07:13 | Reval of 8 runs, Trial QA round 3 | as forecast, then passed with no finding |

**From the failed second round to a board that was ready again took 87 minutes.** The test took twelve, because the finding named the exact manifest and every solution was kept as a built program: replace the program that the tests start, and all 34 tests grade a saved solution in seconds, with no build ([how](../../author/references/pixi.md#what-a-package-is-built-with)).

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 3 | 1 | the wording gate, in 3 seconds. The later text with three more facts passed on its first roll |
| Verify Solution | about 18 | 2 | macros without the full path; a `test.sh` that named `CARGO_HOME` to measure it |
| Solution Quality | 3 | 1 | the reference took the variant of the wrong compiler |
| Test Quality | about 9 | 4 | a host-only dependency and a strong run export; a version ruled out by another requirement; an exact pin written as a constraint; the shortened `base` |
| Reward Hacking | 5 | 0 | |
| Scope Gate | about 6 | 0 | one Medium note each time: a maintainer once preferred opt-in |
| Trial QA | 3 | 2 | above |

**A test that luck can pass is not a test.** The solver breaks ties between two equal variants at random. One wrong solution passed the variant test 1 time in 12, and one Orion passed another on Shipd that it fails 12 of 12 times here. Ten environments in place of six ended it. Run each wrong design a dozen times when anything in the path chooses at random.

**Two gates at once lie.** 27 of 34 tests read red in a green pass, because an earlier gate that had lost its parent was still linking in the same build folder. `twobytwo` now holds a lock for the workspace.

**What stayed open:** the reference is weaker than both verified Vegas. In 200 random workspaces it refuses 12 that Vega #1 installs, and builds a library with the wrong version in 3. Trial QA never raised it, no test asserts it, and it stood in the handoff. Changing the solution would have cost a new Solution Quality run.

## Sourcing

"Made once, and used by several that differ" is a good ask. The user sees one thing shared that should not be, and the judge needs no expected values: the backend writes into each package what it was built with, and that must equal what the environment holds. The walk is long because the answer depends on itself: what the environment receives depends on the package, and the package has to be built from what the environment receives. Orion needed 436K or more in every run. Look for a first answer that has to be thrown away before the second one, and hand over the list of everything that the input format can say.
