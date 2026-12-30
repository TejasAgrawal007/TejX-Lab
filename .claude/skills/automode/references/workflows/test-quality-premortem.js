export const meta = {
  name: 'test-quality-premortem',
  description: 'Keeper-aware Test Quality pre-mortem: lens finders hunt plausible wrong implementations the hidden tests still pass; one skeptic per candidate checks it is real, grounded, and passed by the reference and every keeper',
  whenToUse: 'On every candidate test.patch before its push, after any test or reference change; while a check runs on pushed bytes, on those bytes, its result held for the fix that check may need. Local and free: no Shipd command, no push.',
  phases: [
    { title: 'Find', detail: 'one finder per lens proposes wrong implementations that pass every current test, low severity included' },
    { title: 'Verify', detail: 'one skeptic per candidate: real gap? grounded? reference passes? each keeper passes, traced through its patch?' },
  ],
}

// Template. README.md beside this file has the when, the args, the cost and the record.
// example: the Apicurio Registry #7668 drive (accepted 9 Dec 2026); measured numbers in ../approved-apicurio-7668.md.
//
// args (a JSON object, not a string):
//   description   the task text the solver got (Description.md); the only spec a test may demand
//   testsDir      the directory holding the current hidden tests as applied in a checkout: fixture, helpers and
//                 test classes. Finders and verifiers read every file in it.
//   testsHarness  optional: the hidden test runner (test.sh), to learn which tests run and how
//   reference     [paths]: the reference implementation, as changed files in that checkout or solution.patch
//   keepers       required: [{ id, patch }], the passes that must stay green; patch is the run's full diff
//                 (fp/patches/<run>.patch, written by replay). After a cohort: every current pass, Orion or Vega,
//                 that Trial QA has not ruled FAIL_FALSE_PASS and the local review has not proved wrong. Pass []
//                 only before the first cohort (passing blind solves held correct may be listed then).
//   fixed         optional: [strings] gaps already fixed or already ruled on; finders do not re-report them.
//                 List every past Test Quality blocking finding here. Do not list a grounded gap that was
//                 left out only because it looked minor: that is the gap Test Quality blocks next.
//   avoid         optional: [strings] a keeper's known divergences that no test may touch, kept on the user's word
//                 (a test on one fails the keeper)
//   lenses        optional: [{ key, focus }] or keys picked from DEFAULT_LENSES below
//   perLens       optional: candidates per lens (default 3)
//   facts         optional: verified background every agent gets (which file is the fixture, what it writes,
//                 how a test builds its inputs)
//
// The agents only read: they build, run and write nothing. The result comes back to the session; save it in the
// notebook as fp/premortem/<version>.json and write one handoff.md line per shipped or held candidate.
//
// example (Apicurio Registry #7668, after the v7 Test Quality failure; run wf_45b188fc-785):
//   { description: '<nb>/deliverables/Description.md',
//     testsDir: '<checkout>/app/src/test/java/io/apicurio/registry/noprofile/iceberg/rest/v1/plan/',
//     testsHarness: '<checkout>/test.sh',
//     reference: ['<checkout>/app/src/main/java/io/apicurio/registry/iceberg/rest/v1/impl/scan/ScanPlanner.java',
//                 '<checkout>/app/src/main/java/io/apicurio/registry/iceberg/rest/v1/impl/scan/ScanFilter.java',
//                 '<checkout>/app/src/main/java/io/apicurio/registry/iceberg/rest/v1/impl/IcebergApiResourceImpl.java'],
//     keepers: [{ id: 'rd7aaj6t', patch: '<nb>/fp/patches/rd7aaj6tfds7r08b2zc4e8ssg98kqvfg.patch' }],
//     fixed: ['null partition values and all-null manifest summaries', 'int-to-long partition promotion', '...'],
//     avoid: ['not(not-eq)-style negations over a null partition value',
//             'a dangling current-snapshot-id after remove-snapshots'],
//     lenses: four task-specific lenses (numeric; strings and paths; deletes; snapshots and filters) }
//   Result on 8 Dec 2026: 14 agents, about 31 min, 10 candidates, 9 real and grounded, all keeper-passing. v8 went
//   up before it reported, and the held v9 left out two grounded candidates rated "low" (file-path checked only by
//   its last segment; an explicit sequence number 0); Test Quality on v8 blocked on the first. v9 (notebook commit
//   795c6862) shipped it with seven other grounded candidates: reference 34/34, keeper 34/34, and Test Quality passed.

const A = typeof args === 'string' ? JSON.parse(args) : (args || {})
function need(k) {
  if (A[k] === undefined || A[k] === null || A[k] === '') throw new Error('test-quality-premortem: args.' + k + ' is required (see the header)')
  return A[k]
}
function strings(k) {
  const v = A[k] === undefined || A[k] === null ? [] : A[k]
  if (!Array.isArray(v) || v.some(s => typeof s !== 'string' || !s)) throw new Error('test-quality-premortem: args.' + k + ' must be an array of non-empty strings')
  return v
}
const DESC = need('description')
const TESTS_DIR = need('testsDir')
const HARNESS = A.testsHarness || ''
const REF = need('reference')
if (!Array.isArray(REF) || !REF.length || REF.some(p => typeof p !== 'string' || !p)) throw new Error('test-quality-premortem: args.reference must be a non-empty array of paths')
const KEEPERS = A.keepers
if (!Array.isArray(KEEPERS)) throw new Error('test-quality-premortem: args.keepers is required, an array of { id, patch }: [] only before the first cohort; after it, every current pass not ruled FAIL_FALSE_PASS or proved wrong')
for (const k of KEEPERS) {
  if (!k || typeof k.id !== 'string' || !k.id || typeof k.patch !== 'string' || !k.patch) throw new Error('test-quality-premortem: each keeper needs id and patch')
}
const KIDS = KEEPERS.map(k => k.id)
if (new Set(KIDS).size !== KIDS.length) throw new Error('test-quality-premortem: keeper ids must be distinct')
const FIXED = strings('fixed')
const AVOID = strings('avoid')
const PER = A.perLens === undefined ? 3 : A.perLens
if (!Number.isInteger(PER) || PER < 1) throw new Error('test-quality-premortem: args.perLens must be a positive integer')

// Default lenses, generalized from the record's four task lenses and the response-contract lens of its second round.
// Adapt the focus text to the task through args.lenses (a feature-specific lens, such as deletes, is often worth
// adding); keep one question per lens.
const DEFAULT_LENSES = [
  { key: 'numeric', focus: 'numeric types and bounds: strictness of comparisons at the bounds (lt, lt-eq, gt, gt-eq, ranges, in with several values), the extremes of each type (0, -1, MIN and MAX, values above 2^53 that lose precision through a double), a literal of another numeric type than the field (an int literal on a long field and the reverse, a literal outside the field\'s range), stored values widened to a larger type (sign extension of negative values), overflow, the JSON forms a number can take, and null or NaN markers.' },
  // example (Apicurio #7668): exact long comparison at 2^53 and Long.MIN/MAX; out-of-int-range literals on an int column.
  { key: 'strings-paths', focus: 'strings, identifiers and paths: ordering and comparison (by code point vs by UTF-16 unit, a bound that is a prefix of the value, the empty string), case, multi-byte and non-ASCII text including characters outside the Basic Multilingual Plane, encoding and escaping in URIs and file paths (file:/ vs file:///, spaces, non-ASCII names), null vs the empty string vs the literal word "null", and the identity of the objects a response names: a full path or id compared exactly, not only its last segment; duplicates; references by index.' },
  // example (Apicurio #7668): file-path equal to the recorded location (the "low" candidate that blocked next); null vs "" vs "null".
  { key: 'ordering', focus: 'ordering, sequence and versioning semantics: input order vs the order the semantics need (an item listed before the one it depends on or applies to), sequence numbers and versions (explicit vs inherited, equal vs strictly earlier, zero), entry status (added, existing, deleted), schema or format evolution (an older version that lacks a field, a field promoted to a wider type), and the default when a version or id is absent.' },
  // example (Apicurio #7668): delete manifests listed before their data manifests; or/not over a column an older spec lacks.
  { key: 'selection', focus: 'request selection and filters: which records a request selects (an explicit id vs the default current one, an unknown id answered with the stated error, an empty state answered with an empty result or with an error), the filter grammar and its nesting (and, or, not, and the negation of each operator), terms the selection cannot decide that must never exclude anything (even when negated), wholesale vs per-item exclusion, decoys that only a correct filter keeps or drops, and filters over fields that some inputs lack.' },
  // example (Apicurio #7668): a snapshot-id on a table without snapshots answered with 400; negated and/or skipping manifests against decoys.
  { key: 'response-contract', focus: 'the response contract and the secondary surfaces as a client reads them: every field the description names (present on an empty result too, its JSON type, ids and indexes that must resolve), the status of each error path the description names, request body variants (empty, {}), the endpoint path and method, and the behaviour when a feature flag or setting the description mentions is off or unset (the stated status when disabled; the default configuration).' },
  // example (Apicurio #7668): a plan that omits "file-scan-tasks"/"delete-files"; 404 when the catalog is disabled; default warehouse unset.
]
if (A.lenses && (!Array.isArray(A.lenses) || !A.lenses.length)) throw new Error('test-quality-premortem: args.lenses must be a non-empty array')
const LENSES = !A.lenses ? DEFAULT_LENSES : A.lenses.map(l => {
  const d = typeof l === 'string' ? DEFAULT_LENSES.find(x => x.key === l) : l
  if (!d || !d.key || !d.focus) throw new Error('test-quality-premortem: unknown lens ' + JSON.stringify(l) + ' (a default key or { key, focus })')
  return d
})
if (new Set(LENSES.map(l => l.key)).size !== LENSES.length) throw new Error('test-quality-premortem: lens keys must be distinct')

const bullets = xs => xs.map(x => '    - ' + x).join('\n')
const CTX = '\n' + [
  'Context (read-only investigation: modify no file and write none; run no shipd or olympus.sh command, no git push and',
  'no network command; read files and use grep, sed, cat and git show. Do not build or run the tests: other agents share',
  'this machine, and the driver runs the shipped tests on the reference and every keeper afterwards):',
  '- The task description the solver got: ' + DESC + '. It is the ONLY spec. A test may demand only what a sentence of it',
  '  requires, directly or as its plain consequence.',
  '- The current hidden tests: every file under ' + TESTS_DIR + ' (the fixture, its helpers and the test classes).',
  HARNESS ? '  The runner: ' + HARNESS + ' (which tests run, and how).' : '',
  '- The reference implementation: ' + REF.join(', '),
  KEEPERS.length
    ? '- The keepers: graded runs that passed and must keep passing. A test that any keeper fails turns a kept pass into a\n'
      + '  fail. Each patch is the run\'s full diff:\n' + KEEPERS.map(k => '    - ' + k.id + ': ' + k.patch).join('\n')
    : '- No keepers yet: no graded run must be kept, so the keeper question does not apply.',
  '- The platform\'s Test Quality check fails the suite on a "blocking fairness issue": a plausible WRONG implementation',
  '  of something the description clearly requires, which still passes every test. It names about one such gap per run,',
  '  and it has blocked on a gap a pre-mortem finder had rated low. Its notes on test style and structure are non-blocking',
  '  and out of scope here.',
  FIXED.length ? '- Already fixed or already ruled on (do not re-report these):\n' + bullets(FIXED) : '',
  AVOID.length ? '- Known keeper weaknesses that no test may touch (a test on one makes the keeper fail; do not report them):\n' + bullets(AVOID) : '',
  A.facts ? '- Background (verified facts):\n  ' + A.facts : '',
].filter(Boolean).join('\n') + '\n'

const FINDING = {
  type: 'object',
  properties: {
    candidates: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          title: { type: 'string' },
          wrongImplementation: { type: 'string', description: 'the concrete plausible wrong code a strong solver might write' },
          descriptionSentence: { type: 'string', description: 'the verbatim sentence of the description that requires the right behaviour' },
          whyTestsMissIt: { type: 'string', description: 'the nearby tests, and why each still passes for the wrong code' },
          proposedTest: { type: 'string', description: 'concrete inputs (in terms of the fixture helpers), the request and the expected result' },
          severity: { type: 'string', enum: ['high', 'medium', 'low'] },
        },
        required: ['title', 'wrongImplementation', 'descriptionSentence', 'whyTestsMissIt', 'proposedTest', 'severity'],
      },
    },
  },
  required: ['candidates'],
}

const KEEPER_ROW = {
  type: 'object',
  properties: {
    id: KIDS.length ? { type: 'string', enum: KIDS } : { type: 'string' },
    passes: { type: 'string', enum: ['yes', 'no', 'unsure'] },
    trace: { type: 'string', description: 'the keeper code path the refined test exercises, with file and line of its patch' },
  },
  required: ['id', 'passes', 'trace'],
}
const VERDICT = {
  type: 'object',
  properties: {
    realGap: { type: 'boolean', description: 'true only if you confirmed by reading the tests that the wrong implementation passes every current test' },
    grounded: { type: 'boolean', description: 'true only if the quoted sentence is in the description and clearly requires the behaviour' },
    referencePasses: { type: 'boolean', description: 'the reference passes the refined test (cite lines)' },
    keeperPasses: { type: 'array', items: KEEPER_ROW, description: 'one row per keeper, traced through its patch; empty when there are no keepers' },
    evidence: { type: 'string' },
    refinedTest: { type: 'string', description: 'the exact test to add (fixture calls, inputs, assertions) in the style of the existing tests; the reference and every keeper pass it and the wrong implementation fails it' },
    mutant: { type: 'string', description: 'the smallest edit to the reference that turns it into the wrong implementation, to prove the refined test bites' },
  },
  required: ['realGap', 'grounded', 'referencePasses', 'keeperPasses', 'evidence', 'refinedTest', 'mutant'],
}

const results = await pipeline(
  LENSES,
  (lens) => agent(`${CTX}
Your lens: ${lens.focus}

Task: act as the platform's Test Quality reviewer. Find up to ${PER} plausible WRONG implementations within your lens
that a strong solver could write, that a sentence of the description clearly requires to be right, and that still
pass EVERY current test. Report low-severity gaps too: Test Quality has blocked on a gap a finder had rated low, so
severity is not a filter here (rate it honestly anyway). Trace each through the actual tests: read the fixture and the test
methods; do not guess. Prefer natural, likely bugs; list the most likely first. Quote the sentence verbatim. Do not
report anything in the already-fixed list or the known keeper weaknesses. If you find nothing solid, return an empty
list rather than a weak candidate.`,
    { label: `find:${lens.key}`, phase: 'Find', schema: FINDING }),
  (found, lens) => {
    if (!found) return null
    const all = Array.isArray(found.candidates) ? found.candidates : []
    if (all.length > PER) log(`find:${lens.key}: ${all.length - PER} candidate(s) over perLens=${PER} dropped unverified`)
    return parallel(all.slice(0, PER).map((c, i) => () =>
      agent(`${CTX}
A reviewer claims this gap in the hidden tests (lens ${lens.key}, rated ${c.severity}):
TITLE: ${c.title}
WRONG IMPLEMENTATION: ${c.wrongImplementation}
DESCRIPTION SENTENCE: ${c.descriptionSentence}
WHY THE TESTS MISS IT: ${c.whyTestsMissIt}
PROPOSED TEST: ${c.proposedTest}

Be a skeptic. Severity does not matter here; only the four questions do.
(1) realGap: read the current tests and decide whether the wrong implementation really passes every one of them.
    Default to false if any test already catches it.
(2) grounded: check the sentence is in the description, and decide whether it clearly requires the behaviour, not an
    over-reading.
(3) referencePasses: trace the reference implementation on the test, and cite the lines.
(4) keeperPasses: ${KEEPERS.length
    ? 'for EACH keeper (' + KIDS.join(', ') + '), trace the test through its patch\'s actual code. Answer no or unsure if there is any doubt. If the test touches a known keeper weakness, refine it away from that weakness, or answer no.'
    : 'there are no keepers; return an empty list.'}
Then give refinedTest: the exact test to add, adjusted so the reference${KEEPERS.length ? ' and every keeper' : ''} pass it
while the wrong implementation still fails it. Give mutant: the smallest edit to the reference that turns it into the
wrong implementation.`,
        { label: `verify:${lens.key}:${i}`, phase: 'Verify', schema: VERDICT })
        .then(v => ({ lens: lens.key, index: i, candidate: c, verdict: v }))))
  },
)

const missing = LENSES.filter((l, i) => !results[i]).map(l => l.key)
const verified = results.filter(Boolean).flat().filter(Boolean).map(x => {
  const keepers = {}
  for (const id of KIDS) keepers[id] = 'unsure'
  for (const r of (x.verdict && x.verdict.keeperPasses) || []) {
    if (r && Object.prototype.hasOwnProperty.call(keepers, r.id)) keepers[r.id] = r.passes
  }
  const v = x.verdict
  const hold = []
  if (!v) hold.push('no verdict: the verifier did not answer')
  else {
    if (!v.realGap) hold.push('not a real gap: a current test already catches it')
    if (!v.grounded) hold.push('not grounded in the description')
    if (!v.referencePasses) hold.push('the reference fails the refined test')
    for (const id of KIDS) if (keepers[id] !== 'yes') hold.push('keeper ' + id + ': ' + keepers[id])
  }
  return { lens: x.lens, index: x.index, title: x.candidate.title, severity: x.candidate.severity, ship: !hold.length, hold, keepers, candidate: x.candidate, verdict: v }
})
const ship = verified.filter(x => x.ship)
const refDefects = verified.filter(x => x.verdict && x.verdict.realGap && x.verdict.grounded && !x.verdict.referencePasses)
const keeperGaps = verified.filter(x => x.verdict && x.verdict.realGap && x.verdict.grounded && x.verdict.referencePasses && KIDS.some(id => x.keepers[id] === 'no'))
const unsure = verified.filter(x => x.verdict && x.verdict.realGap && x.verdict.grounded && x.verdict.referencePasses && !KIDS.some(id => x.keepers[id] === 'no') && KIDS.some(id => x.keepers[id] === 'unsure'))
log(`${verified.length} candidate(s) verified: ${ship.length} to ship, ${refDefects.length} reference failure(s), ${keeperGaps.length} keeper-failing, ${unsure.length} keeper-unsure${missing.length ? '; no finder result from ' + missing.join(', ') : ''}`)

const result = {
  summary: {
    lenses: LENSES.map(l => l.key),
    lenses_without_result: missing,
    candidates: verified.length,
    ship: ship.length,
    reference_failures: refDefects.map(x => x.title),
    keeper_failing: keeperGaps.map(x => x.title),
    keeper_unsure: unsure.map(x => x.title),
  },
  verified,
  next: 'Ship every candidate with ship=true, whatever its severity, in one upload, each through the fairness filter '
    + '(its sentence in the grid, every assertion walked, fp/alt green, clause-calibration.js for a risky one). Merge duplicates across lenses. '
    + 'For each: write refinedTest into the candidate test.patch (no comments in the added lines), run the reference and every keeper on it locally (all green; a trace is not a run), '
    + 'and apply its mutant to the reference (or to a keeper) to prove the new assertions fail it. '
    + 'After a cohort, replay every graded patch on the candidate suite (olympus.sh replay <ID> <PIN> --all --base) and write the predicted pass counts in handoff.md; '
    + 'a current pass that fails a new test is a keeper unless Trial QA ruled it FAIL_FALSE_PASS or the local review proved it wrong: drop that test or report it. '
    + 'Settle keeper_unsure by running that keeper locally. A reference failure on a grounded gap is either a wrong test or a reference defect: settle it before anything ships. '
    + 'A keeper_failing gap is that keeper\'s residual risk: report it to the user, and on their word record it in handoff.md and add it to avoid; shipping it fails a kept pass. '
    + 'Timing: with nothing in flight, push once this reports. While a check runs on pushed bytes, hold the result as fp/candidate/test.patch.vN and push it only if that check fails, merged with its finding; if Test Quality passes, the candidates stay in the ledger. '
    + 'Push only on the user\'s word (Step 2) and never while a check or a batch runs; a push after a cohort stales every rollout and Trial QA. '
    + 'Then run Test Quality by the 24 Nov 2026 rule, with only the stale prerequisite Shipd requires to unlock it. '
    + 'Save this result in the notebook as fp/premortem/<version>.json and write one handoff.md line per shipped or held candidate. '
    + 'Rerun this pre-mortem, with this round\'s gaps added to fixed, on the next candidate test.patch.',
}

return result
