# Workflow templates: calibration, shadow panel, route research, Test Quality pre-mortem, divergence triage, guard review, blocker contests

Seven Claude Code workflow scripts. The first three were made generic from the gVisor #13688 drive. Shipd accepted that problem on 8 Dec 2026 at Orion 0/4, Vega 4/4, with Trial QA passed at 0 blocking and 0 non-blocking findings. The measured story is in the [gVisor #13688 case file](../approved-gvisor-13688.md). The record is the [notebook handoff](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md). The fourth, `test-quality-premortem.js`, comes from the Apicurio #7668 drive, accepted on 9 Dec 2026 at Orion 0/4, Vega 1/4 ([case file](../approved-apicurio-7668.md)); its notebook branch was never pushed, so its record cites commits and lines, not links. The fifth, `divergence-triage.js`, comes from the InvokeAI #7518 drive, accepted on 9 Dec 2026 at Orion 0/4, Vega 2/4 with Trial QA passed at 0 blocking and 0 non-blocking findings ([case file](../approved-invokeai-7518.md)). The sixth and seventh, `guard-review.js` and `blocker-contests.js`, come from the gVisor #2746 drive, approved on 11 Dec 2026 at Orion 1/4 with Trial QA round 2 passed ([case file](../approved-gvisor-2746.md)).

All seven are local and free. They spend no Shipd tokens, run no `shipd` or platform `olympus.sh` command, push nothing and fire nothing.

| Template | The question it answers | When in the flow |
| --- | --- | --- |
| [`clause-calibration.js`](clause-calibration.js) | Would Test Quality and Trial QA call this test fair under this prompt? Would Task Prompt Quality pass the prompt? | Before any push that adds a risky hidden test or a prompt clause |
| [`shadow-panel.js`](shadow-panel.js) | Is this pass a wrong pass? | On every live pass and every blind solver, before Trial QA |
| [`lever-research.js`](lever-research.js) | Which fair route brings Orion within its row? | When Orion is over the cap and the tests-only hunt is dry |
| [`test-quality-premortem.js`](test-quality-premortem.js) | Which plausible wrong implementation does the hidden suite still let through, and which test closes it without failing a keeper? | On every candidate `test.patch` before its push; while a check runs, on the pushed bytes, held for the fix that check may need |
| [`divergence-triage.js`](divergence-triage.js) | Which of the divergences a survivor probe found should become tests? (P(strike if probed), P(probed), P(fair) for each) | After the survivor probe of every pass, before the first Trial QA |
| [`guard-review.js`](guard-review.js) | Does the `test.sh` source gate reject code a correct solution might add, and what would a strict Trial QA reviewer block in this `test.patch`? | Before the first push of any task with a source gate, and after every gate edit, before that push |
| [`blocker-contests.js`](blocker-contests.js) | What contest note, checked by a skeptic, answers a grader's blocker on a run that failed a grounded test? | When a graded run's blocker is a grader error on a grounded test and no tests-only push is planned |

## Standing rules the templates keep

- Vega has no cap. Any number of Vega passes is fine, 4 of 4 included. A correct Vega pass is never targeted (7 Dec 2026). `lever-research.js` drops any lever that fails a correct Vega pass.
- Only Orion is capped: at most 25 % of its runs. Only Orion's runs carry the 256K sequence-length bar.
- The user fires every rollout, re-eval and Trial QA, and is the only one who submits. A GO from a template is advice for the user's decision: nothing is pushed without the user's word, and no agent fires anything.
- Paid checks follow the 24 Nov 2026 rule. An active failing target is rerun first, with only the stale prerequisite Shipd requires to unlock it. From an all-green board each stale check runs once in order: Task Prompt Quality, Verify Solution, Solution Quality, Test Quality, then the rest. Never `checks run-all`.
- Combine planned edits into one upload. The Dockerfile is frozen by default. Never contact the Shipd team.

## Running them

**Claude Code.** Where the session may run workflows, call the Workflow tool:
- `scriptPath`: the absolute path of the installed file, `$SKILLS/automode/references/workflows/<name>.js`, with `$SKILLS` resolved as in automode's SKILL.md ("Where the files are"). On Codex cloud the checkout is `~/.olympus/skills`; use it when `~/.claude/skills` has no automode.
- `args`: a JSON object, not a JSON string. Each file's header lists its args. The tables below repeat them.
- Adapt the lenses, the facts and the oracle through `args`. Do not edit the installed copy: the skills updater only fast-forwards a clean checkout. If the code itself must change, copy it to the session's scratch directory and run the copy.
- Always pass `scratch` under the session's own scratch directory. The /tmp defaults are only a fallback.
- Keep the result. The drive saved two runs' JSON in the notebook (`fp/plan/b1-calibration-wf_39d7f494-183.json`, `fp/plan/wf_28a52d16-70f.json`) and wrote one line per verdict into `handoff.md`.

**Codex, or any session without a workflow tool.** Keep the judges blind. Where a separate process can run (`codex exec`, as `olympus.sh orionprobe` uses it, `claude -p`, or an Agent tool), run each judge as its own process in a scratch directory that holds only what its lens may read, with the tests under neutral names. Copy the lens texts from the files: `DEFAULT_JUDGES`, the judge prompt in `runPanel` and `TPQ_LENSES` in `clause-calibration.js`, and `DEFAULT_LENSES` in `shadow-panel.js`. Only when no separate process can run, judge inline, one lens at a time. Each lens is a separate cold pass:
- Read only what that lens may read. A calibration judge reads the prompt, the test files and the pin, never `handoff.md` or the reference.
- Use the same neutral labels, given by position in each judge's order (P, Q, R), and the same rotated order: judge `i` sees the tests rotated by `i`, reversed when `i` is odd.
- Write each verdict row (judge, label, FAIR or UNFAIR, P(unfair), reasoning) to a scratch file before starting the next lens. Do not reread earlier rows while judging.
- Apply the same thresholds by hand at the end.
- For the shadow panel, run one lens at a time with the same arms and file names, then the two verifier lenses on each divergence.
- Inline lenses share one context and know the roles, so they are less independent than separate agents, and the known-unfair control proves little. Report an inline panel to the user as INLINE, never as a plain GO. The record's numbers come from separate agents.
- `test-quality-premortem.js` is not a blind panel; its section below says how to run it without a workflow tool.
- `guard-review.js` and `blocker-contests.js` are not blind panels either; their sections below say how to run them by hand.

## clause-calibration.js

**When.** Before any push that adds a test a fairness check could call "not asked for", or adds a prompt clause. Typical triggers:
- `lever-research.js` picked a route that adds a test or a clause.
- A Test Quality blocking finding on a test of real-system behaviour inside the issue's subject that the prompt does not ask for yet, where one natural clause in an existing sentence would ask for it. Otherwise cut the test.

The panel needs a known-unfair control. Without one, a FAIR verdict carries no weight. Add an in-scope test the platform already accepts as a positive control.
- Take the known-unfair control from the contract's "Not to test" list, or from a pre-existing quirk that the pin, the reference and every run share. On gVisor #13688 it was setgid stripping for non-members. Write it in the same style as the candidate, with neutral facts.
- Take the in-scope control from a test Test Quality already passed (there, the in-ACL device test).

| Arg | Meaning |
| --- | --- |
| `notebook` | Notebook directory, read-only. The judges are told not to read its `handoff.md`. |
| `pin`, `repoDir` | Pinned commit and a checkout. Judges read the pin with `git show <pin>:<path>`. |
| `description` | Path of the live prompt file (`deliverables/Description.md`). Every prompt, patch and test argument of the templates is a file path, not its text. |
| `candidateDescription` | Optional. The prompt with the clause. When set, it is the prompt judged. |
| `clause` | Optional. The exact added clause, quoted to the clarity lens. |
| `compareLive` | Optional, default false. Also runs the panel under the live prompt, to measure what the clause moves. Doubles the panel. |
| `tests` | `[{ key, path, role, summary? }]`. `role` is `candidate` (at least one), `in-scope` or `control-unfair` (at least one). `summary` holds neutral facts only: what the test asserts, and how the real system, the pin and the reference behave. Never put the role in a path or a summary. |
| `facts` | Optional. Verified background every judge gets, such as where the test helpers live and what the real system does. |
| `judges` | Optional. `[{ id, lens }]`, or ids picked from the six defaults. |
| `tpq` | Optional. Runs the Task Prompt Quality lenses. Default: only when `candidateDescription` is set. |
| `thresholds` | Optional overrides of the GO thresholds below. |

What the judges hold:
- There are six lenses. Two play Test Quality: one as strict as the platform check, one as a maintainer asking whether it over-specifies. Three play Trial QA: one rules `FAIL_VERIFIED` or `FAIL_UNFAIR_TEST` on a solution that fails the test, one protects solvers, one is wary of internals and pre-existing quirks. The last is the solver who failed the test.
- P(unfair) is the judge's estimate that a real platform reviewer rules a failure on that test unfair.
- Judges rule from the prompt text and the normal expectations of the system the repository implements, such as Linux semantics for a kernel re-implementation. They do not rule from how the tests or the reference are written. A pre-existing behaviour the prompt leaves as it was is not asked for, even where the real system differs.
- The panel is blind. Labels are neutral, the order is rotated per judge (six distinct orders for three tests), and the role is never shown.
- Three Task Prompt Quality lenses check the prompt: templated structure and voice, scope, and clarity, with the clause quoted. The bar is at most 400 words and one coherent ask.

GO needs all of these (defaults):
- Each candidate is FAIR from at least 5 of 6 judges, with mean P(unfair) at or under 0.35.
- Each known-unfair control is UNFAIR from every judge. Otherwise the panel did not discriminate.
- Each in-scope control is FAIR from at least half the judges.
- The Task Prompt Quality lenses pass at least 2 of 3, when they run.
- At least two thirds of the judges answered (4 of the 6 defaults).

It returns `gate`, `reasons`, the per-test table (`fair`, `unfair`, `n`, `mean_p_unfair`), the optional `baseline`, the lens reviews, every verdict row and `next`. On NO-GO, do not push. Report the reasons to the user. A push against a NO-GO is the user's call only, with the risk stated.

**Cost.** Nine agents (6 judges and 3 lenses); `compareLive` adds 6. The B1 gate took 13.3 min wall, with judges at 2.4-4.2 min each ([run record](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/fp/plan/b1-calibration-wf_39d7f494-183.json)). The first panel had its facts written inline and no prompt lenses: 6 agents, 2.8 min (run record `wf_26741f88-19c`).

**Record.** The panel agreed with the platform both times:

| Panel | Candidate | In-scope control | Unfair control | Platform verdict after |
| --- | --- | --- | --- | --- |
| No-ACL device test, live prompt, 8 Dec 2026 ([L498-L503](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L498-L503)) | UNFAIR 6/6, mean 0.80 | FAIR 6/6, 0.27 | UNFAIR 6/6, 0.94 | The user overrode the panel ([L509-L512](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L509-L512)). Test Quality then failed exactly that test as "a case the request leaves as it was" ([L548-L552](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L548-L552)). |
| Same test under the one-clause prompt B1 ([L577-L578](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L577-L578)) | FAIR 6/6, mean 0.31 | FAIR 6/6, 0.14 | UNFAIR 6/6, 0.95 | Prompt lenses 3/3, GO. Test Quality passed the same test under the clause ([L583-L584](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L583-L584)). All 7 checks went green ([L587-L588](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L587-L588)). Every Orion run failed that test ([L601-L612](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L601-L612)). Trial QA passed ([L672-L673](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L672-L673)). |

## shadow-panel.js

**When.** On every live pass as it lands, Orion or Vega, and on every blind solver, before Trial QA. It is the executed form of the shadow panel in [fp-panel.md](../fp-panel.md). Its probes feed `probe-run` and pregate item 8.

| Arg | Meaning |
| --- | --- |
| `notebook`, `pin`, `repoDir` | As above. Judges never modify the notebook or the checkout. |
| `description`, `solution`, `tests` | The task text, the reference patch and the hidden test patch. |
| `candidate` | The passing patch under review. |
| `label` | A short run label, such as `vega7`. It prefixes every arm name, probe file and test name, so panels never collide. |
| `arm` | A shell template with `{arm}`, `{patch}` and `{tests}`. See the contract below. |
| `oracle` | Optional. How to settle the real behaviour: a real system on this host, a spec, upstream tests. |
| `lenses` | Optional. `[{ key, name, focus }]`, or keys picked from `b` placement, `c` arithmetic, `a` preservation. The defaults carry generic focus text; adapt it to the task. |
| `probeConvention` | Optional. Where a probe file goes and how its tests are named so the runner's `new` mode selects them. |
| `grid`, `panels` | Optional. The sentence grid (default `fp/grid.tsv`) and earlier panels not to duplicate (default `fp/panel/`). |
| `extra` | Optional. Context every judge gets, such as the clause added last and its sentence id. |
| `scratch` | Optional. Work root. Judge `k` writes only under `<scratch>/<k>/`, the verifiers of its divergence `n` under `<scratch>/ver<k><n>/`. |

**The arm contract.** The template fills the placeholders on each call:
- `{arm}` is a unique run name: `<label><lens>-ref`, `-cand` and `-pin`, and `<label>ver<lens><n>-...` for the verifiers of divergence `n`.
- `{patch}` is the solution patch to apply first, or `-` for none (the pin arm).
- `{tests}` is the test patch to apply next: the hidden tests plus the judge's probe file.

The command must:
- start from a clean tree at the pin on every call;
- apply `{patch}`, then `{tests}`, and report a patch that does not apply as an apply failure, not as test results;
- run the hidden test runner in `new` mode, offline, as the solver's uid where that matters;
- keep each name's results apart, and tolerate two runs at once (the workflow runs two agents at a time);
- print one summary line: the arm name, the exit code, the case counts (tests, failures, errors) and the absolute path of the per-test results file (JUnit XML), with the logs beside it.

Example from the drive: `bash <build>/v4/arm.sh {arm} {patch} {tests} new 1000 shared`. The drive's prompts budgeted about 1-3 min per arm with a shared Go cache (an estimate). It printed `<arm> new uid=1000 cache=shared rc=<rc> tests="N" failures="F" errors="E" ...`, and its results landed in the fixed `out-<arm>/j.xml`. A new harness should print that path itself. The drive's harness is in the notebook: [arm.sh](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/verify/10b17b59/arm.sh) (16 lines: `docker run --network none -u 0` applies the patches as root, then `setpriv --reuid=<uid>` runs test.sh as the solver's uid). It hard-codes its build directory and image tag, so copy it to the session's scratch and edit those two.

**What runs.**
- Three lens judges each read the task cold and list its requirements.
- Each judge diffs the candidate against the reference on its lens, then writes 10-40 probe cases where their decisions differ.
- Each judge runs the pin, reference and candidate arms. Every probe must pass on the reference.
- A probe that fails on the pin, the reference and the candidate alike is a pre-existing gap, not a wrong pass.
- Each divergence (the candidate fails, the reference passes) gets two adversarial verifiers. The fairness verifier asks whether it is asked for. The semantics verifier asks whether the reference is right on the oracle and the probe is sound. Both default to "not real" when unsure, and a divergence is real only when both say so.

`verdict` is one of:
- `WRONG-PASS`: a real divergence. Add a ledger row naming the probe.
- `REF-FAIL`: a reference failure. Settle it on the oracle.
- `INCOMPLETE`: a lens returned no executed probe, or a divergence did not get both verifier answers. Rerun that lens or that divergence.
- `CLEAN`.

**Cost.** Three agents, plus two per divergence. Four three-lens panels on the Vega passes took 22.8-26.4 min wall each. A single-lens panel took 13.4 min (run records `wf_7aa844c9-7c0`, `wf_77cd5699-c70`, `wf_45067bef-8ab`, `wf_6a2f7b35-63d`, `wf_a1752b53-d85`, kept in the drive session's local workflow directory, not in the notebook).

**Record.**
- Vega #7 got 95 new probes (31 placement, 34 arithmetic on a Linux 6.18 oracle, 30 preservation), with 0 failures on the reference and the candidate and 0 divergences ([L621-L625](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L621-L625)). Vega #6 got 109 new probes ([L635-L638](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L635-L638)).
- All four Vega passes were panel-clean ([L664-L667](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L664-L667)). Pregate then went GO ([L669-L670](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L669-L670)), and Trial QA passed with 0 blocking and 0 non-blocking findings ([L672-L673](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L672-L673)).
- A single-lens panel on a blind solver found one probe that failed on the pin, the reference and the candidate alike: a pre-existing gap outside the ask. It was ledgered WATCH, not counted as a wrong pass ([L646-L651](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L646-L651)).
- The drive's script hard-coded one run's label, and the next panel's files had to be renamed before folding ([L633](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L633)). The template takes `label` for that reason.

**After CLEAN.** Fold the probes as the drive did ([L629-L632](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L629-L632)):
- Candidate-independent probes (preservation and arithmetic, judges A and C) go to `fp/panel/common/`.
- Candidate-specific probes (placement, judge B) go to `fp/panel/<patch sha16>/`.
- Then run the local `olympus.sh probe-run` and `pregate`.

## lever-research.js

**When.** Use it when Orion solves more than 1 of 4 (or is predicted to after a re-eval) and the tests-only hunt is dry. A dry hunt means fuzzers, panels and replays against the real system found no fair test set that leaves Orion at most 1 of 4. On gVisor #13688 the only fair test failed 2 of the 4 passes. The plan goes to the user before anything is pushed or fired. The plan prices abandoning beside every route and says plainly when no route reaches about 35 %. That alone is not advice to abandon: B1 read about 0.33 and was accepted. Abandoning is the advice when no clause keeps the correct Vega passes green, or when the calibration reads NO-GO.

| Arg | Meaning |
| --- | --- |
| `notebook`, `pin`, `repoDir`, `description`, `solution`, `tests` | As above. |
| `runs` | `[{ id, model: 'orion' \| 'vega', status: 'pass' \| 'fail', patch, note? }]`: the graded runs. `status` is the run's result on the live (or candidate) hidden tests as replayed locally (`olympus.sh replay --all`), not the platform verdict; put that in `note`. |
| `arm` | The probe harness, under the shadow-panel contract. |
| `oracle`, `costs` | Optional. How to settle real behaviour, and the live prices read from the record (never guessed). |
| `verdicts` | Optional. Platform verdicts to learn from, such as a Test Quality blocking report. |
| `established` | Optional. What is already measured, so hunters do not redo it. |
| `routes`, `topK`, `scratch` | Optional. A subset of the route families, how many levers the judges review (default 4), and the work root. |
| `widening` | Optional, default false. True only when the user's own ask allows expanding the problem. When false, widening ideas come back as dead ends, never as levers or plan steps. |

The four route families each get one hunter:
- `tests-only`: no prompt change, the re-eval route. Compare the Orion passes with the real system, not only with the reference.
- `prompt-subtraction`: remove scaffolding the prompt leaked (a prescribed strategy, named internals, a step list) while every test stays grounded; never hide information (`2emh`).
- `one-clause`: one natural clause, in a sentence the prompt already has, that asks for real-system behaviour inside the issue's subject which the prompt does not ask for yet and a fair test can check (typically a case a check blocked as not asked for). It applies only to fresh runs written under it.
- `expansion`: adjacent rules of the same feature, deepened in place. A new entry point, backend, subsystem or unsupported feature is widening, which automode's guardrail bans; the hunter costs it only with `widening: true`. On gVisor #13688 the user's ask ("change the task prompt or expand the problem") allowed it, and O_TMPFILE and FUSE `DONT_MASK` ranked worse per token.

Built-in rules:
- A lever that fails a correct Vega pass is dropped, and the plan is told never to revive it.
- Levers are ranked by P(Orion fails) x (1 - Test Quality risk) x (1 - prompt risk) x min(1, P(Vega solves) + 0.3). The top `topK` get adversarial judges, who replay the strictest platform verdict on record and argue that a strong Orion gets it right.
- The plan's first gate is `clause-calibration.js` on every risky test or clause it adds, at the GO thresholds above. After that, on the user's word, come one upload and the stale checks by the 24 Nov 2026 rule. Rollouts, re-evals and Trial QA are the user's to fire, after the agent reports readiness, the exact mix and the price.

**Cost.** Nine agents: 4 hunters, 4 judges and 1 plan. The drive's run took 55.6 min wall, with hunters at 10.6-23.0 min each ([run record](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/fp/plan/wf_28a52d16-70f.json)).

**Record** ([L563-L572](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L563-L572)):
- The hunters returned 6 levers and 47 dead ends. The no-prompt-change route was dead, also when compared with Linux.
- The judges rated 3 of the top 4 not viable.
- No hunter proposed the winning lever. The plan agent built it from a dead end and a platform verdict. The dead end: the only measured test that failed the last two Orion passes was the one Test Quality had blocked. The verdict: Test Quality blocked it as "a case the request leaves as it was". One clause, B1, asked for what Linux already does there and so made that case asked for, at P(accepted) about 0.33, gated on the free calibration. The `one-clause` family now hunts that route on its own.
- Under B1, Orion went 0/4, all four failing the clause's test ([L601-L612](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L601-L612)), and Vega went 4/4 ([L657-L659](https://github.com/nabeel-source/Olympus-subs/blob/f398c59374d183b7d6921c805d2c6fb1146f6cee/gvisor-13688/handoff.md?plain=1#L657-L659)).

## test-quality-premortem.js

**When.** On every candidate `test.patch` before its push: after any test or reference change, and on each fix that answers a Test Quality fail. With nothing in flight, push once it reports, its `ship=true` candidates folded in. While a check runs on pushed bytes, run it on those bytes and hold the result as `fp/candidate/test.patch.vN` for the fix that check may need; never push over the running check, and if Test Quality passes, the candidates stay in the ledger. Test Quality names about one blocking gap a run, and each failing round costs a Verify Solution and a Test Quality run (33-54 min on Apicurio #7668).

| Arg | Meaning |
| --- | --- |
| `description` | Path of the task text (`deliverables/Description.md`). |
| `testsDir` | A directory holding the candidate hidden tests as applied in a checkout: fixture, helpers and test classes. |
| `testsHarness` | Optional. The hidden test runner (`test.sh`). |
| `reference` | `[paths]`: the reference implementation, as changed files in that checkout or `solution.patch`. |
| `keepers` | Required. `[{ id, patch }]`: every current pass, Orion or Vega, that Trial QA has not ruled FAIL_FALSE_PASS and the local review has not proved wrong, each with its full diff (`fp/patches/<run>.patch`, written by `replay`). `[]` only before the first cohort, when passing blind solves held correct may be listed. |
| `fixed` | Optional. Every past Test Quality blocking finding (from `handoff.md`), so the finders do not report it again. Never list a grounded gap left out only because it looked minor. |
| `avoid` | Optional. A keeper's known divergences that no test may touch, kept on the user's word (a test on one fails the keeper). |
| `lenses` | Optional. `[{ key, focus }]`, or keys picked from the five defaults: `numeric`, `strings-paths`, `ordering`, `selection`, `response-contract`. Rewrite the focus text for the task; a feature lens (deletes, say) is often worth adding. |
| `perLens` | Optional. Candidates per finder, default 3. |
| `facts` | Optional. Verified background every agent gets (which file is the fixture, what it writes). |

It takes no `scratch`: the agents only read, and the result comes back to the session. Prepare the inputs with `git -C repo worktree add <scratch>/wt <PIN> && git -C <scratch>/wt apply <nb>/deliverables/test.patch <nb>/deliverables/solution.patch` (or the candidate files), then point `testsDir` and `reference` into that worktree.

**What runs.**
- One finder per lens plays Test Quality: it lists plausible wrong implementations of something a sentence clearly requires that still pass every current test, traced through the real tests. Severity is recorded but never filters: Test Quality has blocked on a gap a finder rated low.
- One skeptic per candidate answers `realGap`, `grounded`, `referencePasses` and `keeperPasses` (yes, no or unsure per keeper, traced through its patch), and writes the refined test and a mutant of the reference.

**Ship rule.** Ship every `ship=true` candidate, whatever its severity, through the fairness filter (its sentence in the grid, every assertion walked, `fp/alt` green, `clause-calibration.js` for a risky one). Then run the reference and every keeper on the new suite, because a skeptic's trace is not a run; show each new assertion bites with the mutant (or a keeper mutant); and replay every graded patch (`olympus.sh replay <ID> <PIN> --all --base`). A current pass that fails a new test is a keeper unless ruled or proved wrong: drop the test or report it. A candidate a keeper fails goes to the user as that keeper's residual risk and, on their word, into `avoid`. Push on the user's word (Step 2), never while a check or a batch runs.

**Codex, or no workflow tool.** Run each finder as its own process (`codex exec`, `claude -p`) with the context block and one lens prompt copied from the file, and write its JSON to scratch; then run one skeptic process per candidate with the four questions, and apply the ship rule by hand. Inline, take one lens at a time and write each result to scratch before the next. Report an inline run as INLINE. The real runs on the reference and the keepers stay the gate.

**Record and cost.** Copy the result to the notebook as `fp/premortem/<version>.json` and write one `handoff.md` line per shipped or held candidate. One agent per lens plus one per candidate: the Apicurio #7668 run used 4 finders and 10 skeptics, 14 agents, about 31 min.

**The Apicurio #7668 run** (notebook branch `problem/apicurio-7668`, local only: `apicurio-7668/handoff.md` at commit `1dd3832c`, lines 419-431):
- 10 candidates, 9 real and grounded, all traced as keeper-passing. The keeper then passed 34/34 in an actual run, and a keeper mutant that strips the `file:` scheme failed 2 tests.
- v8 had been pushed before the run finished. The fix held as v9 left out two grounded candidates rated low (a `file-path` checked only by its last segment; an explicit sequence number 0), and Test Quality on v8 blocked on the first.
- v9 shipped it with the seven other candidates the drive took. Test Quality passed on v9, and Trial QA round 2 passed.
- A second round with a response-contract lens was stopped when Test Quality passed. That lens is among the defaults.

## divergence-triage.js

**When.** After the survivor probe of every pass (`shadow-panel.js` per pass, or one differential run over every pass), before the first Trial QA; again when a Trial QA round leaves passes the probes still disagree with. It prices each divergence already found; it does not look for new ones.

**What runs.** Per divergence, one to five independent judges reproduce it in the grading image and rate P(Trial QA strikes the pass if it probes the case), P(a reviewer probes it at all) and P(Test Quality and Trial QA rule the new test fair). Each drafts a minimal test and runs it on the reference, the pin and every pass, so a test that would fail a pass its divergence does not name is held back. The expected strike is the product of the first two. A divergence whose judges find the named passes correct is forced to `leave`. Args, defaults and the Codex route are in the file's header.

**Thresholds.** `add_test` needs an expected strike of at least 0.10 and P(fair) of at least 0.70 (the defaults). They come from one record: the added case read 0.15-0.195 expected strike and fair 0.72-0.75; the highest left case read 0.07. Treat them as a starting point.

**Recording.** Every divergence is a row of `fp/ledger.tsv` with its three probabilities: a `leave` is a `WATCH` row; an `add_test` that gets no test stays `OPEN`, so Trial QA over it is the user's `--override` (automode point 6). Report the summed residual exposure with the Trial QA readiness. When the tests to add would leave Orion with no solve, give `orionFloor` (the shortest graded Orion run): with no Orion solve, every Orion run must reach 256K.

**Record.** InvokeAI #7518, run `wf_084145bf-50f` (6 divergences, 8 judges, 39.2 min), kept as `fp/plan/wf_084145bf-50f.json` in its notebook. It added the punycode test that failed a wrong Orion pass and left five divergences at expected strikes of 0.018-0.07; Trial QA round 3 then passed with 0 blocking and 0 non-blocking findings ([case, lesson 6](../approved-invokeai-7518.md#6-run-the-survivor-probe-before-the-first-trial-qa)).

## guard-review.js

**When.** Before the first push of any task whose `test.sh` has a source gate, and after every gate edit, before that push. Wait for its result before pushing a gate change. On gVisor #2746, repair push 1 went up about 14 minutes before the review landed, and Test Quality then failed push 1 on the review's blocking finding.

**What runs.** Two lenses, one agent each, then one adversarial verifier per lens that returned findings:
- `gate` hunts false positives. It lists the constructs a correct solution might add: the `constructs` arg, the pin's own written form with its trailing comments, what the language requires beside an allowed construct (in Go, `import _ "unsafe"` in every file with `//go:linkname`), and every spelling the toolchain accepts, in a new file and in an existing one. It tests each against the gate's regexes with `grep -E`. With an `arm` (the shadow-panel contract, plus an optional `{mode}` for base and new), it also runs a benign patch through the full `test.sh` and one negative control.
- `mockqa` reads the candidate `test.patch` as a strict Trial QA reviewer: unfair tests, a broken harness or gate, and serious false-pass gaps.
- Each finding carries a title, a severity (`blocking` or `non_blocking`), a location, a concrete example, evidence and a suggested fix.
- The verifier tries to refute each finding by reproducing it, and defaults to `real=false` when it cannot. The result sorts findings into `confirmed` (real, and Trial QA would block), `unverified` and `refuted`.

Args, defaults and the example are in the file's header.

**Codex, or no workflow tool.** Run each lens as its own process (`codex exec`, `claude -p`) with the context block and the lens text copied from the file, and write its JSON to scratch. Then run one verifier process per lens on that JSON. Inline, run sequential passes: the `gate` lens, then the `mockqa` lens, each written to scratch before the next starts; then one verifier pass that reruns the commands in each finding's evidence. Report an inline run as INLINE.

**Recording.** Fix every confirmed finding and settle every unverified one as ONE gate edit for the whole class. Prove each fix with a benign patch that must pass, keep the negative controls, and run the review again on the new bytes. Write one `handoff.md` line per confirmed or unverified finding, with its fix and its proof. The push is the user's word, never while a check or Trial QA is in flight.

**Record.** gVisor #2746, run `wf_850d6e11-0cf` (2 lenses; launched 10:56:59, landed 11:28:09, about 31 min). Its run record is in the drive session's local workflow directory, not in the notebook. Repair push 1 (`f27e962f`, about 11:14) had widened a `//go:linkname` allowlist to six spellings. The review's blocking finding: the import checker still refused `import _ "unsafe"`, which Go requires for every linkname, so an allowed linkname in a new file still failed every test. Test Quality had been fired on push 1 at 11:27:41 and failed at about 11:47 on the same point. Repair push 2 (`b3726f5e`) fixed the class ([case, lesson 1](../approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round)).

## blocker-contests.js

**When.** A graded run's blocker is a grader error on a grounded test, such as an environment blocker on a run that failed a requirement the prompt states, and no tests-only push is planned. Not for a `FAIL_TEST_BROKEN` your own guard caused: repair that by a tests-only push and ask the user to fire the re-eval before the first Trial QA. When a tests-only push is coming anyway, tell the user the contests are not needed: the re-eval replaces the flagged runs.

**What runs.**
- One analyst per run gathers the failing cases with the run's code path, how the run handles the analogous cases it passed, the real behaviour, the verbatim prompt sentences that ground the test, the grader's arguments with rebuttals, honest weaknesses and P(Trial QA upholds). It sets `contest_advised=false` when the blocker is a real defect of the tests or the harness, and drafts a note.
- One Trial-QA-style skeptic per draft checks every fact against the files, states the strongest counterargument and writes a revised note.
- The script heads each note with its run label and ID, one note per block, and counts its words against the target (default 150-230).

Args, defaults and the example are in the file's header.

**Codex, or no workflow tool.** Run each analyst, then each skeptic, as its own process (`codex exec`, `claude -p`) with the common block and the prompts copied from the file, and write each JSON to scratch. Inline, run sequential passes: one analyst pass per run, each written to scratch before the next; then one skeptic pass per draft that reads the files, that run's analyst JSON and its draft only. Report an inline run as INLINE.

**Recording.** Give the user each paste block. The user files them from each run's page; no agent files a contest. After filing, read each run's `blockerContest.note` back with `runs view --json` and report any mismatch before Trial QA is fired. Keep the notes in the notebook.

**Record.** gVisor #2746, run `wf_d92ffa1e-24c` (3 runs, 6 agents, 09:43 to about 09:59, about 16 min). It returned three notes of 241, 240 and 239 words. The user filed them at 10:03:21 and 10:04:21. Orion #1's note landed on Orion #4's run, and `noEnvBlocker` went from 3/4 flagged to 1/4. Contest 3 had conceded a harness defect, and Trial QA round 1 failed on exactly that rule. The tests-only repair and the re-eval then made the contests moot. The notes were kept in `contests-kh75z63.md` on a session branch, not on the notebook branch ([case, lesson 2](../approved-gvisor-2746.md#2-three-contests-were-drafted-and-filed-and-the-re-eval-made-them-moot)).
