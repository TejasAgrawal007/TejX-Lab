#!/usr/bin/env node
// shipd-cli.mjs - the platform's CLI (`shipd`, npm @shipd-ai/cli) as the Olympus drivers' source.
//
// 2026-11-21: the old `olympus` CLI (@shipd-ai/olympus-cli) is gone from npm and its tokens are
// refused. The platform's CLI is now `shipd` (author edition), and the user's rule is: the CLI,
// mainly and by default; the browser (shipd-web.mjs) only as a fallback when they say so.
//
//   npm install -g @shipd-ai/cli        shipd login | whoami | quests | update | version
//   shipd problems list|view|versions|create|pull|push|submit
//   shipd checks view|run-prechecks|run-scope-gate|run-check|run-all|run-trial-qa|wait
//   shipd image build|status|cancel     shipd runs presets|start|list|download|cancel
//
// The drivers were written against the old CLI's words and JSON. This file keeps both:
//   1. the old verbs olympus.sh calls through _cli (`checks view`, `runs view`, `problems
//      view|mine|download|edit|create|submit|version`, `runs artifact`, `checks artifact`, `auth
//      status`), answered by the new CLI's commands and printed in the JSON shapes the board
//      readers already parse;
//   2. a client for prechecks.mjs (cliClient()): its reads come from the new CLI's --json, its
//      triggers ARE the new CLI's commands (run-prechecks, run-scope-gate, run-check, image build,
//      runs start, run-trial-qa), each with the quest's own gates and refusals.
// What the new CLI has no command for is read straight from the quest with the CLI's own token,
// exactly as the CLI itself talks to it: the token balance, the re-eval offer, a check's logs.
// What it cannot do at all says so and names the page: a new version; the spend ledger.
//
// A push is verified the way it always was - never trust the success message: the content is
// pulled back and all four fields are compared by sha256 with the local files. A push that does
// not verify blocks every trigger on that problem (the stamp shared with shipd-web.mjs).
//
// What was read off the live CLI, and the old-to-new map: references/shipd-cli.md.

import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, statSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { homedir, tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { PRICES, WebError, assertCheckEligible, intakeHold, isCliPackagePath, isOfficialCli, problemLock, readStamp, stampGate, stampPath, truthy, writeStamp } from "./shipd-web.mjs";

const QUEST_URL = (process.env.SHIPD_OLYMPUS_URL || "https://shipd.ai/quests/olympus").replace(/\/$/, "");
const TRUTHY = truthy;   // set, and not 0 / false / no / off: a value this did not expect is read as ON, never as off
const SHIPD_HOME = process.env.SHIPD_HOME || join(homedir(), ".shipd");
const WEB_HOME = process.env.OLYMPUS_WEB_HOME || join(homedir(), ".olympus-web");
const PRECHECK_STAGES = ["github_setup", "problem_and_tests", "plagiarism_review", "dockerfile", "solution_patch"];
const CODENAME = { gemini_cli: "Nova", antigravity: "Nova", codex_cli: "Orion", claude_code: "Vega" };
const FIELDS = { description: "Task Prompt", dockerfile: "Dockerfile", testPatch: "Test Patch", solutionPatch: "Solution Patch" };
const RUN_FILES = { workspaceDiff: "workspace-diff.patch", solutionPatch: "solution-patch.patch", testLog: "test-log.txt", evalResult: "eval-result.json", junitBaselineXml: "junit-baseline.xml", junitNewXml: "junit-new.xml", trajectory: "trajectory.json" };
const CHECK_KEYS = ["verifyTests", "verifySolution", "verifyFlakiness", "descriptionQuality", "solutionQuality", "rewardHacking", "verifyFairness"];
const ID_RE = /^[a-z0-9]{20,48}$/;

const fail = (msg) => {
  throw new WebError(msg);
};
const say = (s) => process.stderr.write(s + "\n");
const sha = (s) => createHash("sha256").update(typeof s === "string" ? Buffer.from(s, "utf8") : s).digest("hex");
const s16 = (s) => sha(s).slice(0, 16);
// OLYMPUS_READONLY=1 - a dry session: nothing here may write to the platform or spend a token
const dry = (what) => {
  if (TRUTHY(process.env.OLYMPUS_READONLY)) fail(`OLYMPUS_READONLY=1: ${what} writes to the platform or spends tokens - refused. Nothing was done.`);
  if (TRUTHY(process.env.OLYMPUS_WEB_DRY)) fail(`OLYMPUS_WEB_DRY=1 (a dry session): ${what} writes to the platform or spends tokens - refused. On the CLI there is no dry run of a trigger or a push: olympus.sh next <ID> and olympus.sh gate <ID> say what would fire. Nothing was done.`);
};
const needId = (id) => (typeof id === "string" && ID_RE.test(id) ? id : fail(`"${id ?? ""}" is not a problem id (a kh7 code: 20-48 lowercase letters and digits). Nothing was done.`));

// ---------------------------------------------------------------- the binary
let __bin;
export function cliBin() {
  if (__bin !== undefined) return __bin;
  // SHIPD_CLI names the binary: it is that one, or it is an error - never a silent fall back to another `shipd`
  if (process.env.SHIPD_CLI) {
    if (existsSync(process.env.SHIPD_CLI) && isOfficialCli(process.env.SHIPD_CLI)) return (__bin = process.env.SHIPD_CLI);
    __binWhy = `SHIPD_CLI=${process.env.SHIPD_CLI} is not the shipd CLI (no such file, or not the npm @shipd-ai/cli program)`;
    return (__bin = null);
  }
  const cands = [];
  for (const dir of (process.env.PATH || "").split(":")) if (dir) cands.push(join(dir, "shipd"));
  if (__npmBin) cands.push(join(__npmBin, "shipd"));
  if (!TRUTHY(process.env.SHIPD_CLI_PATH_ONLY)) cands.push(join(homedir(), ".npm-global/bin/shipd"), join(homedir(), ".local/bin/shipd"), "/usr/local/bin/shipd", "/opt/homebrew/bin/shipd", join(homedir(), "node_modules/.bin/shipd"));
  // The CLI's own entry file, wherever npm keeps global packages. A `shipd` command can be replaced by another
  // program of the same name after the install (an environment that links its browser helper to
  // /usr/local/bin/shipd does exactly that); the package is still there, and its entry file runs by itself.
  if (!TRUTHY(process.env.SHIPD_CLI_PATH_ONLY)) {
    const roots = [join(dirname(dirname(process.execPath)), "lib", "node_modules"), "/usr/local/lib/node_modules", "/usr/lib/node_modules", join(homedir(), ".npm-global", "lib", "node_modules"), join(homedir(), "node_modules")];
    if (__npmBin) roots.unshift(join(dirname(__npmBin), "lib", "node_modules"));
    // every directory on PATH that holds node or npm is an npm prefix's bin: its packages are beside it
    for (const dir of (process.env.PATH || "").split(":")) if (dir && (existsSync(join(dir, "npm")) || existsSync(join(dir, "node")))) roots.push(join(dirname(dir), "lib", "node_modules"));
    for (const r of roots) cands.push(join(r, "@shipd-ai", "cli", "dist", "index.js"));
  }
  let have = cands.filter((c) => existsSync(c));
  // last, ask npm itself where its global packages are (one short call, and only when nothing above was the CLI)
  if (!have.some((c) => isCliPackagePath(c)) && !TRUTHY(process.env.SHIPD_CLI_PATH_ONLY)) {
    const r = spawnSync("npm", ["root", "-g"], { encoding: "utf8", timeout: 20000 });
    const entry = r.status === 0 && r.stdout.trim() ? join(r.stdout.trim(), "@shipd-ai", "cli", "dist", "index.js") : null;
    if (entry && existsSync(entry)) have = [entry, ...have];
  }
  // the cloud environments also have a browser helper called shipd (/opt/shipd/shipd). First the one whose real
  // path is the npm package, wherever it sits on PATH; only then a wrapper that answers `version` like the CLI.
  for (const c of have) if (isCliPackagePath(c)) return (__bin = c);
  for (const c of have) if (isOfficialCli(c)) return (__bin = c);
  return (__bin = null);
}
let __binWhy = "";
let __npmBin = null; // npm's global bin directory, once `setup` has asked for it
function needBin() {
  return (
    cliBin() ??
    fail(
      (__binWhy ? __binWhy + ". " : "") + "The shipd CLI is not installed here (npm install -g @shipd-ai/cli): `olympus.sh setup` installs it and signs it in from the environment's token. By hand, `shipd login` is the user's to run, and SHIPD_CLI=/path/to/shipd points at an unusual install. The `shipd` at /opt/shipd/shipd is the browser helper, a different program. Nothing was done.",
    )
  );
}
function pkgRoot() {
  const bin = needBin();
  try {
    const real = realpathSync(bin); // .../@shipd-ai/cli/dist/index.js
    const m = real.match(/^(.*[\\/]@shipd-ai[\\/]cli)[\\/]/);
    if (m) return m[1];
  } catch {}
  const g = spawnSync("npm", ["root", "-g"], { encoding: "utf8" });
  const p = g.status === 0 ? join(g.stdout.trim(), "@shipd-ai", "cli") : null;
  return p && existsSync(p) ? p : fail("the shipd CLI's package directory was not found (needed for the reads the CLI has no command for)");
}

// Run the CLI. Exit 0 = done; 1 = the quest refused (its own message, the page's words); 2 = usage
// or sign-in. The CLI's output is passed on, never interpreted beyond that.
function run(args, { input, allowFail = false, timeoutS = 300 } = {}) {
  const r = spawnSync(needBin(), args, { encoding: "utf8", input, maxBuffer: 512 * 1024 * 1024, timeout: timeoutS * 1000, env: { ...process.env, SHIPD_NO_UPDATE_CHECK: "1", NO_COLOR: "1" } });
  if (r.error) fail(`shipd ${args.slice(0, 2).join(" ")} could not run: ${r.error.message}`);
  if (r.status !== 0 && !allowFail) {
    const msg = ((r.stderr || "") + (r.stdout || "")).trim().split("\n").filter((l) => l.trim()).slice(-6).join("\n  ");
    const signIn = r.status === 2 && /not (signed|logged) in|sign in|log ?in\b|session (has )?expired|token (has )?expired|expired token|credentials?\b|unauthenticated|not authenticated|unauthorized/i.test(msg.replace(/--use-general-tokens/g, ""));
    const e = new WebError(signIn ? `the shipd CLI is not signed in (its token lasts 7 days): ${msg}\n  olympus.sh setup signs it in from the environment's SHIPD_TOKEN when the user has set one; otherwise \`shipd login\` is the user's to run - tell them. Nothing was done.` : `shipd ${args.slice(0, 2).join(" ")}: ${msg || "exit " + r.status}`);
    e.status = r.status; // 1 = the quest refused, 2 = usage or sign-in: in both nothing was started
    throw e;
  }
  return r;
}
function json(args, opts) {
  const r = run([...args, "--json"], opts);
  try {
    return JSON.parse(r.stdout);
  } catch {
    fail(`shipd ${args.slice(0, 2).join(" ")} --json did not print JSON: ${(r.stdout || r.stderr || "").trim().slice(0, 300)}`);
  }
}

// ---------------------------------------------------------------- straight to the quest (reads the CLI has no command for)
let __convex;
async function convex() {
  if (__convex) return __convex;
  const req = createRequire(join(pkgRoot(), "package.json"));
  const { ConvexHttpClient } = req("convex/browser");
  const { anyApi } = req("convex/server");
  let cred;
  try {
    cred = JSON.parse(readFileSync(join(SHIPD_HOME, "credentials.json"), "utf8"));
  } catch {
    fail("the shipd CLI is not signed in (no credentials file): `shipd login` is the user's to run - tell them. Nothing was done.");
  }
  // The token goes to the quest's own backend and nowhere else: https://<name>.convex.cloud or .site, in every
  // mode (no development exception here: this adapter has no use for one). The address comes from the CLI's own
  // cached config or from shipd.ai itself - never from an environment variable.
  let url = null;
  try {
    url = JSON.parse(readFileSync(join(SHIPD_HOME, "config-olympus.json"), "utf8")).convexUrl;
  } catch {}
  if (!url) {
    if (!/^https:\/\/([a-z0-9-]+\.)?shipd\.ai(\/|$)/.test(QUEST_URL)) fail(`refusing to ask ${QUEST_URL} for the backend address: only https://shipd.ai is asked`);
    const res = await fetch(`${QUEST_URL}/api/cli/config`);
    if (!res.ok) fail(`cannot read ${QUEST_URL}/api/cli/config (${res.status})`);
    url = (await res.json()).convexUrl;
  }
  if (!/^https:\/\/[a-z0-9-]+\.convex\.(cloud|site)\/?$/.test(String(url))) fail(`refusing to send the CLI token to ${String(url).slice(0, 120)}: it is only sent to https://<name>.convex.cloud or .site`);
  if (typeof cred?.token !== "string" || !cred.token) fail("the shipd CLI is not signed in (the credentials file holds no token): `shipd login` is the user's to run - tell them. Nothing was done.");
  const c = new ConvexHttpClient(url);
  c.setAuth(cred.token);
  return (__convex = { c, api: anyApi });
}
const fnRef = (api, name) => {
  const [mod, fn] = name.split(":");
  return mod.split("/").reduce((a, k) => a[k], api)[fn];
};
const explain = (e) => (typeof e?.data === "string" ? e.data : String(e?.message ?? e).split("\n")[0].replace(/^\[Request ID: [^\]]+\]\s*/, "").replace(/^Uncaught (?:ConvexError|Error): /, ""));
// cliVersion (7 Dec 2026, again 8 Dec; gVisor #13688): the quest refuses a call that does not carry the CLI's version with
// "Update the Shipd CLI to 0.4.3". The CLI itself (0.4.3, dist/author.js versioned()) adds `cliVersion` to every
// call; this file talks to the quest past the CLI, so it adds it the same way: the refused call is made once
// more with the installed CLI's own version (`shipd version`), and every later call of this process carries
// it. A refusal starts nothing, so the second call is safe. Any other refusal, or the same one again (the
// installed CLI is older than the quest wants), is the answer and is not retried.
let __cliVersion = null; // the installed CLI's version, once read; "" = not readable
let __sendCliVersion = false; // the quest asked for it in this process
const needsCliVersion = (e) => /Update the Shipd CLI/i.test(`${typeof e?.data === "string" ? e.data : ""}\n${String(e?.message ?? e)}`);
function installedCliVersion() {
  if (__cliVersion === null) {
    try {
      __cliVersion = (String(run(["version"], { allowFail: true, timeoutS: 30 }).stdout || "").match(/\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?/) || [""])[0];
    } catch {
      __cliVersion = "";
    }
  }
  return __cliVersion;
}
async function direct(kind, name, args) {
  const { c, api } = await convex();
  const call = (withVersion) => c[kind](fnRef(api, name), withVersion ? { ...(args || {}), cliVersion: __cliVersion } : args || {});
  try {
    if (__sendCliVersion) return await call(true);
    try {
      return await call(false);
    } catch (e0) {
      if (!needsCliVersion(e0) || !installedCliVersion()) throw e0;
      __sendCliVersion = true;
      return await call(true);
    }
  } catch (e) {
    const old = !needsCliVersion(e) ? ""
      : __sendCliVersion ? ` (sent cliVersion ${__cliVersion}, the installed shipd CLI's: the quest wants a newer CLI - tell the user; npm install -g @shipd-ai/cli updates it)`
      : __cliVersion === "" ? " (the installed shipd CLI's version could not be read with `shipd version`, so the call was not made again with it: olympus.sh setup checks the CLI; tell the user)"
      : "";
    const err = new WebError(`${name}: ${explain(e)}${old}`);
    err.data = e?.data;
    throw err;
  }
}

// ---------------------------------------------------------------- reads, in the shapes the drivers parse
const cache = new Map(); // one command asks several things of the same board: one CLI call serves them (3 s)
function cached(key, make) {
  const hit = cache.get(key);
  if (hit && Date.now() - hit.at < 3000) return hit.value;
  const value = make();
  cache.set(key, { at: Date.now(), value });
  return value;
}
const forget = () => cache.clear();
const rawChecks = (id) => cached("checks:" + id, () => json(["checks", "view", needId(id)]));
const rawImage = (id) => cached("image:" + id, () => json(["image", "status", needId(id)]));
const rawRuns = (id) => cached("runs:" + id, () => json(["runs", "list", needId(id)]));
const rawProblem = (id) => cached("problem:" + id, () => json(["problems", "view", needId(id)]));

// The new CLI gives the prechecks as the page shows them: one entry per stage, {id, name, status,
// stale, checks: [{id, description, status, message, details}]}, statuses in capitals, no times.
// The drivers read a list of stage records with stageId, lower-case statuses, check rows keyed
// `key` / `name`, and a time (to tell a new run from the last one). So: the same records under
// both spellings, and the time is the moment THIS machine last fired the prechecks (run-prechecks
// returns with its results) or 1 when it never did (1 = "not known": the readers print "?").
const firedPath = (id) => join(WEB_HOME, id, "prechecks-fired.json");
function firedAt(id) {
  try {
    return Number(JSON.parse(readFileSync(firedPath(id), "utf8")).at) || 1;
  } catch {
    return 1;
  }
}
const low = (v) => (typeof v === "string" ? v.toLowerCase() : v);
function stagesList(id, dict) {
  const t = firedAt(id);
  const d = dict && typeof dict === "object" && !Array.isArray(dict) ? dict : {};
  const keys = [...PRECHECK_STAGES.filter((k) => d[k]), ...Object.keys(d).filter((k) => !PRECHECK_STAGES.includes(k) && d[k] && typeof d[k] === "object")];
  return keys.map((k) => {
    const st = low(d[k].status);
    const busy = st === "pending" || st === "running" || st === "queued";
    return {
      stageId: d[k].id ?? k, stageName: d[k].name ?? k, status: st, stale: !!d[k].stale,
      checks: (d[k].checks ?? []).map((c) => ({ ...c, key: c.key ?? c.id, name: c.name ?? c.description ?? c.id, status: low(c.status) })),
      _creationTime: t, ...(busy ? {} : { completedAt: t }),
    };
  });
}

// `olympus checks view <ID> --json`
export function checksView(id) {
  const c = rawChecks(id), im = rawImage(id);
  return { prechecks: stagesList(id, c.prechecks), dynamicChecks: c.dynamicChecks, readiness: c.readiness, scopeGateState: c.scopeGate, imageStatus: im.image ?? null, buildJob: im.build ?? null, trialQa: c.trialQa ?? null, imageGate: im.gate ?? null, version: c.version };
}
// `olympus runs view <ID> --json`
export function runsView(id) {
  const c = rawChecks(id), p = rawProblem(id);
  return { runs: rawRuns(id), criteria: p.rolloutCriteria ?? null, falsePositiveCheck: c.trialQa ?? null, version: c.version };
}
// `olympus problems view <ID> --json`
export function problemView(id) {
  const p = rawProblem(id);
  const checks = p.checks || {};
  return { ...p, checks: { ...checks, stages: stagesList(id, checks.stages), dynamicChecks: checks.dynamicChecks, readiness: checks.readiness }, runs: { agentRuns: rawRuns(id), criteria: p.rolloutCriteria ?? null }, reviews: [] };
}
// the saved content, in full: { task: {title, language, ...}, files: {description, dockerfile, testPatch, solutionPatch, ...} }
const pulled = (id) => json(["problems", "pull", needId(id)]);

function whoami() {
  const r = run(["whoami", "--json"], { allowFail: true });
  let j = null;
  try {
    j = JSON.parse(r.stdout);
  } catch {}
  return { ok: r.status === 0 && !!j?.authenticated, info: j, text: ((r.stdout || "") + (r.stderr || "")).trim() };
}

// The author token lasts 7 days. A session says so while there is still time to replace it.
function expiryNote(expiresAt) {
  const t = typeof expiresAt === "number" ? expiresAt : Date.parse(expiresAt ?? "");
  if (!Number.isFinite(t)) return "";
  const h = (t - Date.now()) / 3600000;
  if (h <= 0) return "  WARNING: the CLI's token has EXPIRED. Tell the user: a new token goes into the environment's SHIPD_TOKEN (then `olympus.sh setup`), or they run `shipd login`.";
  if (h <= 48) return `  WARNING: the CLI's token expires in ${h < 2 ? Math.round(h * 60) + " min" : Math.round(h) + " h"} (${new Date(t).toISOString().slice(0, 16).replace("T", " ")} UTC). Tell the user NOW: a new token goes into the environment's SHIPD_TOKEN before then, or every platform step stops.`;
  return "";
}
const jwtExp = (tok) => {
  try {
    return Number(JSON.parse(Buffer.from(String(tok).split(".")[1], "base64url").toString("utf8")).exp) * 1000 || 0;
  } catch {
    return 0;
  }
};
// `setup` - the first command of every session: the CLI installed, signed in from the token the USER put in
// the environment (SHIPD_TOKEN), and the sign-in shown. The token is never printed and never asked for here.
function setup() {
  const done = [];
  let bin = cliBin();
  if (!bin) {
    if (process.env.SHIPD_CLI) fail(`${__binWhy}. Fix SHIPD_CLI, or unset it and run setup again. Nothing was done.`);
    if (TRUTHY(process.env.OLYMPUS_NO_INSTALL)) fail("the shipd CLI is not installed here, and OLYMPUS_NO_INSTALL=1 says not to install it: npm install -g @shipd-ai/cli");
    say("setup: the shipd CLI is not installed here - installing it (npm install -g @shipd-ai/cli) ...");
    const npm = spawnSync("npm", ["install", "-g", "@shipd-ai/cli"], { encoding: "utf8", timeout: 300000 });
    if (npm.error || npm.status !== 0) fail(`setup: \`npm install -g @shipd-ai/cli\` failed (${npm.error ? npm.error.message : ((npm.stderr || "") + (npm.stdout || "")).trim().split("\n").filter((l) => l.trim()).slice(-3).join(" | ").slice(0, 400)}). In a cloud environment the npm registry must be on the network allowlist, and the install belongs in the environment's setup script. Tell the user.`);
    const pre = spawnSync("npm", ["prefix", "-g"], { encoding: "utf8", timeout: 30000 });
    if (pre.status === 0 && pre.stdout.trim()) __npmBin = join(pre.stdout.trim(), "bin");
    __bin = undefined;
    bin = cliBin() ?? fail("setup: npm installed @shipd-ai/cli but no `shipd` from that package was found (npm's global bin directory is not where this looked). SHIPD_CLI=/path/to/shipd points at it.");
    done.push("installed the CLI");
  }
  let w = whoami();
  // the token the USER put in the environment: SHIPD_TOKEN, or one of the names an environment may already carry
  const TOKEN_VARS = ["SHIPD_TOKEN", "SHIPD_CLI_TOKEN", "SHIPD_AUTH_TOKEN", "OLYMPUS_TOKEN", "OLYMPUS_CLI_TOKEN"];
  const tokVar = TOKEN_VARS.find((k) => (process.env[k] ?? "").trim()) ?? "SHIPD_TOKEN";
  const envTok = (process.env[tokVar] ?? "").trim().replace(/^["']|["']$/g, "");
  // sign in from the environment when the CLI holds no valid sign-in - or holds an older token than the environment's
  let stored = "";
  try {
    stored = String(JSON.parse(readFileSync(join(SHIPD_HOME, "credentials.json"), "utf8")).token ?? "");
  } catch {}
  const newer = envTok && envTok !== stored && jwtExp(envTok) > Math.max(Date.now(), jwtExp(stored));
  if (!w.ok || newer) {
    if (!envTok) {
      console.log(`  NOT signed in to the shipd CLI (${bin}), and the environment carries no SHIPD_TOKEN (nor ${TOKEN_VARS.slice(1).join(", ")}).\n  This is the user's: the author token (from the site's CLI page; it lasts 7 days) goes where their environment keeps it - the token line of the cloud environment's setup script, or its variables as SHIPD_TOKEN - and every new session then signs itself in; or they run \`shipd login\` here. Platform steps wait for it; the browser is not a way round it.`);
      process.exit(1);
    }
    if (!/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(envTok)) fail(`setup: ${tokVar} is set but is not a token (three parts separated by dots; ${envTok.length} characters, ${envTok.split(".").length} part(s)) - a placeholder left in, or a value cut short? The user replaces it in the environment's variables. Nothing was done.`);
    if (jwtExp(envTok) && jwtExp(envTok) <= Date.now()) fail(`setup: the token in ${tokVar} expired on ${new Date(jwtExp(envTok)).toISOString().slice(0, 10)} (the author token lasts 7 days). The user puts a new one into the environment's variables. Nothing was done.`);
    // the token goes to the CLI's own login and nowhere else: to the npm package's program (its real path says so),
    // or to the program the user named in SHIPD_CLI - never to a `shipd` that was only taken for the CLI because it
    // answers `version`. The CLI's output is not shown (it names the user, never the token).
    if (!isCliPackagePath(bin) && !process.env.SHIPD_CLI) fail(`setup: the program found for the shipd CLI is ${bin}, which is not the npm package @shipd-ai/cli (its real path is not inside that package). The token in ${tokVar} is not handed to it. Install the CLI (npm install -g @shipd-ai/cli), or let the user name the right program in SHIPD_CLI. Nothing was done.`);
    const r = spawnSync(bin, ["login", "--token", envTok], { encoding: "utf8", timeout: 60000, env: { ...process.env, SHIPD_NO_UPDATE_CHECK: "1", NO_COLOR: "1" } });
    w = whoami();
    if (r.status !== 0 || !w.ok) fail(`setup: the CLI did not accept the token in ${tokVar} (exit ${r.status}; expired or not an author token?). The user replaces it in the environment's variables. Nothing else was done.`);
    done.push(newer && stored ? `signed in again from the newer token in ${tokVar}` : `signed in from ${tokVar}`);
  }
  const i = w.info;
  const v = run(["version"], { allowFail: true }).stdout.trim();
  console.log(`  Logged in as ${i.name ?? i.username ?? i.email ?? "?"}${i.username ? ` (@${i.username})` : ""} - shipd CLI ${v} (${bin}), ${i.edition ?? "?"} edition, token until ${i.expiresAt ? new Date(i.expiresAt).toISOString().slice(0, 10) : "?"}`);
  const left = expiryNote(i.expiresAt);
  if (left) console.log(left);
  console.log(`  setup: ${done.length ? done.join("; ") : "nothing to do - the CLI is installed and signed in"}`);
}

// ---------------------------------------------------------------- the push, verified by hash
function localText(path) {
  const bytes = readFileSync(path);
  const text = bytes.toString("utf8");
  const problems = [];
  if (!Buffer.from(text, "utf8").equals(bytes)) problems.push("is not valid UTF-8 (it would not come back byte-identical)");
  if (bytes.length === 0) problems.push("is empty");
  return { path, bytes: bytes.length, text, sha: sha(bytes), problems };
}
// files: {description, dockerfile, testPatch, solutionPatch} -> local paths to PUSH;
// verify: the same keys -> local paths only COMPARED (the frozen Dockerfile).
export function push(id, files, { verify = {} } = {}) {
  needId(id);
  dry("a push");
  const unlock = problemLock(id, "push refused");
  try {
    const local = {};
    for (const k of Object.keys(files)) if (k in verify) fail(`push: ${FIELDS[k] ?? k} is given both to push and to verify - one or the other`);
    for (const [k, p] of [...Object.entries(files), ...Object.entries(verify)]) {
      if (!FIELDS[k]) fail(`push: unknown field ${k}`);
      if (typeof p !== "string" || !existsSync(p)) fail(`push: ${p} does not exist`);
      local[k] = localText(p);
      if (k in files && k.endsWith("Patch") && local[k].text.includes("\r")) local[k].problems.push(`contains ${local[k].text.split("\r").length - 1} carriage return(s), which the grader drops, so the patch would not apply there and Verify Solution fails (pixi #6957). A file with CRLF lines in the repository: edit it without changing line endings and keep the change away from those lines`);
      const url = k === "description" && k in files ? local[k].text.match(/\bhttps?:\/\/[^\s)`"']+/) : null;
      if (url) local[k].problems.push(`holds the URL ${url[0]}, and the prechecks fail a prompt with one (no_urls_in_description). On pixi #3556 that came out after all seven quality checks had been paid for. Say it in words`);
      if (k in files && local[k].problems.length) fail(`push refused before anything was sent: ${p} ${local[k].problems.join("; ")}. Tell the user.`);
    }
    if (!Object.keys(files).length) fail("push: no fields to push");
    // what the last push through here left: an unverified one is not forgotten, and a stamp that is there but
    // cannot be read (cut off mid-write, or not JSON) counts as one
    const prev = existsSync(stampPath(id)) ? (readStamp(id) ?? { ok: false, bad: ["the stamp of the last push could not be read"] }) : null;
    const before = pulled(id).files || {};
    const early = Object.keys(verify).filter((k) => (before[k] ?? "") !== local[k].text);
    if (early.length) {
      writeStamp(id, { ok: false, bad: early.map((k) => `${FIELDS[k]} (not pushed) differs from ${local[k].path}`) });
      fail(`STOP - before anything was sent: ${early.map((k) => `the platform's ${FIELDS[k]} (${s16(before[k] ?? "")}) is not ${local[k].path} (${local[k].sha.slice(0, 16)}), and it is not being pushed`).join("; ")}. Nothing is fired on this problem until all four fields match. Tell the user; push that file too (the Dockerfile: --with-dockerfile) or restore the local copy.`);
    }
    const flag = { description: "--description-file", dockerfile: "--dockerfile-file", testPatch: "--test-patch-file", solutionPatch: "--solution-patch-file" };
    say(`shipd problems push ${id}: ${Object.keys(files).map((k) => `${FIELDS[k]} ${(before[k] ?? "") === local[k].text ? "unchanged" : `${(before[k] ?? "").length} -> ${local[k].text.length} chars`}`).join(", ")}`);
    // from here the saved content may change: "not verified" until the read-back says otherwise
    writeStamp(id, { ok: false, bad: ["a push started and has not been verified"] });
    let pushErr = null;
    try {
      run(["problems", "push", id, ...Object.keys(files).flatMap((k) => [flag[k], resolve(local[k].path)]), "--json"]);
    } catch (e) {
      pushErr = e; // the read-back below still says what the platform holds now
    }
    forget();
    let after;
    try {
      after = pulled(id);
    } catch (e) {
      fail(`STOP - ${pushErr ? `the push was refused or failed (${pushErr.message})` : "the push was sent"}, and the read-back failed too (${e instanceof WebError ? e.message : e?.message ?? e}): what the platform holds now is not known. Nothing is fired on ${id} until a push verifies. Tell the user.`);
    }
    const rows = [], bad = [];
    for (const k of Object.keys(FIELDS)) {
      const got = after.files?.[k] ?? "";
      const mode = k in files ? "pushed" : k in verify ? "compared" : "untouched";
      const ref = local[k] ? local[k].sha : sha(before[k] ?? "");
      const ok = sha(got) === ref;
      rows.push({ field: FIELDS[k], mode, local: ref.slice(0, 16), stored: s16(got), bytes: `${local[k] ? local[k].bytes : Buffer.byteLength(before[k] ?? "")}/${Buffer.byteLength(got)}`, ok });
      if (!ok) bad.push(`${FIELDS[k]} (${mode})`);
    }
    const against = rows.filter((r) => r.mode !== "untouched").length;
    // a field this push did not compare with a local file proves nothing about itself: after a push that did
    // not verify, only a push that compares all four clears the block
    const carried = !!prev && prev.ok !== true && against < 4 && bad.length === 0 && !pushErr;
    writeStamp(id, { ok: bad.length === 0 && !pushErr && !carried, bad: bad.length ? bad : pushErr ? ["the push command failed"] : carried ? [`an earlier push did not verify (${(prev.bad || ["no verified result"]).join(", ")}), and this one compared only ${against} of the 4 fields with local files`] : [], rows });
    console.log("--- round trip: the reference vs what `shipd problems pull` reads back (sha256) ---");
    console.log(["FIELD".padEnd(15), "HOW".padEnd(10), "REFERENCE".padEnd(17), "PLATFORM".padEnd(17), "BYTES ref/platform".padEnd(20), "MATCH"].join(" "));
    for (const r of rows) console.log([r.field.padEnd(15), r.mode.padEnd(10), r.local.padEnd(17), r.stored.padEnd(17), r.bytes.padEnd(20), r.ok ? "yes" : "*** NO ***"].join(" "));
    console.log("(pushed, compared: the reference is the local file. untouched: the platform's copy before this push.)");
    if (pushErr) fail(`STOP - the push was refused or failed: ${pushErr.message}\n  The table above is what the platform holds now. Nothing is fired on ${id} until a push verifies. Tell the user.`);
    if (bad.length) fail(`STOP - the round trip is NOT byte-identical: ${bad.join(", ")}. Nothing is fired on this problem until a push verifies. Tell the user exactly this table.`);
    if (carried) fail(`STOP - this push verified the ${against} field(s) it compared, but an earlier push to ${id} did not verify (${(prev.bad || ["no verified result"]).join(", ")}), and a field that is not compared with a local file proves nothing about itself. Nothing is fired until ONE push compares all four: give every field to push or to --verify-* (olympus.sh push ${id} does).`);
    console.log(`all 4 fields byte-identical on the read-back (${against} against local files, ${4 - against} unchanged from before the push) - the stamp is written (${stampPath(id)})`);
    if (against < 4) console.log(`note: ${4 - against} field(s) were not compared with a local file. The rule is all four: give each one to push or to --verify-*.`);
    return { ok: true, rows };
  } finally {
    unlock();
  }
}

// ---------------------------------------------------------------- triggers: the CLI's own commands
// One trigger or push at a time on a problem, and none after a push that did not verify. A trigger
// leaves the same three lines of evidence the website path printed: the balance before and the
// price expected, the command the CLI ran, the balance after and what was spent.
async function balanceNow() {
  try {
    const b = await direct("query", "contributorTokens:getBalance", {});
    return typeof b?.balance === "number" ? b.balance : null;
  } catch {
    return null; // the CLI has no balance command; when the quest does not hand it over the trigger still runs, and says so
  }
}
const r2 = (n) => Math.round(n * 100) / 100;
async function fire(id, args, { label = args.slice(0, 2).join(" "), expect = null, timeoutS = 900, call = null, general: generalOpt = false, before = null } = {}) {
  needId(id);
  dry(`a trigger (${label})`);
  const unlock = problemLock(id, `refused (${label})`);
  try {
    stampGate(id);
    forget();
    // while the platform verifies a submission nothing is fired on the problem: a job started now spends for a
    // version that is about to be locked, and the gate says "fire nothing". The read must succeed.
    let sv = null;
    try {
      sv = rawProblem(id)?.submitVerification ?? null;
    } catch (e) {
      fail(`cli ${label}: NOT started - the problem could not be read (${String(e?.message ?? e).split("\n")[0].slice(0, 200)}), so it is not known whether a submission is being verified. Nothing was sent. olympus.sh auth, then again.`);
    }
    if (sv && sv.status === "verifying" && !TRUTHY(process.env.OLYMPUS_FIRE_WHILE_VERIFYING))
      fail(`cli ${label}: NOT started - the platform is verifying the submission of ${id}${sv.progressStep ? ` (${sv.progressStep})` : ""}: it submits by itself when that passes, and nothing is fired meanwhile. Nothing was sent. olympus.sh gate ${id} says when it is over; OLYMPUS_FIRE_WHILE_VERIFYING=1 is the user's word only.`);
    forget();
    if (["prechecks", "scopegate", "build", "trialqa"].includes(label)) {
      const checks = label === "build" ? { imageStatus: rawImage(id).image, buildJob: rawImage(id).build } : rawChecks(id);
      const board = label === "prechecks" ? { ...checks, prechecks: stagesList(id, checks.prechecks), scopeGateState: checks.scopeGate } :
        label === "scopegate" ? { scopeGateState: checks.scopeGate, dynamicChecks: checks.dynamicChecks } : checks;
      const hold = intakeHold(label, board, checks.trialQa);
      if (hold) fail(`refused: ${hold} Nothing was started.`);
    }
    const general = !!generalOpt || args.includes("--use-general-tokens");
    const cmd = call ? label : `shipd ${args.map((x) => (/^[A-Za-z0-9_\/.:,=@%+-]+$/.test(String(x)) ? x : JSON.stringify(String(x)))).join(" ")}`;
    const b0 = await balanceNow();
    say(`cli ${label}: pre-read  balance ${b0 ?? "not readable"}  expected cost ${expect ?? "the quest's own"}${general ? "  (general tokens asked for: the balance read is the revision balance)" : ""}`);
    let out, err = null;
    if (before) before();   // every refusal that sends nothing is behind us: from here the quest may take the job
    try {
      out = call ? await call() : json(args, { timeoutS });
    } catch (e) {
      err = e;
    }
    forget();
    const b1 = await balanceNow();
    const spent = b0 != null && b1 != null ? r2(b0 - b1) : null;
    if (err) {
      const msg = err instanceof WebError ? err.message : String(err?.message ?? err);
      // Exit 2 = the CLI stopped before the quest was asked (usage, sign-in). Exit 1 is EVERY other failure the
      // CLI caught - the quest's own refusal, and equally a call cut off after the quest took the job - so it is
      // a refusal only on evidence: the quest's own words (not a transport error), and a balance read before and
      // after that did not move. Anything short of that is not known, and is never called "not started".
      const transport = /fetch failed|ECONN|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|EPIPE|socket hang up|network|timed? ?out|aborted|terminated|Server Error|Internal|Bad Gateway|Service Unavailable|Gateway Time-?out|Too Many Requests|<html|<!doctype|\b(?:429|50[0-9])\b|could not run/i.test(msg);
      const refusal = err.status === 1 || err.refused === true;
      // an unchanged balance is evidence only for a job that costs something: a free one (Trial QA's second run)
      // leaves the balance where it was whether or not the quest took it
      const evidence = !transport && b0 != null && b1 != null && spent === 0 && !general && typeof expect === "number" && expect > 0;
      if (err.status === 2 || (refusal && evidence)) {
        const e = new WebError(`cli ${label}: NOT started - ${msg}${err.status === 2 ? "" : `  (the quest's own refusal; balance unchanged: ${b1})`}`);
        e.status = err.status;
        throw e;
      }
      const why = spent ? `the account's balance moved ${b0} -> ${b1} meanwhile (this trigger, or another session spending from the same account)`
        : b0 == null || b1 == null ? "the balance could not be read, so there is no evidence either way"
        : general ? "general tokens were asked for, and the balance read is the other pool"
        : !(typeof expect === "number" && expect > 0) ? "this job has no price known here (or costs nothing), so an unchanged balance says nothing"
        : transport ? "the call failed on the way, which looks the same whether or not the quest had already taken it"
        : "the command ended without an answer";
      throw new WebError(`cli ${label}: UNKNOWN - \`${cmd}\` did not return a clean answer, and ${why}: ${msg}\n  Treat it as fired: do NOT fire it again. olympus.sh status ${id} says whether it started; then the balance, then tell the user.`);
    }
    const summ = out && typeof out === "object" ? ` (${JSON.stringify(out).slice(0, 140)}${JSON.stringify(out).length > 140 ? "…" : ""})` : "";
    say(`cli ${label}: ran \`${cmd}\` -> the quest accepted it${summ}`);
    say(`cli ${label}: STARTED - post-read  (balance ${b0 ?? "?"} -> ${b1 ?? "?"}, spent ${spent ?? "?"}${expect != null && spent != null && !general && Math.abs(spent - expect) > 0.001 ? `; the expected price was ${expect} - say both numbers in the report (the balance is the account's: another session spending, or a drip, moves it too)` : ""})`);
    return out;
  } finally {
    unlock();
  }
}
function mixOf(configs) {
  const rows = new Map();
  for (const c of configs || []) {
    const s = CODENAME[c.taskAgentType] ?? fail(`unknown solver ${c.taskAgentType}`), e = CODENAME[c.evalAgentType] ?? fail(`unknown evaluator ${c.evalAgentType}`);
    rows.set(`${s}/${e}`, (rows.get(`${s}/${e}`) || 0) + 1);
  }
  if (!rows.size) fail("a batch needs at least one run");
  const solvers = [...rows.keys()].map((k) => k.split("/")[0]);
  if (new Set(solvers).size !== solvers.length) fail("the CLI's mix takes one row per solver: one evaluator per solver in a batch");
  return [...rows.entries()].map(([k, n]) => `${k.split("/")[0]}:${n}/${k.split("/")[1]}`).join(",");
}

// ---------------------------------------------------------------- prechecks.mjs's client
const refName = (r) => (typeof r === "string" ? r : r?.__oly ?? fail("not a function reference"));
function apiProxy(path = []) {
  return new Proxy(function () {}, {
    get: (_, k) => (k === "__oly" ? (path.length < 2 ? undefined : path.slice(0, -1).join("/") + ":" + path[path.length - 1]) : typeof k === "symbol" ? undefined : apiProxy([...path, String(k)])),
  });
}
export function cliClient({ checkMode } = {}) {
  let problemId = null, versionId = null;
  const need = (payload) => {
    if (!problemId) fail("the CLI client has no problem id yet (problems.getWithLatestVersion was not read first)");
    if (payload && payload.versionId && versionId && payload.versionId !== versionId) fail("the CLI client was handed a version id that is not the one it read for this problem: refused");
    return problemId;
  };
  const tokens = (payload) => (payload.useGeneralTokens ? ["--use-general-tokens"] : []);
  const c = {
    query: async (ref, args = {}) => {
      const name = refName(ref);
      switch (name) {
        case "problems:getWithLatestVersion": {
          const p = rawProblem(args.problemId);
          problemId = args.problemId;
          versionId = p?.latestVersion?._id ?? null;
          return p;
        }
        case "stages:getByVersion": return stagesList(need(args), rawChecks(need(args)).prechecks);
        case "stages:getValidationResults": return rawChecks(need(args)).prechecks;
        case "runDynamicChecks:getDynamicChecks": return rawChecks(need(args)).dynamicChecks;
        case "submissionReadiness:getSubmissionReadiness": return rawChecks(args.problemId ?? need(args)).readiness;
        case "scopeGate:getScopeGate": return rawChecks(need(args)).scopeGate;
        case "fpReview:getFpCheckForVersion": return rawChecks(need(args)).trialQa ?? null;
        case "dockerImage:getImageStatus": return rawImage(need(args)).image ?? null;
        case "dockerImage:getLatestBuildJobForVersion": return rawImage(need(args)).build ?? null;
        case "runAgentRuns:getAgentRuns": return rawRuns(need(args));
        case "runAgentRuns:getAgentRunCriteria": return rawProblem(need(args)).rolloutCriteria ?? null;
        case "problems:listByUser": return json(["problems", "list", "--limit", "500", ...(args.status ? ["--status", String(args.status)] : [])]);
        case "problems:listVersions": return json(["problems", "versions", args.problemId ?? need(args)]);
        default:
          // no CLI command for it (the balance, the re-eval offer, the quest's prices): the quest itself, with the CLI's token
          return direct("query", name, args);
      }
    },
    mutation: async (ref) => fail(`refused: ${refName(ref)} is a direct backend write. Writes go through the shipd CLI's own commands (push, create, submit).`),
    action: async (ref, payload = {}) => {
      const name = refName(ref);
      switch (name) {
        case "contributorTokens:runAllChecksWithToken": {
          if (payload.problemId && problemId && payload.problemId !== problemId) fail("the CLI client was handed another problem's id: refused");
          const id = need(payload);
          dry("a trigger (prechecks)");
          // `run-prechecks` returns only when the run is over (minutes). A command cut off meanwhile leaves no
          // answer and a run that may still be going: the mark is written BEFORE the call, and a pending mark
          // refuses a second run until it is plainly over (20 minutes) or the user says so.
          const mark = firedPath(id);
          let was = null;
          try {
            was = JSON.parse(readFileSync(mark, "utf8"));
          } catch {}
          if (was?.pending && Date.now() - Number(was.at) < 20 * 60 * 1000 && !TRUTHY(process.env.OLYMPUS_PRECHECKS_AGAIN))
            fail(`cli prechecks: NOT started - a precheck run was fired from here ${Math.max(0, Math.round((Date.now() - Number(was.at)) / 60000))} min ago and its answer was never recorded (the command was cut off, or its outcome was not known). It may still be running, and a second run is paid again. olympus.sh prechecks ${id} and olympus.sh status ${id} first; OLYMPUS_PRECHECKS_AGAIN=1 fires another on the user's word.`);
          let out, armed = false;
          try {
            // the mark is written by fire() at the last moment before the CLI is called: a refusal that sends nothing
            // (the lock, a push that did not verify, a submission being verified) leaves the mark as it was
            out = await fire(id, ["checks", "run-prechecks", id, ...tokens(payload)], { label: "prechecks", expect: PRICES.prechecks, before: () => {
              mkdirSync(dirname(mark), { recursive: true });
              writeFileSync(mark, JSON.stringify({ at: Date.now(), pending: true }));
              armed = true;
            } }); // returns with the results
          } catch (e) {
            // not started: the old mark stands (nothing ran). Not known: the pending mark stays, with its time.
            if (armed && e instanceof WebError && /: NOT started - /.test(e.message)) {
              if (was) writeFileSync(mark, JSON.stringify(was));
              else rmSync(mark, { force: true });
            }
            throw e;
          }
          writeFileSync(mark, JSON.stringify({ at: Date.now(), pending: false }));
          forget();
          return out;
        }
        case "scopeGate:triggerScopeGate": return fire(need(payload), ["checks", "run-scope-gate", need(payload), ...tokens(payload)], { label: "scopegate", expect: PRICES.scopegate });
        case "dockerImage:buildVersionImage": return fire(need(payload), ["image", "build", need(payload)], { label: "build", expect: PRICES.build });
        case "fpReview:requestFpCheck": {
          const id = need(payload);
          const cost = rawChecks(id).trialQa?.tokenCost;
          return fire(id, ["checks", "run-trial-qa", id, ...tokens(payload)], { label: "trialqa", expect: typeof cost === "number" ? cost : null });
        }
        case "runDynamicChecks:triggerDynamicCheck": {
          if (!CHECK_KEYS.includes(payload.checkKey)) fail(`unknown check key ${payload.checkKey} (keys: ${CHECK_KEYS.join(" ")})`);
          const id = need(payload);
          return fire(id, ["checks", "run-check", id, "--check", payload.checkKey, ...tokens(payload)], {
            label: `check ${payload.checkKey}`, expect: PRICES[payload.checkKey] ?? null,
            before: () => {
              assertCheckEligible(id, payload.checkKey, checksView(id), checkMode);
              const revision = process.env.OLYMPUS_QC_REVISION;
              if (revision && json(["problems", "view", id]).latestVersion?.specHash !== revision)
                fail("QC sequence revision changed before dispatch. Nothing was sent.");
            },
          });
        }
        case "runAgentRuns:triggerRuns":
          return fire(need(payload), ["runs", "start", need(payload), "--mix", mixOf(payload.configs), ...(payload.hinted ? ["--hinted"] : []), ...(payload.batchName ? ["--batch-name", String(payload.batchName)] : []), ...tokens(payload)],
            { label: `rollouts ${mixOf(payload.configs)}`, expect: (payload.configs || []).reduce((a, c) => a + (PRICES[c.taskAgentType] ?? NaN), 0) || null });
        case "reEvalRuns:triggerReEvalRuns": {
          // the CLI has no re-eval command; the quest decides whether its token may fire one
          const id = need(payload);
          // the offer's own price: with it, an unchanged balance after a refusal is evidence that nothing ran
          let cost = null;
          try {
            const offer = await direct("query", "reEvalRuns:getReEvalOffer", { versionId: payload.versionId });
            if (typeof offer?.tokenCost === "number") cost = offer.tokenCost;
          } catch {}
          try {
            return await fire(id, [], { label: "reeval", expect: cost, general: !!payload.useGeneralTokens, call: () => direct("action", name, payload).catch((e) => {
              // a refusal is an error the quest itself raised with its reason (an application error carries data);
              // a bare "Server Error" or a call that died on the way is not one
              e.refused = e.data !== undefined;
              throw e;
            }) });
          } catch (e) {
            if (!(e instanceof WebError)) throw e;
            if (/: NOT started - /.test(e.message)) fail(`${e.message}\n  The shipd CLI has no re-eval command, and the quest did not take the request from its token (the balance did not move). A re-eval is the page's Re-eval button (the user's click), or the browser fallback when the user says so (olympus.sh source web).`);
            if (/: UNKNOWN - /.test(e.message)) fail(`${e.message}\n  The shipd CLI has no re-eval command: this was asked of the quest directly, and its answer is not one that says whether it ran. olympus.sh rollouts ${id} shows a reeval-* batch if it did. If none appears, the quest does not take a re-eval from the CLI's token: it is the page's Re-eval button (the user's click), or the browser fallback when the user says so.`);
            throw e;
          }
        }
        default: fail(`refused: no shipd command is mapped to ${name} (references/shipd-cli.md lists what is)`);
      }
    },
  };
  return { c, api: apiProxy() };
}

// ---------------------------------------------------------------- artifacts
export function runArtifact(id, sel, key) {
  const file = RUN_FILES[key] ?? fail(`runs artifact: unknown key ${key} (keys: ${Object.keys(RUN_FILES).join(" ")})`);
  if (typeof sel !== "string" || !sel) fail("runs artifact: which run? (its id, an id prefix, or its label)");
  const runs = rawRuns(id);
  const rid = (r) => String(r.id ?? r._id);
  const hits = runs.filter((r) => rid(r) === sel || r.label === sel);
  const pre = hits.length ? hits : runs.filter((r) => rid(r).startsWith(sel));
  if (pre.length !== 1) fail(`runs artifact: "${sel}" matches ${pre.length} run(s) on this version`);
  const run1 = rid(pre[0]);
  const dir = mkdtempSync(join(tmpdir(), "shipd-run-"));
  try {
    const r = run(["runs", "download", needId(id), "--run", run1, "--artifact", key, "-d", dir, "--json"], { allowFail: true });
    const p = join(dir, run1, file);
    if (!existsSync(p)) {
      let why = "";
      try {
        const j = JSON.parse(r.stdout);
        const sk = [...(Array.isArray(j?.skipped) ? j.skipped : []), ...(Array.isArray(j?.failed) ? j.failed : [])];
        why = sk.map((x) => (typeof x === "string" ? x : `${x.artifact ?? x.key ?? ""} ${x.reason ?? x.error ?? x.message ?? ""}`.trim())).filter(Boolean).join("; ");
      } catch {}
      if (!why) why = ((r.stderr || "") + (r.stdout || "")).split("\n").filter((l) => /[A-Za-z]{3}/.test(l)).slice(-3).join(" | ").trim();
      fail(`runs artifact: "${key}" was not handed over for run ${run1}: ${why.slice(0, 400) || "the CLI wrote no such file"}`);
    }
    return readFileSync(p, "utf8");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
// a check's own logs: the CLI has no command, the quest hands them to its token
export async function checkArtifact(id, check, key) {
  if (!CHECK_KEYS.includes(check) && check !== "verifyBuild") fail(`checks artifact: unknown check ${check} (keys: ${CHECK_KEYS.join(" ")})`);
  const dc = rawChecks(id).dynamicChecks || {};
  if (key === "p2pTests" || key === "f2pTests" || key === "flakyTests") {
    const out = dc[check]?.output ?? {};
    const v = key === "p2pTests" ? out.passToPassTests : key === "f2pTests" ? out.failToPassTests : out.flakyTests;
    return (Array.isArray(v) ? v.join("\n") : JSON.stringify(v ?? null, null, 2)) + "\n";
  }
  const jobId = dc[check]?.jobId ?? fail(`checks artifact: ${check} has no job on this version yet (it has not run)`);
  const versionId = rawProblem(id).latestVersion?._id;
  const url = await direct("action", "artifactProxy:fetchArtifact", { jobId, artifactKey: key, versionId });
  if (!url) fail(`checks artifact: the quest has no "${key}" for ${check} (keys seen on the page: buildLog testLog testShBaseLog testShNewLog)`);
  if (!/^https:\/\/[a-z0-9-]+\.convex\.(cloud|site)\//.test(String(url)) && !/^data:text\//.test(String(url))) fail(`checks artifact: the address handed over for "${key}" is not on the quest's backend (${String(url).slice(0, 80)}): not fetched`);
  const res = await fetch(url);
  if (!res.ok) fail(`checks artifact: fetching "${key}" answered ${res.status}`);
  const t = await res.text();
  return t.endsWith("\n") ? t : t + "\n";
}

// ---------------------------------------------------------------- the command line (the old CLI's words)
const STR_FLAGS = new Set(["out", "key", "status", "limit", "description-file", "dockerfile", "test-patch", "solution-patch", "verify-description-file", "verify-dockerfile", "verify-test-patch", "verify-solution-patch", "title", "description", "repo", "commit", "language", "category", "difficulty", "estimated-loc", "github-issue-url", "hint-file", "solution-approach-file"]);
const BOOL_FLAGS = new Set(["json", "force", "now"]);
const EDIT_FLAGS = ["json", "now", "description-file", "dockerfile", "test-patch", "solution-patch", "verify-description-file", "verify-dockerfile", "verify-test-patch", "verify-solution-patch", "hint-file", "solution-approach-file", "title", "repo", "commit", "language", "category", "difficulty", "github-issue-url"];
const FLAGS = {
  "setup": [], "auth status": [], "checks view": ["json"], "runs view": ["json"], "problems view": ["json"],
  "problems mine": ["json", "status", "limit"], "problems download": ["json", "out", "force"], "problems edit": EDIT_FLAGS,
  "problems create": ["json", "title", "description", "repo", "commit", "language", "category", "difficulty", "estimated-loc", "github-issue-url"],
  "problems submit": ["json"], "problems version": ["json"], "runs artifact": ["json", "key"], "checks artifact": ["json", "key"],
};
function parse(argv) {
  const o = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith("-")) { o._.push(a); continue; }
    if (!a.startsWith("--")) fail(`unknown option ${a} (options are spelled --name; nothing was done)`);
    const eq = a.indexOf("=");
    const name = a.slice(2, eq > 0 ? eq : undefined);
    if (name in o) fail(`--${name} is given twice; nothing was done (which of the two was meant is not guessed at)`);
    if (BOOL_FLAGS.has(name)) {
      if (eq > 0) fail(`--${name} takes no value (got "${a}"); nothing was done`);
      o[name] = true;
    } else if (STR_FLAGS.has(name)) {
      const v = eq > 0 ? a.slice(eq + 1) : argv[++i];
      if (v === undefined || v === "" || (eq <= 0 && v.startsWith("--"))) fail(`--${name} needs a value; nothing was done`);
      o[name] = v;
    } else fail(`unknown option --${name}; nothing was done${/^dry/.test(name) ? " (this command has no dry run - it would have run for real)" : ""}`);
  }
  return o;
}
const out = (v) => console.log(JSON.stringify(v, null, 2));

async function main(argv) {
  const a = parse(argv);
  const [g, s, x, y] = a._;
  const cmd = `${g ?? ""} ${s ?? ""}`.trim();
  if (FLAGS[cmd]) for (const k of Object.keys(a)) if (k !== "_" && !FLAGS[cmd].includes(k)) fail(`--${k} is not an option of "${cmd}"; nothing was done`);
  // every argument is accounted for: a file name left over from a mistyped option is never dropped in silence
  const ARITY = { "auth status": 2, "checks view": 3, "runs view": 3, "problems view": 3, "problems mine": 2, "problems download": 3, "problems edit": 3, "problems create": 2, "problems submit": 3, "problems version": 4, "runs artifact": 4, "checks artifact": 4 };
  if (ARITY[cmd] !== undefined && a._.length > ARITY[cmd]) fail(`"${cmd}" got ${a._.length - ARITY[cmd]} argument(s) it does not take (${a._.slice(ARITY[cmd]).join(" ")}): a file goes with its option (--description-file F --test-patch F --solution-patch F --dockerfile F). Nothing was done.`);
  switch (cmd) {
    case "setup":
      if (a._.length > 1) fail("setup takes no arguments; nothing was done");
      return setup();
    case "auth status": {
      const bin = needBin();
      const w = whoami();
      if (!w.ok) {
        const why = w.info && w.info.authenticated === false ? (w.info.reason ?? w.info.message ?? "it holds no valid sign-in (never signed in, or the 7-day token expired)") : (w.text.split("\n").filter((l) => /[A-Za-z]{3}/.test(l)).pop() ?? "it gave no answer");
        console.log(`  NOT signed in to the shipd CLI (${bin}): ${String(why).trim().slice(0, 300)}\n  olympus.sh setup signs it in from the environment's SHIPD_TOKEN when the user has set one; otherwise \`shipd login\` is the user's to run (the author token lasts 7 days).`);
        process.exit(1);
      }
      const i = w.info;
      const left = expiryNote(i.expiresAt);
      if (left) console.log(left);
      const v = run(["version"], { allowFail: true }).stdout.trim();
      return console.log(`  Logged in as ${i.name ?? i.username ?? i.email ?? "?"}${i.username ? ` (@${i.username})` : ""} - shipd CLI ${v} (${bin}), ${i.edition ?? "?"} edition, token until ${i.expiresAt ? new Date(i.expiresAt).toISOString().slice(0, 10) : "?"}`);
    }
    case "checks view": return out(checksView(x));
    case "runs view": return out(runsView(x));
    case "problems view": return out(problemView(x));
    case "problems mine": {
      const list = json(["problems", "list", "--limit", String(Number(a.limit) || 50), ...(a.status ? ["--status", a.status] : [])]);
      return out(list);
    }
    case "problems download": {
      const p = pulled(x);
      const dir = resolve(a.out ?? `olympus-${x}`);
      if (existsSync(dir) && readdirSync(dir).length && !a.force) fail(`${dir} is not empty (use --force)`);
      mkdirSync(dir, { recursive: true });
      const f = p.files || {};
      writeFileSync(join(dir, "task.md"), f.description ?? "");
      for (const [name, k] of [["Dockerfile", "dockerfile"], ["test.patch", "testPatch"], ["solution.patch", "solutionPatch"], ["hint.md", "hintText"], ["solution-approach.md", "solutionApproach"]]) if (f[k]) writeFileSync(join(dir, name), f[k]);
      writeFileSync(join(dir, "metadata.json"), JSON.stringify({ problemId: x, ...p.task, source: "shipd-cli" }, null, 2) + "\n");
      return a.json ? out({ problemId: x, directory: dir }) : console.log(`  Downloaded ${x} to ${dir}`);
    }
    case "problems edit": {
      const files = {}, verify = {};
      for (const [flag, k] of [["description-file", "description"], ["dockerfile", "dockerfile"], ["test-patch", "testPatch"], ["solution-patch", "solutionPatch"]]) {
        if (a[flag] !== undefined) files[k] = a[flag];
        if (a["verify-" + flag] !== undefined) verify[k] = a["verify-" + flag];
      }
      const other = ["title", "repo", "commit", "language", "category", "difficulty", "hint-file", "solution-approach-file", "github-issue-url"].filter((k) => a[k] !== undefined);
      if (other.length) fail(`problems edit here pushes the four content files (--description-file --dockerfile --test-patch --solution-patch); for ${other.map((k) => "--" + k).join(" ")} use the CLI itself: shipd problems push <ID> --help`);
      if (!Object.keys(files).length) fail("problems edit: no fields to update");
      push(x, files, { verify });
      return;
    }
    case "problems create": {
      dry("problems create");
      // a draft cannot be deleted: one with this title already there is the draft to use, not a reason for a second
      if (a.title !== undefined && !TRUTHY(process.env.OLYMPUS_CREATE_AGAIN)) {
        const mine = json(["problems", "list", "--limit", "200"]);
        const norm = (t) => String(t ?? "").trim().replace(/\s+/g, " ").toLowerCase();
        const dup = (Array.isArray(mine) ? mine : []).filter((p) => norm(p.title) === norm(a.title) && !/accepted|rejected|archived/i.test(String(p.status ?? "")));
        if (dup.length) fail(`problems create refused: ${dup.length} problem(s) of yours already carry this title (${dup.map((p) => `${p._id ?? p.id} ${p.status ?? ""}`.trim()).join(", ")}). A draft cannot be deleted, so the existing one is the draft to use: push to it. (OLYMPUS_CREATE_AGAIN=1 creates another on the user's word.) Nothing was created.`);
      }
      const args = ["problems", "create"];
      for (const [flag, to] of [["title", "--title"], ["repo", "--repo"], ["commit", "--commit"], ["language", "--language"], ["category", "--category"], ["difficulty", "--difficulty"], ["estimated-loc", "--estimated-loc"], ["github-issue-url", "--issue"]]) if (a[flag] !== undefined) args.push(to, a[flag]);
      let tmp = null;
      if (a.description !== undefined) {
        tmp = mkdtempSync(join(tmpdir(), "shipd-desc-"));
        writeFileSync(join(tmp, "description.md"), a.description);
        args.push("--description-file", join(tmp, "description.md"));
      }
      try {
        const r = json(args);
        const id = r.problemId ?? r.id ?? r._id ?? fail(`problems create printed no id: ${JSON.stringify(r).slice(0, 200)}`);
        if (a.json) out({ ...r, problemId: id, notes: [], info: [] });
        else console.log(`\n  Created challenge draft ${id}`);
      } finally {
        if (tmp) rmSync(tmp, { recursive: true, force: true });
      }
      return;
    }
    case "problems submit": {
      // the one irreversible step: olympus.sh submit runs its gates and takes the user's own word, then calls this
      dry("problems submit");
      {
        // olympus.sh submit leaves a one-time word after its gates and the user's own sentence; it is used up here
        const okPath = join(WEB_HOME, needId(x), "submit-ok");
        let word = "", age = Infinity;
        try {
          word = readFileSync(okPath, "utf8").trim();
          age = Date.now() - statSync(okPath).mtimeMs;
        } catch {}
        rmSync(okPath, { force: true });
        if (!word || word !== (process.env.OLYMPUS_SUBMIT_OK ?? "") || age > 120000) fail(`refused: submit goes through \`olympus.sh submit ${x}\` only - its gates (Trial QA passed, canSubmit, nothing in flight) and then the user's own word. Nothing was submitted.`);
      }
      const r = run(["problems", "submit", needId(x), "--yes", "--json"], { timeoutS: 600 });
      return void process.stdout.write(r.stdout);
    }
    case "problems version":
      if (x === "list") return out(json(["problems", "versions", needId(y)]));
      fail("the shipd CLI has no command for a new version: create it on the page (the Versions panel) - tell the user why one is needed. Nothing was done.");
    case "runs artifact": {
      if (!a.key) fail("runs artifact: --key is required");
      const t = runArtifact(x, y, a.key);
      return void process.stdout.write(t.endsWith("\n") ? t : t + "\n");
    }
    case "checks artifact":
      if (!a.key) fail("checks artifact: --key is required");
      return void process.stdout.write(await checkArtifact(needId(x), y, a.key));
    default:
      fail(
        `shipd-cli.mjs: unknown command "${a._.join(" ")}"\n  reads:   checks view <ID> --json | runs view <ID> --json | problems view <ID> --json | problems mine --json | problems download <ID> --out DIR --force\n           runs artifact <ID> <run> --key K | checks artifact <ID> <check> --key K | problems version list <ID> | auth status\n  writes:  problems edit <ID> --description-file F --test-patch F --solution-patch F [--dockerfile F | --verify-dockerfile F]\n           problems create --title T --repo URL --commit SHA --language L --category C --difficulty D --estimated-loc N --json\n           problems submit <ID>   (olympus.sh submit takes the user's word first)\n  triggers go through olympus.sh (prechecks-run, scopegate-run, build-run, run-one, run-phase, rollouts-run, trialqa-run), which call the CLI's own commands.`,
      );
  }
}

// run as a program (through any link or path spelling), not imported
const __isMain = (() => {
  try {
    return !!process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
})();
if (__isMain) {
  main(process.argv.slice(2)).catch((e) => {
    console.error(`error: ${e instanceof WebError ? e.message : e?.stack ?? e}`);
    process.exit(e instanceof WebError ? 1 : 2);
  });
}
