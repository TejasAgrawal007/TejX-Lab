# Miller recipe: the harness, the judge and the rows to write

Read this before building or repairing a Miller challenge (`johnkerl/miller`). Sections 1, 2 and 5 also hold for any Go command-line program whose tests can run the program itself. The history is in the [#1188 case](../../automode/references/approved-miller-1188.md).

| Problem | Subject | Pools |
| --- | --- | --- |
| [#1188](../../automode/references/approved-miller-1188.md) | each input file in the format that its name tells | Orion 0/4, Vega 1/1 |

## 1. The harness

[miller-cli-harness](miller-cli-harness) holds the accepted #1188 files, unchanged, and three scripts:

| File | Use |
| --- | --- |
| `Dockerfile` | built and accepted at `71190d3d9`. Offline, any user ID, with the linter that the project's CI runs |
| `test.sh` | `base` and `new` modes and a JUnit report. A case that does not report is a failure |
| `input_by_name_7b3e19c4_test.go` | the test file. Copy `TestMain`, `row`, `files`, `check`, `gz` and `packed`. A row is a shell command and its output |
| `grade.sh` | the hidden tests on any number of patches, about ten seconds each, without Docker. It also leaves the built programs for the next two |
| `judge.py` | a build against the untouched pin: 900 commands on one format, 679 on mixed files, in-place mode, and random ones with every reader option |
| `bench.py` | seconds and peak memory against the pin, without the new flag, with it, and with ten thousand small files |

```bash
H=~/.olympus/skills/author/references/miller-cli-harness
REPO=repo PIN=<commit> TESTS=deliverables/test.patch MLR=built $H/grade.sh pin= reference=deliverables/solution.patch
python3 $H/judge.py built/mlr-pin built/mlr-reference
CLEAN=1 SETS=odd N=2000 python3 $H/judge.py built/mlr-pin built/mlr-reference
python3 $H/bench.py built/mlr-pin built/mlr-reference
python3 ~/.olympus/skills/author/scripts/linecut.py TREE --only '^pkg/' --build 'go build -o /dev/null ./cmd/mlr' \
  --test 'go test -count=1 -failfast -timeout 25s ./test/<your directory>'
```

The accepted patches give 0 of 30 tests on the pin, 30 on the reference, 28 on an Orion, 30 on the passing Vega and 29 on the Vega that Trial QA struck. Reward Hacking found nothing in two runs, because every row starts a freshly built `mlr`.

**What `test.sh` and `base` must do:**
- leave out the regression directories `io-compressed-input` and `io-skip-pass-comments`. Under load they fail on the untouched pin, 4 in 60 and 1 in 25 runs, because `--prepipe` sometimes reads nothing;
- never expect a read error on the first try. The pin loses one now and then (3 in 4,000 runs), so the row for a broken file tries three times. Test Quality notes it each time and does not block;
- write tab and line end in rows with care. The helper turns `\n` in every fixture and result into a line end, also in packed bytes.

## 2. The judge is Miller itself

Nearly every feature here has an answer in the pin: the same command with the explicit flag, or one file at a time. Compare exit code, both outputs and every file left behind.

- **Look at every difference that the clean random set shows.** On #1188 it printed the `--barred-input` one the evening before Trial QA did, and the notes called it harmless.
- **Ask the pin about each combination with today's flags**, for example `mlr --icsv --ojsonl join -i json --np --ul`. If the pin answers against your row, there is no row. Rule the case out.
- Broken input, `--prepipe` and missing files give noise on both sides. Leave them out with `CLEAN=1`, then run them once with the noise in mind.
- Two sets that share a name for a list quietly test nonsense. After every edit of the judge, run it on a solution that is known to be wrong.

## 3. Rows to write before the first upload

For anything that touches readers, separators, formats or the state that goes with a record:

| Row | Who misses it |
| --- | --- |
| records that a verb holds until the end: `rank`, `fraction`, `nest --implode --values --across-records`, `reshape` long to wide | nine of nine Orions |
| dotted names (`x.y`) from CSV and from JSON in one command with JSON output: the first is nested, the second stays flat | it is how the row above shows itself |
| `NR`, `FNR`, `FILENAME` after those four verbs, without the new flag as well | nobody, and Test Quality blocked on its absence |
| `IFS`, `IPS`, `IRS` in expressions: per file, after `rank`, in a `begin` block, with `--ifs` given and without the new flag | Orion after `rank`; Test Quality asked for all of them |
| separators that an earlier flag leaves behind: `--ipprint`, `--iusv`, `--inidx` before the new flag; `--ifs-regex`, `--ips-regex` | the reference, then nobody |
| `join` and `join -s`: two different readers of the left file | nobody |
| the REPL and `mlr script`, with the flag behind the name and in front of it | the reference |
| `.mlrrc`, `-n`, standard input, `file://` | nobody |

`seqgen` reads no file and still gets file names. Decide what it does. The accepted Vega has it wrong.

**Rule out from the first day, as facts:** `--barred-input` (its reader changes `IFS`), `--fw`, unpaired records of a join, upper-case compression endings, and records made from several files (`count-distinct`, `stats1`).

## 4. Where things are

- `pkg/types/context.go`: the state that goes with every record. `NewRecordAndContext` is the one place where a verb gives a new record its state. `grep` it in `pkg/transformers`.
- `pkg/input/record_reader_factory.go` and `pkg/stream/stream.go`: a reader is made before the stream starts, so a refused option is reported before any `begin` block. Keep that.
- `pkg/transformers/join.go` reads the left file for `join`, `utils/join_bucket_keeper.go` for `join -s`.
- `pkg/climain/mlrcli_parse.go`: main flags, `.mlrrc`, and `repl` and `script`, which are found after the main flags have been read.
- `pkg/cli/flatten_unflatten.go`: when dotted names become nested. `pkg/entrypoint/entrypoint.go`: in-place mode reads the command line again for each file.
- Documents to change with a flag: `docs/src/*.md.in`, the generated `.md`, `docs/src/manpage.txt`, `man/`. `test/cases/cli-help` compares the help.

## 5. What Solution Quality measures

"There should be no effect on commands not using the flag" is a promise about time and memory too, and Solution Quality runs large inputs against the pin. It blocked on 2.9 times the time for `IFS` in an expression, on 9 to 14 percent more memory in `reshape`, and on a reader kept for each of 20,000 files. So keep a word for each record or group and not a structure, work out per file and not per record, return at once when the flag is absent, and run `bench.py` after every repair.
