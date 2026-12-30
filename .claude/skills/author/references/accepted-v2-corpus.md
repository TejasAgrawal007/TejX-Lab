# The accepted v2 corpus (read 2026-10-12)

Seven problems accepted under the Olympus Submission Requirement v2 (Nova 0 of 8 above 256K of context; Orion or Vega in band), handed over as `MEGA_UPDATE_V2_EXAMPLES.zip` (four repo snapshots with their deliverables) and `Approved_tasks.zip` (three deliverable sets). Every number below was measured on the files; the seven descriptions are quoted verbatim at the end. The deliverables themselves live in the tracked workspace under `corpus/`.

## The profile

| Problem | Lang | Words | Paras | Sents (min-max words) | Bullets | Code spans | Tests | Test files | Test lines | Test comments | Solution files | Packages | Solution +/- |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| autoglm-gui | python | 277 | 5 | 25 (2-34) | 0 | 0 | 13 | 2 | 1249 | 0 | 8 | 5 | +411/-14 |
| csvkit | python | 388 | 5 | 27 (4-34) | 0 | 0 | 19 | 1 | 439 | 13 | 8 | 5 | +333/-8 |
| ginkgo | go | 181 | 1 | 14 (4-18) | 0 | 2 | 56 | 3 | 1252 | 11 | 3 | 1 | +233/-55 |
| vite | typescript | 224 | 3 | 9 (9-45) | 0 | 0 | 84 | 1 | 1570 | 67 | 8 | 4 | +798/-14 |
| Default LR(1) construction rejects some LR(1) grammars with a spurious reduce/reduce conflict | rust | 323 | 5 | 9 (14-91) | 0 | 0 | 13 | 3 | 1263 | 117 | 4 | 2 | +1014/-8 |
| Make SetYSON reconcile existing values in place | go | 294 | 4 | 15 (5-36) | 0 | 0 | 9 | 1 | 762 | 33 | 13 | 5 | +732/-62 |
| Recognize validator functions that check their arguments for nil | go | 240 | 4 | 16 (3-41) | 0 | 0 | 7 | 10 | 1923 | 318 | 7 | 3 | +2331/-2 |

Medians: 277 words, 13 tests, 8 solution files, +732 added lines. Ranges: 181-388 words, 7-84 tests, 3-13 files, +233 to +2331 lines.

## What the descriptions are

- **Plain prose, written the way a maintainer writes an issue.** One to six paragraphs, zero bullets in all seven, no labels, no headings (the `#` line in three of them is the exported title), no bold. Code spans in one text only (two of them); no file, function or module pointers anywhere.
- **A human voice, slips kept.** Second person ("your session", "you can write it how ever you would"), first person plural ("we want", "we don't want"), contractions, lowercase sentence starts, fragments ("Under confirmations. return the request's id, task_id and message"), typos ("it's records", "a object", "how ever"). Sentence lengths vary from 3 to 60 words inside one text.
- **One coherent ask with its load-bearing details.** csvkit's 388 words carry about twenty explicit rules (flags, index rules, error strings) and passed `requirementCount`; what that gate fails is several distinct sub-features in one text (the docetl text at 557 words: five families). `descstyle.py obligations` reads 5-22 on these seven and 28 on the blocked docetl text: a gauge, not a threshold.
- **181-388 words.** The 400-word small-profile ceiling holds (also the platform's cap since 25 Dec 2026); the middle of the range is 220-340.
- **Our predictor is wrong on them.** `descstyle.py windows` reads AI-SHAPED (0.90-1.00) on all seven, because it was fitted on agent-written tickets; the gate passed every one. The story and case shapes in the cheats are fallbacks for an agent that cannot get a human draft, not the target.
- **Worked examples and numbers are fine**: grammars quoted inline (LR(1)), a before/after document (SetYSON), a sentence about a 117-million-state automaton and a ten-second budget.
- **Error strings are quoted in plain quotes** when a test asserts them (csvkit), not in code spans.

## What the tests are

- 7-84 test functions (median 13), in 1-11 new files of 440-1,920 added lines; big table-driven suites count few functions (NilAway: 7 functions over 11 `testdata` files). Test names are long descriptive sentences with a short hex tag (`test_only_plain_ascii_digits_are_indexes_4d1e`, `TestGeneratorAtomicTemplateParse9D2C7E`, `importSuggestions.7b3e.spec.ts`), new files named with the tag; one Go suite isolates its file with a build tag (`//go:build ysoninplace`) and `test.sh` passes `-tags`.
- **Comments are ordinary in accepted tests** (six of seven; 9-300 comment lines): doc comments on helpers, a note on what a normalisation does, `//!` module docs. What must never appear is the platform and authoring vocabulary (the one Blocker on record was a comment calling the tests the "challenge package").
- One test file of an existing suite is modified in two problems (autoglm-gui, LALRPOP); production files are never touched by `test.patch`.

## What the solutions are

- +233 to +2,331 added lines (median +732) over 2-13 files across 1-5 packages - reported for information only. **Size is not a lever this profile takes from the corpus: small problems are the point, because they take less time to make.** What the corpus proves is that small passes v2: ginkgo is +233/-55 lines in one package with a 181-word description. Docs and man pages are updated alongside (csvkit, LALRPOP, autoglm-gui); generated code ships in the patch (yorkie's `resources.pb.go` with its `.proto`).
- Languages: Go 3, Python 2, TypeScript 1, Rust 1. Repositories from ~1K to ~70K stars (vite), 7K-69K source lines, base suites of 24-264 test files.

## Dockerfiles that passed rebuild-safe

- **Go**: `FROM public.ecr.aws/d3j8x8q7/olympus-base-go:latest`, `WORKDIR /app`, `COPY . .`, `ENV GOTOOLCHAIN=local GOFLAGS=-buildvcs=false` (one adds `CGO_ENABLED=0`, `-mod=readonly`; caches under `/opt/go/...`), `RUN git config --system --add safe.directory '*' && go mod download && go build ./...` (one installs `go-junit-report` into `/usr/local/bin`; one runs `go vet` on the touched packages), `chmod -R a+rwX /app /opt/go/...`, then `ENV GOPROXY=off` (one adds `GOMEMLIMIT=3GiB`), `CMD ["/bin/bash"]`.
- **Rust**: `olympus-base-rust`, `COPY . .`, `ENV CARGO_TERM_COLOR=never`, `RUN git config --system --add safe.directory '*' && cargo fetch --locked && cargo build --workspace --locked && cargo build --workspace --tests --locked && ln -sf /opt/cargo/bin/* /usr/local/bin/ && chmod -R a+rwX /app /opt/cargo`, `ENV CARGO_NET_OFFLINE=true`.
- **TypeScript**: `olympus-base-typescript`, `ENV CI=1 NODE_ENV=test`, corepack enabled from a local store, `pnpm install --frozen-lockfile`, a browser installed at build time where the suite needs one, `pnpm build`.
- **Python**: either `pip install --no-cache-dir` of every dependency pinned (about a hundred lines, autoglm-gui) or `uv venv /opt/venv --python 3.12` + `uv pip install` of the pinned list + `uv pip install --no-build-isolation --no-deps -e .` (csvkit, on `mars-base`); `chmod -R a+rwX /app`.
- **Rust with unstable rustfmt options** (another account's accepted rmpc problem, 2026-10-13): pin a nightly with the rustfmt component beside the stable build toolchain; without it three runs carried an environment note.
- All: `WORKDIR /app`, `COPY . .`, no test run in a `RUN` layer, `CMD ["/bin/bash"]`.

## Harnesses (`test.sh`, shipped inside `test.patch` in all seven)

- Every one parses `--output_path <file>` and `base|new`, makes the output path absolute, `cd`s to its own directory, and writes a well-formed JUnit file even when the run cannot start (a one-case harness failure suite).
- **Python**: `python -m pytest -p no:cacheprovider --junitxml=<out> <paths>`; `base` is the existing `tests` directory minus the new file, with one locale-dependent upstream test deselected (csvkit); autoglm-gui sets a scratch `HOME`, log paths and `-o addopts=` with a per-test timeout.
- **Go**: `go test -json -count=1 -buildvcs=false` converted with `go-junit-report -parser gojson` (ginkgo, a Python wrapper inside the bash script), or a hand-rolled converter; `GOTOOLCHAIN=local GOPROXY=off`, a fresh `GOCACHE`, the toolchain put on `PATH` for a non-login shell; `new` selects the tagged file by `-run '^TestSetYSONInPlace'` and `-tags`.
- **Rust**: `cargo test` with `CARGO_NET_OFFLINE=true CARGO_TERM_COLOR=never`, libtest's per-test lines parsed into JUnit, a fresh target directory per run.
- **TypeScript**: `vitest` on named spec files; `base` lists the upstream specs around the touched modules.

## What this changes in the skill

1. The description's target shape is a maintainer's issue in plain prose; ask the author for the draft first, keep the slips; the story and case shapes are fallbacks. `descstyle.py shape` checks the accepted profile; `windows` and `risk` are informational.
2. `requirementCount` is read as "one coherent ask": detail rules are fine, distinct sub-features are not. The "eight obligations" number from one engagement is withdrawn.
3. Size stays as it is: the small profile (275 effective lines floor, the ceiling, three production files) is kept on purpose - small problems take less time to make - and the corpus shows small is accepted under v2 (ginkgo; our bluesky holds, +197 lines over four files, accepted 2026-10-20 with its Vega pass at 262K). The 256K context bar of v2 (on the Orion or Vega run that solved it and on the Nova average) was met by what the solver must read, not by how much it must write; criteria v4 (2026-11-17) asks the 256K of Orion's solving runs instead, and the two Orion solves in this file ran 92K and 138K (`platform-v4.md` sections 4 and 12). Tests: 7-84 on the corpus, median 13; a small suite is accepted.
4. Test comments are allowed; the leak gate fails on vocabulary, warns on comments.
5. The Dockerfile and harness recipes above are the shapes to copy.

## The seven descriptions, verbatim

### autoglm-gui (python, 277 words)

Tasks added to your session take a confirm_sensitive_actions argument, which defaults to false. If it is set to true the task will prompt you to confirm every action the agent asks to confirm, and it stays running while it waits. if not, the task runs as it would normally. Any task that is already in the queue will keep this after a server restart.

All requests should be able to be accessed by /api/confirmations. Under confirmations.  return the request's id, task_id and message that the agent told us to confirm. And what state its in.  (status: approved rejected or cancelled) 

Allow users to post approved as true or false. To /api/confirmations/{id} and return the request.  If they approve it we will complete the action and allow the task to finish. If they deny it.  We will not do the action and cancel the task and any other requests it may have

We don't want them to be able to make decisions on requests they may not know about. Or have already made a decision on.  Once a task is canceled.  Cancel all requests associated with it.  If a task is canceled before it asked to confirm we don't want to finish the action. We don't want it to wait.  If the server is closed.  We don't want it to wait for the task to finish. 

Cancel it and allow it to be interrupted. When the server starts back up we want the requests to be there but the tasks canceled. If a task is deleted or the history is deleted. We want the requests to be deleted.  We want to allow multiple tasks to wait for confirmation.

### csvkit (python, 388 words)

in2csv will create columns with names such as address/city and tags/0. However if you run that through csvjson the JSON has all the fields on the root of each object. You also can not change the path separator.

--unflatten flag for csvjson that will unflatten data.  Every column name will be split on the characters specified by --path-separator. Which defaults to /.  The top level is always an object, if there are no more name parts then {} will be returned. If a name part is empty it will not be split and the whole name is used. If a name is the parent of another name raise ValueError stating both names.

Arrays come from the header and are the same for every row. If a part has child name parts from 0 to n-1 with none missing, in any column order, it's an array. If not it's a object with name parts in order of columns. Only ascii digits with no leading zero (a single 0 is fine) will be considered an index. So 07, -1, +1, 1.0 and NaN and Infinity will not be considered indices. Array children will follow their index and not column order. Any values that csvjson would convert to null will not be added. Including if the container has no children.  If inside an array a value was skipped it will be replaced with null and null's at the end will be removed.

All other values should act the same as csvjson does now. --key, --stream, --indent and --no-inference streaming should work the same as they do now just with nested objects. With --lat and --lon the feature properties get nested. Only columns that can exist in properties will be counted. If --path-separator is used without --unflatten error with "--path-separator is only allowed when --unflatten is also specified."

Add the option --path-separator to in2csv when using json, ndjson or geojson as your input file type. Json and ndjson should act the same as it does now when default path-separator is used. Any other path separator will change how it joins together. Geojson will only unflatten nested properties if path separator is used.  Other file types will error with "--path-separator is only allowed with geojson, json and ndjson input." Empty path-separator will error in csvjson and in2csv with "--path-separator must not be empty."

### ginkgo (go, 181 words)

If `ginkgo generate` or `ginkgo bootstrap` fails there should be no extra files created in your current directory. Not even temp ones. If you are generating more than one this applies to all of them. Trying to create two subjects in the same destination will result in an error. Destinations that already exist (dangling symlinks count) should also result in an error. Errors while reading, parsing json, filling the template, formatting or writing should behave as normal cli errors. All generated files should be a full go file. This means generated files that are empty, only contain comments or snippets of code are considered errors. File name, file contents, permissions and formatting via gofmt should all remain the same on success. Behavior from --internal, --nodot, --tags, --agouti, --template and --template-data flags should still apply. It should be possible to have CustomData empty but still pass syntactically correct JSON. This includes numbers larger than float64 max value by themselves and within arrays. If no custom templates are defined passing the --template-data flag should do nothing. Even if the file does not exist.

### vite (typescript, 224 words)

Error hints for not-found import or URL Vite cannot resolve don't even hint at typos. Close matches need to be proposed for dev server resolve errors, SSR loading/import errors and import.meta.hot.accept, for missing package build errors, HTML module script, stylesheet link or new URL build errors. Missing relative import build errors remain as they are.

The hint comes right after the error message, or "Does the file exist?" where applicable, followed by a dot unless the message already ends with one or a question mark. One close match produces "Did you mean 'a'?" Two or three close matches produce "Did you mean one of 'a', 'b'?" Four or more close matches produce "Did you mean one of 'a', 'b', 'c' and N more?" Without a close match nothing is suggested.

Close matches are up to two edits away from the import, ignoring case, with less edits than the number of letters in the import. Suggestions are limited to imports with the same resolution as the failed one, written in import format, and not in the public directory. It includes misspelled files, folders, aliases and packages, folders within correctly resolvable packages, importable folders and a missing "./" or "/". The query string and hash are kept, appended extensions from Vite are stripped and suggestions are sorted first by the least number of edits, then alphabetically.

### Default LR(1) construction rejects some LR(1) grammars with a spurious reduce/reduce conflict (rust, 323 words)

LALRPOP's default LR(1) construction rejects the LR(1) grammar below with a reduce/reduce conflict between X1 = "x" and X2 = "x".

pub A: () = { T "a", U "a" };
T: () = { "t" X1, "t" X2 "b" };
U: () = { "u" X2, "u" X1 "b" };
X1: () = { "x" };
X2: () = { "x" };
By default we should construct the table for all LR(1) grammars. The parser accepts each sentence of the grammar, with one parse tree, and nothing else. A grammar that is not LR(1) still fails with today's conflicts, except that a conflict between two actions is left out when no LR(1) state with the same LR(0) items has those two actions in conflict.

For the LR(1) grammars that fail today, two states with the same LR(0) core are split only if merging them would cause a conflict in that state or in one we would then also have to merge, and of all such tables LALRPOP must build one with the fewest states.

The same goes for the grammar below, with T and U as above and P2 to P22 and Q2 to Q22 patterned on P1 and Q1. Its canonical LR(1) automaton has about 117 million states; LALRPOP must build it in under ten seconds. With "t" X1 "a" added to A, its conflicts must be reported as quickly.

pub S: () = { "c" A, "d" P1 "m", "d" Q1 "n" };
A: () = { T "a", U "a", V "a" };
V: () = { "v" X1, "v" X2 "c" };
X1: () = { "w" X1, "x" "e" "k" };
X2: () = { "w" X2, "x" "e" "k" };
P1: () = { "0" P2, "1" P2, "1" P2 "e1" };
Q1: () = { "0" Q2, "0" Q2 "e1", "1" Q2 };
P23: () = { T };
Q23: () = { U };

### Make SetYSON reconcile existing values in place (go, 294 words)

SetYSON takes place on the root of a document, which the UpdateDocument admin api will use to set a new root on a live document. It constructs a new value for any key you pass in. If you have 2 replicas with {"c": 5,"t":"hello world"} where c is an integer counter and t is a text, Replica A puts "X" at the front of the text and adds 10 to the counter. Replica B calls SetYSON on their root with {"c":Counter(Int(5)),"t":Text([{"val":"hello"}])}. Today, once both are synced they will have {"c":5,"t":"hello"}. The changes made by the other replica were overwritten. We want to get {"c":15,"t":"Xhello"}.

SetYSON will instead edit the value already at each key you pass in until it matches what you passed in, so concurrent edits to whatever it keeps survive. A value is kept when its own edits can turn it into the given one, and nothing can edit the root of a tree or the type of a node. Otherwise it is replaced by exactly the given value, root attributes included.

Texts, arrays and the children of every tree node are all edited the same way. They keep the longest stretch they share with the given value at the start, then the longest stretch at the end of what is left, and only replace what lies between. Characters are compared without their attributes, and a kept character only has its attributes changed. An array element or a tree element node counts as shared when it can be kept, and text nodes that sit next to each other in a tree count as one text.

Setting content that is already there changes nothing, and all replicas end up with the same document, including the registers of a dedup counter that was replaced.

### Recognize validator functions that check their arguments for nil (go, 240 words)

if your bool helper checks something to see if its nil then NilAway should know that its not nil. if valid(p) {*p}... should not produce false positives

works on any non generic func or method that returns a single bool and doesn't contain any defers (methods on a generic type are considered generic). if that bool is true then you can assume that the param/receiver is not nil. provided you check it in every path that returns true. also works for false

you can write it how ever you would normally figure out a bool in go. using for loops, named return values, unsafe.Pointer(p) etc. Other functions that validate that parameter count too, they can be in different files/packages. it just needs to be the param you were given. casting to an interface, a variadic parameter, passing the pointer where the validator takes an interface or the validator calling itself (directly or indirectly) will not work

it can be used in the condition of an if, for or switch statement. Also after your function call when you use && or || (even not in an if statement i.e. return valid(p) && *p > 0). It will know that the parameter is not nil only where that tells you it's not nil. if something in the call changes the param, like present(p, clear(&p)), any outcome is fine. Can be any variable/field/receiver. if your validator is exported it works in other packages

## Our own acceptances on the main account (read 2026-10-20)

Two more, pulled with `olympus problems view/download`; deliverables under `corpus/ours-2026-10-20/` in the tracked workspace, the cross-account payout table in `notes/accepted-2026-10-20-bluesky-dvc.md`.

| Problem | Criteria | Lang | Words | Paras | Tests | Test files | Test lines | Solution files | Solution +/- | Strong pool | Nova | Payout |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Fly racetrack holding patterns over waypoints (bluesky, `kh794f1n`) | v2 | python | 324 | 5 | 66 | 2 | 1283 | 4 | +197/-12 | Vega 1/4, pass 262K | 0/8, avg 507K | 350 of 300-400 |
| Predict what each stage of a reproduction would do in a dry run (dvc, `kh7eng9h`) | v1 | python | 181 | 3 | 38 | 1 | 863 | 4 | +442/-1 | Orion 1/4, pass 92K | 0/8, avg 491K | 314 of 250-350 |
| Report WGSL memory and struct nesting limits as diagnostics (wgsl-analyzer, `kh7ct7v4`, accepted 2026-10-20 17:36) | v2 | rust | 348 | 7 | 47 | 2 | 1,800 | 16 | +808 | Vega 1/4, pass 330K (130 steps, 80 file reads) | 0/8, avg 589K | 350 of 300-400 |

- **Bluesky is the smallest pass above the strong bar on record**, and the first accepted under criteria v2 with the `strongSequenceLength` row: +197 lines over four production files (a new `holding.py`, the autopilot, the traffic arrays, the recorder for SAVEIC). The passing Vega run is 55 steps: 36 file reads carry 80 % of the growth, 9 simulator runs through python 10 %, 6 test runs 3 %. The three failing Vega runs ran 77-98 steps at 290-356K; the reviewer's near-miss was a 60 of 61 run that missed the fractional-altitude side of the 14,000 ft boundary. Reviewer bands 3/3/3; `descriptionQuality`: "concise and behavior-focused; its detailed entry, timing, wind, route, and SAVEIC requirements are exercised by the hidden tests."
- **wgsl-analyzer is the fifth text above the strong bar** and the first accepted one with bullets: five rows copied from the spec's limits table (each ending in its number) and two spec definitions in quotes, between plain paragraphs; the check read it as "specific without reading like a generated checklist". The quoted definitions are the invariant (transitive closure of called functions; the NestDepth recursion), "fix our layout code where it disagrees, and the struct layout inlay hints show the same offsets" the class-of-sites sentence. Annotated in `description-recipe.md` §2.
- **dvc was accepted under criteria v1** (2026-10-15), before the strong pool's own length row existed: Orion's pass is 92K and would fail today. It is an accepted description and suite (181 words, three paragraphs, one `tests/func` file driven through `dvc repro --dry`), never a length lesson.
- Both descriptions are the maintainer's voice again: first person, contractions, "The tricky bit:", "it's" for "its", a `HOLDAT acid,fix,inbound` span and `dvc repro --dry` spans (code spans are fine when they name the command the ask is about).

### Fly racetrack holding patterns over waypoints (python, 324 words, criteria v2)

BlueSky cannot fly holds currently. I would like to see a hold command similar to `HOLDAT acid,fix,inbound`. It would put the plane in a hold with right turns around the given fix, which will be the plane's active waypoint when I give the command; anything queued for the fix still happens the first time the plane gets there.

Once you cross over the fix, it depends on your track's angle to your inbound leg. If your angle is from 0 to under 110 degrees or 290 and up you would enter the hold directly, turning onto your outbound leg holding direction. 110 to under 180 you would take a tear drop entry. You would fly your outbound leg holding direction out on the recproc at a 30 degree angle and turn back towards the fix holding direction. 180 to under 290 you would take a parallel entry. Fly your outbound leg on the recproc and turn back towards the fix left turns.

Once you fly by the fix again it will begin it's hold. Your outbound leg will always be the reciprocal of your inbound leg. Your clock for the outbound leg starts when you pass over the fix or once the fix is behind you on that leg, whichever comes later, even if you're still turning, same for entry paths. After you complete your time you will turn back and fly to the fix, holding direction except on a parallel entry.

Outbound leg is 1 min at or below 14,000 ft and 1.5 min above that, going by the altitude you're at when its clock starts, even on entry paths. No wind correction on the timer: in wind you still fly the reciprocal for the full time, even if getting back takes longer.

Holds should survive SAVEIC, whether saved mid-hold or on the way to the fix, even at a DEFWPT fix, though SAVEIC can keep dropping queued commands like it does now.

### Predict what each stage of a reproduction would do in a dry run (python, 181 words, criteria v1)

I'd like `dvc repro --dry` to tell me what `dvc repro` with the same flags would do. Right now it just reads the workspace and blows up on files earlier stages haven't written yet. And it mustn't write files, `dvc.lock` or run-cache entries.

Whatever the real run would print for a stage, the dry run prints: `Stage 'x' didn't change, skipping`, `Stage 'x' is cached - skipping run, checking out outputs`, or `Running stage 'x':` plus its `> cmd` lines, and `Repo.reproduce(dry=True)` returns what `Repo.reproduce` would. Flags and frozen stages included; `--pull`, `--allow-missing`, `-i`, imports, `cache: false` outputs and failing stages can wait.

The tricky bit: each stage is judged on what the ones before it would leave behind, i.e. what `dvc.lock` records for a skipped stage and the run-cache entry's outputs for a restored one, with a param whose value is a tuple still equal to the list `dvc.lock` stores. A stage that runs leaves outputs nobody can know yet, so everything depending on them runs too, even where the real run would write the same bytes and skip it.

### Report WGSL memory and struct nesting limits as diagnostics (rust, 348 words, criteria v2)

When a shader goes over one of the WGSL spec's limits, report it as a diagnostic.

Cover these rows of the spec's limits table:

- Maximum combined byte-size of all variables instantiated in the private address space that are statically accessed by a single shader: 8192
- Maximum combined byte-size of all variables instantiated in the function address space that are declared in a single function: 8192
- Maximum combined byte-size of all variables instantiated in the workgroup address space that are statically accessed by a single shader: 16384
- Maximum byte-size of an immediate data variable: 64
- Maximum nesting depth of a composite type: 15

"A shader comprises: An entry point function. The transitive closure of all called functions, starting with the entry point. [...] The set of variables and constants statically accessed by all those functions."

"For a composite type T, the nesting depth of T, written NestDepth(T) is: 1 for a vector type; 2 for a matrix type; 1 + NestDepth(E) for an array type with element type E; 1 + max(NestDepth(M1),..., NestDepth(MN)) if T is a structure type with member types M1,...,MN"

Errors go on the name of the entry point, function, `var<immediate>` or struct that's over, worded `<N> bytes of <space> memory, over the limit of <L>` or `nesting depth <N>, over the limit of 15`. Depth is only checked on struct declarations, scalars and atomics count 0. Conditions of `else if` clauses are accesses too, and a struct that contains itself must not stop the other checks, the depth check of a struct holding it included. A local declaration hides a global of the same name wherever the name is written.

Sizes follow the spec's Memory Layout section, member `@size` and `@align` with integer literal arguments included; fix our layout code where it disagrees, and the struct layout inlay hints show the same offsets, still with no hint on a runtime-sized array member. A size too big for 64 bits is still over every limit. The extra layout constraints the spec adds for the uniform address space are out of scope.

## Shahaan's account (`olym-sh`, read 2026-10-20)

Eighteen acceptances, sixteen before the criteria rows (Orion 1-4 of 10 under the old bar). The two under the rows, deliverables under `corpus/shahaan-2026-10-20/`:

| Problem | Criteria | Lang | Words | Paras | Tests | Test lines | Solution files | Solution + | Strong pool | Nova | Payout |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Sequence-aware recurrent training for A2C, PPO and NPG (tianshou, `kh77d6mh`) | v2 | python | 223 | 5 | 64 | 1,862 | 7 | +819 | Vega 1/4, pass 464K (116 steps, 67 file reads, 24 python runs) | 0/8, avg 958K | 270 of 175-350 |
| Compile compatible ko builds in shared go build invocations (ko, `kh756dpw`) | v1 | go | 246 | 7 | 44 | 1,587 | 10 | +869 | Orion 1/4, pass 138K (fails the length row today) | 0/8, avg 542K | 266 of 175-350 |

- **tianshou is the fourth text above the strong bar** and the shortest: 223 words, obligations gauge 4, yet 64 tests and the longest pass on record, because one parity sentence ("every step's training output has to match the actor's output when it acted") is the oracle for the whole suite and one surface sentence names the class of sites (three algorithms, three actors, two collectors). Annotated in `description-recipe.md` §2.
- **ko** is accepted under criteria v1 with Orion at 138K: a clean description (RECIPE-SHAPED, one fenced command example, "Apart from that retry, each build compiles at most once per builder") whose work the strong solver finished in one pass of 138K - no parity sentence, no class-of-sites sentence; its reviewer scored the tests band 2 for a missed concurrency edge. A description example, never a length lesson.

### Sequence-aware recurrent training for A2C, PPO and NPG (python, 223 words, criteria v2)

Train the LSTM actor and critic in A2C, PPO and NPG on the step sequences the collector ran them on, picking up the hidden state where acting left it.

`A2C`, `PPO` and `NPG` take a new `recurrent_seq_len`. It's for a `Recurrent` or `RecurrentActorProb` actor with a `RecurrentCritic`, trained from a `VectorReplayBuffer` without frame stacking (`stack_num=1`) that a `Collector` or `AsyncCollector` fills.

Each environment's steps form one stream in collection order. Streams are cut into chunks of `recurrent_seq_len` steps, starting at the environment's first buffered step. An episode can end mid-chunk without splitting it; the next episode keeps going in it. Resetting an environment mid-episode truncates that episode. `batch_size` counts chunks. Losses, entropy, KL terms and advantage normalisation only see real steps; otherwise the training statistics are computed as today.

Every step's training output has to match the actor's output when it acted, given the same weights, including right after `collect(random=True)` steps. The actor's backprop stops at the chunk's first step.

The critic's history starts from zeros at whichever is later: the episode's first step or the environment's first buffered step. A step's next observation is valued by continuing the critic past that step's observation. Each later repeat restarts chunks from actor and critic states recomputed with the weights it starts with; each environment's first buffered step keeps the actor state it acted from.

### Compile compatible ko builds in shared go build invocations (go, 246 words, criteria v1)

Compile ko's compatible builds in one `go build`, not one per import path and platform. `KO_GO_PATH` still picks the Go binary; a wrapper there logs `ko build ./cmd/alpha ./cmd/beta ./cmd/gamma` on one platform as:

```
go build <flags> example.com/app/cmd/alpha example.com/app/cmd/beta example.com/app/cmd/gamma
```

That goes for `ko build` with several arguments, which is `commands.PublishImages` from Go, and for `resolve.ImageReferences` (`ko resolve` runs it on each file). Sharing needs a matching platform (`os/arch/variant:osversion`), environment, working directory, flags and ldflags.

Packages whose binaries Go would give the same name never share an invocation (it would write one file over the other). Beyond that, use the fewest invocations the names allow.

If `cmd/alpha`, `cmd/broken` and `cmd/gamma` share one invocation and broken doesn't compile, alpha and gamma use the binaries it wrote, and broken compiles again alone (2 invocations). That retry is only for binaries missing from a shared invocation; a build with no compatible partner compiles once, even when it fails. A package that doesn't compile fails only its own image, with its compiler output as the error. Apart from that retry, each build compiles at most once per builder.

`--jobs N` caps go build invocations running at once, across every `.ko.yaml` config. An image waiting on an invocation another image runs holds no job.

When `PublishImages` or `ImageReferences` returns, the go builds it started have exited and their temporary files are gone. Cancelling the call, as `ko resolve` does to the other files once one fails, kills those builds.
