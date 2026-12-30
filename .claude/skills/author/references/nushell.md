# Nushell recipe: the harness, the rows to write and the checks

Read this before building or repairing a Nushell challenge. Most of it also holds for any Rust command-line program. The history is in the cases of [#17282](../../automode/references/approved-nushell-17282.md), [#13632](../../automode/references/approved-nushell-13632.md) and [#16358](../../automode/references/approved-nushell-16358.md).

**Which harness?** New syntax, processes, files or exit codes: sections 1 to 7. A feature that changes what commands do with values, tables or cell paths: [section 8](#8-features-that-change-what-commands-do-with-values) first. A feature that changes signatures, flags or how commands are called: sections 1 to 3, then [section 9](#9-features-that-change-signatures-or-calls).

| Problem | Subject | Pools |
| --- | --- | --- |
| [#17282](../../automode/references/approved-nushell-17282.md) | a file as an external command's stdin, `<in` | Orion 0/5, Vega 1/2 |
| [#13632](../../automode/references/approved-nushell-13632.md) | row numbers in the cell paths of about 57 commands | Orion 0/4, Vega 1/1 |
| [#16358](../../automode/references/approved-nushell-16358.md) | required flags in `def` and `extern`, `--name!` | Orion 0/4, Vega 1/1 |

#18876 (SQL pushdown for `where`) and #19259 were accepted earlier and have no case file.

## 1. The harness

[nushell-cli-harness](nushell-cli-harness) holds the accepted #17282 files, unchanged, and three scripts:

| File | Use |
| --- | --- |
| `Dockerfile` | built and accepted at `2fe61c80` (Rust 1.98.1). Take the toolchain from `rust-toolchain.toml` at a new pin |
| `test.sh` | `base` and `new` modes and a JUnit report. It names every test that did not run, and refuses a changed `.cargo` folder |
| `reader_7c41e9d2.rs` | a helper program in `crates/testbins`. It logs its arguments and one variable, copies stdin to stdout, and can fail |
| `stdin_from_file_7c41e9d2.rs` | the test file. Copy `Sandbox`: a private folder, `nu` as a real process, a deadline, and a kill of everything it started |
| `grade.sh` | the hidden tests on any number of patches, 15 to 45 seconds each after the first build |
| `mutants.sh` | every mutant of the reference, about 20 minutes for 105 |
| `compare.py` | generated programs on several builds of `nu`, about 1,000 a minute |
| `call_matrix.py` | 6,200 calls to a command with an option, judged by the pin, a minute for each build. See [section 9](#9-features-that-change-signatures-or-calls) |
| `quick.sh` | the test file on saved builds without cargo, seconds each. Use it while you write rows |

```bash
export REPO=$PWD/repo PIN=<commit> TESTS=$PWD/deliverables/test.patch WORK=/tmp/grade
H=~/.olympus/skills/author/references/nushell-cli-harness
$H/grade.sh --keep /tmp/nu deliverables/solution.patch fp/patches/*.patch fp/wrong/*.patch
$H/mutants.sh deliverables/solution.patch
$H/compare.py /tmp/nu/nu-solution /tmp/nu/nu-rd*          # name the solver builds you have
```

`grade.sh` and `mutants.sh` share one build folder, so run one at a time. Any other `cargo build` in that folder can hand back the program of the last graded patch, because cargo compares file times: touch the changed files first, and check the new build with one call that only it answers. `olympus.sh mutscan` uses a new tree for each mutant, so cargo compiles all of Nushell's own crates again every time. That is why `mutants.sh` exists.

For a new feature, change these in `test.sh`: `pin`, `new_mod`, the helper's path in `new_files`, and the base tests. For `compare.py`, write your own `STATEMENTS` and `WRAPPERS` and pass them with `--shapes`.

## 2. What Verify Solution refuses

Each of these cost one run. A run takes 3 to 50 minutes, because the platform compiles 988 crates from nothing.

| Fail | Rule |
| --- | --- |
| "macro shadowing" | write `::std::assert_eq!`, `::std::format!`, `::std::env!` and the rest with the full path in hidden test files |
| the tree changed during the run (`.cargo/audit.toml`) | never restore or rewrite files in `test.sh`. Compare them with the pin and fail when they differ |
| 22 base tests could not be protected | base mode must not include `--lib`: those tests sit inside the source files that the solution changes. Use the test targets under `tests/` |
| 3 base tests fail on the platform only | `run_external::non_executable_shebang_interpreter_error` depends on the machine. Skip it by its exact name |
| out of memory at 32 GiB | an endless command at the pin; see section 3 |

**The platform compiles from nothing because its grader brings its own copy of the registry.** Put `SOURCE_DATE_EPOCH` into the `unset` line of `test.sh`, call cargo once per mode, and never name `CARGO_HOME` there ([numbers from pixi #6940](../../automode/references/approved-pixi-6940.md#the-time-limit-of-rust)). `twobytwo` checks the first and the last, and refuses bare macros.

One `test.sh` run may take 10 minutes. The accepted runner stops each step at a shared limit of 570 seconds and gives the test program 100 of them.

## 3. Tests that start processes

- **Start `nu` in its own process group** (`process_group(0)`), and kill the whole group at the end of every run. Killing `nu` alone leaves its commands running and holding the pipe.
- **Make an endless producer slow**: `while echo x; do /bin/sleep 0.01; done`, never `yes`. At the pin, and in a wrong solution, nothing limits what it writes.
- **Read the red run.** Each test must fail with its own message. `grade.sh` says so when the test program died. Watch the memory once: under 300 MB is normal here.
- **Write a log line in one call.** Two commands of one pipeline write to the same log, and split writes mix.
- **Give stdin something recognisable** (`typed`), so a command that wrongly reads the terminal is visible.
- **Assert the arguments, the bytes and the order of starts**, not the wording of an error. For a refusal, assert that nothing was started, with a command placed in front of the refused one.
- Nushell's own rules ban `std::time::Instant`, and Test Quality noted it. It did not block.
- Four of the seven graders of the last cohort noted that `typos`, which the repository's `AGENTS.md` tells agents to run, was missing from the image. It did not block either. Installing it before the image is frozen should end the note; this has not been tried.

## 4. Rows to write before the first upload

Test Quality and Trial QA asked for these one round at a time. For new syntax in a shell, write them all at once.

| Group | Rows |
| --- | --- |
| Spelling | each spelling; quoted; words that only begin or end with it (`<info`, `x<in`, `<IN`); inside lists, records and patterns |
| Position | first word; no command in front; where a file name belongs; after a comparison; last with nothing after it; twice |
| Commands that take it | bare, `^`, a computed name, an alias, an alias to an `extern`, `extern`, an `extern` from a module, `NAME=value` in front, in a script and in `nu -c` |
| Commands that refuse it | a builtin, a custom command, a block, a subexpression, `run-external`, `exec`, a plain value |
| Keywords, which have their own parsers | `def`, `export def`, `extern`, `let`, `mut`, `const`, `type`, `for`, `if`, `where`, `use`, `hide`, `module`, `source`, `overlay new`, `export-env`, an alias to one of them, an alias definition |
| Expression places that are easy to forget | `match` guard, `match` result, attribute arguments (`@example`) |
| Input | nothing piped, a value, an external command, one that fails, one that never ends, a value of a type the command does not accept |
| Blocks | `$in` in the new part only; **the new part in one statement and `$in` in a later one**; closures that capture a variable; `each`, `do`, `def` |
| Files | missing, a directory, empty, `/dev/null`, `~`, a name with a space, an expression; an output file that must keep its old content after an error |
| Scripts | `nu script.nu '<in'` keeps the word as an argument (`deparse.rs` rebuilds the command line) |

Put rows of different rules in different tests. A test stops at its first failing row, and the platform's log then hides the later misses.

## 5. The layers of a syntax change

The accepted #17282 reference touched each of these, and leaving any of them out turned a test red or broke the build:

| Layer | Files | What goes wrong |
| --- | --- | --- |
| Lexer | `nu-parser/src/lex.rs` | the word is taken inside lists |
| Grouping | `lite_parser.rs` | a missing file, a second one, attributes |
| Parsers | `parse_pipelines.rs`, `parse_expressions.rs`, `parse_module.rs`, `parse_patterns.rs`, `parse_alias.rs`, `parse_literals.rs`, `parse_signatures.rs`, `parse_source.rs` | keywords skip the usual path, so each needs its own refusal |
| Types | `type_check.rs` | it still checks the piped value |
| Variables | `parse_captures_compile.rs`, `nu-protocol/src/ast/pipeline.rs`, `traverse.rs` | a closure misses a variable; `$in` is not seen |
| Script arguments | `deparse.rs` | a plain argument turns into syntax |
| Compiler | `nu-engine/src/compile/` | registers and the order in which files are opened |
| Evaluator | `nu-engine/src/eval_ir.rs` | the exit status of the piped command is lost with its data |

Two facts about the compiler that cost time:
- `next_register()` can hand out the output register when a block's input is being held for a later statement. Claim `out_reg` first, with `load_empty(out_reg)`. The submitted #17282 reference and one agent both got this wrong.
- Data and exit status travel together in `PipelineExecutionData`. Replace its `body` and keep the rest.

## 6. Probes for every pass, and for the reference

Run `compare.py` with every build you have. **Two builds can share a bug**: on #17282 the reference and the passing Vega agreed on 100 of 100 programs, while the reference stood alone against six other builds on about 30 percent. Use at least three builds that were written separately, failing runs included.

When the others disagree with each other, run the program on the untouched pin without the new syntax. Two differences of that kind are old Nushell behaviour: `'x' | (^cat f; $in)` and `'x' | FOO=bar ^cat $in` both say "variable not found" at the pin.

Also run `[{name: abc}] | ($in | first).name out> f.txt`. Five of thirteen agent runs broke this existing redirection, and no hidden test covers it. Trial QA found it by hand in runs that had failed anyway. Trial QA might strike a pass for it, so give it a row next time.

## 7. Order of work

| Step | Time on #17282 | With this recipe |
| --- | --- | --- |
| Build, tests, first proof | 1 h | the harness is ready; most of the time goes to the rows in section 4 |
| Reference: mutants and generated programs | done a day too late | 30 minutes, before the first upload |
| Verify Solution | four fails, then a pass; 1.8 h in runs alone | one run, about 50 minutes |
| Test Quality | five fails, about an hour each with the repair | section 4 first, then an independent reader who has not seen the history. Take every gap that reader names |
| Agent runs | 1 to 1.7 h a cohort | four Orion, and two Vega beside them when Orion is unlikely to solve it |

## 8. Features that change what commands do with values

[nushell-inprocess-harness](nushell-inprocess-harness) holds the accepted #13632 runner and Dockerfile, unchanged, and a comparison that needs no expected values. The tests call `nu_test_support` inside the test process, so no `nu` is started and no `nu` binary is built.

| File | Use |
| --- | --- |
| `Dockerfile` | nextest 0.9.72 and the test targets of three crates, built once. The target folder is outside `/app` |
| `test.sh` | `base` (883 cases, chosen by module) and `new`. Verify Solution never failed it in 20 runs. For a new feature change `pin`, `new_tests`, `mark` and the two selections. Each test must print `mark` as its last line, or it counts as failed |
| `programs.py` | writes random programs in four sets, each with its own judge |
| `probe.sh`, `zz_probe.rs` | runs them in one build, about 500 a minute |
| `tally.py` | counts and shows what differs, by build |

```bash
H=~/.olympus/skills/author/references/nushell-inprocess-harness
python3 $H/programs.py /tmp/p --count 300
$H/probe.sh repo /opt/target-ref /tmp/p ref & $H/probe.sh pin-tree /opt/target-pin /tmp/p pin & wait   # one target folder for each tree
python3 $H/tally.py /tmp/p pin ref          # the pin first, then every build you have
```

Five builds took two minutes side by side. The result on saved #13632 builds:

| Set | Judge | Reference | A Vega that Trial QA struck | An Orion that Trial QA struck | A solver like the final pass |
| --- | --- | --- | --- | --- | --- |
| `row` | `update` | 1 of 300 | 2 | 3 | 0 |
| `several` | the command once for each path | 0 of 300 | **22** | 0 | 0 |
| `before` | the untouched pin | 0 of 299 | 0 | **11** | 0 |
| `typed` | the same call without `let` | **63 of 144** | not run | 0 | not run |

The reference's `typed` rows are its known defect, which the prompt puts out of scope. **The programs cannot see how many rows were read.** Test that with a stream that counts, as `rows_read_until_it_fails` does in the [accepted tests](https://github.com/nabeel-source/Olympus-subs/blob/c680780036a408835fee144a59140eaa9577ce42/nushell-13632/work/row_paths_8b41c6e3.rs).

**Rows to write, or to name as out of scope, before the first upload.** Test Quality and Trial QA asked for these one or two at a time:

| Group | Rows |
| --- | --- |
| Path | `1`, `1.a`, `a.1`, `1.a.0`, a nested table `0.t.n`, two numbers into a list of lists; `?` and `!` on each part; a missing row, column or item; a huge index |
| Several paths | the same one twice; a row beside a column; the first one that fails decides the error; nothing is read past it |
| Value in the cell | null, an error, a list, a record, a table, an empty one, binary data, a mixed list |
| Input | table, list, stream, record, single value, empty, endless range (`1..`), range, database table, matrix |
| What must stay | paths without a row number, null cells under `a?` included; records; pipeline metadata; one row at a time, tested with `first 1` |
| Command | its flags, its declared input types (they refuse a table before the command runs), its declared output type under `let` |
| Error | the kind and the place it points to; raised at once, or only when the row is read |

**Facts that cost time**
- Commands that share `operate` in `nu-cmd-base/src/input_handler.rs` change together. About thirteen others have a loop of their own: `str upcase` and its relatives, `str escape-regex`, `ansi link`, `ansi gradient` and the element-wise `math` commands. Search for `rest` cell paths before you state the scope.
- To act like `update`, do what it does: read the cell, run the command on it as piped input, write it back. An own walk through the path went wrong on nested tables, nulls and lists.
- `into bool --relaxed` takes null and most commands refuse it, so a common rule for null is wrong somewhere.
- The experimental option `reorder-cell-paths` changes how `a.1` is read. Run the comparisons once with `NU_REORDER_OFF=1 probe.sh ...`. The shell's own variable, `NU_EXPERIMENTAL_OPTIONS`, has no effect on tests inside the process.
- An endless range in a test fills the grader's memory with a wrong solution. The accepted test limits its own process with Nushell's `ulimit`.
- Wrong-design patches are built from the reference. Build them again whenever it changes.

## 9. Features that change signatures or calls

The mark, the flag or the new parameter is usually ten lines. The work is in every way to call a command that the parser does not see. [#16358](../../automode/references/approved-nushell-16358.md) used the harness of section 1 with its `Dockerfile` unchanged. Its [test file](https://github.com/nabeel-source/Olympus-subs/blob/9769929c16fe58315010e4cdec9a9df3691963bd/nushell-16358/src/required_flags_5e93b0c7.rs) is the one to copy: each row is a call and what it does, the body writes a file so that "did not run" can be checked, and a fake program for `extern` logs its arguments.

```bash
H=~/.olympus/skills/author/references/nushell-cli-harness
$H/quick.sh required_flags_5e93b0c7.rs /tmp/nu solution rd72h91w     # seconds, while you write rows
$H/call_matrix.py /tmp/nu/nu-pin /tmp/nu/nu-solution /tmp/nu/nu-rd*  # edit its tables and judge() for your feature
```

**Rows to write, or to rule out in the text, before the first upload.** Most of these cost a paid check, a Vega or a pass:

| Group | Rows |
| --- | --- |
| Kinds of command | `def`; `def --wrapped`, also with a `--help` switch of its own; `extern`, `extern --strict` and one from a module; a closure `{\|--x: int\| }`; a script's `main` and a subcommand |
| Ways to call | direct, alias, alias that already holds the option, `use`, `run`, `nu script.nu`, `...{record}`, `...$list`, a converter (`from foo` through `open`), a custom completer (`--ide-complete`) |
| Spellings | `--name a`, `--name=a`, `-n a`, `-ln a`, for an `extern` also `-na` and `-lna`; after `--`; as the value of another flag |
| Values | null for a type that refuses it and for one that takes it, `($v)`, a default |
| Help | `--help` and `-h`, alone, with the option given, after `--`, after an alias that ends in a flag |
| Output | `help`, `scope commands` (`is_optional`), `view source` read back in with `source` |
| What must stay | the same calls without the new syntax; `!` or the new sign where it is an error today |

**Facts that cost time**
- `Flag.required` exists for built-in commands. `check_call` in `parse_calls.rs` reports a missing one, but not when the call has a spread.
- Values reach a custom command in two places: `gather_arguments` in `eval_ir.rs` (calls, converters) and `CallEval` in `eval.rs` (`run`, closures, completers). A completer is called without any flag.
- A wrapped command gets `--help` and `-h` in its rest arguments. `signature.add_help()` takes both away and forbids a `--help` switch of its own.
- An `extern` gets `-na` as one word that the parser does not read. `--help` goes to the program. After an alias that ends in a flag, `compile/call.rs` shows Nushell's help instead once `--help` is a named argument of the call.
- Closures use the same signature parser as `def` (`parse_closure_signature`), and nothing can pass them a flag.
- A call above the definition does not know `--help` today. `view source` fails on every `extern` today. Leave both alone and say so in the text.
