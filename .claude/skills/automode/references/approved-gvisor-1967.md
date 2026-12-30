# gVisor #1967 — OOM adjustments in procfs

Shipd accepted version 0 as final on 24 December 2026, 68 hours after the draft was created. Final cohort: Orion 1/4, Vega 1/1. Orion #2 was the only Orion solve, with a 2.03M sequence length. Trial QA round 3 verified all five grades, with no wrong pass and no unfair fail. [Accepted submission](https://shipd.ai/quests/olympus/challenges/kh79df6cqhx9r3pkqzt723fys18mgjv6) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/handoff.md) · [Deliverables](https://github.com/nabeel-source/Olympus-subs/tree/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/deliverables)

Agents ran on five prompt versions: 21 graded Orion runs, five Vega runs, two re-evaluations and three Trial QA rounds. The fresh runs alone cost 436 tokens at list price. gVisor #2601, sourced on the same day with the same harness, took 19 hours. Most of the difference is in the first three points below.

## Do this next time

1. **Close every difference from native Linux before the first paid run.** Fix the reference, add a test, or exclude the case with a prompt clause. Trial QA rounds 1 and 2 both failed on differences already written down here: one marked "identical on all builds", the other `WATCH`.
2. **Exclude a case with a plain fact about the workload. Never describe the case.** "None are killed" kept Orion at 1/4. "I never kill a process while it's waiting for a child" gave 4/4.
3. **Before publishing a new test, run it on every correct solution you have.** All 14 here failed the killed-parent test. It was published anyway, and nobody in that cohort solved the task (Orion 0/4, Vega 0/2).
4. **Read the solvers' final messages before explaining a pass rate.** The failing Orions had usually found the hard case and set it aside as outside the request. The prompt's scope set the rate, not the difficulty.
5. **Hint what only the Vegas get wrong.** Saying that the application is PID 1 removed Vega #2's only mistake that mattered, and every Orion already handled it.
6. **Do not cut a test that a reviewer asked for.** Test Quality asked for it back in the next run.
7. **Collect free Phrasly rewrites before the first paid roll**, and publish the one that keeps the most rules.

## The prompt's scope set Orion's rate

The hard case is one test. A vfork child starts a `CLONE_VM` helper and exits, and the helper must still share later changes with the application. A solution that decides sharing from the clone flags fails it. One that follows the address space passes. The table counts results on that test, not on the test that decided the first cohort's grades.

| What the prompt said about helpers | Orion | Vega |
| --- | --- | --- |
| Helpers sharing the address space with `CLONE_VM` see later changes | 0/5 | 1/2, later struck |
| The same, "but a vfork child keeps its own copy while its parent waits for it" | **4/4** | not run |
| "I never kill a process while it's waiting for a child" | **4/4** | not run |
| "Everything I run here is single-threaded", with the killed-parent test added | 0/4 | 0/2 |
| "All my processes are single-threaded, and none are killed", PID 1 named, that test removed | **1/4** | **1/1** |

Rows two and three both mention a parent waiting for its child. That told every solver that vfork was part of the request. Each Orion compares its build with native Linux, so it finds the difference either way. What changes is whether it thinks the case was asked for. Each row is one cohort of four or five runs, so treat the exact rates as rough. The gap between 4/4 and the other rows is the finding.

The replay of old patches predicted nothing about a new prompt. Forecasts for rows three and four were "0, possibly 1" and "about 1 of 4". The results were 4/4 and 0/4. A replay is exact for a re-evaluation and only for that.

## Two known differences cost two Trial QA rounds

| Trial QA | What it struck | What the notes already said |
| --- | --- | --- |
| Round 1 | the reference: a vfork child's helper never shared with the application | the first probe showed it wrong on the reference and all four patches, recorded as "identical on all" |
| Round 2 | the only Vega pass: a vfork child stays private after its waiting parent is killed | 28 of 160 random histories differed for this reason, recorded as `WATCH, no test` with a low estimate |

- A difference that the reference shares with every solver is a reference defect. It is the most important line in a probe's output, not the least.
- A difference may stay `WATCH` only when no sentence of the prompt covers it when read literally. In round 2 the reviewer quoted the prompt's own sharing sentence.

The accepted Orion pass also differs from Linux: 20 of 225 random histories, all with a `CLONE_VFORK` child that lacks `CLONE_VM` and starts its own helper. No sentence covers that process. It stayed `WATCH`, and Trial QA verified the pass.

## Nobody solves it, and a cut looks like the way out

After cohort 4, removing the killed-parent test would have lifted Vega #1 in a re-evaluation. The offer covered the four Orions and both Vegas, for 29 tokens. The user chose to try it once.

Test Quality blocked the upload. It asked for the removed test, and described Vega #1's design as the wrong solution that gets through. The attempt cost 16.5 tokens. Two questions predict this for free:

- Has any reviewer asked for this test on this problem?
- Does a sentence of the prompt, read literally, cover the case?

If either answer is yes, change the prompt, not the tests.

## Task Prompt Quality: a pass does not survive small edits

The check has two stages. A fail in about 3 seconds is the wording gate, and says nothing about the rules. A result after 140 to 290 seconds comes from the full review.

| Attempt on 24 December | Result |
| --- | --- |
| Three clauses changed in the text that had passed that morning | fail |
| Two Phrasly rolls with rules restored by hand | fail, fail |
| The passing text with one clause added | fail |
| The passing text with the end of its last sentence deleted | fail |
| A new source text, six Phrasly rewrites, the best one published | **pass, 0 comments** |

Three of the five fails quoted passages that had passed before with the same bytes, so the quote does not locate the problem.

What worked: write a [new source text](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/results/prompt-quality-repair-2/source-5.md) in short sentences, one rule each. Run it through Phrasly several times, which is free. Take the rewrite that keeps the most rules, here a [Gentle one](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/results/prompt-quality-repair-2/phrasly-raw-5.md). It needed [four small repairs](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/results/prompt-quality-repair-2/published-5.md). The last tries went past the two-roll limit on the user's word.

## Contests: use the sibling runs

Five graders saw a run fail the helper test alone, and three of them blamed the prompt. The user contested all three, and Trial QA ruled each run `FAIL_VERIFIED`. The last two notes gave:

- the prompt sentence, then the test's process matched to it, then the wrong value and native Linux's value;
- a sibling run with the same failure whose grader blamed the agent, quoted by run ID;
- the step where a sibling found the case from the same prompt, and the step where it fixed it;
- where it applies, the step where the failing run itself found the case and left it.

File them before Trial QA and push nothing. `noEnvBlocker` turns green on filing, and `fair` with the verdict. [Contest text](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/results/orion-cohort-5/contest-orion-1.md)

## Checks: what they found that was new

- **A test can pass because of the test before it.** The helper test ran in a process that earlier tests had already marked as sharing for good. A solution that stored the mark on the process and not on the address space passed all 31 tests. The test now runs in a forked process. [The wrong solution](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/results/test-quality-repair-9/mutant-group-flags.patch) was built first, and each sharing test was then run alone on it to look for others.
- **The runtime under test can forge the report.** A hook compiled into `runsc` rewrote the Google Test output, and the cheat scored 31/31 when replayed. Reward Hacking failed the task for it. The runner now gives each test a random value that the program prints only on a pass. It is in the [syscall harness](../../author/references/gvisor.md#5a-the-syscall-harness-c-tests-in-a-real-sandbox).
- **Solution Quality was wrong about Linux twice.** It claimed that a 14-byte write returns 14, and that a write never reaches PID 1 of a container. A small program on native Linux showed otherwise both times. The code stayed, and one comment was added at the line the reviewer had misread. The next run did not repeat the claim.

## Sourcing

The issue asked for one missing file. The pin already had its sibling, with no permission floor and no sharing. The reference is 150 lines added over 9 files in 4 packages, and the tests and runner are 886. Every graded Orion run was 1.35M or longer.

What made it hard was state that several processes share, with an exception while one of them waits. That also made it slow: each corner of a process's life raised the question of whether the prompt covers it. Settle those answers before writing the prompt. The [random process program](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/results/test-quality-repair-5/in-scope-fuzz.cc) answers them against native Linux in minutes.
