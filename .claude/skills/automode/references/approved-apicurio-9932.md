# Apicurio Registry #9932: path globs for each GitOps repository

Shipd accepted the challenge on 24 December 2026, 13 minutes after the user submitted it. Trial QA had passed with 0 blocking and 1 non-blocking finding. The final cohort was **Orion 0/4 and Vega 1/2**; the shortest Orion run was 1.28M. [Challenge](https://shipd.ai/quests/olympus/challenges/kh70k18ytykzmz88ankgja3dcd8mktgb) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/c04737064861cb76f4d86d3d54e4fd5250976050/apicurio-9932/handoff.md) · [Final verdicts and Trial QA report](https://github.com/nabeel-source/Olympus-subs/blob/c04737064861cb76f4d86d3d54e4fd5250976050/apicurio-9932/fp/runs/final) · [Issue](https://github.com/Apicurio/apicurio-registry/issues/9932)

The task: each GitOps source repository gets a list of globs that decides which metadata files load. The list can change while the registry runs.

The first version was ready for agent runs 6 hours 15 minutes after the draft was created. The submission came 38 hours after that. Most of that second part was avoidable, and this list is what would have avoided it.

## Do this next time

1. **Compare the libraries a solver will reach for with the prompt, before the first upload.** Every one of the eight Orions used JGit's ignore matcher for the globs, and it breaks one rule of the prompt. Nobody had checked, so the first cohort went 4/4. The comparison takes a minute. The [table](../../author/references/apicurio.md#6-features-that-select-files) is ready for globs.
2. **Close every Solution Quality note about behaviour before buying agent runs, blocking or not.** The first pass said, without blocking, that a filter change should restart the quiet period. It was left alone to save a re-run. Trial QA returned it as CRITICAL a day later and overturned a Vega pass for the same fault.
3. **Run probes against a pass. Reading its diff is not a review.** Two Vega passes were read in full and called genuine. Trial QA overturned both.
4. **Grade through the registry's API and nothing else.** One graded test built `GitManager` by hand. It failed a Vega that passes the final tests, and later Test Quality blocked on it.
5. **When a finding needs a state the user's story never has, rule that state out in the prompt.** One sentence closed two findings and removed two tests.
6. **Start from the [harness](../../author/references/apicurio.md#1-the-harness).** It has the accepted Dockerfile and `test.sh`, and one script that grades any solver patch the way the platform does.

## The route

| When (UTC) | Step | Result |
| --- | --- | --- |
| 22 Dec 18:03 | Draft created | ready for runs at 00:18, after two Task Prompt Quality fails and one Test Quality fail |
| 23 Dec 01:54 | 4 Orion | 4/4, over the cap |
| 07:25 | One test added for `**` inside a name | re-evaluation: Orion 0/4, as the local replay predicted |
| 12:39 | 2 Vega | 0/2, both failed by the harness and not by their code |
| 14:30 | Harness repaired, tests only | re-evaluation at 17:33: Vega 2/2, Orion 0/4, as predicted |
| 18:33 | Trial QA 1 | failed: 4 blocking findings, both Vega passes overturned |
| 24 Dec 06:13 | Prompt scoped, reference fixed | two Test Quality fails, then every check green at 12:50 |
| 12:53 | 4 Orion and 2 Vega | Orion 0/4, Vega 1/2 |
| 14:44 | Trial QA 2 | passed; submitted at 14:47, accepted at 15:00 |

At list prices the graded runs came to about 296 tokens and Trial QA to 60. The last cohort and its Trial QA were 134 of that.

Accepted bytes: prompt `6e79ccd6` (386 words), tests `df322b28` (17 graded cases, 82 existing ones), reference `95e73d25` (14 files, +227/-86), Dockerfile `accfe5c9`, unchanged from #9925. Tests and runner are 506 lines.

## The rule that held Orion at zero

The prompt says: "`*` and `?` stay inside a single folder, but `**` crosses any number of folders, or none at all, so for example `**/card.registry.yaml` would also match a card file at the root of the repo."

JGit is already on the classpath and has a glob matcher, so it is the obvious choice. It follows `.gitignore` rules, where `**` crosses folders only when it is a whole path segment. `payments/**.registry.yaml` therefore misses `payments/eu/card.registry.yaml`. All five failing runs of the final cohort missed only that test, including one Vega that rejected the glob as invalid.

It was found by fuzzing: 186,993 pairs of glob and path, each solver's matcher against a checker written from the prompt. There was one divergence, and all four solvers shared it.

**A split panel was not a no.** Three blind judges put the chance that the test is unfair at 0.38, 0.72 and 0.27. The mean, 0.46, is over the skill's 0.35 line, so the user decided. Five Test Quality runs raised nothing against it, and Trial QA ruled it fair in both rounds. What carried it is that the prompt states the rule without an exception, and two other libraries (`java.nio` and Quarkus's `GlobUtil`) follow it. Solvers' own documentation also said "any number of folders".

The prompt's example does a second job. It names the case where `java.nio` fails, which steers solvers away from that library without mentioning the other rule.

## What Trial QA found the first time

| Finding | Answer |
| --- | --- |
| CRITICAL: the reference identifies a pending change by commit only, so a second filter change does not restart the quiet period | Fixed in the reference. The prompt now says "If I change one again before it has loaded, that should restart the quiet period too" |
| No test for that | `everyFilterChangeRestartsTheQuietPeriod` |
| No test for a branch that disappears while a commit is pending | Ruled out: "Both clones and their branches are always there" |
| No test for a line break in a file name | Ruled out: "our file names have no whitespace" |

**Why the prompt changed and the re-evaluation was given up.** With all four findings tested, none of the eight saved runs passed, so a re-evaluation could only have returned zero. With the two odd states ruled out and the quiet-period rule stated, two of the four saved Vegas passed as they were. The other two missed only the rule that was now written down. The additions are 37 words. Task Prompt Quality passed on the first try, and the paragraph with the glob rules was not touched.

**A first test of the quiet period let a wrong solution through.** It changed the filter twice and then waited, and the time a load takes hid the fault. The final test changes the filter every second until something loads, then checks that at least three seconds passed since the last change. Wrong solutions load after 1.2 seconds.

## Harness faults that failed correct solutions

| Fault | Repair |
| --- | --- |
| `GitManagerStartupTest` mocks `GitOpsConfig`, so a solver's own accessor returned null | First a mock that calls the real method. Test Quality then blocked it, because a solver who injects `Config` into `GitManager` still crashes. It is no longer graded |
| A solver's own test used a helper it had added to `GitTestRepository`. Grading restores that file, so nothing compiled | `test.sh` moves ungraded tests of the feature's packages aside while it compiles, then puts them back |
| Reward Hacking: a JUnit extension registered through `META-INF/services` swallowed every failure | Three controls that must fail. `test.sh` rejects the run unless all three are reported, then drops them |

## Three Test Quality fails, seven gaps

Each fail named gaps that one read of the tests against the prompt would have shown:
- **Round 1:** `*` matching nothing, `?` matching exactly one character, regex characters taken literally, and a log test that insisted on certain words.
- **Round 7:** the hand-built `GitManager`.
- **Round 8:** case. `payments/**` must not select `Payments/`.

Before answering round 8, the tests were read for other wrong solutions they would let through. Three more turned up and went into the same upload: a glob without a slash matching at any depth, two repositories with the same shared path mixed up, and a dry run that loses content from an unlisted folder. Each was proven with a wrong variant of the reference, and all eight saved runs still passed. Test Quality passed next.

## The forecast

The user was told to expect 2 to 3 of 4 Vegas and bought two; one passed. That fits the estimate of 60 to 70 percent a run without confirming it. The surprise is that a Vega failed on the `**` rule, which all four earlier Vegas had met.
