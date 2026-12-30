# xonsh recipe: the harness, the judge and the rows to write

Read this before building or repairing a xonsh challenge. Sections 1 and 4 also hold for any Python command-line program whose tests can start the program itself. The history is in the [#4020 case](../../automode/references/approved-xonsh-4020.md).

| Problem | Subject | Pools |
| --- | --- | --- |
| [#4020](../../automode/references/approved-xonsh-4020.md) | several commands inside `$( )` | Orion 0/4, Vega 1/4 |

## 1. The harness

[xonsh-cli-harness](xonsh-cli-harness) holds the accepted #4020 files, unchanged, and three scripts:

| File | Use |
| --- | --- |
| `Dockerfile` | built and accepted at `450219627c4c`. Offline, any user ID, a virtual environment in `/opt/venv` that only root can change |
| `test.sh` | `base` and `new` modes and a JUnit report. If fewer cases report than expected, it writes a failing report |
| `test_captured_commands_7d41c9ae.py` | the test file. Copy `run_xonsh`, `recorded` and `check` |
| `grade.sh` | the hidden tests on any number of patches, about a minute for three, without Docker |
| `seams.py` | 380 ways that the output of two commands can meet, against one command that prints the same text |
| `chains.py` | random chains inside `$( )`, against the same chain on a line of its own in the pin |

```bash
H=~/.olympus/skills/author/references/xonsh-cli-harness
REPO=repo PIN=<commit> TESTS=deliverables/test.patch PYTHON=venv/bin/python $H/grade.sh pin= reference=deliverables/solution.patch
python3 -I $H/seams.py venv/bin/python PIN_TREE REFERENCE_TREE
python3 -I $H/chains.py venv/bin/python PIN_TREE REFERENCE_TREE
```

**Why Reward Hacking found no hole in four runs.** Every test starts a real `python -m xonsh --no-rc -c` process. The pytest process never imports the repository: `-P`, `--noconftest`, `--import-mode=importlib`, `-c /dev/null`, no plugin loading except the timeout. Three cheats were tried (a forged report from a `conftest.py`, modules that shadow pytest, and pytest patched from inside the package), and every test stayed red.

**Three things `test.sh` must do:**
- delete `xonsh/parser_table.py` and `xonsh/completion_parser_table.py` first. The parser loads a stale table without checking it, so a grammar change would be graded on the old grammar;
- use a fixed `HOME`. Four upstream test names contain the home path, and a random one makes them differ between runs, which Verify Solution fails;
- leave `test_tools.py::test_to_logfile_opt` out of `base`. Its name depends on whether the user is root.

## 2. The judge is xonsh itself

Most features here have an answer in the pin: the same text on a line of its own, or one `sh -c` command that prints the same output. Let it answer thousands of generated inputs before the first upload. For any difference that you leave open, fill in [the WATCH table](../SKILL.md#the-watch-table) with the judge's real output.

## 3. Rows to write before the first upload

For anything that touches commands in brackets or in a chain:

| Row | Who misses it |
| --- | --- |
| a trailing `;`, with and without spaces | all eight Orions |
| output without a line end, then more output: `$(printf a; echo b)`, also with `$XONSH_SUBPROC_OUTPUT_FORMAT = 'list_lines'` | solvers that join finished text |
| a form feed or vertical tab where two outputs meet | solvers that glue lines together |
| `$(false && echo a) \|\| echo b`: the outer chain rescues the failure | two of four Vegas in the last cohort |
| `@(name)` in a class body, a function, a comprehension and a lambda | solvers that wrap each command in a lambda |
| arguments evaluated only when their command runs: `$(cd sub; echo $PWD)`, globs, skipped commands | solvers that evaluate everything first |
| a failing group before `;`: `$(false && echo a; echo b)` | nobody so far, and Test Quality blocked on its absence |
| `echo!` with and without text, after another command | the same |
| `$FOO=1 cmd` applies to one command only | nobody so far |
| the brackets that must not change: `!( )`, `$[ ]`, `![ ]`, `@$( )`, `$(( ))` | nobody so far |

Name the settings too. `$XONSH_SUBPROC_CMD_RAISE_ERROR` raises where a chain would go on, the documentation and a docstring disagree about it, and no Vega got it right. Test it or rule it out.

## 4. The race in captured commands

With `$THREAD_SUBPROCS` on, the default, a failed captured command is sometimes read as a success: once in 3,435 on a quiet host, up to 9 times in 30 on a loaded grader. Two threads collect the exit status, and the later one gets 0.

- Set `$THREAD_SUBPROCS = False` in every test with a failing command. That is safe for a single command and not for a failing **pipe**, which still loses its status under load (10 of 75 with eight processes). Do not test a failing pipe.
- Add one test with default settings, or Test Quality asks for it. Repeat each chain 30 times and ask for **at least one** right result.
- Leave four upstream tests out of `base`, because the same race hits them: `test_captured_stdout_form_raises`, `test_inject_form_raises`, `test_inject_inside_outer_command_raises`, `test_proc_raise_subproc_error`. The two `test_specs_with_suspended_captured_process_pipeline_*` tests fail in some sandboxes.
- To prove the suite, lose exit statuses on purpose: with 60 percent lost, a correct solution still passes everything.

## 5. Size and length

| | #4020 |
| --- | --- |
| prompt | 298 words |
| reference | 233 changed lines in 7 files |
| tests | 35 in 340 lines, `test.sh` 61 |
| Orion | 300K to 380K |
| Vega | 296K to 409K, the pass 337K |
| the precheck's forecast | 195K to 197K, wrong in every cohort |

The margin over 256K is smaller than in a large repository. Run the early Orion before the 12-token checks.
