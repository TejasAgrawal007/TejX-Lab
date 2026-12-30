# pixi #6957 — read a lock file in which git left merge conflicts

Accepted as final on 30 December 2026 at 13:09 UTC, 27 hours and 45 minutes after the draft was created. The last Trial QA round had no blocking finding, at Orion 0/4 and Vega 1/3. [Issue](https://github.com/prefix-dev/pixi/issues/6957) · [Submission](https://shipd.ai/quests/olympus/challenges/kh76pj8wkr0n5tyx7r7d7kzjah8n0j1n) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/76a5f52b73d077c25ffd81f062ad473c7bdb3e7a/pixi-6957/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/76a5f52b73d077c25ffd81f062ad473c7bdb3e7a/pixi-6957/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/76a5f52b73d077c25ffd81f062ad473c7bdb3e7a/pixi-6957/deliverables/test.patch) · [Recipe](../../author/references/pixi.md)

The ask: after a `git merge`, `pixi.lock` holds conflict markers and no pixi command can read it. Every command that updates the lock file should take the file as git left it and keep what both branches had locked, with the higher version where they differ. The prompt has 344 words, the reference 564 changed lines, and there are 21 tests in 506 lines beside a runner of 95. The Orions took 329K to 428K tokens, the Vegas 805K to 830K.

**It cost about 445 tokens at list prices, and about 190 of them were avoidable.** Agent runs took 140, two Reval rounds and one repeated grade 73, three Trial QA rounds 90, and checks about 140. Both failed Trial QA rounds and the failed Solution Quality named things that a table of small merges now shows in ten seconds.

## Do this next time

1. **Whatever one side can add, let it also change, remove and rename.** The tests had a platform, an environment and a package that one branch *added*. Nothing had been *removed* but a package. The reference failed on a removed platform from its first version on, and so did five of seven graded runs. Write the verbs across and the nouns of the file down, and fill every field before the first upload.
2. **Compare the whole result with one that is made anew.** The first suite only asked that the damaged entries could be installed. That sees a wrong checksum and no wrong size or time. One helper that locks the same versions into an empty folder and compares every field of every record ended it.
3. **A generator that has never written a thing says nothing about it.** 680 random projects came out clean on the first day. No package in them had two builds of one version made for different neighbours, which is how real conda packages look, and no branch ever removed a platform. Both came back as paid findings. This is [the second pixi case](approved-pixi-6940.md#do-this-next-time) in which a clean random run hid a missing word.
4. **When the reference starts to do something by itself that the program does elsewhere, copy every setting of that call, and time it with 200 items.** The repair after the second Trial QA round called the solver. It forgot `solve-strategy`, and it solved once for each package: 18.7 seconds. Solution Quality blocked on both.
5. **A second design by the same author is no judge.** Ours asked git for both complete files, passed all tests, and had the same wrong build as the reference.

**Run [`cases.py`](../../author/references/pixi-merge-harness/cases.py) first for anything that git merges.** Written after the approval, with the answers known: 13 small merges in both directions, one letter for each solution. It shows a fault in all four Orions and in both failed Vegas, all three findings of Solution Quality in the reference of that morning, and none in the final reference and the verified Vega.

## What decided the grades

| Rule | Orion | Vega | The reference before the check | In the prompt |
| --- | --- | --- | --- | --- |
| **an entry that nobody marked holds the size or time of another package** | **0 of 4** | 3 of 3 | right | "`pixi.lock` as git left it" |
| **the higher version needs a build that neither branch locked** | **0 of 4** | 2 of 3 | wrong | "the greater would apply", "subject to the constraints of the manifest" |
| a platform that one branch removed | 1 of 4 | 1 of 3 | wrong | "consistent with the manifest" |
| an unmarked entry holds the checksum of another build | 1 of 4 | 3 of 3 | right | "`pixi install` ... to be happy with `pixi.lock` as git left it" |

Counted over the seven graded runs. All Orions got the visible part right: the markers, the higher version, each environment, each platform, `diff3`, `--check`, `--locked` and `--frozen`.

**The separator is damage outside the marks.** Git merges line by line. Two entries of a lock file look alike, so it often takes a size, a time or a checksum from the entry next door, *without* a conflict marker. Every Orion rebuilt both sides from the markers and then trusted each entry it could parse. It looked again, if at all, only where two entries contradicted each other. All Vegas noticed that the text around a conflict cannot be trusted and read such entries again from the channel. The prompt says "as git left it" and nothing more. The user had asked to keep git's behaviour out of the text, and that was right: it is the separator, and Trial QA asked for the test itself and then found it fair twice, because a branch had locked the right record and the channel still has it.

**Two of the four rules were wrong in our own reference.** A check found each one only after agents had run. [Item 79](../../author/SKILL.md#-hard-requirement-the-trial-qa-pre-mortem-wrong-passes-and-unfair-fails) asks to put such a rule into the prompt. Here the prompt had to stay for the Reval, and one Vega had both right without help.

**A right test can cost a pass, and that is for the user to decide.** The removed platform took a second Vega that Trial QA had verified. It was a real fault: 41 of 85 random merges ended in an error. The user was told before the upload that everything would then rest on one Vega, and said "Vega 1 out of 3 is completely fine". Trial QA verified all seven grades.

## The early Orions

| Text | Tokens | Tests passed |
| --- | --- | --- |
| `pixi lock` and `pixi install` only, 311 words | 236,645 | 5 of 14 |
| also `add`, `remove`, `update`, `run`, `list`, and what each does with `--locked` and `--frozen`, 344 words | 400,051 | 15 of 16 |

**Naming every command that reads the file made the walk long enough, with the same feature behind it.** The first Orion had limited itself on purpose to the two commands of the text. The precheck said 195K to 197K for both texts, and no later Orion took less than 329K. The forecast was wrong by more than 130K on two of the last three pixi tasks.

The second one also shows how `sequenceLength` counts: 244K before the agent's context was compacted once, 154K after it, together about 400K. A run that ends before it is compacted reads under 256K.

No local blind solver ran here, because the permission mode of the session refused the script. So the two early Orions were the first measurement of anything.

## From draft to accepted

| When (UTC) | What | Result |
| --- | --- | --- |
| 29 Dec 09:24 | draft, placeholders, dedupe, Scope Gate | pass |
| 10:27 | reference, 14 tests, 680 random projects | first real upload |
| 10:44 to 11:55 | step 1 of the checks | one failed Task Prompt Quality, one flaky base test |
| 12:08 | early Orion | 236K, 5 of 14 |
| 13:10 | the text names more commands, 16 tests | passed on the first roll |
| 13:47 | second early Orion | 400K, 15 of 16 |
| 14:32 to 17:14 | one failed Test Quality (a dry run, Windows line endings), then 18 tests | 7 of 7, two hours lost in a loop written by hand |
| 17:34 | three Orions, the early one graded again | 1/4 |
| 19:53 to 21:34 | Trial QA round 1, on the Orions alone | the only pass struck: size and time of another package |
| 21:34 | three Vegas | 3/3 |
| 30 Dec 06:50 to 07:49 | one more test | 7 of 7, 19 tests |
| 08:12 | Reval of 7 runs | 0/4 and 3/3, as forecast |
| 08:20 to 09:05 | Trial QA round 2 | failed: the build that fits, in the reference and in one Vega |
| 09:32 to 11:57 | the reference repaired twice, two more tests | 7 of 7, 21 tests |
| 12:03 | Reval of 7 runs | 0/4 and 1/3, as forecast |
| 12:14 to 12:53 | Trial QA round 3 | passed, submitted half a minute later |

**Both Reval rounds ran seven saved solutions for 34 tokens, and 124 would have bought them new.** The offer survived two repairs of the *solution* as well as three of the tests, because prompt, Dockerfile and commit stayed byte for byte the same. Each forecast came from a built program of every solution and was right for all 14 grades.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 3 | 1 | the wording gate, in 7 seconds. One Phrasly rewrite in Gentle mode passed |
| Verify Solution | 9 | 1 | carriage returns in the patch. A script had changed four CRLF lines of `docs/workspace/lock_file.md`, and the grader drops the character |
| Verify Flakiness | 6 | 1 | a base test that sets `PIXI_OVERRIDE_PLATFORM` for the whole process |
| Solution Quality | 3 | 1 | the removed platform, `solve-strategy`, a solve for each package |
| Test Quality | 4 | 1 | no test for a dry run, none for Windows line endings |
| Reward Hacking, Verify Tests, Scope Gate | 3, 6, 6 | 0 | |
| Trial QA | 3 | 2 | above |

**A passed Solution Quality is no proof for the parts it did not mention.** The first run passed with four notes. The removed platform was broken in exactly those lines, and the run on the next day blocked on it.

**The checks run without you.** From an upload of new tests to a green board took 53 and 59 minutes, and a new solution adds Solution Quality with 7 to 15. Verify Solution takes 18 to 25 of them, Test Quality 6 to 12, Reward Hacking up to 16. Leave them to [`finish-checks.py`](../scripts/finish-checks.py). The loop written by hand here hid a refusal and stood still for two hours, although the skills had [a worker for this](../SKILL.md#continue-an-authorized-ordinary-qc-sequence). The script adds what that worker leaves out: the upload, Reward Hacking, the prechecks and the Scope Gate.

**What stayed open.** If git took an entry out of the file, nobody can know the version, so no test asks. When one branch renames the platform, which a `[system-requirements]` table does, the other branch's updates on the old name are lost, in the reference and in the verified Vega alike. And Trial QA noted twice, without blocking, that the prompt speaks of what the branches locked and not of what git left. A change of the prompt would have ended the Reval offer.

## Sourcing

"Another program has written into my file, and now nothing can read it" is a good ask. The user can say it in one sentence, real input comes from running that other program, and a clean result made from the same facts is the judge. The task looks like parsing and is about trust: which lines are still what they were. Look for a file that git, a sync tool, an editor or an interrupted run changes behind the back of the program that owns it. Make every input with the real tool, never by hand.
