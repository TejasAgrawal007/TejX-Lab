export const meta = {
  name: 'guard-review',
  description: 'Independent review of a test.sh source gate before a push: a gate lens hunts legitimate constructs the gate still rejects, a mock Trial QA lens reads the candidate test.patch as a strict reviewer, and one adversarial verifier per lens tries to refute each finding',
  whenToUse: 'Before the first push of any task whose test.sh has a source gate, and after every gate edit, before that push. Wait for it before pushing a gate change. Local and free: no Shipd command, no push.',
  phases: [
    { title: 'Review', detail: 'gate false positives (benign constructs the gate rejects); mock Trial QA on the candidate test.patch' },
    { title: 'Verify', detail: 'one adversarial verifier per lens with findings: reproduce or refute each one' },
  ],
}

// Template. README.md beside this file has the table row and the "guard-review.js" section. The measured story is
// lesson 1 of the gVisor #2746 case file, ../approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round
// example: the gVisor #2746 drive (approved 11 Dec 2026), run wf_850d6e11-0cf. Its script hard-coded the inputs below.
//
// Why. On gVisor #2746 test.sh refused every added //go:linkname except two exact spellings. Trial QA round 1 (20 tokens)
// failed on that rule at Test Patch:3941. Repair push 1 (f27e962f) widened the allowlist to six spellings. This review was
// launched at 10:56:59 and landed at 11:28:09, 14 minutes after push 1 went up. Its blocking finding: "A procPin
// go:linkname in any new file is still rejected: the import checker refuses import _ "unsafe", and Go requires that import
// for every linkname." Test Quality (12 tokens) had been fired on push 1 at 11:27:41 and failed at about 11:47 on the
// same point. Repair push 2 (b3726f5e) fixed the class.
//
// What the gate lens checks, from that record:
//   - the whole class of a refused construct: every spelling the toolchain accepts, in a new file and in an existing one;
//   - what the language requires beside an allowed construct (in Go, import _ "unsafe" in every file with //go:linkname);
//   - the pinned repository's own written form, trailing comments included (push 1's search for the bare text go:linkname
//     matched the pin's own comment "// for go:linkname");
//   - negative controls that must still be rejected.
//
// Standing rules (README.md, "Standing rules the templates keep"):
//   - Local and free: no shipd or platform olympus.sh command, no push, nothing fired, nothing written outside scratch.
//   - Never push while a check or Trial QA is in flight. A gate fix the review finds goes into ONE upload on the user's
//     word; paid checks then follow the 24 Nov 2026 order (Task Prompt Quality, Verify Solution, Solution Quality, Test
//     Quality, then the rest; never checks run-all). The user fires every rollout, re-eval and Trial QA, and is the only
//     one who submits. Never contact the Shipd team.
//   - Vega has no cap. A gate change never aims at a correct pass, Orion or Vega.
//
// args (a JSON object, not a string):
//   notebook        the challenge notebook directory (read-only)
//   problemId       the kh7 problem ID (context only)
//   pin             the pinned base commit
//   repoDir         a checkout of the repository at the pin (read-only; reviewers read it with git show or grep)
//   description     the task prompt (Description.md)
//   solution        the reference solution patch
//   tests           the live hidden test patch (the pushed bytes)
//   candidateTests  optional: the proposed test.patch under review. Without it the live tests are reviewed (before the
//                   first push, pass the local test.patch as tests).
//   gate            optional: where the gate sits in test.sh and what it scans, in plain words (default: the reviewers find
//                   it themselves)
//   toolchain       optional: the language toolchain and where its sources are, so the reviewers can check what the
//                   language requires
//   constructs      optional: [string], constructs a correct solution might add, to check first
//   runs            optional: [{ id, label, patch }], graded run patches to run against the candidate gate
//   trialQaReport   optional: path of the last Trial QA report; its findings are not re-reported unless still blocking
//   known           optional: [string], findings already known and accepted, not to be re-reported
//   facts           optional: verified background every reviewer gets (replays already run, their results)
//   arm             optional: the probe harness, under the shadow-panel arm contract (README.md "The arm contract").
//                   When it also contains {mode}, each benign patch runs in base and in new mode. Without an arm the gate
//                   lens tests the gate's regexes with grep -E on sample input, as the record did.
//   lenses          optional: keys picked from 'gate' and 'mockqa' (default both), or [{ key, focus }] to replace a
//                   lens's focus text or add a lens
//   scratch         optional: work root (default /tmp/guard-review); lens key writes only under <scratch>/<key>/.
//                   Pass one under the session's scratch.
//
// Cost: one agent per lens, plus one verifier per lens that returned findings. The record: 2 lenses, about 31 min wall
// (10:56:59 to 11:28:09). Its findings count is not recorded in the notebook.
// Codex, or a session without a workflow tool: README.md, "guard-review.js", says how to run the lenses by hand.
//
// example (gVisor #2746, after Trial QA round 1; paths shortened):
//   { notebook: '<nb>/gvisor-2746', problemId: 'kh75z63mjwsxxh565nkjng1agd8kr7vh',
//     pin: '9c37afb1a0f61a12c8a564d293f3265701c47344', repoDir: '<scratch>/gvisor',
//     description: '<ws>/live/description.md', solution: '<ws>/live/solution.patch', tests: '<ws>/live/test.patch',
//     candidateTests: '<scratch>/cand2/test.patch',
//     gate: 'test.sh source gate around lines 3890-3960. It strips comment-only lines except //go: directives and scans
//            only added non-test .go lines in packages linked into the tests.',
//     toolchain: 'go1.27.4 at /opt/go, sources at /opt/go/src',
//     constructs: [ 'every realistic way to read a CPU number at the pin for SKF_AD_CPU (pkg/sentry/hostcpu, pkg/sync,
//                    pkg/goid, runtime linknames, rdtscp or rdpid assembly)', 'SO_ATTACH_FILTER, SO_DETACH_FILTER and
//                    SO_LOCK_FILTER constants', 'unsafe usage', 'logging through pkg/log' ],
//     runs: [ { id: 'rd74sgmzk9hh0twx3sqgr461zn8kxjfs', label: 'Orion #1', patch: '<ws>/runs/rd74.../solution-patch.patch' },
//             ...three more ],
//     trialQaReport: '<ws>/tqa-verdict.txt',
//     facts: 'With the proposed patch, the reference and Orion #3 pass base 66/66 and new 119/119; Orions #1, #2 and #4
//             pass base 66/66 and fail only TestPacketFilterPayloadOffsetOfMalformedFrames88db5c14 in new mode.' }

const A = typeof args === 'string' ? JSON.parse(args) : (args || {})
function need(k) {
  if (A[k] === undefined || A[k] === null || A[k] === '') throw new Error('guard-review: args.' + k + ' is required (see the header)')
  return A[k]
}
const NB = need('notebook')
const PID = need('problemId')
const PIN = need('pin')
const REPO = need('repoDir')
const DESC = need('description')
const SOL = need('solution')
const TESTS = need('tests')
const CAND = A.candidateTests || ''
const UNDER = CAND || TESTS
const GATE = A.gate || 'not given. Find the gate in the test runner (test.sh or equivalent) yourself: every regex, allowlist, import rule and path filter it applies to the solver\'s diff, and the lines where each sits.'
const TOOLCHAIN = A.toolchain || 'not given. Find the toolchain in the image or the checkout, and say plainly when a language rule is unverified.'
const CONSTRUCTS = Array.isArray(A.constructs) ? A.constructs : []
const RUNS = Array.isArray(A.runs) ? A.runs : []
for (const r of RUNS) if (!r || !r.id || !r.patch) throw new Error('guard-review: each run needs id and patch')
const TQA = A.trialQaReport || ''
const KNOWN = Array.isArray(A.known) ? A.known : []
const FACTS = A.facts || ''
const ARM = A.arm || ''
if (ARM) for (const ph of ['{arm}', '{patch}', '{tests}']) {
  if (!ARM.includes(ph)) throw new Error('guard-review: args.arm must contain ' + ph)
}
const MODES = ARM.includes('{mode}')
const arm = (name, patch, tests, mode) => ARM.split('{arm}').join(name).split('{patch}').join(patch).split('{tests}').join(tests).split('{mode}').join(mode || 'new')
const SCR = A.scratch || '/tmp/guard-review'

const CTX = `Context: Shipd Olympus challenge ${PID}. Pinned commit ${PIN}.
Files (READ-ONLY. Do not edit them, push, or call the shipd CLI or any platform olympus.sh command):
- Task prompt the solvers see: ${DESC}
- Live hidden test patch (pushed bytes): ${TESTS}
${CAND ? `- Proposed test patch under review: ${CAND}. Diff it against the live one first.\n` : ''}- Reference solution: ${SOL}
- Repository checkout at the pin: ${REPO}
- Notebook (history, earlier gate edits): ${NB}
- The gate: ${GATE}
- Toolchain: ${TOOLCHAIN}
${RUNS.length ? '- Graded run patches:\n' + RUNS.map(r => `  ${r.label || r.id} (${r.id}): ${r.patch}`).join('\n') + '\n' : ''}${TQA ? `- Last Trial QA report: ${TQA}\n` : ''}${FACTS ? `Verified facts:\n${FACTS}\n` : ''}${KNOWN.length ? `Known and accepted, do not report again:\n${KNOWN.map(k => '- ' + k).join('\n')}\n` : ''}`

const GATE_FOCUS = `Find FALSE POSITIVES in the gate of ${UNDER}: legitimate, task-relevant production code a reasonable solver could add that the gate still rejects (every hidden test reported failed, or base mode aborted).
Steps:
(1) Extract the gate: every regex, allowlist and import rule, with its line in the test runner.
(2) List the constructs a correct solution might add.${CONSTRUCTS.length ? ' Start with these:\n' + CONSTRUCTS.map(c => '    - ' + c).join('\n') + '\n   ' : ''} Then grep the pin for each construct the gate refuses or allows, and copy the repository's own written form exactly, trailing comments included. Add what the language requires beside an allowed construct (in Go, every file with //go:linkname needs import _ "unsafe"; check the toolchain's own documentation). Cover every spelling the toolchain accepts, in a new file and in an existing file.
(3) Write the exact lines of each construct and test them against the gate's regexes with grep -E on sample input.${ARM ? ` Then build a benign patch (the reference plus the construct) and run it${MODES ? ' in base and in new mode' : ''} with this template, under arm names starting with the lens key ({patch} is the benign patch, {tests} is ${UNDER}${MODES ? ', {mode} is base or new' : ''}): ${ARM}. It must pass. Run one negative control the gate must still reject.` : ''}${RUNS.length ? ' Run each graded run patch through the gate too, and say which ones it rejects and why.' : ''}
(4) Report a case only with the exact added lines, the exact gate line or regex that rejects it, and why a fair grader would call the code legitimate. blocking = Trial QA would likely call the test broken.`

const MOCKQA_FOCUS = `Act as a strict Shipd Trial QA reviewer of ${UNDER} against the task prompt. Trial QA blocks on tests that assert behaviour the prompt does not state or imply (unfair), on harness or gate issues that fail legitimate solutions (broken), and on serious gaps that let a wrong solution pass (false pass).${TQA ? ' Do not re-report the last report\'s findings unless the candidate leaves them blocking.' : ''} Look for anything a Trial QA round would likely mark blocking, so it can be fixed in the same push. Check the harness and the gate in both modes, any timing or flaky constructs, and each new expectation against the prompt text. Quote prompt lines and test lines.`

const DEFAULT_LENSES = { gate: GATE_FOCUS, mockqa: MOCKQA_FOCUS }
let LENSES
if (!A.lenses) LENSES = Object.keys(DEFAULT_LENSES).map(k => ({ key: k, focus: DEFAULT_LENSES[k] }))
else {
  if (!Array.isArray(A.lenses) || !A.lenses.length) throw new Error('guard-review: args.lenses must be a non-empty array')
  LENSES = A.lenses.map(l => {
    if (typeof l === 'string') {
      if (!DEFAULT_LENSES[l]) throw new Error('guard-review: unknown lens ' + l + ' (gate | mockqa, or { key, focus })')
      return { key: l, focus: DEFAULT_LENSES[l] }
    }
    if (!l || !l.key || !l.focus) throw new Error('guard-review: each custom lens needs key and focus')
    return { key: l.key, focus: l.focus }
  })
}
if (new Set(LENSES.map(l => l.key)).size !== LENSES.length) throw new Error('guard-review: lens keys must be unique')

const FINDINGS = {
  type: 'object',
  properties: {
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          title: { type: 'string' },
          severity: { type: 'string', enum: ['blocking', 'non_blocking'] },
          location: { type: 'string' },
          concrete_example: { type: 'string', description: 'the exact code line(s) a legitimate solver could write and the gate line or regex that rejects them, or the exact test and the wrong behaviour' },
          evidence: { type: 'string', description: 'commands run and their output' },
          suggested_fix: { type: 'string' },
        },
        required: ['title', 'severity', 'location', 'concrete_example', 'evidence', 'suggested_fix'],
      },
    },
    notes: { type: 'string' },
  },
  required: ['findings', 'notes'],
}
const VERDICTS = {
  type: 'object',
  properties: {
    verdicts: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          title: { type: 'string' },
          real: { type: 'boolean' },
          would_trial_qa_block: { type: 'boolean' },
          reason: { type: 'string' },
        },
        required: ['title', 'real', 'would_trial_qa_block', 'reason'],
      },
    },
  },
  required: ['verdicts'],
}

phase('Review')
const results = await pipeline(
  LENSES,
  l => agent(`${CTX}
Write only under ${SCR}/${l.key}/.

Task (lens ${l.key}): ${l.focus}
Return findings. Report nothing you could not reproduce.`, { label: `review:${l.key}`, phase: 'Review', schema: FINDINGS }),
  (res, l) => {
    if (!res || !res.findings || !res.findings.length) return { key: l.key, res, verdicts: null }
    return agent(`${CTX}
Write only under ${SCR}/ver-${l.key}/.

Adversarially verify each finding below. Try to REFUTE each one: reproduce the claim (run the grep or the regex, or read the cited lines yourself), check whether a legitimate solver would really add the cited code, and whether the prompt really leaves the behaviour unstated. Default to real=false if you cannot reproduce it. Findings:
${JSON.stringify(res.findings, null, 2)}`, { label: `verify:${l.key}`, phase: 'Verify', schema: VERDICTS })
      .then(v => ({ key: l.key, res, verdicts: v }), e => ({ key: l.key, res, verdicts: null, error: String(e) }))
  },
)

const confirmed = []
const refuted = []
const unverified = []
for (const r of results) {
  if (!r || !r.res || !r.res.findings) continue
  for (const f of r.res.findings) {
    const v = r.verdicts && r.verdicts.verdicts ? r.verdicts.verdicts.find(x => x.title === f.title) : null
    const row = { lens: r.key, title: f.title, severity: f.severity, suggested_fix: f.suggested_fix }
    if (!v) unverified.push(row)
    else if (v.real && v.would_trial_qa_block) confirmed.push({ ...row, reason: v.reason })
    else if (v.real) refuted.push({ ...row, real: true, reason: 'real, not blocking: ' + v.reason })
    else refuted.push({ ...row, real: false, reason: v.reason })
  }
}
const missing = results.filter(r => !r || !r.res).length
let next
if (missing) next = 'A lens returned nothing. Rerun it before deciding; the review is INCOMPLETE.'
else if (confirmed.length || unverified.length) next = 'Fix every confirmed finding and settle every unverified one by hand, as ONE gate edit covering the whole class. Prove each fix with a benign patch that must pass and keep the negative controls. Then rerun this review on the new bytes. Push only on the user\'s word, never while a check or Trial QA is in flight.'
else next = 'No blocking finding survived. Record the result in handoff.md. The push is the user\'s word, never while a check or Trial QA is in flight.'

return {
  summary: { lenses: LENSES.map(l => l.key), confirmed_blocking: confirmed.length, unverified: unverified.length, refuted_or_minor: refuted.length, incomplete: missing },
  confirmed,
  unverified,
  refuted,
  results,
  next,
}
