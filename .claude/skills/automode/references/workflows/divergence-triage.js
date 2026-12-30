export const meta = {
  name: 'divergence-triage',
  description: 'Triage of the divergences a survivor probe or a shadow panel found between the reference and passing runs: judges reproduce each one, rate P(Trial QA strikes the pass if it probes the case), P(a reviewer probes it) and P(the test is ruled fair), and run a minimal test on the reference, the pin and every pass; add_test or leave by the expected strike',
  whenToUse: 'After the survivor probe of every pass, before the first Trial QA; again when a Trial QA round leaves passes the probes still disagree with. Local and free: no Shipd command, no push.',
  phases: [
    { title: 'Judge', detail: 'per divergence: reproduce, rate the three probabilities, draft a minimal test and run it on the reference, the pin and every pass' },
  ],
}

// Template. README.md beside this file has the table row. The measured story is lesson 6 of the InvokeAI #7518 case file,
// ../approved-invokeai-7518.md#6-run-the-survivor-probe-before-the-first-trial-qa, and lesson 8 for a wrong Orion pass
// (#8-failing-a-wrong-orion-pass-is-free-when-every-orion-run-is-long).
// example: the InvokeAI #7518 drive (accepted 9 Dec 2026), run wf_084145bf-50f, kept in its notebook as
// fp/plan/wf_084145bf-50f.json.
//
// What it adds to shadow-panel.js. shadow-panel.js finds divergences on one pass and settles each as real or not with two
// verifiers: a yes or no, with no price. This template takes divergences already found, by shadow-panel.js or by a
// differential probe of every pass (the drive's wf_38508bad-c58, fp/plan/wf_38508bad-c58.json), and prices each one:
// P(Trial QA strikes the pass if it probes the case), P(a Trial QA reviewer probes it at all), and P(Test Quality and
// Trial QA rule the new test fair). The expected strike is the product of the first two. It also runs each drafted test on
// the reference, the pin and every pass, so a test that would fail a pass its divergence does not name is caught before
// any push.
//
// Why. Each test push stales every check, so not every divergence pays for a test. On InvokeAI #7518 the punycode refusal
// of Orion #4 (strike 0.60-0.65, probed 0.25-0.30, fair 0.72-0.75, three judges) was added on the user's word; five others
// were left at an expected strike of 0.018-0.07 each, among them Vega #1's underscore host, which its judge marked
// add_test at 0.60 x 0.06 (fair 0.78). Trial QA round 3 passed with 0 blocking and 0 non-blocking findings.
//
// Standing rules (README.md, "Standing rules the templates keep"):
//   - Vega has no cap: any number of Vega passes is fine, 4 of 4 included. Only Orion is capped (at most 25 % of its runs),
//     and only Orion runs carry the 256K sequence-length bar. A test here answers a WRONG pass only, Orion or Vega: one
//     Trial QA would strike as FAIL_FALSE_PASS because it breaks a requirement the prompt grounds. Never propose a test whose
//     only effect is to fail a correct pass, and never aim one at the Vega count. The script forces leave when the judges
//     find the named passes correct, and holds back a test that fails a pass its divergence does not name.
//   - Local and free: no shipd or platform olympus.sh command, no push, nothing fired, nothing written outside scratch.
//   - Pushes are the user's word, as ONE upload; paid checks then follow the 24 Nov 2026 order (Task Prompt Quality, Verify
//     Solution, Solution Quality, Test Quality, then the rest; never checks run-all). The user fires every rollout, re-eval
//     and Trial QA, and is the only one who submits. The Dockerfile stays frozen. Never contact the Shipd team.
//
// args (a JSON object, not a string):
//   notebook        the challenge notebook directory (read-only)
//   pin             the pinned base commit
//   repoDir         a checkout of the repository (read-only; judges read the pin with git show)
//   description     the task prompt (Description.md)
//   solution        the reference solution patch
//   tests           the live hidden test patch
//   candidateTests  optional: planned test additions not yet pushed (a patch applied after tests), such as the exact
//                   tests a Trial QA round's findings named
//   passes          [{ id, model: 'orion' | 'vega', patch, note? }]: every pass under review, each a run that passes tests
//                   plus candidateTests as replayed locally. A drafted test is run on all of them.
//   divergences     [{ key, text, passes, judges? }]: key, a short unique name; text, neutral facts (the input, what the
//                   reference does, what each named pass does); passes, the ids that show it; judges, independent judges
//                   (default 1, at most 5; the drive gave its likeliest case 3)
//   arm             optional: the probe harness, a shell template with {arm} {patch} {tests} (shadow-panel's contract,
//                   README.md "The arm contract"; {patch} is '-' for the pin)
//   probe           optional: free text every judge gets as is: how to run one case on one patch, offline, in the grading
//                   image. Give arm, probe or both.
//   precedent       optional but strongly advised: Trial QA rulings on record, quoted or as file paths: the shapes it
//                   struck FAIL_FALSE_PASS and the ones it ruled safe. They calibrate P(strike).
//   oracle          optional: how to settle the real behaviour (a spec, a reference implementation, a real system)
//   testStyle       optional: the helpers, fixtures and naming a drafted test uses (default: the hidden tests' style)
//   orionFloor      optional: the shortest sequence length, in tokens, among ALL graded Orion runs (790165 on the
//                   drive, the handoff's 790K). Needed when the tests to add would leave Orion with no solve.
//   thresholds      optional: { minExpectedStrike (default 0.10), minFair (default 0.70) }. minExpectedStrike sits between
//                   the record's highest left case (0.07) and its added case (0.15-0.195); minFair sits just under the
//                   added case's fair (0.72-0.75). One left case, Vega #1's underscore host, had fair 0.78, so on the
//                   record only the expected strike separated them. One record: treat them as a starting point.
//   label           optional: prefix of every arm name (default 'triage')
//   scratch         optional: work root (default /tmp/divergence-triage); judge i of divergence key writes only under
//                   <scratch>/<key>-<i>/. Pass one under the session's scratch.
//
// Cost: one agent per judge, the sum of divergences[].judges. The drive: 6 divergences, 8 judges, 39.2 min wall.
// Codex, or a session without a workflow tool: run each judge as its own process (README.md, "Running them") with the
// judge prompt below.
//
// example (InvokeAI #7518, after Trial QA round 2 and the survivor probe; the run's script hard-coded the same
//   inputs, without orionFloor or thresholds):
//   { notebook: '/home/user/Olympus-subs/invokeai-7518', pin: '0e5aa66c7cf4dbbcda80981bb7e2095583af06c1',
//     repoDir: '<nb>/repo', description: '<nb>/deliverables/Description.md',
//     solution: '<nb>/deliverables/solution.patch', tests: '<nb>/deliverables/test.patch',
//     candidateTests: '<scratch>/test-v6.patch',
//     passes: [ { id: 'rd78ybjf71kj', model: 'orion', patch: '<nb>/runs/tq2/patches/rd78ybjf71kj.patch' },
//               { id: 'rd70n0g907kr', model: 'vega', patch: '<nb>/runs/tq2/patches/rd70n0g907kr.patch' },
//               { id: 'rd7daaa5g8fy', model: 'vega', patch: '<nb>/runs/tq2/patches/rd7daaa5g8fy.patch' } ],
//     divergences: [ { key: 'o4-punycode', passes: ['rd78ybjf71kj'], judges: 3, text: 'rd78ybjf71kj refuses at settings
//                      load "https://xn--n3h.example/*", an all-ASCII punycode label IDNA2008 rejects; the reference and both
//                      Vega passes load it and send the token to that host' }, ...five more ],
//     probe: "docker run --rm --network none -u 1000:1000 -v <patch>:/cand.patch:ro -v <dir>:/probe:ro inv7518:v1 bash -c
//             'cd /app && git apply --whitespace=nowarn /cand.patch && python /probe/probe.py'",
//     precedent: 'round 2 struck a refusal of ":000443" at load (port = *DIGIT, not in the prompt\'s ill-formed list) and
//                 a root popped by dot segments; it ruled safe a token withheld for raw "[" "]" "|" "^" in a path, for
//                 port 0, and for a "!" host',
//     orionFloor: 790165 }

const A = typeof args === 'string' ? JSON.parse(args) : (args || {})
function need(k) {
  if (A[k] === undefined || A[k] === null || A[k] === '') throw new Error('divergence-triage: args.' + k + ' is required (see the header)')
  return A[k]
}
const NB = need('notebook')
const PIN = need('pin')
const REPO = need('repoDir')
const DESC = need('description')
const SOL = need('solution')
const TESTS = need('tests')
const CAND_TESTS = A.candidateTests || ''
const PASSES = need('passes')
if (!Array.isArray(PASSES) || !PASSES.length) throw new Error('divergence-triage: args.passes must be a non-empty array')
for (const p of PASSES) {
  if (!p || !p.id || !p.patch || !['orion', 'vega'].includes(p.model)) throw new Error('divergence-triage: each pass needs id, patch and model (orion | vega)')
}
const IDS = PASSES.map(p => p.id)
if (new Set(IDS).size !== IDS.length) throw new Error('divergence-triage: pass ids must be unique')
if (IDS.includes('reference') || IDS.includes('pin')) throw new Error('divergence-triage: "reference" and "pin" are reserved names')
const DIVS = need('divergences')
if (!Array.isArray(DIVS) || !DIVS.length) throw new Error('divergence-triage: args.divergences must be a non-empty array')
for (const d of DIVS) {
  if (!d || !d.key || !d.text || !Array.isArray(d.passes) || !d.passes.length) throw new Error('divergence-triage: each divergence needs key, text and a non-empty passes list')
  for (const id of d.passes) if (!IDS.includes(id)) throw new Error('divergence-triage: divergence ' + d.key + ' names ' + id + ', which is not in args.passes')
  if (d.judges !== undefined && !(Number.isInteger(d.judges) && d.judges >= 1 && d.judges <= 5)) throw new Error('divergence-triage: divergence ' + d.key + ': judges must be 1 to 5')
}
if (new Set(DIVS.map(d => d.key)).size !== DIVS.length) throw new Error('divergence-triage: divergence keys must be unique')
const ARM = A.arm || ''
const PROBE = A.probe || ''
if (!ARM && !PROBE) throw new Error('divergence-triage: give args.arm (the shadow-panel arm contract), args.probe (how to run one case), or both')
if (ARM) {
  for (const ph of ['{arm}', '{patch}', '{tests}']) {
    if (!String(ARM).includes(ph)) throw new Error('divergence-triage: args.arm must contain ' + ph)
  }
}
const LABEL = A.label || 'triage'
const SCR = A.scratch || '/tmp/divergence-triage'
const ORACLE = A.oracle || 'none given. Settle real behaviour from the prompt, the standards it names and the pin, and say plainly when a claim is unverified.'
const PRECEDENT = A.precedent ? [].concat(A.precedent).join(' | ') : 'none on record. Say so, and reason from the prompt alone.'
const STYLE = A.testStyle || 'read the hidden tests and copy their helpers, fixtures, naming and host names'
const FLOOR = typeof A.orionFloor === 'number' ? A.orionFloor : null
const BAR = 256000
const TH = Object.assign({ minExpectedStrike: 0.10, minFair: 0.70 }, A.thresholds || {})
const EPS = 1e-9
const arm = (name, patch, tests) => ARM.split('{arm}').join(name).split('{patch}').join(patch).split('{tests}').join(tests)
const passList = PASSES.map(p => `    ${p.model} ${p.id}: ${p.patch}${p.note ? ' - ' + p.note : ''}`).join('\n')

function howToRun(dir, tag) {
  const out = []
  if (PROBE) out.push('- One case on one patch: ' + PROBE + '\n  One container per patch, one at a time, offline. Batch your cases into one script and run it once per patch.')
  if (ARM) {
    const tp = dir + '/tp.patch'
    out.push(`- The drafted test: write it as a patch that adds one test file in the hidden tests' style, then
      cat ${TESTS}${CAND_TESTS ? ' ' + CAND_TESTS : ''} <your test patch> > ${tp}
      ${arm(tag + '-ref', SOL, tp)}
      ${arm(tag + '-pin', '-', tp)}
${PASSES.map(p => '      ' + arm(tag + '-' + p.id, p.patch, tp)).join('\n')}
  Each prints one summary line naming its per-test results file. A patch that does not apply is an apply failure, not a result.`)
  }
  return out.join('\n')
}

function context(dir, tag) {
  return `
CONTEXT (you are a LOCAL judge; nothing here touches any platform). You judge one divergence between the reference
solution and one or more passing runs of a coding task, ahead of Trial QA. Trial QA reviews every graded run: a pass that
breaks the prompt is ruled FAIL_FALSE_PASS, and one such ruling fails the round; a fail caused by a test the prompt does
not ground is FAIL_UNFAIR_TEST. Test Quality blocks any hidden test that checks something the prompt does not state or
necessarily imply.
- The prompt (the whole contract): ${DESC}. Read it word by word before any code.
- Reference: ${SOL}, against pin ${PIN}. Read the pin with git -C ${REPO} show ${PIN}:<path>.
- The live hidden tests: ${TESTS}${CAND_TESTS ? '; the planned additions, applied after it: ' + CAND_TESTS : ''}.
- The passes under review, each a run that passes those tests (use these ids exactly):
${passList}
- Trial QA precedent (calibrate P(strike) on it): ${PRECEDENT}
- Oracle: ${ORACLE}
- Standing rules. Vega has no cap: any number of Vega passes is fine. A test here answers a WRONG pass only: one whose
  behaviour on this case breaks a requirement the prompt grounds, in its own words or through a standard it names. Where
  the prompt leaves the case open, the pass is a correct, safe reading: set pass_is_wrong=false and recommend leave.
  Never propose a test whose only effect is to fail a correct pass.
- Be adversarial in both directions: a real wrong pass left untested can fail Trial QA, and a test a reviewer calls
  ungrounded or over-specified fails Test Quality, or Trial QA rules it unfair. Give calibrated probabilities.

How to run (write only under ${dir}/; mkdir -p it):
${howToRun(dir, tag)}
Rules: no network, no platform CLI (shipd, olympus.sh), no git commit or push; never modify ${REPO} or anything under
${NB}. Report what you ran, not guesses.`
}

const RESULT = {
  type: 'object',
  properties: {
    run: { type: 'string', description: '"reference", "pin", or a pass id exactly as listed' },
    result: { type: 'string', enum: ['pass', 'fail', 'not_run', 'error'] },
  },
  required: ['run', 'result'],
}
const JUDGE = {
  type: 'object',
  properties: {
    reproduced: { type: 'boolean' },
    observed: { type: 'string', description: 'exact results on the case: the reference and each named pass' },
    pass_is_wrong: { type: 'boolean', description: 'true only if the named pass(es) break a requirement the prompt grounds (its words or a standard it names), settled on the oracle' },
    grounding: { type: 'string', description: 'the prompt words or standard section, quoted' },
    counter_argument: { type: 'string', description: 'the best case that the pass is a safe reading, or that the test is unfair' },
    p_trialqa_strikes_pass: { type: 'number', description: '0..1: a Trial QA adjudicator who probes this case rules the pass FAIL_FALSE_PASS' },
    p_reviewer_probes_it: { type: 'number', description: '0..1: a Trial QA reviewer thinks to probe this case at all, given the prompt and the pass\'s code' },
    p_test_ruled_fair: { type: 'number', description: '0..1: Test Quality and Trial QA accept a test requiring the reference behaviour as grounded' },
    proposed_test: { type: 'string', description: 'the minimal test, or "none"' },
    proposed_test_patch: { type: 'string', description: 'absolute path of the test patch you ran, or ""' },
    results: { type: 'array', items: RESULT, description: 'one row for "reference", one for "pin", one for each pass id' },
    recommendation: { type: 'string', enum: ['add_test', 'leave', 'unsure'] },
  },
  required: ['reproduced', 'observed', 'pass_is_wrong', 'grounding', 'counter_argument', 'p_trialqa_strikes_pass', 'p_reviewer_probes_it', 'p_test_ruled_fair', 'proposed_test', 'proposed_test_patch', 'results', 'recommendation'],
}

const jobs = []
for (const d of DIVS) for (let i = 0; i < (d.judges || 1); i++) jobs.push({ d, i, n: d.judges || 1 })

phase('Judge')
const out = await pipeline(jobs, j => agent(
  `${context(SCR + '/' + j.d.key + '-' + j.i, LABEL + '-' + j.d.key + '-' + j.i)}

DIVERGENCE ${j.d.key}${j.n > 1 ? ` (independent judge ${j.i + 1} of ${j.n}; do not assume the others agree)` : ''}. Passes named: ${j.d.passes.join(', ')}.
${j.d.text}

Steps: (1) Reproduce it: run the case on the reference and on each named pass. (2) Rule whether each named pass is wrong
under the prompt; quote the words or the standard section, and argue the other side. (3) Rate p_trialqa_strikes_pass,
p_reviewer_probes_it and p_test_ruled_fair. (4) Write the minimal test (${STYLE}): the fewest inputs that separate the
named passes from the reference. Run it on the reference, on the pin and on EVERY pass listed above, not only the named
ones, and report one results row for each. Skip this step only when you rule every named pass correct (proposed_test
"none"). (5) Recommend add_test or leave.`,
  { label: `judge:${j.d.key}:${j.i}`, phase: 'Judge', schema: JUDGE })
  .then(r => ({ key: j.d.key, i: j.i, r })))

const clamp = x => Math.max(0, Math.min(1, Number(x) || 0))
const r3 = x => Math.round(x * 1000) / 1000
function stats(xs) {
  if (!xs.length) return null
  return { min: r3(Math.min(...xs)), mean: r3(xs.reduce((a, x) => a + x, 0) / xs.length), max: r3(Math.max(...xs)) }
}
function checkTest(j, d) {
  if (!j.proposed_test || j.proposed_test === 'none') return { ok: false, why: 'no test drafted', fails: [], named: [], collateral: [], results: {} }
  const res = {}
  for (const row of j.results || []) res[row.run] = row.result
  const why = []
  if (res.reference !== 'pass') why.push('reference ' + (res.reference || 'not run'))
  if (res.pin !== 'fail') why.push('pin ' + (res.pin || 'not run') + ' (a new test must fail without a solution)')
  const missing = IDS.filter(id => res[id] !== 'pass' && res[id] !== 'fail')
  if (missing.length) why.push('no result on ' + missing.join(', '))
  const fails = IDS.filter(id => res[id] === 'fail')
  const named = fails.filter(id => d.passes.includes(id))
  const collateral = fails.filter(id => !d.passes.includes(id))
  if (!named.length) why.push('fails none of the named passes')
  if (collateral.length) why.push('also fails ' + collateral.join(', ') + ', which this divergence does not name')
  return { ok: !why.length, why: why.join('; '), fails, named, collateral, results: res }
}

const per = DIVS.map(d => {
  const js = out.filter(o => o && o.key === d.key && o.r).map(o => ({ judge: o.i + 1, ...o.r }))
  if (!js.length) return { key: d.key, passes: d.passes, judges: 0, recommendation: 'unjudged', reason: 'no judge answered; rerun this divergence' }
  const maj = f => js.filter(f).length * 2 > js.length
  const reproduced = maj(j => j.reproduced)
  const wrong = maj(j => j.pass_is_wrong)
  const strike = stats(js.map(j => clamp(j.p_trialqa_strikes_pass)))
  const probed = stats(js.map(j => clamp(j.p_reviewer_probes_it)))
  const fair = stats(js.map(j => clamp(j.p_test_ruled_fair)))
  const expected = stats(js.map(j => clamp(j.p_trialqa_strikes_pass) * clamp(j.p_reviewer_probes_it)))
  const checks = js.map(j => ({ judge: j.judge, fair: clamp(j.p_test_ruled_fair), test: j.proposed_test, patch: j.proposed_test_patch, ...checkTest(j, d) }))
  const clean = checks.filter(c => c.ok).sort((a, b) => b.fair - a.fair)
  const votes = { add_test: 0, leave: 0, unsure: 0 }
  for (const j of js) votes[j.recommendation] = (votes[j.recommendation] || 0) + 1
  let recommendation, reason
  if (!reproduced) { recommendation = 'leave'; reason = 'not reproduced by a majority of its judges' }
  else if (!wrong) { recommendation = 'leave'; reason = 'the judges find the named pass(es) a correct reading of the prompt: never test it' }
  else if (expected.mean + EPS < TH.minExpectedStrike) { recommendation = 'leave'; reason = `expected strike ${expected.mean} under ${TH.minExpectedStrike}` }
  else if (fair.mean + EPS < TH.minFair) { recommendation = 'leave'; reason = `P(fair) ${fair.mean} under ${TH.minFair}: the test risks more than the pass` }
  else if (!clean.length) { recommendation = 'review'; reason = 'worth a test, but no drafted test is clean: ' + checks.map(c => 'judge ' + c.judge + ': ' + c.why).join(' | ') }
  else { recommendation = 'add_test'; reason = `expected strike ${expected.mean} (${expected.min}-${expected.max}), P(fair) ${fair.mean}` }
  if (recommendation === 'leave' && votes.add_test) reason += `; ${votes.add_test} of ${js.length} judge(s) marked add_test`
  return {
    key: d.key, passes: d.passes, judges: js.length, reproduced, wrong,
    strike, probed, fair, expected, judge_votes: votes, recommendation, reason,
    test: clean[0] || null,
    tests_checked: checks.map(c => ({ judge: c.judge, ok: c.ok, why: c.why, fails: c.fails, patch: c.patch })),
    rulings: js.map(j => ({ judge: j.judge, observed: j.observed, grounding: j.grounding, counter_argument: j.counter_argument })),
  }
})

// What the tests marked add_test would do to the rows, if all of them went up together.
const adds = per.filter(p => p.recommendation === 'add_test')
const failed = new Set(adds.flatMap(p => p.test.fails))
const orionBefore = PASSES.filter(p => p.model === 'orion').map(p => p.id)
const vegaBefore = PASSES.filter(p => p.model === 'vega').map(p => p.id)
const orionAfter = orionBefore.filter(id => !failed.has(id))
const vegaAfter = vegaBefore.filter(id => !failed.has(id))
const barNotes = ['Vega has no cap: any number of Vega passes is fine. An add_test test fails a Vega pass only because its judges found that pass wrong on an input the prompt grounds.']
if (adds.length) {
  if (!orionAfter.length && !vegaAfter.length) barNotes.push('Every pass would fail: no solve is left, so solvable fails. Do not add these tests together; settle which passes are really wrong first and report it to the user.')
  if (orionBefore.length && !orionAfter.length) {
    if (FLOOR === null) barNotes.push('Orion would have no solve left. Then every Orion run must carry 256K or more (passSequenceLength). Pass args.orionFloor, the shortest Orion run, and check it before any push.')
    else if (FLOOR >= BAR) barNotes.push(`Orion would have no solve left. The shortest Orion run is ${FLOOR}, at or above 256K, so passSequenceLength holds and no row changes (InvokeAI #7518 case file, lesson 8: $SKILLS/automode/references/approved-invokeai-7518.md#8-failing-a-wrong-orion-pass-is-free-when-every-orion-run-is-long).`)
    else barNotes.push(`Orion would have no solve left, and the shortest Orion run is ${FLOOR}, under 256K: Orion at 0 fails passSequenceLength. Report it to the user before any push.`)
  }
}

// Exposure left on each pass that stays green: P(at least one strike) over the divergences left, taken as independent.
const left = per.filter(p => p.recommendation === 'leave')
const notAdded = per.filter(p => p.recommendation !== 'add_test' && p.expected && p.reproduced)
const residual = PASSES.filter(p => !failed.has(p.id)).map(p => {
  const mine = notAdded.filter(d => d.passes.includes(p.id))
  return { pass: p.id, model: p.model, divergences_left: mine.map(d => d.key), exposure: r3(1 - mine.reduce((a, d) => a * (1 - d.expected.mean), 1)) }
})
const newTestRisk = adds.map(p => ({ key: p.key, p_ruled_unfair: r3(1 - p.fair.mean) }))
const review = per.filter(p => p.recommendation === 'review' || p.recommendation === 'unjudged').map(p => p.key)
log(`${adds.length} add_test (${adds.map(p => p.key).join(', ') || 'none'}), ${left.length} left, ${review.length} to review; Orion passes ${orionBefore.length} -> ${orionAfter.length}, Vega ${vegaBefore.length} -> ${vegaAfter.length} (Vega has no cap)`)

const VEGA = 'Vega has no cap: any number of Vega passes is fine, and no test here is aimed at the Vega count; each add_test answers a pass its judges found wrong on an input the prompt grounds.'
const PLAN = 'Put the add_test tests, with any exact tests a Trial QA round named, in ONE tests-only upload. Before it, replay every graded run in the platform image on the candidate tests: each new test must fail only the pass(es) its divergence names, and every correct pass stays green. Record each left divergence with its expected strike: a second push for it would stale every check again. Push only on the user\'s word; then the stale checks in the 24 Nov 2026 order (never checks run-all). The re-eval of the graded runs (a tests-only push keeps the offer; the CLI may read no_runs while the portal\'s Re-eval button works) and Trial QA are the user\'s to fire: report readiness, the exact mix and the price, then wait.'
let next
if (review.length) next = 'Settle the review rows first (' + review.join(', ') + '): fix each drafted test so the reference passes, the pin fails and it fails no pass its divergence does not name, then rerun those divergences (resumeFromRunId reuses the rest). ' + VEGA
else if (adds.length) next = 'Advice for the user\'s decision, not a go. ' + VEGA + ' Read bar.notes first (a solve left, the Orion floor). ' + PLAN
else next = 'No divergence pays for a test push. Record each one with its expected strike in the notebook, and report the residual exposure per pass with the Trial QA readiness. ' + VEGA

return {
  thresholds: TH,
  summary: { divergences: DIVS.length, judges: out.filter(o => o && o.r).length, add_test: adds.map(p => p.key), left: left.map(p => p.key), review },
  divergences: per,
  bar: { orion_passes_before: orionBefore.length, orion_passes_after: orionAfter.length, vega_passes_before: vegaBefore.length, vega_passes_after: vegaAfter.length, orion_floor: FLOOR, notes: barNotes },
  residual_exposure: residual,
  new_test_risk: newTestRisk,
  next,
}
