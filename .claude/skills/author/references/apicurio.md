# Apicurio Registry recipe: the harness, the GitOps facts and the checks

Read this before building or repairing an Apicurio Registry challenge. It holds the how; the case files hold the history.

| Problem | Subject | Pools |
| --- | --- | --- |
| [Write hold](../../automode/references/approved-apicurio-writehold.md) | writes refused with 409 during an import or export | Orion 1/4, Vega 0/4 |
| [#10059](../../automode/references/approved-apicurio-10059.md) | Maven plugin `transitive` and `dereference` | Orion 0/4, Vega 1/4 |
| [#7668](../../automode/references/approved-apicurio-7668.md) | Iceberg REST scan planning | Orion 0/4, Vega 1/4 |
| [#5297](../../automode/references/approved-apicurio-5297.md) | compatibility levels per branch | Orion 1/4 |
| [#11218](../../automode/references/approved-apicurio-11218.md) | count limits across registries on one database | Orion 0/4, Vega 1/4 |
| [#9925](../../automode/references/approved-apicurio-9925.md) | GitOps dates from Git history | Orion 1/4 |
| [#9944](../../automode/references/approved-apicurio-9944.md) | a GitOps sync that interrupts a dry run | Orion 1/4 |
| [#9932](../../automode/references/approved-apicurio-9932.md) | GitOps path globs for each repository | Orion 0/4, Vega 1/2 |
| [#4111](../../automode/references/approved-apicurio-4111.md) | per-group storage gauges on `/metrics` | Orion 1/4 |

## 1. The harness

[apicurio-gitops-harness](apicurio-gitops-harness) holds the accepted #9932 files, unchanged, and one script:

| File | Use |
| --- | --- |
| `Dockerfile` | accepted on #9925 and #9932 (`accfe5c9`), whose pins are two commits apart, and used unchanged on #4111. Re-check the Maven, Quarkus and Kiota versions at a new pin |
| `test.sh` | `base` and `new` modes, a JUnit report, must-fail controls, ungraded tests moved aside while it compiles |
| `PathFilter7c41d9b2Test.java` | a black-box GitOps test class to copy helpers from (section 4) |
| `silent-extension.patch` | the cheat that Reward Hacking used. It must be rejected before the first upload |
| `lanes.sh` | grades any solver patch the way the platform does |

```bash
export REPO=$PWD/repo PIN=<commit> TESTS=$PWD/deliverables/test.patch LANES=/tmp/lanes
H=~/.olympus/skills/author/references/apicurio-gitops-harness/lanes.sh
$H warm
$H tree ref deliverables/solution.patch; $H tree pin; $H tree v1 fp/runs/v1.patch
$H round "new base" ref pin v1
```

`warm` takes about five minutes with an empty Maven cache. After that one lane takes about five minutes for `new` and three for `base`, two lanes at a time. **Never run three:** on four cores, three cold builds pass the runner's own 510 s limit.

What the script takes care of, each of which cost a false result once:
- the grader restores every test file that exists at the pin, and keeps the ones a solver added;
- JGit reads the machine's Git config and fails when commit signing by SSH is on, so tests get a clean home folder;
- each lane needs its own port, and its own `/tmp/validate`: two JVMs adopt each other's dry-run requests there.

## 2. Changing `test.sh` for a new feature

1. Put your class in `new`, and the existing classes your feature can break in `base`. Keep both modes under about five minutes.
2. List every graded class and every fixture it needs in `needed`. Any other test in the listed packages is moved aside while Maven compiles, so a solver's own broken test cannot fail the run.
3. Keep the three `control...MustFail` tests in your class. `test.sh` expects their failures and rejects the run if they are missing.
4. Grade no test that builds a bean by hand or mocks a config class. A correct solver who injects one more dependency gets a null pointer. `GitManagerStartupTest` is one.

## 3. GitOps facts at the pin of #9932

- One sync: `GitManager.poll` finds changed repositories, `GitRepo.collectFiles` reads them, and `AbstractPollingDataSourceManager.process` loads the files. Every load is a full replacement.
- `Debouncer.onChange(value, identity)` restarts the quiet period only when the identity changes. Whatever can trigger a load has to be part of that identity, not only of the change check. The default quiet period is three seconds.
- A repository reports a change once. If a later step in the same poll throws, the change is lost unless it is reported again.
- Two repositories share one poll. A pending change in one must survive a change in the other, in both orders.
- Content and `contentMetadata` are looked up by repository and path. Two repositories can hold the same path with different content.
- A dry run uses `collectFiles` as well, and has its own route through `GitOpsValidationTaskManager`.
- `GitMultiRepoTestManager` starts two repositories, `repo-a` and `repo-b`, as index 0 and 1.

## 4. Test helpers worth copying

| Need | How | Why |
| --- | --- | --- |
| Change configuration while it runs | `System.setProperty`; clear it in `@AfterAll` | MicroProfile reads system properties live |
| Wait for a whole poll | `awaitCompletePoll`: wait for `lastSyncAttempt` to change **twice** | it is stamped before the poll reads anything |
| Prove that nothing loaded | `lastSuccessfulSync` stays the same for six seconds | an unchanged listing also hides a repeated load |
| Prove that the quiet period restarts | change the value every second until something loads, then check the time since the last change | with a single second change, load time hides the fault |
| Read debug logs | `capture`, then check that included and excluded messages differ | any wording is accepted |
| Finish a dry run | clone into the checkout folder and mark the request file `FETCHED` | plays the part of the sidecar |

Short settings keep the class near three and a half minutes: `poll-period` 0.5 s, `try-refresh.every` 0.5 s, quiet period 3 s.

## 5. Order of work

| Step | Time on #9932 |
| --- | --- |
| Draft, image, reference, tests, all checks | 6 h 15 min |
| Agent runs | 1 h 5 min |
| Trial QA | 46 min |

Do these before the first upload. On #9932 each was done late, and together they cost 38 hours:
1. Compare ready-made libraries with the prompt (section 6 for globs).
2. Read the tests for wrong solutions they let through, and prove each new case with a wrong variant of the reference.
3. Run `silent-extension.patch` through `test.sh`.
4. Fix every behaviour that Solution Quality mentions, even as a non-blocking note.
5. After the runs land, probe every pass before Trial QA.

## 6. Features that select files

What the matchers on this repository's classpath do, measured on 24 December 2026. JGit was given `/` plus the glob, in path-match mode, as the solvers used it:

| Glob | Path | java.nio | Quarkus `GlobUtil` | JGit `IMatcher` and `FastIgnoreRule` |
| --- | --- | --- | --- | --- |
| `payments/**.yaml` | `payments/eu/de/card.yaml` | yes | yes | **no** |
| `payments/**.yaml` | `payments/card.yaml` | yes | yes | yes |
| `**/card.yaml` | `card.yaml` | **no** | yes | yes |
| `payments/**/card.yaml` | `payments/card.yaml` | **no** | yes | yes |
| `team{eu}/card.yaml` | the same text | **no** | **no** | yes |
| `team[eu]/card.yaml` | the same text | **no** | **no** | **no** |

All four agree that `*` and `?` stay in one folder, that matching is case-sensitive, that a glob without a slash applies at the root only, and that `**` includes folders starting with a dot.

**To set a fair trap,** state the rule in general terms and give an example that only the *other* library gets wrong. Stating the JGit case in the prompt would give the task away. Braces and brackets are a poor trap, because many readers expect them to be special.

Cases to cover before the first Test Quality run. Each one was a finding, or a wrong solution the tests let through:
- `*` matching nothing, and `?` matching exactly one character;
- a dot, a plus and parentheses taken literally;
- `Payments/` beside `payments/`, and `payments-old/` beside it;
- a glob without a slash, and a match only from the root;
- `**` as a whole segment, matching no folder, and inside a name;
- the same path in two repositories with different content;
- a dry run, with content from a folder the filter leaves out;
- registry and group files left out, and broken files left out;
- a filter that is removed, restored before it loads, or changed while a load runs.

## 7. Features outside GitOps

From #4111, which touched storage, SQL and `/metrics`. Use the Dockerfile and `lanes.sh` of section 1 with the files in [apicurio-metrics-harness](apicurio-metrics-harness), which are the graded #4111 files unchanged plus one helper:

| File | Use |
| --- | --- |
| `test.sh` | the runner that passed Reward Hacking after an earlier version had failed |
| `GroupUsageWitness5d2ce81bTest.java` | the test that has to fail |
| `GroupUsageMetrics5d2ce81b.java` | scrapes `/metrics` on the management port and waits for values |
| `build-settings.py` | prints the `BUILD_SETTINGS` lines of `test.sh` for another pin |

For another feature, change the class lists, `CASES`, `WITNESS` and `WITNESS_FAILURE`, and give the classes a new hash suffix. The line that deletes `TestInMemoryRegistryStorage.java` is there because that unused class implements `RegistryStorage`: a solver who adds a method to the interface could not compile once the grader restores it. Leave the line out if your feature adds no storage method.

**The witness.** It is one more test on the feature that expects a wrong value. `test.sh` requires exactly one failure, with an exact message that contains the real reading ("expected 41, but was 40"), and leaves the case out of the report. An extension that passes, skips or fails everything cannot produce that message. With the source scan taken out, the witness alone still stopped both cheats that had passed the earlier runner. Test Quality lists the deliberate failure as a note that does not block.

**Keep the clean pin under the time limit.** Every test there waits for its own limit. With five classes it took 330 to 430 s, against 540 s in this `test.sh`. Each class with its own profile starts another server, so keep single waits at 20 s or less.

### Facts that decide tests

- **The default group is implicit.** It has no row in `groups`. Its artifacts carry the ID `__$GROUPID$__`, and users see `default`. Any list, count or report built from stored rows loses it when it is empty. When the prompt did not point at it, 11 of 12 Orion runs missed that, and each reviewed failure was ruled fair ([#4111](../../automode/references/approved-apicurio-4111.md#a-thing-that-exists-without-a-row)).
- **An Iceberg namespace named `default` does write a row,** with the visible name. Both then mean the same group. Test it in a class of its own: Iceberg needs experimental flags, and Test Quality blocked a main profile that switched them on.
- **Some databases ignore case in IDs.** The registry's MySQL schema does (`ascii_general_ci`), and SQL Server does by default. Java code that compares or merges IDs then disagrees with the database. Trial QA struck passes for this on #5297 and #4111. Decide in the first prompt: test it on H2 with `IGNORECASE=TRUE`, or say that those databases can wait.
- **Content is stored once per `contentId`** and shared between groups. A change of formatting gives a new ID. Editing a draft or deleting a version can leave content that nothing references.
- **`@Scheduled(every = "...ms")` runs at most once a second,** and every Vega on #4111 used it. If a period matters, allow a second in the prompt or test a short one. Test two different periods, one with a lower limit on elapsed time.
- **`storage.isReady()` has two traps.** The import at startup (`apicurio.import.url`) ends after the storage is ready, and GitOps storage can report itself stale while it still serves data. Try a slow import, a failed import and a stale source on the reference.
- **A new storage method has two routes to cover:** `AbstractPollingRegistryStorage` for GitOps and KubernetesOps, and `ReadOnlyDelegatingStorage` for the decorators. `ReadOnlyRegistryStorageTest` lists every method by name. Keep that class out of `base`, because a solver who adds a method fails it once the pin's copy is restored.
- **More than one API reaches the storage.** Test Quality has blocked for the Iceberg, MCP and Confluent routes and for `HEAD` when a sentence said "any" or "all".

### Probes for every pass before Trial QA

On #4111 the first two would have found both Trial QA findings, in about four minutes for each patch.

1. The shortest setting the prompt allows, 200 ms there.
2. The same ID in two spellings on H2 with `IGNORECASE=TRUE`.
3. A slow import at startup, and one that fails.
4. The new SQL on PostgreSQL with the registry's own DDL. The Claude cloud container has PostgreSQL 16 in `/usr/lib/postgresql/16/bin`.
5. The default group before, while and after it holds an artifact.

A probe can be stricter than the prompt, so compare each failure with the sentence before calling the pass wrong. [The #4111 results](https://github.com/nabeel-source/Olympus-subs/blob/198792cb8696a1046efecd5baeac3297a8afef01/apicurio-4111/verification/review-passes-bb05c646.txt)

### Waits

On #4111: Verify Solution 25 to 33 minutes, Solution Quality and Test Quality 10 to 20 each, Verify Tests 7, Verify Flakiness 61 to 67, Reward Hacking 16 to 30. Orion runs took 32 to 37 minutes and Vega runs 44 to 72. The driver starts one check at a time, so once Test Quality has passed, start Reward Hacking by hand while Verify Flakiness runs.
