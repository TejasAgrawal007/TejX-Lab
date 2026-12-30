# Prefect #18715 — share one global concurrency limit between deployments (`global_concurrency_limit_id` in `prefect.yaml`)

Submitted on 28 December 2026 at 20:26 UTC and accepted at 20:39, 100 hours after the first placeholder check. The last Trial QA round had no finding of any kind, at Orion 0/5 and Vega 1/4. [Submission](https://shipd.ai/quests/olympus/challenges/kh7cf41gym2xdsxp8h9e7wxpr18mpq35) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/c6ac7a72c6735553881b24cb42ad15a0034bab81/prefect-18715/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/c6ac7a72c6735553881b24cb42ad15a0034bab81/prefect-18715/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/c6ac7a72c6735553881b24cb42ad15a0034bab81/prefect-18715/deliverables/test.patch) · [Recipe](../../author/references/prefect.md)

The ask: a key in `prefect.yaml` attaches a deployment to a limit that others use too, and no deployment may change the limit, or its slots, for the others. The prompt has 393 words, the reference 603 changed lines in 18 files, and there are 171 tests in 1,306 lines beside a runner of 202. The Orions took 458K to 565K tokens in the final cohort and 396K at the least in any.

**It is a slow and expensive approval: about 1,300 tokens at list prices, against 205 for pixi #4569.** 36 agent runs cost 620 of them, 52 runs of the four judged checks about 430, and four Trial QA rounds 115. The key itself is an afternoon's work. The rest went into one sentence, "each run gives its slot back once, to the limit it took it from". That sentence covers a table of about 2,600 cells, and paid checks found the table's cells one at a time for three days.

## Do this next time

1. **Write the whole table before the first upload.** Something is held (a slot, a lease, a lock, a session), so list the states that hold it, the ways it is lost, the changes that can happen meanwhile, a restart, and the ways it ends. Generate every combination. The judge needs no expected values: the count afterwards equals the count before. Six of the 12 failed Test Quality runs named a cell of this table, and four more a cell of its smaller twin, the life of a deployment's own limit. The grid and the tests from it took under an hour, on the fourth day. No later paid check found a slot case that it had missed. It is now [`slot_grid.py`](../../author/references/prefect-server-harness/slot_grid.py).
2. **A gap in the first days' notes is a failed check with a later date.** Three stood there as "the pin does the same" or "not promised". The slot of a lost lease came back as a failed Solution Quality and then as a strike on five passes. The leftover own limit came back as two failed Test Quality runs. The own limits of a deleted flow came back as a blocking finding in the last Trial QA but one. For each line choose on the first day: a test, or a clause in the prompt.
3. **Start no agents on a board with a known gap.** On 27 December eight runs (144 tokens) and a Trial QA round (30) went out while the lost lease stood in the notes. All five passes were struck.
4. **Compare the reference with every saved solution, also in what is left behind.** All nine solutions of the last cohort deleted the limits of a deleted flow, and only the reference did not. A difference in which the reference stands alone is a bug in the reference until proved otherwise.
5. **Time the suite before each upload.** Test Quality asked for cells, 157 cases became 474, and Verify Solution stopped the run at 25 minutes. The same coverage then went into 163 cases ([below](#the-suite-that-was-too-slow)).

## What decided the grades

| Rule | Orion, 27 Dec | Vega, 27 Dec | Orion, final | Vega, final | In the final text |
| --- | --- | --- | --- | --- | --- |
| a deployment may name its own limit by ID | 3 of 4 | 4 of 4 | **0 of 5** | 3 of 4 | only "I don't want limits ... attached to another deployment's limits" |
| a run waiting to retry keeps its slot | 4 of 4 | 0 of 4 | 5 of 5 | **1 of 4** | stated |
| a slot goes back after a server restart | 0 of 4 | 1 of 4 | 5 of 5 | 4 of 4, apart from the row above | stated since 27 Dec |
| an own limit that an older server left behind goes with its deployment | 2 of 4 | 4 of 4 | 5 of 5 | 4 of 4 | "it is removed when the Deployment is removed". That one can be left behind follows only from "A number of our Deployments have one set via the API" |

**The separator is an exclusion that solvers turn into a refusal.** The prompt leaves out "another deployment's limits". Every final Orion wrote a validator that refuses any limit called `deployment:<uuid>`, the deployment's own included. Unmodified Prefect accepts that ID (PATCH 204, POST 200), so the refusal breaks something that works today. Six of the last nine Orions did it and none of the last eight Vegas, and three of the four that were probed had no other fault. [Nushell #16358](approved-nushell-16358.md#what-decided-the-grades) had the same pattern, an exception built too wide.

**A free local step found that test, not a paid check.** The [Test Quality pre-mortem](workflows/README.md#test-quality-premortemjs) proposed it in its first round, after three days. Run that before the first cohort.

**What did not separate for long:** a rule that was left out on purpose. The restart held all four Orions while the prompt was silent about it, Trial QA struck the passes for it, and once a sentence named it every solver had it right.

**What stayed open and was not raised:** a run that starts while no limit applies, and goes straight to Running without Pending, later frees another run's slot in Vega 3, the only pass. The shadow panel found it, six of six votes called it real, and the user was told before Trial QA. The old grids had no such starting state. The new one has, and it shows the fault in 46 seconds. Put the clause that leaves such runs out into the prompt on the first day.

## From the first text to the pass

| Prompt | Orion | Vega | What it taught |
| --- | --- | --- | --- |
| first text, 24 Dec | 3 of 4 | | Trial QA passed at 3 of 4: too easy for Orion |
| the same, more tests | 0 of 4 on re-evaluation | 0 of 2 | neither Vega records which limit a run took its slot from |
| E1, states the slot rule | 0 of 4 | 0 of 1 | "a run that took no slot frees none" made all five drop a fallback that existing tests need |
| E3, existing tests stay | 0 of 4 | 0 of 4 | all four Vegas record where a slot came from, and do not clear the record when it goes back |
| E5, says when a slot has already gone back | 2 of 4, struck | 3 of 4, struck | lost lease, expired lease without a move, a new argument in the middle of a signature |
| E11, final | 0 of 5 | 1 of 4 | |

Each hint moved Vega's failure one step further into the same table. With the table on paper, E11 could have been the first text.

**The last Trial QA fail cost no run.** It verified all eight grades and blocked on the reference and on a test helper. Tests and solution alone were uploaded, so the prompt stayed, the Reval offer stayed (9 runs, 43 tokens), and the replay had predicted every grade. From that fail to accepted took under seven hours. A crashed Orion, refunded and not counted before, was graded in the same Reval as the fifth.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 14 | 7 | three for how the text reads, four for content |
| Verify Solution | 21 | 1 | the 25 minute limit |
| Solution Quality | 11 | 2 | both true: a slot freed on the wrong limit, and freed twice |
| Test Quality | 19 | 12 | six cells of the table, four on own limits, a bare redeploy, positional arguments |
| Reward Hacking | 8 | 0 | |
| Trial QA | 4 | 2 | five wrong passes; then the reference and `expire_lease` |

**A scope block is answered in the goal sentence.** Task Prompt Quality called the slot rule and the undeleted shared limit two server fixes "a maintainer would review on their own", three hours after it had passed the same rules. No rule was changed. The first sentence now ends "without one Deployment affecting the limit, or its slots, for the others", and it passed.

**"Existing tests should pass unedited" was false.** The repository has strict xfail tests that need the old faults. "Except known xfails" repaired it.

**A helper may only do what every design can see.** `expire_lease` aged the record in the lease store. Orion 2 keeps the deadline in SQL as well, so its lease had not expired, and it failed 16 tests for a correct design. The evaluator and Trial QA both named it. Moving the clock by two hours works for every design.

## The suite that was too slow

"Certification ran out of time: ... Both modes of `./test.sh`, including any build they do, must finish within that limit", 25 minutes. Each case paid 1.5 seconds of fixtures and three command line deploys. Now one run in every state sits on the same deployment, the deployment moves once, and the runs end one after the other with the count checked after each. 474 cases in about 27 minutes became 163 in under nine, and all 16 planted bugs were still caught. Verify Flakiness repeats the suite and took 95 to 150 minutes in every version, the short one too, so plan for it.

## Sourcing

"Let several things point at one shared thing" is short to ask and long to walk, and the shared thing was never built for it. Here that gave Orion 396K or more in all 21 runs. What the offer did not say is that the shared thing is *counted at run time*, and that every state of a run is then in scope. Offer such an issue with the list of states in it, and with the exclusions that keep the table small.
