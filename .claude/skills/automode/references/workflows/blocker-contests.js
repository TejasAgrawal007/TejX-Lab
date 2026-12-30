export const meta = {
  name: 'blocker-contests',
  description: 'Drafts and adversarially checks blocker contests for graded runs flagged with an environment blocker or an unfair-test verdict: one analyst per run gathers the facts and drafts a paste-ready note, one Trial-QA-style skeptic per draft tries to refute it and returns a revised note',
  whenToUse: 'When a graded run\'s blocker is a grader error on a grounded test and no tests-only push is planned. Not for a FAIL_TEST_BROKEN your own guard caused: repair that by a tests-only push and a re-eval. Local and free: no Shipd command, no push, nothing filed.',
  phases: [
    { title: 'Analyze', detail: 'one analyst per flagged run: failing cases, real behaviour, prompt grounding, rebuttals, weaknesses, a draft note' },
    { title: 'Verify', detail: 'one Trial-QA-style skeptic per draft: check every fact, refute, revise the note' },
  ],
}

// Template. README.md beside this file has the table row and the "blocker-contests.js" section. The measured story is
// lesson 2 of the gVisor #2746 case file, ../approved-gvisor-2746.md#2-three-contests-were-drafted-and-filed-and-the-re-eval-made-them-moot
// example: the gVisor #2746 drive (approved 11 Dec 2026), run wf_d92ffa1e-24c. Its script hard-coded the inputs below.
//
// The record. Three of four Orion runs were flagged with an environment blocker. The user asked for contests at 09:35:40,
// before Trial QA. This workflow ran from 09:43 to about 09:59, about 16 minutes, and returned three notes of 241, 240 and
// 239 words, each opening with "The FAIL is correct, and the environment blocker is not real." The user filed them at
// 10:03:21 and 10:04:21. Orion #1's note landed on Orion #4's run, and Orion #1 has no blockerContest. noEnvBlocker went
// from 3/4 flagged to 1/4; fair still read FAIL with 3 runs flagged while Trial QA round 1 ran. Contest 3 had conceded a
// harness defect, and Trial QA round 1 failed on exactly that rule. A tests-only repair and the re-eval then cleared fair
// and noEnvBlocker, and the contests were moot.
//
// Rules from that record:
//   - A FAIL_TEST_BROKEN that your own guard caused is not contested. Make the tests-only push, replay every graded run,
//     and ask the user to fire the re-eval before the first Trial QA. The analyst sets contest_advised=false for it.
//   - When a tests-only push is coming anyway, the contests are not needed: the re-eval replaces the flagged runs.
//   - Head each note with one line naming its run label and run ID, one note per block (the script builds the block).
//     After the user files them, read each run's blockerContest.note back with `runs view --json` and report any mismatch
//     before Trial QA is fired.
//
// Standing rules (README.md, "Standing rules the templates keep"):
//   - Local and free: no shipd or platform olympus.sh command, no push, nothing fired or filed, nothing written outside
//     scratch. The user files every contest, fires every rollout, re-eval and Trial QA, and is the only one who submits.
//     Never contact the Shipd team.
//   - Vega has no cap. A contest argues a FAIL is correct; it never argues a correct pass is wrong.
//
// args (a JSON object, not a string):
//   notebook        the challenge notebook directory (read-only; history, real-system measurements, Test Quality rounds)
//   problemId       the kh7 problem ID (context only)
//   repoDir         a checkout of the repository at the pin (read-only)
//   description     the task prompt the solvers saw (Description.md)
//   tests           the hidden test patch the runs were graded on
//   solution        the reference solution patch
//   runs            [{ key, id, label, artifacts?, patch?, brief, alt? }]: one per flagged run. key, a short unique name;
//                   artifacts, the run's downloaded artifact directory (eval-result.json, junit files, solution patch, test
//                   log); patch, its solution patch when not in artifacts; brief, neutral facts (the verdict, the counts,
//                   the failing cases, the grader's argument and blocker type, what to find out); alt, optional: a second
//                   outcome that needs its own note (the record's Orion #4 brief asked for one note per replay outcome)
//   passes          optional: [{ id, label, patch }], runs that passed in the same image and prompt, for comparison
//   facts           optional: verified background every agent gets (where the real behaviour was measured, which Test
//                   Quality round read which requirement from the prompt)
//   oracle          optional: how to settle the real behaviour (a spec, a reference implementation, named functions of a
//                   real system). Cite function names, not unverified line numbers.
//   precedent       optional: contests on record and their outcomes, quoted or as file paths (default: the automode case
//                   files approved-invokeai-7518.md lesson 5 and approved-apicurio-10059.md)
//   allowRuns       optional, default false: when true the analysts may build and run tests under <scratch>/<key>/.
//                   The record's agents ran nothing (another job held the CPU).
//   words           optional: [min, max] target for a note, default [150, 230]. The record's notes came out at 239-241.
//   scratch         optional: work root (default /tmp/blocker-contests); run key writes only under <scratch>/<key>/.
//
// Cost: two agents per run, an analyst and a skeptic. The record: 3 runs, 6 agents, about 16 min wall.
// Codex, or a session without a workflow tool: README.md, "blocker-contests.js", says how to run the passes by hand.
//
// example (gVisor #2746, paths shortened; brief texts abridged):
//   { notebook: '<nb>/gvisor-2746', problemId: 'kh75z63mjwsxxh565nkjng1agd8kr7vh', repoDir: '<scratch>/gvisor',
//     description: '<ws>/live/description.md', tests: '<ws>/live/test.patch', solution: '<ws>/live/solution.patch',
//     runs: [ { key: 'orion1', id: 'rd74sgmzk9hh0twx3sqgr461zn8kxjfs', label: 'Orion #1',
//               artifacts: '<ws>/runs/rd74sgmzk9hh0twx3sqgr461zn8kxjfs/rd74sgmzk9hh0twx3sqgr461zn8kxjfs',
//               brief: 'FAIL_UNDOCUMENTED_REQUIREMENT, 66/66 baseline, 118/119 new. It fails two cases of
//                       TestPacketFilterPayloadOffsetOfMalformedFrames88db5c14 that expect SKF_AD_PAY_OFFSET 0 ...' },
//             ...orion2, orion4 (with alt) ],
//     passes: [ { id: 'rd7e2853b9j47w02bej9as6p818kwh8h', label: 'Orion #3', patch: '<ws>/runs/rd7e.../solution-patch.patch' } ],
//     facts: 'The malformed-frame expectations were measured on native Linux 6.18 in a private netns; Test Quality later
//             passed with 0 blocking fairness issues on this suite.',
//     oracle: 'net/core/flow_dissector.c (__skb_flow_dissect, __skb_get_poff, skb_get_poff) and net/core/filter.c' }

const A = typeof args === 'string' ? JSON.parse(args) : (args || {})
function need(k) {
  if (A[k] === undefined || A[k] === null || A[k] === '') throw new Error('blocker-contests: args.' + k + ' is required (see the header)')
  return A[k]
}
const NB = need('notebook')
const PID = need('problemId')
const REPO = need('repoDir')
const DESC = need('description')
const TESTS = need('tests')
const SOL = need('solution')
const RUNS = need('runs')
if (!Array.isArray(RUNS) || !RUNS.length) throw new Error('blocker-contests: args.runs must be a non-empty array')
for (const r of RUNS) {
  if (!r || !r.key || !r.id || !r.brief) throw new Error('blocker-contests: each run needs key, id and brief')
  if (!r.artifacts && !r.patch) throw new Error('blocker-contests: run ' + r.key + ' needs artifacts or patch')
}
if (new Set(RUNS.map(r => r.key)).size !== RUNS.length) throw new Error('blocker-contests: run keys must be unique')
const PASSES = Array.isArray(A.passes) ? A.passes : []
const FACTS = A.facts || ''
const ORACLE = A.oracle || 'none given. Settle real behaviour from the notebook\'s measurements, the target system\'s documentation and the upstream tests, and say plainly when a claim is unverified.'
const PRECEDENT = A.precedent || 'the automode case files approved-invokeai-7518.md (lesson 5: a 202-word contest Trial QA upheld) and approved-apicurio-10059.md (two contested FAIL_UNDOCUMENTED_REQUIREMENT flags came back FAIL_VERIFIED), under the installed skills\' automode/references/'
const ALLOW_RUNS = A.allowRuns === true
const WORDS = Array.isArray(A.words) && A.words.length === 2 ? A.words : [150, 230]
const SCR = A.scratch || '/tmp/blocker-contests'

const COMMON = `Context: Shipd Olympus problem ${PID}. Graded runs were flagged by their graders (fault=problem, an environment blocker, or an unfair-test verdict).
The author may CONTEST each flag from the run page with a free-text note. Trial QA then re-rules the run: FAIL_VERIFIED (a correct fail) or FAIL_UNFAIR_TEST (an unfair fail, which fails Trial QA).
A contest must convince a careful Trial QA reviewer that (1) the run's FAIL is a correct grade under the task prompt, and (2) the blocker claim is wrong.

Files (READ-ONLY. Do not modify anything, push, or call the shipd CLI or any platform olympus.sh command${ALLOW_RUNS ? '' : '. Do not run builds or tests'}):
- Task prompt the solvers saw: ${DESC}
- Hidden tests: ${TESTS}
- Reference solution: ${SOL}
- Repository checkout at the pin: ${REPO}
- Author notebook (history, real-system measurements, Test Quality rounds): ${NB}
${PASSES.length ? '- Passing runs in the same image and prompt:\n' + PASSES.map(p => `  ${p.label || p.id} (${p.id}): ${p.patch}`).join('\n') + '\n' : ''}- Precedent contests and outcomes: ${PRECEDENT}
Real behaviour: ${ORACLE}
${FACTS ? `Verified facts:\n${FACTS}\n` : ''}
Writing rules for any contest text: plain English, short sentences, no em dashes (use commas, colons or periods), no hype, no hedging words like "arguably". Be concrete: name the test, the cases, the expected and returned values, and quote the prompt sentences verbatim from the task prompt. Never claim something you did not verify in the files. Target ${WORDS[0]}-${WORDS[1]} words.
`

const ANALYSIS_SCHEMA = {
  type: 'object',
  properties: {
    run: { type: 'string' },
    contest_advised: { type: 'boolean', description: 'false when the blocker is a real defect of the tests or the harness (for example a guard that rejects legitimate code): such a run is repaired by a tests-only push and a re-eval, not contested' },
    contest_advised_reason: { type: 'string' },
    failing_cases: { type: 'array', items: { type: 'string' }, description: 'each failing case: name, input, expected value, what the run returned and the code path that produced it (file:line in the run patch)' },
    run_behaviour_elsewhere: { type: 'string', description: 'how the run handles the analogous cases it PASSED, with code refs' },
    real_behaviour: { type: 'string', description: 'what the real system does for these cases and why; say whether the notebook records it as measured' },
    prompt_grounding: { type: 'array', items: { type: 'string' }, description: 'verbatim prompt sentences that ground the expectation, each with one line on how' },
    grader_arguments: { type: 'array', items: { type: 'string' } },
    rebuttals: { type: 'array', items: { type: 'string' } },
    weaknesses: { type: 'array', items: { type: 'string' }, description: 'honest weak points a Trial QA reviewer could use against the contest' },
    p_trial_qa_upholds: { type: 'number', description: 'probability 0-1 that Trial QA rules this run FAIL_VERIFIED (contest upheld)' },
    contest_note: { type: 'string', description: 'the paste-ready contest text' },
    contest_note_if_alt: { type: 'string', description: 'only when the brief names an alternative outcome: the note for that outcome; empty otherwise' },
  },
  required: ['run', 'contest_advised', 'contest_advised_reason', 'failing_cases', 'real_behaviour', 'prompt_grounding', 'grader_arguments', 'rebuttals', 'weaknesses', 'p_trial_qa_upholds', 'contest_note'],
}

const VERDICT_SCHEMA = {
  type: 'object',
  properties: {
    run: { type: 'string' },
    factual_errors: { type: 'array', items: { type: 'string' }, description: 'each claim in the note that is false or unverified, with the evidence' },
    strongest_counterargument: { type: 'string' },
    would_uphold: { type: 'boolean', description: 'as Trial QA, would you rule this run FAIL_VERIFIED after reading the note?' },
    p_uphold: { type: 'number' },
    required_changes: { type: 'array', items: { type: 'string' } },
    revised_note: { type: 'string', description: 'the note with every required change applied, under the same writing rules' },
    revised_note_if_alt: { type: 'string', description: 'the alternative note revised the same way; empty when there is none' },
  },
  required: ['run', 'factual_errors', 'strongest_counterargument', 'would_uphold', 'p_uphold', 'required_changes', 'revised_note'],
}

const where = r => [r.artifacts ? `artifacts ${r.artifacts}` : '', r.patch ? `solution patch ${r.patch}` : ''].filter(Boolean).join('; ')

phase('Analyze')
const results = await pipeline(
  RUNS,
  r => agent(`${COMMON}
${ALLOW_RUNS ? `Write only under ${SCR}/${r.key}/.\n` : ''}
Your run: ${r.label || r.key} (${r.id}); ${where(r)}.
${r.brief}
${r.alt ? `\nAlternative outcome that needs its own note (contest_note_if_alt): ${r.alt}\n` : ''}
Return the structured analysis. Be exact and adversarial with yourself: list real weaknesses, do not oversell. If the blocker is a real defect of the tests or the harness, set contest_advised=false and say so.`, { label: `analyze:${r.key}`, phase: 'Analyze', schema: ANALYSIS_SCHEMA }),
  (a, r) => a && agent(`${COMMON}
You are a skeptical Trial QA reviewer for run ${r.id} (${where(r)}). The author drafted the contest note below. Try hard to REFUTE it: check every factual claim against the files (prompt, tests, run patch, junit, eval-result, reference), look for any prompt reading under which the run's behaviour is a valid implementation, and decide whether you would rule the run FAIL_VERIFIED (a correct fail) or FAIL_UNFAIR_TEST. Then write a revised note that fixes every error and answers your strongest counterargument without overclaiming.

Analyst findings (JSON):
${JSON.stringify(a)}

Contest note under review:
${a.contest_note}
${a.contest_note_if_alt ? '\nAlternative note (other outcome):\n' + a.contest_note_if_alt : ''}`, { label: `verify:${r.key}`, phase: 'Verify', schema: VERDICT_SCHEMA })
    .then(v => ({ key: r.key, analysis: a, verdict: v }), e => ({ key: r.key, analysis: a, error: String(e) })),
)

const wc = s => (s || '').trim() ? s.trim().split(/\s+/).length : 0
const rows = RUNS.map(r => {
  const out = (Array.isArray(results) ? results.find(x => x && x.key === r.key) : null) || {}
  const a = out.analysis || null
  const v = out.verdict || null
  const note = v && v.revised_note ? v.revised_note : (a ? a.contest_note : '')
  const alt = v && v.revised_note_if_alt ? v.revised_note_if_alt : (a ? a.contest_note_if_alt || '' : '')
  const head = `${r.label || r.key} (${r.id})`
  return {
    key: r.key,
    id: r.id,
    label: r.label || r.key,
    status: !a ? 'NO-ANALYSIS' : !v ? 'UNVERIFIED' : 'VERIFIED',
    contest_advised: a ? a.contest_advised : null,
    contest_advised_reason: a ? a.contest_advised_reason : '',
    p_trial_qa_upholds: a ? a.p_trial_qa_upholds : null,
    skeptic_would_uphold: v ? v.would_uphold : null,
    skeptic_p_uphold: v ? v.p_uphold : null,
    factual_errors: v ? v.factual_errors : [],
    words: wc(note),
    words_in_target: wc(note) >= WORDS[0] && wc(note) <= WORDS[1],
    paste_block: note ? head + '\n\n' + note : '',
    paste_block_if_alt: alt ? head + ' (alternative outcome)\n\n' + alt : '',
    error: out.error || '',
  }
})

const notAdvised = rows.filter(x => x.contest_advised === false).map(x => x.label)
const incomplete = rows.filter(x => x.status !== 'VERIFIED').map(x => x.label)
let next = 'Give the user each paste_block, one per block, headed by its run label and ID. The user files them from each run\'s page; no agent files a contest. After filing, read each run\'s blockerContest.note back with `runs view --json` and report any mismatch before Trial QA is fired. If a tests-only push is planned, tell the user the contests are not needed: the re-eval replaces the flagged runs.'
if (notAdvised.length) next = 'Do not contest ' + notAdvised.join(', ') + ': the analyst found a real defect of the tests or the harness. Repair it by a tests-only push on the user\'s word, replay every graded run, and ask the user to fire the re-eval before the first Trial QA. ' + next
if (incomplete.length) next = 'Rerun or settle by hand: ' + incomplete.join(', ') + ' (no analysis or no skeptic verdict). ' + next

return {
  summary: { runs: rows.length, verified: rows.filter(x => x.status === 'VERIFIED').length, not_advised: notAdvised, word_target: WORDS },
  rows,
  results,
  next,
}
