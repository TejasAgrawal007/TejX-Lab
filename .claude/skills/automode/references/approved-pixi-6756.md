# pixi #6756 — another name for an environment (`alias = "openfold-metal"`)

Trial QA passed on its first round on 28 December 2026 at 16:01 UTC, with all seven grades verified, no blocking finding and one Low note, at Orion 0/4 and Vega 2/3. That was 21 hours after the draft was created. The user submitted version 0 at 16:09, and Shipd accepted it as final at 16:30. [Submission](https://shipd.ai/quests/olympus/challenges/kh7511astgww1sdrnpxqry95p58mwn2a) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/7caed5d01402d6108d5be26446e94a228c3332a4/pixi-6756/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/7caed5d01402d6108d5be26446e94a228c3332a4/pixi-6756/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/7caed5d01402d6108d5be26446e94a228c3332a4/pixi-6756/deliverables/test.patch) · [Recipe](../../author/references/pixi.md)

The ask: an environment in `pixi.toml` gets one or more additional names. Every command takes them, and there is still only one environment in the lock file and on disk. The prompt has 381 words, the reference 475 changed lines in 33 files, and there are 35 tests plus 11 regression tests in 1,683 lines with the runner. The Orions took 377K to 420K tokens, the passing Vegas 346K and 411K.

**It cost about 275 tokens at list prices: 140 for agent runs, 30 for one Trial QA round and about 105 for checks.** pixi #5406 cost 705 and Nushell #13632 940. The harness of #5406 and a perfect judge saved most of the difference.

**It got through, and the feature itself was too easy.** All six Orions got every behaviour right that their prompt asked for. The last five failed for one reason that nobody had planned: they renamed a private module that an existing test calls. Read [that section](#what-decided-the-grades) before you copy the shape of this task.

## Do this next time

1. **Grade every local solver the way Shipd does, on the existing suite as well.** Shipd puts each test file that the pin already has back to the pin's bytes. The blind Sonnet had made the same kind of rename as the Orions, and its solution was there before the upload. Only the hidden tests were run on it, and it read 35/35. [`graded-tree.sh`](../../author/scripts/graded-tree.sh) lays the tree out in seconds. Tried afterwards, it gave the official result for an Orion and a Vega, with the same compile error, and it fails that Sonnet too.
2. **Decide on the difficulty as soon as an early Orion solves the task, before the next paid check.** The first Orion passed at 394K, and a blind Sonnet had passed everything the evening before. Solution Quality and Test Quality still ran on those files, and the hardening after them made both stale: 24 tokens.
3. **More commands do not make a task harder.** `pixi import` was brought into scope as the hardening. A blind Sonnet found it at once, also where the name sits inside the imported file. It then agreed with the reference in 400 random sequences. Forty minutes went into it, and it separated nobody. When solvers agree with the reference everywhere, change the kind of rule and not the number of places.
4. **Look at what is stored under the old meaning.** The rules that made anybody think were about the lock file: a file that still holds both names, and an environment that is renamed after newer packages have come out.
5. **When the ask is "Y behaves as X does", let X be the judge.** The same command with the real name says what the alias has to do. 118 commands and a few hundred random sequences take minutes for each solution ([harness](../../author/references/pixi-cli-harness)). Both Vega passes went through it before Trial QA, which struck neither and named no bug.

## What decided the grades

| Rule | Orion | Vega | Local Opus | Local Sonnet | In the final text |
| --- | --- | --- | --- | --- | --- |
| every command does with an alias what it does with the name | 6 of 6 | 3 of 3 | 3 of 3 | 3 of 3 | stated |
| `pixi import` by alias, by option or by the file's own `name:` | 5 of 5 | 3 of 3 | 2 of 2 | 2 of 2 | not named, covered by "wherever an environment name can be used" |
| a lock file that holds both names loses the old one | 6 of 6 | **2 of 3** | **2 of 3** | 3 of 3 | "Only the primary name [...] would appear in the lock file" |
| a renamed environment keeps its locked versions | 5 of 5 | 3 of 3 | 1 of 1 | 1 of 1 | stated in one sentence |
| the existing suite still compiles after grading | **0 of 5** | 3 of 3 | 1 of 1 | 0 of 1 | not mentioned |

Each cell counts only solutions whose prompt had the rule. The first Orion, on the first text, passed everything.

**One private name held every Orion.** The sentence on renaming leads to `pixi_core/src/lock_file/platform_rename.rs`, where the pin already renames platforms in a lock file as it is loaded. All five Orions extended that pass to environments. Then they gave the module and its function a name that fits both, such as `rename.rs` and `align_lock_file_names`, and updated the one test that calls it, `satisfiability/tests.rs:86`. Shipd restores that file, so `pixi_core`'s tests no longer compile. With their own update kept, the four that were tried pass the whole base suite, 613 of 613.

- **Trial QA ruled it fair**, `FAIL_VERIFIED` for all four counted Orions, as on [gVisor #3525](approved-gvisor-3525.md#the-base-build-break-was-the-difficulty-and-trial-qa-kept-it-fair) and [gVisor #5270](approved-gvisor-5270.md#orions-04-rested-on-deleted-pinned-exported-api-and-trial-qa-ruled-it-fair). The reason is the same each time: the reference and independent solvers kept the name, so nobody has to change it.
- **It says nothing about how hard the task is.** An Orion that keeps the name solves it. Do not plan for this and do not add a rule in the hope of it. When it is the only thing that holds Orion, tell the user before Trial QA that the rate can jump to 4/4 with the next cohort. Here they were told, and they went on.
- **You can see it coming.** Where a solver has to extend something private whose name says less than it will do, list the existing tests that call it.

## From an easy task to a clean round

| When (UTC) | What | Result |
| --- | --- | --- |
| 27 Dec 19:23 | draft, placeholders, dedupe, Scope Gate | pass |
| 27 Dec 20:42 to 28 Dec 04:39 | first text and tests; two blind solvers, three blind reviewers | Task Prompt Quality on the third roll, then the three verify checks |
| 28 Dec 04:45 | one early Orion, on the user's standing word | died on Shipd's side after three minutes, twice, and was refunded. The third start passed at 394K |
| 28 Dec 07:53 | the user asked for a moderate hardening | `import` alone changed nothing. Then one sentence on renaming |
| 28 Dec 09:39 | upload; every check but one | Test Quality: one blocker |
| 28 Dec 11:39 | tests only | 7 of 7 at 13:13 |
| 28 Dec 13:14 | four Orions, then one more for a run that Shipd could not grade, with three Vegas | Orion 0/4, Vega 2/3 |
| 28 Dec 15:14 | Trial QA round 1 | passed |

- **After three failed Orions the fourth cannot break the cap.** So the replacement and the first Vegas can run side by side. That saved about 40 minutes here.
- **One independent reviewer went over both passes and the reference before Trial QA**, with the compiled programs and half an hour of time. It found one gap that all of them share: an environment that is renamed to `default` loses its locked versions, because `default` is always in the lock file. Trial QA did not raise it. No test was added, because it would have failed every solution on record on a point that the text leaves open.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 4 | 2 | once the wording gate; once two sentences that left the result open |
| Test Quality | 3 | 1 | four tests that asked an internal helper |
| Solution Quality | 2 | 0 | |
| Reward Hacking | 2 | 0 | |
| Verify Solution, Verify Tests, Verify Flakiness | 3 each | 0 | |
| Scope Gate | 4 | 0 | |
| Trial QA | 1 | 0 | |

**A hedge in the prompt leaves the result open.** "I don't envisage using `--force`" and "The listings do not have to show aliases" were meant to rule things out. Task Prompt Quality blocked both, since a solver cannot tell what should happen. "Not even `--force` would change that" and "would only show primary names" passed, and each then had a test.

**Test Quality is a sample, also when it passes.** Four tests asked `ManifestEnvironment::named(manifest, alias)` which environment an alias finds. They passed on one upload and blocked on the next, unchanged. The objection was right: a solution may keep that lookup exact and translate the alias before it. The four now give a task the alias as its `default-environment` and read from the task graph where it runs. Write that other solution before the first upload and grade it: it took ten minutes and four edited lines.

**A passed text took five edits by hand and passed again on the first roll:** one new sentence of 26 words, three rules folded or shortened, one name deleted.

## Sourcing

"Another name for the same thing" is a pleasant ask. The user story is short, the judge is perfect, and the walk is long: the solutions touch about 40 files, and every run was well over 256K. On its own it is easy, because every place where the name is used can be found with a search. Offer it only together with something that is stored under the old name, and say in the offer that the breadth is no difficulty.
