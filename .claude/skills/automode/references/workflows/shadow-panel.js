export const meta = {
  name: 'shadow-panel',
  description: 'Executed shadow panel on one passing patch: lens judges write probes and run them on the pin, the reference and the candidate; two adversarial verifiers per divergence',
  whenToUse: 'On every live pass and every blind solver, before Trial QA. Local and free: no Shipd command, no push.',
  phases: [
    { title: 'Judge', detail: 'lens judges read the ask cold, diff the candidate against the reference, write and run probes' },
    { title: 'Verify', detail: 'two adversarial verifiers per divergence: is it asked for? is the reference correct and the probe sound?' },
  ],
}

// Template. README.md beside this file has the when, the args, the arm contract, the cost and the record;
// ../fp-panel.md has the judges A/B/C, the twelve axes and the fold into fp/panel/.
// example: the gVisor #13688 drive (accepted 8 Dec 2026); measured numbers in ../approved-gvisor-13688.md.
//
// args (a JSON object, not a string):
//   notebook         the challenge notebook directory (read-only)
//   pin              the pinned base commit
//   repoDir          a checkout of the repository (read-only; judges read the pin with git show)
//   description      the task text the solver got (Description.md)
//   solution         the reference solution patch
//   tests            the hidden test patch (what is already covered)
//   candidate        the passing patch under review
//   label            a short run label, e.g. 'vega7'; it prefixes every arm name, probe file and test name
//   arm              a shell template with {arm} {patch} {tests}; README.md "The arm contract" says what it must do
//                    and print. {patch} is '-' for the pin arm.
//   oracle           optional: how to settle the real behaviour (a real system on this host, a reference
//                    implementation, a spec); without it judges say when a claim is unverified
//   lenses           optional: [{ key, name, focus }] or keys picked from the defaults ('b', 'c', 'a')
//   probeConvention  optional: where a probe file goes and how its tests are named so the hidden test runner's
//                    "new" mode selects them (file pattern, package, build tags, licence header, name prefix)
//   grid             optional: sentence grid (default <notebook>/fp/grid.tsv; first column = sid)
//   panels           optional: earlier probe panels to read and not duplicate (default <notebook>/fp/panel/)
//   extra            optional: context every judge gets (e.g. the clause added last and its sentence id)
//   scratch          optional: work root (default /tmp/shadow-panel-<label>); judge k writes only under <scratch>/<k>/, the
//                    verifiers of its divergence n under <scratch>/ver<k><n>/
//
// example (gVisor #13688, Vega #7): label 'vega7', candidate '<nb>/fp/patches/<run>.patch',
//   arm 'bash <build>/v4/arm.sh {arm} {patch} {tests} new 1000 shared',
//   oracle '/dev/shm on this host is Linux 6.18 tmpfs; write ACL xattrs with python3 os.setxattr',
//   probeConvention 'ONE file runsc/boot/default_acl_umask_ae65db32_panel<label><lens>_test.go, package boot,
//   //go:build amd64, tests named TestACLUmaskPanel<Label><Lens><Thing>, table-driven subtests'.
//   Result: 95 new probes (31 + 34 + 30), reference 0 fail, candidate 0 fail, 0 divergences.

const A = typeof args === 'string' ? JSON.parse(args) : (args || {})
function need(k) {
  if (A[k] === undefined || A[k] === null || A[k] === '') throw new Error('shadow-panel: args.' + k + ' is required (see the header)')
  return A[k]
}
const NB = need('notebook')
const PIN = need('pin')
const REPO = need('repoDir')
const DESC = need('description')
const SOL = need('solution')
const TESTS = need('tests')
const CAND = need('candidate')
const LABEL = need('label')
const ARM = need('arm')
for (const ph of ['{arm}', '{patch}', '{tests}']) {
  if (!ARM.includes(ph)) throw new Error('shadow-panel: args.arm must contain ' + ph)
}
const SCR = A.scratch || ('/tmp/shadow-panel-' + LABEL)
const GRID = A.grid || (NB + '/fp/grid.tsv')
const PANELS = A.panels || (NB + '/fp/panel/')
const ORACLE = A.oracle || 'none given. Settle real behaviour from the target system\'s documentation and the upstream tests at the pin, and say plainly when a claim is unverified.'
const PROBES = A.probeConvention || 'read the hidden test patch and its runner (test.sh or equivalent) to learn which files and test names "new" mode selects. Put all your probes in ONE new file it selects, in the style of the hidden tests, using their helpers, with table-driven cases and descriptive names.'
const arm = (name, patch, tests) => ARM.split('{arm}').join(name).split('{patch}').join(patch).split('{tests}').join(tests)

// Default lenses (judge B = placement, judges A/C = preservation/arithmetic in fp-panel.md terms).
// Adapt the focus text to the task through args.lenses; keep one lens per question.
const DEFAULT_LENSES = [
  { key: 'b', name: 'placement', focus: 'WHERE the asked-for decision is made: which entry points, backends and code paths (every implementation of the touched interface, every caller of the changed function) apply the new behaviour, which keep the old one, and whether each reads its inputs at the right moment (a concurrent change, a renamed or removed parent, an object that already exists, a copy, import or migration path). Read the candidate\'s structure beside the reference\'s and target the paths where they differ.' },
  // example (gVisor #13688): tmpfs, overlay upper/copy-up, gofer, FUSE, kernfs; races with setfacl; O_CREAT on an existing file.
  { key: 'c', name: 'arithmetic', focus: 'THE CORE COMPUTATION and its input domain: every combination of the inputs the task names, every kind of object it applies to, special values and flags (kept, dropped, inherited), boundaries (zero, all bits set, empty, maximum), and the state written beside the result (metadata, attributes, defaults passed on). Settle each expected value on the oracle, never on the reference alone.' },
  // example (gVisor #13688): requested mode x default ACL entries, setuid/setgid/sticky, every file type, the access ACL written.
  { key: 'a', name: 'preservation', focus: 'PRESERVED BEHAVIOUR and entry points: what the task says must stay as it was, every other entry point that reaches the same code, error paths (each error status unchanged), state shared between processes or requests, and every hunk the candidate changed in files the reference never touched - read those hard for regressions and side effects.' },
  // example (gVisor #13688): unix socket bind keeps the umask; creat/open/openat/openat2/mkdir/mknod; EEXIST/ENOENT/EACCES.
]
const LENSES = !A.lenses ? DEFAULT_LENSES
  : A.lenses.map(l => typeof l === 'string' ? DEFAULT_LENSES.find(d => d.key === l) : l).filter(Boolean)
if (!LENSES.length) throw new Error('shadow-panel: no lenses (unknown keys in args.lenses?)')

function common(key) {
  const dir = SCR + '/' + key
  const p = LABEL + key
  return `
Context (you are a LOCAL reviewer; nothing here touches any platform):
- The task the solver was given (read it cold first, before any code): ${DESC}
- The reference solution: ${SOL} (against pin ${PIN}).
- The hidden tests (what is ALREADY covered; your probes go beyond them): ${TESTS}
- The CANDIDATE: ${CAND}, a run that passed every hidden test. Find behaviour the task asks for where the candidate
  differs from the reference (a wrong pass), or confirm none exists on your lens.
- Pin source, read-only: git -C ${REPO} show ${PIN}:<path>. Do not modify ${REPO} or anything under ${NB};
  write only under ${dir}/.
- Earlier probe panels (style, helpers, and what is already probed; do not duplicate them): ${PANELS} (if present).
- Sentence ids for your probes: ${GRID} (first column sid; '-' when no sentence states the behaviour).
- Oracle for the real behaviour: ${ORACLE}
${A.extra ? '- Also: ' + A.extra + '\n' : ''}
How to execute probes:
  1. Probe file: ${PROBES} Every file and test name you add starts with or contains "${p}" so it never collides
     with another judge's. Make a git patch that ADDS that one file ('git diff --no-index /dev/null <file>', paths
     fixed to b/<path>) and check it applies on a clean pin tree.
  2. Combined test patch: cat ${TESTS} <your probes.patch> > ${dir}/tp.patch
  3. Run the three arms:
       ${arm(p + '-ref', SOL, dir + '/tp.patch')}
       ${arm(p + '-cand', CAND, dir + '/tp.patch')}
       ${arm(p + '-pin', '-', dir + '/tp.patch')}
     Each prints one summary line naming where its per-test results are. A build failure fails everything: fix it
     and rerun. EVERY probe must PASS on the reference. A probe the reference fails is a reference bug (report it
     loudly) or a wrong probe; settle which on the oracle. A probe that fails on the pin, the reference and the
     candidate alike is a pre-existing gap, not a wrong pass: report it under reference_failures with whether a
     sentence of the task asks for it.
  4. Keep it focused (10-40 probe cases): probe where the candidate's code decides differently from the reference,
     not generic coverage.
Rules: no network, no platform CLI, no git commit or push, never touch ${NB}. Report exactly what ran.`
}

const JUDGE_SCHEMA = {
  type: 'object',
  properties: {
    lens: { type: 'string' },
    requirements: { type: 'array', items: { type: 'string' } },
    candidate_vs_reference: { type: 'string', description: 'how the candidate design differs from the reference, concretely' },
    probe_file: { type: 'string' },
    probes_patch: { type: 'string' },
    arms: { type: 'object', properties: { ref: { type: 'string' }, cand: { type: 'string' }, pin: { type: 'string' } }, required: ['ref', 'cand', 'pin'] },
    probes: { type: 'array', items: { type: 'object', properties: {
      name: { type: 'string' }, sid: { type: 'string' }, axis: { type: 'string' }, note: { type: 'string' },
      pin: { type: 'string' }, reference: { type: 'string' }, candidate: { type: 'string' } },
      required: ['name', 'sid', 'axis', 'note', 'pin', 'reference', 'candidate'] } },
    divergences: { type: 'array', items: { type: 'object', properties: {
      probe: { type: 'string' }, what: { type: 'string' }, real_behaviour: { type: 'string' }, sentence: { type: 'string' },
      reproducer: { type: 'string' } }, required: ['probe', 'what', 'real_behaviour', 'sentence', 'reproducer'] } },
    reference_failures: { type: 'array', items: { type: 'string' } },
    notes: { type: 'string' },
  },
  required: ['lens', 'requirements', 'candidate_vs_reference', 'probe_file', 'probes_patch', 'arms', 'probes', 'divergences', 'reference_failures', 'notes'],
}

const VERDICT = {
  type: 'object',
  properties: {
    real: { type: 'boolean', description: 'true = a Trial QA judge would rule this candidate a wrong pass on this divergence' },
    grounded_sentence: { type: 'string' },
    real_behaviour_checked: { type: 'string' },
    reasoning: { type: 'string' },
  },
  required: ['real', 'grounded_sentence', 'real_behaviour_checked', 'reasoning'],
}

const results = await pipeline(
  LENSES,
  l => agent(
    `You are shadow-panel judge "${l.key}" (${l.name}) reviewing one passing patch, as the platform's Trial QA judges would.
${common(l.key)}

Your lens: ${l.focus}

Steps: (1) read the task cold and list the requirements it states or implies (4-18). (2) Read the reference and the
candidate patches in full; write down where they make different decisions on your lens. (3) For each such place, write
a probe that separates them if the difference is observable through the interfaces the hidden tests use. (4) Execute
the three arms as described; iterate until it builds and every probe passes on the reference (or you have proven a
reference bug on the oracle). (5) Report every probe with its pin, reference and candidate result, and every divergence
(candidate fails, reference passes) with the real behaviour and the task sentence that requires it.
Work dir: ${SCR}/${l.key}/ (mkdir -p it). probe_file and probes_patch are absolute paths of the files you wrote.`,
    { label: `judge:${l.key}`, phase: 'Judge', schema: JUDGE_SCHEMA }),
  (j, l) => {
    if (!j) return null
    const divs = j.divergences || []
    if (!divs.length) return { lens: l.key, judge: j, verified: [] }
    return parallel(divs.map((d, di) => () => parallel([0, 1].map(k => () => agent(
      `Adversarial verifier ${k === 0 ? '(fairness lens: is it asked for?)' : '(semantics lens: is the reference correct and the probe sound?)'}.
A shadow-panel judge claims the candidate patch ${CAND} is a WRONG PASS on this divergence:
  probe: ${d.probe}
  what: ${d.what}
  real behaviour (judge's claim): ${d.real_behaviour}
  sentence (judge's claim): ${d.sentence}
  reproducer: ${d.reproducer}
The judge's probe file: ${j.probe_file}. Task text: ${DESC}. Reference: ${SOL}. Pin ${PIN}, read-only checkout ${REPO}.
Try to REFUTE it. ${k === 0
  ? 'Would a careful Trial QA judge, holding only the task text and the normal expectations of the system the repository implements, require this behaviour of a solution? Default to real=false if the behaviour is outside what the task asks or implies, or relies on an unstated detail.'
  : 'Check on the oracle (' + ORACLE + ') what the real system does, and whether the probe really tests that and the candidate really fails it. Rerun the arms if needed, under names starting with ' + LABEL + 'ver' + l.key + di + ', with this template: ' + ARM + '. Write only under ' + SCR + '/ver' + l.key + di + '/. Default to real=false if you cannot reproduce it.'}
Do not modify ${NB} or ${REPO}. No platform CLI, no network.`,
      { label: `verify:${l.key}${di}:${k}`, phase: 'Verify', schema: VERDICT })))
      .then(vs => {
        const votes = vs.filter(Boolean)
        return { divergence: d, votes, real: votes.filter(v => v.real).length >= 2 }
      })))
      .then(verified => ({ lens: l.key, judge: j, verified }))
  },
)

const done = results.filter(Boolean)
const missing = LENSES.filter((l, i) => !results[i] || !(results[i].judge.probes || []).length).map(l => l.key)
const probes = done.reduce((a, r) => a + (r.judge.probes || []).length, 0)
const divs = done.flatMap(r => r.verified.map(v => ({ lens: r.lens, ...v })))
const real = divs.filter(d => d.real)
const refFails = done.flatMap(r => (r.judge.reference_failures || []).map(x => r.lens + ': ' + x))
const unverified = divs.filter(d => d.votes.length < 2)
const verdict = real.length ? 'WRONG-PASS' : refFails.length ? 'REF-FAIL' : (missing.length || unverified.length) ? 'INCOMPLETE' : 'CLEAN'
log(`${LABEL}: ${verdict} - ${probes} probes, ${divs.length} divergence(s), ${real.length} real, ${unverified.length} unverified, ${refFails.length} reference failure(s)${missing.length ? ', no executed probes from ' + missing.join(',') : ''}`)

return {
  label: LABEL,
  candidate: CAND,
  verdict,
  summary: { probes, divergences: divs.length, real: real.length, unverified: unverified.length, reference_failures: refFails, lenses_without_probes: missing },
  real_divergences: real,
  results: done,
  next: {
    'WRONG-PASS': 'A ledger row per real divergence (fp/ledger.tsv), naming the probe by its whole name. Fix the tests fairly before Trial QA; never target a correct Vega pass. A push after a batch stales every rollout and Trial QA: push only on the user\'s word, never while a batch runs; the re-eval and Trial QA are the user\'s to fire.',
    'REF-FAIL': 'Settle each on the oracle: a reference defect is fixed in solution.patch and pushed only on the user\'s word (after a batch it stales every rollout; the re-eval is the user\'s to fire), then the stale checks by the 24 Nov 2026 rule; a probe outside the ask is dropped; a pre-existing gap the reference shares is ledgered WATCH, not a wrong pass.',
    'INCOMPLETE': 'Rerun the missing lens (args.lenses), or the divergences whose two verifiers did not both answer (summary.unverified), before calling this pass clean.',
    'CLEAN': 'Fold the probes: candidate-independent ones (preservation, arithmetic) into fp/panel/common/, candidate-specific ones (placement) into fp/panel/<patch sha16>/, names already carry the label; then olympus.sh probe-run and pregate.',
  }[verdict],
}
