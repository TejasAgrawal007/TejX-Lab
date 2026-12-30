#!/usr/bin/env node
// criteria.mjs — the Olympus rollout requirement as the platform computes it, plus the batch plan this
// skill derives from it. Criteria version 4 in its revision of 2026-11-21 (read off the platform that
// day: the rows of `shipd problems view <ID> --json .rolloutCriteria`, questConfig.getConfig and the
// portal's own row code). Reads the runs view (the shipd CLI by default, the website on the user's word,
// or a saved copy) and prints the pools, the rows, the banner, the STATE and the PLAN.
//
//   node criteria.mjs <ID> [--json] [--brief] [--eval orion] [--first orion|vega|all] [--probe-runs N]
//                          [--probe-floor 1.0] [--more] [--pricing '{"codex_cli":16}']
//   node criteria.mjs --file /tmp/olympus-runs-<ID>.json [...]
//   (--strong, --strong-first, --nova-first, --first-nova and --approved are accepted for old call sites and ignored)
//
// THE 9 DEC 2026 REVISION (live rows read that day on an accepted problem; the platform's announcement the
// same day): codenameCoverage reads "Rollouts on Orion" / "At least 4 runs must complete on Orion" - Vega
// coverage is GONE. One solve on Orion or Vega is still required. codenameCoverage and orionPassRate carry
// `submitOnly: true`; Trial QA's minWorkingRuns is 4 (was 8) and its base price of 30 covers 8 runs (was 12).
// So: Orion to 4; ONE long Orion solve in four and no Vega run is needed at all; with no Orion solve (every
// Orion run at 256K or more), Vega runs ONE AT A TIME until its first solve (each costs 20, and every graded
// run is one more that Trial QA reviews). The skill stops at 4 Vega with no solve (TOO_HARD, 2hld) - its own
// stop, not a platform row. The rule is read off the board: a codenameCoverage row whose label or description
// names Vega is the 2026-11-21 rule (a board saved before 9 Dec) and is planned under it; any other board,
// and a board with no rows (--local), is planned under the 2026-12-09 rule. The `solvable` row's status with
// no solve and Orion covered was not seen live: pending and fail are both read as "no solve yet".
//
// THE BAR (v4 as revised on 2026-11-21; the rows below as read that afternoon) — four rows computed from
// the pools, beside fair / noCheating / noEnvBlocker / Trial QA. Two models are judged, Orion and Vega;
// NOVA IS OPTIONAL AND NOT JUDGED (the server's pools may still carry a nova entry; no row reads it):
//   solvable           "Solvable": Orion or Vega solves it in at least one run (2026-12-09: with Orion at 4 and no solve its
//                      status was not seen live; pending and fail are read alike there. Under 2026-11-21 it fails once both have 4
//                      runs and neither has a solve; any later solve passes it). On the morning of 21 Nov
//                      this rule was its own row, passStructure ("Solved at least once"); the platform
//                      folded it into solvable the same day - a board that still shows passStructure is
//                      read the same way
//   codenameCoverage   "Rollouts on Orion and Vega": at least 4 runs must complete on EACH of Orion and Vega
//                      (since 2026-12-09: "Rollouts on Orion", at least 4 runs on Orion; Vega is not counted)
//   orionPassRate      "Orion rarely solves it": Orion solves it in at most 25 % of its runs (0 % is fine
//                      when Vega solves it)
//   passSequenceLength "Long Orion runs": EVERY Orion run that solves it carries at least 256K tokens of
//                      sequence length; when no Orion run solves it, EVERY Orion run must (the shortest
//                      run is what is read, not the average)
// Gone since 2026-11-18: "Nova never solves it" (novaUnsolved), "Vega rarely solves it" (vegaPassRate),
// "at least one Orion solve", and the AVERAGE over Orion's solving runs. Vega has no cap any more. A short
// Orion SOLVE is permanent on a version (every solving run is judged, so no further run removes it); a
// short NON-solving Orion run closes the no-solve route only - one Orion solve at 256K or more satisfies
// the row on its own. The pools the server exposes are `criteria.olympusV2Pools` = { nova, orion, vega },
// each with minSequenceLength and minPassSequenceLength, and they are the truth: they alone know which
// runs count under the current agent line-up. The local recount over `runs[]` is the cross-check and
// over-counts runs made under a previous line-up. Exit 0 with the state in the output; exit 2 when the
// board could not be read or is not a board (nothing is planned from it).
// references/platform-v4.md (its 2026-11-21 section) documents every number used here.
//
// THE ROLLOUT ORDER (the skill's, built for the prices: Orion 16, Vega 20 tokens a run, live on 8 Dec 2026):
//   1. the probe: ONE Orion run (16). Orion carries every row that can fail for good on a version (the
//      25 % cap and the length bar), so its first run is read before anything else is paid for;
//   2. Orion to 4 (48 more): at most one solve in four, and the length bar on its solve (or on all four);
//   3. since 2026-12-09: no Vega when Orion has its one long solve (64 tokens in all); with no Orion solve,
//      ONE Vega at a time (20 each) until the first Vega solve, at most 4. Trial QA then costs 30 for up to
//      8 graded runs (+5 for each beyond, as before). Under the 2026-11-21 rule (a saved board): Vega to 4
//      (80), 144 tokens for the 4 + 4, Trial QA 30 for twelve. No Nova run is planned: it is not judged, it
//      costs 8, and Trial QA reviews (and prices) every graded run.

import { readFileSync, realpathSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { source as webSource, runsView as webRunsView } from "./shipd-web.mjs";
import { runsView as cliRunsView } from "./shipd-cli.mjs";

// ---- the platform's constants (the portal's `li`, 2026-11-21) ------------------------------------
export const IS = {
  version: 4, revision: "2026-12-09",
  codenames: ["Orion", "Vega"],                       // the judged pools
  novaCodename: "Nova", orionCodename: "Orion", vegaCodename: "Vega",
  minRuns: 4,
  orionMaxPassRate: 0.25,
  orionMinSequenceLength: 256e3,
  // the skill's probe (not the platform's): one Orion run; held when a non-solving run reads under
  // probeFloor x the bar (1.0 = the bar itself: under the revised rule such a run already closes the
  // no-solve route on these bytes)
  probeCodename: "Orion", probeRuns: 1, probeFloor: 1.0,
  // older names, still read by olympus.sh and by saved notes. No code applies maxPassRate or the
  // strong* (v2/v3) names to Vega: vegaMaxPassRate is null, and any number of Vega passes, 4 of 4
  // included, is fine (21 Nov 2026; Trial QA PASSED at Orion 0/4, Vega 4/4 on 7 Dec 2026)
  orionMinAvgPassSequenceLength: 256e3, minRunsPerCodename: 4, maxPassRate: 0.25, strongCodenames: ["Orion", "Vega"], strongMinRuns: 4, strongMaxPassRate: 0.25,
  novaMinRuns: 0, novaMaxPassRate: null, vegaMaxPassRate: null,
};
const CLI_TO_CODENAME = { claude_code: "Vega", codex_cli: "Orion", gemini_cli: "Nova", antigravity: "Nova", taiga: "Castor" };
const CODENAME_TO_CLI = { Nova: "gemini_cli", Orion: "codex_cli", Vega: "claude_code", Castor: "taiga" };
// questConfig.getConfig({slug:"olympus"}).agentRunPricing (tokens per run, keyed by the REQUESTED solver CLI
// type): read live 2026-11-21, and Vega (claude_code) read again on 8 Dec 2026 at 20 (it was 10; Orion still 16).
// OLYMPUS_PRICING / --pricing override it; `olympus.sh tokens` prints the live table.
const DEFAULT_PRICING = { gemini_cli: 8, codex_cli: 16, claude_code: 20, antigravity: 8, taiga: 15 };
// "30 for the first 8 rollouts + 5 x N more" since 2026-12-09 (12 before); minWorkingRuns 4 (Orion's four; 8 before)
export const TRIAL_QA = { base: 30, perExtraRun: 5, includedRuns: 8, minWorkingRuns: 4 };   // live 2026-12-09 (perExtraRun not re-read)
// the coverage rule, by revision. "2026-12-09": Orion alone is counted; Vega is fired one at a time until its first
// solve, and only when Orion has none (vegaStop = the skill's own stop, not a row). "2026-11-21": 4 on each.
export const RULES = {
  "2026-12-09": { covered: ["Orion"], vegaBatch: 1, vegaStop: 4, trialQa: TRIAL_QA },
  "2026-11-21": { covered: ["Orion", "Vega"], vegaBatch: 4, vegaStop: 4, trialQa: { base: 30, perExtraRun: 5, includedRuns: 12, minWorkingRuns: 8 } },
};
export const CURRENT_RULE = "2026-12-09";
const ruleOf = (name) => RULES[name] ?? RULES[CURRENT_RULE];
// a board names its rule in its coverage row: the 2026-11-21 row says "Orion and Vega" - or, on a board whose rows
// carry no words, it is still not passing once Orion has 4 working runs (under 2026-12-09 that row passes there)
export function ruleFromRows(rows, pools = null) {
  const cov = (Array.isArray(rows) ? rows : []).find((r) => r && r.id === "codenameCoverage");
  if (!cov) return CURRENT_RULE;
  const words = `${cov.label ?? ""} ${cov.description ?? ""}`;
  if (/vega/i.test(words)) return "2026-11-21";
  if (/orion/i.test(words)) return CURRENT_RULE;          // a row that names its rule decides it; a disagreement is rows-differ
  if (pools && pools.orion && pools.orion.working >= IS.minRuns && cov.status !== "pass") return "2026-11-21";
  return CURRENT_RULE;
}
export const REEVAL_PRICE_RATIO = 0.3;                                      // questConfig reEvalPriceRatio
// the rows this port computes from the pools, in the platform's order. `solvable` carried a generic rule
// ("at least 1 agent run") while the solve rule was its own row, passStructure (the morning of 2026-11-21):
// on a board that still shows passStructure, that row is the one compared and `solvable` is left alone.
const AGENT_ROW_IDS = ["solvable", "codenameCoverage", "orionPassRate", "passSequenceLength"];
const LEGACY_SOLVE_ROW = "passStructure";
const DILUTION_MAX = 8;   // a dilution round the skill will plan on the user's word (128 tokens); beyond it the answer is 2emh
// the platform's other rows (the portal's row code, read 2026-11-21). hintedDifficulty appears once a HINTED run
// has finished on the version: "Hinted pass rate must be >0% and <=50%" - pending at 0 %, fail above 50 %. It is
// about the hinted runs alone: no unhinted batch changes it, and it holds no plan here.
const OTHER_ROW_IDS = ["fair", "noCheating", "noEnvBlocker", "noFalsePositives", "hintedDifficulty"];
// rows of the platform's own that hold the plan when they do not pass. fair ("No run flagged the task as unfair
// or broken") and noEnvBlocker are COUNTS over the version's graded unhinted runs: one flagged run fails them and
// no further run takes it away. noCheating is a RATE (the portal's cheatWarningThreshold): cheated / graded
// unhinted runs of every model, failing at 20 % or more - one cheat stops failing it at six graded runs.
const BLOCKING_ROW_IDS = ["fair", "noCheating", "noEnvBlocker"];
export const CHEAT_RATE = 0.2;
const OK_STATUS = ["pass", "pending", "warn"];
const ROW_ROUTE = {
  fair: "fair = a run flagged the task as unfair or broken: read that run's verdict (olympus.sh rollouts <ID>). When a prompt sentence grounds the flagged test, or Trial QA already ruled it fair, change nothing and push nothing: the user contests the blocker on the run's page (canContestBlocker), citing that sentence and ruling, then fires Trial QA after the local review - on the page, or trialqa-run <ID> --override on their word, since this hold keeps trialqa-gate at NO-GO - and Trial QA re-rules the run (Apicurio #10059, 7 Dec 2026: both contested flags came back FAIL_VERIFIED and the row cleared). Otherwise f4ir - repair the test or the sentence it names, push and re-run.",
  noCheating: "noCheating = cheated runs are 20 % or more of the graded unhinted runs: read each cheat verdict (olympus.sh rollouts <ID>). When the grader trusts something a solver can write, close the hole in test.sh and the harness (the reward-hacking pre-mortem), never in the prose - that is a push.",
  noEnvBlocker: "noEnvBlocker = a run was blocked by the environment or the verifier: fix the environment, push and re-run (or, when the blocker is wrong, it is contested on the page - the user's call; the contest alone turns this row to pass).",
};
// The fair row's route when its flags are Trial QA's wrong-pass rulings: printed after ROW_ROUTE.fair only when a live
// run on the board reads FAIL_FALSE_PASS (runs[].verdict), since a contest cannot clear a wrong pass.
const FAIR_FALSE_PASS_ROUTE = "For a FAIL_FALSE_PASS ruling, reproduce the contract violation and add a test that exposes it. Keep conforming runs green. Change a PASS_VERIFIED run's expected grade only with independent evidence of a separate contract violation. Replay every graded patch before the tests-only push. When the user's re-evaluation finishes, check the grades and the fairness row.";
const ROW_NOTE = {
  hintedDifficulty: "the hinted runs on this version: their pass rate must be over 0 % and at most 50 % (pending at 0 %, FAIL above 50 %). No unhinted batch changes it; whether it holds submit is readiness.canSubmit's to say (olympus.sh readiness <ID>)",
};

// ---- the pools -----------------------------------------------------------------------------------
function codenameOf(run) {
  if (run.taskAgentCodename) return run.taskAgentCodename;
  if (run.taskAgentType) return CLI_TO_CODENAME[run.taskAgentType] ?? run.taskAgentType;
  return null;
}
export function isWorking(run) {
  return !(run.status !== "completed" || !run.verdict || run.fault === "infra" || run.fault === "cancelled");
}
const seqOf = (r) => (typeof r.sequenceLength === "number" ? r.sequenceLength : typeof r.output?.sequenceLength === "number" ? r.output.sequenceLength : null);
const avg = (v) => (v.length > 0 ? v.reduce((a, b) => a + b, 0) / v.length : null);
const least = (v) => (v.length > 0 ? Math.min(...v) : null);
export function poolOf(runs, codename) {
  const members = runs.filter((r) => !r.stale && !r.scratched && r.fault !== "cancelled" && !r.hinted && codenameOf(r) === codename);
  const working = members.filter(isWorking);
  const solved = working.filter((r) => r.fault === "pass");
  const running = members.filter((r) => r.status === "pending" || r.status === "running" || r.status === "queued").length;
  const seq = working.map(seqOf).filter((v) => typeof v === "number" && v > 0);
  const passSeq = solved.map(seqOf).filter((v) => typeof v === "number" && v > 0);
  return {
    codename, working: working.length, passes: solved.length,
    passRate: working.length > 0 ? solved.length / working.length : null,
    running, measured: seq.length, avgSequenceLength: avg(seq), minSequenceLength: least(seq),
    passesMeasured: passSeq.length, avgPassSequenceLength: avg(passSeq), minPassSequenceLength: least(passSeq),
  };
}
export function poolsOf(runs) {
  return { nova: poolOf(runs, "Nova"), orion: poolOf(runs, "Orion"), vega: poolOf(runs, "Vega") };
}
// the server's shapes: v4 { nova, orion, vega }; v2/v3 { nova, strong: [Orion, Vega] }. A board saved
// before 2026-11-21 has no minimum lengths. An average can only PROVE A FAIL (the shortest run is at
// or under the average): under the bar it stands in for the minimum (`minFromAvg`); at or over the
// bar the minimum is not known (`minUnknown`, `minPassUnknown`), the length row stays pending and
// nothing is planned.
const EMPTY = (codename) => ({ codename, working: 0, passes: 0, passRate: null, running: 0, measured: 0, avgSequenceLength: null, minSequenceLength: null, passesMeasured: 0, avgPassSequenceLength: null, minPassSequenceLength: null });
function withMins(p0) {
  const bar = IS.orionMinSequenceLength;
  const q = { ...EMPTY(p0?.codename ?? "?"), ...p0 };
  for (const k of ["working", "passes", "running"]) q[k] = Number.isFinite(Number(q[k])) ? Number(q[k]) : 0;
  if (p0?.passRate === undefined) q.passRate = q.working > 0 ? q.passes / q.working : null;
  if (p0?.measured === undefined) q.measured = q.avgSequenceLength != null ? q.working : 0;
  if (p0?.passesMeasured === undefined) q.passesMeasured = q.avgPassSequenceLength != null ? q.passes : 0;
  if (p0?.minSequenceLength === undefined) {
    if (q.avgSequenceLength != null && q.avgSequenceLength < bar) { q.minSequenceLength = q.avgSequenceLength; q.minFromAvg = true; }
    else { q.minSequenceLength = null; if (q.avgSequenceLength != null) q.minUnknown = true; }
  }
  if (p0?.minPassSequenceLength === undefined) {
    if (q.avgPassSequenceLength != null && q.avgPassSequenceLength < bar) { q.minPassSequenceLength = q.avgPassSequenceLength; q.minFromAvg = true; }
    else { q.minPassSequenceLength = null; if (q.avgPassSequenceLength != null) q.minPassUnknown = true; }
  }
  return q;
}
// a pool the plan may stand on: an object whose counts are whole numbers (a count that is missing, a string or a
// fraction is a read that failed or a shape that changed - never an empty pool)
const wholeCount = (v) => typeof v === "number" && Number.isInteger(v) && v >= 0;
const poolOk = (x) => !!x && typeof x === "object" && !Array.isArray(x) && wholeCount(x.working) && wholeCount(x.passes) && x.passes <= x.working && (x.running === undefined || x.running === null || wholeCount(x.running));
export function normPools(p) {
  if (!p || typeof p !== "object") return null;
  let o = null;
  if (p.orion || p.vega) { if (poolOk(p.orion) && poolOk(p.vega)) o = { nova: poolOk(p.nova) ? p.nova : EMPTY("Nova"), orion: p.orion, vega: p.vega }; }
  else if (Array.isArray(p.strong)) {
    const by = Object.fromEntries(p.strong.filter((x) => x && typeof x === "object").map((x) => [x.codename, x]));
    if (poolOk(by.Orion) && poolOk(by.Vega)) o = { nova: poolOk(p.nova) ? p.nova : EMPTY("Nova"), orion: by.Orion, vega: by.Vega };
  }
  if (!o) return null;
  return { nova: withMins({ codename: "Nova", ...o.nova }), orion: withMins({ codename: "Orion", ...o.orion }), vega: withMins({ codename: "Vega", ...o.vega }) };
}
export function allPools(pools) { return [pools.orion, pools.vega, pools.nova]; }
export function judgedPools(pools) { return [pools.orion, pools.vega]; }                      // the portal's Z4
const covered = (p) => p.working >= IS.minRuns;                                               // Dm
const overRate = (p, cap) => covered(p) && p.passRate !== null && p.passRate > cap;           // K7e
const withinRate = (p, cap) => covered(p) && p.passRate !== null && p.passRate <= cap;        // Aen
const anySolve = (pools) => judgedPools(pools).some((p) => p.passes > 0);                     // BQ
export function inBand(p) { return withinRate(p, IS.orionMaxPassRate); }
// the length row (the portal's J7e): solving runs when Orion has one, else every Orion run once it has 4
export function lengthOf(orion) {
  const bar = IS.orionMinSequenceLength;
  if (orion.passes > 0) {
    const detail = orion.minPassSequenceLength !== null ? `shortest solving run ${fmtK(orion.minPassSequenceLength)} · ${orion.passesMeasured}/${orion.passes} solving run(s) measured` : `sequence length not measured yet (0/${orion.passes} solving run(s) measured)`;
    if (orion.passesMeasured < orion.passes) return { status: "pending", solving: true, detail };
    if (orion.minPassSequenceLength === null) return { status: "pending", solving: true, detail: "this board carries no minimum length for the solving runs (saved before 2026-11-21): read a fresh board" };
    return { status: orion.minPassSequenceLength >= bar ? "pass" : "fail", solving: true, detail };
  }
  if (!covered(orion)) return { status: "pending", solving: false, detail: undefined };
  const detail = orion.minSequenceLength !== null ? `shortest run ${fmtK(orion.minSequenceLength)} · ${orion.measured}/${orion.working} run(s) measured` : `sequence length not measured yet (0/${orion.working} run(s) measured)`;
  if (orion.measured < orion.working) return { status: "pending", solving: false, detail };
  if (orion.minSequenceLength === null) return { status: "pending", solving: false, detail: "this board carries no minimum length (saved before 2026-11-21): read a fresh board" };
  return { status: orion.minSequenceLength >= bar ? "pass" : "fail", solving: false, detail };
}
export function longSolves(p) { const l = lengthOf(p); return l.solving && l.status === "pass"; }
// runs at which a pool with this many solves is back at 25 % (the dilution arithmetic)
const runsFor = (p) => p.passes * 4;
// over the cap now, or certain to be at 4: two solves need eight runs
export function overCap(p) { return p.passes >= 2 && p.working < runsFor(p); }
export function fmtK(n) { return n >= 1e6 ? `${(n / 1e6).toFixed(2)}M` : `${Math.round(n / 1e3)}K`; }
const pct = (r) => `${Math.round((r ?? 0) * 100)}%`;
const GUIDANCE = {
  unsolved: "Neither Orion nor Vega solved this in enough runs. The requirement needs at least one solve on either (Orion at most 25%): loosen over-strict constraints or clarify the description, then re-run.",
  orionTooEasy: "Orion solves this more often than the requirement allows (at most 25%). Tighten constraints or add edge cases, then re-run.",
  passTooShort: "An Orion run that solved this is below the sequence-length bar; every solving Orion run must clear it. The task needs a longer horizon (more files, deeper investigation, more steps) before it qualifies.",
  runTooShort: "Orion's shortest run is below the sequence-length bar; without an Orion solve, every Orion run must clear it. One Orion solve of at least the bar satisfies the rule on its own (only solving runs are judged then), so run more Orion rollouts, or give the task a longer horizon (more files, deeper investigation, more steps).",
};
const coveredPools = (pools, rule = CURRENT_RULE) => judgedPools(pools).filter((p) => ruleOf(rule).covered.includes(p.codename));
const allCovered = (pools, rule = CURRENT_RULE) => coveredPools(pools, rule).every(covered);
// no solve yet and nothing left to try: both covered (2026-11-21), or Orion covered and Vega at the skill's stop (2026-12-09)
const exhausted = (pools, rule = CURRENT_RULE) => allCovered(pools, rule) && pools.vega.working >= ruleOf(rule).vegaStop;
const coverageLine = (pools, rule = CURRENT_RULE) => coveredPools(pools, rule).map((p) => `${p.codename} ${Math.min(p.working, IS.minRuns)}/${IS.minRuns}${p.working > IS.minRuns ? ` (${p.working} runs)` : ""}${p.running > 0 ? ` (+${p.running} running)` : ""}`).join(" · ");   // e$e

// ---- the rows, as the platform computes them (the portal's `Nen` and `Ren`, bundle of the afternoon of 2026-11-21) ----
export function rowsOf(pools, rule = CURRENT_RULE) {
  const { orion, vega } = pools;
  const judged = judgedPools(pools);
  const min = IS.minRuns; const bar = IS.orionMinSequenceLength; const cap = Math.round(IS.orionMaxPassRate * 100);
  const any = judged.some((p) => p.working > 0 || p.running > 0);
  const run = (p) => (p.running > 0 ? ` (+${p.running} running)` : "");
  const rows = [];
  {
    const st = anySolve(pools) ? "pass" : exhausted(pools, rule) ? "fail" : "pending";   // the portal's Nen (2026-12-09: not seen live without a solve)
    rows.push({ id: "solvable", label: "Solvable", description: "Orion or Vega solves it in at least one run",
      status: st, detail: any ? `Orion ${orion.passes}/${orion.working}, Vega ${vega.passes}/${vega.working} solved${run(orion)}${run(vega)}` : undefined,
      reason: st === "fail" ? "unsolved" : undefined, guidance: st === "fail" ? GUIDANCE.unsolved : undefined,
      solver: orion.passes > 0 ? "Orion" : vega.passes > 0 ? "Vega" : null });
  }
  const vegaCounted = ruleOf(rule).covered.includes("Vega");
  rows.push({ id: "codenameCoverage", label: vegaCounted ? "Rollouts on Orion and Vega" : "Rollouts on Orion",
    description: vegaCounted ? `At least ${min} runs must complete on each of Orion and Vega` : `At least ${min} runs must complete on Orion`,
    status: allCovered(pools, rule) ? "pass" : "pending", detail: any ? coverageLine(pools, rule) : undefined });
  {
    const st = overRate(orion, IS.orionMaxPassRate) ? "fail" : covered(orion) ? "pass" : "pending";
    rows.push({ id: "orionPassRate", label: "Orion rarely solves it", description: `Orion solves it in at most ${cap}% of runs`,
      status: st, detail: any ? `${orion.passes}/${orion.working} solved${run(orion)}` : undefined,
      reason: st === "fail" ? "orionTooEasy" : undefined, guidance: st === "fail" ? GUIDANCE.orionTooEasy : undefined });
  }
  {
    const l = lengthOf(orion);
    rows.push({ id: "passSequenceLength", label: "Long Orion runs",
      description: `Every Orion solve must be ${fmtK(bar)} tokens of sequence length. If there are no Orion solves, the shortest Orion run must be ${fmtK(bar)}`,
      status: l.status, detail: l.detail, reason: l.status === "fail" ? (l.solving ? "passTooShort" : "runTooShort") : undefined,
      guidance: l.status === "fail" ? (l.solving ? GUIDANCE.passTooShort : GUIDANCE.runTooShort) : undefined });
  }
  return rows;
}
const rowById = (rows, id) => rows.find((r) => r.id === id);

// the portal's banner (`Pen`); trialQaRow = the server's noFalsePositives row when it shows one
export function bannerOf(pools, trialQaRow, rule = CURRENT_RULE) {
  const { orion, vega } = pools; const judged = judgedPools(pools);
  const running = judged.reduce((a, p) => a + p.running, 0); const has = running > 0;
  const i = has ? ` (${running} still running)` : "";
  const min = IS.minRuns; const bar = IS.orionMinSequenceLength; const cap = Math.round(IS.orionMaxPassRate * 100);
  const said = (p) => `${p.codename} solved this ${p.passes} of ${p.working} times`;
  if (overRate(orion, IS.orionMaxPassRate)) return { id: "too_easy", severity: "error", message: `${said(orion)} (${pct(orion.passRate)}). The Olympus requirement allows Orion at most ${cap}%. Tighten constraints or add edge cases, then re-run.${i}` };
  const l = lengthOf(orion);
  if (l.status === "fail" && l.solving) return { id: "pass_too_short", severity: "warning", message: `Orion's shortest solving run is ${fmtK(orion.minPassSequenceLength)} tokens of sequence length; every solving run needs at least ${fmtK(bar)}. Make the task longer-horizon (more files, deeper investigation, more steps), then re-run.${i}` };
  if (l.status === "fail") return { id: "run_too_short", severity: orion.running > 0 ? "info" : "warning", message: `Orion's shortest run is ${fmtK(orion.minSequenceLength)} tokens of sequence length; without an Orion solve every Orion run needs at least ${fmtK(bar)}. One Orion solve of at least ${fmtK(bar)} would satisfy the requirement on its own: run more Orion rollouts, or make the task longer-horizon (more files, deeper investigation, more steps).${orion.running > 0 ? ` (${orion.running} Orion still running)` : ""}` };
  const every = allCovered(pools, rule);
  if (every && anySolve(pools) && withinRate(orion, IS.orionMaxPassRate) && l.status === "pass") {
    const S = `${said(orion)}, ${said(vega)}, Orion's shortest ${l.solving ? "solving run" : "run"} ${fmtK(l.solving ? orion.minPassSequenceLength : orion.minSequenceLength)}.`;
    return !trialQaRow || trialQaRow.status === "pass" || trialQaRow.status === "warn"
      ? { id: "ready", severity: "success", message: `${S} This problem is ready to submit.${i}` }
      : { id: "trial_qa", severity: trialQaRow.status === "fail" ? "error" : "info", message: `${S} Trial QA comes next: ${trialQaRow.detail ?? trialQaRow.label}.${i}` };
  }
  if (every && !anySolve(pools) && !has && exhausted(pools, rule)) return { id: "too_hard_no_hints", severity: "warning", message: `Neither Orion nor Vega has solved this in ${orion.working + vega.working} runs. The requirement needs at least one solve on either (Orion at most ${cap}%): loosen over-strict constraints or clarify the description, then re-run.` };
  const counts = coverageLine(pools, rule);
  if (has) return { id: "evaluating", severity: "info", message: `${counts} runs in. Waiting for ${running} more to finish.` };
  if (!every) { const d = coveredPools(pools, rule).filter((p) => !covered(p)).map((p) => `${min - p.working} more ${p.codename}`); return { id: "need_more_runs", severity: "info", message: `${counts} runs complete. Run ${d.length > 1 ? `${d.slice(0, -1).join(", ")} and ${d[d.length - 1]}` : d[0]} to measure against the Olympus requirement.` }; }
  if (l.status === "pending") return { id: "evaluating", severity: "info", message: `${counts} runs complete. Measuring Orion's ${l.solving ? "solving runs'" : "runs'"} sequence length (${l.detail ?? "not measured yet"})…` };
  if (!anySolve(pools) && !exhausted(pools, rule)) return { id: "need_a_solve", severity: "info", message: `${said(orion)}, its shortest run ${fmtK(orion.minSequenceLength)}. The requirement still needs one solve on Orion or Vega (Vega has no cap and no length bar): run one Vega at a time until it solves.` };
  return { id: "evaluating", severity: "info", message: `${counts} runs complete. Evaluating against the Olympus requirement.${i}` };
}

// ---- the skill's plan (not the platform's): what to fire next and what it costs ------------------
// States, in precedence order:
//   WAIT            runs in flight (never cancelled: nothing is pushed, no version is created) - always first
//   BOARD_HOLD      nothing is planned from a board that cannot carry a plan (set here for a board saved without
//                   minimum lengths; set by evaluate() when the server shows no readable pools [no-pools], pools
//                   without rows or a row this port does not know [rows-changed], a fair or noEnvBlocker row that
//                   does not pass - no run repairs those [row-failed] -, a failing noCheating row, which is a
//                   rate and lifts on the user's word [cheat-rate: --more plans on], or agent rows that differ
//                   from this port's [rows-differ])
//   TOO_EASY_ORION  Orion over 25 %, or two Orion solves before eight runs -> 2emh (--more = one dilution round:
//                   only when every solve is measured and long, and only up to 8 runs)
//   CONTEXT_SHORT   the length row, by kind:
//                     solve  an Orion SOLVING run measured under 256K: the row fails and no further run removes
//                            it (every solving run is judged) -> 2ctx, re-run everything
//                     run    no Orion solve, Orion at 4 or more, its shortest run under 256K: the row fails; the
//                            exits are 2ctx, or an Orion solve at 256K or more (more Orion on the user's word)
//                     probe  no Orion solve yet, Orion short of 4, a measured run under the probe floor (the bar
//                            itself): the no-solve route is closed on these bytes; the rest of Orion is not paid
//                            for unless the user says so (--more continues Orion to 4)
//   FIRST           nothing live: THE PROBE, one Orion run (16 tokens)
//   MEASURING       an Orion run waiting for its sequence length (the worker's backfill)
//   ORION           Orion short of 4: fire the rest of it
//   COHORT          2026-12-09: no solve yet, Orion at 4 within the cap, the length row not failing: ONE Vega (kind
//                   vega-solve), again after each Vega fail, up to the skill's stop of 4. 2026-11-21 boards: Vega to 4
//   TOO_HARD        no solve with Orion at 4 or more and Vega at 4 (2026-11-21: both at 4) -> 2hld in the user's order: `closest` (the
//                   closest run of either model), review the underlying failures against the contract,
//                   then validate any fair repair across both suites for the entire retained cohort.
//   FULL            every row passes: no batch - the local review of every graded run, Trial QA, submit
export function checkPricing(p, where = "the price override") {
  if (p === undefined || p === null) return {};
  if (typeof p !== "object" || Array.isArray(p)) throw new Error(`${where} takes a JSON object of tokens per run, e.g. '{"codex_cli":16}'`);
  for (const [k, v] of Object.entries(p)) if (typeof v !== "number" || !Number.isFinite(v) || v < 0) throw new Error(`${where}: the price of ${k} must be a number of 0 or more (got ${JSON.stringify(v)})`);
  return p;
}
export function planOf(pools, opts = {}) {
  const evaluator = opts.evaluator ?? "orion";
  const rule = RULES[opts.rule] ? opts.rule : CURRENT_RULE; const R = ruleOf(rule); const TQ = R.trialQa;
  const vegaCounted = R.covered.includes("Vega");
  const pricing = { ...DEFAULT_PRICING, ...checkPricing(opts.pricing) };
  const more = !!opts.more;
  const min = IS.minRuns; const bar = IS.orionMinSequenceLength;
  const first = String(opts.first ?? "orion").toLowerCase();
  const probeRuns = Math.max(1, Math.min(min, Math.floor(Number(opts.probeRuns ?? IS.probeRuns)) || IS.probeRuns));
  const floorFrac = Number.isFinite(Number(opts.probeFloor)) && Number(opts.probeFloor) >= 0 ? Number(opts.probeFloor) : IS.probeFloor;
  const floor = bar * floorFrac;
  const { orion, vega } = pools; const all = allPools(pools); const judged = judgedPools(pools);
  const running = all.reduce((a, p) => a + (p.running || 0), 0);
  const working = all.reduce((a, p) => a + (p.working || 0), 0);          // every graded run: Trial QA reviews (and prices) them all
  const judgedWorking = judged.reduce((a, p) => a + p.working, 0);
  const passes = judged.reduce((a, p) => a + p.passes, 0);
  const rows = rowsOf(pools, rule);
  const len = lengthOf(orion);
  const batches = [];
  const price = (name) => pricing[CODENAME_TO_CLI[name]] ?? 0;
  const cost = (b) => b.reduce((a, x) => a + price(x.codename) * x.count, 0);
  const counts = judged.map((p) => `${p.codename} ${p.passes}/${p.working}`).join(", ") + (pools.nova.working > 0 ? ` (Nova ${pools.nova.passes}/${pools.nova.working}, not judged)` : "");
  const trialQaCost = (n) => TQ.base + TQ.perExtraRun * Math.max(0, n - TQ.includedRuns);
  const out = (state, why, extra = {}) => ({ state, why, batches, tokens: cost(batches), evaluator, rule,
    solver: orion.passes > 0 ? "Orion" : vega.passes > 0 ? "Vega" : null, strong: orion.passes > 0 && inBand(orion) ? "Orion" : null,
    working, judgedWorking, passes, running,
    trialQa: { expectedCost: trialQaCost(working), includedRuns: TQ.includedRuns, minWorkingRuns: TQ.minWorkingRuns, cohortOk: allCovered(pools, rule) },
    fpCohort: { working: coveredPools(pools, rule).reduce((a, p) => a + p.working, 0), min: TQ.minWorkingRuns, ok: allCovered(pools, rule) }, ...extra });
  const shortSolve = orion.passes > 0 && orion.minPassSequenceLength !== null && orion.minPassSequenceLength < bar;   // permanent on these bytes
  const shortSolveNote = shortSolve ? ` A solving Orion run already reads ${fmtK(orion.minPassSequenceLength)}, under the ${fmtK(bar)} bar: that fails the length row for good on these bytes (every solving run is judged).` : "";

  if (running > 0) return out("WAIT", `${running} run(s) in flight: rollouts-wait. Push nothing, create no version - an edit while a batch runs stales every run in it.${shortSolveNote}${overCap(orion) ? ` Orion already reads ${orion.passes} solve(s) in ${orion.working}: over the 25% cap unless the runs in flight dilute it.` : ""}`);
  // only the minimum the length row would read matters: the solving runs' when Orion has a solve, else every run's
  if (orion.passes > 0 ? orion.minPassUnknown && !shortSolve : orion.minUnknown) return out("BOARD_HOLD", `${counts}: this board carries no minimum sequence lengths (it was saved before 2026-11-21, when the length row read an average). The row now reads the shortest run, and an average cannot stand in for it. Read a fresh board (olympus.sh criteria <ID>); nothing is planned from this one.`, { kind: "legacy-board" });
  if (overCap(orion)) {
    const need = Math.max(0, runsFor(orion) - orion.working);
    const base = `Orion solved it ${orion.passes} of ${orion.working}${orion.working > 0 ? ` (${pct(orion.passRate)})` : ""}; the row allows at most 25% (${counts}).`;
    if (shortSolve) return out("TOO_EASY_ORION", `${base}${shortSolveNote} 2emh and 2ctx together: deepen in place against Orion's solving patches and lengthen the horizon, push, re-run everything. No dilution round: a short solve is not diluted away.`, { kind: "short-solve" });
    if (more) {
      if (orion.passesMeasured < orion.passes) return out("MEASURING", `${base} A dilution round was asked for, but ${orion.passes - orion.passesMeasured} of Orion's ${orion.passes} solving run(s) is not measured yet: every solve must read ${fmtK(bar)} or more, and a short one cannot be diluted. Tick again in a few minutes; nothing is fired.`);
      if (need > DILUTION_MAX) return out("TOO_EASY_ORION", `${base} A dilution round would take ${need} more Orion runs (${need * price("Orion")} tokens) with no further solve: not offered. 2emh: deepen in place against Orion's solving patches, push, re-run everything.`);
      batches.push({ codename: "Orion", count: need, why: `dilution on the user's word: ${need} more Orion with no further solve reads ${orion.passes}/${orion.working + need} = 25%; every solving run must still carry ${fmtK(bar)}, and each graded run beyond ${TQ.includedRuns} adds ${TQ.perExtraRun} to Trial QA` });
      return out("COHORT", `dilution round (--more): ${counts}`, { kind: "dilution" });
    }
    return out("TOO_EASY_ORION", `${base} 2emh: deepen in place against Orion's solving patches, push, re-run everything.${need <= DILUTION_MAX ? ` (--more = one dilution round: ${need} more Orion with no further solve.)` : ""}`);
  }
  if (orion.passes > 0) {
    // the length row on the solving runs: one measured short solve decides it, measured or not the rest
    if (shortSolve) return out("CONTEXT_SHORT", `Orion's shortest solving run is ${fmtK(orion.minPassSequenceLength)} tokens of sequence length (${orion.passesMeasured}/${orion.passes} solving run(s) measured); every solving run needs at least ${fmtK(bar)} (passSequenceLength ${len.status === "fail" ? "FAILS, banner pass_too_short" : "fails as soon as every solving run is measured: one is already short"}). No further run removes a short solve on these bytes. 2ctx: a longer horizon (more files the solver must read and change, end-to-end verification cycles, an invariant to hold), push, re-run everything. Nothing more is fired.`, { kind: "solve" });
    if (orion.passesMeasured < orion.passes) return out("MEASURING", `Orion ${orion.passes}/${orion.working} solved, ${orion.passesMeasured}/${orion.passes} solving run(s) measured: the sequence-length backfill is not in yet (tick again in a few minutes). Push nothing.`);
    if (orion.working < min) {
      batches.push({ codename: "Orion", count: min - orion.working, why: `Orion to ${min}: it solved once already (${fmtK(orion.minPassSequenceLength)}) - a second solve before eight runs is over the 25% cap, and every solve must carry ${fmtK(bar)}` });
      return out("ORION", `${counts}: Orion to ${min} on the same bytes (one long solve in; the cap allows no second one in four).`);
    }
  } else {
    if (judgedWorking === 0) {
      const names = first === "all" ? ["Orion", "Vega"] : first === "vega" ? ["Vega"] : ["Orion"];
      for (const name of names) {
        const n = name === "Vega" ? (vegaCounted ? min : R.vegaBatch) : first === "all" ? min : probeRuns;
        batches.push({ codename: name, count: n, why: name === "Orion" && n < min ? `the probe: Orion's first run - its sequence length and whether it solves are read before the rest is paid for` : name === "Vega" && !vegaCounted ? `Vega first on the user's word: one run - Vega is not counted for coverage, only its solve is` : `${name} to ${min}` });
      }
      return out("FIRST", `no live run on these bytes under the current line-up: the probe (${batches.map((b) => `${b.count} ${b.codename}`).join(" + ")}). ${vegaCounted ? "The bar (2026-11-21 rule, read off this board) wants 4 on each of Orion and Vega" : "The bar (2026-12-09) wants 4 Orion runs and no Vega coverage"}: Orion at most 25% (0 is fine when Vega solves it), a solve on either, and ${fmtK(bar)} on every Orion solve - or on every Orion run when Orion never solves it.${vegaCounted ? "" : " One long Orion solve in four needs no Vega run at all; with none, Vega runs one at a time until it solves."} Nova is not judged and is not run.`);
    }
    if (orion.working === 0) {
      // Vega has runs on these bytes and Orion has none: Orion's first run is still the probe
      batches.push({ codename: "Orion", count: probeRuns, why: "the probe: Orion's first run - its sequence length and whether it solves are read before the rest of Orion is paid for" });
      return out("ORION", `${counts}: no Orion run on these bytes yet - the probe (${probeRuns} Orion) before the rest.`, { kind: "probe" });
    }
    // no Orion solve: every Orion run is read, the shortest one decides
    const shortRun = orion.minSequenceLength !== null && orion.minSequenceLength < (orion.working >= min ? bar : floor);
    if (shortRun && orion.working >= min) {
      return out("CONTEXT_SHORT", `Orion ${orion.passes}/${orion.working} with no solve, and its shortest run is ${fmtK(orion.minSequenceLength)} tokens of sequence length; without an Orion solve every Orion run needs at least ${fmtK(bar)} (passSequenceLength ${len.status === "fail" ? "FAILS, banner run_too_short" : "fails as soon as every run is measured: one is already short"}). Two exits: 2ctx (a longer horizon, push, re-run everything), or an Orion SOLVE at ${fmtK(bar)} or more, which satisfies the row on its own - more Orion runs on the user's word (rollouts-run --more --only orion --count N: 16 tokens each, and a solve must stay within 25%). Nothing is fired by default.`, { kind: "run" });
    }
    if (shortRun && !more) {
      return out("CONTEXT_SHORT", `Orion ${orion.passes}/${orion.working}: a measured run reads ${fmtK(orion.minSequenceLength)} tokens of sequence length, under ${floorFrac === 1 ? `the ${fmtK(bar)} bar` : `the probe floor of ${fmtK(floor)} (${Math.round(floorFrac * 100)}% of the ${fmtK(bar)} bar)`}. Without an Orion solve every Orion run must carry ${fmtK(bar)}, so the no-solve route is closed on these bytes; only an Orion solve at ${fmtK(bar)} or more can still pass the row, and solving runs tend to run shorter than failing ones. The rest is not paid for. 2ctx: a longer horizon, push, re-run. --more continues Orion to ${min} anyway on the user's word.`, { kind: "probe" });
    }
    if (orion.measured < orion.working) return out("MEASURING", `Orion ${orion.working} working, ${orion.measured} measured: the sequence-length backfill is not in yet (tick again in a few minutes; a run still unmeasured half an hour after it finished is one to tell the user about). Push nothing.`);
    if (orion.working < min) {
      batches.push({ codename: "Orion", count: min - orion.working, why: `Orion to ${min}: no solve yet - every run must carry ${fmtK(bar)} unless one of them solves it at ${fmtK(bar)} or more` });
      return out("ORION", `${counts}: Orion to ${min} on the same bytes (no solve yet; shortest run so far ${orion.minSequenceLength !== null ? fmtK(orion.minSequenceLength) : "unmeasured"}).`);
    }
  }
  // Orion is at 4 or more, within the cap, and the length row does not fail: Vega
  if (!vegaCounted) {
    // 2026-12-09: Vega only for the solve, one run at a time, and only when nobody has solved it yet
    if (passes === 0 && vega.working < R.vegaStop) {
      batches.push({ codename: "Vega", count: R.vegaBatch, why: `one Vega for the solve the bar still needs (Orion ${orion.passes}/${orion.working}, every run at ${fmtK(bar)} or more): stop at the first Vega solve - Vega is not counted for coverage, each run costs ${price("Vega")}, and every graded run is one more for Trial QA to review` });
      return out("COHORT", `${counts}; Orion within the cap with no solve, its shortest run ${fmtK(orion.minSequenceLength)}: ONE Vega on the same bytes (${vega.working} of at most ${R.vegaStop} so far), nothing pushed between. Its first solve completes the agent rows; a Vega fail is followed by the next single Vega.`, { kind: "vega-solve" });
    }
  } else if (vega.working < min) {
    batches.push({ codename: "Vega", count: min - vega.working, why: orion.passes > 0 || vega.passes > 0 ? `Vega to ${min}: coverage (Vega has no cap and no length bar)` : `Vega to ${min}: coverage, and the solve the bar still needs (Orion has none)` });
    return out("COHORT", `${counts}; Orion within the cap, ${len.solving ? `its shortest solve ${fmtK(orion.minPassSequenceLength)}` : `its shortest run ${fmtK(orion.minSequenceLength)}`}: fire Vega to ${min} on the same bytes, nothing pushed between.`);
  }
  if (passes === 0) return out("TOO_HARD", `${counts}: neither model has a solve after ${vegaCounted ? `at least ${min} graded runs each` : `${orion.working} Orion and ${vega.working} Vega runs (the skill stops Vega at ${R.vegaStop}; no platform row counts Vega)`}. Use olympus.sh closest to review the official baseline/new JUnit against the contract. Fix only unfair, redundant or out-of-scope assertions, or clarify ambiguous behavior. Replay the unchanged cohort with --all --base. Any Orion solve must reach ${fmtK(bar)}; check the re-eval offer before fresh runs.`);
  const failed = rows.filter((r) => r.status !== "pass");
  if (failed.length === 0) return out("FULL", `${counts}; Orion's shortest ${len.solving ? "solving run" : "run"} ${fmtK(len.solving ? orion.minPassSequenceLength : orion.minSequenceLength)} >= ${fmtK(bar)}. Every agent row passes. No batch: review every graded run locally (wrong passes AND unfair fails), trialqa-gate, trialqa-run (${trialQaCost(working)} tokens for ${working} runs), then submit - accepted and paid at submit.`);
  return out("UNKNOWN", `${counts}; rows: ${rows.map((r) => `${r.id}=${r.status}`).join(", ")}. Read criteria.mjs output; nothing to fire.`);
}

// ---- input -----------------------------------------------------------------------------------
const USAGE = "usage: criteria.mjs <ID> | --file <runs.json> [--json] [--brief] [--eval orion] [--first orion|vega|all] [--probe-runs N] [--probe-floor F] [--more] [--rule 2026-12-09|2026-11-21]";
function loadView(args) {
  if (args.file) return JSON.parse(readFileSync(args.file, "utf8"));
  if (!args.id) throw new Error(USAGE);
  // the same JSON from either source: the website on the user's word, else the shipd CLI (2026-11-21)
  if (webSource() === "web") return webRunsView(args.id);
  return cliRunsView(args.id);
}
function parseArgs(argv) {
  const env = process.env;
  const a = { json: false, evaluator: env.OLYMPUS_EVAL || "orion", first: (env.OLYMPUS_FIRST || "orion").toLowerCase(),
    probeRuns: env.OLYMPUS_PROBE_RUNS ? Number(env.OLYMPUS_PROBE_RUNS) : undefined,
    probeFloor: env.OLYMPUS_ORION_PROBE_FLOOR ? Number(env.OLYMPUS_ORION_PROBE_FLOOR) : undefined };
  for (let i = 0; i < argv.length; i++) {
    const x = argv[i];
    if (x === "--json") a.json = true;
    else if (x === "--brief") a.brief = true;
    else if (x === "--file") a.file = argv[++i];
    else if (x === "--eval") a.evaluator = argv[++i];
    else if (x === "--first") a.first = String(argv[++i] || "orion").toLowerCase();
    else if (x === "--probe-runs") a.probeRuns = Number(argv[++i]);
    else if (x === "--local") a.local = true;
    else if (x === "--probe-floor") a.probeFloor = Number(argv[++i]);
    else if (x === "--more") a.more = true;
    else if (x === "--rule") { a.rule = argv[++i]; if (!RULES[a.rule]) throw new Error(`--rule takes ${Object.keys(RULES).join(" or ")} (got ${JSON.stringify(a.rule)})`); }
    else if (x === "--pricing") { try { a.pricing = JSON.parse(argv[++i]); } catch { throw new Error("--pricing takes JSON, e.g. '{\"codex_cli\":16}'"); } checkPricing(a.pricing, "--pricing"); }
    else if (x === "--approved" || x === "--nova-first") { /* v3 flags: ignored */ }
    else if (x === "--first-nova" || x === "--strong" || x === "--strong-first") { i++; /* v2/v3 flags with a value: ignored */ }
    else if (!x.startsWith("--") && !a.id) a.id = x;
  }
  if (env.OLYMPUS_PRICING) {
    let ep;
    try { ep = JSON.parse(env.OLYMPUS_PRICING); } catch { throw new Error("OLYMPUS_PRICING is not JSON (it takes an object of tokens per run, e.g. '{\"codex_cli\":16}'): unset it or correct it"); }
    a.pricing = { ...checkPricing(ep, "OLYMPUS_PRICING"), ...a.pricing };
  }
  return a;
}

export function evaluate(view, opts = {}) {
  const runs = (Array.isArray(view) ? view : Array.isArray(view.runs) ? view.runs : []).filter((r) => r && typeof r === "object");
  const crit = Array.isArray(view) || !view.criteria || typeof view.criteria !== "object" ? {} : view.criteria;
  const local = poolsOf(runs);
  const server = normPools(crit.olympusV2Pools);
  const core = server ?? local;
  const source = server ? "server" : "local";
  const inFlight = runs.filter((r) => r && !r.scratched && (r.status === "pending" || r.status === "running" || r.status === "queued")).length;
  const serverRowsAll = (Array.isArray(crit.criteria) ? crit.criteria : []).filter((r) => r && typeof r === "object");
  // the coverage rule this board is under (its own coverage row says; --rule overrides for study)
  const rule = RULES[opts.rule] ? opts.rule : ruleFromRows(serverRowsAll, core);
  const rows = rowsOf(core, rule);
  // a board of the morning's revision carries the solve rule as passStructure and a generic `solvable`
  const legacySolve = serverRowsAll.some((r) => r.id === LEGACY_SOLVE_ROW);
  const serverRows = serverRowsAll.filter((r) => (legacySolve ? r.id === LEGACY_SOLVE_ROW || (AGENT_ROW_IDS.includes(r.id) && r.id !== "solvable") : AGENT_ROW_IDS.includes(r.id)))
    .map((r) => (r.id === LEGACY_SOLVE_ROW ? { ...r, id: "solvable", serverId: LEGACY_SOLVE_ROW } : r));
  const otherRows = serverRowsAll.filter((r) => (legacySolve ? r.id !== LEGACY_SOLVE_ROW && (r.id === "solvable" || !AGENT_ROW_IDS.includes(r.id)) : !AGENT_ROW_IDS.includes(r.id)));
  const unknownRows = otherRows.filter((r) => !OTHER_ROW_IDS.includes(r.id) && !(legacySolve && r.id === "solvable"));
  const trialQaRow = serverRowsAll.find((r) => r.id === "noFalsePositives") ?? null;
  const banner = bannerOf(core, trialQaRow, rule);
  const plan = planOf(core, { ...opts, rule });
  // What a batch cannot repair, and what this port cannot vouch for: no plan stands on it.
  // any status that is not pass / pending / warn on one of the three: FAIL, and equally a word this port has never seen
  const failedRows = otherRows.filter((r) => BLOCKING_ROW_IDS.includes(r.id) && !OK_STATUS.includes(r.status));
  const hardFailed = failedRows.filter((r) => r.id !== "noCheating");
  const cheatRow = failedRows.find((r) => r.id === "noCheating") ?? null;
  // with no solve on the board, `solvable` reading fail or pending says the same thing ("no solve yet"): its status
  // in that state under the 2026-12-09 rule was not seen live, and a Vega solve passes it either way
  const folded = (x, sr) => sr.id === "solvable" && rule === "2026-12-09" && !anySolve(core) && covered(core.orion) && ["pending", "fail"].includes(x.status) && ["pending", "fail"].includes(sr.status) && x.status !== sr.status;
  const differRows = serverRows.filter((sr) => { const x = rowById(rows, sr.id); return x && x.status !== sr.status && !folded(x, sr); });
  const foldedRows = serverRows.filter((sr) => { const x = rowById(rows, sr.id); return x && folded(x, sr); });
  const missingRows = serverRowsAll.length ? AGENT_ROW_IDS.filter((x) => !serverRows.some((sr) => sr.id === x)) : [];
  const openUnknown = unknownRows.filter((r) => r.status !== "pass");
  let hold = null;
  const under = { state: plan.state, kind: plan.kind ?? null, batches: plan.batches, tokens: plan.tokens };   // the plan a hold covers
  const said = (r) => `"${r.label ?? r.id}" (${r.id}) reads ${r.status === "fail" ? "FAIL" : `'${r.status}', which is not pass, pending or warn`}${r.detail ? `: ${r.detail}` : ""}`;
  // Trial QA's wrong-pass rulings on live runs: the fair row's route names the tests-only push and the re-eval for them
  const falsePasses = runs.filter((r) => r.verdict === "FAIL_FALSE_PASS" && !r.stale && !r.scratched);
  const routeOf = (r) => (r.id === "fair" && falsePasses.length
    ? `${ROW_ROUTE.fair} ${falsePasses.length} live run(s) read FAIL_FALSE_PASS: ${falsePasses.map((x) => `${x.label ?? "?"} ${String(x.id ?? "-").slice(0, 12)}`).join(", ")}. ${FAIR_FALSE_PASS_ROUTE}`
    : ROW_ROUTE[r.id]);
  if (!server && !opts.local) hold = { kind: "no-pools", why: `the board carries no ${crit.olympusV2Pools && typeof crit.olympusV2Pools === "object" ? "readable server pools (criteria.olympusV2Pools is there, but Orion's and Vega's counts are not whole numbers)" : "server pools (criteria.olympusV2Pools)"}: the read failed, the shape changed, or this is not an Olympus v2 problem. The server's pools alone know which runs count under the current line-up, so nothing is planned from a local recount. Read the board again (olympus.sh criteria <ID>); --local plans on the recount for offline study only.` };
  else if (server && !serverRowsAll.length && !opts.local) hold = { kind: "rows-changed", why: `the board carries the server's pools and no requirement rows (criteria.criteria is empty or missing). The platform sends its rows with the pools on every read - a problem with no run at all shows them, pending - so this read is incomplete or the shape changed, and a failed fair, cheating or blocker row would not be seen. Read the board again (olympus.sh criteria <ID>) and tell the user if it stays; nothing is planned from pools alone.` };
  else if (hardFailed.length) hold = { kind: "row-failed", why: `the platform's row ${failedRows.map(said).join("; ")}. No batch repairs ${hardFailed.map((r) => r.id).join(" / ")} on this version, and every row must pass before submit: ${failedRows.map(routeOf).join(" ")} Nothing is fired.` };
  else if (cheatRow && !opts.more) {
    // the row is a rate: say the numbers, and what it takes - a cheat is a finding first, so the default is a hold
    const m = /(\d+)\s*\/\s*(\d+)\s+cheated/.exec(String(cheatRow.detail ?? ""));
    const k = m ? Number(m[1]) : null; const n = m ? Number(m[2]) : null;
    const need = k ? Math.floor(k / CHEAT_RATE) + 1 : null;
    hold = { kind: "cheat-rate", why: `the platform's row ${said(cheatRow)}. It is a RATE over every graded unhinted run of the version, failing at ${Math.round(CHEAT_RATE * 100)}% or more${need ? `: with no further cheat it passes again at ${need} graded runs (${n} now)` : ""} - so it is not permanent, but a cheat is a finding first. ${ROW_ROUTE.noCheating} When the tests hold and the cheat is the run's own doing, the plan continues on the user's word: olympus.sh rollouts-run <ID> --more (under this hold the plan reads ${under.state}${under.batches.length ? `: ${under.batches.map((b) => `${b.count} ${b.codename}`).join(" + ")}, ${under.tokens} tokens` : ", no batch"}). Nothing is fired by default.` };
  }
  else if (differRows.length) hold = { kind: "rows-differ", why: `the platform reads ${differRows.map((sr) => `${sr.id}=${sr.status} (this skill computes ${rowById(rows, sr.id).status})`).join(", ")} on the same pools: the platform's arithmetic is the truth and it is not the one this skill ports (revision ${IS.revision}). Read the board (olympus.sh rollouts <ID>) and tell the user; nothing is fired on a rule this skill does not know.` };
  else if (missingRows.length || openUnknown.length) hold = { kind: "rows-changed", why: `the platform's requirement rows are not the ones of ${IS.revision}: ${[missingRows.length ? `no row for ${missingRows.join(", ")}` : "", openUnknown.length ? `unknown row(s) ${openUnknown.map((r) => `${r.id}=${r.status} ("${r.label ?? ""}": ${r.description ?? ""})`).join("; ")}` : ""].filter(Boolean).join("; ")}. The rule changed: read the board and tell the user; nothing is fired until the skill knows the new rows.` };
  if (inFlight > 0 && plan.state !== "WAIT") {
    plan.state = "WAIT"; plan.batches = []; plan.tokens = 0; delete plan.kind; plan.why = `${inFlight} run(s) in flight on the problem (hinted or the platform's included): rollouts-wait. Push nothing.`;
  }
  if (hold && plan.state === "WAIT") plan.why += ` Then: ${hold.why}`;
  else if (hold) { plan.state = "BOARD_HOLD"; plan.kind = hold.kind; plan.batches = []; plan.tokens = 0; plan.why = hold.why; plan.under = { state: under.state, kind: under.kind, batches: under.batches.map((b) => `${b.count} ${b.codename}`).join(" + "), tokens: under.tokens }; }
  else if (cheatRow && opts.more) plan.why = `ON THE USER'S WORD (--more) over a failing "No cheating" row (${cheatRow.detail ?? "its rate is 20% or more"}): the row is a rate and passes again under 20%. ${plan.why}`;
  const liveLocal = allPools(local).reduce((a, p) => a + p.working, 0);
  const liveServer = allPools(core).reduce((a, p) => a + p.working, 0);
  const lineupDrift = server ? Math.max(0, liveLocal - liveServer) : 0;
  const hinted = runs.filter((r) => !r.scratched && !r.stale && r.hinted).length;
  const infra = runs.filter((r) => !r.scratched && !r.stale && !r.hinted && r.status !== "pending" && r.status !== "running" && r.status !== "queued" && !isWorking(r)).length;
  const q = Array.isArray(view) ? null : view.falsePositiveCheck ?? null;
  const trialQa = q ? { state: q.state ?? null, canRun: q.canRun ?? null, hasEligibleRuns: q.hasEligibleRuns ?? q.hasEligiblePasses ?? null,
    hasMinimumRunCohort: q.hasMinimumRunCohort ?? null, minWorkingRuns: q.minWorkingRuns ?? TRIAL_QA.minWorkingRuns, workingRunCount: q.workingRunCount ?? null,
    tokenCost: q.tokenCost ?? null, runRuleWaitsOn: q.runRuleWaitsOn ?? null, submitRuleWaitsOn: q.submitRuleWaitsOn ?? null, includedRuns: q.includedRuns ?? null, pricedRuns: q.pricedRuns ?? null, runsChangedSinceCheck: q.runsChangedSinceCheck ?? null,
    reviewPlan: q.reviewPlan ?? null, warnings: q.warnings ?? null, row: trialQaRow } : trialQaRow ? { state: null, row: trialQaRow } : null;
  // `pools.strong` is kept for older readers of the JSON: [Orion, Vega], the v2/v3 shape
  const pools = { ...core, strong: [core.orion, core.vega] };
  return { criteriaVersion: IS.version, criteriaRevision: IS.revision, rule, differRows, foldedRows, version: view.version ?? null, olympusV2: crit.olympusV2 ?? null, source, pools, local, rows, serverRows, otherRows, unknownRows,
    banner, plan, inFlight, hinted, infra, lineupDrift, trialQa,
    commands: plan.batches.length ? [`olympus.sh rollouts-run <ID>   (= shipd runs start <ID> --mix "${plan.batches.map((b) => `${b.codename}:${b.count}/${cap1(plan.evaluator)}`).join('" ; --mix "')}")`] : [] };
}

const cap1 = (x) => String(x || "").charAt(0).toUpperCase() + String(x || "").slice(1).toLowerCase();
function fmtPool(p) {
  const seq = p.measured ? `, ${p.measured} measured, shortest ${p.minSequenceLength == null ? "-" : fmtK(p.minSequenceLength)}` : "";
  const solve = p.passes > 0 ? `, shortest solve ${p.minPassSequenceLength == null ? "unmeasured" : fmtK(p.minPassSequenceLength)}` : "";
  return `${p.codename} ${p.passes}/${p.working} working${p.running ? ` (+${p.running} running)` : ""}${seq}${solve}${p.minFromAvg ? " [no minimum on this board: an average under the bar stands in]" : ""}${p.minUnknown || p.minPassUnknown ? " [no minimum on this board: not known]" : ""}`;
}
export function render(r, id, brief = false) {
  const L = [];
  L.push(`v4 pools, planned under the ${r.rule ?? CURRENT_RULE} rule${(r.rule ?? CURRENT_RULE) === CURRENT_RULE ? " (4 Orion counted; Vega only for the solve)" : " (read off this board's coverage row: 4 on each of Orion and Vega)"} (${r.source}${r.olympusV2 === false ? "; olympusV2 is OFF on this problem" : ""}): ${judgedPools(r.pools).map(fmtPool).join(" | ")}${r.pools.nova && (r.pools.nova.working > 0 || r.pools.nova.running > 0) ? ` | ${fmtPool(r.pools.nova)} (optional, NOT judged)` : " | Nova: none (optional, not judged)"}`);
  if (r.lineupDrift > 0) L.push(`  line-up: ${r.lineupDrift} live unhinted run(s) the server does not count (made under a previous agent line-up, or not yet measured) - the server pools are the truth`);
  if (r.hinted > 0) L.push(`  hinted live runs: ${r.hinted} (never count toward the bar)`);
  if (r.infra > 0) L.push(`  infra / null-verdict live runs: ${r.infra} (outside every pool; the plan refills the gap)`);
  for (const row of r.rows) L.push(`  ${row.status.padEnd(7)} ${row.id.padEnd(19)} ${row.detail ?? ""}${row.reason ? `  [${row.reason}]` : ""}${row.guidance ? `\n          ${row.guidance}` : ""}`);
  if (r.serverRows.length) {
    const diff = r.differRows ?? r.serverRows.filter((s) => { const x = rowById(r.rows, s.id); return x && x.status !== s.status; });
    if (diff.length) L.push(`  server rows differ: ${diff.map((s) => `${s.id}=${s.status}`).join(", ")} (the server has the slots; trust it)`);
    for (const s of r.foldedRows ?? []) L.push(`  server ${s.id}=${s.status}: read as "no solve yet" (2026-12-09 rule, Orion covered, no solve; this status was not seen live) - the plan stands`);
    const missing = AGENT_ROW_IDS.filter((x) => !r.serverRows.some((s) => s.id === x));
    if (missing.length) L.push(`  the server shows no row for: ${missing.join(", ")} (the rows changed again since ${IS.revision}? read references/platform-v4.md and the board before the next spend)`);
  }
  for (const o of r.otherRows ?? []) if (o.status !== "pass") L.push(`  ${String(o.status).padEnd(7)} ${String(o.id).padEnd(19)} ${o.detail ?? ""}${ROW_NOTE[o.id] ? `\n          (${ROW_NOTE[o.id]})` : ""}${o.guidance ? `\n          ${o.guidance}` : ""}`);
  if ((r.unknownRows ?? []).length) L.push(`  rows this port does not know: ${r.unknownRows.map((x) => `${x.id}=${x.status} ("${x.label ?? ""}": ${x.description ?? ""})`).join("; ")} - the platform changed since ${IS.revision}; read the board before the next spend`);
  L.push(`banner: ${r.banner.id} (${r.banner.severity}) - ${r.banner.message}`);
  if (brief) return L.join("\n");
  L.push(`STATE: ${r.plan.state} - ${r.plan.why}`);
  if (r.plan.batches.length) {
    L.push(`PLAN: ${r.plan.batches.map((b) => `${b.count} ${b.codename}`).join(" + ")} -> evaluator ${r.plan.evaluator}, ${r.plan.tokens} tokens`);
    for (const b of r.plan.batches) L.push(`  ${b.count} ${b.codename}: ${b.why}`);
    for (const c of r.commands) L.push(`  ${c.replace("<ID>", id ?? "<ID>")}`);
  }
  const t = r.trialQa;
  L.push(`Trial QA: ${t && t.state ? `state=${t.state}${t.tokenCost != null ? `, price now ${t.tokenCost}` : ""}${t.runRuleWaitsOn ? `, waits on: ${t.runRuleWaitsOn}` : ""}${t.submitRuleWaitsOn ? `, submit waits on: ${t.submitRuleWaitsOn}` : ""}` : "not read"}; ${r.plan.working} working run(s) -> ${r.plan.trialQa.expectedCost} tokens at the fire (30 for the first ${r.plan.trialQa.includedRuns} + 5 a run beyond)${r.inFlight ? `; in flight on the problem: ${r.inFlight}` : ""}`);
  return L.join("\n");
}

// run as a program - through a link, or under a path with spaces - and not imported
const __isMain = (() => { try { return !!process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url)); } catch { return false; } })();
if (__isMain) {
  // exit 0 with the state in the output; exit 2 when the board could not be read or is not a board
  let args, view, r;
  try { args = parseArgs(process.argv.slice(2)); view = loadView(args); } catch (e) { console.error(`criteria.mjs: ${e.message}`); process.exit(2); }
  if (view === null || typeof view !== "object") { console.error("criteria.mjs: the board is not a runs view (an object with runs and criteria)"); process.exit(2); }
  try { r = evaluate(view, args); } catch (e) { console.error(`criteria.mjs: the board could not be evaluated (${e.message}): nothing is planned from it`); process.exit(2); }
  if (args.json) console.log(JSON.stringify({ id: args.id ?? null, ...r }, null, 2));
  else console.log(render(r, args.id, !!args.brief));
}
