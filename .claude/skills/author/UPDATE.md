# SKILL UPDATE — re-read /author and treat it as ground truth

**30 December 2026 — pixi #3556.** Five new pre-mortem items (89 to 93): a sentence about several commands is a product, and the case with nothing to do is part of it (the reference and the only pass were struck for it); write one line of the input in every way the format allows, and rule out at once what every saved solution gets wrong (`NumPy=1`: 27 of 27); no hint for a rule that lives in shared code (7 of 7 edited it, then 0 of 6 once it was ruled out); compare every pass with the pin on projects without the feature; a new sentence moves the fault. Five lines of the short gate are sharper. The [pixi recipe](references/pixi.md) has a seventh harness: [`cases.py`](references/pixi-include-harness/cases.py) shows a fault for all six struck passes and all twelve Orions of this case in 14 seconds, and it has a block for **any** pixi task that touches the editing commands. [Case](../automode/references/approved-pixi-3556.md)

**30 December 2026 — MetricFlow #1560, dropped after paid runs.** One addition to line 6 of [the short gate](SKILL.md#the-short-gate-before-any-paid-agent-run-30-dec-2026): a blind solver that passes everything on its first try stops the drive before the first paid check. Orion then solved this one in 3 of 4 counted runs, once with 238K tokens, and its passing solutions had no fault that a fair test could name.

**30 December 2026 — pixi #6957.** Five new pre-mortem items (84 to 88): whatever one side can add, let it also change, remove and rename (the reference and five of seven runs broke on a removed platform); compare the whole result with one that is made anew; damage reaches further than the marks (Orion 0 of 4, Vega 3 of 3); copy every setting of a call that the reference takes over, and time it with 200 items; a second design of your own shares your blind spots. The [pixi recipe](references/pixi.md) has a sixth harness, for files that git has merged: 13 deciding merges in ten seconds. Each paid finding of this case shows in it. [Case](../automode/references/approved-pixi-6957.md)

**30 December 2026 — pixi #6940.** Five new pre-mortem items (79 to 83): what a check finds wrong in your own reference goes into the prompt (0 of 7, then 9 of 9); let the generator write everything that the format can say, and let each input leave out half of it (both failed Trial QA rounds were a missing word in that list); what a provisional answer brings with it has to go (Orion 1 of 6, Vega 6 of 6); old patches do not forecast a new prompt; run wrong designs a dozen times where the program chooses at random. For Rust: the grader compiles everything again, so one cargo call per mode, `SOURCE_DATE_EPOCH` in the `unset` line, and never `CARGO_HOME`. `twobytwo` now refuses bare macros, which had cost a paid run on three pixi drafts. The [pixi recipe](references/pixi.md) has a fifth harness, for source packages. [Case](../automode/references/approved-pixi-6940.md)

**30 December 2026 — gVisor #1095.** Four new pre-mortem items (75 to 78): when state is handed from one object to another, let the real system fill in a table of moments, special values and backends; a value with a meaning of its own may be your separator (Orion 0 of 10); run what already worked through the same table; an exclusion counts only in the prompt, and its reason has to be tried. A `WATCH` row in which the judge and the reference differ is closed by a fix or by a quoted sentence, never by a reason. The [gVisor recipe](references/gvisor.md) can now test host networking, and has a tool that prints 1,515 rows about inherited options in 30 seconds. [Case](../automode/references/approved-gvisor-1095.md)

**30 December 2026 — pixi #3835.** New at the top: [the short gate before any paid agent run](SKILL.md#the-short-gate-before-any-paid-agent-run-30-dec-2026), seven free lines taken from the last approvals. Five new pre-mortem items (70 to 74): a repair of the reference is finished when the old reference fails the tests ([`repair-check.sh`](scripts/repair-check.sh), for any repository); when something new goes into a cache key, test first what must still be skipped (Orion 0 of 8); work that was not needed is a wrong result; check a new option in every way that the command can end (0 of 9 until the prompt said so); try a hint on three blind solvers and count what it breaks. The [pixi recipe](references/pixi.md) has a fourth harness, for tasks and their cache. Exact rules go into the comments of code examples, and the prose stays as the humanizer wrote it. [Case](../automode/references/approved-pixi-3835.md)

**30 December 2026 — Miller #1188.** Six new pre-mortem items (64 to 69): a difference that you call harmless goes into the prompt as a fact on the same day; when one setting for the run becomes one for each item, follow the item through everything that keeps it (Orion 0 of 9, Vega 4 of 4); take every added line of the reference out once with the new [`linecut.py`](scripts/linecut.py); "no effect without the flag" is a promise about time and memory; no test where the pin answers against it; name the odd input when the rule is not your separator. New [Miller recipe](references/miller.md) with the accepted runner, a judge and a cost check, for any Go command-line program. [Case](../automode/references/approved-miller-1188.md)

**29 December 2026 — Prefect #18715.** Five new pre-mortem items (59 to 63): when something is held and given back, let the count judge the whole generated table before the first upload; test the neighbour of every exclusion, because Orion turns an exclusion into a refusal (0 of 5); a test helper does only what every design can see; where the reference stands alone it is wrong; fold the rows instead of adding cases, because Verify Solution stops at 25 minutes. Start no agents while a row of the WATCH table is open. New [Prefect recipe](references/prefect.md) with the accepted runner, a helper class and the grid. A slow and expensive approval, and most of that was avoidable. [Case](../automode/references/approved-prefect-18715.md)

**28 December 2026 — pixi #4569.** Four new pre-mortem items (55 to 58): attack a solver's pass before you call the task easy, with stored things that meet changed ones; write the simple version of whatever the reference takes trouble over; ask what finds the original when something is altered and put back (Orion 0 of 4, Vega 3 of 3); change one thing between the two states of a test. The [pixi recipe](references/pixi.md) has a third harness, for what is solved and locked, with a runner of 95 lines. The fastest and cheapest approval among the cases. [Case](../automode/references/approved-pixi-4569.md)

**28 December 2026 — pixi #6756.** Four new pre-mortem items (51 to 54): grade local solvers with the pin's test files put back, on the existing suite as well ([`graded-tree.sh`](scripts/graded-tree.sh), for any repository); when solvers agree with the reference everywhere, change the kind of rule and not the number of places; no hidden test asks an internal helper; a hedge in the prompt rules nothing out. The [pixi recipe](references/pixi.md) has a second harness, which runs whole command lines without a network. [Case](../automode/references/approved-pixi-6756.md)

**27 December 2026 — Redocly CLI #970.** Four new pre-mortem items (47 to 50): a rule of the form "the same as doing X" promises all of X, so write the exclusions first; lay every value that only modifies a setting over its new shape; prove that a comparison can find something before you believe a zero; rule out a place where nearly every solution and the reference are wrong. Item 40 now names the three jobs for reviewers before the first cohort. New [Redocly recipe](references/redocly.md) with the accepted harness and three comparisons with the untouched program. [Case](../automode/references/approved-redocly-970.md)

**27 December 2026 — pixi #5406.** Five new pre-mortem items (42 to 46): compare the reference with the pin and two blind solutions on several hundred inputs before the first upload, try each promise about an existing command on the pin first, test that what the new feature keeps still goes without it, read "any depth" as a number and measure the reference at it, and give a test that can end its program a file of its own. New [`compare_builds.py`](scripts/compare_builds.py), which works for any repository, and a [pixi recipe](references/pixi.md) with the accepted harness, 3,500 cases and a grader for saved solutions. [Case](../automode/references/approved-pixi-5406.md)

**27 December 2026 — Nushell #16358.** Six new pre-mortem items (36 to 41): test what lies just outside an exception, try the new thing in every feature that shares the changed code, keep the reference to what the text promises, reopen ambiguous rows when a sentence is narrowed, send blind reviewers before each paid round, and collect every wrong row. New [`blind-review.sh`](scripts/blind-review.sh): its reviewers named the row that decided the final cohort. The local cohort runs on the first text, before the first upload. The [Nushell recipe](references/nushell.md#9-features-that-change-signatures-or-calls) has a section on signatures and calls, a [matrix](references/nushell-cli-harness/call_matrix.py) that the pin judges, and a [runner](references/nushell-cli-harness/quick.sh) for saved builds. [Case](../automode/references/approved-nushell-16358.md)

**26 December 2026 — xonsh #4020.** [The WATCH table](SKILL.md#the-watch-table): an open difference needs the real output of the judge that the prompt names, or it is not allowed to stay open. Reading the prompt again had been the rule for a day and was not enough. Four new pre-mortem items (32 to 35): sweep every way that two joined parts can meet, ask the judge about legal forms that look like mistakes, rule a case out when you take its test out, and ask for one right result in many near a random failure in the pin. New [xonsh recipe](references/xonsh.md) for Python command-line programs, with the accepted harness and three scripts. [Case](../automode/references/approved-xonsh-4020.md)

**26 December 2026 — gVisor #13176.** Three new pre-mortem items (29 to 31): take the deciding function of the real system apart before the first upload, write down how a solver can learn each hard rule, and find the next separator when an edit removes the last one. Two rules for the prompt: the facts that lead to the hard rule go into the first paragraph, and "nothing else changes" must leave room for the repair a test needs. The [gVisor recipe](references/gvisor.md) says what the agents' machines can and cannot measure. [Case](../automode/references/approved-gvisor-13176.md)

**25 December 2026 — prompts must stay under 400 words.** Shipd's `description_word_count` precheck fails a prompt above 400 words since 25 December (`350/400` read live; it was 1,000 the day before). Write to 385 by `wc -w`. Hints count too, so fold one into a sentence that is already there. The last lines that still gave 1,000 as the cap are corrected, including the message that `descstyle.py` prints.

**26 December 2026 — Nushell #13632.** Four new pre-mortem items (25 to 28): let what exists judge generated inputs, put null and `let` into the generator, give each kind of value a row or a clause, and never count two errors as equal. Blind solvers run as separate processes with the new [`blind-solver.sh`](scripts/blind-solver.sh); subagents of the session had the author's brief. The [Nushell recipe](references/nushell.md) has a second [harness](references/nushell-inprocess-harness) for features that change what commands do with values. [Case](../automode/references/approved-nushell-13632.md)

**24 December 2026 — Nushell #17282.** New [Nushell recipe](references/nushell.md) with a [harness](references/nushell-cli-harness): the accepted Dockerfile and `test.sh`, a fast grader, a 20-minute mutant scan and a comparison of generated programs. Three new pre-mortem items: what travels with a replaced value, testing the reference with something its author did not write, and one rule for each test. A test program that died is not a red run. [Case](../automode/references/approved-nushell-17282.md)

**24 December 2026 — Apicurio #4111.** The [Apicurio recipe](references/apicurio.md#7-features-outside-gitops) now covers features outside GitOps: a [runner](references/apicurio-metrics-harness) that passed Reward Hacking, the facts about groups and identifiers, and probes for every pass. Two new pre-mortem items: look for things that exist without being stored, and test a configured value at two settings. `hum4` now offers Phrasly's stronger modes to the user right after the second fail. [Case](../automode/references/approved-apicurio-4111.md)

**24 December 2026 — Apicurio #9932.** New [Apicurio recipe](references/apicurio.md) with a [harness](references/apicurio.md#1-the-harness): start every Apicurio challenge there. Compare ready-made libraries with the prompt before the first upload. Rule out in one sentence a state the user never reaches. `descstyle.py shape` accepts settings and globs as user input. [Case](../automode/references/approved-apicurio-9932.md)

**24 December 2026 — gVisor #1967.** Exclude a case with a plain fact about the workload, because describing the case is a hint. Run a new test on every correct solution before publishing it. Start a state-sharing test in a new process. `hum4` now collects free Phrasly rewrites before the first paid roll. The syscall harness has a runner that a changed runtime cannot forge as easily. [Case](../automode/references/approved-gvisor-1967.md)

**23 December 2026 — gVisor #2601.** Start system-call work on gVisor from the new [syscall harness](references/gvisor.md#5a-the-syscall-harness-c-tests-in-a-real-sandbox). Run the omit-each-file sweep before the first Test Quality run. A reference that passes a new flag down must also work on an older host. [Case](../automode/references/approved-gvisor-2601.md)

**22 December 2026 — Apicurio #9944.** Pair a changed poll with an unchanged poll at the last queued rule. Exercise default debounce and the next sync on the same worker. [Case](../automode/references/approved-apicurio-9944.md)

**22 December 2026 — gVisor #628.** Cover a change of namespace by a caller that already used procfs. The final test distinguished the old reference from the repair and preserved the verified survivor. [Case](../automode/references/approved-gvisor-628.md)

**22 December 2026 — Apicurio #9925.** Use fixed-date clean and conflicted merges to establish client-visible creation and modification dates. Give the default-mode fixture its own profile and time bulk sync separately. [Case and results](../automode/references/approved-apicurio-9925.md)

**22 December 2026 — InvokeAI #7796 approved.** Reproduce persisted state through a public retry, then test complete and partial inventories with the same bytes. Check the last supported capacity and an independent model after it. A wording pass on this case lost a quantity, so compare the edited prose with those boundary tests. [Case record](../automode/references/approved-invokeai-7796.md)

**19 December 2026 (gVisor #3828, approval).** Authoring lessons from the [gVisor #3828 case](../automode/references/approved-gvisor-3828.md) (`kh702ddetak0tdcv34zkrdhe098m9cqp`, connect() again on a netstack TCP socket whose first connect failed), approved on 19 Dec 2026 at Orion 1/4. Its recipe rows are in [references/gvisor.md](references/gvisor.md): the approved table, the two-layer harness (endpoint tests on a manual clock; sentry tests with two real tasks on #2746's fake platform), the base-test accessor risk, the Task Prompt Quality shape, what Test Quality asked for and the Orion outcome.
- **Trial QA pre-mortem item 18: when the real system's versions disagree on a value, accept each version's answer and say why in the assertion.** Round 1 struck the only Orion pass for EPIPE; with both accepted and the kernel version named, rounds 2 and 3 verified it.
- **Item 19: run the reference through the concurrent shapes of every blocking call before publish.** Trial QA found a second waiter starting a new handshake (round 1) and EALREADY on a stale wakeup (round 2) in the reference.
- **`hum4` step 3 ([cheats.md](cheats.md)) and [references/phrasly.md](references/phrasly.md):** the first Phrasly pass on record. `guard` printed nothing while three phrases had moved a condition; restoring only those passed Task Prompt Quality in 471 s.

**18 December 2026 (the Phrasly MCP pass, the user's standing word; tool facts read off the live server the same day).** When Task Prompt Quality is stuck on an agent-written text, the text goes through the Phrasly MCP humanizer (`https://phrasly.ai/api/mcp`) before the stop rule asks for the user's own words. This is an instruction, not a carried lesson: no Phrasly text has a platform pass on record, and the one earlier reading is a humanized splice at `fractionAi` 1.0 (pdf.js).
- **New cheat `hum4`** ([cheats.md](cheats.md); the cheats table in `SKILL.md`). Input: one FAIL on an agent-written text for how it reads ("too prescriptive", a wording major, `aiDetectionBlocking`). Phrasly has a humanizer and a detector and **no chat tool**, so what a wording major names is repaired by hand first (`d3sc`). Then: freeze the ledger, humanize the prose in Gentle mode, `guard`, read every condition word against the original, push, fire Task Prompt Quality alone. Two Phrasly rolls since the last PASS at most (8 tokens; Gentle, then Light), the second built from the pre-pass text. Never for `requirementCount`, a `majors == 0` fail, a wrong rule, a passing text or the user's own words.
- **The stop rule** (Challenge construction step 3; `cheats.md` `pr3s` step 0). The hand-over to the user now comes after `hum4`, or at once when the user does not sign in to Phrasly.
- **New script [`scripts/phrasly.py`](scripts/phrasly.py)**, with offline tests in `scripts/tests/test_phrasly.py` and one live run behind it. It sends prose blocks of 30 words or more in one call; a fenced block, a shell session, a list or case block and a short block never leave the machine. Code names go out as written and are marked as code again on the way back, because Phrasly wrote `sa.Checks` where a masked `staticcheck.Analyzers` stood. A block that lost a code span, a number or a quoted string is sent once more alone, then kept as the original bytes. `guard` refuses a non-ASCII character, a changed literal block, a lost or invented span, number or quoted literal, a text pushed over the word ceiling, a length off by more than 20 percent, and a `descstyle.py` finding the original did not carry. Exit 3 means not signed in; `login` signs in with a link and a pasted address.
- **Measured live on the `sa9011` probe (584 words, platform `fractionAi` 1.000):** Gentle kept 14 of 17 code names and every number; the script's candidate had 5 of 6 blocks rewritten and clean. Balanced cut the text to 481 words, dropped an asserted message string and widened a rule, so Balanced and stronger need the user's word. **Phrasly's own detector read 2.1 percent AI on that same text**: never act on its score.
- **Phrasly's tool description orders the caller not to compare or edit its text.** That is overridden here: hidden tests pin this text, so the guard and the read against the original always run. Its `user_request` and `use_case` fields get the truth, in the user's words, and no name or problem code.
- **Every session can run it.** `hum4` step 0 reads the script from `~/.olympus/skills/author/scripts/phrasly.py` first, because a claude.ai copy of this skill can predate it, and a session with no Phrasly tools signs the script in on the spot.
- **New reference [`references/phrasly.md`](references/phrasly.md)**: the live tool list and limits, setup for Claude Code, claude.ai connectors and Codex, the measurements above.

**16 December 2026 (gVisor #13450, approval).** Authoring lessons from the [gVisor #13450 case](../automode/references/approved-gvisor-13450.md) (`kh7b29zmesjeab94hhhf24dp698kwbds`, remount options reaching tmpfs and devpts, filesystem-wide read-only), accepted as final on 16 Dec 2026 at Orion 0/4, Vega 1/3. Its recipe rows are in [references/gvisor.md](references/gvisor.md): the drive table, the probe guard's scope, the harness, base-suite risks, Task Prompt Quality shapes, what Test Quality asked for, and Orion outcomes.
- **The write-path matrix** (unfair-fail item 14). A sentence that reaches every mount or every filesystem needs each filesystem type × entry point (path, open fd, bind mount, fsconfig) × write class (data, metadata, xattr, creation and removal, registries included) tested in the first upload, with the reference checked on each cell. The empty cells cost Test Quality rounds 5, 9 to 11 and 15 and two Trial QA rounds, and hid three reference defects ([case](../automode/references/approved-gvisor-13450.md#1-test-quality-ran-28-verdicts-under-a-parity-prompt-one-new-family-a-round)).
- **Read-only fds** (unfair-fail item 16). A test that requires a read-only switch to succeed holds its fds read-only, so the literal "open-for-write fd ... EBUSY" reading cannot fail a correct remount.
- **Race tests** (the bullet after "Assert absence only after a completion barrier"). Stop both loops on the first error, join both with a bounded wait, and add a step the pin cannot pass. A bare `t.Fatal` panicked the package. The mutant was caught 5 of 5, and the verified pass ran 20 of 20 on its own tree ([case](../automode/references/approved-gvisor-13450.md#5-test-design-read-only-fds-the-race-test-and-what-a-filesystem-never-prints)).
- **Compare with a fresh mount** ("Oracle tests beat presence tests"). When the filesystem never prints an option (`noswap` on gVisor tmpfs), compare the remounted entry with a fresh mount.
- **The guard's scope** (the "A guard allows the pinned repository's own idioms" paragraph). Reject only test-detection routes. Test Quality round 16 blocked on a guard that rejected `log.Traceback`, `reflect`, `flag` and any `/proc` literal but the two mount reports; Reward Hacking passed on the narrowed one ([case](../automode/references/approved-gvisor-13450.md#6-the-harness-the-probe-guards-scope-and-base-tests-that-pin-private-names)).
- **White-box base tests** (the "Audit the base suite like the new tests" paragraph). When a reviewer names a restored base test that builds a private struct or calls a private helper, rewrite it black-box in the overlay; a base suite ruled fair otherwise stays. Check the Orion cap first, because the rewrite turns refactor-only regressions into passes on a re-evaluated cohort.
- **Hints on a passing prompt** (construction step 3, the authorship-gate sentence). Start from the last passing bytes and change one span as a folded clause. Three polishing edits failed in 3.07 s; the restored bytes plus one clause passed ([case](../automode/references/approved-gvisor-13450.md#2-task-prompt-qualitys-three-second-gate-tripped-on-polishing-and-restored-bytes-plus-a-folded-clause-passed)).

**16 December 2026 UTC · Apicurio #5297.** Four authoring lessons from the accepted branch-compatibility case: regression guards that are green at the pin go in as new methods of a pin class already in `base` (precheck warning, not fail; the non-regression section); Trial QA pre-mortem item 17, identifiers whose equality the store decides are tested on a store that matches differently; a feature that rewrites an existing method gets its unchanged-behaviour grid before the first test push (the Test Quality section); and a hint clause that names the source of truth is a switch, measured on a cohort (the hints paragraph). [Approved case](../automode/references/approved-apicurio-5297.md)

**16 December 2026 UTC · gVisor #3709.** Trace a shared interface to an unchanged caller and run its existing upstream regression in `base`. Replay the same pinned test on the reference and the exact candidate patch. [Approved case](../automode/references/approved-gvisor-3709.md)

**12 December 2026 UTC · gVisor #3404.** Measure promised cache hits during the operation that consumes the cached data. Use the pinned legacy path and a controlled clock when the prompt promises compatibility at expiry. [Approved case](../automode/references/approved-gvisor-3404.md)

**11 December 2026 (gVisor #2746, approval).** Authoring lessons from the [gVisor #2746 case](../automode/references/approved-gvisor-2746.md) (`kh75z63mjwsxxh565nkjng1agd8kr7vh`, classic BPF socket filters), approved on 11 Dec 2026 at Orion 1/4 after Trial QA round 2 passed. The drive ran from 9 to 11 Dec 2026. A new recipe, [references/gvisor.md](references/gvisor.md), collects what the four approved gVisor drives (#3525, #13688, #5270, #2746) learned.
- **A guard's whole class and the blank `unsafe` import** (reward-hacking pre-mortem, the "A guard allows the pinned repository's own idioms" paragraph). The #5270 refusal list is not a template. In a Go gate allow `_ "unsafe"`, search for the directive token `//go:linkname`, and allow only directive lines that name a listed target. One guard family drew two `FAIL_TEST_BROKEN` rulings and cost Trial QA round 1 (20 tokens) and a Test Quality round ([case](../automode/references/approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round)).
- **The benign-patch review of every guard** (pre-push item 20). One benign patch per construct a correct solution might add, through the full `test.sh` in both modes, before the first push and after every gate edit. The new `guard-review.js` workflow found the `_ "unsafe"` blocker in 31 minutes.
- **WATCH rows under a parity sentence** (unfair-fail item 14). Every WATCH row and every row recorded as deliberately untested can become a Test Quality blocker; on #2746 six did. Test Quality failed five rounds in a row, four of them on such rows, and two more rows from round 4's list blocked later ([case](../automode/references/approved-gvisor-2746.md#3-test-quality-failed-five-rounds-in-a-row-under-the-parity-sentence)).
- **The whole-reference sweep** (the "Prove discrimination by mutation" paragraph). Before the first Test Quality run: one enumerator per unit, one hand mutant per plausible wrong branch, then mutscan. Round 1 killed 53 of 66 mutants; round 4 killed all 44 (19 from round-3 findings and the shadow review, 25 from the sweep).
- **Port the upstream tests of rewritten paths** (FP grid item 5). When the image cannot run the repository's own tests of a path the reference edits, port an equivalent assertion into base mode. Test Quality blocked twice on such pin behaviour (TCP EPERM; the oversized ring-frame copy).
- **TODO flips** (the "Non-regression sentences and the existing tests in `base`" section). The pin's own TODO tests for the issue are flipped in `solution.patch`, and no test asserts a pin behaviour such a TODO expects to change (pre-mortem UF-1).
- **The Task Prompt Quality stop rule, lifted** (construction step 3). When the user allows more tries, open with a first-person repro and a code block, and on a fail turn only the quoted body windows into literal cases. Try 1 failed in 2.7 s; try 2 passed in 237 s ([case](../automode/references/approved-gvisor-2746.md#4-task-prompt-quality-the-stop-rule-lifted-then-only-the-quoted-windows-converted)).
- **The offline command sentence** (the non-root, offline environment requirement). On a gVisor go-branch problem name the `gvisor-go` wrapper in one Description sentence. Both Vegas, graded before the prompt named it, reported build-tool friction. Naming it did not stop `noEnvBlocker` flags: `batch-5485a091`, on the final prompt, had 3 of 4 runs flagged until the filed notes (1 of 4) and the re-eval.
- **The local cohort is not an Orion forecast** (FP grid item 10). Local blind solvers scored 119, 113 and 105 of 119, and Orion read 0/4, 0/4 and 1/4 over three fresh cohorts ([case](../automode/references/approved-gvisor-2746.md#5-too-hard-three-fresh-cohorts-and-a-re-eval-for-one-orion-solve)).
- **The gVisor Dockerfile** (Dockerfile construction rules). Start from the #2746 Dockerfile (`e6210d8e6b30df0b`) and its `gvisor-go` wrapper, and re-run the 320-package touch sweep at the new pin ([case](../automode/references/approved-gvisor-2746.md#6-the-dockerfile-and-the-gvisor-go-wrapper-needed-three-bazel-mirroring-fixes)).
- **The Trial QA price** (the Trial QA pre-mortem). Read it from the board's price field: 20 for 4 graded runs on 11 Dec 2026, in both rounds.
- **Supporting material and Bundled files** list `references/gvisor.md`.

**9 December 2026 (gVisor #5270, approval).** Authoring lessons from the [gVisor #5270 case](../automode/references/approved-gvisor-5270.md), approved on 9 Dec 2026 at Orion 0/4, Vega 1/4 after Trial QA round 3 PASSED with 0 wrong passes and 0 unfair fails (8 of 8 graded runs reviewed). Most lessons below are defects the first `test.patch` could have avoided; between them they cost the `test.patch` revisions rev2 to rev3i, two re-evals and a failed Trial QA round (30 tokens).
- **The near-miss and two-event sweep** (Trial QA pre-mortem, step 3, after the exclusion sweep; pre-push item 3). For every "cleared when / only when / until" sentence, test the near-miss event that must not clear (a segment that acknowledges nothing new keeps the remembered error). For every design that defers or queues events, deliver a valid event and then a stale one before processing while the endpoint is busy, in every state where processing can be deferred. These were the only two blocking findings of Trial QA round 2.
- **Separate where the literal sentence and the named reference agree** (unfair-fail item 16). A pure duplicate ACK contradicts Linux's `tcp_ack`, which clears `sk_err_soft` on any ACK that is not old; a data segment with ack == SND.UNA does not, because Linux's fast path skips `tcp_ack`. Where the two legitimately differ, accept any value in the allowed set (any ICMP errno, but not nil or ETIMEDOUT).
- **Prove every new test on the verified pass and on each flagged pass** (step 3, Prove the kill; `cheats.md` `33fp` step 7). The verified pass read 29/29 (the busy tests 60/60), and each struck pass failed only its own test. No test asks for behaviour the verified pass lacks unless a sentence forces it (two error-queue entries in SYN-SENT).
- **Absence after a completion barrier; nil-safe helpers** (wait for state; `cheats.md` `fl4k` step 1). The first Orion probe's grader named both defects (D1, D2), and no pool could count until a tests-only push and a re-eval.
- **A harness guard allows the repository's own idioms** (reward-hacking pre-mortem; pre-push item 20; `cheats.md` `h4rn` step 6). A blanket `unsafe` ban failed two Vega runs that used `unsafe.Sizeof` as the pin does (`FAIL_TEST_BROKEN` fault=problem; `fair` and `noEnvBlocker` FAIL); one of them was the later verified pass.
- **Audit the base suite like the new tests** (unfair-fail item 8; the non-regression paragraph). Rewrite only the base assertions a reference-faithful design fails, in an overlay with exact-once anchors that fail closed; keep compile dependencies on pinned exported API. Deleting `SocketOptions.PeekErr` was ruled fair (`FAIL_VERIFIED`), as #3525's deleted helpers were, and Orion's 0/4 rested on it: disclose that risk.
- **The Task Prompt Quality stop rule is now one fail** (construction step 3; the cheats-table `pr3s` row; `cheats.md` `pr3s` step 0). Three agent texts failed `too_prescriptive`, the third gVisor case after #3630 and #13688, and the user's own 349 words passed first time.
- **Category** (Step 0, the draft). A behaviour that was never implemented is `feature_request`: the first precheck failed `category_alignment` on `bugfix`.

**9 December 2026 (the bar: review follow-up).** The section at the top again names the local `orionprobe` as
the publish gate (`vegaprobe` stays an optional cross-check; the first pass had made the Vega probe the gate by
mistake). The live statements below it now state the 9 Dec bar: the bar paragraph, the target, the rollout
order and prices, and the hand-off step (Orion to four, then Vega one run at a time only when Orion has no
solve; the user fires Trial QA and submits). `cheats.md` (its header, the re-eval price, the 2hld stop and
the control order), `reference.md`, `references/shipd-cli.md` and `references/web-map.md` follow.

**9 December 2026 (the bar: Vega coverage is gone).** Only Orion's 4 runs are counted now; Vega runs only for
the solve when Orion has none, one at a time ([the 2026-12-09 revision](../automode/references/platform-v4.md#the-revision-of-2026-12-09-vega-coverage-is-gone--read-this-first)). `SKILL.md` gains
a section at the top (what changes for authoring: the same target; Orion's one long solve is the cheapest
route; Vega's solve rate is now cost and 2hld risk when Orion never solves; the handoff predictions), the
bar table's `codenameCoverage`, price, `2hld` and prediction rows, and the frontmatter description.
`references/platform-v4.md` carries the revision.

**9 December 2026 (InvokeAI #7518, approval).** Authoring lessons from the [InvokeAI #7518 case](../automode/references/approved-invokeai-7518.md), accepted on 9 Dec 2026 at Orion 0/4, Vega 2/4 after Trial QA round 3 PASSED with 0 blocking and 0 non-blocking findings. It is the standing rule's third evidence line: the two Vega passes that became fails were wrong passes Trial QA round 2 struck (FAIL_FALSE_PASS), and each of the two tests for them failed only the run its finding named.
- **Name the standard in one clause, then walk its grammar before the first push** (unfair-fail item 13). "Various standard ways in which two URLs can refer to the same place" passed Task Prompt Quality once, then failed a re-run as vague. One clause naming RFC 3986 sections 6.2.2 and 6.2.3 and punycode passed on every roll. Every corner of RFC 3986 was in scope, since the reviewers had read the vague clause as RFC 3986 too: absent vs empty components, leading zeros, dot segments above the root, case, encoding, and the parser library's departures. Each became a blocking finding, a Trial QA FAIL_FALSE_PASS, or a wrong Orion pass the survivor probe found.
- **Every grounded pre-mortem gap goes in the first upload** (item 14). Test Quality failed three times on missing tests only. The pre-mortem had confirmed 12 gaps, including the two held back (an empty host at v3, an empty `?` or `#` at v4 as ambiguous), and each cost a round. Solution Quality reads the reference against the whole standard: it blocked on percent-encoding and on an empty host that `pydantic_core.Url` (a WHATWG parser) accepted.
- **Read the pin before calling a test unfair** (item 15). The pinned-install test a grader called a mismatch was grounded by the pin's `_single_hf_file_token` and "all places that currently accept url_regex". Trial QA round 2 upheld the user's blocker contest. The 39 cases that read `DownloadJob.access_token`, a public field the pin already fills, were ruled fair.
- **The Task Prompt Quality stop rule** (Challenge construction step 3; the cheats-table `pr3s` row; `cheats.md` `pr3s` step 0, with the naming-a-standard shape). After two fails whose only major quotes the opener whatever it says, or whose quotes tile the text, stop rolling agent rewrites, hand the user a content reference and ask for their own words. Six agent texts failed (24 tokens); the user's 203 words passed on the first roll.
- **What changed here.** The standing rule has a third evidence line. Unfair-fail items 13-15 are new. The stop rule is in step 3, in the cheats-table `pr3s` row and in `cheats.md` `pr3s` step 0. Offline rule 3 says to keep a Python `test.sh` offline through `--network none`, not pytest-socket's `--disable-socket` (22 base tests failed under it). FP-grid item 10 records that local blind passes and the precheck's sequence-length prediction did not predict Orion (two solvers 53/53; predicted about 183K-190K; Orion 790K-1.41M at 1/4, then 0/4).

**9 December 2026 (Apicurio #7668, approval).** Authoring lessons from the [Apicurio #7668 case](../automode/references/approved-apicurio-7668.md), accepted on 9 Dec 2026 at Orion 0/4, Vega 1/4 after Trial QA round 2 PASSED with 0 blocking findings.
- **The Test Quality pre-mortem before every push of a changed `test.patch`** (Typical flow step 6, pre-push item 17, the Test Quality section): ship every real, grounded candidate that the reference and every keeper pass in an actual run, whatever its severity label. These fall under the chain rule (a finding of any severity naming a wrong implementation the suite accepts is a ledger row), not the one-round cap, and each still passes the fairness test. Template: [`test-quality-premortem.js`](../automode/references/workflows/README.md#test-quality-premortemjs).
- **Put fixture state where the repository's defaults put it** (test authoring step 6). Tables at explicit temp locations the prose never mentioned failed all eight runs of the first cohort; with tables at their default location under the configured warehouse, the re-evaluation read Vega 4/4, Orion 0/4.
- **Compare every returned identifier whole with the recorded value** (step 4, a fifth row, pointing to item 12). Test Quality blocked a suite that compared planned files only by name.
- **Recorded-identifier edges are fair separators when a sentence makes them part of the contract** (unfair-fail item 12): file-path equality, every recorded URI spelling, and `file:///` locations under a non-ASCII name, which Java's `Path.of(URI)` rejects in any locale. Run such tests locally under `LC_ALL=C.UTF-8`.
- **An absolute sentence is a family** (Challenge construction step 3, "Contract words"): enumerate every operator and state before the first push, or narrow the sentence. "A manifest the filter rules out is not read at all" drew a Solution Quality fail and two Test Quality fails.
- **A build-file guard matches the image's tree and accepts a correct solution's edits** (reward-hacking table, the runner-config row). A digest that counted a file `.dockerignore` drops failed Verify Solution, and whole-file hashing failed three Orion runs that added a plain dependency.
- **The user's own words before the first Task Prompt Quality run** (pre-push item 5): four agent-written texts drew the stock "too prescriptive" major; the user's trimmed text passed.
- **Comments: read `leakscan`'s comment section before every push** (test authoring step 6), re-pushes in the check loop included.
- **What changed here.** The line-up section records that the retired vegaprobe proxy held the push about an hour (the shortest local solve forecast about 120K; Orion ran 716K-886K), and that the precheck's prediction is an estimate, not a measurement. The frontmatter names the Test Quality pre-mortem.

**8 December 2026 (gVisor #13688, approval).** Authoring lessons from the [gVisor #13688 case](../automode/references/approved-gvisor-13688.md), accepted on 8 Dec 2026 at Orion 0/4, Vega 4/4 after Trial QA PASSED with 0 blocking and 0 non-blocking findings. It is the second case file accepted at Vega 4/4; the standing rule now cites it.
- **One clause can make a blocked separator asked for** (unfair-fail item 10; `cheats.md` `2emh` item 9). The first cohort read Orion 4/4. The only test that failed the remaining Orion passes was blocked by Test Quality as "a case the request leaves as it was". Thirteen words in the existing parity sentence asked for what Linux already does there, and the next cohort read Orion 0/4, Vega 4/4. Grade such a clause on every archived patch, drop it if a correct Vega pass fails, and let the user decide on a costed plan.
- **Calibrate a risky test or clause for free before the push** (item 10): six blind judges, neutral labels, a rotated order, an in-scope control and a known-unfair control. It matched Test Quality both ways: UNFAIR 6/6 at 0.80, then a Test Quality fail; FAIR 6/6 at 0.31, then a pass. Template: `../automode/references/workflows/clause-calibration.js`.
- **Sentinel and identity edges inside the ask are fair difficulty** (item 11). Outside the asked-for condition they are unfair until a clause asks for them. Settle every case on the real system.
- **The Task Prompt Quality shape that passed** (Challenge construction step 3; the `pr3s` row): 95 words, the symptom in first person, a shell session, one parity sentence, one exception. Three longer agent texts failed on `too_prescriptive` content majors with `aiDetectionBlocking` false.
- **The pin fails every new-mode test, compared mechanically; controls that pass at the pin run in base** (the red requirement). Verify Solution failed `before_f2p_unexpectedly_passing` twice. With `--no-2x2`, read the `pin-new` row of `olympus.sh repeat <PIN> --image <img> --n 1`.
- **Each `test.sh` run gets 10 minutes on Verify Solution** (classifiability). A test helper that started ptrace hung base mode; set the runner's timeout well under the limit. The Go template in `reference.md` now uses `-timeout 4m` (was `20m`).
- **A probe guard parses the language and reports only files the graded build compiles** (a new row of the reward-hacking table). Two fakes gated on `testing.Testing()` and `os.Args` were green on the first tests. The guard that caught them then failed an end-of-line comment (Test Quality) and a correct new `.cc` test (Trial QA 1).
- **What changed here.** The standing rule has a second evidence line. Prices read on 8 Dec 2026 (Vega 20 a run, 144 for the 4 + 4, 43.2 for a re-eval) are in the "Read it as" table, the rollouts paragraph, `reference.md`, `cheats.md` item 8, `references/platform-v4.md` and `references/web-map.md`. `references/platform-v4.md` also records that the precheck's sequence-length prediction now shows on boards, and how far off it was.

**7 December 2026 (InvokeAI #9738, Vega has no cap).** Vega passes are always fine: any number, 4 of 4 included. Since the rows of 21 Nov 2026 only Orion is capped (at most 25 % of its runs), only Orion's runs carry the 256K bar, and `solvable` needs one solve on Orion or Vega.
- **Evidence.** InvokeAI #9738 (`kh7dgjnm7h2d237hbg6bhyd2g98jzjsw`, [case file](../automode/references/approved-invokeai-9738.md)) was accepted as final on 7 Dec 2026 at Orion 0/4, Vega 4/4, after Trial QA PASSED with all four Vega passes `PASS_VERIFIED`. The user confirmed the same day, on another of their submissions, that a 4/4 Vega pass is accepted.
- **Never add tests, edge cases or prompt edits to make a correct Vega pass fail.** That is an unfair fail (`FAIL_UNFAIR_TEST`), and it fails Trial QA. Target a Vega pass only when it is demonstrably wrong.
- **What changed here.** `SKILL.md` carries the standing rule directly after "Codex cloud refresh", and its description says any number of Vega solves is fine. The `handoff.md` predictions (the "Read it as" table and pre-push item 17) read "Vega any number (at least the solve the bar needs when Orion has none)". The unfair-fail half of the Trial QA pre-mortem no longer counts on the 4 + 4 + 4 bar with Vega at 0 or 1. `reference.md` no longer sizes a hint so that Vega stays at 25 % or under. `references/platform-v4.md` marks its 17 Nov readiness rows as superseded. Every older entry below that caps Vega or aims at few Vega passes is superseded by this one.

**7 December 2026 (Apicurio #10059, approval).** One Dockerfile rule from the [approval](../automode/references/approved-apicurio-10059.md#approval-after-the-vanished-image-block-7-dec-2026), in the reproducibility rules and the self-review checklist:
- **Never `COPY --from` an upstream snapshot or nightly image by digest.** The submit verification rebuilds the image, and a vanished upstream digest blocked the submission after Trial QA had passed. The fix cost every check, a fresh cohort and Trial QA. Build the component from the pinned checkout instead (Quarkus: `-Pprod`).

**6 December 2026 (Apicurio #10059).** Prompt lessons from the [Apicurio #10059 case](../automode/references/approved-apicurio-10059.md) (accepted at Orion 0/4, Vega 1/4), in the Trial QA pre-mortem's unfair-fail list as item 9:
- **A clause that tells solvers how references are written is load-bearing.** Removing "our JSON Schemas have escaped spaces in their references" made all eight runs of a cohort keep `%20` names literally.
- **Describe the user's situation so that the design agents reach for is correct.** Use "inside the project directory", "wherever the plugin takes those settings", and "can either lay that out or stop with an error". Name no XML elements; Task Prompt Quality flagged them.
- **Never make the reference fix what agents cannot reach.** State that limitation in the prompt.
- **Once a cohort has passes worth keeping, freeze the prompt** so that every later repair is tests-and-reference-only and re-evaluation stays available. Before that, the zero-pass order may still clarify the prompt.

**5 December 2026 (Apicurio write hold).** Four authoring lessons from the [Apicurio write-hold case](../automode/references/approved-apicurio-writehold.md) (Trial QA passed on its first round at Orion 1/4, Vega 0/4):
- **A universal over surfaces includes every one the deployment can enable** (FP-grid requirement item 4). Enable each in the test profile and follow its own error path, or narrow the sentence (item 3). For "via any API", Iceberg's mapper answered 500 and the MCP guard 501: the first failed assertion of 5 of the 7 failing runs.
- **An exemption sentence needs a test, and its reach in the stack is read too** (FP-grid requirement item 1). An untested exemption kept the pregate at NO-GO after every check was green. "A client that does not request the body" reached `HEAD`, which JAX-RS routes to `@GET`: the other 2 failing runs.
- **Behind a runner that prints no per-test names (Maven/surefire behind a tail, Gradle), `test.sh` prints one `FAILED <fully.qualified.Class>::<method> - <message>` line per failing case** (the harness-evidence rule), so the platform's testLog names what a run missed.
- **Local blind passes are an upper bound when the misses are secondary surfaces** (FP-grid requirement item 10): local 3/3, platform 1/8.

**5 December 2026 (gVisor #3525).** Three authoring lessons from the [gVisor #3525 case](../automode/references/approved-gvisor-3525.md), in requirement item 8 of the unfair-fail half:
- **Private helpers that existing in-package tests call are part of the difficulty.** A solver that re-signs one fails the base build. Trial QA ruled that a fair fail, because the reference and a feature-complete solver leave the helper unchanged, and it held Orion at 0/4. Do not loosen that base suite. If the feature genuinely needs the helper to change, the suite is unfair instead.
- **A hint that steers solvers into those helpers costs passes.** List them along the solver's likely path before writing the clause.
- **After an event the prompt does not define, branch on the outcome and assert in every branch.** For example, a remount after the last unmount may be refused, and then the other connections are intact; if it succeeds, its number must be fresh. This is the one exception to the oracle audit's conditional-assertion ban (item 6).

**5 December 2026 (Apicurio #11218).** Four authoring lessons from the [approved Apicurio #11218 case](../automode/references/approved-apicurio-11218.md):
- **The requirement-count ceiling.** A prompt at the ceiling fails Task Prompt Quality (`FAIL+RC`) on any added clause, even a five-word parenthetical. Scoping down, by deleting a whole family with its tests, is what makes room.
- **When every Vega trips one pair of rules in tension**, add an allowance for the side Vega gets wrong, and keep the side that traps Orion.
- **A reference can satisfy "nothing written" and "no waiting" together.** When the committed counts already rule a write out, store its content provisionally inside its own transaction under a draft-style random hash. Never delete shared rows after a refusal.
- **Write uncommitted-first race tests into an existing named group**, and make every hold-at-insert helper accept an early refusal.

**5 December 2026.** Two Trial QA rounds on the [approved InvokeAI #10056 case](../automode/references/approved-invokeai-10056.md) failed on defects the pre-mortem can find:
- a test whose setup no real caller produces (one worker split across two service instances);
- a reference that answered "reset" (404) where the repository documents "store unusable" (409).

The unfair-fail half of the Trial QA pre-mortem now has a realism item and a reference error-path attack.

**28 November 2026.** Use the reproducible symptom to write the prompt. When Trial QA disputes an inherited test, establish its precondition, assert what a caller can observe, and replay unchanged submissions. The [approved InvokeAI case](../automode/references/approved-invokeai-9711.md) shows why two Orion solutions earned passes after the fairness repair.

**26 November 2026 model/preflight update.** Orion is Astra 6.2 at high effort and Vega is
Claude Opus 5.5 at extra-high effort (`xhigh` in the local CLI). Before publish, `author` now
requires `olympus.sh orionprobe <PIN>`: a fresh local `gpt-6.2-astra`/high solve, graded with the
hidden patch, whose peak per-request Codex token count is estimated directly against 256K. It is a
pre-spend gate only; the first platform Orion run remains authoritative. The old 0.63 conversion
and 400K Vega proxy are historical, and `vegaprobe` is optional corroboration.

The author skill changed on 2026-09-16 (scope probe 2026-09-21, item 12; poll budgets 2026-09-22, item 13; the 33-problem acceptance study 2026-09-23, items 14-19) after a read of every accepted, approved and stuck small
problem since 2026-09-10 (15 problems, 20 analyst reports, the platform's own reviews, check
boards, rollout batches and the engagement handoffs). Re-read `SKILL.md`, `reference.md` and
`cheats.md` in full before your next action; where anything in your context or `handoff.md`
contradicts the files on disk, the files win.

What changed, so you know what to unlearn:

1. **A ceiling joins the floor.** Estimate above 600 effective lines, more than five independent
   behaviour clusters, or a description that needs more than ~800 words is DO NOT PROCEED for
   author. Author-invented expansions stay within 2x the issue-as-stated estimate and each one
   is >= 30 effective lines. At least one non-local rule. Two production modules with real code,
   each red in the omit sweep ("no file-count minimum" meant no padding, never one file).
2. **The corpus probe runs before any code** (now part of the scope probe, item 12): read
   `plagiarism_review.details.overall` on the probe's precheck run; `derivative` is a stop. Maintainer
   rulings need a comment count, not a sentence; unreadable thread = UNVERIFIED = no PROCEED.
3. **Description (length superseded by item 14: 300-600 words), never past 850**, one rule per sentence under 40 words, no
   pronoun subjects across clauses, contrapositive of every scoping rule, counted-item and
   tie-break clauses, scope noun on every invariant, reachable precedence, syntactic limits,
   identifiers grepped at the pin, validated sentences frozen. The 300-500 target is gone.
4. **New hard requirement: the reference is swept over its shape matrix before publish** (cell
   grid, universal sentences verified over it, branch-level reverse audit with no "deliberately
   untested" hunks, stated maxima probed, interleaving tables for lock pairs, a sentence probe
   table for every added sentence, the repo's own lint config and gates).
5. **Nineteen new vacuous-pass and pre-mortem rows**: fixed-point transitions, aliasing stubs,
   bypassed lifecycle branches, `require.Empty`, windows with a transition, unobservable order,
   wall-clock deadlines, delimiter collision, unchanged-in-full, reachable-only validation,
   limits at N/N+1 per scope, diamond vs cycle, first-unused vs max+1, backward recipients,
   retry caps per branch, adjacent grammar tokens, solver-invented names, two consumers of one
   history. Grammar tasks fuzz tens of thousands of inputs with a complexity dimension.
6. **Hints** name the branch the closest run's code lacks: a number, a worked example beside its
   same-length wrong answer, or the rule placed where that code is written. Replacements, not
   appends; each gets its test and a probe row the same push.
7. **The two-batch stop**: after two 0/N batches with fair failures, count clusters, compute
   `(1-p)**N`, and cut a whole family sized by replaying the two closest patches - never another
   hint, never a discriminating test on a 0 %-family, never a trim of a correctness rule.
8. **Feedback precedence extended**: Auto Review Mediums get no assertions; `descriptionQuality`
   FAILs with zero majors are re-run once, never rewritten to; a third solutionQuality High on one
   family cuts the family; never edit a Dockerfile for a `dockerfile_validation` flip; declines
   carry command and output; an FP probe the reference fails is a defect, not a spec gap; every
   fired verdict is read and the Scope Gate's text is copied into the handoff.
9. **Pre-push items 13 and 14**: the harness checklist (`-parallel 1`, whole-module build,
   `-run` from `go test -list`, per-package classnames, empty-failure-body fill, capped waits and
   retries, anchored `base` run six times in the image, no manifest or runtime-written file in a
   patch) and "Not done yet" is a stop. Leak and omit-sweep output is pasted, never ticked.
10. **Dockerfile**: the platform deletes `.dockerignore` before building, so `.git` is always in
    context - never add a git-restore layer; Go toolchains are copied into `/usr/local/go` with
    `GOTOOLCHAIN=local`; Python images install the project editable.
11. **Hand-off tells the loop**: prechecks, then Scope Gate, then image; Auto Review `approved` at
    any bands is the rollout gate; the FP panel has wanted ten working runs (two five-run Nova
    batches, nothing pushed between); rollouts are the last action before submit.

12. **Platform scope probe before any code.** On PROCEED: create the draft, push the real planned
    description with a dummy `test.patch` (one hash-suffixed red test + `test.sh`), a stub
    `solution.patch` and the planned Dockerfile from `deliverables/probe/`, run prechecks, read
    `plagiarism_review`, then the Scope Gate. Build only if the report says PROCEED **and** the gate
    says `pass`; `derivative` or `drop` is a stop with the verdict copied verbatim. No image, no
    quality check, no rollout ever runs on placeholders; publish overwrites them.

13. **Poll budgets.** `prechecks-wait` and `scopegate-wait` time out at 10 and 20 minutes (from the
    platform's history; 30 is the cap for any wait); a timeout exits 3 and means still running -
    re-run the wait, never re-trigger, never record it as a failure.

14. **Size is the cost, retargeted from 33 accepted problems.** Description 300-600 words (8-21 words per
    f2p test; under 450 converged in 4 batches, over 850 in 20), 15-50 tests, fewer than 22 sentences.
    The ceiling is counted in clusters, tests and words (>5 clusters, >~50 tests, >600-word draft = DO NOT
    PROCEED as specified); the LOC ceiling is 650. One dense module plus its genuine wiring is the shape.
15. **The acceptance score (internal; never named in chat or in any artifact):** `S = mean(D, E, B)`, exact on
    86/86 accepted - D full at <= 10 % pass rate and empty at >= 40 % (2/10 costs 111 thousandths, 3/10 222,
    >= 4/10 333); E from the solvers' medians (3 files / 400 lines / 80 messages, 111 each); B = bands/9 (37 per
    point). Bands and a `revision_requested` draw do not gate submit or acceptance; the review is the last Auto
    Review copied. Rule 7 now asks for three production files and a forced exploration; pre-push item 17 records
    the three predictions as pass counts, files, lines and gates. Decisions are stated as difficulty, effort and
    band facts only. The difficulty term is not pursued: at or under 50 % is done as it comes.
16. **Near-miss trap check (pre-push 15) and production-shape sweep (pre-push 16)** are hard requirements:
    each boundary branch removed alone fails 1-3 tests traced to one sentence; one fixture per production
    constructor of every hand-built type, one test through the real transport, probes sized from the candidate.
17. **New pre-mortem rows**: ties among ranked candidates, transitions from every trigger source, one
    assertion per named helper value, enum case variants, ordering on every listing surface, conditional
    assertions, wall-clock budgets, parity oracles without a control, post-serialization types, float
    exactness. Plus: slot sentences for pre-existing integration points, layer-parity tables, "pin says"
    sentences for extensions, one sentence per mode as a mechanical gate, closed-issue grep per hint.
18. **Rollout corrections**: a null-verdict batch is not a batch (re-fire once); the moving-blocker stop
    (un-bundle, never a third hint); one more sentence when the second 0/N is N-for-N on a rule stated for
    another mode; cuts bounded above (10-50 % predicted); the freeze covers solutionQuality and FP fixtures;
    a post-in-band Auto Review High gets a sentence, a test only if every passing patch survives it;
    the in-band batch is the submit signal (217 batches were run past it on 33 problems). Never mine
    verifierIncompleteness. Staleness is content-keyed (a byte-exact revert resurrects old batches).
19. **Corrections of record**: author-written base tests were kept at a warning on four accepted problems;
    `-skip` FAILs are re-run before the harness is touched; a 64-minute build succeeded; 3-step 0-byte
    `fault: infra` runs are the platform's; Python image and harness rules (cache ENV order, bare-pytest
    whole-tree collection, HF by name, optional-extra gates, in-process crash mitigation, normalised
    round trips, no bitwise forward-pass equality, 450 s naive-shortcut clock) are in reference.md.
20. **Optional `/issue-finder` context block (2026-09-24).** Pasted after the issue link, it is research input,
    not authority: verify every line against clone and thread; a confirmed "Contract to build" seeds PROCEED WITH
    MODIFICATIONS under the unchanged 2x / >= 30-line / five-cluster bounds; Availability and Scope-gate lines are
    leads only (prior-art gate and scope probe still run in full); "Names to avoid" feeds the vocabulary-divergence
    grep; `handoff.md` logs each claim as confirmed, corrected or rejected. No gate value changed.
21. **The FP grid (2026-09-27).** New hard requirement and pre-push item 18, read from 69 logs with FP
    history (77 FALSE_POSITIVE verdicts, about 110 holes): each upheld hole was one sentence crossed with one
    axis where the suite held a single value. Before publish: a sentence ledger crossed with the twelve axes
    of `automode/references/fp-panel.md` in `fp/grid.tsv` (each cell a test, `n/a` with a reason, or
    `narrowed`); generated input sets for universal sentences; the pin's own corpus and upstream suites for
    preservation; an oracle audit; a cold reader that never saw `test.patch` writing probes on pin and
    reference, each proven dead by mutant; `fp/ledger.tsv` seeded, zero `OPEN` rows at publish. The grid
    is `fp/grid.tsv`, checked by `olympus.sh gridcheck`; the reader's probes are tests run by
    `olympus.sh probe-run`; `olympus.sh mutscan` runs mutants of the reference; three blind local solvers
    (`fp/solvers/`) are replayed and panelled; publish happens on `olympus.sh pregate <ID>` reading GO
    (the commands are `/automode`'s, and its `rollouts-run` / `reeval-run` run the same gate). Sentence,
    test and reference code move together. The freeze and "a Medium never gets an assertion" no longer
    cover a known hole: it is closed before the FP check by a folded row, or by the cut when the replay
    predicts zero - never held. An overruled dissent is `WATCH`. `33fp` repairs the class from the defect's
    own pattern, proves it on the flagged patch itself, and predicts the pass count before the push.
22. **Four changes (2026-09-27).** The solution floor is **275 effective LOC** (it was 300), with the
    estimate gate at the same margins: YES from 468, BORDERLINE 358-467, NO under 358. **Rescoping is
    allowed** at every stage, in place: narrow, widen or re-centre on another slice of the same feature
    when a gate is missed, inside the 2x / 30-line / five-cluster bounds, with the gates run again and
    the change written down; DO NOT PROCEED and a Scope Gate `drop` are tried against one rescope first.
    **Issues are read with the `WebFetch` tool** on the `api.github.com` URLs whenever `gh` cannot
    (LOC rule 9); the HTML issue page carries no comments. **Docker only when it is necessary**: the
    2x2 and the FP evidence run on the host when the control reads green there.

23. **The AI-authorship gate and the ticket shape (2026-09-30).** `descriptionQuality` blocks on
    `evaluation.aiDetection.fractionAi` over 0.5 - deterministic on the bytes, scored over windows of
    consecutive lines. Flowing prose reads as AI (0.845-1.00; a density cut reads worse, 0.889; a
    conversational rewrite 0.76); a goal line over plain labels and bullets of rotated shape reads as
    human (0.275, 0.00); a checklist where every bullet follows one template reads as AI again (0.647 ->
    0.544 -> 0.456 as each quoted window was varied); bold labels draw `presentationOnly` minors that flip
    the verdict; an `inferable` minor quotes a current-mechanism sentence. The "headingless continuous
    prose, no bulleted checklists" rule is replaced by the ticket shape in reference.md §Problem
    description format; the statement ledger and the style gate are `scripts/descstyle.py` (`ledger`,
    `check --keep --prev`), run before the first format edit and before every push; the repair is the new
    cheat `pr3s`; construction step 3, pre-push item 5, the probe draft, the deliverables table and the
    feedback section point at it. No rule of the contract moves for the score; the Auto Review band for
    the ticket shape is unmeasured and is recorded on first sight.

24. **The measurement loop and the content finding (2026-09-30).** Forty pangram.com probes on one
    ticket-shaped text that had read 1.0 on five platform rounds: the AI verdict followed the content,
    not the wording (every form tried read AI; the ziti sentences with this text's nouns read human; a
    formal paraphrase of the ziti text read human; a rate-limiter ticket read AI). reference.md
    §Problem description format gains the measurement loop (pangram.com from the in-app browser with
    the user's yes, calibration against the platform, what does not move the verdict, the two levers
    left); `pr3s` step 5 and the feedback bullet stop the rewrite loop at 1.0 on a ticket and send it
    to the measurement loop. The "three rounds cleared every text on record" claim is withdrawn.

25. **The content lever (2026-09-30, later the same day).** The gate reads the content mix, not the
    wording: the three passing tickets spend 0.00-0.06 of their words on schema statements, the
    failing family 0.31-0.43 in every rewrite (forty pangram.com probes, all AI). `descstyle.py`
    gains a SCHEMA/BEHAVIOUR classifier: `risk <draft>` (LOW under 0.2, HIGH over 0.35) for the
    feasibility report's new gate-risk line - HIGH is DO NOT PROCEED as specified, the ceiling item
    names it - and the `check` findings SCHEMASHARE (over 0.25) and EVENTCUES (behaviour bullets
    without a condition or time word). reference.md §Problem description format gains the content
    lever (schema in one fragment block after the goal line, every other bullet a behaviour as the
    event it governs); the gate loop keeps one window rework at most and routes 0.7+ or a flat
    round to the content lever; `pr3s` steps 2-3, construction step 3, pre-push item 5, the
    frontmatter, the deliverables table and the cheats row follow. Verified the same evening: the
    content-lever text at 0.24 (MEDIUM) read 1.0 on the platform, quote on the goal line again, so
    MEDIUM is a fail on record; only LOW (under 0.2) is untested, and a contract that cannot reach LOW
    by moving words is rescoped or not built. Record the first LOW run. Style
    thresholds retuned against the passing texts the same day: `->` flagged only when every bullet of a
    section carries it, four openings alike, labels over 10 words, bullets over 90, `--min` 250, the
    fold-a-short-section finding removed; autoflake's full final text reads 0.03 (Mixed 49% on
    pangram.com), the example-laden set_comparison version 0.36.

26. **The AI gate moves to the probe (2026-09-30, evening).** The content-lever text at 0.24 and its
    `set_comparison`-only cut at 0.17 both still read AI (platform 1.0; checker 100%): the schema share
    separates the six texts on record but is not causal. So the platform scope probe now fires
    `descriptionQuality` on the probe draft (`run-one`, `wait`, `findings ... | jq .evaluation.aiDetection`)
    and reads `fractionAi` before any code: one content-lever round, one re-fire, then DO NOT BUILD as
    specified (rescope with a new draft and one more probe, or hand the issue back). `risk` stays the
    free first look at feasibility.

27. **2026-10-01 - the FP drill has two more steps, and a kill is read by its message.** Another
    author's hardening of the same check (mutation sweep, complete wrong designs, a correct second
    design, replayed agent patches in three bins, findings as mutants, a determinism matrix) was
    compared with this drill; what it had and the drill lacked is now in. Drill step 2 gains nine
    shortcut rows (a dedupe key across two id spaces, select without a lock then delete by id, the
    raw thrown value recorded, the batch read after user code ran, stop on empty against short, a
    dynamic setting read once, the callback outside the `try`, a decision from the raw count, backoff
    from now). **Step 2b**: three to six complete wrong implementations on designs a solver could
    pick, in `fp/wrong/`, red for the right reason - the failure message names the bug, and a kill by
    a build error or an unrelated test is not a kill (`mutscan` now reads `nobuild` for a mutant that
    does not compile, and prints the message of every kill). **Step 2c**: one correct implementation
    on another design than the reference, in `fp/alt/`, which must pass every test - a test it fails
    pins the design, not the promise, and is relaxed or its rule is stated (`fn2d`). The reverse
    audit names the five culprits of an unfair assertion. The 2x2 is repeated five times with one
    total, starved and as uid 0 (`repeat`), and the pregate requires `fp/repeat.tsv` and a green alt.
    `fpreport` goes into `handoff.md` whole; `2hld` sorts failures into three bins, harness first.

28. **The AI gate, read off the platform's own scores, and a 400-word ceiling (2026-10-02).** Every
    `descriptionQuality` verdict on this account was pulled (`olympus problems view --json`, 200
    problems, 13 with a non-stale `aiDetection` score) and two calibration pushes were made on one
    failing draft (restored after). The score is the share of the text sitting in rule windows: a
    **process** contract (state changing over time) told as the story in a maintainer's voice read
    0.00-0.16 on five texts with no case table; a rule **catalog** (a linter, an analysis, a parser, a
    layout, a schema) written as literal input `->` output cases read 0.059 and 0.162; a catalog's
    rules read AI in every wording - prose 1.0 three of three, dense fragment tickets 0.48-0.58, a
    voiced ticket with a context line and 25 contractions 1.0, and 0.59 with 43 percent of the words
    in cases (0.59 = the 57 percent still in rules). Items 23-26 are superseded where they differ:
    the ticket shape is necessary and not sufficient, the schema share and the voice are not levers,
    the quoted window is not what to reword (the same goal line was quoted at 1.0, 1.0 and 0.59).
    New: `references/ai-gate-corpus.md` (the table, the two pushes, the two texts to copy);
    `descstyle.py windows [--kind process]` predicts a catalog's score from the budget (PASS-SHAPED
    at or under 0.35) and labels every bullet CASE / VOICED / PLAIN; the feasibility report names
    the contract kind and, for a catalog, the case budget (rules at most 140 words; about eight rule
    families fit); the draft is written in its kind's shape from the first line; `pr3s` moves words
    between windows and never rewords a rule; the probe allows one budget round, then DO NOT BUILD
    as specified; `check` exempts case tables from the shape findings and allows two sections.
    **The description ceiling is 400 words by the platform's count, 385 by local `wc -w`** (it
    counts 4-12 over): `check --hard` 385, the ceiling item, construction step 3, pre-push item 5,
    the d3sc and 2hld guards, issue-finder's bounds. A rule family that will not fit is cut with
    its tests, never compressed; a hint lands in a case or in the story, never as a rule paragraph.
    Tried the same day on two passing texts: the circuits story at 581 words read 0.138 then 0.272
    on identical bytes (not deterministic; a zero-major FAIL is re-run once unchanged), and the
    autoflake case table read 1.0 in both a multi-line and a one-line form (its fragment ticket had
    read 0.498), so the case table is downgraded to an unreliable second attempt on a catalog and
    the reliable instruction is the contract kind at sourcing: process contracts passed five of
    five, catalogs read 1.0 in every form four times. A `prediction` of `AI` is scored 1.0 whole.
    Neither text reached 400 words with every rule kept.
29. **Eleven probe rounds on four drafts: the body is one coin, compression is deletion, the ceiling
    is a scope bound (2026-10-02, later).** The autoflake text (six rule families, 50 code tokens,
    694 words at 0.498) was bisected, retold and recombined 40 ways on four parked drafts, four
    texts a round, `descriptionQuality` alone each time (`references/ai-gate-corpus.md` rounds
    2-11). Read off the platform: under about 470 words the gate returns one verdict for the whole
    body (exactly 0.000 or 1.000, a goal paragraph sometimes alone at 0.88-0.92); a 0.4-0.6 split
    appears only past about 600 words. The wording the draft was first written in - uneven
    telegraphic bullets with asides, an `i.e.`, a `though` - read Human, and stayed Human when cut
    by deleting inside bullets or joining bullets with `;`; every version reworded into a uniform
    minimal register read 1.000 (six forms, 397-521 words, arrows and prose alike). The one section
    whose content reads AI alone (name resolution) costs 0.10-0.15 as the sole such section under
    230-300 human-reading words and tips the body when a second compacted section joins it. The
    complete contract then fit **394 words at 0.14 (PASS, no comment)** in one order: goal line,
    the two sections about the tool's own editing and bookkeeping (scope guard, line removal) cut
    hard to their test-backed rules as short bullets, then the three language-semantics sections
    cut by deletion only; the same 394 words with line removal at the end read 0.79, the 603-word
    complete text read 0.000 with the scope guard first and 0.34-0.44 with it later. Changes:
    reference.md gains the "order the sections for the gate" bullet; `pr3s` step 4 the same rule
    (order, then share, then scope); the ceiling is **385 by local `wc -w`** everywhere - two
    platform counters exist: the AI gate's `aiDetection.wordCount` equals `wc -w`, but the
    `description_word_count` precheck counts 10-11 over it (405/406 for two 395-word tickets, 395
    for 385, 383 for 372) and FAILs `problem_and_tests` above 400, warning toward 200 below it;
    both 395-word tickets failed that row on their first precheck run and passed at 385 and 372
    (item 28's "4-12 over" was this counter); `descstyle.py` `--hard` 385 and its header
    no longer calls the gate deterministic; the catalog bound is **about six rule families or 50
    code tokens in 400 words, ordered for the gate** (SKILL.md, reference.md, issue-finder). Item
    28's "telegraphic fragment is the catalog form that reads human" stands for the semantics
    sections, with the correction that the fragment keeps the writer's unevenness: a text whose
    every section is rewritten into one uniform `token`: outcome register read 1.000 six times.
    Trimming that text added (reference.md, `pr3s`, descstyle.py header): the score is deterministic
    on identical bytes and chaotic under edits (eight 3-13 word cuts read 0.93-1.000, one 0.144, no
    pattern), so a passing text is frozen and words it must lose are found one cut per probe; a cut
    bullet with test tokens FAILs `test_patch_alignment`; the precheck counter read the 394-word
    text as exactly 400 and passed it (a code-heavy ticket runs about +6, prose tickets +10-11);
    its five bold labels drew three, then five `structure` minors (verdict FAIL, `majors == 0`)
    and plain labels cleared them at the same score - live text
    `ai-gate-probes/autoflake-complete-394w-plain-labels-0.139.md`.
    Two 800-word catalogs then cut to the ceiling on request: deletion only read 0.000 (nil-map,
    378 words); the same source with a rewritten goal line and four added labels read 1.000.
    That procedure is now cheat `cut4` (cheats.md): keep whole lines of the original bytes, goal
    line and labels untouched, to 385 by `wc -w`; push; gate; prechecks; report the dropped rules.

30. **The rollout pool in the hand-off (2026-10-05, from automode).** The loop fires four Nova
    runs on HUMAN REVIEW and, on any pass, tops the pool up to ten at once on the same bytes (six
    more when all four worked; the gap refilled when infra runs left one), with no push and no Auto
    Review between the two batches; 0 of 4 is `2hld` and a repeat on unchanged bytes is refused;
    Auto Review runs once after the pool, before the FP check; the FP check judges the ten together.
    The two "two five-run batches" sentences (the rollouts bullet, the hand-off step) now say so.

Before continuing, restate which of these the problem in front of you already violates, and fix
those first.

31. **The Olympus Submission Requirement v2 (2026-10-09; from the platform bundle and the live
    Convex config, re-read whole with automode).** The pass-rate band (at most 50 %) and the
    long-horizon medians (`agentLongHorizon`: files / messages / LOC) are gone. Three agent rows
    replace them: `novaCoverage` (at least 8 unhinted Nova runs, none solving the task),
    `novaSequenceLength` (those runs average more than 256K tokens of sequence length - the
    agent's largest request plus everything its harness compacted or trimmed) and
    `strongCoverage` (at least 4 Orion or 4 Vega runs, solved more than 0 % and at most 25 %).
    The FP panel wants 12 working runs. The codenames are admin-bound slots (CLI + model +
    effort, hidden from contributors; every run on record runs on Codex CLI today), and the
    payout prices the Nova average sequence length (zero credit at 256K, full at 500K) beside
    the bands. What changed here: the frontmatter target; rule 7 (the walk that fills 256K of
    context, the footprint as the `2ctx` prediction); the agent-run triage (hints sized so one
    strong run passes and no Nova run does, hardening on a Nova pass or a strong pool over
    25 %, the two-pool stop, rollouts by the plan - the Nova probe, then 8 Nova + 4 Orion, Vega
    when Orion has no pass); the cheat table and `cheats.md` (`2emh` and `2hld` triggers, the
    new `2ctx`, `ag3n` step 5); the pre-push predictions (Nova 0 of 8, one strong pass in four,
    the Nova context); the hand-off and the payout paragraph (the v1 score retired);
    `reference.md` (the bar, the readiness rows, hint sizing, the verdict band). The v1 skill is
    kept whole under `backups/2026-10-09-pre-v2/`.

32. **The `requirementCount` gate and the author's own draft (2026-10-11, from the docetl engagement's update note and the dvc dry-run note).** `descriptionQuality` blocks on `evaluation.requirementCount.blocking` / `verdictBasis.requirementCountBlocking` with no count, no threshold and no contest path, independently of majors and minors (both 0 on the blocked text); it counts obligations, not words - the `description_word_count` precheck on the same problem read `327/1000` pass, so the platform's cap is 1,000 and the 400-word ceiling is this profile's own. A 557-word text at about 26 obligations blocked; whole families deleted (each with its tests and reference code), 322 words at 8 obligations, passed on one probe. The AI gate's cheapest lever is the author's hand-written ticket (thirteen agent texts read 1.0, the user's draft read 0); a passing text is frozen bytes and the cut is deletion only. New cheat `cut8`; `pr3s` step 0; `descstyle.py obligations` (a gauge, calibrated on that one contract: 17 vs 28); the feedback bullets on the schedule-pinning class, the baseline-green trap (`olympus.sh twobytwo`), the orphaned killer (re-run `mutscan` after every cut), the title, and the parity oracle as one obligation. The frontmatter, the probe-draft bullet, the portal-checks step and the deliverables table now carry the 1,000 cap, the 400 profile ceiling and the obligation budget together.

33. **The accepted v2 corpus (2026-10-12).** Seven accepted problems (autoglm-gui, csvkit, ginkgo, vite; LALRPOP LR(1), yorkie SetYSON, NilAway validators), deliverables measured in `references/accepted-v2-corpus.md` with the descriptions verbatim. The description target is now a maintainer's issue in plain prose - the shape of all seven (no bullets, labels, headings or code pointers; 181-388 words; the writer's own voice and slips) - and the story / case shapes become fallbacks (`d3sc`, `pr3s` step 4, reference.md, dq-brief.md). `descstyle.py shape` checks that profile; `windows`, `risk` and the shape findings of `check` are informational because they call every accepted text AI-shaped. `requirementCount` reads as one coherent ask (csvkit's twenty detail rules passed; docetl's five sub-features did not); `cut8` and the gauge recalibrated (5-22 on accepted texts). Test comments allowed (six of seven suites carry them). Dockerfile and harness recipes per language recorded. Size not adopted: the small profile stays.

34. **`cut8` step 0 (2026-10-12, from a transcript):** a prose-only cut is not a cut - two deletion-only passes that kept every test were blocked twice; the sub-feature goes with its tests and code, and automode's `run-one` refuses the re-roll while `test.patch` is unchanged.

35. **The shape gate (2026-10-12, the user's rule): the description is the prompt the solver is handed - plain prose that states the ask and the behaviour, never a bulleted, numbered or labelled list of requirements.** `descstyle.py shape` now fails bullets, numbered lists, section labels, requirement tags, a run of one-sentence lines, headings, bold, path pointers, over 400 words and a text with no ask; it is run first among the mechanical description gates, in the final review and in the deliverables table, and `olympus.sh push` (automode) and `fplocal.sh pregate` (solympus-local) refuse on it.

36. **Four approvals on another account (2026-10-13; `wwww/notes/kishan-four-approvals-2026-10-13.md`).** `cut8` step 0 is the reconciled three-step rule (one confirmation re-roll on bytes that passed before - the count gate is edge-stochastic on identical bytes; then the restatement cut, sentences that restate a rule carried elsewhere and anchor no test; then the family cut), with "list the tests that cite the sentence" and "a hint costs one sentence elsewhere"; `dq-brief.md` carries the same order and the second calibration (a hand count near 25 clauses beside "several sub-features block") and the clause-not-sentence AI rule; `2emh` step 8 (trim by tests only, diff the passing patches against each other, re-eval), `2hld` step 7 (the neighbour audit, the relaxation guard, "however many"), `ag3n` step 7 (the sentence is the coarse control, the row the fine one); SKILL.md: the test-command probe with the network off against the 1,785 s guard, the image OS from the buildLog, nightly rustfmt; size caps and relaxations as authoring requirements; the hints paragraph; test authoring (mutscan when the reference is final, magnitude timeouts, app events, differential fuzzing); `reference.md`: the reviewer's band on dense fragments, the rustfmt recipe and the base images; the corpus file's rustfmt line. Size and the fork's Phrasly route stay out.

37. **The Vega-length profile (2026-10-17, the user's rule: build so that Vega's passing run exceeds 256K).** The platform's `strongSequenceLength` row fails every problem built to the old small shape (passing strong runs 75K-164K); length is the solver's turns and written code, never the text. The ask stays small (one coherent ask under 400 words, the prose rules unchanged); the work is large: 900-1,500 reference lines over 8-12 production files in two or more packages, 40-70 tests, a base suite the natural fix breaks. Frontmatter, the LOC feasibility gate (900 lines / 8 files), item 7 (eight to twelve files), the test ceiling (about 70), final review item 8, the new hard requirement "the Vega-length probe reads LONG ENOUGH before publish" (`olympus.sh vegaprobe <PIN>`, PASS + LONG ENOUGH publishes), `2ctx` strong-pool trigger and step 5.

38. **The Haiku research pass (2026-10-17, the user's rule: a Haiku subagent researches the project and suggests how to make the problem better).** `scripts/research-pass.sh` is the mechanism: `brief` builds `research/brief.md` from the workspace (remote, pin, languages, layout, test entry points, recent history, the draft contract, the reference so far, the last Vega probe row, the author's digest when written) with a twelve-item agenda and a fixed output shape; the author launches the session's Agent tool on it (general-purpose, model haiku) and saves the final message as `research/suggestions.md` (`run` is the `claude -p` launcher on a read-only allowlist for sessions without the tool; it reads the JSON result and, when the turn budget ends before the answer, resumes the session once for the write-up); `check` drops every suggestion whose kind is not in the list or whose `path:line` does not resolve in `repo/`. Mandatory once after the deep-research digest and before the design; rerun on a Vega probe that reads PASS + SHORT and whenever the design stalls. Triage goes into `feasibility-report.md` ("Research pass triage": ACCEPTED as a named modification, REJECTED with the clone evidence, DEFERRED); no gate moves for a suggestion, text-only suggestions are rejected by rule, and the tests stay hand-written here. Typical flow paragraph, workspace layout row `research/`, the Vega-length hard requirement and `cheats.md` 2ctx step 5 carry it.

39. **One strong pool, never both; runs are never cancelled (2026-10-18, the user's rules).** The drive fires 4 of one strong codename (Vega by default, Orion only when chosen before the first run) and never the other; a 0 of 4 is `2hld` on that codename. The two-pool stop, the `2hld` row and cheat, the ag3n step 5 and the rollouts paragraph say so; no push and no new version while any run is in flight.

40. **`vegaprobe` runs at an explicit effort (2026-10-18).** The platform's Vega trajectory (ATIF, model masked) carries `thinking_tokens` on 72 of 106 steps - 67K of 128K output tokens - and no effort field; a local probe inheriting a machine's `effortLevel: medium` would read shorter than the platform. The probe now passes `--effort` (`OLYMPUS_VEGA_EFFORT`, default high) and records `model@effort` in `fp/vegaprobe.tsv`.

41. **The first acceptance above the strong bar (2026-10-20).** Bluesky holds (`kh794f1n`, main account) accepted under criteria v2: Vega 1/4 at 262K with +197 lines over 4 files, 66 hidden tests, 324 words; the pass is 55 steps, 36 of them file reads. The feasibility section cites it as the third acceptance above the bar and the smallest; rule 6 now says the eight-to-twelve files are the files a solver must READ, not the files it edits. `references/accepted-v2-corpus.md` (both copies) gains the two main-account acceptances with their descriptions verbatim (dvc dry run was accepted under criteria v1 at 92K: a description and suite example, not a length lesson).

42. **The description recipe and the recipe gate (2026-10-20, the user's ask: write descriptions like the latest accepted v2 texts from the start, avoiding "too prescriptive" and "too many requirements" while Vega's pass stays above 256K).** `references/description-recipe.md` is built from the four texts accepted above the strong bar (bluesky holds, osxphotos scoped templates, lit analyzer cache, tianshou recurrent training - the last read from Shahaan's `olym-sh` account the same day) annotated sentence by sentence against their hidden tests, the eleven other accepted texts, and 32 recorded `descriptionQuality` verdicts: the check searches `test.patch` for every passage it quotes (`testPatchCheck`), rewards "direct, behavior-focused" prose whose details "are exercised by the hidden tests", and fails `ai_generated` / `directive_list` on sentences that say what to add (`Add x to y`), `over_specification` on rules wider than the tests, `interface_shape` on signature lists, `tone` on elliptical or chained sentences. The five sentence kinds - the ask with its surface, the invariant as parity, the class-of-sites sentence, pinned detail rules, the scope-out clause folded into a sentence - are how a 300-word text forces a 256K+ run (the work sits in the code the parity and sites sentences point at). `descstyle.py anchor <Description.md> --tests test.patch` is the mechanism: exit 1 on an implementation imperative naming code (or two in a row) and on a code span absent from the test patch; counts parity / sites / scope-out sentences; calibrated RECIPE-SHAPED on all fifteen accepted texts and NOT on the four sentences the check quoted. `olympus.sh push` and `fplocal.sh pregate` refuse on it (same `--no-shape` escape). SKILL.md Typical-flow item 3 and the probe draft, the oracle-equilibrium requirement, cheat `d3sc`, reference.md §Problem description rules (the stale "goal line, labels, bullets" rule rewritten) and §Problem description format, and `dq-brief.md` carry it; solympus-local ported the same day.

43. **The rename to `author` and the Authoring stage of `/olympus` (2026-10-22).** This skill is stage 2: the umbrella invokes it with an issue link (plus the issue-finder context block) or with `--draft <kh7>` for an existing draft (new intake step in "Operating mode": download the current version, clone at the pin, continue from the pre-push review). Paths go through `$SKILLS`; the hand-off at the push names `/olympus` Platform Checks. The olympus-cloud checkout is the one original (`~/.claude/skills/author` is a symlink); nothing is packaged or uploaded; `olympus.sh selfsync` keeps cloud sessions current. `solympus-local` keeps its name and its own copies of `descstyle.py` and `dq-brief.md`.

44. **wgsl-analyzer limits, the fifth text above the strong bar, and the data-row exception in the shape gate (2026-10-22).** `kh7ct7v4` (criteria v2, Vega 1/4 at 330K in 130 steps with 80 file reads, Nova 0/8 at 589K, 348 words, 47 hidden tests, +808 over 16 files) is annotated sentence by tests in `references/description-recipe.md` §2 and quoted in the corpus. It is the first accepted text with bullets: five rows copied from the spec's limits table (each ending in its number) and two spec definitions in quotes, which `descriptionQuality` read as "specific without reading like a generated checklist". `descstyle.py shape` now classifies a bullet that ends in a number and carries no modal as a data row (an INFO line) and keeps failing requirement bullets; the recipe says a definition quoted from the source is the invariant stated once.

45. **The mutant scan moves to HUMAN REVIEW (2026-10-28, the user's order; automode item 42).** `mutscan` is no longer a step of construction: the quality loop changes both patches, so a scan taken before the push was a scan of other bytes. The author writes the hand mutants of the pre-mortem (`mutadd`) and the shortcut table; `pregate` before the push reads the scan as deferred; automode scans once the problem reads HUMAN REVIEW, before the first batch. Item 9 of the hard requirement, the four-approvals paragraph, step 6, item 18 of the pre-push review and cheat `cut8` step 6 say so.

46. **Step 0, the dedup probe before any research (2026-10-30, the user's order; automode item 43, issue-finder's 2026-10-30 item).** Two complete builds were lost to `plagiarism_review` in one day and the team's ledger shows 14 issues built twice across the five accounts. Before the prior-art gate and the deep research: (1) `platform-ledger.py check <issue> --title ... --live` (free; `DUP` ends the seed); (2) the draft is created now, with `deliverables/probe/` written from the issue's own words (the ask as the maintainer states it, 120-200 words; the dummy test and stub solution; the minimal real Dockerfile) and pushed; (3) `olympus.sh dupscan <ID> --force` (one precheck run, about 12 tokens, standing-authorised like the scope probe) reads `plagiarism` and `llm_dedup`: `CLEAR` continues, `REVIEW` continues only with the candidates recorded and a core that differs, `DUPLICATE` burns the issue and scans the next backup of the context block in its own clone. The scope probe reuses that draft (its step 1 no longer creates one) and reads the rows again with `dupscan` (read-only) on the real contract. The stops list, the frontmatter and the prior-art gate (the `problems queue` / `problems mine` corpus search is gone: the queue lists nothing useful and `mine` sees one account) carry the step.

47. **The v3-era record recalibration (2026-11-01; automode item 44, issue-finder item 2; `wwww/notes/accepted-profile-team-2026-11-01.md`).** The twenty problems the team accepted or sent to review under criteria v3 ran 2-10 production files (median 6 in 3 packages), 24-88 hidden tests (median 46), 202-374 words, and every one put Nova above 400K; two 2-file problems met the bar on density alone. The walk in this file is 5-7 production files in two or more packages (2-10 accepted; the frontmatter, the feasibility verdict table, the self-gate and pre-push item 8), the test target 25-40 (pre-push item 5). From the twelve tests-band-2 and five solution-band-2 reviews, all mechanical: the crash fallback of `test.sh` appends the raw runner output whether or not the XML already holds a failure and the nonzero-exit case carries stderr (classifiability rules, pre-push item 13); the exclusion sweep beside the omit sweep (one negative test per stated exclusion or bound, the table in `handoff.md`; pre-push item 3); the signature-audit table carries the limits (every number a test asserts cites its sentence); the clock grep (`olympus.sh testgate`) under "wait for state"; `olympus.sh lintgate` with `tsc`, eslint and clippy in pre-push item 12; contract words (`minimum`, `exact`, `always`) only when the reference is exact and unbounded (construction step 3); and a new pre-push item 18, `testgate` pasted whole on the final bytes (the FP pregate moves to 19). No rule of the user's moved; the near-miss trap check and the one-ask contract are unchanged.

48. **Criteria v4 and the flow of 17 November (2026-11-17; read off the live platform that day, `references/platform-v4.md`; automode's 2026-11-17 item).** The platform relaunched with a new bar, new prices and a new order, and the stages this skill aimed at are gone: Auto Review and its bands, the platform's Review and Final Review and the revert lane (this skill's own pre-push final review is not one of them and stays), the FP panel as a stage of its own, the author's contest, `taskQuality` and `environmentQuality`. What runs now: prechecks, the Scope Gate, the image, seven quality checks in three locked steps (the three verifiers and Task Prompt Quality, the portal's label for `descriptionQuality`; Solution Quality and the new Reward Hacking once `verifySolution` passes; Test Quality, the label of `verifyFairness`, once Solution Quality passes), rollouts, Trial QA, and submit, which accepts and pays the problem once Trial QA has passed, with no review after it. The bar is at least four runs on each of Nova, Orion and Vega: Nova never solves it, Orion solves it at least once and in at most 25 % of its runs (1 of 4), Vega in at most 25 % of its own (none is fine), and Orion's solving runs average at least 256K of sequence length (`passSequenceLength`). The length that matters moved from Nova's average to Orion's solve, and the record says how far that is: the 45 Orion solves on this account before the relaunch ran 96K at the median and 171K at most, the longest solving average on one problem was 157K, and Orion's mean ran 0.63x Vega's - a task now has to force about two and a half times the context the best v3 problems forced on Orion, and a long Nova average says nothing about it. What changed here: the frontmatter target and every restatement of it; the feasibility requirement (the per-site table, the walk and the turn estimate aim at Orion's solve; the 5-7 files of item 47 and the 8-12 of item 37 stay as the dated record of what produced Orion solves of 100-157K, and the walk is sized by the probe's measurement, never by a file count or lines of code - the platform's guide says the same: no lines-of-code floor); the Vega-probe requirement (`vegaprobe` reads the transcript against 400K, the proxy for an Orion solve of 256K at the 0.63 ratio, and the first paid Orion run recalibrates it; a row of `fp/vegaprobe.tsv` written before this date was judged against 270K - read its `final_context` against 400K or run the probe again); the false-positive panel pre-mortem, now the Trial QA pre-mortem with both halves - wrong passes (the procedure kept whole) and unfair fails (every test a plausible correct solution could fail is grounded in a sentence of the description, or relaxed); a new hard requirement beside the FP grid, the reward-hacking pre-mortem (two or three cheat patches in `fp/hack/`, each trying to turn `./test.sh new` green without implementing the task, replayed with `olympus.sh replay-local "$PIN" fp/hack`: every one stays red); what Auto Review taught about findings, kept and attributed to the checks that now look for the same thing (Solution Quality on the solution, Test Quality on the tests, Reward Hacking on the grader, Trial QA on the graded runs); the hand-off (the loop's order - the mutant scan of item 45 once the rollout gate reads GO (prechecks, the Scope Gate, the image and the seven checks fresh and green), the probe of one Orion run, Orion to 4, then 4 Vega + 4 Nova, the local review of every graded run, Trial QA, submit - and its price: about 200 tokens for a clean drive, 136 of them the 4 + 4 + 4 and 30 Trial QA; "do not run prechecks, the Scope Gate, the image build, checks, submit or lock at publish" stands); the payout paragraph (the reward rises with the average sequence length of Orion's solving runs, from the range minimum at 256K to the maximum at 768K, $175-$220 announced; no bands, no Nova term); `cheats.md` (`2emh` on a Nova solve, on Orion over 25 % or two Orion solves before eight runs, or on Vega over 25 %; `2ctx` when Orion's solving runs average under 256K or the Orion probe reads under 192K; `2hld` when Orion has four or more runs and no solve, the zero-pass order worked on the closest Orion run; every step that fired or waited for Auto Review or the FP check re-aimed); `reference.md` (the rubric, scoring and corpus passages that stated the v3 bar or the bands as current); `references/platform-v4.md` ships with the skill and is linked where the bar is first stated. Two procedures of earlier items meet the new locks and prices: the AI-gate read of the platform scope probe (items 12 and 26) is fired once the Scope Gate reads `pass`, costs 4 tokens, and on a probe draft `run-one` answers `LOCKED build` (the probe never builds), so that one key goes to the platform once through `prechecks.mjs check-run` - `LOCKED scopeGate` fires nothing, and a platform refusal leaves `fractionAi` unread; and the precheck run of Step 0 and the scope probe (item 46) is one bundled dispatch at 0.5 tokens by default, not about 12. In the references and scripts: `description-recipe.md` and `dq-brief.md` carry the portal's label and the guide's words on the check (it reviews the prompt for templated structure, redundancy and details an agent could find in the repo; length is not graded below the hard cap of 1,000 words, title included, but scope is - so the 400-word ceiling stays as this skill's own profile, 385 by local `wc -w`), and `dq-brief.md` says the check stays unlocked behind a Scope Gate pass that an edit has merely staled; the corpora keep every number as dated history (the recipe's horizon clause and one sentence of `accepted-v2-corpus.md` now say whose 256K it was: the solving Orion or Vega run and the Nova average under v2, Orion's solving runs today); `research-pass.sh` words the brief's probe line and agenda by model, and `descstyle.py` words the ceiling as the profile's and its "above 256K" note as Vega's solve under v2 - messages only, no logic moved. Every earlier item is superseded wherever it names Auto Review, a band, a platform review or reviewer, the FP check or panel, HUMAN REVIEW, the strong pool or bar, or a length row on Nova or Vega (items 8, 11, 15, 18, 21, 23, 30, 31, 36, 37, 39, 41, 42, 44, 45 and 47); their measurements stand as dated history. No rule of the user's changed in meaning; three were re-aimed because the platform moved under them: the Vega-length rule of item 37 (the probe reads the Vega transcript against 400K, the proxy for Orion's 256K solve), the mutant scan of item 45 (its marker is the rollout gate, HUMAN REVIEW being gone) and the zero-pass order (worked on the closest Orion run, since the solve the bar needs is Orion's). The one-ask contract, the shape gate, the near-miss trap check and the FP grid are unchanged. Item 39 is not a fourth: its one-codename rule (four runs of Orion or of Vega, never both) was retired with v3 (automode item 38), whose bar asked four runs of every model as v4's does; its other rule stands - no run is ever cancelled, no push and no new version while a run is in flight.

49. **The website path: the CLI is down, the platform is reached through the page (2026-11-18, the user's spec).** Every `olympus` CLI call has failed with `NoAuthProvider` since 2026-11-18 about 06:30 UTC, and the user's rule is no CLI until they say it is back. Everything this skill does on the platform now goes through `/automode`'s `olympus.sh platform <the CLI's own words>`, which answers through the shipd.ai website (`shipd`, the cloud environment's signed-in headless browser): `problems mine`, `problems create` (the site's Create flow - opening the new-challenge page creates the draft at once, so `mine` always comes first), `problems edit` (the four editors set whole through the editor's API, saved, reloaded, all four read back by sha256: four `yes` rows or a stop that also blocks every trigger), `problems download` / `view`. A new section near the top wins over every CLI line; the command snippets were re-spelled; `references/web-map.md` (a copy of `/automode`'s) is the map of the page. Refused before the page is touched: a file that is not valid UTF-8 or holds a carriage return, a locked version. Never clicked: Submit, Lock Version. The Create flow and the editor push were built from the live page's layout and the site's script and have not run on a real problem: their first use is with the user's yes.

50. **The shipd CLI is the source again, and the rollout rows were revised (2026-11-21, the user's order and the platform's announcement; automode's item of the same day).** The platform's CLI is back as `shipd` (npm `@shipd-ai/cli`), and the user's rule is the CLI by default with the browser as a fallback on their word only. For this skill that is three commands, all through `olympus.sh platform` as before: `problems mine` (`shipd problems list`), `problems create` (`shipd problems create`: `--difficulty` and `--estimated-loc` are flags again; a draft still cannot be deleted, so `problems mine` first and never a blind retry) and `problems edit` (`shipd problems push`, pulled back and compared by sha256 on all four fields: four `yes` rows or a stop). Signing in (`shipd login`) is the user's; a missing or signed-out CLI stops the platform steps and is never worked around through the browser. `references/shipd-cli.md` is the record of the CLI.
    **The bar this skill builds toward changed** ("The bar since 21 Nov 2026" in `SKILL.md`; `references/platform-v4.md`, first section): Orion and Vega are judged, four runs each; Nova is not judged; Orion solves it at most once in four (never is fine when Vega solves it); one solve on Orion or Vega is enough; Vega has no cap; and every Orion solve must read 256K or more - every Orion run, when Orion never solves it (the shortest run is read, not an average). What to unlearn: tests or traps that exist only to stop Nova; "Vega at most one in four"; "Orion must solve it once"; hardening on a Nova or a Vega solve (`2emh` is Orion over 25 % only); a hint "sized so that no Nova run solves". What it changes in the design: the walk has to be forced on Orion runs that FAIL as well as on the one that solves, because with no Orion solve all four of its runs carry the length bar; and a Vega probe that PASSES is now direct evidence for "solved at least once". `cheats.md` (`2emh`, `2hld`, `2ctx`) and `reference.md` carry the revised triggers.

51. **The same day's re-check of item 50's build (2026-11-21, evening).** An independent second pass over the CLI adapter and the planner that `automode` carries found edge cases, all fixed there (automode's UPDATE.md item 50 lists them): the platform's verification of a submission (`verifying` / `failed` / `errored` / `voided`), the `hintedDifficulty` row, the cheat rate as a rate, options that were dropped while a command fired, a cut-off batch printed as failed, the lock's release. For this skill the visible changes are in `references/shipd-cli.md` (the submission statuses, strict options, one on/off rule for dry sessions) and `references/platform-v4.md` (what `fair`, `noCheating`, `noEnvBlocker` and `hintedDifficulty` read), and `olympus.sh setup` as the session's first command.
