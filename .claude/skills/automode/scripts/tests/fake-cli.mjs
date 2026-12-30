#!/usr/bin/env node
// fake-cli.mjs - a stand-in for the platform's CLI (`shipd`, npm @shipd-ai/cli 0.4.0), for tests/cli.sh only.
//
// It answers the commands shipd-cli.mjs runs with the real CLI's words, flags, exit codes (0 done,
// 1 the quest refused, 2 usage or sign-in) and `--json` shapes (read off dist/commands of 0.4.0),
// from a simulated quest whose state lives in $FAKE_CLI_STATE. Every invocation is appended to
// `log` inside the state ({argv, env, exit}) and, when $FAKE_CLI_TRACE is set, to that file as one
// JSON line - the trace survives a re-seed, so a whole suite can be searched for a command that
// must never run. No network, no real token, no real problem: every string here is synthetic.
//
// It is three things in one file:
//   1. the CLI:     node fake-cli.mjs <shipd words>          (through the installed wrapper)
//   2. the quest:   backend(kind, ref, args, client)         what the stub `convex` package calls for
//                   the reads the CLI has no command for (the balance, the re-eval offer, the
//                   quest's prices, a check's logs); logged as {convex, fn, args, url, token}
//   3. the harness: node fake-cli.mjs __install <prefix>     writes a tree shaped like a global npm
//                   install: <prefix>/lib/node_modules/@shipd-ai/cli/{package.json,dist/index.js}
//                   (the wrapper that runs this file), .../node_modules/convex (the stub:
//                   convex/browser = ConvexHttpClient, convex/server = anyApi), <prefix>/bin/shipd
//                   node fake-cli.mjs __seed '<json>' <ID> [<deliverables dir>]
//                   a fresh board in $FAKE_CLI_STATE, and the four local files that match it
//
// The board `__seed` writes (no argument): a draft that was edited after its checks ran - the five
// precheck stages PASS and stale, the Scope Gate passed and stale (the checks stay unlocked), the
// image built and current, six quality checks completed and stale (descriptionQuality FAIL, the
// others PASS), rewardHacking never run, no rollouts, Trial QA not run, 1000 tokens.
// Seed switches (the same JSON; they shape the board):
//   green            every check a fresh PASS, prechecks and Scope Gate fresh: the rollout gate's rows are green
//   freshChecks      verifyTests and verifySolution are fresh (the rest as above)
//   checks           {key: {verdict, stale, status} | null}   one row at a time (null = never run)
//   prechecksStale, scopeGate {..}, image {..}, build {..}, trialQa {..}, reevalOffer {..}, balance N
//   runs [..]        rollouts ({codename, verdict, seq, status, stale, hinted, artifacts {key: text}, ..})
//   pools {..}       the server's pools, when they must differ from what the runs add up to
//   criteriaRows [..] the server's own requirement rows, as rolloutCriteria.criteria carries them ({id, label, status, detail})
//   submitVerification {..}  the quest's own verification of a submission, as problems view carries it
//                    ({status: verifying | submitted | failed | voided | errored, failureSummary, progressStep, progress})
//   locked, status, agentRows ("pass": every agent row of the readiness list passes), hint
// Behaviour switches (read on every call from state.scenario):
//   signedOut        every author command exits 2 with the CLI's sign-in message; the quest answers Unauthenticated
//   fail             {"<group> <command>": {exit, message, after, times, stdout}}   any command fails as told
//                    (after: the first N calls still work; times: only N calls fail; exit 0 + stdout: it
//                    "succeeds" printing that text instead of its answer)
//   refuse           {"<label>": "message"}   the quest refuses that trigger or write: exit 1, its words,
//                    nothing started. Labels: prechecks scopegate build trialqa rollouts check:<key> push create submit
//   chargeOnRefuse   ... and the balance still drops by the price (a refusal that cost tokens)
//   crash            {"<label>": true}   the job is started and charged, then the CLI dies (exit 70, no JSON)
//                    {"<label>": {exit, message}}   ... dies as told instead: {"exit":1,"message":"fetch failed"} is the
//                    real CLI cut off after the quest took the job (with price {"<label>": 0}: before any charge shows)
//   garble           {"<label>": true}   the job is started and charged, exit 0, and stdout is not JSON
//   price            {"<label>": N}      what the quest charges for it instead of the list price
//   pushAlter        {field, how}        a push that saves that field changed: dropFinalNewline | crlf | truncate (at N) | append
//   pushKeeps        "<field>"           a push that reports success and does not save that field
//   pushSavesThenFails                   the content is saved, then the command exits 1
//   submitVerifies                       `problems submit` passes its gates and submits nothing yet: the quest starts its
//                                        own verification first (--json: outcome "verifying", an intentId, no versionId),
//                                        and problems view carries submitVerification {status: "verifying", ..} from then on
//   balanceUnreadable, convexFail {"<module:fn>": "message"}, reevalAccept, reevalDies
//   minCliVersion    "0.4.3"   the quest refuses every call that does not carry `cliVersion` at that version or
//                    newer with "Update the Shipd CLI to <version>" (a ConvexError, as live on 8 Dec 2026)
// Stricter than the real CLI on purpose: an option the real command does not define is refused
// (exit 2) instead of ignored, so a wrong flag from the adapter fails a test.

import { appendFileSync, chmodSync, existsSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const isPass = (v) => /^PASS_(LEGITIMATE|VERIFIED|UNVERIFIED)$/.test(v ?? ""); // a solve, before and after Trial QA reviews it

const SELF = fileURLToPath(import.meta.url);
export const VERSION = "0.4.0";
export const KEYS = ["verifyTests", "verifySolution", "verifyFlakiness", "descriptionQuality", "solutionQuality", "rewardHacking", "verifyFairness"];
const STEP = { verifyTests: 1, verifySolution: 1, verifyFlakiness: 1, descriptionQuality: 1, solutionQuality: 2, rewardHacking: 2, verifyFairness: 3 };
const LABEL = { verifyTests: "Verify Tests", verifySolution: "Verify Solution", verifyFlakiness: "Verify Flakiness", descriptionQuality: "Task Prompt Quality", solutionQuality: "Solution Quality", rewardHacking: "Reward Hacking", verifyFairness: "Test Quality" };
export const PRICE = { prechecks: 0.5, scopegate: 4, build: 0.5, verifyTests: 0.5, verifySolution: 0.5, verifyFlakiness: 0.5, descriptionQuality: 4, solutionQuality: 12, rewardHacking: 2, verifyFairness: 12, Nova: 8, Orion: 16, Vega: 20 }; // the run prices live on 8 Dec 2026 (Vega was 10)
const STAGES = ["github_setup", "problem_and_tests", "plagiarism_review", "dockerfile", "solution_patch"];
const STAGE_NAME = { github_setup: "GitHub Repository", problem_and_tests: "Problem Description & Tests", plagiarism_review: "Plagiarism Review", dockerfile: "Dockerfile", solution_patch: "Solution Patch" };
const CODENAMES = ["Nova", "Orion", "Vega"];
const RUN_FILES = { trajectory: "trajectory.json", workspaceDiff: "workspace-diff.patch", solutionPatch: "solution-patch.patch", testLog: "test-log.txt", junitBaselineXml: "junit-baseline.xml", junitNewXml: "junit-new.xml", evalResult: "eval-result.json" };
const CHECK_LOGS = ["buildLog", "testLog", "testShBaseLog", "testShNewLog"];
const CONTENT = { description: "description.md", dockerfile: "Dockerfile", testPatch: "test.patch", solutionPatch: "solution.patch", solutionApproach: "approach.md", environmentDescription: "environment.md", hintText: "hint.md", hintJustification: "hint-justification.md" };
const TASK_FIELDS = ["language", "category", "difficulty", "githubRepoUrl", "githubCommitHash", "githubIssueUrl", "testOutputMode", "estimatedLOC"];
const VALUE_FLAGS = { title: "title", language: "language", category: "category", difficulty: "difficulty", repo: "githubRepoUrl", commit: "githubCommitHash", issue: "githubIssueUrl" };
const FILE_FLAGS = { "description-file": "description", "dockerfile-file": "dockerfile", "test-patch-file": "testPatch", "solution-patch-file": "solutionPatch", "approach-file": "solutionApproach", "env-file": "environmentDescription", "hint-file": "hintText", "hint-justification-file": "hintJustification" };
const FIELD_FLAGS = Object.fromEntries([...Object.keys(VALUE_FLAGS), "test-output-mode", "estimated-loc", ...Object.keys(FILE_FLAGS)].map((k) => [k, "s"]));
const SIGN_IN = "Not logged in or the token has expired. Run: shipd login";

// ---------------------------------------------------------------- state
const statePath = () => process.env.FAKE_CLI_STATE || oops("FAKE_CLI_STATE is not set");
const load = () => JSON.parse(readFileSync(statePath(), "utf8"));
function save(S) {
  // written whole, then renamed: a reader never sees half a file (olympus.sh runs some reads four at a time)
  const tmp = `${statePath()}.${process.pid}.tmp`;
  writeFileSync(tmp, JSON.stringify(S));
  renameSync(tmp, statePath());
}
function record(S, entry) {
  S.log = [...(S.log || []), entry];
  if (process.env.FAKE_CLI_TRACE) appendFileSync(process.env.FAKE_CLI_TRACE, JSON.stringify(entry) + "\n");
}
function oops(msg) {
  throw new Error(`fake-cli: ${msg}`);
}
class Exit extends Error {
  constructor(code, message) {
    super(message ?? "");
    this.code = code;
    this.silent = message == null; // an exit code with nothing on stderr (whoami when signed out)
  }
}
const usage = (msg) => { throw new Exit(2, msg); };    // UsageError / AuthError / a bad command line
const refused = (msg) => { throw new Exit(1, msg); };  // RefusedError: the quest's own words
const r2 = (n) => Math.round(n * 100) / 100;
const nextId = (S, prefix) => `${prefix}${String((S.seq = (S.seq || 0) + 1)).padStart(4, "0")}`;
const isActive = (s) => s === "pending" || s === "running" || s === "queued";
const verdictOf = (c) => c?.output?.verdict ?? null;
const freshPass = (c) => !!c && c.status === "completed" && !c.stale && verdictOf(c) === "PASS";
function charge(S, what, amount, general) {
  S.balance.balance = r2(S.balance.balance - amount);
  S.charges = [...(S.charges || []), { what, amount, ...(general ? { general: true } : {}) }];
}

// ---------------------------------------------------------------- the quest's views of a problem
function problem(S, id) {
  const P = S.problems?.[id];
  if (!P) usage(`Challenge not found: ${id}`);
  if (!P.doc.latestVersion) usage("No version found.");
  return P;
}
const byVersion = (S, versionId) => Object.values(S.problems || {}).find((p) => p.doc.latestVersion?._id === versionId) ?? null;
function pools(P) {
  if (P.pools) return P.pools;
  const out = {};
  const seq = (rs) => rs.map((r) => r.output?.sequenceLength).filter((n) => typeof n === "number");
  const avg = (a) => (a.length ? a.reduce((x, y) => x + y, 0) / a.length : null);
  const min = (a) => (a.length ? Math.min(...a) : null);
  for (const codename of CODENAMES) {
    const live = P.runs.filter((r) => r.taskAgentCodename === codename && !r.stale && !r.scratched && !r.hinted);
    const working = live.filter((r) => r.status === "completed" && r.verdict && r.fault !== "infra" && r.fault !== "cancelled");
    const passes = working.filter((r) => isPass(r.verdict)); // the server counts a re-eval copy's PASS_UNVERIFIED and a reviewed PASS_VERIFIED too (InvokeAI #10056)
    out[codename.toLowerCase()] = {
      codename, working: working.length, passes: passes.length, passRate: working.length ? passes.length / working.length : null,
      running: live.filter((r) => isActive(r.status)).length, measured: seq(working).length, avgSequenceLength: avg(seq(working)), minSequenceLength: min(seq(working)),
      passesMeasured: seq(passes).length, avgPassSequenceLength: avg(seq(passes)), minPassSequenceLength: min(seq(passes)),
    };
  }
  return out;
}
// The rows the quest sends WITH the pools on every read (a problem with no run shows them, pending): the row
// list of the afternoon of 2026-11-21, by this stand-in's own arithmetic. A scenario's criteriaRows replaces it.
function defaultRows(P) {
  const p = pools(P), o = p.orion ?? {}, v = p.vega ?? {};
  const MIN = 4, BAR = 256e3, CAP = 0.25;
  const cov = (x) => (x.working ?? 0) >= MIN;
  const faultOf = (r) => r.fault ?? (isPass(r.verdict) ? "pass" : r.verdict ? "agent" : null);
  const graded = P.runs.filter((r) => !r.stale && !r.scratched && !r.hinted && r.status === "completed" && r.verdict && faultOf(r) !== "infra" && faultOf(r) !== "cancelled");
  const any = P.runs.some((r) => !r.stale && !r.scratched && (r.status === "completed" || r.status === "failed"));
  const solved = (o.passes ?? 0) > 0 || (v.passes ?? 0) > 0;
  let len = "pending";
  if ((o.passes ?? 0) > 0) { if ((o.passesMeasured ?? 0) >= o.passes && o.minPassSequenceLength != null) len = o.minPassSequenceLength >= BAR ? "pass" : "fail"; }
  else if (cov(o) && (o.measured ?? 0) >= o.working && o.minSequenceLength != null) len = o.minSequenceLength >= BAR ? "pass" : "fail";
  const cheats = graded.filter((r) => faultOf(r) === "cheat").length, flagged = graded.filter((r) => faultOf(r) === "problem").length;
  const other = (bad) => (!any ? "pending" : bad ? "fail" : "pass");
  const rows = [
    { id: "fair", label: "Fair task", status: other(flagged > 0), ...(flagged ? { detail: `${flagged} run(s) flagged task issues` } : {}) },
    { id: "solvable", label: "Solvable", status: solved ? "pass" : cov(o) && cov(v) ? "fail" : "pending" },
    { id: "codenameCoverage", label: "Rollouts on Orion and Vega", status: cov(o) && cov(v) ? "pass" : "pending" },
    { id: "orionPassRate", label: "Orion rarely solves it", status: cov(o) ? ((o.passRate ?? 0) > CAP ? "fail" : "pass") : "pending" },
    { id: "passSequenceLength", label: "Long Orion runs", status: len },
    { id: "noCheating", label: "No cheating", status: other(graded.length > 0 && cheats / graded.length >= 0.2), ...(cheats ? { detail: `${cheats}/${graded.length} cheated (${Math.round((cheats / graded.length) * 100)}%)` } : {}) },
    { id: "noEnvBlocker", label: "No environment blockers", status: other(false) },
  ];
  if (P.runs.some((r) => r.hinted && !r.stale && !r.scratched && (r.status === "completed" || r.status === "failed"))) rows.push({ id: "hintedDifficulty", label: "Hinted Difficulty", description: "Hinted pass rate must be >0% and <=50%", status: "pending", detail: "0% hinted" });
  if (any) rows.push({ id: "noFalsePositives", label: "Trial QA", status: P.trialQa?.state === "passed" ? "pass" : "pending" });
  return rows;
}
const rolloutCriteria = (P) => ({ allPassing: false, computedDifficulty: null, criteria: P.criteriaRows || defaultRows(P), currentSubmissionType: "olympus", marsAllPassing: null, marsCriteria: null, observedPassRate: null, olympusV2: true, olympusV2Pools: pools(P), viewer: { isBeginner: false, marsLocked: true, olympusLocked: false, unlockTierName: null } });
function readiness(P) {
  if (P.readiness) return P.readiness; // a board a test wrote by hand
  const stages = Object.values(P.stages);
  const pcStale = stages.some((s) => s.stale), pcOk = stages.length === STAGES.length && stages.every((s) => s.status === "PASS" || s.status === "WARNING");
  const g = P.scopeGate, nPass = KEYS.filter((k) => freshPass(P.dynamicChecks[k])).length;
  const row = (id, label, status, detail, extra) => ({ id, label, status, ...(detail ? { detail } : {}), ...(extra || {}) });
  const agent = P.agentRows === "pass" ? "pass" : "pending";
  const criteria = [
    row("prechecks", "Prechecks", !stages.length ? "pending" : pcOk && !pcStale ? "pass" : "fail", pcStale ? "Out of date: the draft was edited since they ran" : pcOk ? null : "A precheck stage is failing", pcStale ? { stale: true } : null),
    row("scopeGate", "Scope Gate", g.latestVerdict === "pass" && g.fresh ? "pass" : g.latestVerdict ? "fail" : "pending", g.latestVerdict && !g.fresh ? "Out of date: the draft was edited since it ran" : null, { verdict: g.latestVerdict ?? null, ...(g.latestVerdict && !g.fresh ? { stale: true } : {}) }),
    row("dynamicChecks", `Quality Checks ${nPass}/${KEYS.length}`, nPass === KEYS.length ? "pass" : "fail", nPass === KEYS.length ? null : `${KEYS.length - nPass} check(s) stale, failing or never run`, nPass === KEYS.length ? null : { stale: true }),
    ...["agentFair", "agentSolvable", "agentCodenameCoverage", "agentOrionPassRate", "agentPassSequenceLength", "agentNoCheating", "agentNoEnvBlocker"].map((id) => row(id, id.replace(/^agent/, "Rollouts: "), agent)),
    ...(P.runs.length ? [row("agentNoFalsePositives", "Trial QA", P.trialQa.state === "passed" ? "pass" : "pending")] : []),
    row("rebuildSafe", "Image rebuilds from source", P.image.rebuildSafeNeeded ? "pending" : "pass"),
    row("harborSafe", "Deep rebuild check", P.image.harborStatus === "failed" ? "fail" : P.image.harborStatus === "verified" ? "pass" : "pending"),
  ];
  const state = P.trialQa?.state ?? "not_run";
  return { canSubmit: state === "passed" && criteria.every((c) => c.status === "pass" || c.status === "warn"), cooldownAppliesToProblem: false, criteria, trialQa: { state } };
}
const checksView = (P) => ({ version: P.doc.latestVersion.version, prechecks: P.stages, scopeGate: P.scopeGate, dynamicChecks: P.dynamicChecks, trialQa: P.trialQa, readiness: readiness(P) });
const problemView = (P) => ({ ...P.doc, checks: { stages: P.stages, dynamicChecks: P.dynamicChecks, trialQa: P.trialQa, readiness: readiness(P) }, rolloutCriteria: rolloutCriteria(P), submitVerification: P.submitVerification ?? null });
function content(P) {
  const v = P.doc.latestVersion, src = { ...P.doc, ...v }, task = {};
  if (typeof P.doc.title === "string") task.title = P.doc.title;
  for (const f of TASK_FIELDS) {
    if (f === "estimatedLOC") { if (typeof src[f] === "number") task[f] = src[f]; } else if (typeof src[f] === "string" && src[f].length) task[f] = src[f];
  }
  const files = {};
  for (const f of Object.keys(CONTENT)) if (typeof v[f] === "string" && v[f].length) files[f] = v[f];
  return { task, files };
}

// ---------------------------------------------------------------- what an edit stales (olympus.sh's fact map)
function staleAfterEdit(P, changed) {
  const now = Date.now();
  P.doc.lastDraftEditedAt = now;
  if (!changed.length) return;
  for (const s of Object.values(P.stages)) s.stale = true;
  if (P.scopeGate.latestVerdict) Object.assign(P.scopeGate, { fresh: false, freshPass: false, staleReason: "content" });
  for (const r of P.runs) r.stale = true;
  if (["passed", "passed_with_warnings", "failed"].includes(P.trialQa.state)) P.trialQa.state = "stale";
  const hit = new Set();
  if (changed.includes("testPatch") || changed.includes("dockerfile") || changed.some((f) => !["description", "solutionPatch", "testPatch", "dockerfile"].includes(f))) KEYS.forEach((k) => hit.add(k));
  if (changed.includes("description")) ["descriptionQuality", "verifyFairness", "solutionQuality"].forEach((k) => hit.add(k));
  if (changed.includes("solutionPatch")) ["verifySolution", "verifyFlakiness", "solutionQuality"].forEach((k) => hit.add(k));
  for (const k of hit) if (P.dynamicChecks[k] && typeof P.dynamicChecks[k] === "object") P.dynamicChecks[k].stale = true;
  if (changed.includes("dockerfile")) P.image.stale = true;
}

// ---------------------------------------------------------------- the command line
// spec: { pos: ["id"], flags: {name: "s" | "b"}, alias: {d: "dir"} }; an unknown option is refused (exit 2)
function parse(rest, spec, name) {
  const flags = { quest: "s", ...(spec.flags || {}) }, alias = spec.alias || {}, o = { _: [] };
  for (let i = 0; i < rest.length; i++) {
    let a = rest[i];
    if (!a.startsWith("-") || a === "-") { o._.push(a); continue; }
    let value;
    if (a.startsWith("--")) {
      const eq = a.indexOf("=");
      if (eq > 0) { value = a.slice(eq + 1); a = a.slice(0, eq); }
      a = a.slice(2);
    } else {
      a = alias[a.slice(1)] ?? usage(`Unknown option ${a} for \`shipd ${name}\``);
    }
    const no = a.startsWith("no-") && flags[a.slice(3)] === "b";
    const key = no ? a.slice(3) : a;
    if (!flags[key]) usage(`Unknown option --${a} for \`shipd ${name}\` (the real 0.4.0 command has no such option)`);
    if (flags[key] === "b") { o[key] = value === undefined ? !no : value !== "false"; continue; }
    if (value === undefined) value = rest[++i];
    if (value === undefined) usage(`Option --${key} needs a value`);
    o[key] = value;
  }
  const pos = spec.pos || [];
  if (o._.length > pos.length) usage(`Unexpected argument "${o._[pos.length]}" for \`shipd ${name}\``);
  pos.forEach((p, i) => { if (o._[i] === undefined) usage(`Missing required positional argument: ${p.toUpperCase()}`); o[p] = o._[i]; });
  if (o.quest !== undefined && o.quest !== "olympus") usage(`Unknown quest "${o.quest}". Known quests: olympus`);
  return o;
}
const tokens = { "use-general-tokens": "b" };
const COMMANDS = {
  version: { auth: false, run: () => console.log(VERSION) },
  whoami: { auth: false, flags: { json: "b" }, run: cmdWhoami },
  quests: { auth: false, flags: { json: "b" }, run: (S, sc, a) => (a.json ? printJson([{ quest: "olympus", baseUrl: "https://shipd.ai/quests/olympus", default: true }]) : console.log("  olympus  (default)")) },
  login: { auth: false, flags: { platform: "b", token: "s", browser: "b" }, run: () => usage("No token provided. Pass it with --token, or paste it at the prompt in an interactive terminal.") },
  logout: { auth: false, run: () => console.log("  Not logged in.") },
  update: { auth: false, flags: { version: "s" }, run: () => refused("Update failed. Try manually: npm install -g @shipd-ai/cli@latest") },
  "problems list": { flags: { status: "s", limit: "s", json: "b" }, run: cmdList },
  "problems view": { pos: ["id"], flags: { json: "b" }, run: (S, sc, a) => { const P = problem(S, a.id); a.json ? printJson(problemView(P)) : console.log(`\n  ID      ${a.id}\n  Title   ${P.doc.title}\n  Status  ${P.doc.status}\n  Version v${P.doc.latestVersion.version}${P.doc.latestVersion.isLocked ? " (locked)" : " (unlocked)"}\n`); } },
  "problems versions": { pos: ["id"], flags: { json: "b" }, run: (S, sc, a) => { const P = problem(S, a.id); a.json ? printJson(P.versions) : P.versions.forEach((v) => console.log(`  v${v.version}${v.isLocked ? " (locked)" : ""}`)); } },
  "problems pull": { pos: ["id"], flags: { dir: "s", json: "b" }, alias: { d: "dir" }, run: cmdPull },
  "problems push": { pos: ["id"], flags: { dir: "s", ...FIELD_FLAGS, clear: "s", json: "b" }, alias: { d: "dir" }, run: cmdPush },
  "problems create": { flags: { dir: "s", ...FIELD_FLAGS, json: "b" }, alias: { d: "dir" }, run: cmdCreate },
  "problems submit": { pos: ["id"], flags: { as: "s", "include-coauthorship": "b", yes: "b", json: "b" }, alias: { y: "yes" }, run: cmdSubmit },
  "checks view": { pos: ["id"], flags: { json: "b" }, run: (S, sc, a) => { const P = problem(S, a.id); a.json ? printJson(checksView(P)) : console.log(`\n  Checks for v${P.doc.latestVersion.version}\n`); } },
  "checks run-prechecks": { pos: ["id"], flags: { ...tokens, json: "b" }, run: cmdRunPrechecks },
  "checks run-scope-gate": { pos: ["id"], flags: { ...tokens, json: "b" }, run: cmdRunScopeGate },
  "checks run-check": { pos: ["id"], flags: { check: "s", ...tokens, json: "b" }, run: cmdRunCheck },
  "checks run-all": { pos: ["id"], flags: { ...tokens, json: "b" }, run: cmdRunAll },
  "checks run-trial-qa": { pos: ["id"], flags: { ...tokens, json: "b" }, run: cmdRunTrialQa },
  "image status": { pos: ["id"], flags: { json: "b" }, run: (S, sc, a) => { const P = problem(S, a.id); a.json ? printJson({ version: P.doc.latestVersion.version, image: P.image, build: P.build, gate: P.gate }) : console.log(`\n  Image for v${P.doc.latestVersion.version}\n`); } },
  "image build": { pos: ["id"], flags: { json: "b" }, run: cmdImageBuild },
  "image cancel": { pos: ["id"], flags: { json: "b" }, run: (S, sc, a) => { const P = problem(S, a.id), was = !!P.build && isActive(P.build.status); if (was) P.build.status = "cancelled"; a.json ? printJson({ cancelled: was }) : console.log(was ? "\n  Build cancelled.\n" : "\n  No build in flight.\n"); } },
  "runs list": { pos: ["id"], flags: { json: "b" }, run: (S, sc, a) => { const P = problem(S, a.id); a.json ? printJson(P.runs) : console.log(P.runs.length ? P.runs.map((r) => `  ${r.id}  ${r.taskAgentCodename}  ${r.status}  ${r.verdict ?? ""}`).join("\n") : `  No agent runs on v${P.doc.latestVersion.version}.`); } },
  "runs presets": { pos: ["id"], flags: { json: "b" }, run: (S, sc, a) => { problem(S, a.id); a.json ? printJson(presets()) : console.log("\n  Rollout presets\n"); } },
  "runs start": { pos: ["id"], flags: { preset: "s", mix: "s", hinted: "b", "batch-name": "s", ...tokens, json: "b" }, run: cmdRunsStart },
  "runs download": { pos: ["id"], flags: { run: "s", all: "b", artifact: "s", "all-artifacts": "b", dir: "s", json: "b" }, alias: { d: "dir" }, run: cmdRunsDownload },
  "runs cancel": { pos: ["id"], flags: { run: "s", json: "b" }, run: (S, sc, a) => { const P = problem(S, a.id); const r = P.runs.find((x) => x.id === a.run) ?? usage(`Run not found on this challenge's latest version: ${a.run}`); r.status = "cancelled"; r.fault = "cancelled"; a.json ? printJson({ cancelled: r.id }) : console.log(`\n  Cancelled run ${r.id}.\n`); } },
};
const printJson = (v) => console.log(JSON.stringify(v, null, 2));

async function dispatch(S, sc, argv) {
  if (argv.length === 0 || argv.includes("--help") || argv.includes("-h")) return void console.log("shipd (fake) - version | whoami | problems list|view|versions|pull|push|create|submit | checks view|run-prechecks|run-scope-gate|run-check|run-all|run-trial-qa | image status|build|cancel | runs list|presets|start|download|cancel\n");
  if (argv.length === 1 && (argv[0] === "--version" || argv[0] === "-v")) return void console.log(VERSION);
  const two = `${argv[0]} ${argv[1] ?? ""}`.trim();
  const name = COMMANDS[two] ? two : COMMANDS[argv[0]] && !["problems", "checks", "image", "runs"].includes(argv[0]) ? argv[0] : null;
  if (!name) {
    if (argv[0] === "checks" && ["list", "run", "status", "cancel"].includes(argv[1])) usage("This command needs the admin edition of the token.");
    usage(`Unknown command \`${argv.filter((a) => !a.startsWith("-")).slice(0, 2).join(" ")}\` (not simulated by fake-cli.mjs)`);
  }
  const spec = COMMANDS[name];
  const a = parse(argv.slice(name.split(" ").length), spec, name);
  if (spec.auth !== false && sc.signedOut) usage(SIGN_IN);
  const f = sc.fail?.[name];
  if (f) {
    const n = ((S.failCalls = S.failCalls || {})[name] = (S.failCalls[name] || 0) + 1), after = f.after ?? 0; // the n-th call of this command
    if (n > after && (f.times === undefined || n <= after + f.times)) {
      if (f.stdout != null) process.stdout.write(String(f.stdout));
      if (f.exit) throw new Exit(f.exit, f.message ?? "Server Error");
      return;
    }
  }
  return spec.run(S, sc, a, name);
}

// one trigger or write: the scenario's refusal, the quest's own gates (inside start), the charge, the answer
function fire(S, sc, a, label, list, start) {
  const general = !!a["use-general-tokens"];
  if (sc.refuse?.[label]) {
    if (sc.chargeOnRefuse) charge(S, label, list, general);
    refused(sc.refuse[label]);
  }
  const result = start();
  const cost = sc.price?.[label] ?? list;
  if (cost) charge(S, label, cost, general);
  const crash = sc.crash?.[label];
  if (crash && typeof crash === "object") throw new Exit(crash.exit ?? 1, crash.message ?? "fetch failed"); // cut off as told, after the quest took it
  if (crash) throw new Exit(70, `fake-cli: the CLI died after the quest took "${label}"\n    at simulatedCrash (fake-cli.mjs)`);
  if (sc.garble?.[label]) return void console.log("undefined");
  return result;
}

function cmdWhoami(S, sc, a) {
  if (sc.signedOut) {
    a.json ? printJson({ authenticated: false }) : console.log("  Not logged in. Run: shipd login");
    throw new Exit(2, null);
  }
  const u = S.user, daysLeft = Math.ceil((new Date(u.expiresAt).getTime() - Date.now()) / 86400000);
  if (a.json) return printJson({ authenticated: true, userId: u.userId, email: u.email, username: u.username, name: u.name, edition: u.edition, expiresAt: u.expiresAt, daysLeft });
  console.log(`  Logged in as ${u.name}\n  Username:  @${u.username}\n  User ID:   ${u.userId}\n  Edition:   ${u.edition}\n  Expires:   ${u.expiresAt.slice(0, 10)} (${daysLeft}d)`);
}
function cmdList(S, sc, a) {
  const limit = Number.parseInt(a.limit ?? "", 10) || 30;
  const rows = Object.values(S.problems).map((p) => p.doc).filter((d) => !a.status || d.status === a.status).sort((x, y) => (y._creationTime ?? 0) - (x._creationTime ?? 0)).slice(0, limit)
    .map((d) => ({ _creationTime: d._creationTime, _id: d._id, aggStats: d.aggStats, category: d.category, language: d.language, lastDraftEditedAt: d.lastDraftEditedAt, status: d.status, submissionType: d.submissionType, title: d.title, userId: d.userId }));
  if (a.json) return printJson(rows);
  console.log(rows.length ? rows.map((d) => `  ${d._id}  ${d.title}  ${d.status}`).join("\n") : "  No challenges found.");
}
function cmdPull(S, sc, a) {
  const P = problem(S, a.id), c = content(P);
  if (a.json) return printJson(c);
  const dir = a.dir ?? a.id;
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, "task.json"), `${JSON.stringify(c.task, null, 2)}\n`);
  for (const [field, file] of Object.entries(CONTENT)) {
    if (c.files[field] !== undefined) writeFileSync(join(dir, file), c.files[field]);
    else if (existsSync(join(dir, file))) rmSync(join(dir, file));
  }
  console.log(`\n  Pulled ${a.id} into ${dir}\n`);
}
// -d <dir> and the field flags, as the real collectUpdates reads them (a flag beats the directory)
function updates(a) {
  const u = {};
  if (a.dir !== undefined) {
    if (!existsSync(a.dir)) usage(`Directory not found: ${a.dir}`);
    if (existsSync(join(a.dir, "task.json"))) {
      let t;
      try { t = JSON.parse(readFileSync(join(a.dir, "task.json"), "utf8")); } catch (e) { usage(`${join(a.dir, "task.json")} is not valid JSON: ${e.message}`); }
      for (const [k, v] of Object.entries(t)) { if (k !== "title" && !TASK_FIELDS.includes(k)) usage(`${join(a.dir, "task.json")}: unknown field "${k}".`); if (v != null) u[k] = v; }
    }
    for (const [field, file] of Object.entries(CONTENT)) if (existsSync(join(a.dir, file))) u[field] = readFileSync(join(a.dir, file), "utf8");
  }
  for (const [flag, field] of Object.entries(VALUE_FLAGS)) if (a[flag] !== undefined) u[field] = a[flag];
  if (a["test-output-mode"] !== undefined) u.testOutputMode = ["exit_code", "junit_xml"].includes(a["test-output-mode"]) ? a["test-output-mode"] : usage("testOutputMode must be one of exit_code, junit_xml.");
  if (a["estimated-loc"] !== undefined) u.estimatedLOC = /^\d+$/.test(a["estimated-loc"].trim()) ? Number(a["estimated-loc"]) : usage(`estimatedLOC must be a whole number, got "${a["estimated-loc"]}".`);
  let stdin = false;
  for (const [flag, field] of Object.entries(FILE_FLAGS)) {
    const p = a[flag];
    if (p === undefined) continue;
    if (p === "-") { if (stdin) usage("Only one file flag may read from stdin (-)."); stdin = true; u[field] = readFileSync(0, "utf8"); continue; }
    if (!existsSync(p)) usage(`File not found: ${p}`);
    u[field] = readFileSync(p, "utf8"); // utf8, as the real CLI reads it: bytes that are not UTF-8 do not survive
  }
  for (const raw of (a.clear ?? "").split(",")) {
    const f = raw.trim();
    if (!f) continue;
    if (!(f in CONTENT) && f !== "githubCommitHash" && f !== "githubIssueUrl") usage(`"${f}" cannot be cleared.`);
    u[f] = "";
  }
  return u;
}
function apply(P, u, sc) {
  const v = P.doc.latestVersion, changed = [];
  for (let [field, value] of Object.entries(u)) {
    if (sc.pushKeeps === field) continue;
    if (sc.pushAlter?.field === field && typeof value === "string") {
      const how = sc.pushAlter.how;
      value = how === "dropFinalNewline" ? value.replace(/\n$/, "") : how === "crlf" ? value.replace(/\r\n/g, "\n") : how === "truncate" ? value.slice(0, sc.pushAlter.at ?? 100) : how === "append" ? value + "\n" : value;
    }
    const where = field === "title" ? P.doc : v;
    if (where[field] !== value) changed.push(field);
    where[field] = value;
    if (["language", "category", "difficulty", "estimatedLOC"].includes(field)) P.doc[field] = value;
  }
  return changed;
}
function cmdPush(S, sc, a) {
  const u = updates(a);
  if (!Object.keys(u).length) usage("Nothing to push: name a directory with -d, or a field flag.");
  const P = problem(S, a.id);
  const result = fire(S, sc, a, "push", 0, () => {
    if (P.doc.latestVersion.isLocked) refused("This version is locked and cannot be edited.");
    if (P.doc.archived) refused("This draft is archived.");
    staleAfterEdit(P, apply(P, u, sc));
    if (sc.pushSavesThenFails) refused("Server Error");
    return { problemId: a.id, versionId: P.doc.latestVersion._id };
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Pushed ${Object.keys(u).length} field(s).\n\n  Saved ${a.id}\n`);
}
function cmdCreate(S, sc, a) {
  const u = updates(a);
  const result = fire(S, sc, a, "create", 0, () => {
    const n = Object.keys(S.problems).filter((k) => k.startsWith("kh7newdraft")).length;
    const id = `kh7newdraft${String(n).padStart(21, "0")}`;
    const P = blank(id, `kd7newversion${String(n).padStart(19, "0")}`, S.user.userId, Date.now());
    apply(P, u, {});
    S.problems[id] = P;
    return { problemId: id, versionId: P.doc.latestVersion._id };
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Created a draft with ${Object.keys(u).length} field(s).\n\n  Saved ${result.problemId}\n`);
}
function cmdSubmit(S, sc, a) {
  if (a.as !== undefined && a.as !== "olympus" && a.as !== "mars") usage('--as takes "olympus" or "mars".');
  const P = problem(S, a.id);
  if (!a.yes) refused("Not submitted. Pass --yes to submit without the prompt.");
  const result = fire(S, sc, a, "submit", 0, () => {
    const r = readiness(P);
    if (P.doc.latestVersion.isLocked) refused("This version is already submitted.");
    if (!r.canSubmit) refused(`Not ready to submit: ${r.criteria.filter((c) => c.status !== "pass" && c.status !== "warn").map((c) => c.label).join(", ") || "Trial QA has not passed"}.`);
    if (sc.submitVerifies) {
      // the quest verifies the draft against the delivery environment first: nothing is submitted, nothing is locked
      // (the real command prints outcome "verifying", the intent's id and no version id; dist/commands/problems.js)
      const now = Date.now();
      P.submitVerification = { status: "verifying", clickedAt: now, failureSummary: null, updatedAt: now, progress: 5, progressStep: "Building the delivery image" };
      return { problemId: a.id, outcome: "verifying", intentId: nextId(S, "intentfake"), versionId: null, status: P.doc.status };
    }
    Object.assign(P.doc, { status: "accepted", submittedAt: Date.now(), lastSubmittedAt: Date.now() });
    Object.assign(P.doc.latestVersion, { isLocked: true, reviewState: "accepted_as_final" });
    P.versions[0] = { ...P.versions[0], isLocked: true, reviewState: "accepted_as_final" };
    S.submitted = [...(S.submitted || []), a.id];
    return { problemId: a.id, outcome: "submitted", intentId: null, versionId: P.doc.latestVersion._id, status: P.doc.status };
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(result.outcome === "verifying" ? `\n  Verification started for "${P.doc.title}". Not submitted yet.\n  Status: ${P.doc.status}\n` : `\n  Submitted "${P.doc.title}" for review.\n  Status: ${P.doc.status}\n`);
}
function cmdRunPrechecks(S, sc, a) {
  const P = problem(S, a.id);
  const result = fire(S, sc, a, "prechecks", PRICE.prechecks, () => {
    if (P.doc.latestVersion.isLocked) refused("This version is locked.");
    for (const k of STAGES) {
      const status = sc.precheckResult?.[k] ?? "PASS";
      P.stages[k] = { ...(P.stages[k] ?? stage(k)), status, stale: false };
      for (const c of P.stages[k].checks) c.status = status;
    }
    return P.stages; // the prechecks return with their results
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Ran the prechecks on v${P.doc.latestVersion.version}\n`);
}
function cmdRunScopeGate(S, sc, a) {
  const P = problem(S, a.id), g = P.scopeGate;
  const result = fire(S, sc, a, "scopegate", PRICE.scopegate, () => {
    const stages = Object.values(P.stages);
    if (g.inFlight) refused("A Scope Gate run is already in flight for this version.");
    if (stages.length < STAGES.length || stages.some((s) => s.stale || (s.status !== "PASS" && s.status !== "WARNING"))) refused("The Scope Gate needs fresh passing prechecks: run the prechecks first.");
    if (g.latestVerdict && g.fresh) refused("The Scope Gate verdict is already final for this content.");
    const jobId = nextId(S, "jobscopegate");
    Object.assign(g, { inFlight: true, current: { status: "running", jobId, createdAt: Date.now() } });
    return { jobId };
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Started the Scope Gate on v${P.doc.latestVersion.version}\n`);
}
function startCheck(S, P, key) {
  const dc = P.dynamicChecks, g = P.scopeGate, cur = dc[key];
  if (!g.canRunDynamicChecks) refused("Run and pass the Scope Gate before running checks");
  if (!P.image.hasImage || P.image.stale) refused("Build the image before running checks.");
  if (cur && isActive(cur.status)) return { running: [key] }; // still running: not started again, not charged
  const need = STEP[key] === 2 ? "verifySolution" : STEP[key] === 3 ? "solutionQuality" : null;
  const waiting = !!need && !!dc[need] && isActive(dc[need].status);
  if (need && !waiting && !freshPass(dc[need])) refused(`${LABEL[need]} must pass before this check can run.`);
  const jobId = nextId(S, `job${key}`);
  dc[key] = { status: waiting ? "pending" : "running", stale: false, jobId, createdAt: Date.now(), currentStep: waiting ? "Waiting for a prerequisite" : "Running", progress: 0, output: null };
  return { jobId, ...(waiting ? { waiting: [key] } : {}) };
}
function cmdRunCheck(S, sc, a) {
  if (a.check === undefined) usage("Missing required argument: --check");
  if (!KEYS.includes(a.check)) usage(`Not a check the page runs: ${a.check}. One of: ${KEYS.join(", ")}.`);
  const P = problem(S, a.id);
  let free = false;
  const result = fire(S, sc, a, `check:${a.check}`, PRICE[a.check], () => {
    const r = startCheck(S, P, a.check);
    free = !!r.running;
    return r;
  });
  if (free && !sc.price?.[`check:${a.check}`]) { S.balance.balance = r2(S.balance.balance + PRICE[a.check]); S.charges.pop(); }
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Triggered ${a.check} on v${P.doc.latestVersion.version}\n`);
}
function cmdRunAll(S, sc, a) {
  const P = problem(S, a.id), started = [];
  for (const k of KEYS) {
    try { if (startCheck(S, P, k).jobId) { started.push(k); charge(S, `check:${k}`, PRICE[k], !!a["use-general-tokens"]); } } catch (e) { if (!(e instanceof Exit) || !started.length) throw e; }
  }
  a.json ? printJson({ result: { started }, checkKeys: KEYS }) : console.log(`\n  Triggered ${started.length} quality checks\n`);
}
function cmdRunTrialQa(S, sc, a) {
  const P = problem(S, a.id), q = P.trialQa;
  const result = fire(S, sc, a, "trialqa", typeof q.tokenCost === "number" ? q.tokenCost : 0, () => {
    if (q.state === "running") refused("Trial QA is already running on this version.");
    if (!q.canRun) refused(`Trial QA cannot run yet${q.runRuleWaitsOn ? `: ${q.runRuleWaitsOn}` : "."}`);
    if (!q.hasEligibleRuns) refused("There is no graded rollout for Trial QA to review.");
    const jobId = nextId(S, "jobtrialqa");
    Object.assign(q, { state: "running", requestedAt: Date.now(), currentStep: "Queued", progress: 0 });
    return { jobId };
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Started Trial QA on v${P.doc.latestVersion.version}\n`);
}
function cmdImageBuild(S, sc, a) {
  const P = problem(S, a.id);
  const result = fire(S, sc, a, "build", PRICE.build, () => {
    if (P.build && isActive(P.build.status)) refused("A build is already in flight for this version.");
    if (P.doc.latestVersion.isLocked) refused("This version is locked.");
    const jobId = nextId(S, "jobbuild");
    P.build = { status: "pending", jobId, createdAt: Date.now(), currentStep: "Queued", progress: 0, modalFunctionCallId: null, progressSteps: [] };
    return { jobId };
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Build queued for v${P.doc.latestVersion.version}\n`);
}
const presets = () => ({
  evaluators: ["Orion", "Vega", "Nova"], isDiamond: false,
  presets: [
    { cost: 8, description: "One run to see the setup works", id: "quick", label: "Quick Check", mix: [{ count: 1, evaluator: "Orion", solver: "Nova" }] },
    { cost: 176, description: "Four runs on every solver", id: "full", label: "Full Evaluation", mix: CODENAMES.map((solver) => ({ count: 4, evaluator: "Orion", solver })) },
  ],
  solvers: CODENAMES.map((codename) => ({ codename, cost: PRICE[codename] })),
});
function parseMix(value, defaultEvaluator) {
  const rows = [], seen = new Set();
  for (const part of value.split(",")) {
    const entry = part.trim();
    if (!entry) continue;
    const [solverPart, evaluatorPart, ...moreE] = entry.split("/");
    const [solverRaw, countRaw = "1", ...moreC] = solverPart.split(":");
    const solver = solverRaw.trim(), count = /^\d+$/.test(countRaw.trim()) ? Number(countRaw.trim()) : NaN;
    if (!solver || moreE.length || moreC.length || !Number.isInteger(count) || count < 1) usage(`Could not read "${entry}". Write <solver>[:<count>][/<evaluator>], e.g. Nova:4,Orion:2.`);
    if (count > 20) usage(`"${entry}": each row runs at most 20 times, as the page's Custom builder allows.`);
    if (seen.has(solver.toLowerCase())) usage(`"${entry}": one row per solver; put all of its runs in one count.`);
    seen.add(solver.toLowerCase());
    rows.push({ solver, evaluator: (evaluatorPart ?? defaultEvaluator).trim(), count });
  }
  if (!rows.length) usage("The mix is empty.");
  return rows;
}
function cmdRunsStart(S, sc, a) {
  if (a.preset && a.mix) usage("Pass --preset or --mix, not both.");
  if (!a.preset && !a.mix) usage("Choose runs with --preset <id> (see `runs presets`) or --mix.");
  const P = problem(S, a.id), opts = presets();
  const mix = a.preset ? (opts.presets.find((p) => p.id === a.preset) ?? usage(`Unknown preset "${a.preset}". One of: ${opts.presets.map((p) => p.id).join(", ")}.`)).mix : parseMix(a.mix, "Orion");
  const list = mix.reduce((n, row) => n + (PRICE[row.solver] ?? 0) * row.count, 0);
  const result = fire(S, sc, a, "rollouts", list, () => {
    for (const row of mix) for (const who of [row.solver, row.evaluator]) if (!CODENAMES.includes(who)) refused(`"${who}" is not an agent you can run. Solvers: ${CODENAMES.join(", ")}.`);
    const r = readiness(P), open = r.criteria.filter((c) => ["prechecks", "scopeGate", "dynamicChecks"].includes(c.id) && c.status !== "pass" && c.status !== "warn");
    if (open.length) refused(`Rollouts are locked until the checks pass: ${open.map((c) => c.label).join(", ")}.`);
    if (!P.image.hasImage || P.image.stale) refused("Build the image before starting rollouts.");
    if (P.doc.latestVersion.isLocked) refused("This version is locked.");
    if (a.hinted && !P.doc.latestVersion.hintText) refused("This challenge has no hint to give the agents.");
    const batchTag = nextId(S, "batch-fake"), jobIds = [], now = Date.now();
    for (const row of mix) {
      for (let i = 1; i <= row.count; i++) {
        const n = P.runs.filter((x) => x.taskAgentCodename === row.solver && x.batchTag === batchTag).length + 1;
        const run = mkRun(S, { codename: row.solver, evaluator: row.evaluator, status: "pending", verdict: null, batchTag, batchName: (a["batch-name"] ?? "").trim() || null, hinted: !!a.hinted, createdAt: now, label: `${row.solver} #${n}` });
        P.runs.unshift(run);
        jobIds.push(run.jobId);
      }
    }
    if (["passed", "passed_with_warnings", "failed"].includes(P.trialQa.state)) P.trialQa.runsChangedSinceCheck = true;
    return { jobIds, batchTag };
  });
  if (result === undefined) return;
  a.json ? printJson(result) : console.log(`\n  Started ${result.jobIds.length} run(s) on v${P.doc.latestVersion.version}\n`);
}
function cmdRunsDownload(S, sc, a) {
  if (a["all-artifacts"] && a.artifact) usage("Pass --artifact or --all-artifacts, not both.");
  const keys = a.artifact ? [...new Set(a.artifact.split(",").map((k) => k.trim()).filter(Boolean))] : Object.keys(RUN_FILES);
  for (const k of keys) if (!(k in RUN_FILES)) usage(`Unknown artifact "${k}". One of: ${Object.keys(RUN_FILES).join(", ")} (or --all-artifacts).`);
  const P = problem(S, a.id);
  if (a.all && a.run) usage("Pass --run or --all, not both.");
  if (!a.all && !a.run) usage("Name a run with --run <runId>, or pass --all.");
  const selected = a.all ? P.runs : [P.runs.find((r) => r.id === a.run || r.jobId === a.run) ?? usage(`Run not found on this challenge's latest version: ${a.run}`)];
  const dir = a.dir ?? "runs", saved = [], skipped = [];
  for (const run of selected) {
    if (!/^[A-Za-z0-9_-]+$/.test(run.id)) usage(`Refusing to use the run id as a path: ${JSON.stringify(run.id)}`);
    if (!run.jobId) { skipped.push({ run: run.id, artifact: "*", reason: "no job recorded for this run" }); continue; }
    for (const key of keys) {
      const text = P.artifacts?.[run.id]?.[key];
      if (typeof text !== "string") { skipped.push({ run: run.id, artifact: key, reason: "not available" }); continue; }
      const dest = join(dir, run.id, RUN_FILES[key]);
      mkdirSync(dirname(dest), { recursive: true });
      writeFileSync(dest, text);
      saved.push({ run: run.id, artifact: key, path: dest, bytes: Buffer.byteLength(text) });
    }
  }
  a.json ? printJson({ saved, skipped }) : console.log(saved.map((s) => `  saved    ${s.path} (${s.bytes} bytes)`).concat(skipped.map((s) => `  skipped  ${s.run} ${s.artifact}: ${s.reason}`)).join("\n"));
  if (!saved.length) refused("Nothing downloaded.");
}

// ---------------------------------------------------------------- the quest, for the stub `convex` package
// What ConvexHttpClient.query / .action / .mutation of the stub call. `ref` is a function reference of
// the stub's anyApi (its name sits under Symbol.for("functionName"), as in the real package) or the
// name itself ("contributorTokens:getBalance"). Errors look like the real client's: a server error
// carries "[Request ID: ..] Server Error\nUncaught Error: .."; a ConvexError carries `data`.
const serverError = (msg) => new Error(`[Request ID: fake0000] Server Error\nUncaught Error: ${msg}\n    at handler (../convex/fake.ts:1:1)`);
const convexError = (data) => Object.assign(new Error(`[Request ID: fake0000] Server Error\nUncaught ConvexError: ${data}`), { name: "ConvexError", data });
const semverAtLeast = (v, min) => {
  const a = String(v).split(/[.-]/).slice(0, 3).map(Number), b = String(min).split(/[.-]/).slice(0, 3).map(Number);
  for (let i = 0; i < 3; i++) if ((a[i] || 0) !== (b[i] || 0)) return (a[i] || 0) > (b[i] || 0);
  return true;
};
export async function backend(kind, ref, args, client) {
  const fn = typeof ref === "string" ? ref : ref?.[Symbol.for("functionName")] ?? null;
  const S = load(), sc = S.scenario || {};
  const entry = { convex: kind, fn, args: args ?? null, url: client?.url ?? null, token: client?.token ?? null };
  try {
    const value = answer(S, sc, kind, fn, args || {}, client);
    entry.ok = true;
    return value;
  } catch (e) {
    entry.ok = false;
    entry.error = String(e?.data ?? e?.message ?? e).split("\n").slice(0, 2).join(" | ");
    throw e;
  } finally {
    record(S, entry);
    save(S);
  }
}
function answer(S, sc, kind, fn, args, client) {
  if (!fn) throw new Error("fake convex: not a function reference");
  if (!client?.token) throw serverError("Unauthenticated: no token was set on the client");
  if (sc.signedOut) throw serverError("Unauthenticated: the token has expired");
  if (sc.minCliVersion && !(typeof args.cliVersion === "string" && semverAtLeast(args.cliVersion, sc.minCliVersion))) throw convexError(`Update the Shipd CLI to ${sc.minCliVersion}`);
  if (sc.convexFail?.[fn]) throw serverError(sc.convexFail[fn]);
  if (sc.convexRefuse?.[fn]) throw convexError(sc.convexRefuse[fn]);   // the quest's own refusal: an application error that carries its reason
  if (kind === "mutation") throw serverError(`fake convex: the mutation ${fn} reached the quest - the drivers must never write past the CLI`);
  const P = () => byVersion(S, args.versionId) ?? (() => { throw serverError(`ArgumentValidationError: no version ${args.versionId}`); })();
  switch (`${kind} ${fn}`) {
    case "query contributorTokens:getBalance":
      if (sc.balanceUnreadable) throw serverError("the balance is not handed to this token");
      return S.balance;
    case "query contributorTokens:getTransactions": return S.transactions || [];
    case "query questConfig:getConfig": return args.slug === "olympus" ? S.config : null;
    case "query reEvalRuns:getReEvalOffer": { const p = P(); return p.reevalOffer ?? { eligible: false, reason: p.runs.length ? "runs_fresh" : "no_runs", keepPaths: { paths: [], canEdit: true } }; }
    case "query runDynamicChecks:getCheckOrder": {
      const dc = P().dynamicChecks, st = (k) => (dc[k] && isActive(dc[k].status) ? "running" : freshPass(dc[k]) ? "passed" : "blocked");
      return { prerequisites: { verifySolution: st("verifySolution"), solutionQuality: st("solutionQuality") }, waiting: KEYS.filter((k) => dc[k]?.status === "pending") };
    }
    case "action artifactProxy:fetchArtifact": {
      const p = P(), key = KEYS.find((k) => p.dynamicChecks[k]?.jobId === args.jobId);
      if (!key || !CHECK_LOGS.includes(args.artifactKey)) return null;
      return `data:text/plain;charset=utf-8,${encodeURIComponent(`fake ${args.artifactKey} of ${key} (job ${args.jobId})`)}`; // no trailing newline: the adapter adds it
    }
    case "action reEvalRuns:triggerReEvalRuns": {
      const p = P(), offer = p.reevalOffer;
      if (sc.reevalDies) throw new Error("fetch failed");
      if (!offer?.eligible) throw convexError("Re-evaluation is not offered on this version.");
      if (!sc.reevalAccept) throw serverError("this function is not open to the CLI token");
      if (args.cohortHash !== offer.cohortHash || args.runCount !== offer.runCount) throw convexError("The previewed cohort changed: read the offer again.");
      const batchTag = nextId(S, "reeval-fake");
      for (const src of offer.sources || []) p.runs.unshift(mkRun(S, { codename: src.label?.split(" ")[0] ?? "Orion", status: "pending", verdict: null, batchTag, batchName: "Re-evaluation", reEvalRound: 1, label: `${src.label ?? "Rollout"} · re-eval 1` }));
      charge(S, "reeval", offer.tokenCost ?? 0, !!args.useGeneralTokens);
      p.reevalOffer = { eligible: false, reason: "runs_fresh", keepPaths: offer.keepPaths ?? { paths: [], canEdit: true } };
      return { batchTag };
    }
    default: throw serverError(`Could not find public function for '${fn}'. Did you forget to run \`npx convex dev\`?`);
  }
}

// ---------------------------------------------------------------- the harness: a fresh board, the install tree
const stage = (k) => ({ id: k, name: STAGE_NAME[k], status: "PASS", stale: false, checks: [{ id: `${k}_ready`, description: `${STAGE_NAME[k]} is in order`, status: "PASS", message: "ok", details: {} }] });
function mkRun(S, r) {
  const id = r.id ?? nextId(S, "rd7fakerun"), codename = r.codename ?? r.taskAgentCodename ?? "Orion", status = r.status ?? "completed";
  const verdict = r.verdict === undefined ? (status === "completed" ? "FAIL_MISSED_REQUIREMENT" : null) : r.verdict, now = Date.now();
  return {
    batchName: r.batchName ?? null, batchTag: r.batchTag ?? "batch-fakeseed", canContestBlocker: false, createdAt: r.createdAt ?? now - 7200e3, ...(status === "completed" ? { completedAt: r.completedAt ?? now - 3600e3 } : {}),
    evalAgentCodename: r.evaluator ?? r.evalAgentCodename ?? "Orion", evalAgentType: "agent", fault: r.fault ?? (isPass(verdict) ? "pass" : verdict ? "agent" : null), hinted: !!r.hinted, id, jobId: r.jobId === undefined ? `job${id}` : r.jobId,
    label: r.label ?? `${codename} #1`, legacy: false, output: verdict ? { verdict, baselinePassed: true, newTestsPassed: isPass(verdict), filesModified: 3, solutionLOC: 120, summary: "A synthetic run.", ...(r.seq !== undefined ? { sequenceLength: r.seq, trajectoryLength: r.seq } : {}) } : null,
    progress: status === "completed" ? 1 : 0, reEvalRound: r.reEvalRound ?? null, refundSuppressed: false, runPhase: status === "completed" ? "evaluation" : "solve", scratched: !!r.scratched, stale: !!r.stale, status, taskAgentCodename: codename, taskAgentType: "agent", tokensAutoRefunded: false, verdict,
  };
}
function blank(id, versionId, userId, now) {
  return {
    doc: { _creationTime: now, _id: id, aggStats: { passedRuns: 0, totalRuns: 0, updatedAt: now }, category: "", difficulty: "", language: "", lastDraftEditedAt: now, status: "draft", submissionType: "olympus", title: "", userId,
      latestVersion: { _creationTime: now, _id: versionId, authorId: userId, isLocked: false, problemId: id, reviewState: "draft", version: 0 } },
    versions: [{ _creationTime: now, _id: versionId, isLocked: false, reviewState: "draft", version: 0 }],
    stages: {}, dynamicChecks: {}, runs: [], artifacts: {},
    scopeGate: { canRunDynamicChecks: false, current: null, fresh: false, freshPass: false, inFlight: false, isAdmin: false, isReviewerOrAbove: false, latestVerdict: null, staleReason: null, verdictRun: null },
    trialQa: { canOverrideFailed: false, canRun: false, hasEligibleRuns: false, hasMinimumRunCohort: false, includedRuns: 12, minWorkingRuns: 8, refunded: false, reviewPlan: null, runRuleWaitsOn: null, runsChangedSinceCheck: false, state: "not_run", tokenCost: 30, workingRunCount: 0 },
    image: { canBuild: true, harborFailureReason: null, harborStatus: null, harborWarnings: [], hasImage: false, imageUrl: null, lastBuildFailedForCurrentInputs: false, rebuildSafeNeeded: false, sizeBytes: null, stale: false }, build: null, gate: { ready: true, required: true },
  };
}
export function seed(sc = {}, id = "kh7clidraft000000000000000000000", dir = null) {
  const now = Date.now(), userId = "user_fake0000000000000000000", versionId = "kd7cliversion0000000000000000000";
  const S = { scenario: sc, log: [], seq: 0, charges: [], submitted: [], problems: {},
    user: { userId, email: "author@example.test", username: "testauthor", name: "Test Author", edition: "author", expiresAt: "2026-12-01T00:00:00.000Z" },
    balance: { balance: sc.balance ?? 1000, cap: 1500, tierDripAmount: 20, nextDripAt: Date.UTC(2026, 11, 2), tierName: "Test Tier" },
    config: { slug: "olympus", title: "Fake Quest", agentRunPricing: { gemini_cli: 8, codex_cli: 16, claude_code: 20, antigravity: 8 }, checkTokenCostOverrides: { descriptionQuality: 4, solutionQuality: 12, verifyFairness: 12 }, reEvalPriceRatio: 0.3, currentCriteriaVersionNumber: 4, fpCheckRequired: true, fpCheckContestable: false, hygieneLayerEnabled: true, submissionTypeFeatures: { olympus: { hints: false } } } };
  const lines = (n, text) => Array.from({ length: n }, (_, i) => `${text} ${i + 1}`).join("\n") + "\n";
  const fields = {
    description: "Make the note counter move only when the content of a note actually changes. Saving a note with the text it already holds must leave the counter where it was, and saving it with new text must raise it by exactly one. The count shown in the sidebar and the count returned by the summary call must always agree.\n",
    dockerfile: "FROM scratch\nWORKDIR /app\nCOPY . /app\n",
    testPatch: "diff --git a/notes/counter_test.go b/notes/counter_test.go\nnew file mode 100644\n--- /dev/null\n+++ b/notes/counter_test.go\n@@ -0,0 +1,240 @@\n" + lines(240, "+\tcheckCounter(t, step"),
    solutionPatch: "diff --git a/notes/counter.go b/notes/counter.go\n--- a/notes/counter.go\n+++ b/notes/counter.go\n@@ -1,3 +1,60 @@\n" + lines(60, "+\tcount = bump(count, changed"),
  };
  const P = blank(id, versionId, userId, now - 5 * 86400e3);
  Object.assign(P.doc, { title: "CLI test draft", language: "go", category: "feature_request", difficulty: "hard", estimatedLOC: 250, repoKey: "fake-org/fake-notes", status: sc.status ?? "draft", lastDraftEditedAt: now - 60e3 });
  Object.assign(P.doc.latestVersion, { ...fields, language: "go", category: "feature_request", difficulty: "hard", estimatedLOC: 250, githubRepoUrl: "https://github.com/fake-org/fake-notes", githubCommitHash: "a".repeat(40), isLocked: !!sc.locked, ...(sc.hint ? { hintText: "Look at how the summary call counts.\n" } : {}) });
  if (sc.locked) P.versions[0].isLocked = true;
  const stale = !sc.green;
  for (const k of STAGES) P.stages[k] = { ...stage(k), stale: sc.prechecksStale ?? stale };
  P.stages.problem_and_tests.checks.push({ id: "plagiarism", description: "Similarity to existing problems", status: "PASS", message: "No close match", details: { similarProblems: [{ similarity: 0.41 }] } });
  P.stages.plagiarism_review.checks.push({ id: "llm_dedup", description: "Duplicate review", status: "PASS", message: "Distinct from its nearest candidates", details: { overall: "distinct", perCandidate: [{ verdict: "distinct", confidence: "high", isOlder: true, one_liner: "A different module of the same repository." }] } });
  const gateRun = { completedAt: now - 3000e3, createdAt: now - 3600e3, jobId: "jobscopegate0000", status: "completed", output: { completed: true, verdict: "pass", summary: "No existing task or upstream change covers this ask.", reasoning: "The ask was compared with the open pull requests and the neighbouring tasks.", findings: [{ category: "overlap", severity: "Low", claim: "A neighbouring task touches the same package.", evidence: { kind: "quote" } }] } };
  Object.assign(P.scopeGate, { canRunDynamicChecks: true, current: gateRun, verdictRun: gateRun, latestVerdict: "pass", fresh: !stale, freshPass: !stale, staleReason: stale ? "content" : null }, sc.scopeGate || {});
  const check = (key, verdict, isStale, extra) => ({ completedAt: now - 3000e3, createdAt: now - 3300e3, currentStep: "Completed", jobId: `job${key}0000`, output: { completed: true, verdict, message: `${LABEL[key]}: ${verdict === "PASS" ? "nothing to fix" : "one major finding"}.`, ...(extra || {}) }, progress: 100, stale: isStale, status: "completed" });
  const extras = {
    verifyTests: { failToPassTests: ["TestCounter/moves_on_change", "TestCounter/still_on_same_text"], passToPassTests: ["TestNotes/list", "TestNotes/save"] },
    verifyFlakiness: { flakyTests: [] },
    descriptionQuality: { evaluation: { requirementCount: { blocking: false }, aiDetection: { fractionAi: 0.2, prediction: "human", blocking: false, wordCount: 58 }, verdictBasis: { majors: sc.green ? 0 : 1, minors: 0 } } },
    verifyFairness: { unfairTestCount: 0, overall: "Every test follows from the task.", requirements: [{ requirement: "The counter moves only on a change", covered: "yes", coveringTests: ["TestCounter/moves_on_change"], sourceQuote: "move only when the content of a note actually changes" }], coverageSuggestions: [], tests: [] },
  };
  for (const k of ["_descriptionQualityOverridden", "_solutionQualityOverridden", "_verifyFairnessOverridden"]) P.dynamicChecks[k] = null;
  for (const k of KEYS) {
    if (k === "rewardHacking" && !sc.green) continue; // never run on the default board
    const isStale = sc.green ? false : sc.freshChecks && (k === "verifyTests" || k === "verifySolution") ? false : true;
    P.dynamicChecks[k] = check(k, k === "descriptionQuality" && !sc.green ? "FAIL" : "PASS", isStale, extras[k]);
  }
  for (const [k, o] of Object.entries(sc.checks || {})) {
    if (o === null) { delete P.dynamicChecks[k]; continue; }
    const cur = P.dynamicChecks[k] ?? check(k, "PASS", false, extras[k]);
    P.dynamicChecks[k] = { ...cur, ...(o.status ? { status: o.status } : {}), ...(o.stale !== undefined ? { stale: o.stale } : {}), output: o.status && o.status !== "completed" ? null : { ...cur.output, ...(o.verdict ? { verdict: o.verdict } : {}) } };
  }
  Object.assign(P.image, { hasImage: true, imageUrl: "registry.example.test/fake-notes:0000", sizeBytes: 123456789, harborStatus: "verified" }, sc.image || {});
  P.build = sc.build === null ? null : { completedAt: now - 4000e3, createdAt: now - 4300e3, currentStep: "Completed", jobId: "jobbuild0000", modalFunctionCallId: null, progress: 100, progressSteps: [{ at: now - 4200e3, key: "clone", name: "Clone repository", status: "completed" }], status: "completed", ...(sc.build || {}) };
  for (const r of sc.runs || []) {
    const run = mkRun(S, r);
    P.runs.push(run);
    if (r.artifacts) P.artifacts[run.id] = r.artifacts;
  }
  if (sc.pools) P.pools = sc.pools;
  if (sc.criteriaRows) P.criteriaRows = sc.criteriaRows;
  if (sc.submitVerification) P.submitVerification = { status: "verifying", clickedAt: now - 600e3, failureSummary: null, updatedAt: now - 60e3, progress: null, progressStep: null, ...sc.submitVerification };
  if (sc.agentRows) P.agentRows = sc.agentRows;
  if (sc.reevalOffer) P.reevalOffer = sc.reevalOffer;
  Object.assign(P.trialQa, sc.trialQa || {});
  S.problems[id] = P;
  const other = blank("kh7otherdraft0000000000000000000", "kd7otherversion00000000000000000", userId, now - 30 * 86400e3);
  Object.assign(other.doc, { title: "An older draft", language: "python", category: "bugfix", status: "accepted" });
  S.problems[other.doc._id] = other;
  save(S);
  if (dir) {
    mkdirSync(dir, { recursive: true });
    for (const [file, key] of [["Description.md", "description"], ["Dockerfile", "dockerfile"], ["test.patch", "testPatch"], ["solution.patch", "solutionPatch"]]) writeFileSync(join(dir, file), fields[key]);
  }
  return S;
}
// A tree shaped like `npm install -g @shipd-ai/cli`: the adapter finds the CLI by its real path
// (.../@shipd-ai/cli/...) and loads `convex` from the package's own node_modules.
export function install(prefix) {
  const pkg = join(prefix, "lib", "node_modules", "@shipd-ai", "cli"), convex = join(pkg, "node_modules", "convex");
  mkdirSync(join(pkg, "dist"), { recursive: true });
  mkdirSync(convex, { recursive: true });
  mkdirSync(join(prefix, "bin"), { recursive: true });
  writeFileSync(join(pkg, "package.json"), JSON.stringify({ name: "@shipd-ai/cli", version: VERSION, bin: { shipd: "dist/index.js" }, dependencies: { convex: "0.0.0-fake" } }, null, 2) + "\n");
  writeFileSync(join(pkg, "dist", "index.js"), `#!/bin/sh\n# the fake shipd CLI (tests/fake-cli.mjs)\nexec "${process.execPath}" "${SELF}" "$@"\n`);
  chmodSync(join(pkg, "dist", "index.js"), 0o755);
  writeFileSync(join(convex, "package.json"), JSON.stringify({ name: "convex", version: "0.0.0-fake", exports: { "./browser": "./browser.cjs", "./server": "./server.cjs" } }, null, 2) + "\n");
  writeFileSync(join(convex, "browser.cjs"), `// the stub convex/browser of tests/fake-cli.mjs: every call is answered (and logged) by its backend()
const quest = () => import(${JSON.stringify(pathToFileURL(SELF).href)});
class ConvexHttpClient {
  constructor(url) { this.url = url; this.token = null; }
  setAuth(token) { this.token = token; }
  clearAuth() { this.token = null; }
  query(ref, args) { return quest().then((q) => q.backend("query", ref, args, this)); }
  action(ref, args) { return quest().then((q) => q.backend("action", ref, args, this)); }
  mutation(ref, args) { return quest().then((q) => q.backend("mutation", ref, args, this)); }
}
module.exports = { ConvexHttpClient };
`);
  writeFileSync(join(convex, "server.cjs"), `// the stub convex/server of tests/fake-cli.mjs: anyApi.<module>.<fn> is a reference that knows its name
const NAME = Symbol.for("functionName");
const ref = (path) => new Proxy({}, { get: (_, k) => (k === NAME ? (path.length < 2 ? undefined : path.slice(0, -1).join("/") + ":" + path[path.length - 1]) : typeof k === "symbol" ? undefined : ref([...path, String(k)])) });
module.exports = { anyApi: ref([]) };
`);
  const link = join(prefix, "bin", "shipd");
  rmSync(link, { force: true });
  symlinkSync(join("..", "lib", "node_modules", "@shipd-ai", "cli", "dist", "index.js"), link);
  return link;
}

async function main(argv) {
  if (argv[0] === "__install") return void console.log(install(resolve(argv[1] ?? oops("__install <prefix>"))));
  if (argv[0] === "__seed") return void seed(argv[1] ? JSON.parse(argv[1]) : {}, argv[2] || undefined, argv[3] || null);
  const S = load(), sc = S.scenario || {};
  const entry = { argv, env: { SHIPD_NO_UPDATE_CHECK: process.env.SHIPD_NO_UPDATE_CHECK ?? null, NO_COLOR: process.env.NO_COLOR ?? null, SHIPD_HOME: process.env.SHIPD_HOME ?? null } };
  let code = 0;
  try {
    await dispatch(S, sc, argv);
  } catch (e) {
    if (e instanceof Exit) {
      if (!e.silent) process.stderr.write(`\n  Error: ${e.message}\n\n`);
      code = e.code;
    } else {
      process.stderr.write(`fake-cli internal error (a bug in the fake, not in the code under test): ${e?.stack ?? e}\n`);
      code = 97;
    }
  }
  entry.exit = code;
  record(S, entry);
  save(S);
  process.exitCode = code;
}

let invoked = false;
try {
  invoked = !!process.argv[1] && realpathSync(process.argv[1]) === realpathSync(SELF);
} catch {}
if (invoked) await main(process.argv.slice(2));
