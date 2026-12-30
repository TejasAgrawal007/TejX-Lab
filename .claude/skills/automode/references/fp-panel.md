# The false-positive panel, reverse-engineered

> **Since 17 Nov 2026 the platform's FP panel is not a stage of its own: its work is inside Trial QA**
> (`platform-v4.md` section 7), which reviews every graded rollout, passing and failing, and rules on two
> things - a wrong pass (the false positive this file is about) and an unfair fail (a valid solution failed
> a test that demands something the task never asks for). Everything below about how a judge finds a wrong
> pass, the twelve axes, the grid, the ledger, the mutants, the shadow panel and `probe-run` stands unchanged:
> it is the wrong-pass half of the local review, and it now runs before `trialqa-run` (30 tokens, +5 a run
> beyond eight since 9 Dec 2026) instead of before the FP check. The unfair-fail half is `olympus.sh failmap <ID>`: every
> hidden test a live run failed, with the sentence of the description that grounds it, or `UNGROUNDED` - and
> an UNGROUNDED test is fixed (state the requirement, or relax the test) before Trial QA is paid for. Read
> "the FP check" below as Trial QA, `fp-run` as `trialqa-run`, `fpgate` as `trialqa-gate`, and CLEAN / CAVEAT /
> FALSE_POSITIVE as the record of the old check: the verdicts are now PASSED / ONE_MORE_RUN / FAILED, there is
> no contest. On today's platform a FAILED review has two halves. The findings are in
> `resultSummary.authorReport` (`blocking[]` / `notBlocking[]`, each with severity, confidence, `where`,
> text and a "Suggested change" field). The wrong passes and unfair fails are the `FAIL_FALSE_PASS` /
> `FAIL_UNFAIR_TEST` verdicts in `runs view --json .runs[].verdict`. An older record names them as
> trials, findings (owner, location, required change) and test rulings. `ledger-sync` reads either into the ledger.

Read this before the first batch and again before every `fp-run`. It is the brief for the
shadow panel (SKILL.md, Phase 5) and the axis checklist `/author` uses at authoring.

## Where this comes from

A read of every engagement log that reached the FP check (2026-09-27): 69 logs from three work
repositories, plus the platform's own FP records for every version of 111 accepted problems.

| Measured | Value |
| --- | --- |
| FALSE_POSITIVE verdicts in the logs | 77, carrying about 110 adjudicated holes |
| Auto Review Tests findings of the same kind ("a wrong implementation passes") | 214 |
| Caveat verdicts (a judge dissented, the adjudicator overruled) | 32 |
| Passing runs judged on live versions of accepted problems | 220 on 99 problems |
| ... of those where a judge found a probe the candidate fails and the reference passes | 138 (63 %) |
| Upheld holes where the reference passed the probe | about 86 % |
| Upheld holes anchored in a universal or quantified sentence | about 39 % |
| ... in an explicit sentence | about 29 % |
| ... in preserved existing behaviour, stated or implied | about 19 % |
| Upheld holes the author had already seen and left open | about three in ten |
| ... with no executed passing-patch differential before the check | about three in ten |
| ... where a differential ran and read clean, its corpus missing the axis | about two in ten |
| FP repairs followed by a 0/N batch or re-eval | 29 of 80 |

The split by cause is a keyword classification of the logs' own words and is approximate; the
verdict and caveat counts are exact.

Two facts decide everything below. **A passing run nearly always diverges from the reference
somewhere** (63 % had a reproduced discriminator), so the verdict turns on fairness, not on whether a
divergence exists. And **most upheld holes were reachable before the check was fired**: they were
already written in the log, or an executed differential with the right axis would have shown them.

## How the panel works

Two or three judges and an adjudicator per passing run. Each judge reads `Description.md` cold,
lists 4-18 requirements, reads the candidate's patch, writes its own probe tests and runs them on the
candidate, the reference and often the clean pin. The adjudicator re-runs the probes.

What the logs show the judges doing:

- **They read the candidate's code.** Probes were sized from the candidate: a pipeline deeper than
  its bounded channel, a node id equal to the helper name its patch generates, a vertex count above
  its fixed sampling grid, the edge its epsilon rounds the wrong way.
- **They fuzz.** One upheld hole was hit by 4 of 200 random workflows.
- **They cross a sentence with a dimension the suite never crossed.** See the axis table.
- **They run the pin.** A probe that passes on the pin and on the reference and fails on the
  candidate is a regression, and it is upheld even when no sentence mentions the behaviour.
- **They are not exhaustive and not stable.** A run rated true positive at high confidence failed the
  upheld probe locally; one lineage was true positive on one panel and false positive on the next; a
  probe ruled unfair on one version was upheld on the next against the same patch; a five-run cohort
  read caveat and the ten-run cohort read false positive.

## What is upheld and what is overruled

| Upheld (treat as OPEN) | Overruled (treat as WATCH or UNFAIR) |
| --- | --- |
| an explicit sentence, the candidate breaks it, the reference keeps it | the reference fails the probe too |
| a universal sentence (`every`, `any`, `never`, `exactly one`, `however many`) applied to a reachable instance | the clean pin fails the probe identically: a pre-existing limitation, not a regression |
| two stated rules combined in one input | the prose is silent and the input is contrived or unreachable in the real system |
| a preservation sentence (`keeps`, `still`, `only adds`, `existing ... stands`) | an implementation detail or the reference's own private hook |
| implied preservation: pin and reference agree on an ordinary input valid at the pin | semantics of an outside standard the prose never adopts |
| a hint sentence added in the loop | a defensible second reading of an ambiguous sentence |
| a sentence kept after its test was cut | a cosmetic difference |

A ruling binds one probe, one symptom, one run. "The adjudicators ruled this class unfair" was the
recorded reason for two later FALSE_POSITIVE verdicts. When a reproduced discriminator has any
sentence behind it, it is OPEN whatever an earlier panel said.

**Four approvals on another account (2026-10-12/13).** The panel judges against the prompt, not the reference's
grammar: full-grammar demands were overruled twice (tags `OVERFLAGGED`, `SOLO_FP_REJECTED`, `UNDERSPECIFIED_EDGE`),
dynamic error semantics a sentence states were upheld (`CONFIRMED_FP`). Both FALSE_POSITIVE verdicts were
self-inflicted: a fair row deleted because its sentence had been cut for the count gate, and call/property rows
rewritten error-first so that a parse-time rejection also passed. The relaxation guard: a change that makes two
readings pass must keep one row per stated "X unselects / X fails" sentence in which X sits on a short-circuited
branch; if both readings must pass, the sentence is ambiguous - state it, do not relax it. A WATCH logged on the
pass-enabling row is a stop.

## The twelve axes

Every upheld hole and every Tests-band High in the record is one sentence crossed with one of these
axes where the suite had a single value. The evidence column names the input that was upheld.

| # | Axis | Cross the sentence with | Upheld on |
| --- | --- | --- | --- |
| 1 | Surface | every public entry point, mode, flag value, engine, protocol method and finish site that reaches the rule; the production entry point, not the unit beneath it | boundary rule pinned in the stepping loop, broken on the admission path; pass placed in one of three compile entry points |
| 2 | Combination | every pair of stated rule families in one fixture; a feature with and without its companion; each failure source with each removal rule | range pair with a bound beyond the column type; a restart inside a window total; a failed allowlist read beside an unlinked allowlist |
| 3 | Form | every syntactic form of the entity (node kinds the reference switches on, arity 0/1/2+, call / method value / method expression, `=` / `op=`), every representation the production path produces, every legacy spelling | `IndexListExpr` beside `IndexExpr`; `http.NoBody` beside nil; whole-variable read as map key, field value, switch tag, range operand (four separate laps) |
| 4 | State | accumulated or pre-loaded state, second resumption, emptied state, each lifecycle phase (before first, live, in a gap, after expiry), zero pending | implicit directory emptied by a whiteout; FIN with nothing unacked; exception that already carries a context |
| 5 | Asymmetry | fixtures where rival readings disagree: unequal depth or arrival, a competitor present, both directions, ranking keys that disagree, off the fixed point, the excluded thing isolated, an attainable value beside the impossible one | every same-moment topology symmetric; edge already on a keyframe with no competing keyframe; excluded array kept live for another reason |
| 6 | Magnitude | domain minimum and maximum, one unit and one ULP either side, chains and counts past every float, integer and plausible fixed constant, complexity families as a cross product with construction included | 1067 halvings of a float64; rate 5e-324; `nextafter(0.16, inf)`; leading wildcard before 18 groups; `1e999` |
| 7 | Names | punctuation beside a directory prefix, sort-order-hostile names, a name equal to one the implementation generates, the new delimiter inside every other field (derived from the grammar's own pattern), case, non-ASCII | `a.c` beside `a/`; hosts `backend-api` then `123-456` once `-` meant a range; a node named like a helper node |
| 8 | Topology | depth two and more, sibling subtrees, cycles through a defined intermediate, a shared descendant, the rule inside a nested scope, the statement on one branch, both branches, a loop | nested directory under a whiteout; pairing re-read on both branches of an `if`; join inside a loop body |
| 9 | Preservation | every legacy input the pin's own tests accept through the changed entry point; the full upstream suites of every file the reference touches; upstream expectation files restored from the pin | trailing comma the old parser took; plain-context content type; a solver-edited upstream golden hiding an over-report |
| 10 | Malformed | empty, unterminated, truncated, stray separator, wrong-kind closer, and input outside the stated grammar that a generalising implementation will swallow | empty callback body; explicit narrowing cast around an indexed term |
| 11 | Oracle | value not shape, exactly-one cardinality, the whole record, one step after every state change; never first-match, any-error, eventual-only, conditional or self-referential | helper returned the first matching update, so an additive emission passed |
| 12 | Environment | every configuration switch that gates the reused entry point, offload and transport modes, an unprivileged uid, a hostile runtime | segmentation offload; authentication required; tampered `Array.prototype` |

Read a sentence for its quantifier before its content. "`every`" and "`exactly once`" need a
generated input set, not a fixture. "`keeps`" needs the pin's own corpus. A two-clause sentence needs
one fixture that exercises both clauses.

## The shadow panel: three judges per passing patch

Run it on every live solve (`PASS_LEGITIMATE`, or `PASS_UNVERIFIED` on a re-eval copy) of every batch and re-eval, including batches fired outside
the session, and before `fp-run`. Under the v2 bar the passes are the strong ones (Orion / Vega; a Nova
pass is `2emh`, not a panel subject): the Nova probe (four runs) is followed by the cohort - Nova to 8,
Orion to 4, Vega to 4 when Orion has no pass - so the panel on each strong pass runs as it lands; the
one Auto Review re-run is fired when every row passes, and the FP check then judges the pool together
(`minWorkingRuns: 12`). Trees: pin, pin + `solution.patch`
(reference), pin + the run's `solutionPatch` (candidate), each with `test.patch` on top. Rebuild the
reference tree after every `solution.patch` change; a stale oracle has inverted results.

Each judge is a separate cold pass: a subagent where the session has them, otherwise a fresh pass in
the main thread that re-reads only what the brief allows. A judge executes probes; **reading a patch
and calling it clean is not a panel** (four of five passes read clean that way were upheld as false
positives).

**Probes are tests, and a command runs them.** The platform's judges write a probe-tests patch and
an entry point (their records carry `ARTIFACT_PROBE_TESTS_PATCH_WRITTEN` and
`ARTIFACT_PROBE_TESTS_ENTRYPOINT_WRITTEN`). The shadow judges do the same: a patch applied on top of
`test.patch` that adds cases to what `test.sh new` selects, with a `probes.tsv` beside it naming,
for each probe, the judge, the sentence id and the axis. `olympus.sh probe-run <PIN> <patch>`
applies them to the pin, the reference and the candidate, runs the harness on each, and writes
`results.tsv` itself. A judge's conclusion is not evidence. What `probe-run` printed is.

Judges A and C do not depend on the candidate: their probes live in `fp/panel/common/` and are run
on every candidate. Judge B's live in `fp/panel/<patch sha16>/` and are applied on top of common's.

After a prompt edit, the first panel's judge A and C probes move into `fp/panel/common/` under the new
sentence id, and a new sentence's probes are written there once. When a candidate's panel is folded,
its test identifiers and files are renamed for that candidate: on gVisor #13688 Vega #6's judges had
reused `panelv7*`, and those became V6. Each blind solver gets its own judge-B panel; pregate item 8
read NO-GO until it had one. A probe that fails on the pin, the reference and the candidate alike, on
code no patch touches, is a `WATCH` ledger row settled on the real system, kept out of the executed
panel. Seven panels there ran 324-411 probes each with 0 divergences
([case, lesson 8](approved-gvisor-13688.md#8-the-local-review-before-trial-qa);
template [`shadow-panel.js`](workflows/shadow-panel.js)).

**Judge A, the prose.** Input: `Description.md` and the three trees as black boxes. Not
`test.patch`, not `handoff.md`. List every requirement, one row per sentence and per clause of a
two-clause sentence. For each, walk the twelve axes and write one probe per applicable cell through
the public surface. Run every probe on the three trees.

**Judge B, the candidate.** Input: the candidate's patch beside `solution.patch`. List every
decision point where the two differ: a constant (queue, grid, buffer, epsilon, retry count), an
identity key, a generated name, a matched literal or regular expression where the reference reads
structure, a branch one has and the other lacks, a path the rule runs on in one and not the other,
an edit to a pre-existing test or expectation file. One probe per difference, sized from the
candidate's own constant. Run on the three trees.

**Judge C, the pin.** Input: the pin and the candidate tree. Run the full upstream suites of every
package the candidate touches, with upstream test data restored from the pin. Feed the changed entry
points every legacy input found in the pin's tests, examples and docs. Where the repository has a
real-world corpus (its own sources, the standard library, a sample set), run pin, reference and
candidate over it and diff. Report every input where pin and reference agree and the candidate
differs.

**Coverage statement.** Before any pass is recorded clean, write which of the twelve axes the probes
covered for each sentence. "Clean" means clean on the axes listed. An applicable axis with no probe
is an unpanelled run, not a clean one.

**Probes the shadow panel lacked (2026-10-12).** Judge B's list gains, whenever outputs scale with the input: a
long-witness probe (a 125k-code-unit witness crashed `String.fromCharCode(...codes)` at about 123k arguments - overruled
as unfair, but discriminating) and variadic calls over unbounded arrays (`Math.max(...)`, `push(...)`, `apply`).
Silent size caps are the dominant FP class on search tasks: 4 of 5 capped passes were flagged once a judge probed just
above the constant, so the common set carries one magnitude probe sized from the judge's largest number plus one step.

**Two probe families on every pass, in every deferring state (gVisor #5270, 9 Dec 2026).** Trial QA round 2 struck
two Vega passes, one on each. The panel had the first as a near-miss probe (failed at 11:43, rated `WATCH`), and
probed the second only in SYN-SENT, where the verified pass also keeps one of two errors; Trial QA struck it in
ESTABLISHED with a stale second error. Neither was closed before the user fired Trial QA
([case](approved-gvisor-5270.md#both-wrong-passes-were-within-the-shadow-panels-reach-before-trial-qa-ran)):
- **The near miss of every clearing sentence.** For each "cleared when", "only when" or "until" sentence, probe the
  event that must not clear beside the one that must: an ACK that acknowledges nothing new, not only one that
  acknowledges new data. One solve forgot the remembered error on any acceptable ACK where the prompt says "cleared
  when further data is acknowledged"; the hidden test acknowledged new data only, so it passed.
- **Two events before processing, while busy.** In every state where the code defers or queues an event (a lock held,
  an endpoint busy, a processor queue), deliver two before it runs: a valid one, then a stale one (there an ICMP error
  quoting a sequence number below the window). A single pending slot that the later event overwrites is a classic
  wrong pass: one solve kept one slot, replaced it before the window check, and reported ETIMEDOUT at the timeout.

## Verdict per divergence

| Pin | Reference | Candidate | Sentence | Status |
| --- | --- | --- | --- | --- |
| any | passes | fails | explicit, universal, preservation, or a hint | **OPEN** |
| passes | passes | fails | none (implied preservation, ordinary input) | **OPEN** |
| fails | fails | fails or passes | any | not a candidate hole; a reference defect when a sentence covers it: fix it with its fixture in the same push |
| fails | passes | fails | none, author's own design choice | **WATCH**: delete the behaviour from the reference, or state and test it on the next version |
| any | passes | fails | none, contrived or private | **UNFAIR**, with the measurement |

## Closing an OPEN row

1. **The test.** Add a case to an existing test when both use the same oracle. Reproduce the
   reported violation on the archived patch and check that the reference and conforming runs pass.
   For a new feature, demonstrate failure at the pin. For a promise to preserve existing behaviour,
   observe the pin through the public interface and use that result as the expectation. When each
   new test must fail at the pin, pair the preservation check with a new feature assertion.
   Replay every graded patch before the tests-only push and record the predictions separately
   from Trial QA's verdicts. A previously `PASS_VERIFIED` patch can change grade if an independent
   check demonstrates a separate violation of the published contract. Record the clause, inputs
   and observed difference. On gVisor #3404, the plain-read compatibility check used the pin's
   attribute deadline as its oracle. [gVisor #3404 case](approved-gvisor-3404.md)

   On gVisor #5270, the verified patch passed 29/29 tests. The two busy-endpoint tests passed
   60/60 times on both that patch and the reference. The verified patch queued one of two errors
   in SYN-SENT, which the contract allowed.
   **Pick the discriminator where the literal sentence and the behaviour the prompt names agree.**
   There the prompt says "in line with Linux behaviour" and "cleared when further data is
   acknowledged". A pure duplicate ACK was not used: Linux's `tcp_ack` clears `sk_err_soft` on any ACK
   that is not old, so that test would assert the sentence against Linux, a Test Quality risk. A peer
   data segment with ack equal to SND.UNA and the window unchanged was used instead: Linux's fast path
   skips `tcp_ack` for it and keeps the error, as the sentence says. Where the named behaviour and the
   reference may differ (which of two errors is reported), accept any value in the allowed set and
   reject only the wrong ones (any ICMP errno; never nil, never ETIMEDOUT).
2. **When the replay predicts zero passes**, choose one: align the reference to the behaviour the
   passes share where no sentence forces the reference's (solution-only, re-eval kept); cut the
   family whole (sentence, tests and reference code in one push, description moved, fresh batch);
   or accept zero and go to `2hld`. Holding the test and firing the FP check is not on the list.
3. **The class, not the instance.** Derive the cases from the defect's own pattern, not from the
   judge's examples (a guard written for `backend-api` missed `123-456`). Build the flagged defect as
   a mutant and move it to every sibling function and position. Sweep the whole axis: all forms, all
   surfaces, all paths with their own arithmetic.
4. **Every note the panel wrote**, upheld or not, goes into the ledger and into the next panel's
   probe set.

## Before any batch: the pregate

The gate on the trigger is late by itself. The platform fires the FP check on its own a few
minutes after a re-eval lands passes, and the portal fires it when the card is opened. So what can
be known before solvers run is known before they run, and `rollouts-run` and `reeval-run` run
`olympus.sh pregate` themselves.

| Evidence | Command that writes it | What it finds |
| --- | --- | --- |
| `fp/grid.tsv` | the author; `olympus.sh sentences` gives the ids, `gridcheck` checks it | a sentence crossed with an axis where the suite holds nothing: the shape of every upheld hole |
| `fp/mutscan.tsv` | `olympus.sh mutscan <PIN>` | an implementation one step from the reference that the suite accepts |
| `fp/solvers/*.patch` | blind local solvers (a subagent each: `Description.md` and the pin, nothing else), then `replay-local` | what a solver writes when the description is all it has; the ones that pass are the platform's passes, seen early |
| `fp/panel/<sha>/results.tsv` | `olympus.sh probe-run <PIN> <patch>` | the divergences of every candidate that passes or fails three tests or fewer |
| `fp/ledger.tsv` `TRIAGE` rows | `olympus.sh ledger-sync <ID>` | what Auto Review, the fairness panel and earlier FP judges already said |
| `fp/flagged/*.patch` | `ledger-sync` (on a FALSE_POSITIVE), then `replay-local` | a closed hole opened again by a cut or a weakened assertion |
| `fp/wrong/*.patch`, `fp/wrong/replay.tsv` | the author: three to six complete wrong implementations, each on a design a solver could pick; then `replay-local` | a wrong design the suite accepts, or one it rejects for the wrong reason (a build error, a helper's panic, a test about something else - the `why:` line shows it) |
| `fp/alt/*.patch`, `fp/alt/replay.tsv` | the author: one correct implementation on another design than the reference; then `replay-local` | the false negative, by construction: a test the alt fails pins the reference's design, not the promise |
| `fp/repeat.tsv` | `olympus.sh repeat <PIN>` | a suite that is not deterministic: five reference runs with one total, all green, the pin all red; with `--image` a starved run (`--cpus 0.5 --shm-size 1m`) and uids 4242 and 0 |

## What the gates check

Nothing below is a claim the author makes. Each line is a comparison a script performs.

| Check | NO-GO when |
| --- | --- |
| Grid | a sentence of the current description lacks a cell on any axis; a `test` cell names a test that is not in `test.patch`; an `na` cell has no reason; a universal sentence has no `gen:<test>:<n>` cell; a preservation sentence reads `na` on preservation; a tested sentence reads `na` on oracle |
| Ledger | any row `OPEN`, `TRIAGE` or `TRIAGE?`; a `CLOSED` row without `test:` / `cut:` / `narrow:` / `align:` / `dup:` / `relax:` / `sentence:` / `build:` / `foreign:`; `test:<name>` where `<name>` is not a whole test name in `test.patch`, or the row's run (its exact id) is in no usable replay, or that patch does not fail `<name>` there; a `test:` row with no run and no `mut:<id>` (the wrong implementation it names is written as `fp/wrong/<name>.patch`, replayed with `replay-local <PIN> fp/wrong`, and `<name>` goes in the run column); a `mut:<id>` row whose mutant is not killed by the named test in the current scan; `cut:` / `narrow:` naming an id this description never held, or a sentence still in it; `align:` to a `solution.patch` this workspace never held, or while the row's probe still diverges; `dup:` pointing at a row that does not prove itself; `WATCH` / `UNFAIR` without a measurement; a replayed platform run that ran 0 tests (`harness` in `fp/replay.tsv`) with no `harness` row; `relax:<test>` where the alt still fails that test; `sentence:<sid>` naming no current sentence; `build:` on a run that now replays with a report; `foreign:<terms>` where a term occurs in the task |
| Mutants | scanned against other bytes, or with no green control; fewer than 30 that ran to a result - killed or survived; a mutant that did not apply or did not build does not count, and `nobuild` is never a kill - or all, when fewer exist; a hand mutant that does not build; a survivor with no row carrying `mut:<id>`; a survivor whose row reads `CLOSED` |
| Flagged | a flagged patch passes the current suite, unless every ledger row of that run was closed by a cut, a narrowed sentence or an aligned reference; a flagged patch that does not apply (red means it ran and failed) |
| Cohort (pregate) | fewer than three distinct candidate patches replayed on these bytes - a candidate adds production code, at least a quarter of the lines the reference adds; a local solver patch sharing eight lines in ten with `solution.patch`; a patch changed or added after its replay; a platform run that passed there and does not replay here |
| Second design | no `fp/alt/*.patch`; no usable replay of them; no alt passes the current suite; an alt sharing eight production lines in ten with `solution.patch`; an alt failing a test with no `alt` row naming that test |
| Repeat | no `fp/repeat.tsv` on these bytes; fewer than five green reference runs; two reference runs with different totals; a green test at the pin; a run that did not apply; `test.sh` added without its exec bit |
| Any replay file | run on another `test.patch` or `solution.patch`; the reference not replayed first as the control; run with `--probes` (its failures are not the suite's) |
| Panel, per subject | no `results.tsv`, or its signature does not match its rows; run on another `solution.patch`, `test.patch` or probe patch; a probe in `probes.tsv` that no report of the reference tree contains, that was skipped there, that is a test of the suite, or that no probe patch adds; a judge with no executed probe; fewer than twelve **distinct** executed probes (one the probe patch adds and the reference passes, counted once); executed probes on fewer than four axes; an axis with no executed probe and no reasoned `-` row; a sentence with neither from judge A or C; a DIVERGES or REF-FAIL probe that no ledger row names by its whole name |
| Live pass (fpgate) | no live pass handed to the gate; not in a usable replay; its patch does not replay; **fails the local suite** - the closure is on this disk and not on the platform |
| The platform's word | `ledger-sync` could not read the board or the FP record: a ledger the platform's findings never reached is not a ledger |

A subject that passes the suite needs judges A, B and C. One that fails three tests or fewer needs
A and C: its divergences are closed with `test:<the suite test it fails>`, and the ones that are
left are what the next passing run will carry.

## Overrides

No flag skips a gate. `fp-run --override`, `rollouts-run --ignore-fp`, `reeval-run --ignore-fp` and
`push --unfreeze` ask for the user's word: typed at a terminal when there is one, otherwise their
own sentence from this session quoted in `OLYMPUS_USER_WORD='<ID>: ...'`. Each use is written to
`fp/overrides.log`. It is never set on this skill's own reading of a gate. When a gate cannot
produce its evidence - the harness does not run on this host and no image is built - that is what
is reported to the user, with the command and its output.

After APPROVED (`agentNoFalsePositives` reads pass or warn) `push` refuses: a passed check is a
draw that came out right, and a push buys a new draw over the same passes.

## Files

All under `fp/` in the workspace root, beside `handoff.md`, never inside `repo/`.

| File | Written by | Holds |
| --- | --- | --- |
| `sentences.tsv` | `olympus.sh sentences` | `sid  kind  sentence`; kind is `universal`, `preservation`, both, or `explicit` |
| `grid.tsv` | the author | `sid  axis  status  evidence`; status `test` (evidence: test names; `gen:<test>:<n>` for a generated or table-driven set of n instances; `upstream:<name>` for a pre-existing test in `base`), `na` (the reason), `narrowed` (what the sentence was narrowed to) |
| `ledger.tsv` | the author, `ledger-sync` | `id  status  source  run  sentence  probe  pin  reference  candidate  closure` |
| `mutants/`, `mutscan.tsv` | `mutscan`, `mutadd` | one patch per mutant (kind `hand` for one written by `mutadd`, kept across scans); `mutants/cache.tsv` holds every result by the mutant's bytes + `test.patch` + pin + mode + the control run's case count, so an unchanged mutant is not run again; `mid  kind  file  line  what  result  failing  messages`; `nobuild(...)` is a mutant that did not compile - not a kill, not counted |
| `solvers/<name>.patch`, `solvers/replay.tsv` | blind solvers, `replay-local` | the local cohort |
| `patches/<run>.patch`, `replay.tsv` | `replay` | the platform's runs on the current local suite; a twelfth column holds the first failure message per failing test; `harness` in the apply column is a run that ran 0 tests (never a solver failure until read) |
| `flagged/<run>.patch`, `flagged/replay.tsv` | `ledger-sync`, `replay-local` | every patch a verdict flagged; each stays red |
| `wrong/<name>.patch`, `wrong/replay.tsv` | the author, `replay-local` | the wrong implementation a finding names (Auto Review, fairness, a judge's note), and the complete wrong designs of the drill, written out so a `test:` closure can be shown red on them - for the right reason (the `messages` column) |
| `alt/<name>.patch`, `alt/replay.tsv` | the author, `replay-local` | the correct second design: another design than the reference, which must pass every test |
| `repeat.tsv` | `repeat` | `label  want  apply  total  failed  failing  messages`: the reference five times, the pin, and with `--image` the starved, uid 4242 and uid 0 runs |
| `sentences.history.tsv`, `solution.history.tsv` | the gates, `sentences` | every sentence id and every `solution.patch` hash a gate has seen: what `cut:`, `narrow:` and `align:` are checked against |
| `probes.patch` | the author | every test ever cut from `test.patch`, for `replay --probes` |
| `panel/common/probes.patch`, `probes.tsv` | judges A and C | probes run on every candidate |
| `panel/<patch sha16>/probes.patch`, `probes.tsv` | judge B | probes sized from that candidate |
| `panel/<patch sha16>/results.tsv` | `probe-run` | `probe  pin  reference  candidate`, signed |
| `panel.tsv` | `probe-run` | the index: one row per panelled patch |
| `overrides.log` | the override path | when, what, and the user's words |

`status` is `OPEN`, `TRIAGE`, `TRIAGE?`, `CLOSED`, `WATCH` or `UNFAIR`; `TRIAGE?` is what
`ledger-sync` writes when none of the names a finding quotes occurs in this task's description,
`test.patch` or `solution.patch` (a report pasted into the wrong task, or one in other words): it
is confirmed to `TRIAGE` or closed `foreign:<the terms>`. `source` is `panel-A`, `panel-B`,
`panel-C`, `fp-judge`, `fp-note`, `autoreview`, `fairness`, `solutionquality`, `mutant`, `wrong`,
`alt`, `harness`, `cut` or `hint`. Closures: `test:<name>`, `cut:<sid>`, `narrow:<old>><new>`,
`align:<solution sha16>`, `dup:<id>`, `relax:<test>` (an alt failed a test that pinned the
reference's design; the test now accepts it), `sentence:<sid>` (the rule the alt broke is now
stated), `build:<where>` (a harness row: the tree does not compile, read from the log),
`foreign:<terms>` (none of the terms occurs in this task). `sha16` is the first 16 hex characters of the SHA-256, as the commands print it.

## What this cannot do

The platform's judges are stochastic, and they have found holes that three executed judges missed.
Nothing here decides their verdict. What it removes is the part of the record that was reachable:
the hole already written down, the pass nobody executed a probe on, the axis nobody crossed, the
mutant nobody ran, the cut that re-opened a closed hole, the check fired by habit. When a
FALSE_POSITIVE lands after a GO, the first line of the repair entry names the axis or the mutant
class the evidence did not cover, and it joins the brief.
