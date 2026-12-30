# pixi recipe: the harness, the facts and the rows to write

Read this before building or repairing a pixi challenge, above all one that adds a key to `pixi.toml`, changes a command that edits it, changes what is solved and locked, changes how tasks run, changes how source packages are built, repairs a lock file that something else has changed, or takes part of the manifest from another file. Sections 1 and 2 also hold for another Rust workspace, and section 3 for any program that edits a file its user wrote. The history is in the cases of [#5406](../../automode/references/approved-pixi-5406.md), [#6756](../../automode/references/approved-pixi-6756.md), [#4569](../../automode/references/approved-pixi-4569.md), [#3835](../../automode/references/approved-pixi-3835.md), [#6940](../../automode/references/approved-pixi-6940.md), [#6957](../../automode/references/approved-pixi-6957.md) and [#3556](../../automode/references/approved-pixi-3556.md).

**Whatever the task is, run the second block of [`cases.py`](pixi-include-harness/cases.py) and [`plain.py`](pixi-include-harness/plain.py) on the reference and on every solution.** They use no new key at all. The old answers of `add`, `remove`, `upgrade` and `workspace channel list` stand in them, and so do the ones about Python in a `pyproject.toml`, which solvers change in passing.

**Take the runner from [pixi-build-harness](pixi-build-harness/test.sh).** It is the newest accepted `test.sh`: one cargo call for `base`, `SOURCE_DATE_EPOCH` unset, and the seconds in its last line. The older ones here lack all three.

| Problem | Subject | Pools |
| --- | --- | --- |
| [#5406](../../automode/references/approved-pixi-5406.md) | features that extend other features | Orion 0/4, Vega 3/3 |
| [#6756](../../automode/references/approved-pixi-6756.md) | more than one name for an environment | Orion 0/4, Vega 2/3 |
| [#4569](../../automode/references/approved-pixi-4569.md) | leave out a conda package that others depend on | Orion 0/4, Vega 2/3 |
| [#3835](../../automode/references/approved-pixi-3835.md) | variables for tasks, with an override on the command line | Orion 0/4, Vega 3/4 |
| [#6940](../../automode/references/approved-pixi-6940.md) | build a source package with what its environment receives | Orion 0/5, Vega 2/3 |
| [#6957](../../automode/references/approved-pixi-6957.md) | read a lock file in which git left merge conflicts | Orion 0/4, Vega 1/3 |
| [#3556](../../automode/references/approved-pixi-3556.md) | take a conda environment file into the manifest each time it is loaded | Orion 0/4, Vega 2/2 |

## 1. The harness

[pixi-manifest-harness](pixi-manifest-harness) holds the accepted #5406 runner and the scripts that found what the checks and Trial QA had not:

| File | Use |
| --- | --- |
| `Dockerfile` | built and accepted at `369d88956fac`. Rust 1.100.0, offline, any user ID |
| `test.sh` | `base` and `new` modes and a JUnit report. Change the four test file names and the `--skip` list |
| `manifest_edits_2f6d90ab.rs` | 13 edits without the new key, judged by the pin. Runs in `base`. Copy it and add the neighbours of your feature |
| `feature_extends_c71a5e08.rs` | a test that may end its program with a stack overflow, in a file of its own |
| `build.sh`, `run.sh`, `probe.rs` | one small program for each solution. It loads a file, applies edits and prints what is left |
| `cases.py` | 643 single edits, 401 orders, 2,500 random sequences of edits, and files with 2,000 to 20,000 names |
| `rules.json` | the table of rules by model from #5406 |
| `grade.sh` | the hidden tests on saved solutions and on wrong designs, 20 seconds each, without Docker |

```bash
H=~/.olympus/skills/author/references/pixi-manifest-harness C=~/.olympus/skills/author/scripts/compare_builds.py
git -C repo worktree add ../wt <pin>; export TREE=wt TARGET=target BINS=bins
$H/build.sh pin= reference=deliverables/solution.patch vega5=fp/runs/.../solution-patch.patch     # a few minutes, then 10 s each
python3 -I $H/cases.py edits edits && $H/run.sh edits out pin reference vega5                     # seconds
python3 -I $C groups out reference,pin,vega5                                                      # where they differ
python3 -I $C show out edits reference,vega5 "env/inline/one/nodef"                               # one case, all answers
python3 -I $C rules out $H/rules.json pin,reference,vega5                                         # the table for the prompt
python3 -I $H/cases.py large large && SINGLE=1 TIME=1 $H/run.sh large out-large pin reference      # speed and stack
TESTS=deliverables/test.patch $H/grade.sh pin= reference=deliverables/solution.patch vega5=...
```

The [accepted test file](https://github.com/nabeel-source/Olympus-subs/blob/2183958524f3cdf575a937c31ef1c5af2377db51/pixi-5406/deliverables/test.patch) has the helpers to copy: `load`, `edit`, `without_lines` and `compact`, which leaves spacing free. The [wrong designs](https://github.com/nabeel-source/Olympus-subs/blob/2183958524f3cdf575a937c31ef1c5af2377db51/pixi-5406/fp/wrong/designs.py) show the format for `DESIGNS`.

### Whole commands, without a network

For a feature that shows in what the commands do, use [pixi-cli-harness](pixi-cli-harness) from #6756. It runs compiled programs with an own home, an own cache and a channel on disk that holds six real, empty packages, so `pixi install` works offline too.

| File | Use |
| --- | --- |
| `commands.py` | 118 command lines that take an environment, compared in output, exit code, manifest, lock file, exports and folders |
| `sequences.py` | random files and random runs of one to four commands, `IMPORTS=1` for `pixi import` |
| `rename.py` | stories in which newer packages are published between two commands: what stays locked, and what is upgraded |
| `pixi_process.rs` | the helper of the hidden tests. Each command runs in a process of its own, by starting the test program again, because `pixi_cli` has no other entry that a test can call. Put it in `crates/pixi_cli/tests/<name>/mod.rs`, call `run_when_asked()` first in one test and name that test in `RUNNER`. It passed every check; Test Quality notes it each time and does not block |

```bash
H=~/.olympus/skills/author/references/pixi-cli-harness; cargo build --locked -p pixi    # about 1.5 minutes for each solution, then copy target/debug/pixi
python3 $H/commands.py out.json pin=bins/pin reference=bins/reference solver=bins/solver      # a minute
JOBS=4 python3 $H/sequences.py 150 1 out.json reference=bins/reference solver=bins/solver      # two minutes
python3 $H/rename.py pin=bins/pin reference=bins/reference
```

### What is solved and what is locked

For a feature that changes the solve or the lock file, start from [pixi-solve-harness](pixi-solve-harness) of #4569, the fastest of the three. A channel is nothing but `repodata.json`, no package is needed, and `pixi lock` takes 0.06 seconds in a debug build.

| File | Use |
| --- | --- |
| `Dockerfile`, `test.sh` | built and accepted at `369d88956fac`. The runner has 95 lines. Change `name`, the line with `pin` and the lists behind `run` |
| `fuzz.py` | random channels, extras, solve groups and lists. The pin judges on a channel from which the feature's effect has been taken by hand. Then the same project is locked again without and with the setting |
| `fuzz_locked.py` | the same, while the channel and the manifest change under an existing lock file |
| `corrected.py` | the channel corrects a package that is already locked, in five ways. This is the case that decided #4569 |
| `edges.py` | 23 cases beside the feature. `steps` keeps the lock file from one manifest to the next |

```bash
H=~/.olympus/skills/author/references/pixi-solve-harness      # builds: target/debug/pixi of each tree, copied to bins/
python3 $H/fuzz.py bins/pin bins/solver 1 100                  # half a minute
python3 $H/fuzz_locked.py bins/pin bins/solver 1 100
python3 $H/corrected.py pin=bins/pin reference=bins/reference solver=bins/solver
python3 $H/edges.py pin=bins/pin reference=bins/reference solver=bins/solver
```

Run afterwards on all nine agent solutions of #4569, it gave the official grades. `corrected.py` prints CHECK FAILS in three of its five cases for each of the four Orions and never for a Vega or a blind solver. `fuzz.py` and `fuzz_locked.py` find the Vega that failed (2 and 5 of 100 cases) and nothing in the two that passed. Two cases of `fuzz_locked.py` (seeds 9 and 43) fail for the reference and every correct solution as well: that is the bug of the pin in section 3, so compare the seeds and not only the number.

### How tasks run, and which runs are skipped

For a feature that changes a task, its templates, its environment or an option of `pixi run`, use [pixi-task-harness](pixi-task-harness) of #3835. A workspace without packages needs no network, and a whole `pixi run` takes 70 ms.

| File | Use |
| --- | --- |
| `cache.py` | 22 cached tasks, each with something changed around it: another folder, an unused table, an option for another variable, an argument, an edited file. One letter for each run says whether it ran or was skipped. **Run this one first: it holds the row that failed all eight Orions and the row that Trial QA struck a Vega for** |
| `values.py` | random files with features, environments, arguments and entries. The pin judges the same file with every value written out by hand |
| `no_task.sh` | a wrong value of a new option in every way that `pixi run` can end without running a task. Set `FLAG`, `GOOD` and `BAD` |

```bash
H=~/.olympus/skills/author/references/pixi-task-harness      # builds: target/debug/pixi of each tree, copied to bins/
python3 $H/cache.py reference=bins/reference pin=bins/pin solver=bins/solver      # 20 seconds, up to a dozen programs at once
python3 $H/values.py bins/pin bins/solver 1 150                                    # a minute
bash $H/no_task.sh reference=bins/reference solver=bins/solver                     # seconds
```

### What a package is built with

For a feature that changes how packages in the workspace are resolved, built, shared or cached (`pixi-build`, `[package]`, run exports, build variants), use [pixi-build-harness](pixi-build-harness) of #6940. A fake build backend answers over JSON-RPC and writes into each package the packages that it found in its build and host prefix. So the installed files say what was used, no expected value is needed, and nothing goes to the network. An install takes 0.2 to 0.5 seconds.

| File | Use |
| --- | --- |
| `cases.py` | **Run this one first.** 15 small workspaces, a minute for eleven solutions, one letter each: installs, refuses, or built with something else. It gives a fault for all six Orions and for the Vega that Trial QA struck, and none for the reference and the two verified Vegas |
| `workspaces.py` | random workspaces. `run` compares any number of solutions, `show` prints one, `shrink` makes it small. `KINDS` lists what they can contain: a new feature adds its own key there and rewrites `rule()` |
| `recording-backend.py` | the backend. `pin = "exact"` under `[package.build.config]` pins the compiler, `noarch = true` builds for every platform |
| `channel.py` | a channel of tiny real packages with dependencies and all four kinds of run export |
| `Dockerfile`, `test.sh` | built and accepted at `369d88956fac` |

```bash
H=~/.olympus/skills/author/references/pixi-build-harness      # builds: target/debug/pixi of each tree, copied to bins/
python3 $H/cases.py pin=bins/pin reference=bins/reference solver=bins/solver
EASY=1 SMALL=1 python3 $H/workspaces.py run 1 60 reference=bins/reference solver=bins/solver      # under a minute
python3 $H/workspaces.py show 17 reference=bins/reference solver=bins/solver
```

EASY=1 uses wide ranges only, so a refusal has no excuse. A workspace that every solution refuses is counted and not printed. Over 200 workspaces (seeds 3000 to 3199) it showed the fault of five Orions in 6 and the faults of the struck Vega in 3. The sixth Orion never stood out, and `cases.py` has its case. So the table comes first, and the random run is for what nobody has thought of. The [accepted test file](https://github.com/nabeel-source/Olympus-subs/blob/9ad9038dcf3be05f72cb253fcf49ea4b6f532e4b/pixi-6940/deliverables/test.patch) does the same in Rust: `Bench` with `install`, `built_with` and `builds`, and the test program itself is the backend.

### What git left of a lock file, and which build of a version is locked

For a feature that reads a lock file which another program has changed, use [pixi-merge-harness](pixi-merge-harness) of #6957. It makes real merges with git on small channels on disk and needs no package. **Its `builds.py` is also for anything else that changes what is solved:** it is the only script here in which a version has several builds, each made for another version of its neighbour, as real conda packages are.

| File | Use |
| --- | --- |
| `cases.py` | **Run this one first.** 13 deciding merges in both directions, ten seconds for nine solutions, one letter each. The judge is a new lock file with the same versions, compared field by field. It gives a fault for all four Orions, for both failed Vegas and for the reference before its last repair, and none for the accepted reference and the verified Vega |
| `merges.py` | random projects with several environments and platforms. Each branch updates, adds or removes something with the pin, and the pin judges the two complete files |
| `builds.py` | one channel with many builds of each version, and every combination of them tried by the script itself |

```bash
H=~/.olympus/skills/author/references/pixi-merge-harness      # builds: target/debug/pixi of each tree, copied to bins/
python3 $H/cases.py bins/pin reference=bins/reference solver=bins/solver
python3 $H/merges.py bins/pin 1 60 reference=bins/reference solver=bins/solver      # half a minute
python3 $H/builds.py bins/pin 1 50 reference=bins/reference solver=bins/solver      # half a minute
```

"lost" in `merges.py` means that git took the entry out of the file, so nobody can know its version. Leave that out of the tests. The [accepted test file](https://github.com/nabeel-source/Olympus-subs/blob/76a5f52b73d077c25ffd81f062ad473c7bdb3e7a/pixi-6957/deliverables/test.patch) has the helper to copy, `assert_same_as_new_lock`, and git without personal settings (`GIT_CONFIG_GLOBAL=/dev/null`), because commit signing broke the tests in one container.

### Something outside the manifest counts as if it stood there, and every task with the editing commands

For a feature that takes packages, channels or settings from another place, use [pixi-include-harness](pixi-include-harness) of #3556. The pin judges the same manifest with everything written out by hand. Channels are `repodata.json` files on disk, and only `cases.py` makes real packages, so nothing needs a network.

| File | Use |
| --- | --- |
| `cases.py` | **Run this one first.** 19 rows in three blocks, 14 seconds for eight solutions, one letter each: with the feature, **without the feature**, and what the final prompt ruled out. It shows a fault for all six passes that Trial QA struck and for all twelve Orions. The two verified Vegas have one, `remove` on two platforms, which Trial QA did not object to |
| `plain.py` | random projects without the feature and a random editing command: exit code, manifest and lock file against the pin. The last struck pass differs in 11 of 120 |
| `edited.py` | the outside file changes, then a random command runs with random options, then `lock --check` |
| `fuzz.py` | random workspaces with one to three edits. `make` builds the workspace and `written_out` says what the pin gets, so a new feature changes these two. `WIDE=1` adds the spellings that #3556 ruled out |
| `commands.py` | what `info`, `list`, `tree`, `export`, `channel list` and `feature list` print |

```bash
H=~/.olympus/skills/author/references/pixi-include-harness      # builds: target/debug/pixi of each tree, copied to bins/
python3 $H/cases.py pin=bins/pin reference=bins/reference solver=bins/solver      # 14 seconds
python3 $H/plain.py bins/pin 120 reference=bins/reference solver=bins/solver      # 10 seconds each
python3 $H/edited.py bins/pin bins/solver 1 200 && python3 $H/fuzz.py bins/pin bins/solver 1 200 && python3 $H/commands.py bins/pin bins/solver 1 40
```

`plain.py` cannot see what its generator does not write: a channel listed by name and by URL is only in `cases.py`. "Two equally good answers" shows as a lock file that differs in `fuzz.py` when a solution hands the packages to the solver in another order. That is no fault.

**Grade a saved solution without building the tests again.** They start the program at the path of `CARGO_BIN_EXE_pixi`, which is fixed when they are compiled. Keep a built `pixi` of every solution, copy one after the other to `target/debug/pixi`, and start the compiled test program (`target/debug/deps/<name>-<hash>`) from `crates/pixi`. 34 tests take well under a minute that way, against several for a build.

**Hidden tests can start the real program.** A test file in `crates/pixi/tests/` gets the built binary as `::std::env!("CARGO_BIN_EXE_pixi")`. The [accepted test file](https://github.com/nabeel-source/Olympus-subs/blob/68bd762e683e0c036fd857133de6066046387e09/pixi-4569/deliverables/test.patch) has the helpers `publish`, `pixi`, `lock` and `packages`, 17 tests in 295 lines, and runs in under three seconds. It is shorter than `pixi_process.rs`. Give each test its own `PIXI_HOME` and `PIXI_CACHE_DIR`. The [wrong designs](https://github.com/nabeel-source/Olympus-subs/blob/68bd762e683e0c036fd857133de6066046387e09/pixi-4569/fp/wrong/designs.py) take about a minute each.

**Before any solver counts as a pass, lay its tree out as Shipd does** and run `base` as well as `new`:

```bash
~/.olympus/skills/author/scripts/graded-tree.sh wt <pin> solver.patch deliverables/test.patch && (cd wt && ./test.sh --output_path base.xml base)
```

## 2. What cost a check

- **All standard macros need the full path**, not only the asserts: `::std::assert_eq!`, `::std::format!`, `::std::vec!`, `::std::env!`. `pixi_api` has `use pixi_core as core`, and Verify Solution reports macro shadowing before any test runs. On #4569 only the asserts had it, and a run was lost. #3835 and #6940 lost one each as well, so `twobytwo` now refuses such a file ([`rust-tests-lint.py`](../../automode/scripts/rust-tests-lint.py) `deliverables/test.patch` checks it alone). Test Quality mentions the spelling and does not block on it.
- **Read stdout and stderr from two files.** The snapshot library writes a notice to stderr, and in one log it lands behind `... ok`. One test in 689 then counts as failed.
- **No base test may sit in a file that the solution changes.** Verify Solution failed with 196 of them. The `--skip` list in `test.sh` covers `feature.rs`, `document.rs`, `workspace.rs`, `toml/manifest.rs` and the environment files. Check it again whenever the solution touches another file.
- **Two worktrees with one build folder hand each other stale crates.** `test_platform_remove` failing on `[ 'win-64']` is the sign. The scripts touch the sources that solvers like to change.
- **The grader compiles all 1,122 packages again,** because it uses its own clean copy of the registry. `base` took 152 to 288 seconds in 16 graded runs of #6940. Two cargo calls took 230 where one took 206, and 2 of 8 runs had run into the 570 seconds before. With `SOURCE_DATE_EPOCH` unset, Shipd's other sandbox needs 13 seconds in place of 192 ([numbers](../../automode/references/approved-pixi-6940.md#the-time-limit-of-rust)). Read the time from Verify Solution, never from Verify Tests.
- **One gate for one build folder.** Two at once link the test program under each other, and 27 of 34 good tests read red.
- **`lock_v6_platform_tests` stays out of `base`.** It sets `PIXI_OVERRIDE_PLATFORM` for the whole process, and tests beside it then fail now and then ("does not support 'osx-arm64' on this machine", 4 of 1,867 runs). It failed Verify Flakiness on #6957.
- **`docs/workspace/lock_file.md` has four lines with CRLF** (5, 14, 42 and 85). A script that rewrites the file in text mode changes them, the patch then holds carriage returns, and the grader cannot apply it. Add the new section away from those lines and look for `\r` in both patches. The upload checks it too.
- `USER` is not set on the platform, so `activation::tests::test_get_linux_clean_environment_variables` fails there. Keep it out of `base`.

## 3. Rows to write, or to rule out, before the first upload

Everything that edits the user's file is a product of four lists. Write a row where the answers differ, and a fact in the prompt where the pin is already wrong without the new key.

| List | Members |
| --- | --- |
| How a thing is written | `[feature.b]`, only subtables, dotted under `[feature]`, inline; in `pyproject.toml` also an extra or a dependency group with no table at all |
| Who names it | nothing, an environment, another feature, both, a feature that no environment uses |
| What is taken away | the feature; its last or one of two tasks, packages, variables, scripts; for one platform; two of these in a row; a platform given twice |
| What stands around it | comments above, behind and inside; a list over several lines; a first, last or only name |

| Row | Who misses it |
| --- | --- |
| an extra or group that nothing names goes when it is emptied | all twelve Orions |
| the same edit in a file without the new key, in `base` | the same |
| a chain of 20,000, and one closed into a loop | every Vega that was not warned |
| a feature with only an emptied table, still named by another feature | Vegas, unless the text says "task or dependency" and not only "activation" |
| two edits on one loaded manifest: the package, then the variable | the reference, until a reviewer tried it |
| a name twice in one list of the new key | the first four Orions |

**Wrong at the pin, so rule it out:** an environment left with only `no-default-feature` or empty tables does not load; a group that another group includes breaks the file when it is emptied; the only task of an environment without `features` does; `pixi import` and `environment add` write a file that does not load when `pypi-options` conflict; comments in the list of an environment are lost when a feature is deleted.

**From #6756, found with the harness, by a solver or by a blind reviewer:**

| Row | Who misses it |
| --- | --- |
| a lock file that holds the old and the new name of an environment, which are now one | one Opus in three, one Vega in three |
| an environment renamed after newer packages came out keeps what is locked | every solution whose prompt does not say so |
| right after a rename: `update` of one package, `--frozen` | the first reference: "could not find a package named" |
| a name that several environments share, chosen by an alias in `default-environment` | the first reference |
| `workspace environment add X --force` keeps the other keys of the entry | an early Opus dropped the alias |
| renamed to `default`, which is always in the lock file; `workspace export conda-environment --from-lock-file` right after a rename | all solutions, or most of them. Left open there; rule it out if you ask for renames |

**From #4569, for anything that is solved or locked:**

| Row | Who misses it |
| --- | --- |
| the channel corrects the dependencies of a locked build, under the same URL, and something makes pixi solve again; then `lock --check` | **all four Orions**, 0 of 3 Vegas |
| the new list names a package that is also asked for directly; the others' limits on it must still not count | one Vega in three |
| a solve group: everybody has the setting, one has it, one has it and also asks for the package | nobody in the final runs |
| an extra (`plot[view]`) that needs the package, alone and in a solve group | nobody |
| the setting is added to a lock file and taken away again | nobody |
| the schemas: `schema.json`, `pyproject/schema.json` and `pyproject/partial-pixi.json` | nobody |

**From #3835, for anything that changes how a task runs:**

| Row | Who misses it |
| --- | --- |
| a cached task with `env = { X = "{{ pixi.init_cwd }}" }` is skipped from another folder, in a file without the new key. In `base` | **all eight Orions**, 0 of 8 Vegas |
| the same in a file that has the new table, for a task that does not use it | all eight Orions, one Vega in eight, two blind Opus in three |
| a wrong name behind the new option is refused without a task as well (`pixi run --var profil=x`) | nine of nine Claude solvers, until the prompt said so |
| a new value that only `env` uses makes a cached task run again, with `inputs` and with `outputs` | three blind Opus in six |
| a dry run prints a command with an unknown name as it is written, and exits 0 | three Orions in eight |
| `--skip-deps` builds its task on a path of its own; a typed value and a default of an argument; positional and named `args` of an entry | nobody, but Test Quality blocked until an entry had a row |
| `--var x` without an equals sign, `--var x=`, and a value with a second equals sign | nobody, and Test Quality blocked on the first two |
| the three schema files take the prompt's own examples and refuse its two errors, tested on whole manifests | nobody. Trial QA wanted more than a look at the structure |

**From #6940, for anything that changes how a source package is built:**

| Row | Who misses it |
| --- | --- |
| the compiler's run export pins another package (`runtime >=2`) that the library does not list; weak, strong and as a constraint, from build and from host | **five of six Orions**, 0 of 6 Vegas |
| a library on a library, under a compiler that pins itself and its runtime, while the environment names only the compiler | **five of six Orions**, 0 of 6 Vegas |
| a range with `when = "__win"` in one section and `*` in the other | one Orion in six, one Vega in six |
| `[workspace.build-variants]` with a wide range: the variant that fits the environment, also for a library on a library | seven of seven, and the reference, until the prompt named variants |
| the host compiler pinned to the build compiler | two Vegas in three, until the prompt said so |
| a build requirement that rules a version out holds back that package and not the others | five of seven, until the prompt said so |
| an exact pin and a run export written as a constraint; a dependency from host only, from build only; three libraries on top of each other; a second install that compiles nothing | nobody in the final runs, but Test Quality blocked on the first two |

**From #6957, for a file that git has merged, and for anything that joins two lock files:**

| Row | Who misses it |
| --- | --- |
| an entry without a conflict marker holds the size or time of the entry next door; compare every field with a new lock file | **all four Orions**, 0 of 3 Vegas |
| the higher version needs a build that neither branch locked (`app 2` for `core 1`, and the other branch has `core 2`) | **all four Orions**, one Vega in three, and the reference |
| one branch removed a platform or renamed it, the other updated a package | three Orions in four, two Vegas in three, and the reference |
| an unmarked entry holds another build's checksum, so `pixi install` stops | three Orions in four |
| `solve-strategy = "lowest"`, and 200 packages of which two do not fit together | the reference after its first repair |
| `pixi lock --dry-run` leaves the file alone; Windows line endings (`core.autocrlf=true`) | nobody, and Test Quality blocked on both |
| `add`, `remove` and `upgrade` with `--locked` or `--frozen` touch neither file | an early reference: `add --frozen` had already changed the manifest |

**From #3556, for a command whose input can change behind its back, and for every task with the editing commands:**

| Row | Who misses it |
| --- | --- |
| the outside file changed and pixi.toml lists nothing: `upgrade`, then `lock --check`; also with `--json` and `--exclude` | three Vegas in four and the reference, until the prompt said so |
| the same with `-f` of a feature that includes nothing | **four of four Orions**, three Vegas in four |
| the same without `--no-install`: the installed environment follows | four Orions in eight, once the prompt had the first row |
| `remove app --feature gpu`, where only the other file lists `app`: no suggestion of a command that fails as well | five Orions in twelve, two Vegas in nine. Trial QA found it fair |
| a pyproject.toml without the feature: `upgrade python tool`, python only from `requires-python`. In `base` | one Orion in twelve, a struck pass |
| a channel listed by name and by URL stays listed twice, without the feature. In `base` | two Orions and a Vega, after a hint about channels |
| python from `requires-python`, from the table, from either file: 48 combinations | nobody, and Test Quality blocked on one of them |
| `requires-python`, an unknown key in the new table, `{}` in the schema, a build string | nobody, and each blocked once |
| `NumPy=1`, `package[url=...]`, `URL::package`, a channel in two spellings | everybody, or nearly. Ruled out with one sentence |

**Wrong at the pin, so rule it out:** a package needed only under a condition (`theme[when="qt"]`) in a solve group makes `lock --check` refuse a fresh lock file. `remove python` in a `pyproject.toml` with `requires-python`, and `remove` of the last package of a feature that an environment uses, both leave a state that `lock --check` refuses (Trial QA called the first one old behaviour in all four rounds of #3556). So does a corrected record that two environments share when only one of them is solved again.

**Private names that existing tests call**, so a solver who renames them breaks the build: `lock_file::platform_rename::align_platform_names` (`satisfiability/tests.rs`). Look for others on the solver's way with `git grep -n "crate::" <pin> -- '*tests.rs' '*/tests/*'`.

## 4. Facts

- `TaskHash` (`pixi_task/src/task_hash.rs`) compares the command, the inputs and the outputs of a cached task, and not `env`: an edited literal `env` value does not make it run again. A name that nothing defines matters only when the command really runs.
- With a task argument used only in `env`, the pin runs `a`, runs `b`, and then skips `a` although the last output is that of `b`. So a leftover value after an override can be argued both ways: leave it out of the tests.
- A rebuild with the hidden tests takes about 2.5 minutes for each solution. The scripts of the harnesses only need the program, so build once and keep a copy in `bins/`.
- The solver gets the records of the old lock file as separate candidates and prefers them. The channel may have other dependencies for the same URL by then. Whatever changes records for the solver has to change both kinds, and to put each one back from its own original.
- `FeaturesExt` on a solve group joins the features of all its environments. A setting that should count only when every environment has it needs its own function in `grouped_environment.rs`.
- `spawn_extract_environment_task` (`update.rs`) splits a solved group into environments, and `satisfiability/platform.rs` walks the lock file for `--check`. A change to what an environment holds has to reach both.
- A new field in `SolvePixiEnvironmentSpec` breaks `crates/pixi_command_dispatcher/tests/integration/main.rs`, so that test target cannot be in `base`.
- `resolve_source_record.rs` solves the build and host prefix of a source package without knowing the environment. `compute_artifact_cache_key` already covers the hash of everything in both, so two different records give two builds, and equal ones share one.
- The conda solver breaks ties between equal candidates at random. A test about variants needs ten environments, or a wrong solution passes now and then.
- `./my-package` in the lock file must keep its `./`: `test_source_record_roundtrips_through_lock_file` failed two Orions that normalised it.
- `load_lock_file` (`update.rs`) reads the lock file for almost every command. `add`, `upgrade` and `remove` change the manifest before they get there, through `workspace_mut.rs`, `upgrade.rs` and `pixi_api/.../remove/mod.rs`, so a refusal has to come earlier in those three. `pixi workspace export` reads the file on its own.
- A `[system-requirements]` table gives the platform another name in the lock file (`linux-64-linux-6-1`). To everything that compares by name it is a new platform.
- `pixi init` writes `pixi.lock merge=binary` into `.gitattributes`. With it git leaves no markers and keeps our side.
- `pixi lock --with-constraint bolt==2` locks a chosen version, so a test can make any state of a lock file with the program itself.
- `schema/model.py` with pydantic 2.14.4 writes the three committed schema files byte for byte.
- `pixi tree`, `install --skip-with-deps` and `--only` read `depends` out of the lock file on their own (`pixi_cli/src/tree.rs`, `install_subset.rs`).
- Four places read an environment's list without going through one function: `pixi_core/src/workspace/environment.rs`, `pixi_task_resolve/src/environment.rs`, the platform composition in `manifests/workspace.rs`, and `pixi_cli/src/workspace/activation.rs`. `import.rs` writes one.
- `pixi_toml_edit::retain_array_elements` keeps a comment line above a removed element and drops the one behind it. It leaves `[ "x"]` when the first element of a line goes.
- `remove_pypi_requirement` deletes an emptied array. `repair_activation_anchor` keeps a feature that an environment names, for activation only.
- When a lock file is loaded, `lock_file/platform_rename.rs` moves locked platforms to the names in the manifest without a new solve. Anything else that is stored under a name belongs in that pass. `outdated.rs` decides which locked environments are removed.
- `PIXI_ENVIRONMENT_NAME` only counts while `PIXI_IN_SHELL` is set. Trial QA asked for a row on that.
- `task remove` on the last task of an inline environment leaves a file that does not load, already at the pin.
- An unused feature is a warning and not an error. `extends` in `[workspace]`, a target or an environment is an unknown key.
- Loading 20,000 features takes about seven seconds in a debug build of the pin, so a test at that size costs that much per load.

- `prioritized_channels` (`features_ext.rs`) joins the channels of all features **by spelling**, for every workspace. A change there reaches everybody. `channel::package` in a conda file arrives as a URL with a slash at the end, and `pixi import` writes it without one.
- `Feature::dependencies` feeds the suggestions of `remove` (`pixi_cli/src/remove/error.rs`), the list of `upgrade`, `workspace feature list` and the "explicit" mark. Whatever is merged into it shows up in all of them.
- `ChannelConfig::canonical_name` blanks out a token in a URL. Use `strip_channel_alias` when the result goes back into a manifest.
- `toml/channel.rs` has unit tests of its own that `base` runs, so the solution must not touch it.
- `workspace channel list` prints the environments in random order. Sort them in a test.

## 5. Size and length

| | #5406 | #6756 | #4569 | #3835 | #6940 | #6957 | #3556 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| prompt | 394 words, the cap is 400 | 381 words | 313 words | 373 words | 396 words | 344 words | 309 words |
| reference | 498 changed lines in 16 files, with docs and three schema files | 475 in 33 files, the same extras | 296 in 25 files, the same extras | 518 in 29 files, the same extras | 572 in 9 files, no extras | 564 in 9 files, with docs | 445 in 21 files, the same extras |
| tests | 36 and 4 regression tests in 1,447 lines, `test.sh` 162 | 35 and 11 in 1,520 lines, `test.sh` 163 | 17 in 295 lines, `test.sh` 95 | 22 and 4 in 1,101 lines, `test.sh` 165 | 34 in 1,025 lines, `test.sh` 161 | 21 in 506 lines, `test.sh` 95 | 33 and 5 in 1,003 lines, `test.sh` 98 |
| Orion | 404K to 451K | 377K to 420K | 321K to 378K | 338K to 374K | 436K to 540K | 329K to 428K | 344K to 479K |
| Vega | 324K to 396K | 346K to 411K | 310K to 330K | 335K to 445K | 855K to 1,092K | 805K to 830K | 436K to 552K |
| the precheck's forecast | 197K on the placeholders, no warning on the real files | no warning | no warning | 199K on the real files, wrong by 140K | not under 200K | 197K, wrong by 132K | 196K, wrong by 148K |
| tokens, draft to Trial QA | 705, 42 hours | 275, 21 hours | 205, 10 hours | about 620, 29 hours | about 600, 60 hours | about 445, 28 hours | about 765, 30 hours |

The length comes from reading, not from the size of the change: 296 changed lines still took every Orion 321K or more.

**Naming more commands made a short walk long.** On #6957 the text first asked for `pixi lock` and `pixi install`, and the early Orion took 237K. With `add`, `remove`, `update`, `run` and `list`, and with `--locked` and `--frozen` for each, no Orion took less than 329K. The feature was the same.

**Measure the length with a blind solver, and believe that over the forecast and over a similar task.** For #3835 the precheck forecast 199K, and pixi #4287, which changes the same task code, had been solved at 204K. Two local solvers took 383K and 290K on the real prompt, and no Orion took less than 338K.
