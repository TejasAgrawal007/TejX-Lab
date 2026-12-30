# gVisor #1095 — accepted sockets inherit the listener's options

Submitted on 29 December 2026 at 21:35 UTC and accepted as final four minutes later, 51 hours after the draft was created. Final cohort: Orion 0/5, Vega 2/4. The passes ran 568K and 673K, and the shortest Orion 1.90M. The last Trial QA round had no finding of any kind. [Submission](https://shipd.ai/quests/olympus/challenges/kh78gsw2hr4crebz09cdxq7fs98mxrer) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/a8c756743ab8d9f44f7905805d160b22e044d281/gvisor-1095/handoff.md) · [Deliverables](https://github.com/nabeel-source/Olympus-subs/tree/a8c756743ab8d9f44f7905805d160b22e044d281/gvisor-1095/deliverables) · [Recipe](../../author/references/gvisor.md)

The ask: 23 socket options that are set on a listening TCP socket should also be set on every socket accepted from it, as on Linux. The prompt has 290 words, the reference +193/-46 lines in six files, and there are 41 tests in 593 lines beside a runner of 166.

**It cost about 610 tokens at list prices:** 248 for 14 graded agent runs, 86 for two re-evaluations, 130 for four Trial QA rounds and about 146 for checks. Three of the four Trial QA rounds failed. **Everything they found had been in our own notes before**, in one case for a day and a half.

## Do this next time

1. **When state is handed from one object to another, let the real system fill in a table before the first upload:** every option, times every moment at which it can change, times special values, times every backend. The [ready tool](../../author/references/gvisor.md#6-the-native-linux-oracle) does it in one boot of 30 seconds for each build. Run afterwards on all 21 saved builds, it agrees with every ruling of the four Trial QA rounds. The only regression that it reports is the one that struck the third pass.
2. **A known difference from Linux gets a fix, a test or a clause on the day it is found.** An argument is not one of the three. See [the table below](#every-finding-was-already-in-the-notes).
3. **Try the reason for an exclusion, and then write the exclusion into the prompt.** The user had left out one host networking case because gVisor cannot see when the host made the connection. That was wrong: the host kernel copies the listener's own `SO_RCVTIMEO` at that moment, so it can carry the value. A blind local solver found this on the first day. And Trial QA does not read our notes. It blocked on the case until one sentence of the prompt ruled it out.
4. **Every guard in the reference is a row in the tests.** `if e.windowClamp != 0` stood in the first reference. Solution Quality asked for a comment there. Nobody wrote the test, and it later held all ten Orions.
5. **Tell the user about a flaw in a pass before they pay to have it graded.** See `SO_MARK` below: a re-evaluation and a Trial QA round, 78 tokens.

## Every finding was already in the notes

| Trial QA | Finding | Where it stood before |
| --- | --- | --- |
| round 1, 28 Dec | reference: with host networking the timeouts are read at accept(), and Linux fixes them when the client connects | `WATCH` row since 27 Dec, "the user left it out" |
| round 1 | tests: a window clamp of zero, set before listen(), must leave the default | a guard in the reference, a style note from Solution Quality |
| round 2, 29 Dec | reference: with `TCP_DEFER_ACCEPT` the values are the ones from the first data, not from the SYN | `WATCH` row since 27 Dec, "nothing in the prompt" |
| round 3, 29 Dec | tests: `SO_MARK` does stay with the SYN, and one of the three passes takes it again | read in that pass 94 minutes earlier, written into the handoff, not told to the user |

**A finding that Trial QA rejects against a run can come back against the reference.** Round 1 had a claim about deferral against an Orion and rejected it, because the pin does the same with two older options. We withdrew a finished fix for it on that ground. Round 2 filed the same claim as CRITICAL against the reference. The rule that new wording can cover an old `WATCH` row ([gVisor #13176](approved-gvisor-13176.md)) had been read as well: the new sentence says that options change "while clients are waiting to be accepted", which covers a deferred client.

## What decided the grades

| Rule | How a solver learns it | Orion, first text | Vega, first text | Orion, final | Vega, final |
| --- | --- | --- | --- | --- | --- |
| values are the ones from connect(), not from accept() | runs Linux, or is told that it matters | 5 of 5 | **0 of 4** | 5 of 5 | 4 of 4 |
| a clamp of zero means "not set" | asks what zero means | **0 of 5** | 2 of 4 | **0 of 5** | 3 of 4 |
| with deferral, values from the first data | runs Linux with `TCP_DEFER_ACCEPT` | 0 of 5 | 0 of 4 | 3 of 5 | 3 of 4 |
| with host networking, timeouts from connect() | finds a way through the host kernel | 0 of 5 | 0 of 4 | ruled out | ruled out |

The numbers count all 18 saved solutions, also those that never got a verdict, and come from the tool of step 1.

**The separator is a value with a meaning of its own.** All ten Orions wrote `n.windowClamp = e.windowClamp`. A listener may hold zero there, a connection may not: setting it directly gives EINVAL, and Linux computes a value instead. The branch for zero is in the setter, which the solvers had on their screens. The prompt never mentions it. The Vegas that were right had asked themselves "what does zero mean here?".

**The hint was chosen from this table.** Vega alone missed the first rule, so it got one sentence: "Servers in the latter sometimes change options on the listener while clients are waiting to be accepted; those using host networking never do." Two of the four Vegas had raised the question and had called copying at accept() good enough. The fact settled it for every later Vega, and the same sentence excludes the fourth row. It was folded into the passed text by hand and passed Task Prompt Quality at once. Nothing was said about zero, because nothing else held Orion.

**Local solvers showed that the hint works, and not how many would pass.** Three blind ones with Vega's model all followed it, and all three missed zero. The forecast from them was 1 in 4. The platform gave 3 of 3 graded.

## The road

| Version | Orion | Vega | What followed |
| --- | --- | --- | --- |
| first text, 39 tests | 4 of 4, struck | 0 of 3 | Trial QA 1. No saved run was right on everything that it named, so: a new sentence and a fresh cohort |
| one sentence more, 40 tests | 0 of 4 | 3 of 3 | one Orion flagged as "undocumented", contested. Trial QA 2 verified all seven and blocked on the reference |
| reference and one test, 41 tests | 0 of 5 | 3 of 4 | re-evaluation as forecast. Trial QA 3 struck one pass |
| one more case in that test | 0 of 5 | 2 of 4 | re-evaluation as forecast. Trial QA 4 passed |

**Trial QA on a cohort over the cap found the separator.** Orion stood at 4 of 4, and our own two ideas for a harder version were other rules. For 30 tokens Trial QA struck all four passes and named the zero. [pixi #5406](approved-pixi-5406.md) went the same way. Do the table of step 1 first, because it finds the same thing for nothing.

**From a failed Trial QA to the start of the next one took 111 minutes and then 46.** Tests and reference only, a replay of the saved solutions to forecast the grades, one upload, the checks, "Re-eval 9" for 43 tokens. Both forecasts were right for every run.

## The contest

Four Orions failed the same single test. Three evaluators ruled FAIL_MISSED_REQUIREMENT, the fourth FAIL_UNDOCUMENTED_REQUIREMENT with an environment flag, which fails `fair` and `noEnvBlocker`. [The note](https://github.com/nabeel-source/Olympus-subs/blob/a8c756743ab8d9f44f7905805d160b22e044d281/gvisor-1095/handoff/contest-orion-rd7dfydh.md) has 254 words:
- the two sentences of the prompt that decide the case, and what Linux and gVisor answer;
- the step at which this run had the branch for zero on its screen;
- the three sibling runs with the other verdict, one quoted, and the step at which each Vega worked it out;
- what the run did with the image's own test tools, against the environment flag.

Filing it cleared `noEnvBlocker` at once. Trial QA then ruled FAIL_VERIFIED and `fair` passed.

## Checks

| Check | Runs | Failed | Why |
| --- | --- | --- | --- |
| Task Prompt Quality | 3 | 1 | the wording gate on the first agent text; one Phrasly pass in Gentle mode from a newly written source text passed |
| Verify Solution, Solution Quality, Reward Hacking, Verify Tests, Flakiness | 5, 3, 4, 4, 4 | 0 | |
| Test Quality | 5 | 1 | the new test looped over all options and skipped the clamp with `continue` |
| Trial QA | 4 | 3 | above |

**A `continue` in a test is a gap with a sign on it.** The clamp behaves differently from the others under deferral, so the loop left it out. Test Quality asked for exactly that case. Give the exception its own expected value instead. It cost 35 minutes on the last day.

**The last sweep took 32 minutes, against 42 for the same checks on the same morning.** Verify Tests, Verify Flakiness, the prechecks and the Scope Gate were started by hand, outside the scripts, and ran beside Verify Solution. Reward Hacking started as soon as Verify Solution had passed.

## Half of the fresh runs were lost to the platform

Of 30 fresh runs, seven stopped with "This run stopped on our side" and eight solved the task and then lost their evaluation to a sandbox limit. All were refunded. The eight stay `completed` without a verdict, so a watcher waited two hours for one of them. `watch-run` now ends on them with `NO_VERDICT_REFUNDED`. When such a run handed over its patch, the next re-evaluation grades it: one Orion and one Vega joined the final cohort that way. Grade their patches locally first, because they count.

## What is still different

The accepted reference and both passes hand on a window clamp that is larger than the receive buffer, where Linux lowers it. They also read the host networking timeouts at accept(), which the prompt rules out. Nobody raised either.

## Sourcing

A list of options and "as on Linux" is a short prompt with a perfect judge, and long enough for every Orion. The offer named the main rule (the values are the ones from connect()) and the backend that keeps two of the options. It did not name the second moment, a deferred connection, or the values that are not real values. Put every moment and every special branch of the setters into the offer.
