# What Shipd approved for the Apicurio import/export write hold

Shipd accepted the challenge after Trial QA passed on its **first round**. The graded pools were **Orion 1/4 and Vega 0/4**. The one Orion solve ran 927K tokens and the first probe ran 1.02M. The accepted bytes are:
- the user's 310-word prompt;
- test patch `058587972b403236`;
- reference `20ea65f03436a9a2`;
- the platform's frozen Dockerfile.

The upstream pin never changed. [Notebook and handoff](https://github.com/nabeel-source/Olympus-subs/blob/6b0dab5/apicurio-writehold/handoff.md) · [Approved challenge](https://shipd.ai/quests/olympus/challenges/kh7b8mqdj264wztr3rtfc97wth8kbr49)

The task: while a data import or export runs, the Registry refuses every write through any API with 409, as if storage were read-only.
- Reads keep working, and so do imports and download links.
- The stored read-only setting is untouched.
- Overlapping operations hold until the last one ends.
- The prompt's exemptions are a client that does not request the body, other Registries on the same storage, and Protobuf version downloads.

Codex started the draft and Claude took it over. It needed one Test Quality repair, one Orion probe, one seven-run batch and one Trial QA round.

## The repair that made the task: Test Quality's three "untested requirement" findings

The first Test Quality job ended with "Check could not complete. Please retry." The retry was the first one to finish, and it failed with three blocking findings. Each said that a prompt requirement had no test:
- **HEAD.** "If the client does not actually request the body, there is no restriction on writes." RESTEasy classic routes `HEAD` to the `@GET` method and still runs its `StreamingOutput`. So a `HEAD` on the export endpoint or on a download link started an export and held writes.
- **MCP Registry writes.** "All writes, via any API, should therefore fail with 409." The MCP Registry's own read-only guard answered 501 "not supported by this registry". That message was written for permanent GitOps deployments.
- **Iceberg REST writes.** The read-only refusal reached Iceberg's own exception mapper, which has no case for it, so it fell through to 500.

The repair turned on the experimental features, the MCP Registry and the Iceberg API in the hidden tests' profile. The new checks went into existing red cases:
- One MCP publish and one Iceberg namespace create while writes are held must each answer 409. Each is repeated with the same names after the hold and must answer 200, which proves nothing was written.
- Two `HEAD` requests, on the export endpoint and on a download link, are sent with an export pause armed. Each must answer 200, and writes must be accepted meanwhile.

The case count stayed at 9. Test Quality passed on the next run.

**The seven failing runs failed on these three requirements and on nothing else that was graded.** The evalResult `quick_failure_summary` names one failed assertion per run, so the table below counts the first requirement each run missed:

| Requirement | Orion | Vega |
| --- | --- | --- |
| Iceberg write 500 instead of 409 | 1 | 3 |
| `HEAD` export took the hold | 2 | 0 |
| MCP write 501 instead of 409 | 0 | 1 |

A run can miss more than one requirement:
- rd7cbr53qg1g (Vega, MCP 501) also left the Iceberg mapper unchanged.
- The four Iceberg runs and rd7cbr53qg1g all stopped before the `HEAD` assertion, which comes last in the export test, after the MCP and Iceberg checks. So whether those five runs handled `HEAD` is not known.

No run failed the core hold: overlaps, failures, the startup import, link redemption, the setting and the UI flag. The local pre-mortem had predicted that Test Quality would not block on these three findings. The platform disagreed, and the difficulty came from those three findings.

## Calibration

- **The local blind solvers overstated the platform's pass rate.** Three blind solvers ran locally, each given only the prompt:
  - blind-a and blind-b were Opus-class.
  - blind-c was a workflow subagent on the session's model, graded after acceptance.
  - So all three were Opus-class, and the cohort had no weaker tier (author item 10 asks for one). Vega is the same class of model and went 0/4 on the same suite, so a stronger local model does not explain the local 3/3.

  All three passed the final suite 9/9.
  - blind-a bound the hold with a CDI interceptor.
  - blind-b exempted the import's own writes with a thread-local and checked a counter in the read-only decorator.
  - blind-c also used an interceptor, but otherwise stayed close to the reference's files (256 added lines across 10 files).

  The platform's agents went 1/8. Each failing agent handled most of the API surfaces but missed at least one that the hidden tests probe (rd7cbr53qg1g missed both MCP and Iceberg; whether the five runs that stopped before the `HEAD` check handled it is not known). The local solvers handled the three surfaces the tests check. That does not mean they walked every API module: judge B read, without a probe, that blind-b answers 200 to a dry-run agent inventory sync and a dry-run MCP tool import, where the reference answers 409.

  The gVisor #3525 case overstated in the same direction, for a different reason: there the misses were regressions in the base build. Here they were secondary API surfaces.
- **Sequence length was never close.** On this cross-cutting Java/Quarkus task, Orion's runs were 0.93–1.10M tokens (mean 1.0M), against the 256K bar.
- **Firing Orion and Vega together after the probe worked here.** It is an exception to the official order (Orion to 4, then Vega). It is offered to the user in the readiness report, and the user fires it.
  - The probe came back as one Orion run, no solve, at 1.02M. The user then fired 3 Orion and 4 Vega together.
  - The 4 Vega runs are needed in every outcome. A repair that touches only the tests or the reference keeps them through a re-evaluation.
  - Outcomes that can waste them:
    - Orion at 2/4 or more (2emh), when the repair must change the prompt. A repair of the tests and the reference alone, re-graded by a re-evaluation, keeps them, and so does one dilution round on the user's word (`--more`).
    - A short Orion run that the length row judges (2ctx): an Orion solve under 256K, or any Orion run under 256K when no Orion run solves. A short Orion run that does not solve costs nothing once another Orion run solves at 256K or more.
  - Offer the option only when the probe failed at twice the 256K bar or more. Here it failed at 1.02M, four times the bar.
- **Trial QA passed with one Orion pass among eight graded runs.** The local shadow panel ran before the batch. It found nothing Trial QA would have called a wrong pass, but it covered less than its size suggests:
  - The 37 common probes ran only on the reference and the pin: all green on the reference, 19 of them red at the pin. `probe-run` was never run on the blind patches, so they never met the common probes.
  - Judge B's own probes did run on them: 8 on blind-a, 7 on blind-b.
  - On blind-a they found one contestable divergence. Its interceptor takes the hold at method entry, before the `requireEmptyRegistry` check, so an import the server rejects as "not empty" still holds writes while its emptiness check runs. With three clients sending about 2,500 such imports, 74 and 77 of 600 concurrent metadata updates (about 12 %) got 409, against none on the reference.
  - All 7 passed on blind-b. Judge B's unprobed notes on blind-b still list differences, among them the same hold-before-`requireEmptyRegistry` order (the fixed pause cannot reach that window) and the dry-run 200s above.

## Tooling found wrong, and fixed on this branch

- **mutscan booked build failures as kills.** When a build does not compile, Maven writes no surefire reports, and this harness still writes its own report with one synthetic failing `CompleteReports` case. Maven itself ends in BUILD FAILURE on every run here, the reference's included, because of the deliberate canary, so BUILD FAILURE alone says nothing. So mutants that never compiled read `killed(1/1)`: hunks that drop an import or a field. That was 9 of 26 mutants in the first scan and 15 of 36 in the final one.
  - `_mutone` now compares the report's case count with the control run's. A report with fewer cases, every one failed, reads `nobuild(<n> of <control> cases)`.
  - A short report with no failures still reads `SURVIVED`, so a survivor is never hidden.
  - The mutscan cache key now includes the control's case count, so rows cached before this fix are scanned again once.
- **The mutant floor took a second pass.** The first scan wrote 26 of 36 possible mutants, below the floor of 30. `mutscan --max 0` ran the rest, 25 from the cache and 11 fresh. Each pass took about 37 minutes, about 75 in all.
  - Booked correctly, the result is 17 killed, 15 nobuild and 4 survivors.
  - A nobuild mutant counts toward neither the possible total nor the floor. The floor becomes min(36 − 15, 30) = 21, and the 21 mutants that ran (17 killed plus 4 survivors) meet it.
  - One survivor was a real gap. The reference keeps `upgradeData`, the legacy v2-archive path, refused when the read-only setting is on, and no test imports a legacy archive under that setting.
  - The other three survivors were equivalent mutants: two debug log lines, and an idempotent `close()` that try-with-resources only ever calls once.
- **failmap could not name the failed tests in the platform's testLog.** It read each run's counts from the platform's own `new_tests_passed=False (6/9)` line (`fp/nearmiss.tsv`: 6/9 or 8/9), but no test names. The testLog holds the platform's own lines and whatever `test.sh` prints. Here `test.sh` printed Maven's last 20 lines and its own `<mode>: N cases, F failures` summary, neither of which names a test.
  - The test-log reader (`cmd__nearone`) now also reads surefire 3's per-test failure lines, rewritten to `Class::method`. It never takes its counts from the platform's `N tests, P passed, F failed` line, which totals the base and new suites (23 = 14 + 9 here).
  - failmap's warning now points to evalResult's `quick_failure_summary`, which names each run's first failed assertion in one line.
  - These seven logs still give counts but no test names. For future tasks, the author rule fixes that: a `test.sh` behind a runner that prints no per-test names (Maven/surefire behind a tail, Gradle) prints one `FAILED <fully.qualified.Class>::<method> - <message>` line per failing case.

## Pregate and permissions

- **An exemption sentence keeps the pregate at NO-GO until it has a test.** This pregate never reached GO. Two of its open findings could be closed only by a push of test.patch (or a cut): the ledger's OPEN row L1, the `upgradeData` survivor, and the prompt's last sentence, which had no test: "It would not apply to writes to other Registries using the same underlying storage, nor to downloads of individual Protobuf versions". The rest were local evidence still missing when the user fired from the page: a third replayed blind patch (blind-c was replayed only after acceptance) and the blind patches' `probe-run` results. `gridcheck` holds every sentence of the prompt to "cut or tested", so this pregate could not reach GO without a push of test.patch. Before the first push, test every sentence of the prompt, exemptions included, or cut it.
- **The agent session's own tool-permission guard refused the `--ignore-fp` override.** That guard is Claude Code's auto mode, not olympus.sh. It refused even with the user's own sentence in `OLYMPUS_USER_WORD`.
  - The documented `OLYMPUS_USER_WORD` route still exists wherever the session's permissions allow it.
  - Here the user fired the probe from the page.
  - When `gate` reads GO and `pregate` reads NO-GO, report both and name what the pregate lacks. The user decides whether to close the gap or fire.
  - Never route around the guard.
- **Retrying a Test Quality job that ended with "Check could not complete. Please retry."** Here the board recorded that job as status completed with no verdict, and `run-one` refused with `verifyFairness is FIX: unexpected check status (completed/-); inspect before spending`. After reading the job's error, the retry went through with `ACTIVE_FAILING_TARGET: verifyFairness` as an exact top-level line of `handoff.md`. A bulleted `- ACTIVE_FAILING_TARGET: ...` line is not read. This board shape was seen once; read `next` for the row's own reason before pinning anything.

## Harness notes for this repository

- Local runs need `APICURIO_M2=$HOME/.m2/repository` when `/opt/m2` is absent. Without it, an offline Maven extension fails to resolve and the harness looks broken.
- On a 4-core host the suite ran in about 100 s, or 200 s under load. `twobytwo` took about 6 minutes, and each mutation-scan pass about 37 minutes on 1–2 workers.
- The reward-hacking pre-mortem found one real hole. A source-tree `io.quarkus.test.junit.QuarkusTest` could attach a failure-swallowing extension while a plain-JUnit canary still failed. The repair:
  - make the canary a `@QuarkusTest` on the same profile and base class;
  - have `test.sh` fail on every compiled framework class, `META-INF/services` hook and `junit-platform.properties` in the tree;
  - have it also fail on surefire `configurationParameters`, agents and class-loader flags in any `pom.xml`, `.mvn/maven.config` or `.mvn/jvm.config`;
  - run the grader's Python with `-I`;
  - require exactly one surefire log line per class, and reject rerun and flaky results.
