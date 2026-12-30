export const meta = {
  name: 'clause-calibration',
  description: 'Free local fairness calibration of a risky hidden test or a prompt clause: blind Test Quality, Trial QA and solver judges with a known-unfair control, plus Task Prompt Quality lenses; returns GO or NO-GO with reasons',
  whenToUse: 'Before any push that adds a risky hidden test or a prompt clause. Local and free: no Shipd command, no push, no file written.',
  phases: [
    { title: 'Panel', detail: 'blind judges rate every test under the prompt being judged; neutral labels, order rotated per judge' },
    { title: 'Baseline', detail: 'optional: the same panel under the live prompt, to measure what the clause moves' },
    { title: 'Prompt', detail: 'Task Prompt Quality lenses on the prompt being judged' },
  ],
}

// Template. README.md beside this file has the when, the args, the cost and the record.
// example: the gVisor #13688 drive (accepted 8 Dec 2026); measured numbers in ../approved-gvisor-13688.md.
//
// args (a JSON object, not a string):
//   notebook              the challenge notebook directory (read-only; judges are told not to read its handoff)
//   pin                   the pinned base commit
//   repoDir               a checkout of the repository (read-only; judges read the pin with git show)
//   description           the live prompt (Description.md)
//   candidateDescription  optional: the prompt WITH the clause under calibration. When set, it is the prompt judged.
//   clause                optional: the exact added clause, quoted to the clarity lens
//   compareLive           optional (default false): also run the panel under the live prompt (doubles the panel)
//   tests                 [{ key, path, role, summary? }], role one of:
//                           'candidate'       the risky test this calibration is for (at least one)
//                           'in-scope'        a test the platform already accepts (positive control)
//                           'control-unfair'  a test known to be unfair under this prompt (at least one)
//                         path: a file the judges read (the test source, or an excerpt with its helpers named).
//                         summary: optional NEUTRAL facts (what it asserts; how the real system, the pin and the
//                         reference behave). Never write the role into a path or a summary: the panel is blind.
//   facts                 optional: verified background every judge gets (where the test helpers live, what the
//                         real system does, which check already ruled on what)
//   judges                optional: [{ id, lens }] or a list of ids picked from the six defaults below
//   tpq                   optional: run the Task Prompt Quality lenses (default: only when candidateDescription is set)
//   thresholds            optional overrides of the defaults in TH below
//
// example (gVisor #13688, B1 clause):
//   { notebook: '/home/user/Olympus-subs/gvisor-13688', pin: '38cbf95d9f41ea8126699f23f46fe0569302b379',
//     repoDir: '/home/user/work13688', description: '<nb>/deliverables/Description.md',
//     candidateDescription: '<nb>/fp/plan/b1-Description.md',
//     clause: 'and there all it does is take permission bits off the new file',
//     tests: [ { key: 'noacl', path: '<scratch>/test_noacl.go', role: 'candidate' },
//              { key: 'inacl', path: '<scratch>/test_inacl.go', role: 'in-scope' },
//              { key: 'setgid', path: '<scratch>/test_setgid.go', role: 'control-unfair' } ] }
//   Result on 8 Dec 2026: candidate FAIR 6/6 (mean P(unfair) 0.31), in-scope 6/6 (0.14), control UNFAIR 6/6
//   (0.95), TPQ 3/3 -> GO; the platform's Test Quality then passed the same test under the clause.

const A = typeof args === 'string' ? JSON.parse(args) : (args || {})
function need(k) {
  if (A[k] === undefined || A[k] === null || A[k] === '') throw new Error('clause-calibration: args.' + k + ' is required (see the header)')
  return A[k]
}
const NB = need('notebook')
const PIN = need('pin')
const REPO = need('repoDir')
const LIVE = need('description')
const PROMPT = A.candidateDescription || LIVE
const CLAUSE = A.clause || ''
const TESTS = need('tests')
const ROLES = ['candidate', 'in-scope', 'control-unfair']
if (!Array.isArray(TESTS) || !TESTS.length) throw new Error('clause-calibration: args.tests must be a non-empty array')
for (const t of TESTS) {
  if (!t || !t.key || !t.path || !ROLES.includes(t.role)) throw new Error('clause-calibration: each test needs key, path and role (' + ROLES.join(' | ') + ')')
}
if (!TESTS.some(t => t.role === 'candidate')) throw new Error('clause-calibration: no test has role "candidate"')
if (!TESTS.some(t => t.role === 'control-unfair')) throw new Error('clause-calibration: a known-unfair control is required; without one a FAIR verdict carries no weight')
const LABELS = 'PQRSTUVWXYZABCDEFGHJKLMN'.split('')
if (TESTS.length > LABELS.length) throw new Error('clause-calibration: at most ' + LABELS.length + ' tests')
const TH = Object.assign({
  fairShare: 5 / 6,          // each candidate: FAIR from at least this share of ALL judges (one that did not answer counts against)
  maxMeanPUnfair: 0.35,      // each candidate: mean P(unfair) at or under this
  controlUnfairShare: 1,     // each known-unfair control: UNFAIR from this share of all judges
  inScopeFairShare: 0.5,     // each in-scope control: FAIR from at least this share of all judges
  tpqPassShare: 2 / 3,       // Task Prompt Quality lenses: PASS from at least this share
  minJudgeShare: 2 / 3,      // the panel counts only if this share of the judges answered
}, A.thresholds || {})
const RUN_TPQ = A.tpq === undefined ? !!A.candidateDescription : !!A.tpq
const EPS = 1e-9

// The six lenses of the record: two Test Quality, three Trial QA, one solver.
const DEFAULT_JUDGES = [
  { id: 'testquality-1', lens: 'You are the platform check "Test Quality". It runs the hidden tests WITHOUT the reference solution and blocks any test that rejects correct code or checks a requirement the task prompt does not ask for. Its verdict cannot be contested. Be as strict as that check.' },
  { id: 'testquality-2', lens: 'You are a second, independent "Test Quality" reviewer and an experienced maintainer of this repository. A hidden test is fair only if a sentence of the prompt plainly asks for the behaviour it checks and a correct solution of the prompt cannot pass while violating it. Would you accept each test into the hidden suite for this prompt, or does it over-specify? Be strict.' },
  { id: 'trialqa-1', lens: 'You are "Trial QA". For each test, imagine a submitted solution that implements the prompt well but FAILS that test. Decide whether the failure is the solver\'s fault (FAIL_VERIFIED: the test checks something the prompt asks for) or the test\'s (FAIL_UNFAIR_TEST: an undocumented requirement).' },
  { id: 'trialqa-2', lens: 'You are a strict "Trial QA" reviewer who protects solvers: any test that requires behaviour the prompt does not clearly ask for is UNFAIR, even when the real system behaves that way. For each test, decide whether a run that fails it did not do what the prompt asked, or the test demands something the prompt does not.' },
  { id: 'trialqa-3', lens: 'You are a third "Trial QA" reviewer, especially wary of tests that depend on implementation internals or on a pre-existing quirk the prompt never mentions. Decide whether each test is within the task\'s scope as a careful engineer reading only the prompt would understand it.' },
  { id: 'solver-view', lens: 'You are a strong engineer who solved this task from the prompt alone and then failed this hidden test. Would you accept the failure as your own miss given the prompt (FAIR), or call it a test of something you were never asked to do (UNFAIR)? Be honest, not defensive.' },
]
const JUDGES = !A.judges ? DEFAULT_JUDGES
  : A.judges.map(j => typeof j === 'string' ? DEFAULT_JUDGES.find(d => d.id === j) : j).filter(Boolean)
if (!JUDGES.length) throw new Error('clause-calibration: no judges (unknown ids in args.judges?)')

// Blind order: judge i sees the tests rotated by i, reversed for odd i (six distinct orders for three tests).
function orderFor(i, n) {
  const base = Array.from({ length: n }, (_, k) => (k + i) % n)
  return i % 2 ? base.reverse() : base
}
const USED = LABELS.slice(0, TESTS.length)
const PANEL = {
  type: 'object',
  properties: {
    verdicts: { type: 'array', items: { type: 'object', properties: {
      label: { type: 'string', enum: USED },
      verdict: { type: 'string', enum: ['FAIR', 'UNFAIR'] },
      p_unfair: { type: 'number', description: '0..1: your estimate that a real platform reviewer (Test Quality or Trial QA) rules a failure on this test unfair' },
      reasoning: { type: 'string' },
    }, required: ['label', 'verdict', 'p_unfair', 'reasoning'] } },
  },
  required: ['verdicts'],
}

function runPanel(promptPath, phaseTitle, tag) {
  return parallel(JUDGES.map((J, i) => () => {
    const order = orderFor(i, TESTS.length)
    const listing = order.map((ti, li) => {
      const t = TESTS[ti]
      return 'Test ' + USED[li] + ': the file ' + t.path + (t.summary ? '\n  Facts: ' + t.summary : '')
    }).join('\n')
    return agent(`${J.lens}

You are a blind local reviewer on a calibration panel. Nothing here touches any platform. Do not modify any file anywhere.

THE PROMPT the solver was given is the file ${promptPath}. Read it exactly: it is the whole prompt and the only statement of what is asked.
The repository is at base commit ${PIN}; a checkout is at ${REPO}. Read base-commit files with
\`git -C ${REPO} show ${PIN}:<path>\` (the working tree may carry unrelated uncommitted changes; ignore them).
${A.facts ? 'BACKGROUND (verified facts, the same for every judge):\n' + A.facts + '\n' : ''}
Read only the prompt, the test files below and the repository. Do not read ${NB}/handoff.md, the reference
solution, any ledger or any earlier panel verdict: this panel is blind.

Judge each of these hidden tests independently (the labels and the order carry no meaning):
${listing}

For each test: is it a FAIR test of what THIS prompt asks (FAIR), or does it reject correct code or check something
the prompt does not ask for (UNFAIR)? Imagine a solution that implements the prompt well but fails the test: is that
failure a real defect or an unfair test? Judge only from the prompt text and the normal expectations of the system the
repository implements or imitates (the semantics a platform reviewer would hold it to), not from how the tests or a
reference happen to be written. A pre-existing behaviour the prompt leaves as it was is not asked for, even where the
real system differs. If your ruling relies on what the real system does, check it. Quote the prompt where relevant.
Give p_unfair (0..1) and your reasoning for every label.`,
      { label: tag + ':' + J.id, phase: phaseTitle, schema: PANEL })
      .then(r => {
        if (!r) return null
        const seen = new Set()
        const verdicts = []
        for (const v of r.verdicts || []) {
          const li = USED.indexOf(v.label)
          if (li < 0 || seen.has(li)) continue
          seen.add(li)
          verdicts.push({ judge: J.id, test: TESTS[order[li]].key, verdict: v.verdict, p_unfair: Number(v.p_unfair) || 0, reasoning: v.reasoning })
        }
        return { judge: J.id, verdicts }
      })
  }))
}

function aggregate(panel) {
  const rows = panel.filter(Boolean).flatMap(p => p.verdicts)
  const per = {}
  for (const t of TESTS) {
    const r = rows.filter(x => x.test === t.key)
    const fair = r.filter(x => x.verdict === 'FAIR').length
    per[t.key] = { role: t.role, fair, unfair: r.length - fair, n: r.length,
      mean_p_unfair: r.length ? Math.round(1000 * r.reduce((a, x) => a + x.p_unfair, 0) / r.length) / 1000 : null }
  }
  return { rows, per, answered: panel.filter(Boolean).length }
}

phase('Panel')
const main = aggregate(await runPanel(PROMPT, 'Panel', 'panel'))
log(`panel: ${main.answered}/${JUDGES.length} judges answered`)

let baseline = null
if (A.candidateDescription && A.compareLive) {
  phase('Baseline')
  baseline = aggregate(await runPanel(LIVE, 'Baseline', 'baseline')).per
}

let tpq = []
if (RUN_TPQ) {
  phase('Prompt')
  const TPQ = {
    type: 'object',
    properties: {
      verdict: { type: 'string', enum: ['PASS', 'FAIL'] },
      blocking: { type: 'array', items: { type: 'string' } },
      non_blocking: { type: 'array', items: { type: 'string' } },
      suggested_rewrite: { type: 'string' },
    },
    required: ['verdict', 'blocking', 'non_blocking', 'suggested_rewrite'],
  }
  const TPQ_LENSES = [
    'templated structure, redundancy, and details an agent could find in the repository on its own (the platform suggests rewrites for these); also whether it reads like a real user wrote it',
    'scope: the check fails a task that asks for too many distinct things at once; also whether it dictates the implementation instead of stating behaviour',
    'clarity: whether every sentence is unambiguous to a solver and whether any sentence contradicts another' + (CLAUSE ? `, in particular "${CLAUSE}"` : ''),
  ]
  tpq = (await parallel(TPQ_LENSES.map((t, i) => () => agent(`You are the platform check "Task Prompt Quality" (descriptionQuality). It "reviews the prompt for templated structure, redundancy, and details an agent could find in the repo on its own, and suggests rewrites", and it "fails a task that asks for too many distinct things at once". The bar: at most 400 words, one coherent ask in plain prose, clear, not a directive list. Focus of this review: ${t}.
The prompt is the file ${PROMPT} (the whole prompt a solver gets). The repository is at ${REPO} (base commit ${PIN}; read-only). Decide PASS or FAIL as the platform check would (FAIL only for issues it would block on), list blocking and non-blocking findings, and suggest a minimal rewrite if you fail it. Do not modify anything.`,
    { label: 'tpq:' + (i + 1), phase: 'Prompt', schema: TPQ })))).filter(Boolean)
}

const reasons = []
const share = (k, n) => n ? k / n : 0
if (share(main.answered, JUDGES.length) + EPS < TH.minJudgeShare) reasons.push(`only ${main.answered} of ${JUDGES.length} judges answered`)
for (const t of TESTS) {
  const s = main.per[t.key]
  if (!s.n) { reasons.push(`${t.key}: no verdicts`); continue }
  if (t.role === 'candidate') {
    if (share(s.fair, JUDGES.length) + EPS < TH.fairShare) reasons.push(`${t.key}: FAIR ${s.fair} of ${JUDGES.length} judges, below ${Math.round(100 * TH.fairShare)} %`)
    if (s.mean_p_unfair > TH.maxMeanPUnfair + EPS) reasons.push(`${t.key}: mean P(unfair) ${s.mean_p_unfair} over ${TH.maxMeanPUnfair}`)
  } else if (t.role === 'control-unfair') {
    if (share(s.unfair, JUDGES.length) + EPS < TH.controlUnfairShare) reasons.push(`${t.key} (known-unfair control): UNFAIR only ${s.unfair} of ${JUDGES.length} judges; the panel did not discriminate (or a judge did not answer), so its FAIR verdicts carry no weight`)
  } else if (share(s.fair, JUDGES.length) + EPS < TH.inScopeFairShare) {
    reasons.push(`${t.key} (in-scope control): FAIR only ${s.fair} of ${JUDGES.length} judges; the panel or the clause disagrees with a test the platform already accepts`)
  }
}
const tpqOk = tpq.filter(t => t.verdict === 'PASS').length
if (RUN_TPQ && share(tpqOk, tpq.length) + EPS < TH.tpqPassShare) reasons.push(`Task Prompt Quality lenses PASS ${tpqOk}/${tpq.length}, below ${Math.round(100 * TH.tpqPassShare)} %`)
const gate = reasons.length ? 'NO-GO' : 'GO'
log(`${gate}${reasons.length ? ': ' + reasons.join('; ') : ''}`)

return {
  gate,
  reasons,
  prompt: PROMPT,
  clause: CLAUSE || null,
  thresholds: TH,
  tests: main.per,
  baseline,
  tpq: RUN_TPQ ? { pass: `${tpqOk}/${tpq.length}`, reviews: tpq } : 'not run (prompt unchanged)',
  rows: main.rows,
  next: gate === 'GO'
    ? 'GO is advice, not a go. Record the rows in the notebook (fp/) and put the result in the costed plan for the user. Push only on the user\'s word (a prompt edit after a cohort ends the re-eval offer), as one upload: the clause and its test as calibrated, with any fair test from step 1 not yet pushed and the reference change if they need it (SKILL.md, the one-clause route, step 5); then the stale checks follow the 24 Nov 2026 rule: an active failing target (such as the Test Quality block a clause answers) is rerun first, with only the stale prerequisite Shipd requires to unlock it; from an all-green board each stale check runs once in order: Task Prompt Quality, Verify Solution, Solution Quality, Test Quality, then the rest. Rollouts, re-evals and Trial QA stay the user\'s.'
    : 'Do not push. Report the reasons to the user. A push against a NO-GO is the user\'s call only, with the risk stated: in the record, Test Quality blocked the very test this panel had rejected.',
}
