#!/usr/bin/env node
// prechecks.mjs — trigger / wait for Olympus prechecks without the portal.
//
// The stock `olympus checks run-prechecks` calls the Convex action
// `stages.runPrecheckStage` (4 hardcoded stages) and returns a bare
// "Server Error" for every stage. The portal's "Re-run Checks" → Confirm button
// calls a DIFFERENT action: `contributorTokens.runAllChecksWithToken` with the
// full 15-field problem form as `input`. This script replays that call with the
// live version's fields, so prechecks can be re-run from any shell (including
// Claude Code on Web) with no browser. It spends precheck tokens exactly like
// the portal click does.
//
// Usage:
//   prechecks.mjs run  <ID> [--dry-run] [--use-general-tokens] [--json]
//   prechecks.mjs run  <ID> --legacy [--stages a,b] [--per-stage]   # old CLI path, diagnosis only
//   prechecks.mjs wait <ID> [--since <ms>] [--timeout <min>] [--json]   # budget 10 min (30 cap); exit 3 = still running, re-run
//   prechecks.mjs show <ID> [--json]          # latest run, non-pass rows
//   prechecks.mjs balance <ID> [--json] [--ledger [N]]   # the token balance; --ledger: the last N spends with their problem IDs
//   prechecks.mjs reeval <ID> | reeval-run <ID> | reeval-wait <ID>   # the portal's Re-eval button (see below)
//   prechecks.mjs check-run <ID> <checkKey> | runs-run <ID> --solver S --evaluator E --count N   # the direct triggers (2026-11-17; SPEND)
//   prechecks.mjs checkorder <ID> | config | trialqa <ID> | trialqa-run <ID> | trialqa-wait <ID>   # the step locks, the prices, Trial QA
//
// SINCE 2026-11-21 the source is the new CLI, `shipd` (npm @shipd-ai/cli): the same commands, answered
// by shipd-cli.mjs (see client()). 18-21 Nov it was the website (shipd-web.mjs), which stays as the
// fallback on the user's word. What follows describes the OLD `olympus` CLI's direct path, kept for
// the record: its package is gone from npm and its tokens are refused.
//
// Auth: reads ~/.shipd/olympus/credentials.json exactly like the CLI, or
// OLYMPUS_TOKEN env (for Claude Code on Web: export the token there, never
// commit it). Convex URL: OLYMPUS_CONVEX_URL or the CLI's cached config.json.
//
// Dependencies: the `convex` package. Resolved from the installed
// @shipd-ai/olympus-cli first, then from the normal module path.

import { createRequire } from "node:module";
import { appendFileSync, existsSync, mkdirSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, resolve } from "node:path";
import { execSync, spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { createInterface } from "node:readline";
import { source as webSource, truthy, webClient } from "./shipd-web.mjs";
import { cliClient } from "./shipd-cli.mjs";
import { isWorking } from "./criteria.mjs";

const PORTAL_STAGES = [
  "github_setup",
  "problem_and_tests",
  "plagiarism_review",
  "dockerfile",
  "solution_patch",
];

// ----------------------------------------------------------------- convex --
function cliDir() {
  if (process.env.OLYMPUS_CLI_DIR) return process.env.OLYMPUS_CLI_DIR;
  try {
    const bin = execSync("command -v olympus", { encoding: "utf8" }).trim();
    const real = execSync(`readlink -f "${bin}"`, { encoding: "utf8" }).trim();
    return resolve(real, "..", "..");
  } catch {
    return null;
  }
}

async function loadConvex() {
  const dir = cliDir();
  const candidates = [];
  if (dir) candidates.push(resolve(dir, "package.json"));
  candidates.push(resolve(process.cwd(), "package.json"));
  for (const from of candidates) {
    try {
      const req = createRequire(from);
      const b = req("convex/browser");
      const s = req("convex/server");
      if (b.ConvexHttpClient && s.anyApi) return { ConvexHttpClient: b.ConvexHttpClient, anyApi: s.anyApi };
    } catch {
      /* try next */
    }
  }
  const b = await import("convex/browser");
  const s = await import("convex/server");
  return { ConvexHttpClient: b.ConvexHttpClient, anyApi: s.anyApi };
}

function credsDir() {
  return resolve(homedir(), ".shipd", "olympus");
}

function token() {
  if (process.env.OLYMPUS_TOKEN) return process.env.OLYMPUS_TOKEN;
  const p = resolve(credsDir(), "credentials.json");
  if (!existsSync(p)) die("not logged in: no OLYMPUS_TOKEN and no " + p);
  const { token } = JSON.parse(readFileSync(p, "utf8"));
  const payload = JSON.parse(
    Buffer.from(token.split(".")[1], "base64url").toString("utf8"),
  );
  if (payload.exp * 1000 <= Date.now()) die("token expired; run: olympus auth login");
  return token;
}

async function convexUrl() {
  if (process.env.OLYMPUS_CONVEX_URL) return process.env.OLYMPUS_CONVEX_URL;
  const p = resolve(credsDir(), "config.json");
  if (existsSync(p)) {
    const c = JSON.parse(readFileSync(p, "utf8"));
    if (c.convexUrl) return c.convexUrl;
  }
  const base = process.env.OLYMPUS_URL || "https://shipd.ai/quests/olympus";
  const res = await fetch(`${base}/api/cli/config`);
  if (!res.ok) die(`cannot fetch ${base}/api/cli/config (${res.status})`);
  const c = await res.json();
  if (!c.convexUrl) die("config has no convexUrl; set OLYMPUS_CONVEX_URL");
  return c.convexUrl;
}

// The source rule (2026-11-21, olympus.sh has the same one): the shipd CLI, unless the user has said to
// use the website. On the CLI path every query below is answered from `shipd ... --json` and each
// trigger is the CLI's own command (shipd-cli.mjs); on the website path the queries are read through
// the signed-in page and each trigger is the click on its button (shipd-web.mjs).
async function client(options) {
  if (webSource() === "web") {
    if (process.env.OLYMPUS_QC_REVISION) die("The revision-bound QC watcher requires the native Shipd CLI source.");
    return webClient(options);
  }
  return cliClient(options); // the shipd CLI (2026-11-21): reads from its --json, triggers are its own commands
  // (what follows was the old `olympus` CLI's direct path: its package is gone and its tokens are refused)
  const { ConvexHttpClient, anyApi } = await loadConvex();
  const c = new ConvexHttpClient(await convexUrl());
  c.setAuth(token());
  return { c, api: anyApi };
}

// ------------------------------------------------------------------ utils --
function die(msg) {
  console.error(`error: ${msg}`);
  process.exit(1);
}

// What a job takes in all, from the platform's own timing history (dd collector + the September
// 2026 research archive): prechecks 3 median / 6 max, Scope Gate 9 / 12, image build 2-13 (the
// platform's own cap is 50), re-eval ~4 (a pool, grading + evaluation only). Trial QA has no timing
// on record yet (the check it replaced on 2026-11-17 took 25 median / 41 max).
// A wait that reaches its per-call budget exits 3 - "still running", never a verdict - and the
// next action is the same wait again, not a re-trigger.
// One CALL of a wait is short on purpose (2026-09-27): 100 s by default, so it returns inside any
// tool timeout, says where the job stands, and ends with `NEXT:`. `--for <seconds>` (up to 540)
// is for a wait started in the harness's own background; `--timeout <min>` is accepted and
// clamped the same way. What the job takes IN ALL is WAIT_EXPECT - information, not a budget.
const WAIT_CALL_S = Number(process.env.OLYMPUS_WAIT_S) > 0 ? Number(process.env.OLYMPUS_WAIT_S) : 100;
const WAIT_CALL_MAX_S = 540;
const WAIT_POLL_MS = (Number(process.env.OLYMPUS_POLL_S) > 0 ? Number(process.env.OLYMPUS_POLL_S) : 15) * 1000;
const WAIT_EXPECT = { prechecks: "3-6 min", scopegate: "9-12 min", build: "2-13 min", trialqa: "no timing on record yet; the check it replaced took 20-41 min", reeval: "about 4 min" };
function budgetMs(args, surface) {
  let s = Number(args.for) > 0 ? Number(args.for) : Number(args.timeout) > 0 ? Number(args.timeout) * 60 : WAIT_CALL_S;
  if (s > WAIT_CALL_MAX_S) s = WAIT_CALL_MAX_S;
  if (s < 15) s = 15;
  return { ms: s * 1000, min: `${s}s`, expect: WAIT_EXPECT[surface] ?? "-" };
}
function stillRunning(cmd, id, min, what) {
  const surface = { wait: "prechecks", "scopegate-wait": "scopegate", "build-wait": "build", "trialqa-wait": "trialqa", "reeval-wait": "reeval" }[cmd];
  const sh = { wait: "prechecks-wait" }[cmd] ?? cmd;
  console.error(`\n${what} still running after ${min} (in all, on this platform's history: ${WAIT_EXPECT[surface] ?? "-"}). Not a verdict, not a failure.`);
  console.log(`NEXT: olympus.sh ${sh} ${id}      <- the same command, now. Never re-trigger; push nothing.`);
  process.exit(3);
}

// ------------------------------------------- the FP firewall on the triggers --
// The two triggers that put graded runs in front of Trial QA run their gate THEMSELVES, here, so
// no caller can reach the trigger around it: trialqa-run runs `olympus.sh trialqa-gate`, reeval-run
// runs `olympus.sh reeval-gate` (Trial QA reviews every re-graded run, so what will solve it after
// a re-eval is predicted and panelled first). There is no flag that skips a gate. Firing over a NO-GO is the
// user's word: typed at a terminal when there is one, otherwise quoted in OLYMPUS_USER_WORD, and
// written to fp/overrides.log either way.
function runGate(kind, id) {
  const sh = resolve(dirname(fileURLToPath(import.meta.url)), "olympus.sh");
  const r = spawnSync("bash", [sh, kind, id], { stdio: ["ignore", 2, 2], cwd: process.cwd(), env: process.env });
  return r.status ?? 1;
}
function logOverride(what, id, why) {
  try {
    mkdirSync("fp", { recursive: true });
    appendFileSync("fp/overrides.log", `${new Date().toISOString()}\t${id}\t${what}\t${why}\n`);
  } catch {}
  console.error(`OVERRIDE recorded in fp/overrides.log: ${what}`);
}
async function userWord(what, id) {
  if (process.stdin.isTTY && process.stdout.isTTY) {
    const rl = createInterface({ input: process.stdin, output: process.stdout });
    const ans = await new Promise((res) => rl.question(`Type the problem id (${id}) to confirm - ${what}\n> `, res));
    rl.close();
    if (String(ans).trim() !== id) die("not confirmed");
    return logOverride(what, id, "typed at the terminal");
  }
  const w = process.env.OLYMPUS_USER_WORD ?? "";
  const said = w.startsWith(id + ":") ? w.slice(id.length + 1).trim() : "";
  if (said.split(/\s+/).filter(Boolean).length < 3) {
    die(
      `${what}: that is the user's word, and no flag gives it. There is no terminal here, so quote them: ` +
        `OLYMPUS_USER_WORD='${id}: <the user's own sentence, from this session>'. Never set it on your own reading of the gate.`,
    );
  }
  logOverride(what, id, said);
}

const REPEATED = [];   // options given more than once: refused at the entry (the last one must not silently win)
function parseArgs(argv) {
  const out = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith("--")) {
      const k = a.slice(2);
      if (Object.prototype.hasOwnProperty.call(out, k)) REPEATED.push(k);
      const next = argv[i + 1];
      if (next !== undefined && !next.startsWith("--")) {
        out[k] = next;
        i++;
      } else out[k] = true;
    } else out._.push(a);
  }
  return out;
}

function explain(err) {
  // ConvexError carries the server's real message in .data; plain Error means
  // the client rejected it locally. Print everything — the distinction matters.
  // The data: line is the server's own reason and the to-do: a string is printed verbatim, an
  // object on that one line, so a caller that greps `data:` reads the whole of it.
  const name = err?.constructor?.name ?? typeof err;
  const data = err?.data !== undefined ? (typeof err.data === "string" ? err.data : JSON.stringify(err.data)) : null;
  return `${name}: ${err?.message ?? err}${data ? `\n  data: ${data}` : ""}`;
}

function stageInput(problem, version) {
  return {
    title: problem.title ?? version.title,
    description: version.description,
    githubRepoUrl: version.githubRepoUrl ?? problem.githubRepoUrl,
    githubCommitHash: version.githubCommitHash ?? problem.githubCommitHash,
    testPatch: version.testPatch,
    solutionPatch: version.solutionPatch,
    dockerfile: version.dockerfile,
    category: version.category ?? problem.category,
    language: version.language ?? problem.language,
    difficulty: version.difficulty ?? problem.difficulty,
  };
}

async function problemVersion(c, api, id) {
  const data = await c.query(api.problems.getWithLatestVersion, { problemId: id });
  if (!data) die(`problem not found: ${id}`);
  if (!data.latestVersion) die("no version found");
  return { problem: data, version: data.latestVersion };
}

function latestRun(stages) {
  const list = Array.isArray(stages) ? stages : [];
  if (!list.length) return { t: 0, stages: [] };
  const m = Math.max(...list.map((s) => s._creationTime ?? 0));
  return { t: m, stages: list.filter((s) => (s._creationTime ?? 0) >= m - 1000) };
}

// --------------------------------------------------------------- commands --
// What the portal's "Re-run Checks" → Confirm button sends. Recovered from the
// portal bundle (main-*.js, `Qr` callback + `runAllChecksWithToken`). Every field
// is a string; missing ones are "" — the server treats the object as the full
// problem form, not as a partial update.
function portalInput(problem, version) {
  const s = (v) => (typeof v === "string" ? v : "");
  return {
    title: s(problem.title ?? version.title),
    description: s(version.description),
    language: s(version.language ?? problem.language),
    category: s(version.category ?? problem.category),
    difficulty: s(version.difficulty ?? problem.difficulty),
    githubRepoUrl: s(version.githubRepoUrl ?? problem.githubRepoUrl),
    githubCommitHash: s(version.githubCommitHash ?? problem.githubCommitHash),
    githubIssueUrl: s(version.githubIssueUrl ?? problem.githubIssueUrl),
    dockerfile: s(version.dockerfile),
    testPatch: s(version.testPatch),
    solutionPatch: s(version.solutionPatch),
    solutionApproach: s(version.solutionApproach),
    environmentDescription: s(version.environmentDescription),
    hintText: s(version.hintText),
    hintJustification: s(version.hintJustification),
  };
}

async function cmdRun(id, args) {
  const { c, api } = await client();
  const { problem, version } = await problemVersion(c, api, id);
  const before = latestRun(await c.query(api.stages.getByVersion, { versionId: version._id })).t;
  const results = [];
  if (args.legacy && args["dry-run"]) die("The legacy diagnostic has no dry run.");

  if (args.legacy) {
    // The stock CLI path: stages.runPrecheckStage. Kept for diagnosis only —
    // observed to return a bare "Server Error" for every stage.
    const stages = args.stages ? String(args.stages).split(",") : PORTAL_STAGES;
    const base = { problemId: id, versionId: version._id, problemInput: stageInput(problem, version) };
    const groups = args["per-stage"] ? stages.map((s) => [s]) : [stages];
    for (const g of groups) {
      try {
        const r = await c.action(api.stages.runPrecheckStage, { ...base, stages: g });
        results.push({ stages: g, ok: true, result: r });
        if (!args.json) console.log(`triggered ${g.join(",")} on v${version.version}`);
      } catch (err) {
        results.push({ stages: g, ok: false, error: explain(err) });
        if (!args.json) console.error(`FAILED ${g.join(",")}\n  ${explain(err)}`);
      }
    }
  } else {
    // The portal path. Spends precheck tokens exactly like clicking Re-run Checks → Confirm.
    const payload = {
      problemId: id,
      versionId: version._id,
      input: portalInput(problem, version),
      useGeneralTokens: !!args["use-general-tokens"],
    };
    if (args["dry-run"]) {
      const shown = { ...payload, input: Object.fromEntries(Object.entries(payload.input).map(([k, v]) => [k, `${v.length} chars`])) };
      console.log(JSON.stringify(shown, null, 2));
      return;
    }
    try {
      const r = await c.action(api.contributorTokens.runAllChecksWithToken, payload);
      results.push({ stages: PORTAL_STAGES, ok: true, result: r });
      if (!args.json) console.log(`triggered all prechecks on v${version.version} (portal path)`);
    } catch (err) {
      results.push({ stages: PORTAL_STAGES, ok: false, error: explain(err) });
      if (!args.json) console.error(`FAILED\n  ${explain(err)}`);
    }
  }

  const allOk = results.every((r) => r.ok);
  if (args.json) console.log(JSON.stringify({ version: version.version, since: before, results }, null, 2));
  else if (allOk) console.log(`\nwait with: prechecks.mjs wait ${id} --since ${before}`);
  else console.log(`\nnothing to wait for unless the lines above say it may have fired: olympus.sh status ${id} first`);
  if (!allOk) process.exit(2);
}

async function cmdWait(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const since = Number(args.since ?? 0);
  const { ms: timeoutMs, min: budgetMin } = budgetMs(args, "prechecks");
  const start = Date.now();
  for (;;) {
    const run = latestRun(await c.query(api.stages.getByVersion, { versionId: version._id }));
    const fresh = run.t > since;
    const done = fresh && run.stages.every((s) => s.completedAt);
    if (!args.json)
      process.stdout.write(
        `\r${fresh ? "new run" : "no new run yet"}: ${run.stages.filter((s) => s.completedAt).length}/${run.stages.length} stages complete (${Math.round((Date.now() - start) / 1000)}s)   `,
      );
    if (done) {
      if (!args.json) console.log("");
      printRun(run, args);
      if (!args.json) console.log(`NEXT: olympus.sh tick ${id}`);
      return;
    }
    if (Date.now() - start > timeoutMs) stillRunning("wait", id, budgetMin, "precheck run");
    await new Promise((r) => setTimeout(r, WAIT_POLL_MS));
  }
}

async function cmdShow(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  printRun(latestRun(await c.query(api.stages.getByVersion, { versionId: version._id })), args);
}

function printRun(run, args) {
  if (args.json) return console.log(JSON.stringify(run.stages, null, 2));
  console.log(`latest run ${run.t > 1000 ? `@ ${new Date(run.t).toISOString()}` : "(its time is not known: the CLI prints the stages without one)"} — ${run.stages.length} stage(s)${run.stages.some((x) => x.stale) ? "; stale: " + run.stages.filter((x) => x.stale).map((x) => x.stageId).join(", ") : ""}`);
  for (const s of run.stages) {
    console.log(`  [${s.status}] ${s.stageId}`);
    for (const ch of s.checks ?? []) {
      if (ch.status === "pass") continue;
      console.log(`      ${ch.status}\t${ch.key ?? ch.name}\t${ch.message ?? ""}`);
    }
  }
  if (run.stages.length < PORTAL_STAGES.length)
    console.error(`warning: ${run.stages.length} < ${PORTAL_STAGES.length} stages — a stage did not run`);
}

// ------------------------------------------------------------- scope gate --
// Portal card "Scope Gate": read = scopeGate.getScopeGate({versionId}),
// trigger = scopeGate.triggerScopeGate({versionId, useGeneralTokens}). The portal
// enables the button only when prechecks pass and nothing is in flight. Spends tokens.
async function cmdScopeGateShow(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const g = await c.query(api.scopeGate.getScopeGate, { versionId: version._id });
  if (args.json) return console.log(JSON.stringify(g, null, 2));
  if (!g) return console.log("scope gate: no record for this version");
  const out = g.verdictRun?.output ?? null;
  console.log(`scope gate v${version.version}: verdict=${g.latestVerdict ?? "-"} fresh=${g.fresh} inFlight=${g.inFlight}`);
  if (out?.summary) console.log(`  summary: ${out.summary}`);
  for (const f of out?.findings ?? []) {
    const ev = f.evidence ? ` [${f.evidence.kind ?? "evidence"}] ${f.evidence.quote ?? f.evidence.value ?? ""}` : "";
    console.log(`  - ${f.severity ?? f.kind ?? "finding"}${f.category ? ` (${f.category})` : ""}: ${f.claim ?? f.summary ?? f.title ?? f.message ?? JSON.stringify(f)}${ev}`);
  }
  if (Array.isArray(g.history)) console.log(`  history: ${g.history.length} run(s)`);
}

async function cmdScopeGateRun(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const before = await c.query(api.scopeGate.getScopeGate, { versionId: version._id });
  if (before?.inFlight && !args.force) die("scope gate already in flight — wait, do not re-trigger");
  const r = await c.action(api.scopeGate.triggerScopeGate, {
    versionId: version._id,
    useGeneralTokens: !!args["use-general-tokens"],
  });
  if (args.json) console.log(JSON.stringify({ version: version.version, result: r }, null, 2));
  else console.log(`scope gate started on v${version.version}\nwait with: prechecks.mjs scopegate-wait ${id}`);
}

async function cmdScopeGateWait(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const { ms: timeoutMs, min: budgetMin } = budgetMs(args, "scopegate");
  const start = Date.now();
  for (;;) {
    const g = await c.query(api.scopeGate.getScopeGate, { versionId: version._id });
    if (g && !g.inFlight) {
      if (!args.json) console.log("");
      await cmdScopeGateShow(id, args);
      if (!args.json) console.log(`NEXT: olympus.sh tick ${id}`);
      return;
    }
    if (!args.json) process.stdout.write(`\rscope gate in flight (${Math.round((Date.now() - start) / 1000)}s)   `);
    if (Date.now() - start > timeoutMs) stillRunning("scopegate-wait", id, budgetMin, "Scope Gate");
    await new Promise((r) => setTimeout(r, WAIT_POLL_MS));
  }
}

// ------------------------------------------------------------ image build --
// Portal "Build Image" / "Rebuild" button: read = dockerImage.getImageStatus({versionId})
// + dockerImage.getLatestBuildJobForVersion({versionId}), trigger = dockerImage.buildVersionImage
// ({versionId}). The portal disables the button when a job is pending/running, when the image
// exists and is neither stale nor rebuildSafeNeeded, when canBuild is false, or when the last
// build failed for the current inputs. This is the same call as the portal's Rebuild click.
async function imageState(c, api, versionId) {
  const [status, job] = await Promise.all([
    c.query(api.dockerImage.getImageStatus, { versionId }),
    c.query(api.dockerImage.getLatestBuildJobForVersion, { versionId }),
  ]);
  return { status, job };
}

function buildAction(st) {
  const s = st.status ?? {};
  const running = !!st.job && (["pending", "queued", "running", "in_progress", "building"].includes(st.job.status));
  if (running) return "WAIT";
  if (s.lastBuildFailedForCurrentInputs && !s.rebuildSafeNeeded) return "FAILED";
  if (s.hasImage && !s.stale && !s.rebuildSafeNeeded) return "BUILT";
  if (s.canBuild === false) return "BLOCKED";
  return s.hasImage ? "REBUILD" : "BUILD";
}

async function cmdBuildShow(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const st = await imageState(c, api, version._id);
  if (args.json) return console.log(JSON.stringify({ action: buildAction(st), ...st }, null, 2));
  const s = st.status ?? {};
  console.log(`image v${version.version}: action=${buildAction(st)} job=${st.job?.status ?? "-"} hasImage=${!!s.hasImage} stale=${!!s.stale} rebuildSafeNeeded=${!!s.rebuildSafeNeeded} canBuild=${s.canBuild ?? "-"} lastBuildFailed=${!!s.lastBuildFailedForCurrentInputs}`);
  if (s.imageUrl) console.log(`  image: ${s.imageUrl}${s.sizeBytes ? ` (${Math.round(s.sizeBytes / 1e6)} MB)` : ""}`);
  if (st.job?.error) console.log(`  job error: ${st.job.error}`);
  // the hygiene layer (2026-11-17): the image must also rebuild from the committed source (readiness row harborSafe)
  if (s.harborStatus != null)
    console.log(`  harbor rebuild: ${s.harborStatus}${s.harborFailureReason ? ` - ${s.harborFailureReason}` : ""}${Array.isArray(s.harborWarnings) && s.harborWarnings.length ? `  warnings: ${s.harborWarnings.map((w) => (typeof w === "string" ? w : JSON.stringify(w))).join("; ")}` : ""}`);
}

async function cmdBuildRun(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const act = buildAction(await imageState(c, api, version._id));
  if (act === "WAIT" && !args.force) die("a build job is already pending/running — build-wait instead");
  if (act === "BUILT" && !args.force) die("image is built and fresh — nothing to do (override with --force)");
  const r = await c.action(api.dockerImage.buildVersionImage, { versionId: version._id });
  if (args.json) console.log(JSON.stringify({ version: version.version, result: r }, null, 2));
  else console.log(`build queued on v${version.version}\nwait with: prechecks.mjs build-wait ${id}`);
}

async function cmdBuildWait(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const { ms: timeoutMs, min: budgetMin } = budgetMs(args, "build");
  const start = Date.now();
  for (;;) {
    const st = await imageState(c, api, version._id);
    if (buildAction(st) !== "WAIT") {
      if (!args.json) console.log("");
      await cmdBuildShow(id, args);
      if (!args.json) console.log(`NEXT: olympus.sh tick ${id}`);
      return buildAction(st) === "BUILT" ? undefined : process.exit(2);
    }
    if (!args.json) process.stdout.write(`\rbuild ${st.job?.status} (${Math.round((Date.now() - start) / 1000)}s)   `);
    if (Date.now() - start > timeoutMs) stillRunning("build-wait", id, budgetMin, "image build");
    await new Promise((r) => setTimeout(r, WAIT_POLL_MS));
  }
}

// --------------------------------------------------------------- Trial QA --
// The old FP check's endpoint with a new job since 2026-11-17 (references/platform-v4.md section 7):
// Trial QA reviews EVERY graded rollout, passing and failing, and rules on wrong passes (a false
// positive) and on unfair fails (a false negative: a test that demands something the task never
// asks for). Read = fpReview.getFpCheckForVersion({versionId}) -> { state (not_run | running |
// passed | passed_with_warnings | failed | stale), canRun, hasEligibleRuns, hasMinimumRunCohort,
// minWorkingRuns (4 since 2026-12-09), workingRunCount, tokenCost, runRuleWaitsOn (the rows it still waits for, in
// words), runsChangedSinceCheck, reviewPlan [{codename, runs, reviewed}], warnings,
// canOverrideFailed, refunded, currentStep, progress, resultSummary (the report: an object since
// v4 - authorReport, trials, findings, testRulings; the check it replaced kept a list of runs
// there) }. Trigger = fpReview.requestFpCheck({versionId, useGeneralTokens?}) - SPENDS tokenCost
// (30 for the first 8 rollouts since 2026-12-09, 12 before, + 5 for each one beyond; includedRuns on the record). The portal enables it when (state is
// not_run or stale) && canRun && hasEligibleRuns and runRuleWaitsOn is null, and offers "Finish"
// on passed_with_warnings (no charge: it keeps every review it has and reviews only what is left).
// Authors cannot contest it (fpCheckContestable false): the contest call is gone from here.
async function fpGet(c, api, versionId) {
  return c.query(api.fpReview.getFpCheckForVersion, { versionId });
}

// balance <ID> [--json] [--ledger [N]] - the contributor token balance (contributorTokens.getBalance): a
// FREE read. `olympus.sh tokens <ID> [event words]` wraps it and keeps the ledger (fp/token-log.tsv).
// --ledger lists the last N (default 20) token transactions of the account with the problem each one
// charged (contributorTokens.getTransactions, the portal's balance page without the link; 2026-10-29).
// The server returns at most 50 rows and takes no argument (probed 2026-11-01: paginationOpts, limit and
// cursor each answer "Server Error"), so the ledger is the last 50 spends, never the account's history.
const LEDGER_SERVER_CAP = 50;
async function cmdBalance(id, args) {
  const { c, api } = await client();
  if (args.ledger !== undefined) {
    const n = Number(args.ledger) || 20;
    const rows = (await c.query(api.contributorTokens.getTransactions, {})) ?? [];
    rows.sort((a, b) => (b.createdAt ?? 0) - (a.createdAt ?? 0));
    if (rows.length >= LEDGER_SERVER_CAP) console.error(`note: the server returns the last ${LEDGER_SERVER_CAP} transactions at most (no pagination); older spends are not readable here`);
    const out = rows.slice(0, n).map((t) => ({ at: new Date(t.createdAt).toISOString().replace(/\.\d+Z$/, "Z"), amount: t.amount, balance: t.balance, reason: t.reason, problemId: t.problemId ?? null }));
    if (!rows.length) console.error("note: the quest returned no transactions for this sign-in (the shipd CLI's token is handed the balance, not the spend ledger): fp/token-log.tsv, written by `olympus.sh tokens`, is the ledger - or the Tokens page on the site");
    if (args.json) return console.log(JSON.stringify(out));
    for (const t of out) console.log(`${t.at}  ${String(t.amount).padStart(7)}  bal ${String(t.balance).padStart(7)}  ${String(t.reason ?? "").padEnd(20)} ${t.problemId ?? "-"}`);
    return;
  }
  const r = await c.query(api.contributorTokens.getBalance, {});
  if (args.json) return console.log(JSON.stringify(r));
  const drip = r.nextDripAt ? new Date(r.nextDripAt).toISOString().replace(/\.\d+Z$/, "Z") : "-";
  console.log(`tokens ${r.balance ?? "-"}/${r.cap ?? "-"}  (+${r.tierDripAmount ?? "-"} at ${drip})`);
}

const TQ_LABEL = { not_run: "Not run", running: "Running", passed: "Passed", passed_with_warnings: "Needs one more run", failed: "Failed", stale: "Out of date" };
const TQ_NEXT = {
  not_run: "wait for the bar, review locally (olympus.sh failmap, olympus.sh trialqa-gate), then olympus.sh trialqa-run",
  running: "olympus.sh trialqa-wait",
  passed: "olympus.sh submit",
  passed_with_warnings: "olympus.sh trialqa-run again before submitting: no charge, it keeps every review it has and reviews only what is left",
  failed: "a run was misgraded or a finding blocks submission: olympus.sh trialqa-verdict prints the report and the fix route",
  stale: "the task or its graded runs changed since the check: the bar first, then olympus.sh trialqa-run again",
};
// hasEligibleRuns since v4 (every graded run is reviewed); hasEligiblePasses on a record of the check it replaced
const eligible = (g) => (g?.hasEligibleRuns !== undefined ? g.hasEligibleRuns : g?.hasEligiblePasses);
// A request that ended with no verdict and its charge returned reads state not_run (or none) with refunded true
// (gVisor #5270, 9 Dec 2026: refundedCharge.tokens 30, no resultSummary). It is not NOT_RUN: Trial QA did run.
// olympus.sh trialqa-verdict prints the same line (_tq_refunded) and exits 4; trialqa-wait exits 4 on it too.
const refundTokens = (g) => { const r = g?.refundedCharge; return typeof r === "number" ? r : r && typeof r === "object" && r.tokens != null ? r.tokens : null; };
const isRefunded = (g) => !!g && (g.state ?? "not_run") === "not_run" && g.refunded === true;
const refundedLine = (id, g) =>
  `TRIAL QA: REFUNDED - the last request ended without a verdict (refunded: true${refundTokens(g) != null ? `, ${refundTokens(g)} tokens returned` : ""}): a platform-side abort, nothing in the inputs was named, and no verdict changed. Re-firing is the user's call -> olympus.sh trialqa-run ${id} (the user fires it)`;

async function cmdTrialQaShow(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const g = await fpGet(c, api, version._id);
  if (args.json) return console.log(JSON.stringify(g, null, 2));
  if (!g) return console.log("trial qa: no record for this version");
  const st = g.state ?? "-";
  console.log(
    `trial qa v${version.version}: state=${st}${TQ_LABEL[st] ? ` (${TQ_LABEL[st]})` : ""} tokenCost=${g.tokenCost ?? "-"} canRun=${g.canRun ?? "-"} hasEligibleRuns=${eligible(g) ?? "-"} hasMinimumRunCohort=${g.hasMinimumRunCohort ?? "-"} working=${g.workingRunCount ?? "-"}/${g.minWorkingRuns ?? 4} runsChangedSinceCheck=${g.runsChangedSinceCheck ?? "-"}`,
  );
  console.log(`  runRuleWaitsOn: ${g.runRuleWaitsOn ?? "nothing"}`);
  console.log(`  reviewPlan: ${Array.isArray(g.reviewPlan) && g.reviewPlan.length ? g.reviewPlan.map((p) => `${p.codename} ${p.reviewed ?? "?"}/${p.runs ?? "?"} reviewed`).join(" · ") : "-"}`);
  console.log(`  warnings: ${Array.isArray(g.warnings) && g.warnings.length ? g.warnings.map((w) => (typeof w === "string" ? w : JSON.stringify(w))).join(", ") : "none"}`);
  if (st === "running" && (g.currentStep || g.progress != null)) console.log(`  progress: ${g.currentStep ?? "running"}${g.progress != null ? ` (${g.progress} %)` : ""}`);
  if (g.refunded) console.log(`  refunded: true${refundTokens(g) != null ? ` (refundedCharge: ${refundTokens(g)} tokens returned)` : ""}`);
  const rs = g.resultSummary;
  if (Array.isArray(rs)) {
    console.log(`  report: a list of ${rs.length} run(s) - the shape of the check Trial QA replaced on 2026-11-17 (an old problem)`);
  } else if (rs && typeof rs === "object" && rs.authorReport && !(rs.trials?.length || rs.findings?.length || rs.testRulings?.length)) {
    // the shape since late Nov 2026: findings only; the ruling on each run is runs view .runs[].verdict
    const a = rs.authorReport, b = Array.isArray(a.blocking) ? a.blocking : [], nb = Array.isArray(a.notBlocking) ? a.notBlocking : [];
    console.log(`  report: ${b.length} blocking finding(s), ${nb.length} not blocking (resultSummary.authorReport); the ruling on each run: olympus.sh trialqa-verdict ${id}`);
    for (const x of b) console.log(`    - [${x?.severity ?? "-"}${x?.confidence ? `/${x.confidence}` : ""}] ${x?.where ?? "-"}`);
    const sum = a.summary ?? rs.summary;
    if (sum) console.log(`  summary: ${String(sum).replace(/\s+/g, " ")}`);
  } else if (rs && typeof rs === "object") {
    const t = rs.trials ?? [], f = rs.findings ?? [], r = rs.testRulings ?? [];
    const n = (k) => t.filter((x) => x?.classification === k).length;
    console.log(
      `  report: ${n("FALSE_POSITIVE")} wrong pass(es) and ${n("FALSE_NEGATIVE")} unfair fail(s) of ${t.length} run(s); ${f.filter((x) => x?.blocking).length} blocking finding(s) of ${f.length}; ${r.filter((x) => x?.fair === false).length} unfair test ruling(s) of ${r.length}`,
    );
    const sum = rs.authorReport?.summary ?? rs.summary;
    if (sum) console.log(`  summary: ${String(sum).replace(/\s+/g, " ")}`);
  }
  if (isRefunded(g)) console.log(refundedLine(id, g));
  else if (TQ_NEXT[st]) console.log(`  next: ${TQ_NEXT[st]}`);
}

async function cmdTrialQaRun(id, args) {
  // Gated since 2026-09-27: about three in ten wrong-pass verdicts on record were holes the
  // engagement log had already written down when the check was fired, and three in ten more were
  // fired with no executed passing-patch differential. The gate is run here, by the trigger itself
  // (`olympus.sh trialqa-gate`: the plan FULL, nothing the platform waits on, every live solve
  // panelled, no OPEN or TRIAGE row, no UNGROUNDED failed test), and no flag reaches past it. The
  // one case it is skipped: the state reads passed_with_warnings - the re-run carries no charge and
  // reviews only what is left.
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const g = await fpGet(c, api, version._id);
  const again = g?.state === "passed_with_warnings";
  if (!again) {
    const rc = runGate("trialqa-gate", id);
    if (rc !== 0) {
      if (!args.override) die("trialqa-run refused: trialqa-gate is NO-GO (printed above). Close every finding, then fire. Reading the state stays free: prechecks.mjs trialqa " + id);
      await userWord("fire Trial QA over a NO-GO gate", id);
    }
  }
  if (!args.force) {
    if (!g) die("no Trial QA record - is this version eligible?");
    if (g.state === "running") die(`Trial QA is running - wait, do not re-trigger: olympus.sh trialqa-wait ${id}`);
    if (g.state === "passed" && !g.runsChangedSinceCheck) die(`Trial QA has passed on this version and nothing changed since: nothing to fire - olympus.sh submit ${id}`);
    if (g.state === "failed" && !g.runsChangedSinceCheck && !g.canOverrideFailed)
      die(`Trial QA reads failed and nothing changed since it ran: fix what the report names (olympus.sh trialqa-verdict ${id}), push, re-run the agents - then it can fire (--force overrides)`);
    if (g.canRun === false) die("canRun=false - the platform refuses the trigger right now" + (g.runRuleWaitsOn ? ` (it still waits on: ${g.runRuleWaitsOn})` : ""));
    if (g.runRuleWaitsOn && !g.canOverrideFailed) die(`Trial QA opens once the run criteria pass. Still needed: ${g.runRuleWaitsOn}   (olympus.sh rollouts-run fires the deficits on the same bytes)`);
    if (eligible(g) === false) die("no graded rollout to check yet - run rollouts first");
  }
  console.log(
    `Trial QA on v${version.version}: the server's price is ${g?.tokenCost ?? "?"} tokens for ${g?.pricedRuns ?? "?"} priced run(s) (30 for the first ${g?.includedRuns ?? 8} graded runs + 5 for each one beyond; working ${g?.workingRunCount ?? "?"}/${g?.minWorkingRuns ?? 4})${again ? " - a re-run after passed_with_warnings carries no charge" : ""}`,
  );
  if (g?.hasMinimumRunCohort === false) console.error(`note: hasMinimumRunCohort is false (${g.workingRunCount ?? "?"} of ${g.minWorkingRuns ?? 4} working runs) - the server decides`);
  const r = await c.action(api.fpReview.requestFpCheck, {
    versionId: version._id,
    ...(args["use-general-tokens"] ? { useGeneralTokens: true } : {}),
  });
  if (args.json) console.log(JSON.stringify({ version: version.version, result: r }, null, 2));
  else console.log(`Trial QA started on v${version.version}\nwait with: olympus.sh trialqa-wait ${id}`);
}

async function cmdTrialQaWait(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const { ms: timeoutMs, min: budgetMin } = budgetMs(args, "trialqa");
  const start = Date.now();
  for (;;) {
    const g = await fpGet(c, api, version._id);
    const busy = g && (g.state === "running" || g.state === "pending" || g.state === "requested");
    if (!busy) {
      if (!args.json) console.log("");
      await cmdTrialQaShow(id, args);
      // a refunded request is no verdict and not "nothing ran": the REFUNDED line above, exit 4, nothing fired here
      if (isRefunded(g)) {
        if (!args.json) console.log(`NEXT: olympus.sh trialqa-run ${id}      (REFUNDED: re-firing is the user's call - report it and the price, then wait)`);
        process.exitCode = 4;
        return;
      }
      if (!args.json) console.log(`NEXT: olympus.sh trialqa-verdict ${id}`);
      return;
    }
    if (!args.json) process.stdout.write(`\rTrial QA ${g.state}${g.currentStep ? `: ${g.currentStep}` : ""}${g.progress != null ? ` ${g.progress} %` : ""} (${Math.round((Date.now() - start) / 1000)}s)   `);
    if (Date.now() - start > timeoutMs) stillRunning("trialqa-wait", id, budgetMin, "Trial QA");
    await new Promise((r) => setTimeout(r, WAIT_POLL_MS));
  }
}

// -------------------------------------------------- the direct triggers (2026-11-17) --
// Since the relaunch the quality checks and the rollouts are triggered at the platform directly:
// some builds of the stock CLI gate `checks run` and `runs run` client-side on Auto Review and
// taskQuality, which no longer exist. These are the portal's own two actions.
//   check-run  <ID> <checkKey> [--use-general-tokens]
//                runDynamicChecks.triggerDynamicCheck({versionId, checkKey, useGeneralTokens?})   SPENDS
//   runs-run   <ID> --solver nova|orion|vega --evaluator nova|orion|vega --count N
//                   [--batch-name NAME] [--hinted] [--use-general-tokens]
//                runAgentRuns.triggerRuns({versionId, configs: [{taskAgentType, evalAgentType} x N],
//                                          hinted?, batchName?, useGeneralTokens?})                SPENDS
//   checkorder <ID> [--json]   runDynamicChecks.getCheckOrder({versionId})                        free
//   config     [--json]        questConfig.getConfig({slug: "olympus"})                           free
// The seven check keys sit in three steps; a gated key asked for while its prerequisite is blocked
// is refused by the server ("Verify Solution must pass before this check can run."), and while it
// runs it is queued. olympus.sh fires a step only when the prerequisite reads a fresh PASS.
// `--dry-run` on either trigger prints the payload and spends nothing. A ConvexError's data: line
// is printed verbatim: it is the to-do.
const QUALITY_KEYS = ["verifyTests", "verifySolution", "verifyFlakiness", "descriptionQuality", "solutionQuality", "rewardHacking", "verifyFairness"];
const RETIRED_KEYS = ["taskQuality", "environmentQuality", "autoReview", "verifyBuild", "crossRunAnalysis", "verifierIncompleteness"];
const CODENAME_TO_CLI = { nova: "gemini_cli", orion: "codex_cli", vega: "claude_code" };

async function cmdCheckRun(id, args) {
  const key = args._[2];
  if (!key) die("usage: prechecks.mjs check-run <ID> <checkKey> [--target|--final] [--use-general-tokens] [--dry-run]   (keys: " + QUALITY_KEYS.join(" ") + ")");
  if (RETIRED_KEYS.includes(key)) die(`${key} was removed from the platform on 2026-11-17 (references/platform-v4.md section 2)`);
  const checkMode = args.target ? "target" : args.final ? "final" : undefined;
  const { c, api } = await client({ checkMode });
  const { version } = await problemVersion(c, api, id);
  const payload = { versionId: version._id, checkKey: key, ...(args["use-general-tokens"] ? { useGeneralTokens: true } : {}) };
  if (args["dry-run"]) return console.log(JSON.stringify(payload, null, 2));
  let r;
  try {
    r = await c.action(api.runDynamicChecks.triggerDynamicCheck, payload);
  } catch (err) {
    die(`${key} was NOT started cleanly (the line below says whether anything was fired or clicked)\n  ${explain(err)}`);
  }
  if (args.json) console.log(JSON.stringify({ version: version.version, check: key, result: r }, null, 2));
  else console.log(`triggered ${key} on v${version.version}\nwait with: olympus.sh wait ${id}`);
}

async function cmdRunsRun(id, args) {
  const solver = CODENAME_TO_CLI[String(args.solver ?? "").toLowerCase()];
  const evaluator = CODENAME_TO_CLI[String(args.evaluator ?? "").toLowerCase()];
  const count = Number(args.count);
  if (!solver || !evaluator || !Number.isInteger(count) || count < 1 || count > 16)
    die("usage: prechecks.mjs runs-run <ID> --solver nova|orion|vega --evaluator nova|orion|vega --count N [--batch-name NAME] [--hinted] [--use-general-tokens] [--dry-run]   (codenames only; N is 1-16 in one batch)");
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const payload = {
    versionId: version._id,
    configs: Array.from({ length: count }, () => ({ taskAgentType: solver, evalAgentType: evaluator })),
    ...(args.hinted ? { hinted: true } : {}),
    ...(typeof args["batch-name"] === "string" ? { batchName: args["batch-name"] } : {}),
    ...(args["use-general-tokens"] ? { useGeneralTokens: true } : {}),
  };
  if (args["dry-run"]) return console.log(JSON.stringify(payload, null, 2));
  let r;
  try {
    r = await c.action(api.runAgentRuns.triggerRuns, payload);
  } catch (err) {
    die(`the batch was NOT started cleanly (the line below says whether anything was fired or clicked)\n  ${explain(err)}`);
  }
  if (args.json) console.log(JSON.stringify({ version: version.version, solver, evaluator, count, result: r }, null, 2));
  else console.log(`triggered ${count} ${String(args.solver).toLowerCase()} run(s), evaluator ${String(args.evaluator).toLowerCase()}, on v${version.version}${payload.batchName ? ` (batch ${payload.batchName})` : ""}\nwait with: olympus.sh rollouts-wait ${id}`);
}

async function cmdCheckOrder(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const g = await c.query(api.runDynamicChecks.getCheckOrder, { versionId: version._id });
  if (args.json) return console.log(JSON.stringify(g, null, 2));
  const p = g?.prerequisites ?? {};
  const w = Array.isArray(g?.waiting) ? g.waiting : [];
  console.log(`check order v${version.version}: verifySolution=${p.verifySolution ?? "-"} solutionQuality=${p.solutionQuality ?? "-"}   (each one: blocked | running | passed)`);
  console.log("  step 2 (solutionQuality, rewardHacking) opens when verifySolution reads passed; step 3 (verifyFairness) when solutionQuality does too");
  console.log(`  waiting (queued behind a running prerequisite): ${w.length ? w.map((x) => (typeof x === "string" ? x : (x?.checkKey ?? JSON.stringify(x)))).join(", ") : "none"}`);
  if (g?.waitingError) console.log(`  waitingError: ${typeof g.waitingError === "string" ? g.waitingError : JSON.stringify(g.waitingError)}`);
}

async function cmdConfig(args) {
  const { c, api } = await client();
  const g = await c.query(api.questConfig.getConfig, { slug: "olympus" });
  if (!g) die("questConfig.getConfig returned nothing for slug olympus");
  const out = {
    agentRunPricing: g.agentRunPricing ?? null,
    checkTokenCostOverrides: g.checkTokenCostOverrides ?? null,
    reEvalPriceRatio: g.reEvalPriceRatio ?? null,
    currentCriteriaVersionNumber: g.currentCriteriaVersionNumber ?? null,
    fpCheckRequired: g.fpCheckRequired ?? null,
    fpCheckContestable: g.fpCheckContestable ?? null,
    hygieneLayerEnabled: g.hygieneLayerEnabled ?? null,
    hints: g.submissionTypeFeatures?.olympus?.hints ?? null,
  };
  if (args.json) return console.log(JSON.stringify(out, null, 2));
  const p = out.agentRunPricing ?? {};
  console.log(`quest config (olympus): criteria version ${out.currentCriteriaVersionNumber ?? "-"}`);
  console.log(`  agentRunPricing (tokens a run, by the requested solver): Nova (gemini_cli) ${p.gemini_cli ?? "-"}, Orion (codex_cli) ${p.codex_cli ?? "-"}, Vega (claude_code) ${p.claude_code ?? "-"}`);
  console.log(`  checkTokenCostOverrides: ${Object.entries(out.checkTokenCostOverrides ?? {}).map(([k, v]) => `${k} ${v}`).join(", ") || "-"}   (the other keys cost the client default)`);
  console.log(`  reEvalPriceRatio: ${out.reEvalPriceRatio ?? "-"}   Trial QA required: ${out.fpCheckRequired ?? "-"}, contestable: ${out.fpCheckContestable ?? "-"}   hygiene layer: ${out.hygieneLayerEnabled ?? "-"}   hints: ${out.hints ?? "-"}`);
}

// ----------------------------------------------------------------- re-eval --
// The portal's "Re-eval N" button (rollouts card header) and its twin callout "N rollouts can be
// re-evaluated instead" (inside the Run Rollouts dialog). Recovered from the portal bundle
// (main-*.js, component S_e; `jr` = useAction, `ut` = useQuery), verified live 2026-09-25:
//   read     reEvalRuns.getReEvalOffer({versionId})
//              -> eligible:  { eligible: true, runCount, tokenCost, cohortHash, keepPaths: { paths, canEdit },
//                              sources: [{ runId, verdictRunId, label, verdict, verdictRound, batchTag,
//                                          batchName, createdAt }] }      (sources = the portal's PREVIEW)
//              -> otherwise: { eligible: false, reason, keepPaths }   reason in
//                              no_runs | runs_fresh | no_sources | solver_inputs_changed
//   trigger  reEvalRuns.triggerReEvalRuns({versionId, cohortHash, runCount, useGeneralTokens?})
//              (a Convex ACTION; cohortHash + runCount pin the previewed cohort) -> { batchTag: "reeval-<uuid>" }
// The button exists only while `eligible` is true, and the SERVER decides that. Since 2026-09-26
// (platform announcement) the offer reaches back over the problem's HISTORY, the last 100 runs:
// every run whose solver inputs (description, Dockerfile, commit) equal the current version's is
// a source, however old - so REVERTING the description to the one an old batch ran on re-offers
// that batch. The 2026-09-25 rule is the special case: only testPatch / solutionPatch changed
// since the latest batch. Observed then: v1 -> v2 changed test.patch only, v3 was a byte-identical
// `version create` of v2, and the offer on v3 counted the last two five-run batches (runCount 10,
// tokenCost 12; since 2026-10-09 the price is reEvalPriceRatio 0.3 of the fresh cost - with the
// run prices read live on 8 Dec 2026 (Orion 16, Vega 20; Nova 8 not judged) that is 4.8 / 6.0 a run
// and 19.2 tokens for 4 Orion, 25.2 with one Vega; 43.2 for the old 4 Orion + 4 Vega cohort). A fresh batch dismisses the
// offer. It is DISABLED by exactly the Run Rollouts gates: readiness prechecks
// pass + dynamicChecks pass|warn + scopeGate pass ("checksReady"), image built and not stale,
// no missing form fields, no trigger in flight. Locked version: the whole card is read-only.
// What it does: re-runs grading + evaluation on the preserved solver patches - no solver re-run,
// no solver charge. The results land as NEW run records in a `reeval-<uuid>` batch, each with
// `reEvalRound` set (the portal marks them "re-eval"; `runs view --json` passes the field
// through), one per source run. Trial QA then needs a re-run once the re-graded runs land. Running a
// fresh batch dismisses the offer. Failed re-evaluations stay retryable; successful ones keep
// their verdicts. `runs wait` polls every pending/running run, so it waits on a re-eval too.
// Related: fpReview.setFpKeepPaths({versionId, paths|null}) (a mutation) is the dialog's
// "protected folders" note - folders Trial QA and the re-eval keep when they rebuild the
// agent's solution from its patch. Not driven here; `keepPaths` is printed so it can be read.
const REEVAL_ACTIVE = new Set(["pending", "running", "queued"]);

async function reevalOffer(c, api, versionId) {
  return c.query(api.reEvalRuns.getReEvalOffer, { versionId });
}

async function reevalRuns(c, api, versionId) {
  const runs = await c.query(api.runAgentRuns.getAgentRuns, { versionId });
  const list = Array.isArray(runs) ? runs : Object.values(runs ?? {});
  return list.filter((r) => r && typeof r === "object");
}

function isReevalRun(r) {
  return r.reEvalRound != null || String(r.batchTag ?? "").startsWith("reeval-");
}

const REEVAL_REASON = {
  no_runs: "The offer query returned no runs for this version.",
  runs_fresh: "the latest runs are not stale - nothing to re-grade (push a tests/solution change first)",
  no_sources: "no run in the last 100 has solver inputs matching the current version (a fresh batch dismissed them, or the description / Dockerfile / commit differ from every batch)",
  solver_inputs_changed: "the description, Dockerfile or commit changed since the runs - the solver work is void; a fresh batch (or reverting the description to the batch's) is the only read",
};

// The offer query can say no_runs or no_sources even when a tests-only edit leaves graded patches
// on the board (no_sources: pixi #4569, where the page then re-graded the run that the query had
// denied). A fresh batch dismisses any offer visible in the signed-in portal.
const HISTORY_REASONS = new Set(["no_runs", "no_sources"]);
function reevalHistoryNote(offer, runs) {
  if (!HISTORY_REASONS.has(offer?.reason) || offer.eligible) return null;
  const previous = runs.filter((r) => r.stale && !r.scratched && !r.tokensAutoRefunded && isWorking(r));
  if (!previous.length) return null;
  return `The board lists ${previous.length} stale graded run(s). Check the Re-eval preview in the signed-in Rollouts panel before starting fresh agents.`;
}

const SOLVED_VERDICTS = new Set(["PASS_LEGITIMATE", "PASS_VERIFIED", "PASS_UNVERIFIED"]);

function printOffer(version, g) {
  const kp = g?.keepPaths ?? {};
  console.log(
    `re-eval v${version.version}: eligible=${g?.eligible ?? "-"} runs=${g?.runCount ?? "-"} cost=${g?.tokenCost ?? "-"}${g?.reason ? ` reason=${g.reason}` : ""} keepPaths=${JSON.stringify(kp.paths ?? [])}${kp.canEdit === false ? " (read-only)" : ""}`,
  );
  if (g?.reason) console.log(`  ${REEVAL_REASON[g.reason] ?? "(unknown reason code)"}`);
}

// The portal's preview (component k_e): sources grouped by batch, name · count, one line per run
// with its latest verdict and, when that verdict came from an earlier re-eval, the round.
function printPreview(sources) {
  const groups = [];
  for (const r of sources ?? []) {
    const key = r.batchTag ?? `${r.batchName ?? ""}@${r.createdAt}`;
    let g = groups.find((x) => x.key === key);
    if (!g) { g = { key, name: r.batchName ?? (r.createdAt ? new Date(r.createdAt).toISOString().slice(0, 16).replace("T", " ") : "batch"), tag: r.batchTag ?? "-", runs: [] }; groups.push(g); }
    g.runs.push(r);
  }
  console.log(`  preview: ${sources?.length ?? 0} run(s) from ${groups.length} batch(es)`);
  for (const g of groups) {
    const pass = g.runs.filter((r) => SOLVED_VERDICTS.has(r.verdict)).length;
    console.log(`    ${g.name} · ${g.runs.length}  (${g.tag})  passes now: ${pass}`);
    for (const r of g.runs) console.log(`      ${String(r.runId).slice(0, 12)}  ${r.label ?? "Rollout"}  ${r.verdict ?? "no verdict"}${r.verdictRound != null ? `  (after re-eval ${r.verdictRound})` : ""}`);
  }
  return groups;
}

async function cmdReEvalShow(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const g = await reevalOffer(c, api, version._id);
  if (args.json) return console.log(JSON.stringify(g, null, 2));
  const note = HISTORY_REASONS.has(g?.reason) ? reevalHistoryNote(g, await reevalRuns(c, api, version._id)) : null;
  if (!g) return console.log("re-eval: no offer record for this version");
  printOffer(version, g);
  if (note) console.log(`  ${note}`);
  if (g.eligible) {
    printPreview(g.sources);
    const runs = await reevalRuns(c, api, version._id);
    const live = runs.filter((r) => REEVAL_ACTIVE.has(r.status)).length;
    console.log(
      live > 0
        ? `  ${live} run(s) still pending/running - the portal disables the button; wait first`
        : `  the portal shows "Re-eval ${g.runCount}": these runs' solver inputs match the current version; solver work preserved`,
    );
    console.log(`  trigger: prechecks.mjs reeval-run ${id}   (spends ${g.tokenCost} tokens; the same runs fresh would cost solver x count; a fresh batch dismisses the offer)`);
  }
}

async function cmdReEvalRun(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const g = await reevalOffer(c, api, version._id);
  const runsBefore = await reevalRuns(c, api, version._id);
  const active = runsBefore.filter((r) => REEVAL_ACTIVE.has(r.status)).length;
  if (!args.force) {
    if (!g) die("no re-eval offer record for this version");
    if (!g.eligible) die(`the CLI has no re-eval offer for this version (reason=${g.reason ?? "?"}). ${reevalHistoryNote(g, runsBefore) ?? REEVAL_REASON[g.reason] ?? ""}`);
    if (active > 0) die(`${active} run(s) still pending/running - the portal disables Re-eval beside a live batch; wait (olympus.sh rollouts-wait ${id}) then retry`);
  }
  // Trial QA reviews every re-graded run: what will solve it after the re-eval is predicted and
  // panelled before the re-eval, not after it.
  if (runGate("reeval-gate", id) !== 0) {
    if (!args["ignore-fp"]) die("reeval-run refused: the pregate is NO-GO (printed above).");
    await userWord("fire a re-eval over a NO-GO pregate", id);
  }
  const before = Date.now();
  const knownTags = new Set(runsBefore.map((r) => r.batchTag).filter(Boolean));
  if (!args.json) { console.log(`re-eval v${version.version}: ${g?.runCount ?? "?"} run(s), ${g?.tokenCost ?? "?"} tokens - the portal's preview:`); printPreview(g?.sources); }
  let r;
  try {
    // cohortHash + runCount pin the cohort the preview showed; the server refuses a drifted one.
    r = await c.action(api.reEvalRuns.triggerReEvalRuns, {
      versionId: version._id,
      ...(g?.cohortHash !== undefined ? { cohortHash: g.cohortHash } : {}),
      ...(g?.runCount !== undefined ? { runCount: g.runCount } : {}),
      ...(args["use-general-tokens"] ? { useGeneralTokens: true } : {}),
    });
  } catch (err) {
    // The portal maps this to "Failed to re-evaluate rollouts" and, on an insufficient-token
    // error, "Re-evaluating costs tokens. Wait for your next refill, then try again." The
    // server's own reason is on the data: line - print it, it is the to-do.
    die(`the re-eval was NOT started cleanly (the line below says whether anything was fired or clicked)\n  ${explain(err)}`);
  }
  const tag = r?.batchTag ?? null;
  if (args.json) return console.log(JSON.stringify({ version: version.version, since: before, offer: g, result: r }, null, 2));
  console.log(`re-eval started on v${version.version}: ${g?.runCount ?? "?"} run(s), cost ${g?.tokenCost ?? "?"}${tag ? `, batch ${tag}` : ""}`);
  if (tag && knownTags.has(tag)) console.error("note: the returned batchTag already existed - the platform reused a batch");
  console.log(`wait with: prechecks.mjs reeval-wait ${id} --since ${before}${tag ? ` --batch ${tag}` : ""}`);
}

function reevalTally(list) {
  const done = list.filter((r) => r.status === "completed" || r.status === "failed");
  const verdict = (r) => r.verdict ?? r.output?.verdict ?? null;
  const pass = done.filter((r) => SOLVED_VERDICTS.has(verdict(r))).length;
  const byV = {};
  for (const r of done) {
    const k = `${r.fault ?? "-"}:${verdict(r) ?? (r.status === "failed" ? "failed" : "none")}`;
    byV[k] = (byV[k] ?? 0) + 1;
  }
  return { total: list.length, done: done.length, active: list.length - done.length, pass, byV };
}

async function cmdReEvalWait(id, args) {
  const { c, api } = await client();
  const { version } = await problemVersion(c, api, id);
  const since = Number(args.since ?? 0);
  const tag = typeof args.batch === "string" ? args.batch : null;
  const { ms: timeoutMs, min: budgetMin } = budgetMs(args, "reeval");
  const start = Date.now();
  for (;;) {
    const runs = await reevalRuns(c, api, version._id);
    let mine = runs.filter(isReevalRun);
    if (tag) mine = mine.filter((r) => r.batchTag === tag);
    else if (since > 0) mine = mine.filter((r) => (r.createdAt ?? r._creationTime ?? 0) > since);
    if (mine.length === 0 && !tag && since === 0) {
      // no filter given: the latest reeval-* batch on the board
      const tags = runs.filter(isReevalRun).map((r) => r.batchTag);
      const latest = tags.sort().pop();
      mine = latest ? runs.filter((r) => r.batchTag === latest) : [];
    }
    const t = reevalTally(mine);
    const settled = mine.length > 0 && t.active === 0;
    if (!args.json) process.stdout.write(`\r${mine.length ? `re-eval ${mine[0].batchTag ?? ""}` : "no re-eval run yet"}: ${t.done}/${t.total} done (${Math.round((Date.now() - start) / 1000)}s)   `);
    if (settled) {
      if (args.json) return console.log(JSON.stringify({ batchTag: mine[0].batchTag ?? null, tally: t, runs: mine }, null, 2));
      console.log("");
      console.log(`re-eval batch ${mine[0].batchTag ?? "?"} on v${version.version}: ${t.total} run(s), completed ${t.done}, solve verdicts ${t.pass}`);
      console.log(`  verdicts by fault: ${Object.entries(t.byV).map(([k, n]) => `${k} x${n}`).join(", ") || "-"}`);
      for (const r of mine) console.log(`  ${String(r.id ?? r._id).slice(0, 12)}  ${r.label ?? "?"}  round=${r.reEvalRound ?? "-"}  ${r.status}  fault=${r.fault ?? "-"}  ${r.verdict ?? r.output?.verdict ?? "-"}`);
      console.log(`NEXT: olympus.sh rollouts ${id}      (then replay + probe-run on what solves it now, failmap on what fails, trialqa-gate, trialqa-run: Trial QA needs a re-run once the re-graded runs land)`);
      return;
    }
    if (Date.now() - start > timeoutMs) stillRunning("reeval-wait", id, budgetMin, "re-eval batch");
    await new Promise((r) => setTimeout(r, WAIT_POLL_MS));
  }
}

// ------------------------------------------------------------------ entry --
const args = parseArgs(process.argv.slice(2));
const [sub, id] = args._;
if (!sub || (!id && sub !== "config")) {
  console.log(readFileSync(new URL(import.meta.url), "utf8").split("\n").slice(1, 27).map((l) => l.replace(/^\/\/ ?/, "")).join("\n"));
  console.log("  prechecks.mjs scopegate <ID> [--json]             # read Scope Gate verdict + findings");
  console.log("  prechecks.mjs scopegate-run <ID> [--use-general-tokens]   # trigger (spends tokens)");
  console.log("  prechecks.mjs scopegate-wait <ID> [--timeout <min>]   # budget 20 min (30 cap); exit 3 = still running, re-run");
  console.log("  prechecks.mjs build <ID> [--json]                 # image status: BUILD/REBUILD/BUILT/WAIT/FAILED/BLOCKED");
  console.log("  prechecks.mjs build-run <ID> [--force]             # queue image build (= portal Build Image / Rebuild)");
  console.log("  prechecks.mjs build-wait <ID> [--timeout <min>]    # exit 0 only when BUILT; budget 25 min (30 cap); exit 3 = still building, re-run");
  console.log("  prechecks.mjs trialqa <ID> [--json]                # Trial QA: state, tokenCost, canRun, hasEligibleRuns, the cohort, runRuleWaitsOn, reviewPlan, warnings (FREE read; fp = alias)");
  console.log("  prechecks.mjs trialqa-run <ID>                     # fire Trial QA (30 tokens for up to 8 graded runs + 5 a run beyond). Runs `olympus.sh trialqa-gate` itself first; no flag skips it (fp-run = alias)");
  console.log("  prechecks.mjs trialqa-wait <ID> [--for <s>]        # 100 s a call; exit 3 = still running, re-run; exit 4 = REFUNDED: the request ended with no verdict, re-firing is the user's call (fp-wait = alias)");
  console.log("  prechecks.mjs check-run <ID> <checkKey> [--target|--final] [--use-general-tokens] [--dry-run]   # trigger ONE quality check at the platform (spends its price)");
  console.log("  prechecks.mjs runs-run <ID> --solver nova|orion|vega --evaluator nova|orion|vega --count N [--batch-name NAME] [--hinted] [--use-general-tokens] [--dry-run]   # trigger rollouts (spends: Orion 16, Vega 20, Nova 8 a run; prechecks.mjs config reads the live prices)");
  console.log("  prechecks.mjs checkorder <ID> [--json]             # the step locks: verifySolution / solutionQuality blocked | running | passed, and what is queued (FREE read)");
  console.log("  prechecks.mjs config [--json]                      # the quest's prices: agentRunPricing, checkTokenCostOverrides, reEvalPriceRatio (FREE read)");
  console.log("  prechecks.mjs reeval <ID> [--json]                 # the portal's Re-eval offer: eligible / reason / runCount / tokenCost + the preview (FREE read)");
  console.log("  prechecks.mjs reeval-run <ID> [--use-general-tokens]   # = the Re-eval button: re-grade the preserved solver patches (spends tokenCost)");
  console.log("  prechecks.mjs reeval-wait <ID> [--since <ms>] [--batch <tag>] [--timeout <min>]   # budget 30 min (the cap); exit 3 = still running, re-run");
  console.log("  prechecks.mjs balance <ID> [--json]                # the token balance (FREE read; olympus.sh tokens keeps the ledger)");
  process.exit(sub ? 1 : 0);
}
// OLYMPUS_READONLY=1 - a dry session: nothing that spends tokens or writes to the platform runs.
// --dry-run lets through only the three commands that implement it (the payload is printed, nothing is fired).
const SPENDS = ["run", "scopegate-run", "build-run", "fp-run", "trialqa-run", "reeval-run", "check-run", "runs-run"];
const DRY_OK = ["run", "check-run", "runs-run"];
// Every option is known or nothing runs (2026-11-18): on the website path a trigger is a real click, and
// an option this script did not know used to be dropped in silence - `--dryrun`, or `--dry-run` on a
// command that has no dry run, clicked and confirmed for real.
const KNOWN_FLAGS = new Set(["json", "use-general-tokens", "force", "dry-run", "batch-name", "timeout", "stages", "solver", "since", "ledger", "for", "evaluator", "batch", "per-stage", "ignore-fp", "override", "legacy", "hinted", "count"]);
if (sub === "check-run") {
  KNOWN_FLAGS.add("target");
  KNOWN_FLAGS.add("final");
  if (args.target && args.final) die("Choose either --target or --final for the selected check.");
}
for (const k of Object.keys(args)) if (k !== "_" && !KNOWN_FLAGS.has(k)) die(`unknown option --${k} for '${sub}': nothing was done (a mistyped option is never guessed at)`);
for (const a of args._) if (typeof a === "string" && /^-/.test(a)) die(`unknown option ${a} for '${sub}': options are spelled --name; nothing was done`);
// An option is given once, and a command takes its own words and no more (2026-11-21): `--count 1 --count 4`
// started four runs, and a stray word after the id (`dry-run`, a second key) was dropped while the trigger fired.
if (REPEATED.length) die(`--${REPEATED[0]} is given more than once for '${sub}': nothing was done (which one was meant is not guessed at)`);
{
  const takes = sub === "check-run" ? 3 : 2;   // <command> <ID> [+ the check key]
  if (args._.length > takes) die(`'${sub}' takes ${takes === 3 ? "the problem id and one check key" : "the problem id"} and no other word: ${args._.slice(takes).map((x) => `"${x}"`).join(", ")} ${args._.length - takes > 1 ? "are" : "is"} left over (an option is spelled --name); nothing was done`);
}
// An option that takes a value has one, and one that takes none is given none (2026-11-21): `--count` with
// its number missing used to read as 1 and start a run; `--json <ID>` used to swallow the id.
const VALUE_FLAGS = ["count", "solver", "evaluator", "batch-name", "batch", "timeout", "since", "stages", "for"];
const BARE_FLAGS = ["target", "final", "json", "use-general-tokens", "force", "dry-run", "per-stage", "ignore-fp", "override", "legacy", "hinted"];
for (const k of VALUE_FLAGS) if (args[k] === true) die(`--${k} needs a value for '${sub}': nothing was done`);
for (const k of BARE_FLAGS) if (k in args && args[k] !== true) die(`--${k} takes no value (got "${args[k]}") for '${sub}': put options after the problem id; nothing was done`);
if ("count" in args && !/^[0-9]+$/.test(String(args.count))) die(`--count takes a whole number (got "${args.count}"): nothing was done`);
// a dry session, spelled the way either path spells it: on the CLI there is no button to find without pressing,
// so OLYMPUS_WEB_DRY=1 (the website's dry mode) is a read-only session here
const TRUTHY = truthy;   // set, and not 0 / false / no / off (the one rule of all four scripts)
if (TRUTHY(process.env.OLYMPUS_READONLY) || (TRUTHY(process.env.OLYMPUS_WEB_DRY) && webSource() !== "web")) process.env.OLYMPUS_READONLY = "1";
if (args["dry-run"] && SPENDS.includes(sub) && !DRY_OK.includes(sub)) die(`'${sub}' has no dry run: nothing was fired. olympus.sh next <ID> and olympus.sh gate <ID> say what would fire and what it costs (on the browser fallback: olympus.sh webdry).`);
if (process.env.OLYMPUS_READONLY === "1" && SPENDS.includes(sub) && !(args["dry-run"] && DRY_OK.includes(sub))) {
  console.error(`OLYMPUS_READONLY=1: '${sub}' spends tokens or writes to the platform - refused.`);
  process.exit(98);
}
try {
  if (sub === "run") await cmdRun(id, args);
  else if (sub === "wait") await cmdWait(id, args);
  else if (sub === "show") await cmdShow(id, args);
  else if (sub === "scopegate") await cmdScopeGateShow(id, args);
  else if (sub === "scopegate-run") await cmdScopeGateRun(id, args);
  else if (sub === "scopegate-wait") await cmdScopeGateWait(id, args);
  else if (sub === "build") await cmdBuildShow(id, args);
  else if (sub === "build-run") await cmdBuildRun(id, args);
  else if (sub === "build-wait") await cmdBuildWait(id, args);
  else if (sub === "trialqa" || sub === "fp") await cmdTrialQaShow(id, args);
  else if (sub === "trialqa-run" || sub === "fp-run") await cmdTrialQaRun(id, args);
  else if (sub === "trialqa-wait" || sub === "fp-wait") await cmdTrialQaWait(id, args);
  else if (sub === "fp-contest") die("fp-contest is gone: authors cannot contest Trial QA (fpCheckContestable false; references/platform-v4.md section 7)");
  else if (sub === "check-run") await cmdCheckRun(id, args);
  else if (sub === "runs-run") await cmdRunsRun(id, args);
  else if (sub === "checkorder") await cmdCheckOrder(id, args);
  else if (sub === "config") await cmdConfig(args);
  else if (sub === "reeval") await cmdReEvalShow(id, args);
  else if (sub === "reeval-run") await cmdReEvalRun(id, args);
  else if (sub === "reeval-wait") await cmdReEvalWait(id, args);
  else if (sub === "balance") await cmdBalance(id, args);
  else die(`unknown command ${sub}`);
} catch (err) {
  die(explain(err));
}
