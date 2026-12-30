# Redocly CLI recipe: the harness, the facts and the rows to write

Read this before building or repairing a challenge in `Redocly/redocly-cli`. Section 1 is a start for any TypeScript monorepo with a command line. Section 3 holds for any task whose prompt says "the same as running it twice". The history is in the [#970 case](../../automode/references/approved-redocly-970.md).

| Problem | Subject | Pools |
| --- | --- | --- |
| [#970](../../automode/references/approved-redocly-970.md) | a list of settings for one decorator | Orion 0/4, Vega 2/4 |

`redocly/redoc` is on the platform's list of disallowed repositories. `redocly/redocly-cli` is another repository and was accepted.

## 1. The harness

[redocly-cli-harness](redocly-cli-harness) holds the accepted runner and the comparisons:

| File | Use |
| --- | --- |
| `Dockerfile` | built and accepted at `8ce82756c0d8`. offline, any user ID |
| `test.sh` | `base` and `new` modes and a JUnit report. Change `NEW_FILE`, the base folders and the five excluded tests, most of which need the network |
| `build.sh` | one compiled tree for each solution, a minute each |
| `rules.py` | the table of rules by model, a second for each solution. With `--chain`, random configs through the command line |
| `chain_fuzz.mts` | random descriptions: one bundle with a list against real bundles in turn, 20 a second |
| `config_fuzz.mts` | random configs with `extends`, `apis` and version sections, 10 a second |
| `grade.sh` | the hidden tests on compiled trees, 10 to 30 seconds each, without Docker |

```bash
H=~/.olympus/skills/author/references/redocly-cli-harness; export TREES=$PWD/trees OUT=$PWD/out; mkdir -p "$OUT"
REPO=repo PIN=<commit> $H/build.sh pin= reference=deliverables/solution.patch vega1=fp/runs/.../solution-patch.patch
python3 $H/rules.py pin reference vega1 vega2 orion1                    # who gets which rule right
python3 $H/rules.py --chain 1 40 pin reference vega1                    # whole commands, real files
node $H/chain_fuzz.mts $TREES/vega1 $TREES/pin 1 500                    # ANCHOR=1 for shared anchors
ONE=1 node $H/config_fuzz.mts $TREES/reference 1 250 $TREES/vega1       # which setting wins
$H/grade.sh deliverables/test.patch reference vega1 orion1
```

Run each comparison on a solution that is known to be wrong before you believe a zero. An early version of `chain_fuzz.mts` had an `ANCHOR` switch that did nothing.

The [accepted test file](https://github.com/nabeel-source/Olympus-subs/blob/28acfecf4aa2ddba8fd99ac8a0261a6e7e157a58/redocly-970/deliverables/test.patch) has the helpers to copy: `run`, `bundle`, `decorate`, `pathsLeft`, `isValid`, `extend` and `api`. It starts the real command for every case, takes 10 to 30 seconds, and fails when a command was killed instead of reading that as "not valid".

## 2. What cost a check

- **Each tree needs its own `node_modules`.** The packages link to each other in there. With a shared one, every tree runs the code of the first.
- **`npm run typecheck` covers the tests and Vitest does not.** Test Quality ran it and found an error that no test report shows.
- **Count only the names that the feature is for.** `decorators` can also hold a plugin's decorator, a misspelt name, and a decorator that the document's version does not have. Solution Quality failed the reference twice for changing what the first two do. The third must count, and two of four Vegas missed that.
- **Output as JSON is another code path.** `.inf` and dates survive YAML and not JSON. The prompt says "the YAML file".
- **The bundler leaves things behind.** `bundle` does not follow every `$ref` inside an `x-` extension. The resolver keeps one cache for each call, and it holds changed copies of the files.

## 3. Rows for "the same as running it twice"

Multiply the places where a value can stand with what can stand there, then with what runs beside it:

- **Where a setting comes from:** top level, `apis`, a version section, a version section of an API, an extended file, two extended files, `--skip-decorator`.
- **What is laid over what:** a list, one object, `on`, `off`, `warn`, `error`, an empty list, an entry that is off. Take each pair in both orders. This is where Orion fails: see the [first line of the table](../../automode/references/approved-redocly-970.md#what-decided-the-grades).
- **What the second run sees that the first did not:** two paths that used one file and are now separate, a flag that was behind a `$ref`, an empty path item, components that have become unused, a description that a neighbour has just written.
- **What must not happen:** something left behind from a file that only a removed path used, one run too many for an entry that is off, another order of the decorators, the list of one API leaking into the next, a changed input when two files are bundled in one command.
- **Every command that bundles:** `bundle`, `build-docs`, `generate-client`, `diff`, `stats`, `score`, `join`, `drift` and `project publish`. Say in the prompt which ones count.

Then write down where running it twice is itself odd, and rule it out: shared `$anchor`s, `$ref`s that stay behind, circular files, problems that are reported twice, preprocessors, overlays, plugins, other output options.
