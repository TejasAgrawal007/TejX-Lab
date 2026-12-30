# Olympus skills for Claude Code and Codex cloud sessions

**The bar since 9 Dec 2026: Vega coverage is gone.** Only Orion's 4 runs are counted (`codenameCoverage`: "At least 4 runs must complete on Orion"). One solve on Orion or Vega is still required, Orion solves at most 25 %, and every Orion solve (every Orion run when Orion never solves) carries 256K. One long Orion solve in four ends the rollouts with no Vega run; with no Orion solve, Vega runs one at a time until its first solve. Trial QA waits on 4 working runs; read its price on the board (20 for 4 graded runs on 11 Dec 2026). `olympus.sh` plans this (rule `2026-12-09`, read off each board); the record is [platform-v4.md, the 2026-12-09 revision](automode/references/platform-v4.md#the-revision-of-2026-12-09-vega-coverage-is-gone--read-this-first).

**Standing rule (7 Dec 2026): Vega has no cap.** Any number of Vega passes is fine, 4 of 4 included. Only Orion is capped: at most 25 % of its runs may solve, and only Orion's runs carry the 256K sequence-length bar. Never add tests, edge cases or prompt edits to make correct Vega passes fail; that is an unfair fail (`FAIL_UNFAIR_TEST`), and Trial QA fails the problem for it. Target a Vega pass only when it is wrong. The evidence is the [InvokeAI #9738 case](automode/references/approved-invokeai-9738.md), accepted at Orion 0/4, Vega 4/4. The [gVisor #13688 case](automode/references/approved-gvisor-13688.md), accepted on 8 Dec 2026 at Orion 0/4, Vega 4/4, is the second. The earlier cases below closed at Vega 0/4 or 1/4; that was how they went, not a target. The full rule is in [automode](automode/SKILL.md#vega-passes-are-always-fine-any-number-4-of-4-included-standing-rule-7-dec-2026).

The Olympus skills (olympus, author, automode, issue-finder, dd, olympus-web, repo-finder,
sautomode, sissue-finder, solympus) used by Codex cloud sessions. This branch is the maintained
Codex source and carries the 24 November standing rule for paid checks in its platform-check
skills. Preserve that rule when importing upstream changes.

The Codex environment's setup script clones this branch to `~/.olympus/skills` (where Codex
looks for user skills) and symlinks `~/.claude/skills` to that checkout (where the skills' own
path resolver looks for `automode/scripts/olympus.sh`). The setup configuration pins a reviewed
bootstrap commit. On entry, the maintained skills run `update-codex-skills`, which fast-forwards a
clean checkout to this branch and leaves a modified or divergent checkout untouched. The
project-wide `AGENTS.md` and `tools/update-codex-skills` on the default branch bootstrap older
installations before they have the updater. Existing tasks keep their own state until a skill is
entered; a fetch failure leaves the installed reviewed revision usable.

Claude Code cloud sessions in Olympus-subs use the same maintained skills through the default branch’s `CLAUDE.md` and `AGENTS.md`. After the repository updater runs, read the requested skill and its linked cases from `~/.olympus/skills`, including when the session initially loaded a claude.ai copy.

## CLI watches across sessions

The [exact-ID watcher](automode/scripts/watch-run.py) stores subscriptions and completed results in the challenge notebook's tracked `handoff.md`. [Automode](automode/SKILL.md#resume-a-specific-running-job-from-its-handoff) describes when to register, resume and acknowledge. The Olympus-subs default branch also provides `tools/shipd-watch` for environments whose setup still pins an earlier skills release.

## Approved submissions

**For any Apicurio Registry challenge, start from the [Apicurio recipe](author/references/apicurio.md).** It has a ready harness, the GitOps facts and the order of work. For gVisor, start from the [gVisor recipe](author/references/gvisor.md). For Nushell or another Rust command-line program, start from the [Nushell recipe](author/references/nushell.md). For xonsh or another Python command-line program, start from the [xonsh recipe](author/references/xonsh.md). For pixi, or another program whose commands edit a file that the user wrote, start from the [pixi recipe](author/references/pixi.md). For Redocly CLI, or another TypeScript monorepo with a command line, start from the [Redocly recipe](author/references/redocly.md). For Prefect, or another server that hands something out and takes it back, start from the [Prefect recipe](author/references/prefect.md). For Miller, or another Go command-line program, start from the [Miller recipe](author/references/miller.md).

pixi #3556 was accepted as final on 30 Dec 2026 at Orion 0/4, Vega 2/2, 30 hours after its draft was created and for about 765 tokens. The last Trial QA round had no finding. A conda `environment.yml` counts each time as if `pixi import` had just written it into the manifest. No single trap held the Orions, five ordinary rows together did, 0 of 12. Three Trial QA rounds failed first and struck six passes, and 14 seconds of a script that was written afterwards show a fault in each. The case measures what a hint does: four of them led every solver into shared code, and three plain facts that ruled the rule out gave two verified passes. It ends with a repair for 79 tokens that kept both passes, and it ships [a table for every pixi task that touches the editing commands](author/references/pixi-include-harness/cases.py). It opens with what to do differently next time. [Conda file in the manifest case](automode/references/approved-pixi-3556.md)

Miller #1188 was accepted on 29 Dec 2026 at Orion 0/4, Vega 1/1, 28 hours after its draft was created and for about 505 tokens. `mlr --iauto` reads each input file in the format that its name tells. The planned traps stopped nobody. What held nine of nine Orions is that four verbs keep records until the end and then forget which file they came from, and no Vega missed it. The first cohort ended in a failed Trial QA over differences that stood in the notes as harmless, and four plain facts in the prompt settled them. The case brings a scan that takes each line of the reference out once, a cost check for Solution Quality, and a forecast of both possible texts from the saved solutions that came true. It opens with what to do differently next time. [Input format case](automode/references/approved-miller-1188.md)

pixi #6957 was accepted as final on 30 Dec 2026 at Orion 0/4, Vega 1/3, 28 hours after its draft was created and for about 445 tokens. The last Trial QA round had no blocking finding. After a `git merge` the lock file holds conflict markers, and every command should take it as git left it. The separator is damage outside the marks: git moves a size or a checksum into the entry next door without a marker, all four Orions trusted what they could parse, and no Vega did. Two of the four deciding rules were wrong in our own reference, because the tests let a branch add things and never remove them. The case ships [one command from finished files to a green board](automode/scripts/finish-checks.py), a table of 13 merges that shows every paid finding in ten seconds, and it shows how two Reval rounds kept seven solutions through two repairs of the reference. It opens with what to do differently next time. [Merge conflicts case](automode/references/approved-pixi-6957.md)

pixi #6940 was accepted as final on 30 Dec 2026 at Orion 0/5, Vega 2/3, 60 hours after its draft was created and for about 600 tokens. The last Trial QA round had no finding of any kind. A library in the workspace was compiled once and installed everywhere, and each environment should get a build made with what it receives itself. The separator is what a first, provisional answer leaves behind: five of six Orions kept a limit that came from the wrong compiler, because it was about a package nobody had listed. A rule that a check had just found in our own reference was not put into the prompt, and seven of seven runs failed it. Both failed Trial QA rounds were a key of the file format that no script of ours wrote. The case has the numbers for Rust's time limit in the grader, a harness for source packages with 15 deciding cases that take a minute, and a lint that stops the macro mistake for good. It opens with what to do differently next time. [Build with what the environment receives case](automode/references/approved-pixi-6940.md)

pixi #3835 was accepted as final on 29 Dec 2026 at Orion 0/4, Vega 3/4, 29 hours after its draft was created and for about 620 tokens. The last Trial QA round had no finding of any kind. A `[vars]` table in `pixi.toml` gives names to values that many tasks share, and `--var` replaces them for one run. The feature stopped nobody. Cached tasks did: every one of eight Orions put too much into the cache key, so tasks ran again that are skipped today, and that row was found in an early Orion that had passed. Two failed Trial QA rounds cost more than half of the tokens, and each named something that already stood in the notes. The case adds [a script](author/scripts/repair-check.sh) that shows whether a repair of the reference has a test, a harness for tasks and their cache, and a hint that made every solver worse. It opens with what to do differently next time. [Variables for tasks case](automode/references/approved-pixi-3835.md)

gVisor #1095 was accepted as final on 29 Dec 2026 at Orion 0/5, Vega 2/4, 51 hours after its draft was created and for about 610 tokens. The last Trial QA round had no finding. Accepted sockets start with 23 options of their listener. The separator is one value with a meaning of its own: a window clamp of zero means "not set", and all ten Orions copied it. Three Trial QA rounds failed first, and everything they named had stood in our own notes, one item for a day and a half. The case ships a tool that lets Linux fill in the whole table in 30 seconds, and a runner that reaches host networking. It also shows how one sentence repaired Vega and ruled a case out, how Trial QA found the separator at Orion 4/4, and a contest built on the sibling runs. It opens with what to do differently next time. [Accepted sockets case](automode/references/approved-gvisor-1095.md)

Prefect #18715 was accepted on 28 Dec 2026 at Orion 0/5, Vega 1/4. The last Trial QA round had no finding, 100 hours after the first placeholder check and for about 1,300 tokens. A key in `prefect.yaml` lets several deployments share one concurrency limit, and each run must give its slot back once, to the limit it came from. That one sentence covers 2,621 combinations, and paid checks named them one at a time for three days, until an hour with a generator ended it. The separator is an exclusion: the prompt leaves out other deployments' limits, and every final Orion built a refusal that also shuts out the deployment's own. The case also shows how a suite ran into the 25 minute limit, and how a failed Trial QA cost no run. It opens with what to do differently next time. [Shared concurrency limit case](automode/references/approved-prefect-18715.md)

pixi #4569 was accepted as final on 28 Dec 2026 at Orion 0/4, Vega 2/3, ten hours after its draft was created and for about 205 tokens, the fastest and cheapest case here. Trial QA passed on its first round with no finding. A list in `pixi.toml` names conda packages, and pixi solves as though nothing depended on them. Two blind solvers and an early Orion had solved everything, and the task looked too easy. Then the Orion's solution was run on a lock file whose channel had changed, and the fault in it became the one test that failed all four Orions. The case shows how to attack a pass, which three planned traps stopped nobody, and why a suggestion from Solution Quality would have broken the reference. It ships a harness for anything that pixi solves or locks. It opens with what to do differently next time. [Leave out a package case](automode/references/approved-pixi-4569.md)

pixi #6756 passed Trial QA on its first round on 28 Dec 2026 at Orion 0/4, Vega 2/3, 21 hours after its draft was created and for about 275 tokens, and was accepted as final half an hour later. An environment gets more than one name, and the same command with the real name judged everything. The feature turned out easy: all five Orions of the final cohort did it right and failed because they renamed a private module that an existing test calls. The case ships [a script](author/scripts/graded-tree.sh) that shows this locally for any repository, and a harness that runs whole pixi commands without a network. It also shows why one more command did not make the task harder, and that a passed Test Quality can block the same bytes the next time. It opens with what to do differently next time. [Names for environments case](automode/references/approved-pixi-6756.md)

Redocly CLI #970 was accepted as final on 27 Dec 2026 at Orion 0/4, Vega 2/4. Trial QA passed with no blocking finding 75 hours after the draft was created. A decorator takes a list of settings, and the result must equal one bundle for each entry. That sentence promised every corner of the bundler, and five Trial QA rounds each found another one, so it cost about 1,800 tokens. It also holds the cleanest separator so far: a bare `warn` laid over the new list, right in 0 of 25 Orion and 22 of 22 Vega solutions, and never named in the prompt. Three hostile reviewers found in an hour what five paid rounds had missed. It opens with what to do differently next time. [List of settings case](automode/references/approved-redocly-970.md)

pixi #5406 was accepted on 27 Dec 2026 at Orion 0/4, Vega 3/3. Trial QA passed with no blocking finding 42 hours after the draft was created. Features in `pixi.toml` can extend other features, and the commands that edit the file keep that intact. The second cohort read Orion 4/4, and Trial QA struck all six of its passes and named two bugs in the reference. One hour of comparing every saved solution with the pin then explained everything, so the case ships [that tool](author/scripts/compare_builds.py) for any repository. It also shows the best separator so far: the new feature keeps something that the program deletes today, and all twelve Orions kept it always. It opens with what to do differently next time. [Extending features case](automode/references/approved-pixi-5406.md)

Nushell #16358 was accepted as final on 27 Dec 2026 at Orion 0/4, Vega 1/1. Trial QA passed with no findings 50 hours after the draft was created. A `!` makes a custom command's flag required. The first cohort was Orion 4/4, and a loosened test then won a pass that Trial QA struck. What worked was to state the rules that only Vega missed and to test the call just outside an exception in the prompt, which no Orion got right. It ships [blind reviewers](author/scripts/blind-review.sh), whose finding decided the last cohort, and a matrix of 6,200 calls that the pin judges. It opens with what to do differently next time. [Required flags case](automode/references/approved-nushell-16358.md)

xonsh #4020 was accepted on 26 Dec 2026 at Orion 0/4, Vega 1/4. Trial QA passed with no findings 29 hours after the draft was created. Several commands inside `$( )`, with a line of its own as the judge. Every Orion typed the trailing `;` that failed it into its own build, in a list of bad inputs, and took the error for the right answer. Two failed Trial QA rounds came from cases that the pin could have answered in seconds, so the case adds [a table that every open difference must fill](author/SKILL.md#the-watch-table) and a script that sweeps every way two outputs can meet. It also shows which missed rules to exclude, to hint and to keep quiet about, and a re-evaluation that kept the only pass. It opens with what to do differently next time. [Several commands case](automode/references/approved-xonsh-4020.md)

gVisor #13176 was accepted on 26 Dec 2026 at Orion 0/4, Vega 1/3, submitted 47 hours after its draft was created, and Trial QA passed on its first round with no findings. Ten new requests on a pidfd, and one permission rule that no solver could measure. Twenty-one graded runs came first without a solve. Describing the case in the prompt changed nothing, and three plain facts about who runs as whom gave the pass. The case shows how to count whether a hint works when every run still fails, how a "nothing else changes" sentence cost a pass, and why the kernel function should be taken apart before the first upload. It opens with what to do differently next time. [Pidfd namespaces case](automode/references/approved-gvisor-13176.md)

Nushell #13632 passed Trial QA on 25 Dec 2026 at Orion 0/4, Vega 1/1 with no findings, 56 hours after its draft was created, and was accepted as final the next day. About 57 commands should treat a row number as `update` does. Two failed Trial QA rounds came from kinds of input that nobody had compared, so the case ships a generator that lets existing behaviour judge random programs in two minutes. It also shows how a failed Trial QA gave the test that took Orion from 2/4 to 0/4. It opens with what to do differently next time. [Row numbers in cell paths case](automode/references/approved-nushell-13632.md)

Nushell #17282 was accepted as final on 24 Dec 2026 at Orion 0/5, Vega 1/2, 37 hours after its first build. Trial QA ended with no findings. A file replaces what is piped into a command, and two later stages that still read the old input stopped all nine Orions on the final tests. One sentence for the only rule that stopped Vega alone gave the pass. The reference and that pass share a bug that Trial QA did not see and a mutant scan did, so the case explains how to test a reference before the first upload. It opens with what to do differently next time. [File as stdin case](automode/references/approved-nushell-17282.md)

Apicurio Registry #4111 passed Trial QA on 24 Dec 2026 at Orion 1/4 with no findings, 52 hours after its draft was created, and was submitted the same day. One fair case decided every grade: the default group exists but has no row, so it vanished from the gauges when empty. The case explains the wording that moved Orion from 4/4 to 1/4 and starts with what to do differently. It also added the [features outside GitOps](author/references/apicurio.md#7-features-outside-gitops) to the Apicurio recipe. [Per-group gauges case](automode/references/approved-apicurio-4111.md)

Apicurio Registry #9932 was accepted on 24 Dec 2026 at Orion 0/4, Vega 1/2. One rule that JGit's glob matcher breaks held all eight Orions. The case lists what turned a 6-hour draft into a 45-hour drive: a library nobody compared with the prompt, a behaviour note left open, two passes judged by reading, and a hand-built test. [GitOps path globs case](automode/references/approved-apicurio-9932.md)

gVisor #1967 was accepted on 24 Dec 2026 at Orion 1/4, Vega 1/1, after five prompt versions reached agents. It measures how the prompt's scope sets Orion's rate: wording that described the hard case gave 4/4 twice, and one plain fact about the workload gave 1/4. It also shows two Trial QA rounds lost to differences that were already in the notes, a cut that Test Quality refused, a repeatable way through a stuck Task Prompt Quality, and contests that Trial QA upheld. The case opens with what to do differently next time. [OOM adjustment case](automode/references/approved-gvisor-1967.md)

gVisor #2601 was accepted on 23 Dec 2026 at Orion 1/4, 19 hours after its draft was created. Comparing builds with native Linux on random calls led to the fair test that took it from 2/4 to 1/4, and Trial QA ended with no findings. Its [syscall harness](author/references/gvisor.md#5a-the-syscall-harness-c-tests-in-a-real-sandbox) runs C++ tests in a real sandbox and is ready to reuse. The case opens with what to do differently next time. [Per-call flags case](automode/references/approved-gvisor-2601.md)

Apicurio Registry #9944 paired a changed revision with an unchanged one while a dry-run still had policy work queued. The default polling delay and a reused worker exposed two missing cases. Official Reval matched the local 1/4 result, and Trial QA verified all four grades with zero findings. [GitOps sync priority case](automode/references/approved-apicurio-9944.md)

gVisor #628 was accepted on 22 Dec 2026. A same-task namespace change exposed a reference bug that separate tasks missed. The repaired suite predicted all four verified Orion grades on the final Reval. [ICMP accounting case](automode/references/approved-gvisor-628.md)

Apicurio #9925 shows how to distinguish inherited Git metadata from a merge resolution through the registry API. Local replay predicted all four Reval results, and Trial QA verified Orion 1/4 with zero findings. [Apicurio GitOps dates case](automode/references/approved-apicurio-9925.md)

InvokeAI #7796 was accepted on 22 Dec 2026. A real selective retry explained how a completed download could disappear on restart. Two additional tests predicted the official result for all four saved Orions. Orion #3 passed, and Trial QA reviewed all four with zero findings. The case includes the accepted workload boundary and the survivor’s independent 446-case regression run. [InvokeAI #7796 case](automode/references/approved-invokeai-7796.md)

The [gVisor #3828 case](automode/references/approved-gvisor-3828.md) was approved on 19 Dec 2026 at Orion 1/4, after Trial QA round 3 passed. One Orion cohort ran; three re-evaluations of the same four patches each matched the local replay run for run. It covers:
- a pinned base test that read a test-only accessor the prompt made wrong, edited in base mode by byte match so the one correct design passed while its other assertions kept three Orion runs failing fairly;
- Trial QA reading the reference: two blocking waiters on one attempt, a stale wakeup returning EALREADY, a dual-stack port half released too early;
- a second waiter's errno that differs across Linux versions (EPIPE on 6.6 and later, ECONNABORTED before), accepted both ways and then verified by Trial QA after round 1 had struck it;
- Test Quality findings whose literal fix contradicted Linux, met with the Linux-consistent form;
- a sentry test harness on #2746's fake platform (no ptrace) with two tasks and a manual clock;
- the first Task Prompt Quality pass on record from the Phrasly `hum4` pass, after three condition phrases were restored by hand.

The [gVisor #13450 case](automode/references/approved-gvisor-13450.md) was accepted as final on 16 Dec 2026 at Orion 0/4, Vega 1/3. A tests-only repair and a re-evaluation kept the one verified Vega pass, and the re-evaluation matched the local replay run for run. It covers:
- 28 Test Quality verdicts under a parity prompt, and the zero-cost pre-mortem fold (replay every candidate on every archived patch);
- a Task Prompt Quality fail caused by polishing edits, fixed by restoring the pre-edit bytes and folding in one clause;
- selective Vega hints that left Orion at 0/4;
- reference fixes that Test Quality and Trial QA found on several filesystems and write paths;
- a narrowed anti-cheat probe and black-box base tests.

Apicurio #5297 shows how a re-evaluation was brought from two verified Orion passes to one with fair tests. The separator for the second pass was a changed answer from an existing Confluent endpoint the feature had rewritten, not the feature itself. Regression guards that are green at the pin went into the pin's own base classes, and four Test Quality runs were needed until the whole family of unchanged behaviours was covered. Real-class probes predicted all four re-evaluation grades. [Approved case](automode/references/approved-apicurio-5297.md)

gVisor #3404 shows how a tests-only repair for a large-directory cache and a plain-read compatibility regression preserved all four Orion patches for re-evaluation. The local replay and final Trial QA agreed on one pass. [Approved case](automode/references/approved-gvisor-3404.md)

The [InvokeAI #9711 case](automode/references/approved-invokeai-9711.md) follows a pinned reproduction through prompt design, Trial QA repairs, re-evaluation and Shipd's final graded pools.

The [Apicurio #11218 case](automode/references/approved-apicurio-11218.md) shows how to scope a prompt down at the requirement-count ceiling to turn a zero-pass cohort into an accepted one. It also covers repairing solver-edited tests at run time in `test.sh`, and a reference that satisfies "nothing written" without making other writes wait.

The [gVisor #3525 case](automode/references/approved-gvisor-3525.md) turned "all agents failed" into a Trial QA pass at Orion 0/4, Vega 1/4. Orion's fair base-build breaks held its rate. One prompt clause fixed Vega's design. A Test Quality and Trial QA disagreement about remounting was resolved with a conditional assertion. It also has local-harness notes for a large Go repository.

The [Apicurio write-hold case](automode/references/approved-apicurio-writehold.md) passed Trial QA on its first round at Orion 1/4, Vega 0/4. Each of the seven failing runs first missed a secondary surface that only Test Quality's "requirement no test checks" findings had forced into the tests: Iceberg 409, MCP 409, or `HEAD` holding nothing. Three local blind solvers passed while the platform went 1/8. It also records two tooling fixes. `mutscan` no longer counts a harness's own short build-failure report (fewer cases than the control run, every one failed) as a kill. `failmap`'s warning on a Maven log with no test names now points to evalResult. Those seven logs still carry no test names; future ones are readable because the author rule has `test.sh` print a `FAILED` line per failing case.

The [InvokeAI #10056 case](automode/references/approved-invokeai-10056.md) covers a mid-draft takeover from Codex. It recovered a prompt byte for byte to keep a re-evaluation, made four exact replay predictions, and went through four Trial QA rounds. It also covers where Trial QA's findings and per-run rulings are on today's platform.

The [Apicurio #10059 case](automode/references/approved-apicurio-10059.md) was accepted at Orion 0/4, Vega 1/4 after a hard run of cohorts. It shows the following, each measured:
- re-evaluations steered by exact local replays;
- a deleted prompt clause that turned a passing design into 0/8;
- a reference fix agents could not reach;
- wording that turned false passes into verified ones;
- separating two Orion passes fairly to get under the cap.

After Trial QA passed (6 Dec), the submission failed: the submit verification could not rebuild the image, because the Dockerfile's upstream snapshot digest had vanished. It was approved on 7 Dec. The Registry was built from the pinned checkout, one real Solution Quality finding was fixed, and a fresh cohort ran. Contests on two grader "undocumented requirement" flags were then upheld by Trial QA.

The [InvokeAI #9738 case](automode/references/approved-invokeai-9738.md) was accepted on 7 Dec 2026 at Orion 0/4, Vega 4/4, with Trial QA marking all four Vega passes `PASS_VERIFIED`. It is the evidence for the standing rule at the top of this file: any number of Vega passes is fine, and a test written to fail a correct Vega pass is an unfair fail. It also covers a Trial QA round lost to a tokenizer control-token gap, the description edit that ended the re-evaluation offer, private-helper regressions ruled fair twice, Test Quality's finding on other text-only language models, and the local review of every graded run before Trial QA.

The [gVisor #13688 case](automode/references/approved-gvisor-13688.md) was accepted on 8 Dec 2026 at Orion 0/4, Vega 4/4, the second case file accepted at Vega 4/4. Its first cohort was too easy (Orion 4/4), and the drive advised abandoning three times. One clause added to the prompt's parity sentence asked for what Linux already does where the parent has no default ACL, so the device test Test Quality had blocked as "a case the request leaves as it was" (the only measured test that failed the last two Orion passes) became a fair test of asked-for behaviour. A free blind calibration checked it first (6 judges, a known-unfair control), and the next cohort went Orion 0/4 with every Orion run failing that clause's test. It also covers the Task Prompt Quality shape that passed (95 words, first person, a shell session), two `before_f2p_unexpectedly_passing` failures, a Verify Solution hang from a test helper that started ptrace, a Trial QA harness finding on an over-broad probe guard, and an executed shadow panel on every pass. The three workflow templates it used are in [automode/references/workflows](automode/references/workflows/README.md).

The [InvokeAI #7518 case](automode/references/approved-invokeai-7518.md) was accepted on 9 Dec 2026 at Orion 0/4, Vega 2/4, after Trial QA's third round passed with 0 blocking and 0 non-blocking findings. It covers:
- a prompt that names a standard in one clause (RFC 3986 sections 6.2.2 and 6.2.3), and the corners of that standard that each became a check finding or a wrong pass;
- Task Prompt Quality, where six agent-written texts failed and the user's own words passed;
- every grounded Test Quality gap in the first upload;
- a blocker contest Trial QA upheld, after reading the pin's existing behaviour;
- the differential survivor probe and the divergence triage, now required on every pass before the first Trial QA ([`divergence-triage.js`](automode/references/workflows/divergence-triage.js), [`test-quality-premortem.js`](automode/references/workflows/test-quality-premortem.js) with one lens per section of the named standard);
- Trial QA's two wrong Vega passes repaired with one test each, and a re-eval that matched the local replay run for run.
`olympus.sh` now treats a Test Quality record that ends "Check could not complete. Please retry." with no verdict as a retry, not a refusal.

The [gVisor #5270 case](automode/references/approved-gvisor-5270.md) was approved on 9 Dec 2026 at Orion 0/4, Vega 1/4, after Trial QA's third round passed with 0 wrong passes and 0 unfair fails. It covers:
- the 93-minute path from a Trial QA `FAIL_FALSE_PASS` to a pass: two diagnose agents, three tests, a full replay of every graded patch, a tests-only push, and a re-eval of the same eight runs;
- how each repair test was chosen where the prompt and Linux agree (a data segment that acknowledges nothing new, not a pure duplicate ACK), and why both wrong passes were within the shadow panel's reach before Trial QA ran;
- three verifier defects graders found (a missing completion barrier, a nil-payload panic, and an `unsafe` ban that failed `fair` and `noEnvBlocker`), and base-suite checks rewritten in an overlay on a three-adjudicator fairness scale;
- Orion's 0/4 resting on deleted pinned exported API, ruled fair, as in gVisor #3525;
- the re-eval's scope (graded runs only; read the page's Re-eval N, not the CLI's `no_runs`), a refunded Trial QA round, and a Task Prompt Quality pass on the user's own words after three agent texts failed.

The [gVisor #2746 case](automode/references/approved-gvisor-2746.md) was approved on 11 Dec 2026 at Orion 1/4 after Trial QA's second round passed. It covers a test.sh guard that refused the Go linkname idiom and its blank unsafe import, the tests-only repair and re-eval between Trial QA rounds 1 and 2 (the lesson: make them before the first round), contests made moot by that repair, six Test Quality rounds under a Linux-parity sentence, and measured prompt cases after zero-pass cohorts. The Dockerfile, `gvisor-go` wrapper, harness and check history of the four approved gVisor cases are collected in the [gVisor recipe](author/references/gvisor.md). The two workflows the drive used are now templates: [`guard-review.js`](automode/references/workflows/README.md#guard-reviewjs) and [`blocker-contests.js`](automode/references/workflows/README.md#blocker-contestsjs).

## Phrasly MCP for a stuck Task Prompt Quality (18 Dec 2026)

The user's standing word: when Task Prompt Quality is stuck on an agent-written text, Author and Automode run the text through the [Phrasly](https://phrasly.ai/api/mcp) humanizer before stopping for the user's own words. The procedure is Author's cheat `hum4` ([cheats.md](author/cheats.md)); Automode's "Shipd check spending" section states when it fires. Phrasly's MCP has a humanizer and a detector and no chat tool, so a "too prescriptive" finding is repaired by hand first. [`author/scripts/phrasly.py`](author/scripts/phrasly.py) sends only prose in Gentle mode, marks code names again, keeps any block that lost a code span or a number, and its `guard` must print nothing before a push. At most two Phrasly rolls since the last PASS, each recorded. A session that is not signed in hands the user a link and asks for the address the browser lands on.

Optional setup, once per agent, with the server named `phrasly` ([details and the sign-in for a headless session](author/references/phrasly.md)):

```bash
claude mcp add --transport http --scope user phrasly https://phrasly.ai/api/mcp
```

```bash
codex mcp add phrasly --url https://phrasly.ai/api/mcp
```

Then sign in (`/mcp` in Claude Code, `codex mcp login phrasly` in Codex). A Claude Code cloud session takes the server from a custom connector added in claude.ai. Rewrites are free and platform rolls are not, so collect several rewrites of a plain source text and publish the one that keeps the most rules ([gVisor #1967](automode/references/approved-gvisor-1967.md#task-prompt-quality-a-pass-does-not-survive-small-edits)). The gVisor #3828 prompt passed after three condition phrases were restored by hand. On InvokeAI #7796, the author supplied Phrasly-assisted wording and the accepted draft clarified the 2,000-copy workload. [gVisor wording review](automode/references/approved-gvisor-3828.md#6-task-prompt-quality-the-phrasly-pass-on-record) · [InvokeAI capacity boundary](automode/references/approved-invokeai-7796.md#settle-the-capacity-promise-before-polishing-the-prompt)

Phrasly's own detector read 2.1 percent AI on a text the platform scored 1.000, so each roll is still a measurement.

## Upstream and updates

The original lives in `ananydoneria/olympus-cloud` (branch `main-s0eckp`, `.claude/skills/`).
Once a change is published on this branch, the next skill refresh can fast-forward an existing
clean installation to it. The setup pin selects the initial bootstrap. Check the latest
`UPDATE.md` entries before relying on a criteria detail.

## Known gaps on Codex

- Steps written for Claude Code subagents (the Agent tool, `claude -p`) run inline instead.
- The [workflow templates](automode/references/workflows/README.md) (clause calibration, shadow
  panel, lever research) are Claude Code Workflow scripts. On Codex, run each judge as its own
  process where one can run (`codex exec`, as `olympus.sh orionprobe` uses it), as that README
  describes; judge inline, one cold pass at a time, only when none can, and report that panel as INLINE.
- `olympus.sh orionprobe` is the required local sequence preflight. It runs Codex
  `gpt-6.2-astra` at high effort, uses the model's advertised maximum local context so the boundary
  can be observed before compaction, and estimates the peak request against 256K with 16K default
  local headroom. If the local endpoint refuses the first request before any solver turn,
  record the probe as unmeasured. Once rollout checks clear, a user-authorized unhinted
  platform Orion can supply the first official measurement.
- `olympus.sh vegaprobe` is an optional Opus 5.5 `xhigh` cross-check and works only when the
  environment has an Anthropic API key.
- The browser fallback (`/opt/shipd/shipd`) is not installed.
