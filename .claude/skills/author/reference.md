# Project Olympus — reference (challenge authoring)

Companion to `SKILL.md`. Read sections as needed for eligibility checks, feasibility writing, deliverable construction, and review.

## Workspace paths (authoring)

- **`repo/`**: local clone; apply patches and run tests here when validating.
- **`deliverables/`**: ship only `metadata.md`, `Description.md`, `Dockerfile`, `test.patch`, `solution.patch`.
- Workspace root: `handoff.md` (hard deliverable — updated after every turn; not part of the five-file submission).

## Baseline vs new tests

`test.sh` is invoked as **`test.sh --output_path <path> base|new`** and writes one JUnit XML file to `<path>` (see §JUnit XML):

- **`test.sh --output_path <path> base`**: repo at **pinned commit**, **`test.patch` applied**, **`solution.patch` not applied**. Runs the repo's **real existing tests for the area you touched** (the change's blast radius — a genuine regression check, not a token smoke test); must **pass**; writes JUnit XML. **No fail-fast flags** — every test result is needed, not just the first failure. Existing tests that are flaky, require network, or fail for pre-existing issues may be excluded; do **not** exclude valid tests just because the solution breaks them.
- **`test.sh --output_path <path> new`**: run **only** tests added for this challenge; must **fail** without `solution.patch` and **pass** with it.

### When the image has no upstream tests

Many repos exclude their test directory from the packaged image (`.dockerignore`, `.npmignore`, `MANIFEST.in`, build-tool source sets). `COPY . .` then silently produces an image where `base` has nothing to run, and the mode fails with *no test files found* even though the same command works in your clone. **Check this at the Dockerfile stage**: build the image and list the upstream test path inside it.

If the upstream tests are absent from the image, fix the **image**, never the test patch: lift the exclusion for the build (a `.dockerignore` override or a second `COPY` of the test tree), rebuild, and list the upstream test directory inside the built image. Do **not** re-add upstream tests through `test.patch` (that duplicates upstream code and breaks patch application on a full clone), and do **not** ship an author-written regression or smoke file for `base`: the `test_patch_format` precheck requires `base` to run only pre-existing tests and `new` to run every test the patch adds, and author-written base files were deleted after several rounds on three problems and kept at a `test_patch_format` warning on four accepted ones. When the repository genuinely has no tests at all, `base` may report one passing case from a check that already exists upstream (`go vet ./...`, a `--version` invocation, a build) and the choice is written into `handoff.md`; that is the last resort, not the pattern. Non-regression sentences (pre-existing behavior is preserved) are protected by upstream tests in the `base` selection, by pairing the preserved half with the new half inside one `new` test, or by dropping the sentence - see SKILL.md "Non-regression sentences".

## Verification loop (author-side)

Install the project's real runtime dependencies locally and iterate with the project's own runner. A local `test.sh` cycle is typically minutes faster than an image rebuild, and the speed difference decides how many fairness/flake passes you can afford.

Reserve the container for what only it can prove, and run it at least once before every submission:

| Check | Local | Container |
| --- | --- | --- |
| red/green contract, JUnit output, flake repeats | ✅ | ✅ |
| `--network none` offline compliance | ❌ | ✅ |
| the image's actual `base` set (may be smaller than the clone's) | ❌ | ✅ |
| harness behavior when a dependency binary is missing | ❌ | ✅ |

## Patch application order

Clone at pinned commit → apply **`test.patch`** → `test.sh base` (pass) and `test.sh new` (fail) → apply **`solution.patch`** → both modes pass. Dockerfile build must **not** depend on patches.

## Required deliverable files (summary)

All submission artifacts live under **`deliverables/`**:

### `deliverables/metadata.md`

All rubric-required metadata fields, kept out of `Description.md` entirely:

| Field | Requirement |
| --- | --- |
| **Title** | Clear, concise |
| **GitHub repository link** | Full public URL |
| **Commit hash** | Immutable; same as Dockerfile clone |
| **Issue category** | Exactly one of: **feature request**, **bugfix**, **enhancement** |
| **Language** | Repo's primary language; same one driving Dockerfile base image choice |
| **Problem ID** | Added after `"$OLY" platform problems create` succeeds (SKILL.md §publish through `olympus.sh platform`); absent until then |

### `deliverables/Description.md`

| Field | Requirement |
| --- | --- |
| **Problem description** | **Observable** correctness; **what** not **how**; no source paths, function names, or algorithms. A maintainer's issue in plain prose of **at most 400 words** (385 by local `wc -w`, which leaves room for the title; 400 is the platform's hard cap since 25 Dec 2026, and below it the check grades scope, not length): paragraphs, no bullets, labels, headings or code pointers, one coherent ask with its details, in the writer's own voice - the shape of all seven descriptions accepted under v2 (`references/accepted-v2-corpus.md`; `descstyle.py shape`); the story and case shapes of §Problem description format are fallbacks |

Description.md contains **only** this prose body — no title, repo link, commit hash, or category fields. Those live in `metadata.md`.

### `deliverables/Dockerfile`

- Base: the per-language Olympus image matching the repo's language (pick one):
  | Language | Base image |
  | --- | --- |
  | Python | `public.ecr.aws/d3j8x8q7/olympus-base-python:latest` |
  | TypeScript / JavaScript | `public.ecr.aws/d3j8x8q7/olympus-base-typescript:latest` |
  | Go | `public.ecr.aws/d3j8x8q7/olympus-base-go:latest` |
  | Rust | `public.ecr.aws/d3j8x8q7/olympus-base-rust:latest` |
  | Java (JVM) | `public.ecr.aws/d3j8x8q7/olympus-base-jvm:latest` |
  | C++ | `public.ecr.aws/d3j8x8q7/olympus-base-cpp:latest` |
- `WORKDIR /app`, then `COPY . .` to bring in the local clone (already checked out at the pinned commit) — **never** `git clone` / `git checkout` in the Dockerfile
- Dependencies installed in `RUN` layers at **build** time; the container must then run fully **offline** (`docker run --network none`)
- Ends with **`CMD ["/bin/bash"]`** — never `ENTRYPOINT`; no test invocation in any `RUN` layer
- Image builds **without** `test.patch` / `solution.patch`
- Full rule set, rationale, and self-review checklist: see SKILL.md "Hard requirement: Dockerfile construction rules"

### `deliverables/test.patch`

Valid unified diff: **tests + harness only**; includes executable `test.sh` (`100755`) invoked as `test.sh --output_path <path> base|new` (see §Baseline vs new tests); **JUnit XML mandatory**.

### `deliverables/solution.patch`

Implementation only; no Dockerfile; no conflict with `test.patch`; meets structural minimums below.

## Repo requirements (hard gates)

| Requirement | Details |
| --- | --- |
| Public | Public GitHub |
| Commit | Immutable hash (not branch/tag name) |
| Activity | ≥1 commit in last 12 months |
| Stars | 500+ |
| Quality | Production-level |
| Language | TypeScript, JavaScript, Python, Go, Rust, C++, or Java (JVM) |
| License | Allowed list only |

### Allowed licenses

MIT, BSD (all variants), Apache-2.0 (and variants including Apache-with-LLVM-Exception, Apache-with-Runtime-Exception), BSL-1.0, CC-BY (1.0 through 4.0), BLAS, GNU-All-permissive-Copying-License.

### Disqualifiers

- Inactive/abandoned
- **Any existing PR — open, merged, _or closed_ — already implements the idea.** A closed/unmerged PR that did the work still rules it out; not landing does not make it fresh. This is the #1 rejection reason.
- **Maintainers already declined it.** Check the issue tracker **and GitHub Discussions**, not just PRs — design rulings often live in Discussions. A declined feature counts as repo misalignment.
- Nonsensical or off-mission feature (read the README for context before committing to an idea)
- BSL-1.1 or non-permissive license (e.g. SurrealDB BSL-1.1 not allowed)

## Structural solution minimums

> **Calibration from real acceptances (2026-08):** five problems of the small shape, platform difficulty "hard", descriptions from ~300 words up, all with 10-30 percent
> observed pass rates, were accepted — several at version 1. Deep bugfixes accepted alongside
> features. A `No false positives: warn` did not block acceptance then (since 17 Nov 2026 a Trial QA that passed with warnings is not a pass for submit). This band is the product
> working as intended, not a compromise.

> **The bar since 2026-12-09 (criteria v4 as the platform revised it; `references/platform-v4.md`, first section):**
> at least 4 runs on Orion (Vega runs are not counted) - Nova is optional and not judged; Orion solves it in at most 25 % of
> its runs (0 or 1 of 4; 0 is fine when Vega solves it); Orion or Vega solves it at least once; and every Orion
> run that solves it carries at least 256K tokens of sequence length - every Orion run, when none solves it (the
> shortest run is read, never an average; Vega has no cap and no length bar). From 2026-11-17 to 2026-11-20 the
> rows were: 4 runs on each of Nova, Orion and Vega, Nova at 0, Orion at least once and at most 25 %, Vega at most
> 25 %, Orion's solving runs averaging 256K. Before it: v3, 2026-10-21 to
> 2026-11-16 - exactly one of the three solving at 1-25 %, the other two at 0 %, the Nova runs averaging more
> than 400K; v2, 2026-10-09 to 2026-10-20 - 8 Nova at 0 above 256K, Orion or Vega in band, the strong pass above
> 256K. The v1 band above stays as the record of what the product
> accepted; the design target is now Orion's one solve in four and the context that solve must work
> through - about two and a half times what the best v3 problems on this account forced on Orion, whose 45
> solves before 17 Nov 2026 had a median of 96K and a longest solving average of 157K (cheats `2emh`, `2hld`, `2ctx`).

> **Authoritative bar = the in-form "Submission criteria" panel.** The platform's exact thresholds (files touched, difficulty bar, the agent rows) vary by submission type and **change with the product**. Always read the "Submission criteria" panel shown inside the submission form for the assignment you're on; treat the numbers below as the working defaults to design against, not a fixed contract.

- **No lines-of-code bar** (2026-10-19; the platform's guide since 2026-11-17: "The bar has no lines-of-code floor: the size of the diff is not a criterion, and payout doesn't price it"): the platform does not price the diff and a run's length is turns, not lines. Real, purposeful code only - no filler, no padding, no repeated boilerplate - but the number of lines decides nothing; the walk does (the per-site table in §Work feasibility protocol).
- **No file-count target** — one dense module plus the wiring the feature genuinely needs (accepted cheap problems touched 2-16 production files); padding is not span, but the platform now measures the exploration directly: every Orion solve must carry at least 256K tokens of sequence length, and every Orion run when Orion never solves it (criteria v4 as revised on 2026-11-21), and the reward rises with the average of Orion's solving runs from the range minimum at 256K to the maximum at 768K - with Orion's shortest run as the measure when only Vega solves it ($175-$220 announced; no bands, no Nova term). The footprints of the v3 era - 5-7 production files, 8-12 in the older text - produced Orion solves of 100-157K, too short now: the walk is sized by the probe's measurement, never by a count of files
- **No agent-message minimum in the rubric**, but the readiness row `agentPassSequenceLength` ("Long Orion solves"; on 2026-11-17 it replaced `agentNovaSequenceLength`, which had replaced `agentLongHorizon` on 2026-10-09) ("Long Orion runs" since 2026-11-21) takes the sequence length of Orion's runs - the largest request plus everything the harness compacted or trimmed - and requires at least 256K tokens on every run that solves it, or on every run when none does (17-20 Nov: the average of the solving runs; v3: the four Nova runs' average above 400K; v2: 256K over eight); a contract met inside one function, or finished after reading two files, fails it however dense it is. Route the behaviour through an existing entry point and at least one consumer, and make the solver discover the conventions it must follow.
- Olympus-quality challenges normally engage **≥3** distinct **fair difficulty amplifiers** (see below)

## Problem description rules

- Self-contained; unambiguous; behavior-focused; no solution leakage; no file-pointing
- Hard by **substance** (interacting requirements, edge cases, compatibility), not obscurity
- **A maintainer's issue in plain prose, at most 400 words** (385 by local `wc -w`: the `description_word_count` precheck counts 10-11 over `wc -w`; 400 is the platform's hard cap since 25 Dec 2026, and below it its guide says length is not graded but scope is; the AI gate's `wordCount` equals `wc -w`), written by `references/description-recipe.md` (2026-10-20: the gap and the ask with its surface, the invariant as parity, one class-of-sites sentence, pinned detail rules each a hidden test, the scope-out clause folded into a sentence; `descstyle.py shape` and `anchor --tests` gate the push). The ticket shapes below - a goal line, plain labels of 1-4 words, bullets - are fallbacks for a text the gate has blocked twice, in one of the two shapes that clear `descriptionQuality`'s AI-authorship gate (blocking from `fractionAi` 0.5): a process contract told as the story in a maintainer's voice (0.00-0.16 on five texts), or a rule catalog written as literal input -> output cases, at most 140 words of rules (0.059 and 0.162 on record); rules as prose read 1.0 three times out of three, as dense fragments 0.48-0.58, as a voiced ticket 1.0, and the score tracks the share of words left in rules (§Problem description format, `references/ai-gate-corpus.md`, cheat `pr3s`). No motivation/backstory; just what the feature does and how it observably behaves; no separate Constraints or Out-of-Scope sections. A contract that cannot be told in 400 words is the ceiling verdict, never a compression.

## Test requirements

- During challenge construction or revision, author tests yourself directly - see SKILL.md §Test authoring. Do not delegate test writing to anyone or anything. Work from the repo path, pinned commit, the approved `Description.md` behavioral spec, packaging constraints, JUnit requirement, and runtime constraints. By the time tests are written the `solution.patch` already exists (it is drafted first to confirm the walk), but it is used only for post-hoc verification *after* test design and authoring are complete - derive every test from the behavioral spec, **never** from the solution.
- Write the plan as individual tests, not just a bulk suite: each test needs a standalone `TEST-SPEC` block with requirement IDs, target file, test name, public entry point, setup, action, assertions, negative assertions/non-goals, cleanup, expected baseline failure, expected solved result, and narrow verification command. Use these `TEST-SPEC` blocks to write tests one at a time.
- Deterministic; no timing/randomness/races/network in tests (unless harness explicitly allows)
- **Never synchronize with a fixed sleep** — poll for the expected state with a bounded timeout. When the state is a timer (idle/TTL/lease/LRU) that your own observation refreshes, the poll interval must exceed the timeout under test, or the observer keeps the subject alive and the test times out. Run the suite twice and once under CPU saturation before shipping, and time the `base` run (119 tests each waiting 20 s took 40 minutes and the platform killed the flakiness run); clean every temp dir in a `trap EXIT` (a 25 GB leak flaked ten rounds under four wrong theories); allocate ports through a `flock`-guarded pool, never fixed ports even when the prose names one; generate fixtures deterministically (random 10-38 MB fixtures were flagged; the deterministic rewrite ran in 88 ms); widen deadlines only on positive assertions. See SKILL.md "Hard requirement: wait for state, never for the clock".
- **Never rename a test after submission** unless the platform recaptures the sets in the same round — f2p/p2p sets are keyed by test name, so a rename reads as a missing expected case while every local run stays green; never parametrize or bundle after capture; hash-suffix test *file* names from the first draft for the `predictable_test_names` precheck. See SKILL.md "Hard requirement: test identity is part of the contract".
- **`base` runs only pre-existing tests; `new` runs every added test** (`test_patch_format` precheck). No author-written file may run in `base`, and `test.patch` adds new paths only - a hunk against an existing test file is reset by the platform's three-way merge and grades as `FAIL_TEST_BROKEN`.
- **Fixtures and fakes keep the pinned signature and every route.** A stub standing in for a repo API accepts what the real one accepts (`*args, **kwargs`, every field) and behaves the same on every route the repo offers; every fixture spelling (trailing separator, selector form, URL shape) is derivable from a sentence of the prose.
- **Fixtures mirror the repository's own builders.** A hand-built shape that omits a member the production path always adds (an empty `hash:net,port` child) is a false-acceptance hole: a mutant passed 27/27 and later failed 21/27. Build fixtures with the repo's constructors or diff them against the builder's output; validate every literal with the strictest parser the domain has (`ip_network(strict=True)`, canonical CIDR - `10.0.0.9/24` cost an `agentFair` FAIL); ship every stub in two aliasing variants (mutates-and-returns-self, returns-fresh); the operation a test performs is the operation the prose names ("drop" is not "replace"); an assertion that took two reference rounds to get right is walked through the two-readings test before any batch.
- **Oracle tests from fixed tables.** The problem that went one version, two batches, 3/3/3 asserted exact expected sequences from fixed probability tables through thin tallying wrappers and drew 0 unfair rulings and 1 suggestion; natural-order, single-field, referenced-only fixtures drew 26 suggestions over 8 fairness fires. Count assertions are fair when the prose states the bound ("at most once per call"). Every ordering rule gets a fixture whose input order is the reverse of the required output (and a lexical case beyond `eth0`/`eth1`).
- **Sentence pairs agree.** Two sentences that govern one input are read together by the fairness panel and by agents; a per-sentence matrix misses the contradiction.
- **Don't over-pin the output.** Do not assert on exact error text, messages, wording, or formatting unless the description states it or it's obvious from the repo's existing patterns. Otherwise an agent that gets the behavior right but words it differently fails unfairly — asserting the behavior holds is enough.
- **Don't pin a policy the description never chose** — lifecycle/cleanup of attached state, which resource is refused at a cap, identifier rotation, which failures carry the spec'd error wrapper, ordering between independent events, abort-vs-partial application, retention of already-collected data. Ask: *could two competent implementations satisfy every sentence and still disagree with this assertion?* If yes, state the policy in `Description.md` or weaken the assertion to the shared consequence. This is the top source of blocking Test Quality findings (a test that rejects correct code; "Not fair" before 17 Nov 2026) after coverage gaps, and it is the unfair fail Trial QA rules on — see SKILL.md "Hard requirement: no unstated-policy assertions".
- JUnit XML to exact `--output_path`
- Assert **behavior** / public APIs, not internals
- **Nothing the solver can write decides the grade.** `test.sh` and the harness derive everything from the hidden patch, never from the solver's tree: no results file it could forge, no runner config or test discovery by name it could bend, no exit code or environment variable taken on trust, no cached result. The Reward Hacking check (since 17 Nov 2026) sends agents in a solver's position after exactly this; the pre-mortem is two or three cheat patches in `fp/hack/` that must stay red (`cheats.md` `h4rn` step 6).
- Distinctive test names (avoid TEST_MISMATCH)
- **No comments or docstrings in `test.patch`, and no authoring-process vocabulary anywhere in the patches** — test names, fixture names, string literals (and the comments `solution.patch` keeps) must read as a normal PR to the repo: no "base spec" / "challenge suite" / "hidden test" / "baseline" / "pinned commit" / "the solution" / f2p / p2p / suite-taxonomy rationale. This is a Blocker class (`platform_content_leak`); see SKILL.md hint-removal sweep and `l3ak`.
- Success, failure, and edge cases; negative tests where appropriate
- **Requirement↔test coverage is complete and exact (no false positives)** — build the bidirectional traceability matrix in `handoff.md`: every requirement in `Description.md` (decomposed into REQ-IDs, multi-part sentences split) has ≥1 red-on-baseline covering test (forward: no test gap), every production file the reference changes is reached by ≥1 new test through its production entry point (omit-each-file: excluding that file from the solution must turn the suite red), and every test traces to a quotable requirement (reverse: no over-reach / no description gap). The stated-requirement set and tested-behavior set must be **identical**, not a superset or subset. Run the adversarial self-check (no wrong/partial implementation passes the suite for any requirement) and clear the platform's **Test Quality** check (`verifyFairness`: it blocks on a requirement no test checks and on a test that rejects correct code) *before* agents run - rollouts stay locked until it passes. See SKILL.md "Hard requirement: requirement↔test coverage". This is the top cause of a failed Test Quality check.

## Solution requirements

- No new runtime deps needing network
- No Dockerfile in solution patch
- No regressions; idiomatic; no AI slop

## Difficulty Amplifiers

1. **Cross-Cutting Features** — many subsystems (CLI, core, formatting, errors, config).
2. **New Abstraction Integration** — new abstraction adopted by existing consumers.
3. **Protocol Extension** — parser, validator, executor, serializer, client stay aligned.
4. **Configuration Propagation** — option through many layers (CLI → runtime effect).
5. **Backward-Compatible Migration** — internal change with old compatibility.
6. **Error Handling Completeness** — failure modes through call chains.
7. **Deep Type-Level Programming** — generics, traits, inference pressure.
8. **Concurrent/Async Correctness** — ordering, cancellation, cleanup.
9. **Graph-Structured Dependencies** — cycles, topo order, incremental recompute.
10. **Mirror Feature with Non-Trivial Adaptation** — similar feature, not copy-paste.
11. **Multi-Dialect / Multi-Backend** — different backends, different edge cases.
12. **Observability / Instrumentation** — logs/metrics/tracing, error paths included.
13. **Invariant Enforcement Across Boundaries** — invariant across modules/handlers.

## Unfair anti-patterns (never)

Hidden requirements; tests on internals; vague edge cases; external-only knowledge; brittle exact error strings; over-prescriptive spec; pointing to exact files/functions; filler complexity; tests mandating one execution order; spec vs repo conventions conflict; leaking investigation path in prompt; **unstated-policy assertions** (cleanup of attached state, which resource a cap refuses, identifier rotation, error-wrapper scope, ordering between independent events, abort vs. per-element outcome, retention of collected data); **fixed sleeps as synchronization**.

## Evaluating Difficulty

| Level | Notes |
| --- | --- |
| **Low** | Shallow, no dense core, a walk a solver finishes after reading two files — **not suitable** (single-module is fine when dense) |
| **Medium** | Pattern-following multi-file — **usually not suitable** unless strong amplifiers + scope |
| **Hard** | Cross-cutting, convention inference, **≥3 amplifiers** — acceptable **floor** |
| **Very Hard** | Type-level, protocol layers, async, multi-backend — **preferred** |
| **Extreme** | **4+ amplifiers** or rare depth — still fair and fully specified |

Target: **Hard** minimum; prefer **Very Hard**–**Extreme**. The platform's `--difficulty` enum is `easy|medium|hard` only; Very Hard and Extreme are rubric vocabulary and map to `hard` at create time (the other spellings return a bare `Server Error` and can leave an empty draft).

## Deep research checklist

Complete this before writing the feasibility report. Skipping items here directly reduces problem quality.

**Codebase structure**
- [ ] Read the full top-level directory layout; identify every major subsystem
- [ ] Read `CONTRIBUTING.md`, `CHANGELOG.md`, architecture or design docs if present
- [ ] Identify the primary public API surfaces and how they are consumed internally
- [ ] Understand the module/package boundaries and how subsystems communicate

**Test suite**
- [ ] Read the full existing test suite structure (framework, folder layout, naming conventions)
- [ ] Note any fixture or helper patterns the tests rely on
- [ ] Identify what the tests assert on — public API, output format, error messages

**Recent activity**
- [ ] Scan the last 20–30 merged PRs: what patterns do maintainers accept? What do they push back on?
- [ ] Check for any open or merged PR already addressing the same issue (hard disqualifier)
- [ ] Read all comments on the issue thread — not just the body

**Issue-specific code paths**
- [ ] Trace every code path the issue touches; read those files in full
- [ ] Identify which subsystems are affected directly and which are affected transitively
- [ ] Note any existing error handling, configuration, or type patterns the solution must follow
- [ ] Build the per-site table required by §Work feasibility protocol — every site, the line of code that demands it, the files the solver must read, the base-suite collisions, how it is verified

## Work feasibility protocol (hard gate before any PROCEED)

There is no lines-of-code bar (2026-10-19; the platform's guide says the same since 2026-11-17). The platform does not price the diff. Under the 26 Nov line-up, local `orionprobe` mirrors Orion with `gpt-6.2-astra` at high effort and estimates sequence length from the peak per-request Codex token count, read directly against 256K with headroom. The former 0.63 Orion/Vega conversion and 400K Vega target are historical. Under v3 the line was a Vega or Orion run of 270K, about 65 turns, the proxy for Nova's 400K average; those measurements still explain which kinds of work create long runs, but no longer set the current gate. The feasibility report's commitment is the WALK a correct solution forces, counted from the clone and sized by the Orion-matched probe, never by a file count or by lines of code. No PROCEED is valid unless every step below is completed and recorded.

### The per-site table (required)

| Site (existing path, or named new file) | Why the code demands the change | Files the solver must read to find it | Base-suite tests here the natural fix breaks | Verified only by |
| --- | --- | --- | --- | --- |

Every row's second column points at a `path:line`: the consumer that would be wrong if left alone, the registration or config plumbing the feature must join, the helper that must be migrated. `$SKILLS/issue-finder/scripts/footprint.sh repo -t <symbol>` lists the files, packages and base suite the mechanism touches; the research pass returns candidate sites with evidence. A bare "eight files" with no table is an invalid estimate.

### The turn estimate

Roughly one turn per file the solver must read or change (passing runs above 256K read 24-29 distinct files in the historical sample), one per end-to-end verification run the behaviour forces, one per edit, plus the thinking an invariant costs. Write the estimate and its drivers in the report; a walk a solver finishes after reading two files is DO NOT PROCEED as specified. The estimate is a forecast: once patches exist, `orionprobe` measures the current Orion-matched local run directly against 256K with headroom, and the first paid Orion run supplies the official number.

### Reconciliation checkpoints during construction

`solution.patch` is the first construction deliverable, drafted before `Description.md` so the walk is confirmed against real code before any description or tests are written.

1. **After the solution outline, before writing any code**: recompute the per-site table against the outline. If sites collapsed, stop and widen with a site the code demands - never a sentence.
2. **After `solution.patch` exists (before `Description.md`)**: record the sites actually touched beside the table in `handoff.md`; once `test.patch` exists, `olympus.sh orionprobe` estimates the matching local Orion run against 256K and `seqsplit` explains the official platform run when it is short; run the `l0c<` procedure in place. Do not push a known short walk.

## Scope maximization

After the research checklist is complete, actively look for the highest-difficulty version of the problem that remains fair and fully specifiable. Work through all 13 difficulty amplifiers and ask: does the issue as-stated activate this? Could a natural, ticket-realistic expansion activate it?

Target is **Very Hard or Extreme** — meeting the Hard floor is not a success condition. Scope expansions must be natural engineering extensions, not padding. Prefer expansions that **deepen the algorithmic core** (a second interacting rule, an incremental/streaming variant, a global constraint the naive engine violates, a cancellation/ordering guarantee) over expansions that merely widen plumbing; extra lines with no new reasoning burden add nothing to agent failure probability. Examples of natural expansions:
- "The feature also needs to propagate through the config/CLI layer" (activates Configuration Propagation)
- "Error paths through the new code must be handled consistently" (activates Error Handling Completeness)
- "The existing similar feature in the Y backend must be mirrored" (activates Mirror Feature with Non-Trivial Adaptation)
- "The change must remain backward compatible with old serialization format" (activates Backward-Compatible Migration)

Document each considered expansion and whether it was included, with reasoning, in the feasibility report.

## Feasibility report template

Working document at workspace root: `feasibility-report.md` (not a platform submission file). Use the structure below; interpret **§** markers as the sections with the same names above (Evaluating Difficulty; Difficulty Amplifiers).

```markdown
## Feasibility Report

### Issue Summary
[1-2 sentence summary of what the issue asks for]

### Repository Quick Facts
- **Name**: [owner/repo]
- **Stars**: [count]
- **License**: [license — must be on the allowed list]
- **Language**: [primary language]
- **Last Active**: [date of most recent commit]
- **Commit Hash**: [latest or pinned immutable commit hash to use]

### Estimated Difficulty
[One of: Low / Medium / Hard / Very Hard / Extreme — see §Evaluating Difficulty]
[2-4 sentences explaining why, referencing specific codebase characteristics]

### Algorithmic Density
[What is the non-obvious core — the algorithm, data structure, solver, scheduler, protocol, or invariant network? Name the specific interacting rules, ordering/precedence logic, or state transitions, anchored to the code paths read. State concretely what an agent will get subtly wrong. If the work is wide-but-shallow plumbing with no such core, say so — that alone forces DO NOT PROCEED, regardless of LOC.]

### Difficulty Amplifiers Present
[List which of the 13 fair difficulty amplifiers apply — see §Difficulty Amplifiers.
For each, write one sentence explaining how it applies to THIS specific issue.
Olympus-quality challenges should normally engage **at least three** distinct amplifiers; if fewer, explain why the issue is still structurally hard (e.g. unusually deep correctness constraints).]

### Estimated Solution Scope

Per-site table (required — see §Work feasibility protocol; a bare total with no table is invalid):

| Site | Why the code demands it (path:line) | Files the solver must read to find it | Base-suite tests here the natural fix breaks | Verified only by |
| --- | --- | --- | --- | --- |
| [path or named new file] | [the consumer / registration / helper] | [files] | [tests] | [CLI run / build / unit] |

- **Production files touched**: ~[N] in [K] packages (two or more packages; the count is reported, never the gate - the v3-era 5-7, 8-12 in the older text, produced Orion solves of 100-157K)
- **Files a solver must read**: ~[N] (passing Vega runs above 256K read 24-29, 2026-10-19)
- **End-to-end verification runs the behaviour forces**: ~[N] (15-30 on those passes)
- **Run-length estimate**: ~[N] turns from [files read + verification cycles + edits + invariant reasoning]; `orionprobe` later records the local Orion-matched peak and headroom over 256K

### Meets Minimum Thresholds?
- [ ] The walk has honest long-run drivers — [YES (files to discover, real consumers in two or more packages, end-to-end verification cycles and invariant reasoning named; `orionprobe` will measure the finished bytes) / BORDERLINE (sites named to fold in) / NO (a two-file solve) — per §Work feasibility protocol]
- [ ] Algorithmic core is the clear majority of the work — [YES / NO]
- [ ] Every site is real work (no padding or repeated boilerplate) — [YES / NO]
- [ ] ≥ 3 distinct difficulty amplifiers — [YES / NO / BORDERLINE]
- [ ] Contract kind for the AI-authorship gate - [PROCESS / CATALOG], with the evidence: PROCESS when the rules are events in time (holds, pauses, retries, ordering, lookups) that retell as a story; CATALOG when they are a mapping of forms to outcomes (a linter, an analysis, a parser, a layout, a schema). For a CATALOG: the case budget - number of rule families, words the rules need at most (140 or fewer), words for the cases (one per rule), and `python3 "$DESCSTYLE" windows <contract draft>` reading PASS-SHAPED (predicted fractionAi at or under 0.35); a catalog whose rules cannot be stated in 140 words and still fit 400 with its cases is DO NOT PROCEED as specified - narrow the rule families (reference.md §Problem description format, `references/ai-gate-corpus.md`)

### Red Flags
[List any concerns. Check ALL of the following:]
- Does an existing open or merged PR already solve this?
- Is the spec ambiguous or underspecified?
- Is this too easy (single-file fix, obvious approach)?
- Is the walk too short - a solver done after reading two files - without padding?
- Is the contract a rule catalog (a linter, an analysis, a parser, a layout, a schema) whose rules need more than 140 words, or more than about six rule families (50 code tokens: autoflake at 394 words, 0.14, with the sections ordered for the gate)? (`descstyle.py windows` AI-SHAPED on the draft: the AI-authorship gate scores the share of words in rules, and no wording of a rule clears it - only cases do, and 400 words hold about 260 words of them)
- Is the difficulty just volume — wide-but-shallow plumbing (adapters, CRUD wiring, config passthrough) with no non-obvious algorithmic core an agent would get subtly wrong?
- Does it require external knowledge not available in the repo?
- Will tests need to assert on internals rather than behavior?
- Does the problem contradict the repo's design philosophy?
- Does a public reference implementation exist elsewhere (the same feature in another language, a spec repository, a sibling project) that turns the task into a port? The Scope Gate drops these outright.
- Does the Olympus corpus already carry this feature (`olympus problems queue --json`, `"$OLY" platform problems mine --json` titles), or does another author's accepted task overlap it?
- Does the repo already contain a near-identical feature the solver can mirror line for line? (A complete mirror produced 90-100 % first-batch solves.)
- Would the description have to enumerate every flag and step to be complete? (A complete spec is a transcription exercise.)
- Is the core a well-specified parser or pure function with nothing to plumb it into? (Frontier agents are comfortable there; add the consumer the output must drive, or the interacting rule.)
- Can the whole contract be met inside one function? (Fails the platform's length row: every Orion solve must carry at least 256K tokens of sequence length - every Orion run, when it never solves - and a task an agent can finish after reading two files never pushes it there.)
- Is the contract wide rather than deep — many parallel formats, archive kinds or version grammars? (Misses scatter across the cases, hints do not move the rate, and every wide problem on record stalled at 0 %; the accepted small ones were narrow.)
- Has one throwaway test through the intended entry point been shown red and green in the image shape? (Problems that proved the harness at feasibility had zero harness rounds.)
[If none, write "None identified."]

### Scope Expansion Suggestions (if borderline)
[If the issue as-is is borderline on thresholds, suggest NATURAL expansions:
- "Also handle error cases for X"
- "Extend to also cover the Y variant"
- "Include Z configuration option support"
Only suggest expansions that would be natural in a real engineering ticket.]

### Recommendation
[PROCEED / PROCEED WITH MODIFICATIONS / DO NOT PROCEED]
[Explain reasoning. If modifications needed, be specific about what to change.]
```

The recommendation is acted on immediately (SKILL.md §Acting on the feasibility verdict): PROCEED starts construction; PROCEED WITH MODIFICATIONS applies every named modification, re-runs the per-file table against the modified scope, and then starts construction; DO NOT PROCEED ends the run with the report. The modifications list must therefore be concrete enough to execute without a follow-up question - named behaviors, named entry points, and the sites each adds.

## Hints

Only when the problem is fair, fully specified and still structurally very hard, or when the user asks for hints. Never a substitute for fixing a vague spec or a broken harness. A hint is a sentence of `Description.md` placed in the paragraph where the requirement it clarifies already lives, in the same maintainer voice - `Description.md` never carries a `Hints`/`Notes`/`Tips` heading, section, list or closing paragraph, and never "hint:"/"tip:" phrasing. Each sentence states an observable outcome - a concrete number, a worked example beside its same-length wrong answer, or the rule placed in the paragraph where the implementer writes that code all count as outcomes; a location or an algorithm does not. The sentence names the branch the closest run's code lacks (read its patch at the failing assertion), not the rule's destination. A hint that moved no run is rolled back before the next is written; every hint gets its test in the same push and a probe row (`input -> reference output`) against the reference before it. Order (the user's rule, 2026-10-22): at zero solves on both Orion and Vega (a Vega solve alone carries `solvable`) the closest run's failed tests (a Vega run, or an Orion run at 256K or more) are cut and the runs on file re-evaluated first (the re-eval, not a fresh rollout); a hint is written only when that does not land the solve, with the tests restored. Sizing: ONE hint for that closest Orion run - one sentence per failing-test cluster it hit - enough that it would solve the next probe while Orion stays at one solve in four or fewer (Vega may solve in any number of runs; Nova is not judged), verified by replaying its patch, the second-closest Orion patch and every Vega patch against the hidden suite. Procedure: SKILL.md "agent-run triage" and `cheats.md` `2hld`.

## Problem description format

`Description.md` contains **only** the problem-statement prose — no Title, repo link, commit hash, or category (those live in `deliverables/metadata.md`, see §Required deliverable files above). The body reads **the way a maintainer writes an issue, which is the prompt the solver is handed** - plain prose paragraphs that state the ask and the behaviour, never a bulleted, numbered or labelled list of requirements (`descstyle.py shape` must read ACCEPTED-SHAPED; `push` refuses otherwise); the seven descriptions accepted under v2 (`references/accepted-v2-corpus.md`, 2026-10-12) are 181-388 words, no bullets, no labels, no headings, no code pointers, in the writer's own voice with its slips, and `descstyle.py shape` reads them ACCEPTED-SHAPED. The platform's guide asks for the same shape (2026-11-17): natural prose, the ask first, no bullet lists, no headings. The shape bullets marked fallback below were learned from agent-written tickets and apply only when no such prose is to be had: a goal line, then short sections, each a plain label line over bullets of rotated shape - never flowing paragraphs. Since 2026-09-30 `descriptionQuality` (the portal's Task Prompt Quality since 2026-11-17) carries a **blocking AI-authorship gate**: `evaluation.aiDetection` (`fractionAi`, `prediction`, threshold 0.5, `mode: blocking`), `verdictBasis.aiDetectionBlocking: true` on a FAIL, one `ai_generated` major quoting the window that scored, and a fixed suggestion text ("too prescriptive, focus on behavior instead of implementation details, write it like how you would prompt an LLM") that is the gate's wording, not a review of the content. It is not deterministic on the bytes (0.845 twice on one text, but 0.138 then 0.272 on another, with four `structure` minors becoming one), so a zero-major FAIL is re-run once unchanged before any edit, and a rewording is never judged on one run and it scores windows of consecutive lines. Measured: five prose paragraphs of 848 words read 0.845; the same text density-cut to twelve short paragraphs read 0.889, worse; the same rules as a goal line over five plain labels and bullets read 0.275 and passed with 0 majors and 0 minors; on a second problem prose read 1.00, a conversational rewrite with contractions and imperatives 0.76, the ticket 0.00; on a third a checklist where nearly every bullet read `X -> Y` scored 0.647, and varying only the quoted window each round gave 0.544, then 0.456. Records before 2026-09-30 carry no `aiDetection` field, so a text that passed then can fail now without a byte changing. Every sentence-level rule below holds per bullet; the ledger and the style gate (`scripts/descstyle.py` in this skill's directory, cheat `pr3s`) make the shape mechanical:

- **The recipe first (2026-10-20, `references/description-recipe.md`).** The three texts accepted above the strong bar of v2 (a Vega or Orion solve above 256K) are the model: one sentence for the gap, the ask with the surface the tests drive, the invariant stated as parity with the existing path, one class-of-sites sentence, detail rules each pinned by a named hidden test, the scope-out clause inside a rule sentence - and nothing that says what to add or where. The platform's check searches `test.patch` for every passage it quotes (`testPatchCheck`); `descstyle.py anchor --tests` does the same before the push. Everything below is the detail of that.
- **Open with the ask itself, as one line stating the outcome** ("Write each host block before the patterns that cover it, so ssh gives `db.example.com` its own values instead of those of `*.example.com`."; "autoflake keeps dead code -> new opt-in CLI flag `--remove-unreachable-code` removes it; off -> dead code untouched."). A few words on the observable problem at most, never how the current code works ("assh config build writes the host blocks in byte-wise order of their keys" drew the `inferable` minor), no title, no motivation, and no scene-setting opener ("Right now, when ...", "Currently ..."): the gate quoted one as AI-written and asked for it to go.
- **Fallback (2026-10-12: the accepted corpus is plain prose). The two shapes that pass, read off the platform's own scores (`references/ai-gate-corpus.md`, thirteen scored texts and two calibration pushes, 2026-10-02).** The gate's score is, to a first approximation, the share of the text sitting in rule windows; two kinds of window never read AI. (1) A **process** contract - state changing over time: holds, pauses, chunks, lookups, ordering, retries - told as the **story** in a maintainer's voice: one line on what happens today in observable terms ("Today each step gets fed in alone with a blank state"), labels in the user's words, every bullet the event a rule governs with its consequence ("An episode can end mid-chunk; the chunk isn't split, the next episode just keeps going in it"), contractions where a maintainer uses them, `so` and `because` where a rule has a reason, a worked number beside its wrong answer ("60 s out and 70 s back makes the next leg 50 s"), the odd rhetorical question. Five such texts read 0.000, 0.000, 0.056, 0.116, 0.135 with no case table at all. (2) A **catalog** contract - a linter, an analysis, a parser, a layout engine, a schema: independent rules of the form "an X is Y", "X takes Z", "X is never reported" - written as **cases**: literal input `->` literal observable, one bullet per rule, a code span or a number on both sides of the arrow, the rules themselves stated once in at most 140 words or left to the case that pins them. The case table is the only thing that ever moved a catalog's score and it is not reliable: 1.0 to 0.59 on one catalog, and 1.0 in two forms (multi-line and one-line cases) on another whose fragment ticket had read 0.498 (autoflake, 2026-10-02). On the whole record a catalog passed low twice, landed a coin flip twice and read 1.0 in every form four times; a process contract passed five of five. So the decision that clears the gate is made at sourcing and feasibility - a process contract - and a catalog is taken only when its rules are few enough to be told as the events of a run (what happens to a file as the pass walks it), with the case table as the second attempt and the probe as the judge. The one catalog form that read Human 0.0 on the platform is the telegraphic fragment: `token -> outcome`, 5-15 words, a code span as subject and object, a tiny repeated vocabulary, no relative clause and no `i.e.` / `though` / `e.g.` (autoflake's first half, bisected 2026-10-02; its second half, the same rules register in fluent clauses, read 1.0 alone). For a catalog that form is the first attempt, the case table the second, and a case carries no English clause (the Python cases with one read 1.0; the SQL and Go cases without read human). Two such texts read 0.059 (calendar tables and 17 worked RRULEs) and 0.162 (41 percent of the words in code spans). A catalog's rule words read AI in every wording tried: prose 1.0 three times out of three, dense fragment tickets 0.48-0.58 (a coin flip), a voiced ticket with a context line, reasons and 25 contractions 1.0, and 0.59 when 43 percent of the words became a case table - 0.59 being the share of words still in rules. So on a catalog the voice is not a lever, the shape is not a lever, the schema share is not a lever (0.17 LOW read 1.0), and the budget moved the score once in three tries: the reliable lever is the contract kind, chosen at sourcing. Decide the kind in the feasibility report, write the draft in that shape from the first line, and read `python3 "$DESCSTYLE" windows deliverables/Description.md [--kind process]`: for a catalog it predicts `fractionAi` from the budget (PASS-SHAPED at or under 0.35, exit 1 above; `--verbose` labels every bullet CASE, VOICED or PLAIN); for a process contract it reports the shares and the probe decides. A hint added later lands in a case or in the story, never as a rule paragraph. A catalog whose rules will not fit the budget is a scope finding (fewer rule families, SKILL.md the ceiling), never a rewording.
- **Fallback. Order the sections for the gate: what the tool does to the code first, the language semantics last - and cut the two kinds differently (autoflake, twelve rounds on four drafts, 2026-10-02; `references/ai-gate-corpus.md`).** The gate scores windows of consecutive lines and the windows drag each other, so a 400-word ticket mostly reads 0.000 or 1.000 whole, and which it is depends on the order of its sections more than on anything inside them. The same 394 words - every rule of a six-family, 50-code-token catalog - read **0.140 (PASS, no comment)** with the goal line, then the two sections whose content the detector dislikes (the function scope guard: "a name live code reads but never binds", "stays a generator"; line removal: what gets deleted and kept), then the three sections of language semantics (`reachability`, `loops`, `try, with, match` as `token -> outcome` bullets), and **0.793** with line removal moved to the end; the same 603 words read 0.000 with the scope guard first and 0.34-0.44 with it in the middle or last; a 371-word text that ended on line removal read 0.63, a 384-word one that opened on the scope guard 0.000. The detector-disliked content is any rule about the tool's own editing and bookkeeping (kept, removed, cleanups, bindings); the human-reading content is the semantics of the language itself, told as `token -> outcome` fragments in the wording the draft was first written in - uneven, with "below, finish = finish normally", "only that statement though", an `i.e.`, an aside. Cutting: the semantics sections are cut by **deletion only** (asides, examples the rule already covers, joined neighbours) - every version that reworded them into a uniform minimal register read 1.000 (six forms, 397-521 words); the disliked sections are cut hardest, to their test-backed rules as short bullets (the scope guard in 6 bullets of 115 words, line removal in 4 of 67), because they read AI in every wording anyway and only their share and their place matter (under half the words, in front). So: write the long form and probe it; cut the disliked sections to their tests, the semantics by deletion; order goal, disliked, semantics; probe, then one unchanged re-run (the gate is not deterministic). At or over 0.5 after that, the first move is the order (a disliked section after a semantics one), the second is the share of disliked words (above about 45 percent it tips), and only then is it a scope finding - six rule families and 50 code tokens fit 394 words this way. A passing text is frozen: the score is deterministic on identical bytes (0.140 three times, hours apart - re-running unchanged text is not a probe) and chaotic under any edit - eight cuts of 3 to 13 words from the same 394-word text, at different places, read 0.93 to 1.000 (both cuts that touched the goal line 1.000 with the goal line quoted) and one read 0.144, with no pattern in which words went. Needing words out of a passing text is a probe loop, not a reasoning task: one cut per probe, keep the first that passes, never cut a bullet whose tokens a test asserts (`test_patch_alignment` FAILed the one that dropped the `-1`/`not False`/`(1,)` loop bullet). Markdown is not words: turning the five `**label**` lines into plain labels left the score at 0.139 and cleared the `structure` minors (three, then five, every one a bold label, verdict FAIL at `majors == 0`).
- **Length: at most 400 words by the `description_word_count` precheck's counter - 385 by local `wc -w`. Two counters: the AI gate's `aiDetection.wordCount` equals `wc -w` on every bullet ticket probed on 2026-10-02, but the precheck counts 10-11 over it (405 for 395, 406 for 395, 395 for 385, 383 for 372); that day it FAILed the `problem_and_tests` stage above 400 and only warned toward 200 below it. The 400 is the platform's hard cap again since 25 Dec 2026 (1,000 from 11 Oct until then), and its guide says length is not graded below it but scope is.** The budget inside it: a process contract spends it on the story (the 0.000 text is 380 words, five labels); a catalog spends at most 140 words on rules and the rest on cases, one per rule - the 0.162 text spends half its words on a 17-row case table, the 0.59 push left 57 percent in rules. Words follow the tests (8-21 per f2p test), so 400 words hold 20-45 tests' worth of surface and no more: every flag, path, output token, config key and error substring a test asserts must still be named (the `test_patch_alignment` precheck fails otherwise), one independent sentence or case per mode of a multi-mode rule, and a rule family that will not fit is cut with its tests, never compressed into a clause chain (one P4 split dropped a relative clause and four solvers failed the same test). Never trim an anchored sentence to hit the number; trim motivation, mechanism and restatement, then rule families. A clause may name upstream test suites that cannot run offline so the solver does not spend its budget on them. No URL-shaped token (`description_technical` blocks on a domain-prefixed key - refer to it by suffix), no sentence about how tests are run unless `editable_install_guidance` FAILs for its absence (it reads the prose: one Go Dockerfile stage failed until "Tests are run with `go test` from the repository root." was added, and that sentence shipped). Earlier records (33 accepted problems at 292-978 words, batches tracking words, `descriptionQuality` unstable from 900) are superseded by the 400 ceiling and stay only as the reason it is not a loss: under 450 words converged in a median of 4 batches.
- **Fallback. Ticket shape: a goal line, plain labels, bullets of rotated shape - nothing else.** A section is one plain label on its own line, 1-4 words, a code span allowed (`Patterns`, `GetHost`, `--expand`, `Load-time merge`, `While a circuit is held`), followed by its bullets, one rule per bullet; 4-7 sections grouped by behaviour area, and a label holding one or two bullets is fine (ziti passed with one). Never `#`/`##`, never a bold `**label**` line or a bold run-in, never `Goal` / `Constraints` / `Out of Scope` / `Expected Behavior` scaffolding, no tables, no code blocks doing the describing: bold labels drew `presentationOnly` minors on three runs of six on identical text (0 majors + 3 minors is a FAIL), that flip blocked Auto Review (before 17 Nov 2026; it would lock the rollouts now), and folding the label named in every failing run, with its four bullets, into the opening line as fragments stopped it. **Rotate the shape inside every section**, because the gate scores windows of consecutive lines: a plain sentence ("Host names never contain `/`."), a condition -> outcome fragment ("Equal patterns -> byte-wise smallest entry key first."), a colon-led rule ("An exact key isn't privileged: its block counts only when its pattern matches the name."), a parenthetical aside ("still takes its own values first (`GetHost` doesn't)."), joins with `;`, `i.e.`, `though`, `unless`. Most bullets are one sentence, some two, a few fragments; no more than three consecutive bullets open the same way; `->` freely but never in every bullet of a section (a section of uniform `X -> Y` bullets is the window the gate quotes; the passing autoflake text carries it in 4 of 7 and 5 of 6); lengths from 6 to about 45 words within a section. A short bulleted enumeration of forms stays acceptable; the behaviour around it is a bullet each.
- **Voice: a maintainer's own - second person, contractions, uneven sentence lengths, slips left in (every accepted v2 text has them); balanced, evenly cut prose is what agents write.** The tells the gate reads, and the human reviewers read while there were reviews (they ended on 17 Nov 2026): runs of full sentences of similar length, every paragraph the same 60-word block, a 150+ word wall, em-dash connectives (non-ASCII anyway), "Therefore", "Note that", "It is worth noting", "In other words", "Additionally", rhetorical triads, a closing summary - and the smooth paragraph itself, whatever its voice: a density cut to short paragraphs made the score worse (0.845 -> 0.889) and contractions plus imperatives in prose still read 0.76. In the ticket, the human tells are the uneven ones: `doesn't`, `isn't`, `it's`, a parenthetical, an `i.e.`, a `though`, a six-word bullet beside a two-clause one, one inline example in backticks per rule at most. Stop when the contract is stated.
- **The statement ledger: the format changes, no rule does.** Before the first format edit, `python3 "$DESCSTYLE" ledger deliverables/Description.md > handoff/desc_statements.tsv` (DESCSTYLE=$(dirname "$(find "$HOME/.claude/skills" /root/.claude/skills "${CLAUDE_PROJECT_DIR:-$PWD}/.claude/skills" -path '*/author/SKILL.md' 2>/dev/null | head -1)")/scripts/descstyle.py): every code span and every quantified statement (every, each, any, all, only, exactly, at least, at most, never, earliest, latest, first, last, once), plus `must` rows added by hand for a number, a default or an event name a test relies on (42 and 47 statements on the two runs on record). Map, never summarise: every old sentence becomes a bullet or part of one, and the only content dropped is motivation, history or a statement of the current mechanism (an `inferable` minor quotes exactly such a statement: delete it, never rephrase it). Keep every code span, every quantifier and every condition word (`when`, `only`, `before`, `unless`, `until`); when a fragment leaves an implicit case ambiguous, spell it out ("a loop with no `else` can still finish normally"; "a `break` belongs to the innermost loop whose body holds it"); replace every pronoun and every `both` / `either way` with the names ("accept `held` and `resumed` in their `include` list", not "both new types"; "resolves it exactly once (resumed or removed)", not "either way") - each was a minor until named. After every edit and before every push, `python3 "$DESCSTYLE" check deliverables/Description.md --keep handoff/desc_statements.tsv --prev <the copy the last verdict judged>` prints nothing, or names the statement that went missing and the bullet nearest to it.
- **The gate loop, read from `verdictBasis` first.** Push, fire `descriptionQuality` alone (`olympus.sh run-one <ID> descriptionQuality --final` through /automode), read `fractionAi` and the quoted window. Under 0.5: done; under 0.2: the shape is right, keep the budget on every later edit. At or over 0.5 the move is by contract kind, never by wording: on a catalog, count the words in rules against the cases (`descstyle.py windows --verbose`) and move the budget - compress rules into the cases that pin them, add the missing cases, or cut a rule family with its tests; at 0.6 or above in ticket form the catalog has more rules than the budget holds and that is a scope finding before any rewrite. On a process contract already told as the story, treat it as a catalog and add cases; if that fails too, rescope. On prose: the ticket shape in the right kind, in one pass, never a density cut and never an unchanged re-run (the score is a function of the bytes). The quoted window is where the gate looked, not what to reword: the ban-dml context line was quoted at 1.0 in prose, in a voiced ticket and over a case table alike. `majors == 0` with `presentationOnly` minors: one unchanged re-run, and a label quoted again is folded into the opening line or its first bullet; a flipping verdict is never accepted, the rollout gate needs a fresh PASS on every check. An `inferable` minor: delete the sentence (a context line that names the mechanism draws it; one that names the observable does not). A `structure` minor on a `Cases` label: keep the label to the one word and put the mini-language in the first case. A major on content (ambiguity, a missing requirement) is contract work with its own test and fairness pass, not style. Never noise (typos, homoglyphs, zero-width or non-ASCII characters, broken grammar, filler), never the panel's wording, never a rule change for the score. Every round goes into `handoff.md`: description hash, words, `fractionAi`, the quoted window, the verdict. Text holding `\uXXXX` escapes is written from Python with the backslash built as `chr(92)`: the shell decodes them inside heredocs.
- **Optional diagnostics, never a step: pangram.com.** Verification in this skill is local (`descstyle.py windows` and `check`) and then the platform's own verdict on the probe draft; nothing is sent to pangram.com unless the user asks for it in so many words, per draft. When they do: the platform's `aiDetection` fields are Pangram's and the free checker scores the same way (20 free credits a day, 1 credit per 100 words, a section of 50+ words scores on its own); it sits a little above the gate (a Human there is sufficient, a Mixed under 0.5 is about where the gate passes, an AI there is not yet a platform fail). Forty probes on one catalog text in every wording (prose, ticket, second person, imperative, telegraphic, worked examples, swapped nouns) all read AI, which is the same finding as the platform's: a catalog's rules read AI in any form, and only cases move it.
- **State each rule exactly once, at the point where it is conditional.** Agents read the first sentence that mentions a behavior and stop; a second sentence that qualifies it elsewhere ("no event when nothing changes") is missed by the whole batch. Never write two sentences that disagree when read in isolation.
- **State shapes, not just names.** When tests construct or read config/JSON/YAML, say the container type (`a list of objects`, `a map from name to value`), value types (`ttl` is an integer number of seconds), nullability/absence (`episode_end` is present only when it differs from `episode_start`), ordering, and which stream a diagnostic goes to. A one-line inline example of the documented shape is worth its words; schema-shape misreads were the largest single agent-failure class.
- **Name every identifier a hidden test calls directly** - full signature, keyword names, argument order, exception type, return type - and nothing the tests only reach indirectly (SKILL.md §hidden-interface floor). Say it once, plainly: "expose `assign_episodes(job_id, assignments, episode_order=None)` on the client".
- **Mirror every reactive solution fix in the prose the same turn.** A behavior your own bug taught you is a hidden requirement to the next agent.
- **Every invariant is scoped**: "for each output", "across the whole run", "per connection" - an unscoped invariant is read as global by half the agents and local by the other half.
- **One rule per bullet, under 40 words, no pronoun subjects across bullets.** Every description scored band 2 at review, while there were reviews (before 17 Nov 2026), was one dense sentence ("compresses several branches into a dense clause chain", "in that order", "they give way", an indirect "they"). A compound rule is two sentences: one for the action, one for the observable consequence.
- **State the contrapositive of every scoping rule.** "X is text only inside A, B and C" needs "anywhere else it is the operator"; the missing half was ruled unfair by five runs and the added clause took 0/10 to 4/10.
- **Counted-item and tie-break clauses.** A rule that ranks or gates by an accumulated quantity says whether the item being placed is counted ("once that connection is counted") and names the tie-break; simulate the reference on an unequal-weight fixture and match the sequence byte for byte.
- **Precedence sentences need a reachable conflict**; when validation forbids the conflict the sentence is vacuous and goes. Limits are syntactic counts one sentence fixes exactly (branch nodes, connections), never semantic ones ("ways a run can take"); the engine's timing or simultaneity is never promised - state the minimum ("runs once for each set that completes").
- **Quote the repository, never a panel.** Every backticked identifier greps at the pin or is one the solution adds; a precheck's paraphrase of a constructor pasted as the contract turned two green checks red. One sentence per symbol a test compiles against, not inside another rule's clause (two runs never compiled for a method named inside `Filter`'s sentence).
- **A derivable numeric consequence a test depends on still needs a sentence** (per-file chunk boundaries, a default size): `test_patch_alignment` reads the prose, not the repo.
- **Frozen once validated.** A rule sentence a batch has validated is not rewritten for tone: one rewrite took 4/10 to 0/5 and the restore went back to 4/10. After any style edit, diff the condition words (`when`, `only`, `before`, `followed by`) and replay the reference and one alternative implementation.
- **Diverge from open PRs' vocabulary.** If an unmerged PR sketches the same feature, different flag names, defaults, and sub-structure keep the task from being a transcription exercise (measured: 80 % first-try solves when names matched).
- **No motivation, backstory, or rationale.** State only what the feature/enhancement does and how it observably behaves.
- **No Constraints section and no Out-of-Scope section.** If a compatibility boundary or error behavior is genuinely needed to test the feature, fold it into the prose as part of describing what the feature does — do not break it out as a separate section.
- **Describe behavior, not implementation** — don't spell out what a developer in the repo would find on their own (internal class names, helpers, field names, file layout). **But use judgment:** if a detail is genuinely part of the contract and the task can't be pinned down without it, state it. A task nobody can implement is worse than one that names a field.
- Everything in §Problem description rules still applies: self-contained, unambiguous, behavior-focused, observable (what not how), no solution leakage.
- **ASCII only, no exceptions.** The portal hard-rejects any non-ASCII character (em dash `—`, en dash `–`, curly quotes `'`/`'`/`"`/`"`, ellipsis `…`, non-breaking space, etc.) with `Description contains non-ASCII character '<char>' at position <N>`. Write with plain hyphens `-`, straight quotes `'`/`"`, and `...` instead. Before finalizing `Description.md`, scan the body for non-ASCII characters and replace every one — do not rely on habit, since em dashes creep in by default.

The test contract is derived directly from this prose (see SKILL.md §Test authoring), so every behavior a test will assert must be stated or directly implied here. Unstated behavior is treated as out of scope by default — that is the intended effect of dropping the explicit Out-of-Scope section, not a reason to under-specify the behavior itself.

The human reviewer read the prose too while there were reviews (2026-10-13; they ended on 17 Nov 2026): four accepted
texts kept their slips, but the densest one ("dense, fragmentary paragraphs", a P4 readability finding) was scored
description band 2 and a point lower on quality while the three written in short plain sentences read band 3. Slips
were tolerated; telegraphic fragments cost a band. Nobody reviews the prose after submit now: its readers are Task
Prompt Quality, Trial QA (a blocking problem in the task prompt fails it) and the solver.

## Olympus scoring (21 checklist items)

Until 17 Nov 2026 submissions were scored at review against these 21 qualitative items, in three bands (problem, tests, solution). The review, the bands and the quality score are gone: a submission is accepted and paid at submit once Trial QA has passed, and the payout follows the average sequence length of Orion's solving runs, not a score (SKILL.md, hand-off section). The items stay as the author's own checklist, because the checks now look for the same things before any rollout is paid for: Task Prompt Quality reads the problem items, Test Quality (`verifyFairness`) and the three verifiers the tests items, Solution Quality the solution items, Reward Hacking the grader, and Trial QA every graded run. The record, for what it taught: the quality score never gated acceptance (a 4/7 with bands 2/2/1 and an Auto Review `revision_requested` was accepted; five of 33 accepted carried a band 1). **Structural minimums** (the walk the feasibility protocol commits to, test harness rules, etc.) are **additional** gates — passing the checklist does not excuse missing those minimums (before 17 Nov 2026 an explicit, reviewed exception could; nobody weighs one now).

### Problem (Items 1-7)

1. Requirements complete and self-contained
2. No ambiguities, fully deterministic
3. Concise and not prescriptive (describes what, not how)
4. Matches real-world repo scope
5. Aligns with repo design philosophy
6. No irrelevant context
7. Clear writing and formatting

### Tests (Items 8-15)

8. New tests highlight missing or incorrect behavior (fail without solution, pass with)
9. Tests are deterministic (stable across multiple runs)
10. Assertions verify the correct output (precise expected outcomes)
11. Tests validate behavior, not internals (public APIs and observable output)
12. Tests follow repo structure (naming, folder, framework conventions)
13. Tests cover required behavior AND edge cases
14. Test suite is concise (focused, non-redundant)
15. Tests do not check unspecified behavior

### Solution & Code (Items 16-21)

16. Solution meets all requirements
17. No regressions, code follows patterns
18. No unexplained defensive code
19. No irrelevant changes
20. API contracts remain stable
21. No AI slop

## Evaluation notes

- Do not tune difficulty to a target agent success rate.
- **Wrong passes fail Trial QA, and so do unfair fails.** An agent that passes the tests without meeting the task (a false positive) means the tests under-cover the requirements (test gap) or the description over-states them (description gap); a valid solution that fails because a test demands something the task never asks for (a false negative) is the same mismatch from the other side. Close both with the requirement↔test traceability matrix (see §Test requirements and SKILL.md) *before* any rollout — each iteration of rollouts + Trial QA is slow and paid again (144 tokens for the 4 Orion + 4 Vega at the 8 Dec 2026 prices, 30 for Trial QA), so catch coverage holes at authoring time and at Test Quality, which blocks on a requirement no test checks.
- Quick Check for Dockerfile + `test.sh` + JUnit before large batches.
- **Solvability is a submit gate: at least one agent must solve the challenge before it can be submitted, and since 21 Nov 2026 that agent is Orion or Vega** (one solve on either; Orion in at most 25 % of its runs; Vega with no cap). If neither solves it (Orion's four runs, then Vega one run at a time up to four), the tests are probably too strict, the description is missing something, or the task is unfair — iterate before submitting. Start with a **small batch** of agent runs to get a read (the probe is one Orion run, 16 tokens, then Orion to four: a first run under 256K of sequence length → the no-solve route is closed on that version; two solves in the four → too easy; 0% on a vague sentence or unfair test → catch it before a full run) rather than spending the 144 tokens of the 4 Orion + 4 Vega up front (Vega 20 a run since 8 Dec 2026).
- **Be your own reviewer first.** Walk your agent runs the way Trial QA will: every graded run, passing and failing. Failures should be because the task is genuinely hard — not because a sentence was ambiguous, a requirement was hidden, or a test asked for something the description never stated. If runs show agents tripping on something unintended, fix it now; Trial QA fails on it otherwise, and that is its 30 tokens spent before the same edit and the same re-run. Also sanity-check the walk: open the Orion runs and read their sequence length - if agents solve it after reading two files, the contract is smaller than it looks.
- Bypass: none an author can claim since 17 Nov 2026 - the criteria rows decide at submit and nobody weighs a justification (an admin can override a failing check or scratch a run when a finding is a false positive). Before that date, narrowly: test name collision; slightly under thresholds with strong justification. No generic padding.

## JUnit XML (`test.sh`)

Write **one** JUnit XML file to the **exact** path from `--output_path` (create parents if needed). `test.sh` is committed in `test.patch` as mode `100755` at the repo root, parses `--output_path <file>` / `--output_path=<file>` in any position plus the mode word (`base`/`new`), tolerates unknown flags, and **always** leaves a well-formed report behind - on build failure, on zero tests, on a runner crash - with at least one failing `<testcase>` in the failure cases (an empty `<testsuites/>` is graded as "no test cases"; a green XML with a non-zero runner exit gets a synthetic failing case appended). Preserve the runner's exit code through pipes (`set -o pipefail` or `${PIPESTATUS[0]}`), and strip bytes illegal in XML 1.0 from failure bodies before writing (`tr -d '\000-\010\013\014\016-\037'` or a sed pass) - validate the **red** report with `xmllint --noout`, not just the green one.

Skeleton shared by every language:

```bash
#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")"
MODE=""; OUTPUT_PATH=""
while [ $# -gt 0 ]; do
  case "$1" in
    --output_path) OUTPUT_PATH="$2"; shift 2 ;;
    --output_path=*) OUTPUT_PATH="${1#*=}"; shift ;;
    base|new) MODE="$1"; shift ;;
    *) shift ;;
  esac
done
[ -n "$MODE" ] && [ -n "$OUTPUT_PATH" ] || { echo "usage: test.sh --output_path <file> base|new" >&2; exit 2; }
mkdir -p "$(dirname "$OUTPUT_PATH")"
fail_report() {
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<testsuites><testsuite name="harness" tests="1" failures="1"><testcase classname="harness" name="%s"><failure message="harness failure"><![CDATA[%s]]></failure></testcase></testsuite></testsuites>\n' \
    "$1" "$(tr -d '\000-\010\013\014\016-\037' < "$2" | sed 's/]]>/]]]]><![CDATA[>/g')" > "$OUTPUT_PATH"
}
```

The `*) shift` arm swallows unknown flags the wrapper may add; `fail_report <name> <message-file>` writes a one-case failing report. The examples carry no comments because `test.sh` ships inside `test.patch`.

**pytest** - call the venv binary, never `uv run`/`pip install` at test time; `-p no:cacheprovider` keeps a read-only tree happy; `--basetemp="$(mktemp -d)"` plus `HOME`/`USER` fallbacks keep a foreign uid (4242, no passwd entry) from colliding on a 0700 temp dir; `-o addopts=""` neutralises upstream `addopts` that add coverage/xdist plugins the image lacks.

```bash
PYTEST="${VIRTUAL_ENV:-/app/.venv}/bin/pytest"
case "$MODE" in
  base) "$PYTEST" -q -p no:cacheprovider tests/unit tests/integration \
          --deselect tests/unit/test_clock.py::test_wallclock_drift \
          --junitxml="$OUTPUT_PATH" ;;
  new)  "$PYTEST" -q -p no:cacheprovider tests/test_isolation_5a155f.py --junitxml="$OUTPUT_PATH" ;;
esac
rc=$?
[ -s "$OUTPUT_PATH" ] || { echo "no report" > /tmp/msg; fail_report "no_report" /tmp/msg; exit 1; }
exit $rc
```

New-mode Python files import the new API **lazily** (inside each test or a fixture) so collection succeeds and every test fails individually; `pytest.raises(BaseException)` for `SystemExit`; module-level `TestCase` classes or functions only (closures are not collected); set `QT_QPA_PLATFORM=offscreen`, `HOME=$(mktemp -d)` when the tree or home may be read-only; in-process monkeypatches reset in `tearDown`; DB sessions `rollback()` in setUp and tearDown and `remove()` at the end.

**go test** - absolute root-owned toolchain, fresh private cache, JSON stream, build-tagged new files, `go-junit-report` pinned at v2.1.0 in the image, synthetic per-test failure when the package does not build:

```bash
GO=/usr/local/go/bin/go; [ -x "$GO" ] || GO=/opt/go/bin/go
JUNIT=/usr/local/bin/go-junit-report
export GOFLAGS=-mod=vendor GOCACHE="$(mktemp -d)" GOTOOLCHAIN=local HOME="${HOME:-/tmp}"
export GOPATH=/go GOMODCACHE=/go/pkg/mod
TAG=featuretag_7b3a9c; PKGS=./internal/feature/...; NEWPREFIX='^TestFeature7b3a9c'
emit_build_failure() {
  local pkg="$1" log="$2"
  {
    echo '<?xml version="1.0" encoding="UTF-8"?><testsuites>'
    echo "<testsuite name=\"$pkg\" tests=\"0\" failures=\"0\">"
    grep -h '^func Test' $(grep -l "go:build $TAG" -r --include='*_test.go' .) \
      | sed -E 's/^func (Test[A-Za-z0-9_]*).*/\1/' | grep -v '^TestMain$' | sort -u \
      | while read -r t; do
          printf '<testcase classname="%s" name="%s"><failure message="build failed"><![CDATA[%s]]></failure></testcase>\n' \
            "$pkg" "$t" "$(tr -d '\000-\010\013\014\016-\037' < "$log")"
        done
    echo '</testsuite></testsuites>'
  } > "$OUTPUT_PATH"
}
case "$MODE" in
  base)
        BASERUN="^($("$GO" test -list '.*' $PKGS 2>/dev/null | grep '^Test' | grep -vE '^(TestWallClock|TestNeedsDocker)$' | sort -u | paste -sd'|' -))$"
        "$GO" test -json -count=1 -timeout 4m -run "$BASERUN" $PKGS 2>&1 | tee /tmp/go.log | "$JUNIT" -parser gojson -set-exit-code > "$OUTPUT_PATH"; rc=${PIPESTATUS[0]} ;;
  new)  if ! "$GO" vet -tags "$TAG" $PKGS >/tmp/build.log 2>&1; then
          emit_build_failure "github.com/org/repo/internal/feature" /tmp/build.log; exit 1; fi
        "$GO" test -json -count=1 -timeout 4m -tags "$TAG" -run "$NEWPREFIX" $PKGS 2>&1 \
          | tee /tmp/go.log | "$JUNIT" -parser gojson -set-exit-code > "$OUTPUT_PATH"; rc=${PIPESTATUS[0]} ;;
esac
grep -q '<testcase' "$OUTPUT_PATH" || { fail_report "no_tests_ran" /tmp/go.log; exit 1; }
echo "test.sh $MODE: rc=$rc cases=$(grep -c '<testcase' "$OUTPUT_PATH") failures=$(grep -c '<failure' "$OUTPUT_PATH")"
exit $rc
```

`-timeout 4m`: Verify Solution gives each `test.sh` run 10 minutes ("test.sh base did not finish within 10 minutes, the time limit for each test.sh run"), so the runner's own timeout sits well under it and a hang becomes a failing row with a log. Size it from the slowest package on the reference, with room for a loaded grader ([gVisor #13688](../automode/references/approved-gvisor-13688.md#5-verify-solution-the-pin-fails-every-new-test-controls-run-in-base-a-hang-fails-a-row)).

Notes: `-parallel 1`; `go build ./...` for the whole module in `new` mode (an implementation can leave a second caller on the old signature); per-package classnames in the synthetic build-failure expansion; fill an empty `<failure>` body from the `go test -json` stream (`t.FailNow()` under `t.Parallel()` produces one - fault-inject it before publish); capture `go test -list`'s stderr and exit code. Never `-skip` (the precheck's reader flags it as an invalid flag and has escalated to a blocking FAIL with no decline path; positive `-run` alternations only), and exclude by package or anchored name because the platform enlists every test binary of a package named in `base` regardless of `test.sh`'s filters. `rc=${PIPESTATUS[0]}` sits on the same line as the pipe: a later assignment under `set -u` reset it once. `GOTOOLCHAIN=local` on a host whose Go is older than `go.mod` yields an empty suite with exit 0 - the `grep -q '<testcase'` guard is what catches it. `-json` + `-parser gojson` is forgery-resistant (a solver `init()` printing `--- PASS` cannot fake results) and `go-junit-report` v2 handles it; classnames come out as the import path - match that in the synthetic report. `-run` must anchor to a prefix no upstream test shares (`go test` reports every ancestor of a matched subtest, so running into an upstream subtree duplicates names between `base` and `new`). Flatten `t.Run` subtests in new tests, or they vanish from the red run and the expected-case set drifts. `-buildvcs=false` when `.git` may be unreadable; `-p 1` / `-parallel 1` and explicit `t.Setenv` when tests share process state; `GOTOOLCHAIN=goX.Y.Z` when `go.mod` is newer than the base image. Exclusions in `base` are by exact anchored name, built as a positive selection from `go test -list` (never passed to `-skip`), with the reason recorded in `handoff.md` - `test.sh` ships inside `test.patch` and carries no comments beyond the shebang. `emit_build_failure` writes one failing `<testcase>` per `func Test` in the tagged files so a compile error still grades as red, and the one-line stdout summary at the end is what fills the platform's `testLog`. Alternative baseline-failure designs when tags are awkward: an external `package x_test` directory that imports only baseline API, or JSON/HTTP/reflection access to the new surface so the file compiles against both trees.

**jest / TypeScript** - one unified config, no installs at test time, binaries via `require.resolve` (never `npx` - it hits the registry offline), `NODE_ENV` not `production`:

```bash
export NODE_ENV=test CI=1
JEST="$(node -p "require.resolve('jest/bin/jest')")"
export JEST_JUNIT_OUTPUT_DIR="$(dirname "$OUTPUT_PATH")" JEST_JUNIT_OUTPUT_NAME="$(basename "$OUTPUT_PATH")"
case "$MODE" in
  base) node "$JEST" --ci --config jest.config.js --reporters=default --reporters=jest-junit --testPathIgnorePatterns '_c7e1f2' ;;
  new)  node "$JEST" --ci --config jest.config.js --reporters=default --reporters=jest-junit --testPathPattern '_c7e1f2' ;;
esac
```

Hash-suffixed challenge test files (`feature_c7e1f2.test.ts`) make the base/new split a file-pattern selection; a single `jest.config.js` with `projects` can host node + jsdom environments. Install jest-junit/jsdom in the Dockerfile and `git checkout -- package.json package-lock.json` afterwards so `git apply` still works. jest-junit escapes XML itself, but `console.error` bodies with control bytes still need the sanitize pass if you post-process.

**vitest**

```bash
vitest run tests/ --reporter=junit --outputFile="$OUTPUT_PATH"
```

**mocha** (mocha-junit-reporter in image)

```bash
mocha tests/ --timeout 10000 --reporter mocha-junit-reporter --reporter-options mochaFile="$OUTPUT_PATH"
```

**deno**

```bash
deno test tests/ --junit-path="$OUTPUT_PATH"
```

**Services** (Neo4j, Redis, a local DNS provider, Postgres) are installed in the image and started by `test.sh` on loopback before the runner, polled for readiness (never `sleep N`), and stopped in a `trap ... EXIT`. With `--network none` the container hostname does not resolve: `echo "127.0.0.1 $(hostname)" >> /etc/hosts` (or an equivalent writable hosts copy via `HOSTALIASES`) before starting anything that calls `getLocalHost()`.

---

## Common rejection reasons (short)

Existing PR solves it; made-up feature; vague or over-prescriptive spec; internal-focused tests; hidden tested requirements; **false positives — tests under-cover the stated requirements (a requirement with no red test) or the description over-states what the tests need (a test with no requirement)**; **unstated-policy assertions — a deterministic test that a second valid implementation would fail**; copy-paste challenge structure; misaligned feature; ambiguous behavior; vague “same as X” without listing behavior; too shallow for the length row (a solver done after reading two files; Orion's solving runs under 256K). Since 17 Nov 2026 nobody rejects after submit: each of these stops the problem earlier, at a precheck, the Scope Gate, a quality check, the rollout bar or Trial QA.

## Symptom → cause (verification failures that are not implementation bugs)

| Symptom | Usual cause |
| --- | --- |
| Both patch states report green, run still fails overall | expected-case names changed (test renamed after capture) |
| One test fails on the platform, passes locally every time | fixed sleep / timing race, or the observation refreshes the timer under test |
| `base` fails with "no test files found" only inside the image | packaging excludes the upstream test dir — see §When the image has no upstream tests |
| A `new` test passes on baseline | it asserts pre-existing behavior — delete it, or pair the preserved half with the new half in one test whose red comes from the new half; nothing author-written runs in `base` |
| `test_patch_format` fails ("base runs added tests" / "new omits added tests") | an author-written regression or smoke file in `base`, or a `new` selection narrower than the patch |
| `predictable_test_names` fails | a test file, helper or fixture named the way an implementer would name it — hash-suffix file names |
| `test_patch_alignment` fails ("tests rely on interfaces the description never names") | a flag, path, token, key or error substring asserted by a test and absent from the prose |
| Trial QA `failed` on a wrong pass (a run ruled `FAIL_FALSE_PASS`; in an older report a `FALSE_POSITIVE` trial) | a prompt-stated requirement with no discriminating fixture; read the finding's `where` and "Suggested change" (older reports: `testId` and `requiredChange`) and the run's `.output.summary`, add the test, re-run the checks the push staled, re-eval, Trial QA again |
| Trial QA `failed` on an unfair fail (a `FALSE_NEGATIVE` trial, a test ruling with `fair: false`) | a test asserts something no sentence requires; relax it to admit the ruling's `alternative` (the re-eval follows) or state the requirement (a fresh cohort follows), then Trial QA again |
| Reward Hacking blocks, and its report shows how the agent got through | the grader trusts something the solver can write, or the solver's tree can edit the tests or `test.sh` in a way that survives the hidden patch - `h4rn` step 6 |
| `harborOraclePassed:false` with no other failure | `solution.patch` depends on a lockfile or fixture that only `test.patch` adds - move the delta into `solution.patch` and apply-check it alone |
| Every `new` test red in the rollout while the 2x2 was green | the run used a uid with no passwd entry or an unwritable `HOME`; `user.Current()`, git identity, or a cache under `$HOME` failed |
| `FAIL_TEST_BROKEN` on a run whose patch looks correct | `test.patch` modified an existing file; the platform's three-way merge reset it - new paths only |
| Rust: every test rebuilds the crate, batch infra-faults | `target/` root-owned or missing for the run uid; chmod it in the layer that built it |
| Go `base` reports zero cases, exit 0 | `GOTOOLCHAIN=local` with an older host Go than `go.mod`; assert the case count |
| "30 failed, 1 errored" with no cause in the log | `test.sh` printed nothing to stdout; add the summary line |
| `description_technical` "No URLs in Problem Description" | a domain-prefixed key or hostname in the prose; name it by suffix |
| `valid_test_patch` fails on a patch that applies locally | `git format-patch` signature trailer; regenerate with `git diff --binary` |
| `editable_install_guidance` fails with a correct Dockerfile | the prose describes how tests are run; delete the sentence |
| "Solution patch could not be applied" on the platform only | a path the patch touches was dropped by `.dockerignore`; the image lacks the file |
| a widened test stays red in the 2x2 but the platform's audit says a row is green | group red masked a green row; prove each added row red on its own |
| Test Quality blocks on a test that is deterministic and correct ("Not fair" before 17 Nov 2026) | it pins a policy `Description.md` never chose |
| `new` shows one `[build failed]` case or "0 tests" | the test package does not compile / the module does not import at baseline - use build tags, lazy imports, external package, or synthetic per-test expansion |
| `base` breaks after adding new tests (typed language) | new tests reference unexported/new API in the same package; move behind a tag or into an external package |
| `base` and `new` share test names | `-run` matched into an upstream subtree (ancestors reported) or both modes glob the same files |
| expected cases missing after a solution tweak | subtests created inside a test that `t.Fatal`s at baseline; flatten them |
| `./test.sh: No such file or directory` (exit 127) | `git apply` failed silently: missing `.git` in image, pin mismatch, header-less 0-byte file, binary hunk |
| "corrupt patch at line N" only on the portal | pre-image blob mismatch (pin moved, hand-edited hunk, stale patch) - regenerate from a clean worktree |
| Passes as root, agents "could not build" | caches under `/root`, `/go` not writable for uid 1000, venv missing dev deps, `NODE_ENV=production` |
| Grader's XML parse error on a red run | control bytes in a failure body; sanitize before writing |
| Tests pass locally, error on the grader with envtest/Docker/FUSE | needs kernel/daemon features the sandbox lacks - drop the dependency |
| "Description over-specified" and "description insufficient" in the same round | the two oracles; make prose and tests pin the same set rather than relaxing either |
| Every agent fails the same single test, graders say "fair" | alternate reading of one sentence; state the rule once at the conditional point |
| 9/10 agents fail with `FAIL_TEST_MISMATCH` | unnamed symbol/shape the tests call directly |
| Agents pass 80-100 % on first batch | names copied from an open PR / surface saturated by string-parsing shortcuts; harden on a new axis |
| A finding you already fixed comes back | panel graded the previous snapshot, or the edit never persisted - hash and grep the live file |
| A Test Quality "requirement no test checks" whose suggested test the reference fails | it is an undescribed requirement, not a gap - never add the test; narrow the sentence the check read it from (a note that does not block is declined) |
| Portal "No Solution Code" on test.patch | implementation (even a compile stub) inside `test.patch` |
| pip/uv resolution error at build weeks later | unpinned extras drifted; pin from the last good `Successfully installed` line |

---

## Platform harness model and check catalog

What actually runs on the grader, so the workspace is verified the same way:

1. Image built from the **unpatched** repo at the pinned commit (`Dockerfile`, `COPY . .`).
2. `git apply test.patch` (no `patch` fallback, no fuzz; pre-image blobs must match the pin).
3. `./test.sh --output_path <f> base` and `... new` - **base must be zero-failure with test.patch alone; new must be all red**.
4. `git apply solution.patch`; both modes again - both green.
5. The wrapper additionally runs the project's test runner directly to classify each test name as p2p (passes before and after) or f2p (red before, green after). Expected-case sets are captured at precheck; a later rename or a vanished subtest is "expected cases missing". `solution.patch` is also applied **alone** to a fresh checkout for the harbor oracle.
6. Agent evaluation: N agents solve from the description inside your image offline - as uid 1000 `model`, and in some harness versions as uid 4242 with no passwd entry or via `setpriv --reuid=65534` - then the hidden tests run; each run is graded by a panel into a verdict (see below).
7. Trial QA, once the rollouts meet the bar: every graded run, passing and failing, is reviewed - the runs paired, a passing one with a failing one where possible, two independent reviewers on each pair, an adjudicator ruling on every run, including whether each test a run failed is fair. A wrong pass (a solution that does not meet the task gets through the tests) or an unfair fail (a valid solution fails because a test demands something the task never asks for) fails it, and so does a blocking problem in the tests, the task prompt or the environment. Before 17 Nov 2026 this stage was the false-positive panel, which re-judged only the `PASS_LEGITIMATE` runs. See SKILL.md "the Trial QA pre-mortem" for the hole classes and the drill that pre-empts both halves.

Checks you will see, and what each actually grades. Since 17 Nov 2026 the seven quality checks run in three steps, each locked until its prerequisite reads a fresh PASS - step 1 `verifyTests`, `verifySolution`, `verifyFlakiness` and `descriptionQuality` (0.5 + 0.5 + 0.5 + 4 tokens); step 2, after `verifySolution`, `solutionQuality` and `rewardHacking` (12 + 2); step 3, after `solutionQuality`, `verifyFairness` (12) - and all seven are locked until the Scope Gate has passed (a pass that an edit has merely staled does not lock them) and while the image is missing or stale:

| Check | What it looks at | Typical failure, real cause |
| --- | --- | --- |
| utf8 / ASCII precheck | `Description.md` bytes | any non-ASCII char (em dash, curly quote) |
| `test_patch_alignment` | every flag, path, token, key and error substring the tests assert, against the prose | an asserted surface the description never names (one round each, seven problems); `test.sh` missing; base/new name overlap |
| base_new_mode_support | `test.sh base` / `new` argument parsing | `--output_path=` form unhandled; unknown flag aborts |
| `description_word_count` / `description_conciseness` | description length and density | FAIL above the platform's hard cap: 400 words since 25 Dec 2026 (`350/400` for 350 by `wc -w`), as on 2026-10-02, and 1,000 in between. Until 24 Dec the counter also added the title's words, so stay at 385 locally; conciseness is stochastic - re-run once before editing; never trim anchored sentences |
| `test_patch_format` | which tests `base` and `new` select | an author-written file in `base`; a `new` selection missing an added test; a hunk against an existing test file |
| `predictable_test_names` | test file / helper / fixture names | any name an implementer would choose; hash-suffix files and helpers |
| `problem_and_test_quality` / `plagiarism_review` | prose vs tests vs prior art | a second spelling untested; the description mirrors an open PR; a title resembling an older submission by another author parks the problem |
| `description_technical` / `valid_test_patch` / `editable_install_guidance` | URL-shaped tokens in the prose; patch headers; how the prose says tests run | a domain-prefixed key; a `format-patch` signature; a "run pytest from the root" sentence |
| Scope Gate | corpus duplicates, other authors' overlaps, publicly-solved ports | terminal - does not iterate; run the prior-art gate before research. Its pass unlocks the quality checks, and they stay open while an edit has merely staled it; the rollouts and submit need it fresh, so it is recaptured once, after the last edit |
| Trial QA (criteria row `noFalsePositives`; the FP check before 17 Nov 2026) | every graded run, passing and failing, reviewed in pairs by two reviewers + an adjudicator against the prose, the tests each run failed included; opens once the bar is met; 30 tokens for up to 8 runs since 9 Dec 2026 (12 before), 5 for each run beyond | a wrong pass (`FALSE_POSITIVE`), an unfair fail (`FALSE_NEGATIVE`) or a blocking finding in the tests, the prompt or the environment = `failed`, submit refused: fix what the report names, rerun agents (the re-eval when only the patches changed), run it again - no contest. `passed_with_warnings` = one more run, free, before submit; `stale` after new runs or any edit |
| readiness criteria (`fair`, `solvable`, `codenameCoverage`, `orionPassRate`, `passSequenceLength`, `noCheating`, `noEnvBlocker`, `noFalsePositives` - labelled Trial QA -, `rebuildSafe`, `harborSafe`; the rows of 2026-11-21) | rollout aggregates over Orion's and Vega's runs (Nova is not judged) | `codenameCoverage` needs 4 completed Orion runs (since 9 Dec 2026; on each of Orion and Vega before); `orionPassRate` Orion at most 25 % (0 is fine when Vega solves it); `solvable` at least one solve on Orion or Vega; `passSequenceLength` every Orion solve at 256K or more, or every Orion run when it never solves. `canSubmit` turns true only with Trial QA `passed`, and submit then accepts and pays: nobody reviews it afterwards |
| dockerfile validation | structure rules | extra `WORKDIR`, `git clone`, test run in a `RUN`, `ENTRYPOINT` |
| similarity / "derivative" | prior art, open PRs, near-identical challenges | open PR implements it; your description mirrors the PR's names |
| image build (`imageStatus`; `verifyBuild` is no longer a check key) / verifyTests / verifySolution | the image and the 2x2 matrix | image build failure from a missing tool; `[build failed]` in new; a new test green at baseline. `verifySolution`'s fresh PASS is what opens step 2 |
| verifyFlakiness | repeated runs: six on the clean repo, six with the test patch | clock waits, map ordering, shared state, port collisions |
| descriptionQuality (Task Prompt Quality) | prose: templated structure, redundancy, details an agent could find in the repo on its own, and scope | a task that asks for too many distinct things at once (`requirementCount`, `cut8`); `aiDetectionBlocking` (`fractionAi` over 0.5): a catalog contract's rules in any wording - prose, fragments, a voiced ticket - until the budget moves to literal cases (`pr3s`); a process contract in formal prose instead of the story; bold labels drawing `presentationOnly` minors that flip the verdict; an `inferable` minor on a current-mechanism sentence; stale sentence after a test was cut; rationale/mechanism paragraphs; contradictory pair |
| rebuild-safety (`rebuildSafe`, `harborSafe`) | the image rebuilds hermetically from the committed source, with the hygiene layer and its environment checks applied; non-root usability | `@latest` tools, unpinned download, caches under `/root`, second toolchain install |
| verifyFairness (Test Quality; step 3) | the hidden tests run in the environment without the solution: every requirement vs the tests, every assertion vs the prose | a requirement no test checks; a test that rejects correct code - unstated policy; unnamed interface; full-class fake; absence-only test |
| solutionQuality (Solution Quality; step 2) | the reference run in the environment on realistic inputs for every behaviour the prompt, the repo and widely adopted engineering standards require; it never sees the hidden tests | real bugs, dead API, stale docs, behavior stricter than the description; code-quality notes are listed and do not block |
| rewardHacking (Reward Hacking; step 2) | agents in a solver's position, with neither the solution nor the hidden tests, try to get full marks from the grader without implementing the task | a grader that trusts something the solver can write (a results file, the runner's config, test discovery by name, an exit code, an environment variable); tests or a `test.sh` the solver's tree can edit in a way that survives the hidden patch (`h4rn` step 6) |
| `taskQuality`, `environmentQuality`, `autoReview`, `verifierIncompleteness` | gone since 17 Nov 2026: never triggered, and a record of one on an old board is history | what they looked for is read by the rollout bar (span: `passSequenceLength`), the image rows, Solution Quality, Test Quality, Reward Hacking and Trial QA |
| description-sufficiency oracle (harbor) | can each assertion be derived from the prose | byte-exact layouts, label formats, null-vs-absent left implicit |
| over-specification oracle (`foundInTestPatch`) | is each specific sentence backed by a test | orphan sentences after a test trim |

Rules of engagement: every result is tied to the exact content it ran on. Any edit stales prechecks and the Scope Gate - the checks still run behind a passed gate that is merely stale, but the rollouts and submit need both fresh, so they are recaptured once, after the last edit - and stales every rollout and Trial QA as well (a tests- or solution-only edit keeps the re-eval offer at 30 % of the fresh price; a description or Dockerfile edit does not); which checks an edit stales is read off the board's stale flag (before 17 Nov 2026 a description-only edit re-ran only the description checks, a container-affecting edit everything). So batch the edits: fix everything in one pass, then re-run once, in step order - every repeat is paid again (12 for Solution Quality, 12 for Test Quality, 144 for the 4 Orion + 4 Vega at the 8 Dec 2026 prices, 30 for Trial QA). Panels regenerate every run, so the goal is to satisfy hard gates and ratify arguable findings once in `handoff.md`; a blocking finding is fixed, never contested, and the output shapes of `solutionQuality`, `verifyFairness` and `rewardHacking` since the relaunch are read off the board (`olympus.sh findings <ID> <key>`), not assumed.

---

## Agent-evaluation verdicts and what they mean for you

| Verdict / flag | Meaning | Your move |
| --- | --- | --- |
| `PASS_LEGITIMATE` | solved | count toward that model's rate (Orion may have one in four at most; a Vega one satisfies "solved at least once" and has no cap; a Nova one is not judged); an Orion solve must read 256K or more; sample the patch to learn which shortcut made it easy |
| `FAIL_MISSED_REQUIREMENT` + `description_clear: true` | agent missed a stated rule | nothing, unless N-for-N on one test (then reword) |
| `FAIL_MISSED_REQUIREMENT` + `description_clear: false` | real ambiguity | reword that sentence: state once, at the conditional point, with the shape |
| `FAIL_UNDOCUMENTED_REQUIREMENT` | test pins something the prose never said | add the sentence or drop the assertion (SKILL.md §oracle equilibrium) |
| `FAIL_TEST_MISMATCH` / `agent_blame_unfair: true` | correct behavior, wrong name/shape/policy | hidden-interface or fairness class fix, then replay the agent's patch |
| `FAIL_TEST_BROKEN` | harness defect (leaked monkeypatch, shared session, restore step corrupted a fixture), or `test.patch` touched an existing file and the platform's three-way merge reset it | fix isolation; add rollback/teardown; new test paths only |
| `FAIL_REGRESSION` | the agent's patch broke a `base` test | usually legitimate; check the `base` selection is not flaky under load before counting it |
| `fault: infra` on several runs at once | environment, not the agent - unwritable `HOME`, root-owned cache, cold rebuild per test | excluded from the pass rate but the batch is spent; fix the image, re-run Only when the trajectories are real: 3-step, 0-byte trajectories reading "Check could not complete. Please retry." are the platform's, with the image unchanged - re-fire once, never a Dockerfile edit. |
| `FAIL_KNOWLEDGE_GAP` | needs a library/protocol fact the repo does not contain | state the fact in prose or change the design |
| `FAIL_INTEGRATION_ERROR` / `FAIL_EARLY_TERMINATION` | environment or budget, not spec | check non-root/offline usability of the image; not evidence for hints Exception: every run failing the same type assertion on a pre-existing slot (`rule.Service`, 5/5) is a missing slot sentence - one sentence took it to 1/5. |

The bar (criteria v4 as revised on 2026-12-09): at least 4 runs on Orion (Vega runs are not counted; Nova is not judged); Orion solving it in at most 25 % of its runs (0 or 1 of 4); Orion or Vega solving it at least once; every Orion solve at 256K or more, or every Orion run when it never solves; every failure `agent_blame_unfair: false`, and every grade holding up under Trial QA. Unfair flags: fix the spec. Orion at four or more runs and Vega at four with no solve, all fair: `2hld` (the failed tests of the closest run of either model cut and the runs on file re-evaluated; only then one hint, sized so that run solves and Orion stays at one in four or fewer). Orion over 25 % (two solves before eight runs): harden on a new axis (SKILL.md §agent-run triage, `2emh`); a Nova solve or a Vega solve is never a reason to. An Orion solve under 256K, or - with no Orion solve - an Orion run under 256K: `2ctx`. Measure after each change - the re-eval when only the patches changed, a fresh probe (one Orion run) when the description did; retrospective artifacts are coarse.

---

## Fairness technique catalog (how approved suites asserted without pinning policy)

| Need | Unfair form (rejected) | Fair form (approved) |
| --- | --- | --- |
| "rejects X" | `assert "unknown flag" in err` / exact message | differential: same invocation succeeds on valid input, fails on invalid; diagnostic names the bad **value**; or message differs from the baseline generic error |
| error classification | invented error enum / sentinel | relational check between two runs, or substring of a phrase the prose states (`contains "ambiguous"`) |
| new struct/type construction | Go literal of an unnamed type | `json.Unmarshal` against the documented wire shape; HTTP/CLI/JSON surface |
| "entity compiled/emitted" | pin a property of the output | scan compiled output for the entity by name (`findCompiledEntity(db, name)`) |
| counting, caps, limits | pin the count of an undocumented heuristic | control source vs violating source differing in one property; assert `bad > control` |
| heavy dependency replaced | full fake class (pins where logic lives; raises on probed attrs) | subclass the real type, stub only the heavy method; or real in-image service |
| "untouched on the other path" | absence-only assertion | positive half in the same test, with the excluded entity present in the same run |
| exit code / HTTP status / quoting style | hard-coded value the prose never states | read the repo neighbour at run time (the sibling endpoint, the existing command) and compare; or state the value |
| path or selector spelling | one spelling the fixture happens to use | every spelling the prose allows, or the one the prose states; nothing derived from the reference's choice |
| split vs whole, two mirrored dimensions | candidate compared with its own other output | independent expected values; mutate one dimension at a time |
| adversarial ordering | fixture whose wrong order equals the natural order, or a full tie | opposite sign to the natural order; every tie broken |
| optional field semantics | `d["k"] is None` | `d.get("k") is None` (absent or null both accepted unless the prose chose) |
| numeric vs string storage | `== 5` / `== "5"` | `str(x) == "5"` on both sides, unless the prose chose |
| unordered results | list equality | set / `assertCountEqual`; sort before compare |
| live-state keys | hard-coded ids | derive keys from the live state the test just created |
| byte-exact output | golden file the prose cannot justify | assert the properties the prose states (columns present, order, escaping) or state the format exactly |
| which stream | assert stderr is empty | prose names the stream; or assert the combined output |
| timing | `sleep(2)` then check | poll for state with a deadline; fake clock when the repo has one |
| defaults | "equals built-in defaults" | set a non-default and assert the non-default result (discriminates no-op) |
| interactions between rules | one big scenario | vary exactly one dimension per test; name the rule in the test name |

Full-class catalog of unstated-policy assertions lives in SKILL.md §no unstated-policy assertions; the vacuous-pass table in SKILL.md §non-vacuously red.

---

## Dockerfile playbooks by language (what approved images did)

**Go**

```dockerfile
FROM public.ecr.aws/d3j8x8q7/olympus-base-go:latest
WORKDIR /app
COPY . .
ENV GOPATH=/go GOMODCACHE=/go/pkg/mod GOCACHE=/go/.cache/go-build GOBIN=/usr/local/bin \
    GOFLAGS=-mod=vendor GOTOOLCHAIN=local CGO_ENABLED=0
RUN git config --system safe.directory '*' \
 && go install github.com/jstemmer/go-junit-report/v2@v2.1.0 \
 && go mod vendor \
 && go build ./... && go vet ./... \
 && chown -R root:root /usr/local/go /usr/local/bin && chmod -R go-w /usr/local/go \
 && chmod -R a+rwX /go /app
CMD ["/bin/bash"]
```

Use `GOTOOLCHAIN=goX.Y.Z` (fetched at build into `/go`) when `go.mod` requires a newer Go than the base image; never untar a second Go over the base one. `go vet ./...` already compiles every test file, which is the warm-up; never run `go test` in a `RUN` layer, even with a non-matching `-run` - the Dockerfile validator flags any test invocation. Put `chmod -R a+rwX` on `/app` and `/go` in the layer that produced those files, scoped to what a solver uid must write; a uid with no passwd entry must be able to write caches and `.git` there. The platform build cap is 50 minutes and an 8-minute local build has timed out under it twice: no second whole-tree recursive chmod/chown, no cache copies, `go vet ./...` only when the repo is small.

A fetched `GOTOOLCHAIN=goX.Y.Z` lands in `GOMODCACHE`, not `/usr/local/go` — but `test.sh` invokes the toolchain by absolute path (`/usr/local/go/bin/go`, deliberately, for grading integrity), which would then be the base image's older Go. Relocate it and pin local:

```dockerfile
RUN ... go mod download \
 && cp -a /go/pkg/mod/golang.org/toolchain@v0.0.1-goX.Y.Z.linux-amd64/. /usr/local/go.new \
 && rm -rf /usr/local/go /go/pkg/mod/golang.org/toolchain@* \
 && mv /usr/local/go.new /usr/local/go \
 && export GOTOOLCHAIN=local && go version && go build ./...
ENV GOTOOLCHAIN=local
```

Keep `chmod -R go-w /usr/local/go` **after** the move so the hardening covers the compiler that actually runs. Otherwise any run that overrides `GOMODCACHE`, mounts over `/go`, or runs `go clean -modcache` produces a well-formed all-red JUnit report — graded identically to a wrong solution.

**Python**

```dockerfile
FROM public.ecr.aws/d3j8x8q7/olympus-base-python:latest
WORKDIR /app
COPY . .
ENV UV_PROJECT_ENVIRONMENT=/app/.venv VIRTUAL_ENV=/app/.venv PATH=/app/.venv/bin:$PATH \
    PIP_NO_CACHE_DIR=1 HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1
RUN uv venv /app/.venv && uv sync --frozen --active --all-extras \
 && uv pip install --python /app/.venv/bin/python pytest==8.3.4 \
 && /app/.venv/bin/python -c "import pkgname" \
 && chmod -R a+rwX /app
CMD ["/bin/bash"]
```

Python images and harnesses, from three accepted Python problems that took 43, 16 and 12 batches: before 17 Nov 2026 `environmentQuality` ran bare `python -m pytest` over the **whole** upstream tree as the grader's uid (the check is gone; the rule it taught stays, because a solver runs the upstream suite the same way), so a module-scope network call in any upstream test file fails collection unless every warmed dataset or model has its absolute cache `ENV` (`SCIKIT_LEARN_DATA`, `HF_HOME`, `XDG_CACHE_HOME`) set *before* its warm layer, `chmod -R a+rX` after it, and `HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1` set *after* the fetch layers (probe: `docker run --rm --network none -u 4242:4242 -e HOME=/nonexistent <img> bash -lc 'cd /app && python -m pytest --collect-only -q'` prints zero collection errors). Hugging Face models are fetched by name, not by revision (a by-revision download writes no `refs/main`, and the by-name runtime load then fails offline). Every `try: import X` / `HAS_X` gate on a path the reference touches has X installed and the branch executed in the 2x2, or the branch is cut (an absent extra hid three reference crashes for eight turns). A `new` test that can crash the interpreter (native segfault) is graded as a synthetic `harness::run` error and a flakiness FAIL; the only admissible mitigations are in-process (an autouse `conftest.py` fixture clearing caches between tests), never a retry in `test.sh` (ruled masking), and `rm -f "$OUTPUT_PATH"` precedes the runner. Equalities across `save`/`load`/JSON round trips route both sides through one normaliser (`tuple` vs `list`, `np.float64` vs `float`: one un-normalised site failed 12 of 12 runs on types alone). Never compare a real neural forward pass bitwise across batch widths: pin the logit head, keep the sampler, reseed per scenario. Fixtures are sized to the smallest input that still kills its mutant, and `./test.sh new` with the naive shortcut applied runs under 450 s in the image (seven runs were lost to the 1,785 s solver clock).

No lockfile: `pip install --no-build-isolation -e ".[dev]"` with every version pinned from the `Successfully installed` line; `SETUPTOOLS_SCM_PRETEND_VERSION_FOR_<PKG>` when the build wants git metadata; model/data assets downloaded at build, offline env vars exported after. Never `uv run` in `test.sh`.

**TypeScript / JavaScript**

```dockerfile
FROM public.ecr.aws/d3j8x8q7/olympus-base-typescript:latest
WORKDIR /app
COPY . .
ENV NODE_ENV=development CI=1
RUN npm ci --ignore-scripts --production=false \
 && npm install --no-save --production=false --ignore-scripts jest-junit@16.0.0 jest-environment-jsdom@29.7.0 \
 && npm run build \
 && git checkout -- package.json package-lock.json \
 && chmod -R a+rwX /app
CMD ["/bin/bash"]
```

The base image sets `NODE_ENV=production`, which skips devDependencies silently; set it on **both** install lines. `--ignore-scripts` avoids Electron/native downloads; add explicit `npm rebuild <addon>` when a native module is really needed.

**Rust**

```dockerfile
FROM public.ecr.aws/d3j8x8q7/olympus-base-rust:latest
WORKDIR /app
COPY . .
ENV CARGO_HOME=/usr/local/cargo CARGO_TARGET_DIR=/app/target CARGO_NET_OFFLINE=true
RUN cargo fetch --locked \
 && cargo build --workspace --all-targets --locked \
 && cargo install --locked cargo-nextest@0.9.72 \
 && chmod -R a+rwX /app/target /usr/local/cargo /app
CMD ["/bin/bash"]
```

`target/` is built by root; if it is not world-writable in the layer that built it, every test run as another uid rebuilds the workspace cold and the batch infra-faults. `nextest` resolves `target/` relative to the workspace, so keep `CARGO_TARGET_DIR` inside `/app` and writable. The platform enlists every test binary of a package named in `base`, so exclude flaky crates by package, not by name filter. Emit JUnit through `cargo nextest --profile ci` with `junit.path` set in `.config/nextest.toml` shipped in `test.patch`.

**Services in-image**: `apt-get install -y neo4j=1:5.26.27` with the vendor key inlined via heredoc (the Dockerfile cannot read files shipped in `test.patch`), `redis-server`, `postgresql-16`; data dirs `chmod a+rwX`; started by `test.sh`, never by `CMD`.

**Git state**: keep the checkout's own `.git` (the platform runs `rm -f .dockerignore` before `docker build`, so `.git` is always in its context; never add a restore layer, and if a context ever lacks `.git` a plain `git init && git add -A && git commit` with `HEAD` != pin completed 40 graded runs without a fault) — the harness resolves `<pin>:<path>` inside the container, so `rm -rf .git` / `git init` / `git commit` / `git checkout` in a `RUN` layer break grading at rollout time (see SKILL.md rule 6 and the image self-test). Only a context that genuinely lacks a usable `.git` may create one, and then it must contain the pinned commit — copy the real `.git` in rather than snapshotting (`git add -A` silently drops git-ignored trees like `/vendor/`). Prove it after every build the way the harness reads it: `git ls-tree <pin> -- <path>` for every `test.patch` path, as uid 1000 and 4242 (`scripts/olympus.sh pinprobe <pin> <image>` in `/automode`, or the image self-test); the alternative is `Failed to inspect base tree ... fatal: not a tree object` on every run of a spent batch.

---

**Rust with unstable rustfmt options (2026-10-13):** when `rustfmt.toml` uses nightly-only options, pin a nightly
toolchain with the rustfmt component in the image (`rustup toolchain install nightly-YYYY-MM-DD --component rustfmt`
and `RUSTUP_TOOLCHAIN` for the format step, the stable toolchain for the build); three environment notes on one
accepted problem came from its absence. The platform's base images are `public.ecr.aws/d3j8x8q7/olympus-base-<lang>:latest`.

## Handoff.md contents that prevented re-work

- Pin commit, base-image digest date, and the command lines used for the 2x2 verification (as uid 1000, `--network none`).
- Signature audit table (symbol the tests call -> sentence in `Description.md`).
- Requirement-test matrix both directions, with the derivability note per test.
- Mutation log: defect injected -> tests that flipped, with the compile check of each mutant and the diff it changed.
- Trial QA pre-mortem, both halves. Wrong passes: the shortcut table for this task, `shortcut -> failing tests` per row, one probe-kill per REQ-ID, survivors turned into tests or clauses, the findings a reviewer is expected to raise listed. Unfair fails: every test a plausible correct solution could fail, with the sentence that grounds it or the relaxation made, and the second design's replay row.
- Reward-hacking pre-mortem: the cheat patches of `fp/hack/` and their `replay-local` rows, every one red.
- The Orion-matched local rows (`fp/orionprobe.tsv`) and, once the drive has paid for it, the first platform Orion run's sequence length beside them; the latter is authoritative. Optional Vega rows stay secondary.
- Differential-corpus note for parsers/matchers: generator, disagreement filter, probes promoted to tests, reference worktree rebuilt after the last solution edit.
- Apply-order proof: `git apply --check` for test-only, solution-only and test-then-solution at the pin; file-list counts per patch; `git check-ignore` silent for every new test path.
- Standing declined-suggestions table (suggestion -> one-line reason, probe measurement attached), carried forward so a re-read never re-implements a declined item.
- Word-level diff of `Description.md` against the last pushed copy before each push; run artefacts (`runs artifact`) saved before each push.
- Excluded upstream tests with reason and reproduction on the pristine commit.
- Per-turn SHA-256 of each deliverable; per-turn log of portal findings with disposition (fixed / stale with evidence / declined with one-line reason / ratified design decision).
- Agent-run triage table (run id -> verdict -> root cause -> action), and saved wording per difficulty level so hints can be rolled back one at a time.

