export const meta = {
  name: 'lever-research',
  description: 'Route research when Orion is over its cap: one hunter per route family measures fair levers, adversarial judges try to refute the best, one costed plan with the free fairness calibration as its first gate',
  whenToUse: 'When Orion solves more than 1 in 4 and the tests-only hunt is dry. Research only: nothing is pushed or fired; the plan goes to the user.',
  phases: [
    { title: 'Hunt', detail: 'one hunter per route family, with local probes and the oracle' },
    { title: 'Judge', detail: 'adversarial fairness and difficulty review of the top levers' },
    { title: 'Plan', detail: 'one costed, ordered plan with odds, gated on the free calibration' },
  ],
}

// Template. README.md beside this file has the when, the args, the cost and the record.
// example: the gVisor #13688 drive (accepted 8 Dec 2026); measured numbers in ../approved-gvisor-13688.md.
//
// args (a JSON object, not a string):
//   notebook     the challenge notebook directory (read-only; its handoff.md is the history)
//   pin          the pinned base commit
//   repoDir      a checkout of the repository (read-only)
//   description  the live prompt
//   solution     the reference solution patch
//   tests        the live hidden test patch
//   runs         [{ id, model: 'orion' | 'vega', status: 'pass' | 'fail', patch, note? }] the graded runs; status is the
//                run's result on the live (or candidate) hidden tests as replayed locally (olympus.sh replay --all),
//                not the platform verdict (put that in note)
//   arm          the probe harness: a shell template with {arm} {patch} {tests} (shadow-panel's contract, README.md)
//   oracle       optional: how to settle the real behaviour
//   costs        optional: the live prices (re-eval, a fresh cohort, the quality checks, Trial QA), read from the record
//   verdicts     optional: paths of platform verdicts to learn from (a Test Quality blocking report, Trial QA findings)
//   established  optional: what is already measured (fuzzers, panels, replays) so hunters do not redo it
//   routes       optional: keys picked from the four families below, or [{ key, prompt }]
//   topK         optional: how many levers the judges review (default 4)
//   widening     optional, default false: true only when the user's own ask allows expanding the problem (a new entry
//                point, backend, subsystem or feature; automode's guardrail bans it otherwise). When false, widening
//                ideas come back as dead ends, never as levers or plan steps
//   scratch      optional: work root (default /tmp/lever-research); hunter k writes only under <scratch>/<k>/
//
// example (gVisor #13688): runs = the 4 Orion and 4 Vega patches of the first cohort (all 8 passed on the platform;
//   replayed on v17, 2 Orion still passed and were marked 'pass');
//   verdicts = ['<nb>/fp/tq-857f3ff9.json']; the plan proposed one clause (B1) gated on clause-calibration.js.

const A = typeof args === 'string' ? JSON.parse(args) : (args || {})
function need(k) {
  if (A[k] === undefined || A[k] === null || A[k] === '') throw new Error('lever-research: args.' + k + ' is required (see the header)')
  return A[k]
}
const NB = need('notebook'), PIN = need('pin'), REPO = need('repoDir'), DESC = need('description')
const SOL = need('solution'), TESTS = need('tests'), RUNS = need('runs'), ARM = need('arm')
for (const ph of ['{arm}', '{patch}', '{tests}']) {
  if (!String(ARM).includes(ph)) throw new Error('lever-research: args.arm must contain ' + ph)
}
if (!Array.isArray(RUNS) || !RUNS.some(r => r.model === 'orion')) throw new Error('lever-research: args.runs needs the graded Orion runs')
const SCR = A.scratch || '/tmp/lever-research'
const TOPK = A.topK || 4
const runList = RUNS.map(r => `  ${r.model} ${r.id} ${r.status}: ${r.patch}${r.note ? ' - ' + r.note : ''}`).join('\n')

const CONTEXT = `
You are helping decide how to bring a Shipd Olympus challenge within its criteria. You report findings only.
THE GOAL: a FAIR hidden test set (and, only if needed, a changed task prompt) under which Orion solves at most 1 of 4
runs, while at least one run of Orion or Vega still solves it.
Standing rules: only Orion is capped (at most 25 % of its runs), and only Orion's runs carry the 256K sequence-length
bar: every Orion solve, or every Orion run when only Vega solves. A lever that ends Orion runs early can fail that row.
Vega has no cap: any number of Vega passes is fine, and a correct Vega pass is never targeted
(7 Dec 2026). A lever that makes a correct Vega pass fail is discarded. The user fires every rollout, re-eval and
Trial QA. Never run a Shipd or olympus.sh platform command, never push, never edit the notebook, the deliverables or
${REPO}. The Dockerfile stays frozen.
Checks that judge fairness: Test Quality runs the hidden tests WITHOUT the reference and blocks any test that rejects
correct code or checks a requirement the prompt does not ask for (it cannot be contested). Task Prompt Quality judges
the prompt (at most 400 words, one coherent ask, clear, not a directive list). Solution Quality checks the reference on
realistic inputs. Trial QA reviews every graded run: a fail caused by an unfair test fails the problem.
Costs: ${A.costs || 'read the live prices in ' + NB + '/handoff.md; never guess one. When only the patches change, a re-eval re-grades the stored runs; a prompt change ends the re-eval offer and needs a fresh cohort (since 9 Dec 2026: 4 Orion, 64, + 20 a Vega run only when Orion has no solve), the quality checks again and Trial QA.'}

Files (read, never modify):
- Live prompt: ${DESC}. History and every measurement so far: ${NB}/handoff.md.
- Reference: ${SOL}. Live hidden tests: ${TESTS}. Pin ${PIN}, checkout ${REPO} (read with git show ${PIN}:<path>).
- The graded runs (each a full solution written under the CURRENT prompt):
${runList}
${A.verdicts ? '- Platform verdicts to learn from (their fairness logic is the bar; do not repeat their findings): ' + [].concat(A.verdicts).join(', ') + '\n' : ''}${A.established ? 'Already established (do not redo): ' + A.established + '\n' : ''}
Tools: the probe harness '${ARM}' ({arm} a unique run name starting with your hunter key, {patch} a solution patch or
'-' for the pin, {tests} the live tests plus your probe patch). Oracle for real behaviour: ${A.oracle || 'none given; say when a claim is unverified'}.
Work only under ${SCR}/<your key>/. Keep the number of harness runs reasonable.

Fairness bar (decisive): a hidden test is fair when a sentence of the (current or proposed) prompt plainly asks for the
behaviour it checks, the behaviour is what the real system does, and a correct solution of that prompt cannot pass while
violating it. A pre-existing quirk the prompt leaves as it was is unfair to test, even where the real system differs.
Every risky test or clause a plan adds goes through the free calibration (clause-calibration.js: blind judges with a
known-unfair control) before any push.
Widening (a new entry point, backend, subsystem or unsupported feature): ${A.widening ? "the user's ask allows it; label each such lever and cost it" : "not allowed: the user has not asked to expand the problem; report such ideas as dead ends, never as levers"}.
`

const FAMILIES = [
  { key: 'tests-only', prompt: `ROUTE: NO PROMPT CHANGE (the re-eval route). Find behaviour INSIDE the current prompt's scope where the REAL
system differs from what the passing Orion runs do. Earlier hunts usually compared the runs with the reference; compare
them with the real system. If the reference is wrong there too, the fix is reference + test, still a lever when a correct
reading of the current prompt requires it. Read each passing Orion patch line by line for paths it does NOT touch that
the reference does (or the reverse) and probe exactly those. Report only levers you measured; if none exists, say so
plainly with the evidence.` },
  { key: 'prompt-subtraction', prompt: `ROUTE: PROMPT SUBTRACTION (fresh cohort). automode's 2emh lets a prompt lose scaffolding it leaked (a prescribed
strategy, named internals, a step list) and forbids hiding information: never remove or blur a sentence a hidden test
relies on. Design a rewritten prompt (at most 400 words, natural user voice, one coherent ask, keeps the concrete
example) that removes such scaffolding while keeping EVERY hidden test fairly grounded. For each piece of scaffolding you would drop: show that every sentence a
hidden test relies on stays word for word, and estimate how likely a fresh Orion run is to miss the ask once it is gone. Use the Orion patches as evidence:
is there code that exists only because the prompt said so? Judge whether Vega would still solve it at least sometimes
(both models failing everything is rejected as too hard). Give the exact proposed prompt text.` },
  { key: 'one-clause', prompt: `ROUTE: ADJACENT ASKED-FOR BEHAVIOUR VIA ONE CLAUSE (fresh cohort). Find behaviour inside the issue's subject
where the real system (the oracle) differs from what the passing Orion designs do, that a test can check but the current
prompt does not ask for yet - typically a test a fairness check blocked as "a case the request leaves as it was". Under
the current prompt those passes are correct; a clause only changes what fresh runs are asked. Propose ONE natural clause,
in a sentence the prompt already has, that asks for what the real system already does there, so a user of this feature
would plainly be asking for it. Verify the real behaviour on the oracle, what the reference must do, and which graded
runs fail the test (measured, per patch). Count the Vega patches it fails: it must fail none that are correct under the prompt they were written for.` },
  { key: 'expansion', prompt: `ROUTE: PROMPT EXPANSION (fresh cohort, a bigger reference). Look for paths or adjacent rules of the same feature
that the repository gets wrong or does not support at the pin, where one more natural sentence could fairly ask for it
and the prompt stays ONE coherent ask. For each: the exact sentence, real-system evidence (oracle where possible), the
traps a strong solver would likely miss, the reference work (files, size), dedup risk (an upstream issue or PR for it),
and probe evidence on the graded patches where meaningful (they were not asked for it, so they mostly show the pin; say
so). Estimate fresh-Orion failure honestly: an explicitly requested, mechanical change is usually implemented correctly
by Orion; only subtle traps fail it. Stay inside the small-problem guardrail: deepen the same feature in place. A new
entry point, backend, subsystem or unsupported feature is widening; ${A.widening ? "the user's ask allows it here: say which each lever is" : "it is not allowed here: report it as a dead end"}.` },
]
const HUNTERS = !A.routes ? FAMILIES : A.routes.map(r => typeof r === 'string' ? FAMILIES.find(f => f.key === r) : r).filter(Boolean)
if (!HUNTERS.length) throw new Error('lever-research: no routes (unknown keys in args.routes?)')

const LEVER = {
  type: 'object',
  properties: {
    id: { type: 'string', description: 'short kebab-case id' },
    route: { type: 'string' },
    summary: { type: 'string' },
    prompt_change: { type: 'string', description: 'exact sentences to add, remove or replace, or "none"' },
    hidden_tests: { type: 'string', description: 'what the new or changed tests check, concretely' },
    real_evidence: { type: 'string', description: 'what the real system does and how you know (oracle run, source)' },
    pin_and_reference: { type: 'string', description: 'pin behaviour, reference behaviour, what the reference must change' },
    probe_results: { type: 'string', description: 'per patch: pin, reference, each graded run -> pass/fail/not run; which numbers are measured, which inferred' },
    vega_patches_failed: { type: 'number', description: 'graded Vega patches the new tests fail (measured)' },
    vega_failures_are_wrong_passes: { type: 'boolean', description: 'true only if every Vega patch it fails is wrong under the CURRENT prompt, shown by a grounded probe' },
    orion_fail_per_run: { type: 'number', description: '0..1 that a run fails (fresh Orion under the proposed prompt; graded runs when the prompt is unchanged)' },
    vega_solve_per_run: { type: 'number', description: '0..1 that a fresh Vega run still solves the whole task' },
    test_quality_block_risk: { type: 'number' },
    prompt_quality_risk: { type: 'number', description: '0 if the prompt is unchanged' },
    cost_tokens: { type: 'number' },
    evidence_strength: { type: 'string', enum: ['measured', 'partly-measured', 'reasoned'] },
    caveats: { type: 'string' },
  },
  required: ['id', 'route', 'summary', 'prompt_change', 'hidden_tests', 'real_evidence', 'pin_and_reference', 'probe_results', 'vega_patches_failed', 'vega_failures_are_wrong_passes', 'orion_fail_per_run', 'vega_solve_per_run', 'test_quality_block_risk', 'prompt_quality_risk', 'cost_tokens', 'evidence_strength', 'caveats'],
}
const HUNT = {
  type: 'object',
  properties: { levers: { type: 'array', items: LEVER }, dead_ends: { type: 'array', items: { type: 'string' }, description: 'ideas checked and rejected, with the reason' } },
  required: ['levers', 'dead_ends'],
}

phase('Hunt')
const hunts = await pipeline(HUNTERS, h => agent(CONTEXT + '\nYOUR KEY: ' + h.key + '\nYOUR ASSIGNMENT:\n' + h.prompt + '\n\nMeasure where you can. Return levers (possibly none) and dead ends.', { label: 'hunt:' + h.key, phase: 'Hunt', schema: HUNT }))

const all = [], dropped = []
hunts.forEach((h, i) => {
  if (!h) return
  for (const l of h.levers) {
    const lever = { ...l, hunter: HUNTERS[i].key }
    if (l.vega_patches_failed > 0 && !l.vega_failures_are_wrong_passes) dropped.push(lever.id + ': fails ' + l.vega_patches_failed + ' correct Vega pass(es)')
    else all.push(lever)
  }
})
const deadEnds = hunts.flatMap((h, i) => h ? h.dead_ends.map(d => HUNTERS[i].key + ': ' + d) : [])
log(`${all.length} lever(s); ${dropped.length} dropped for targeting a correct Vega pass; ${deadEnds.length} dead end(s)`)

const rank = l => (l.orion_fail_per_run || 0) * (1 - (l.test_quality_block_risk || 0)) * (1 - (l.prompt_quality_risk || 0)) * Math.min(1, (l.vega_solve_per_run || 0) + 0.3)
const ranked = all.slice().sort((a, b) => rank(b) - rank(a))
const top = ranked.slice(0, TOPK)
if (ranked.length > TOPK) log(`judging the top ${TOPK} of ${ranked.length}; not judged: ${ranked.slice(TOPK).map(l => l.id).join(', ')}`)

phase('Judge')
const VERDICT = {
  type: 'object',
  properties: {
    id: { type: 'string' },
    test_quality_would_block: { type: 'number' },
    test_quality_reasoning: { type: 'string', description: 'written as Test Quality would' },
    prompt_quality_would_block: { type: 'number' },
    orion_fail_per_run: { type: 'number', description: 'your skeptical estimate' },
    vega_solve_per_run: { type: 'number' },
    claims_verified: { type: 'string', description: 'which factual claims you re-checked (oracle, probe, source) and what you found' },
    fatal_flaws: { type: 'string' },
    verdict: { type: 'string', enum: ['viable', 'viable-with-changes', 'not-viable'] },
    required_changes: { type: 'string' },
  },
  required: ['id', 'test_quality_would_block', 'test_quality_reasoning', 'prompt_quality_would_block', 'orion_fail_per_run', 'vega_solve_per_run', 'claims_verified', 'fatal_flaws', 'verdict', 'required_changes'],
}
const judged = (await parallel(top.map(l => () => agent(CONTEXT + `\nYOUR KEY: judge-${l.id}\nYOU ARE AN ADVERSARIAL JUDGE. A hunter proposes this lever:\n${JSON.stringify(l, null, 2)}\n\n` +
  'Try to REFUTE it on two fronts. (1) Fairness: play Test Quality (and Task Prompt Quality if the prompt changes) as strictly as the platform verdicts on record. ' +
  '(2) Difficulty: assume Orion is very strong and reads the code and the real-system semantics carefully; argue why a fresh Orion run would get this RIGHT. ' +
  'Re-check the key factual claims yourself (rerun an oracle check or a probe if it is cheap; read the source). Default to skepticism when unsure.',
  { label: 'judge:' + l.id, phase: 'Judge', schema: VERDICT })))).filter(Boolean)

phase('Plan')
const PLAN = {
  type: 'object',
  properties: {
    recommendation: { type: 'string', description: 'one paragraph: what to do, or that nothing reaches the bar and why' },
    plan_steps: { type: 'array', items: { type: 'string' } },
    calibration: { type: 'string', description: 'the clause-calibration args: candidate test(s), in-scope and known-unfair controls, the prompt with the clause; "none" only if nothing risky is added' },
    prompt_text: { type: 'string', description: 'full proposed prompt if it changes, else "unchanged"' },
    tests_to_add_or_change: { type: 'string' },
    reference_changes: { type: 'string' },
    p_orion_at_most_1_of_4: { type: 'number' },
    p_at_least_one_solve: { type: 'number' },
    p_test_quality_passes: { type: 'number' },
    total_cost_tokens: { type: 'number' },
    alternatives_ranked: { type: 'array', items: { type: 'string' } },
    biggest_risks: { type: 'array', items: { type: 'string' } },
    honest_bottom_line: { type: 'string', description: 'if the odds are poor, say so plainly and whether abandoning is better' },
  },
  required: ['recommendation', 'plan_steps', 'calibration', 'prompt_text', 'tests_to_add_or_change', 'reference_changes', 'p_orion_at_most_1_of_4', 'p_at_least_one_solve', 'p_test_quality_passes', 'total_cost_tokens', 'alternatives_ranked', 'biggest_risks', 'honest_bottom_line'],
}
const plan = await agent(CONTEXT + `\nYOU WRITE THE PLAN. Levers from the hunters:\n${JSON.stringify(all, null, 2)}\n\nAdversarial verdicts on the top ones:\n${JSON.stringify(judged, null, 2)}\n\nDropped (they target a correct Vega pass; never revive them):\n${JSON.stringify(dropped, null, 2)}\n\nDead ends:\n${JSON.stringify(deadEnds, null, 2)}\n\n` +
  'Read the dead ends too: a dead end plus a check\'s blocking reason can make a lever (a test a check blocked as not asked for may become a fair test when one natural clause asks for what the real system does there, inside the issue\'s subject). Combine independent levers. ' +
  'Compute P(Orion <= 1 of 4) from per-run failure estimates (binomial; state the number used, trusting the judges\' skeptical numbers over the hunters\'), P(at least one solve among 4 Orion, then up to 4 single Vega runs only if Orion has none), and the cost from the live prices (64 for 4 Orion, + 20 a Vega run until the first Vega solve). ' +
  'Step 0 is the free calibration (clause-calibration.js) of every risky test or clause, GO only at candidate FAIR >= 5/6 with mean P(unfair) <= 0.35, the known-unfair control UNFAIR on every judge, and Task Prompt Quality lenses >= 2/3; NO-GO stops the route. Step 1 is showing the plan, with the calibration result, to the user and waiting. ' +
  'Then, on the user\'s word, one upload and the stale checks by the 24 Nov 2026 rule: an active failing target (such as the Test Quality block a clause answers) is rerun first, with only the stale prerequisite Shipd requires to unlock it; from an all-green board each stale check runs once in order (Task Prompt Quality, Verify Solution, Solution Quality, Test Quality, then the rest). Rollouts, re-evals and Trial QA are the user\'s to fire: report readiness, the exact mix and the price, then wait. ' +
  'Never put a widening lever in plan_steps unless the context says the user allows it. ' +
  'Cheapest viable route first. If the best route is under about 35 %, say so plainly and put abandoning beside it with both costs; advise abandoning outright only when the calibration would read NO-GO or no route keeps the correct Vega passes green. Concrete steps, no fluff.',
  { label: 'plan', phase: 'Plan', schema: PLAN })
if (!plan) log('the plan agent returned nothing (skipped or died): rerun with resumeFromRunId; the hunts and judges are cached')

return {
  plan,
  judged,
  levers: all.map(l => ({ id: l.id, hunter: l.hunter, route: l.route, rank: Math.round(rank(l) * 1000) / 1000, orion_fail_per_run: l.orion_fail_per_run, tq_risk: l.test_quality_block_risk, vega_patches_failed: l.vega_patches_failed, evidence: l.evidence_strength })),
  dropped,
  deadEnds,
}
