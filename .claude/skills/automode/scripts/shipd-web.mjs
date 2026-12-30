#!/usr/bin/env node
// shipd-web.mjs - the WEBSITE data source for the Olympus drivers: the FALLBACK since 2026-11-21.
//
// From 2026-11-18 to 2026-11-21 the old `olympus` CLI was dead (NoAuthProvider) and this file was
// the only way to the platform. On 2026-11-21 the platform shipped a new CLI (@shipd-ai/cli, also
// called `shipd`) and the user's rule became: the CLI, mainly and by default; the browser only as
// a fallback, when they say so (scripts/shipd-cli.mjs is the CLI source; source() below decides).
// The browser is driven by the cloud environment's helper, /opt/shipd/shipd - NOT the CLI of the
// same name: a headless Chromium signed in from SHIPD_SESSION.
//
//   shipd start                      "SIGNED IN as <user>" | "NOT SIGNED IN"
//   shipd js [timeout_s] <<'JS'      async JS with `page`, `ctx`, `require`; prints OK + the
//   ...                              return value, or ERR + the stack; one persistent page
//
// This file is three things:
//   1. a drop-in for the CLI commands olympus.sh calls (`checks view`, `runs view`,
//      `problems view|mine|download|edit|create`, `runs artifact`, `checks artifact`,
//      `auth status`), printing the same JSON the board readers already parse;
//   2. the click triggers (`web click ...`), each one: read the state, find the ONE button,
//      click it, check the spend dialog, read the state again and say whether it started;
//   3. a client for prechecks.mjs (webClient()): its queries are read through the page, its
//      eight actions become the clicks above.
//
// Rules this file enforces and no flag relaxes (it fails closed on each):
//   - "Submit" and "Lock Version" are never clicked (web-inpage.js refuses to tag them).
//   - A click needs: nothing already running, the one button inside its own section, enabled,
//     carrying the expected price. Confirm needs: the expected dialog title and a parsed
//     `Cost: N tokens` equal to that price. Anything else is cancelled and is an error.
//   - STARTED is said only when the board changed against the read taken before the click.
//   - A patch is never pasted or typed: the editor's own API sets the whole document, the
//     page saves it, the page is reloaded, and all four fields are read back in full and
//     compared by sha256. The stamp is written "not verified" BEFORE the first change, so a
//     push that dies half way blocks every trigger exactly like one that mismatched.
//
// Selectors and what is verified live vs read from the site's script: references/web-map.md.

import { spawnSync } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const BASE = (process.env.OLYMPUS_URL || "https://shipd.ai/quests/olympus").replace(/\/$/, "");
const WEB_HOME = process.env.OLYMPUS_WEB_HOME || join(homedir(), ".olympus-web");
const LIB = join(HERE, "web-inpage.js");
const WEB_MARKER = join(WEB_HOME, "use-website"); // written only by `olympus.sh source web`, with the user's own words

export const PRICES = {
  prechecks: 0.5, scopegate: 4, build: 0.5,
  verifyTests: 0.5, verifySolution: 0.5, verifyFlakiness: 0.5, descriptionQuality: 4,
  solutionQuality: 12, rewardHacking: 2, verifyFairness: 12,
  // a run, by the requested solver. Vega (claude_code) 20 since it was read live on 8 Dec 2026 (it was 10): the web
  // fallback refuses a launch whose dialog does not read exactly this, and the CLI path prints it as the expected cost
  gemini_cli: 8, codex_cli: 16, claude_code: 20,
};
export const CHECK_LABELS = {
  verifyTests: "Verify Tests", verifySolution: "Verify Solution", verifyFlakiness: "Verify Flakiness",
  descriptionQuality: "Task Prompt Quality", solutionQuality: "Solution Quality", rewardHacking: "Reward Hacking", verifyFairness: "Test Quality",
};
const STEP_KEYS = { 1: ["verifyTests", "verifySolution", "verifyFlakiness", "descriptionQuality"], 2: ["solutionQuality", "rewardHacking"], 3: ["verifyFairness"] };
const HARNESS_NAME = { gemini_cli: "Nova", codex_cli: "Orion", claude_code: "Vega" };
const CODENAME = { nova: "gemini_cli", orion: "codex_cli", vega: "claude_code" };
const LOG_LABEL = { buildLog: "Build Log", testLog: "Test Log", testShBaseLog: "Base Test Log", testShNewLog: "New Test Log" };
const RUN_FILES = { workspaceDiff: "workspace-diff.patch", solutionPatch: "solution-patch.patch", testLog: "test-log.txt", evalResult: "eval-result.json", junitBaselineXml: "junit-baseline.xml", junitNewXml: "junit-new.xml", trajectory: "trajectory.json" };
const FIELDS = { description: "Task Prompt", dockerfile: "Dockerfile", testPatch: "Test Patch", solutionPatch: "Solution Patch" };
// the language dropdown's own values and labels (the site's list, 2026-11-18)
const LANGUAGE_LABEL = { python: "Python", typescript: "TypeScript", javascript: "JavaScript", go: "Go", rust: "Rust", cpp: "C++", java: "Java" };
const EPS = 1e-9;
const POLL_MS = Number(process.env.OLYMPUS_WEB_POLL_MS) || 3000, POLLS = Number(process.env.OLYMPUS_WEB_POLLS) || 30; // the post-read: every 3 s for 90 s

export class WebError extends Error {}
const fail = (msg) => {
  throw new WebError(msg);
};
const say = (s) => process.stderr.write(s + "\n");
const sha = (s) => createHash("sha256").update(typeof s === "string" ? Buffer.from(s, "utf8") : s).digest("hex");
const s16 = (s) => sha(s).slice(0, 16);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const active = (st) => ["running", "pending", "queued", "in_progress", "building"].includes(String(st || "").toLowerCase());
const verdictOf = (c) => String(c?.output?.verdict ?? c?.verdict ?? "");
const ID_RE = /^[a-z0-9]{20,48}$/;
const needId = (id, what = "problem id") => (typeof id === "string" && ID_RE.test(id) ? id : fail(`"${id ?? ""}" is not a ${what} (a kh7 code: 20-48 lowercase letters and digits). Nothing was opened.`));

// ---------------------------------------------------------------- the source rule
// The shipd CLI, unless the user has said to use the website (the marker, written only by
// `olympus.sh source web` with their words). Nothing else switches: not an environment
// variable, not a CLI that happens to be signed out - that is an error to tell the user about
// (`shipd login` is theirs), never a reason to start clicking.
export function source() {
  return existsSync(WEB_MARKER) ? "web" : "cli";
}

// Two different programs are called `shipd`: the platform's CLI (npm @shipd-ai/cli) and the cloud
// environment's browser helper (/opt/shipd/shipd). The CLI is the one that lives in its package.
// Two programs are called `shipd`: the platform's CLI (npm @shipd-ai/cli) and the cloud environments'
// browser helper (/opt/shipd/shipd). The CLI is the one whose real path lies in its npm package.
export function isCliPackagePath(path) {
  try {
    return /[\\/]@shipd-ai[\\/]cli[\\/]/.test(realpathSync(path));
  } catch {
    return false;
  }
}
export function isOfficialCli(path) {
  let real;
  try {
    real = realpathSync(path);
  } catch {
    return false;
  }
  if (/[\\/]@shipd-ai[\\/]cli[\\/]/.test(real)) return true;
  // the browser helper is never run to find out what it is, whatever name or link it is reached by
  if (/^\/opt\/shipd\//.test(path) || /^\/opt\/shipd\//.test(real)) return false;
  const r = spawnSync(path, ["version"], { encoding: "utf8", timeout: 15000, env: { ...process.env, SHIPD_NO_UPDATE_CHECK: "1" } });
  return r.status === 0 && /^v?\d+\.\d+\.\d+\s*$/.test((r.stdout || "").trim());
}

// ---------------------------------------------------------------- shipd
export function shipdBin() {
  if (process.env.SHIPD_BIN) return process.env.SHIPD_BIN;
  if (existsSync("/opt/shipd/shipd")) return "/opt/shipd/shipd";
  // a `shipd` on PATH is the browser helper only if it is not the CLI of the same name
  for (const dir of (process.env.PATH || "").split(":")) {
    const c = dir && join(dir, "shipd");
    if (c && existsSync(c) && !isOfficialCli(c)) return c;
  }
  fail("the browser helper was not found (/opt/shipd/shipd, or SHIPD_BIN): the website path needs the cloud environment's headless browser - the `shipd` on PATH is the CLI, a different program. Nothing was done.");
}

// There is ONE page. Two commands at once (a background watcher reading the board while a trigger is
// in its dialog) would walk over each other, so every snippet takes the page lock, and a trigger or
// a push holds its problem's lock from its first read to its last.
function alive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (e) {
    return e.code === "EPERM";
  }
}
// "on" for a switch the user sets in the environment (OLYMPUS_READONLY, OLYMPUS_WEB_DRY, ...): set, and not
// 0 / false / no / off. A value nobody expected ("y", "2", " 1") is read as ON - a session meant to be dry
// never fires because of a spelling. The same rule in olympus.sh, prechecks.mjs and shipd-cli.mjs.
export const truthy = (v) => {
  const x = String(v ?? "").trim().toLowerCase();
  return x !== "" && !["0", "false", "no", "off"].includes(x);
};
export function lock(path, { waitMs = 0, staleMs = 20 * 60 * 1000, what = "the lock" } = {}) {
  mkdirSync(dirname(path), { recursive: true });
  const end = Date.now() + waitMs;
  const token = `${process.pid} ${new Date().toISOString()} ${randomBytes(6).toString("hex")}\n`;
  const TAKEN = ["EEXIST", "ENOTEMPTY", "EPERM", "EACCES", "EISDIR", "ENOTDIR"];
  for (;;) {
    let st = null;
    try {
      st = statSync(path);
    } catch {}
    if (!st) {
      // The lock is a directory renamed into place WITH its owner file already inside it. It never exists
      // half-made, so a command starting in the same instant can never find a lock without an owner and
      // take it for an abandoned one (two commands started together both held the old mkdir-then-write lock).
      // The rename is only tried when nothing is there: an EMPTY directory would be replaced by it.
      const tmp = `${path}.${process.pid}.${randomBytes(4).toString("hex")}`;
      mkdirSync(tmp);
      writeFileSync(join(tmp, "owner"), token);
      try {
        renameSync(tmp, path); // refused when `path` exists: a directory holding its owner file is not empty
        let held = true;
        // The release never leaves an empty directory at the lock's path (a waiting command's rename would
        // replace it and this one's rmdir would then fail), never removes a lock that is no longer this
        // command's, and never throws: the command's own result stands whatever happens to the lock.
        return () => {
          if (!held) return;
          held = false;
          try {
            let cur = "";
            try {
              cur = readFileSync(join(path, "owner"), "utf8");
            } catch {}
            if (cur !== token) return; // taken over (this command outlived staleMs): it is the other command's now
            const gone = `${path}.gone.${process.pid}.${randomBytes(4).toString("hex")}`;
            renameSync(path, gone);
            rmSync(gone, { recursive: true, force: true });
          } catch {
            // left behind: its owner is this process, which is about to exit - the next command reaps it
          }
        };
      } catch (e) {
        rmSync(tmp, { recursive: true, force: true });
        if (!TAKEN.includes(e.code)) throw e;
        continue; // someone took it in the same instant: look at theirs
      }
    }
    let owner = "";
    try {
      owner = readFileSync(join(path, "owner"), "utf8").trim();
    } catch {}
    const age = Date.now() - st.mtimeMs;
    const pid = Number(owner.split(" ")[0]);
    // abandoned = its owner process is gone, or it is older than any command runs. A lock without an owner
    // file (left by an older copy of this script) is only taken once it is plainly not being made right now.
    const dead = (o, a) => (o && Number(o.split(" ")[0]) > 0 && !alive(Number(o.split(" ")[0]))) || a > staleMs || (!o && a > 5000);
    if (dead(owner, age)) {
      // The takeover is done by ONE command at a time, under a guard of its own, and only if the lock is still
      // the abandoned one when looked at again inside the guard: two commands that both saw the dead owner
      // must not each remove "the old lock" - the second would remove the lock the first has just taken.
      const guard = `${path}.reap`;
      try {
        mkdirSync(guard);
      } catch (e) {
        if (!TAKEN.includes(e.code)) throw e;
        try {
          if (Date.now() - statSync(guard).mtimeMs > 10000) rmSync(guard, { recursive: true, force: true }); // a guard its maker never removed
        } catch {}
        if (Date.now() >= end && waitMs > 0) fail(`${what} is held by another command (pid ${owner || "?"}). Nothing was done; let it finish, then run this again.`);
        spawnSync("sleep", ["0.05"]);
        continue;
      }
      try {
        let o2 = "", a2 = 0, there = true;
        try {
          a2 = Date.now() - statSync(path).mtimeMs;
        } catch {
          there = false;
        }
        if (there) {
          try {
            o2 = readFileSync(join(path, "owner"), "utf8").trim();
          } catch {}
          if (o2 === owner && dead(o2, a2)) {
            const gone = `${path}.gone.${process.pid}.${randomBytes(4).toString("hex")}`;
            try {
              renameSync(path, gone);
              rmSync(gone, { recursive: true, force: true });
            } catch {}
          }
        }
      } finally {
        try {
          rmSync(guard, { recursive: true, force: true });
        } catch {}
      }
      continue;
    }
    if (Date.now() >= end) fail(`${what} is held by another command (pid ${owner || "?"}). Nothing was done; let it finish, then run this again.`);
    spawnSync("sleep", ["0.25"]);
  }
}
export const problemLock = (id, what) => lock(join(WEB_HOME, id, "busy.lock"), { waitMs: 0, what: `${what}: another trigger or push on ${id}` });

// The snippet prelude. P(fn, ...args) calls web-inpage.js inside the page; open(id) puts the
// page on the problem's own URL (no query, no open dialog) and waits for its data and panels;
// clickMarked() clicks the tagged element only if it still reads what it read when tagged.
const PRELUDE = String.raw`
const __fs = require('fs');
const V = JSON.parse(__fs.readFileSync(__IN__, 'utf8'));
const __out = (o) => __fs.writeFileSync(__OUT__, JSON.stringify(o));
__fs.writeFileSync(__OUT__ + '.started', '1');                    // the snippet did begin: never send it twice
const __note = (o) => __fs.writeFileSync(__OUT__ + '.note', JSON.stringify(o));   // what must survive a cut-off
const same = (a, b) => Number.isFinite(a) && Number.isFinite(b) && Math.abs(a - b) < 1e-9;
let __clicked = 0;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const __lib = __fs.readFileSync(V.__lib, 'utf8');
const P = (fn, ...a) => page.evaluate('(async () => {' + __lib + '\n;return await __oly.' + fn + '(...' + JSON.stringify(a) + ');})()');
try {
  const ready = async () => {
    for (let i = 0; ; i++) {
      try { return await P('ready', 45000); } catch (e) {
        if (/sign-(in|up)/.test(String(page.url()))) throw new Error('NOT SIGNED IN: the site redirected to ' + page.url());
        if (i >= 2 || !/context was destroyed|navigat/i.test(String(e && e.message))) throw e;
        await sleep(1500);
      }
    }
  };
  const home = async () => {
    if (!String(page.url() || '').startsWith(V.__base)) await page.goto(V.__base + '/', { waitUntil: 'domcontentloaded', timeout: 60000 });
    await ready();
  };
  const open = async (id, opts) => {
    if (!/^[a-z0-9]{20,48}$/.test(String(id))) throw new Error('not a problem id: ' + id);
    const want = V.__base + '/challenges/' + id;
    const cur = String(page.url() || '');
    const clean = cur.replace(/\/$/, '') === want;   // the bare URL: no ?version=, no ?run=, no hash
    let dirty = false;
    if (clean && !(opts && opts.reload)) { try { dirty = !!(await P('dialog')); } catch (e) { dirty = true; } }
    if ((opts && opts.reload) || !clean || dirty) await page.goto(want, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await ready();
    const end = Date.now() + ((opts && opts.panelMs) || 20000);
    let d = null;
    while (Date.now() < end) {
      d = await P('dom');
      if (d && d.sections && (d.sections.prechecks || d.sections.rollouts)) break;
      await sleep(400);
    }
    return d;
  };
  // the tagged element must still be the same button, enabled, before the pointer goes down
  const clickMarked = async (m) => {
    const now = await P('markedInfo', m.nonce);
    if (!now) throw new Error('the tagged element is gone (the page re-rendered): nothing was clicked');
    if (now.text !== m.text || now.disabled || !now.visible) throw new Error('the tagged element changed before the click (was "' + m.text + '", now "' + now.text + '"' + (now.disabled ? ', disabled' : '') + '): nothing was clicked');
    __clicked++;
    __fs.writeFileSync(__OUT__ + '.clicked', String(__clicked));    // on disk before the pointer goes down
    await page.locator('[data-oly-target="' + m.nonce + '"]').click({ timeout: 8000 });
    await P('unmark');
  };
  const waitDialog = async (ms) => {
    const end = Date.now() + ms;
    while (Date.now() < end) {
      const d = await P('dialog');
      if (d) return d;
      await sleep(250);
    }
    return null;
  };
  const waitNoDialog = async (ms) => {
    const end = Date.now() + ms;
    while (Date.now() < end) {
      if (!(await P('dialog'))) return true;
      await sleep(250);
    }
    return false;
  };
  const dialogClick = async (re) => {
    const m = await P('mark', 'dialog-button', re, V.__nonce);
    if (!m.found || m.disabled) { await P('unmark'); return { ok: false, why: m.found ? 'disabled: ' + m.text : m.why }; }
    await clickMarked(m);
    return { ok: true, text: m.text };
  };
  const closeDialog = async () => {
    for (const re of ['^Cancel$', '^Close$']) {
      let r = { ok: false };
      try { r = await dialogClick(re); } catch (e) {}
      if (r.ok) break;
    }
    if (!(await waitNoDialog(3000))) {
      await page.keyboard.press('Escape');
      await waitNoDialog(3000);
    }
    return !(await P('dialog'));
  };
  const __res = await (async () => {
__BODY__
  })();
  __out({ ok: true, value: __res === undefined ? null : __res });
} catch (e) {
  // a snippet that died after a click leaves no modal behind: Escape cancels a spend dialog
  let left = null;
  if (__clicked) { try { if (await P('dialog')) { await page.keyboard.press('Escape'); await sleep(600); left = !!(await P('dialog')); } } catch (e2) { left = true; } }
  __out({ ok: false, error: String((e && e.stack) || e), afterClick: __clicked, dialogLeftOpen: left });
}
`;

export function sjs(body, { timeout = 120, vars = {} } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "olyweb-"));
  const IN = join(dir, "in.json"), OUT = join(dir, "out.json");
  writeFileSync(IN, JSON.stringify({ ...vars, __lib: LIB, __base: BASE, __nonce: "n" + randomBytes(6).toString("hex") }));
  const core = PRELUDE.replace("__IN__", () => JSON.stringify(IN)).replaceAll("__OUT__", () => JSON.stringify(OUT)).replace("__BODY__", () => body);
  // a function body first (the documented contract); an expression if `return` is illegal there
  const forms = [{ code: core + "\nreturn 'olyweb';\n", detached: false }, { code: "(async () => {" + core + "})()\n", detached: true }];
  const clicks = () => {
    try {
      return Number(readFileSync(OUT + ".clicked", "utf8")) || 1;
    } catch {
      return 0;
    }
  };
  const note = () => {
    try {
      return JSON.parse(readFileSync(OUT + ".note", "utf8"));
    } catch {
      return null;
    }
  };
  const result = () => {
    const o = JSON.parse(readFileSync(OUT, "utf8"));
    if (o.ok) return o.value;
    const e = new WebError(o.error.split("\n").slice(0, 6).join("\n"));
    e.afterClick = o.afterClick || 0;
    e.dialogLeftOpen = o.dialogLeftOpen;
    e.note = note();
    throw e;
  };
  // the snippet began and left no result: it was cut off (the runner's own time limit, a dead page,
  // a kill). Whatever it had done stands, nobody cleaned up after it, and it is never sent again.
  const cutOff = (why) => {
    const n = clicks();
    const e = new WebError(`shipd js ended without the snippet's result (${why}). ${n ? `It had already clicked ${n} time(s): the state of the page is UNKNOWN.` : "It had not clicked anything yet."}`);
    e.cutOff = true;
    e.afterClick = n;
    e.note = note();
    return e;
  };
  let last = "";
  const unlock = lock(join(WEB_HOME, "page.lock"), { waitMs: Number(process.env.OLYMPUS_WEB_LOCK_WAIT_MS) || (timeout + 240) * 1000, what: "the browser page" });
  try {
    for (const f of forms) {
      const r = spawnSync(shipdBin(), ["js", String(timeout)], { input: f.code, encoding: "utf8", maxBuffer: 256 * 1024 * 1024, timeout: (timeout + 45) * 1000 });
      last = ((r.stdout || "") + (r.stderr || "")).trim();
      // the snippet's own record first: it may have finished (and clicked) even if the process ended badly
      if (existsSync(OUT)) return result();
      const began = existsSync(OUT + ".started");
      if (f.detached && !r.error) {
        // not awaited by the runner: the snippet may still be going, so wait out its whole budget
        for (let i = 0; i < timeout * 4 && !existsSync(OUT); i++) spawnSync("sleep", ["0.25"]);
        if (existsSync(OUT)) return result();
        throw cutOff(`the runner returned at once and no result came within ${timeout} s; it may still be running in the browser`);
      }
      if (began) throw cutOff(r.error ? r.error.message : last.split("\n").slice(-2).join(" ").slice(0, 300) || "no output");
      if (r.error) fail(`shipd js could not run (${r.error.message}); the snippet never started, nothing was done.`);
      if (/NOT SIGNED IN/i.test(last)) fail("NOT SIGNED IN: the browser session is not signed in to shipd.ai. `shipd start` shows the state; `shipd login <email>` then `shipd code <6 digits>` are the user's to run.");
      if (!/Illegal return|SyntaxError/.test(last)) break;
    }
    fail(`shipd js gave no result and the snippet never started (nothing was done). Its output:\n${last.split("\n").slice(-12).join("\n")}`);
  } finally {
    unlock();
    rmSync(dir, { recursive: true, force: true });
  }
}

// ---------------------------------------------------------------- reads
const read = (fn, id) => sjs(`await open(V.id); return await P(V.fn, V.id);`, { vars: { id: needId(id), fn } });
export const checksView = (id) => read("checksView", id);
export const runsView = (id) => read("runsView", id);
export const problemView = (id) => read("problemView", id);
export const stored = (id) => read("stored", id);
export const query = (name, args) => sjs(`await home(); return await P('query', V.name, V.args);`, { vars: { name, args: args || {} } });
// everything in one visit: the data, and what the page shows
export const board = (id) =>
  sjs(
    `await open(V.id);
     const checks = await P('checksView', V.id), runs = await P('runsView', V.id), balance = await P('balance'), meta = await P('meta', V.id);
     return { checks, runs, balance, meta, dom: await P('dom'), at: Date.now() };`,
    { vars: { id: needId(id) } },
  );

function authStatus() {
  const r = spawnSync(shipdBin(), ["start"], { encoding: "utf8", timeout: 180000 });
  const out = ((r.stdout || "") + (r.stderr || "")).trim();
  const m = out.match(/SIGNED IN as\s+(.+)/);
  if (m && !/NOT SIGNED IN/.test(out)) return { ok: true, user: m[1].trim(), text: out };
  return { ok: false, text: out || "shipd start printed nothing" };
}

// ---------------------------------------------------------------- the page vs the data
// "the scraper's board matches the page": every row the page shows is compared with the row
// the data layer returned. Exit 1 on any DIFF.
export function crossCheck(b) {
  const rows = [];
  const add = (what, data, page, ok) => rows.push({ what, data: String(data), page: String(page), ok: ok === undefined ? String(data) === String(page) : !!ok });
  const dc = b.checks.dynamicChecks || {}, dom = b.dom || {};
  add("token balance", b.balance?.balance, dom.header?.balance, Math.abs(Number(b.balance?.balance) - Number(dom.header?.balance)) < 0.001);
  if (dom.header?.version != null) add("version shown", "v" + b.checks.version, "v" + dom.header.version);
  for (const k of Object.keys(CHECK_LABELS)) {
    const c = dc[k], row = dom.checks?.[k];
    const want = !c || !c.status || c.status === "not_run" ? "none" : active(c.status) ? "running" : /pass|approved/i.test(verdictOf(c)) ? "pass" : /fail|reject/i.test(verdictOf(c)) ? "fail" : "none";
    if (!row) {
      add(k, want + (c?.stale ? " STALE" : ""), "no row on the page", false);
      continue;
    }
    add(k, want + (c?.stale ? " STALE" : ""), row.icon + (row.stale ? " STALE" : ""));
  }
  const pcAll = (b.checks.prechecks || []).length > 0 && (b.checks.prechecks || []).every((s) => /^(pass|passed|completed|warning)$/i.test(String(s.status)));
  const pcText = dom.sections?.prechecks?.text || "";
  add("prechecks", pcAll ? "all passed" : "not all passed", /All checks passed/i.test(pcText) ? "all passed" : "not all passed");
  const sg = b.checks.scopeGateState || {};
  const sgText = dom.sections?.scopegate?.text || "";
  add("scope gate stale", sg.fresh === false && !!sg.latestVerdict, /\bStale\b/i.test(sgText));
  add("scope gate running", !!sg.inFlight, /Running…/.test(sgText));
  const im = b.checks.imageStatus || {};
  add("image built and fresh", !!(im.hasImage && !im.stale), /Build ready/i.test(dom.sections?.build?.text || ""));
  const all = Array.isArray(b.runs.runs) ? b.runs.runs : [];
  const valid = all.filter((r) => !r.stale && r.scratched !== true && ["completed", "failed"].includes(String(r.status)));
  const rt = dom.sections?.rollouts?.text || "";
  const shown = /^Rollouts running/.test(rt) ? "running" : (rt.match(/^(\d+) valid runs?/) || [])[1] ?? (/^Rollouts\b/.test(rt) ? "0" : "?");
  add("valid runs", all.length === 0 ? 0 : all.some((r) => active(r.status)) ? "running" : valid.length, shown);
  for (const n of [2, 3]) {
    const need = n === 2 ? dc.verifySolution : dc.solutionQuality;
    const isOpen = !!need && !need.stale && /pass/i.test(verdictOf(need)) && !active(need.status);
    const btn = dom.steps?.[n]?.button;
    if (btn) add(`step ${n} open`, isOpen, !btn.disabled);
  }
  return rows;
}

// ---------------------------------------------------------------- the round-trip stamp
// ok:true = the last push read back byte-identical. Anything else - ok:false, a push that
// started and never verified, a stamp that cannot be read - refuses every trigger.
export const stampPath = (id) => join(WEB_HOME, id, "roundtrip.json");
export function writeStamp(id, s) {
  mkdirSync(dirname(stampPath(id)), { recursive: true });
  writeFileSync(stampPath(id), JSON.stringify({ at: new Date().toISOString(), id, ...s }, null, 2));
}
export function readStamp(id) {  // the last recorded round trip, or null when there is none (or it cannot be read)
  try {
    return JSON.parse(readFileSync(stampPath(id), "utf8"));
  } catch {
    return null;
  }
}
export function stampGate(id) {
  let s;
  try {
    s = JSON.parse(readFileSync(stampPath(needId(id)), "utf8"));
  } catch (e) {
    if (e instanceof WebError) throw e;
    if (e && e.code === "ENOENT") return; // no push has gone through this path for the problem
    fail(`refused: the round-trip stamp of ${id} cannot be read (${e.message}): ${stampPath(id)}. A push must verify before anything is fired: olympus.sh push ${id}.`);
  }
  if (!s || s.ok !== true)
    fail(
      `refused: the last push to ${id} did NOT round-trip (${s?.at ?? "?"}): ${(s?.bad || ["no verified result"]).join(", ")}. Nothing is fired until all four fields read back byte-identical. Tell the user; then push again (olympus.sh push ${id}) or read the page (olympus.sh sync ${id}).`,
    );
}

// Return the reason a paid intake or Trial QA action must wait, using the current version's board.
export function intakeHold(kind, checks, trialQa) {
  const active = (s) => ["pending", "queued", "running", "requested", "in_progress", "building"].includes(String(s ?? "").toLowerCase());
  const passing = (s) => ["pass", "passed", "warn", "warning"].includes(String(s ?? "").toLowerCase());
  const qualityInRepair = () => {
    const rows = checks.dynamicChecks ?? {};
    return Object.keys(CHECK_LABELS).some((key) => {
      const record = rows[key];
      if (!record || rows["_" + key + "Overridden"] != null) return false;
      let out = record.output;
      if (typeof out === "string") { try { out = JSON.parse(out); } catch { out = null; } }
      return active(record.status) || out?.verdict === "FAIL" || ["error", "errored", "failed"].includes(record.status);
    });
  };
  if (kind === "prechecks") {
    const stages = checks.prechecks ?? [];
    const row = checks.readiness?.criteria?.find((r) => r.id === "prechecks");
    if (stages.some((s) => active(s.status))) return "Prechecks are already in flight.";
    const stale = row?.stale === true || stages.some((s) => s.stale);
    const failed = stages.filter((s) => ["fail", "failed"].includes(String(s.status).toLowerCase()));
    if (failed.some((s) => s.stale === false || (s.stale == null && !stale))) return "Correct the failed precheck inputs before retrying.";
    if (!stale && passing(row?.status)) return "Prechecks already pass on these inputs.";
    if (!stale && ["github_setup", "problem_and_tests", "plagiarism_review", "dockerfile", "solution_patch"].every((key) =>
      stages.some((s) => (s.stageId ?? s.id) === key && passing(s.status)))) return "All five prechecks already pass on these inputs.";
    if (stale && checks.scopeGateState?.canRunDynamicChecks && !failed.length) {
      if (qualityInRepair()) return "Hold stale prechecks until the failing quality check passes.";
    }
  } else if (kind === "scopegate") {
    const g = checks.scopeGateState;
    if (g?.inFlight || active(g?.status)) return "Scope Gate is already in flight.";
    if (g?.freshPass || (g?.fresh && passing(g.latestVerdict))) return "Scope Gate already passes on these inputs.";
    if (g?.fresh && g.latestVerdict && !passing(g.latestVerdict)) return "Correct the Scope Gate finding before retrying.";
    if (g?.canRunDynamicChecks && passing(g.latestVerdict) && qualityInRepair()) return "Hold the stale Scope Gate until quality repairs finish.";
  } else if (kind === "build") {
    const im = checks.imageStatus;
    if (active(checks.buildJob?.status)) return "An image build is already in flight.";
    if (im?.lastBuildFailedForCurrentInputs && !im.rebuildSafeNeeded) return "Correct the failed image inputs before rebuilding.";
    if (im?.hasImage && !im.stale && !im.rebuildSafeNeeded) return "The image is already built and current.";
    if (im?.canBuild === false) return "Image builds are currently blocked.";
  } else if (kind === "trialqa") {
    if (!trialQa) return "Trial QA eligibility has not been established.";
    if (active(trialQa.state)) return "Trial QA is already in flight.";
    if (trialQa.state === "passed" && !trialQa.runsChangedSinceCheck) return "Trial QA already passed on these runs.";
    if (trialQa.state === "failed" && !trialQa.runsChangedSinceCheck) return "Correct the Trial QA finding and refresh the affected runs before retrying.";
  }
  return null;
}

// ---------------------------------------------------------------- triggers = clicks
// kind: prechecks | scopegate | build | check <key> | step <n> | trialqa | reeval | rollouts
function expectation(kind, arg, b, o) {
  const dc = b.checks.dynamicChecks || {};
  if (kind === "prechecks") return { cost: PRICES.prechecks, dialog: "^Run Prechecks$", busy: (b.checks.prechecks || []).some((s) => active(s.status)) && "prechecks are running" };
  if (kind === "scopegate") return { cost: PRICES.scopegate, dialog: "^(Re-run|Run) Scope Gate$", busy: b.checks.scopeGateState?.inFlight && "the Scope Gate is in flight" };
  // the rebuild has no confirm on the site: any dialog after that click is unexpected and is cancelled
  if (kind === "build") return { cost: PRICES.build, noDialog: true, busy: active(b.checks.buildJob?.status) && "a build job is pending or running" };
  if (kind === "check") {
    if (!CHECK_LABELS[arg]) fail(`unknown check key ${arg} (keys: ${Object.keys(CHECK_LABELS).join(" ")})`);
    return { cost: PRICES[arg], dialog: "^Run " + CHECK_LABELS[arg] + "$", noDialogOk: b.dom?.skipSingleRunConfirm === true, busy: active(dc[arg]?.status) && `${arg} is running` };
  }
  if (kind === "step") {
    const keys = STEP_KEYS[arg] || fail(`unknown step ${arg} (1, 2 or 3)`);
    // the page prices a step as the sum of the checks it will run: read off the button, bounded by the whole step
    return { cost: null, costMax: keys.reduce((a, k) => a + PRICES[k], 0), dialog: "^Run Step " + arg + " checks$", busy: keys.some((k) => active(dc[k]?.status)) && `a step ${arg} check is running` };
  }
  if (kind === "trialqa") {
    const g = b.runs.falsePositiveCheck || {};
    if (g.state === "running") fail("refused: Trial QA is running - wait, do not re-trigger");
    if (typeof g.tokenCost !== "number") fail("refused: the Trial QA record carries no price (tokenCost) - the click's cost cannot be checked. olympus.sh trialqa <ID> shows the record.");
    // a free run (tokenCost 0) starts with no dialog and its button reads "no charge"
    return g.tokenCost === 0 ? { cost: null, noCharge: true, noDialog: true, busy: false } : { cost: g.tokenCost, dialog: "^Run Trial QA$", busy: false };
  }
  if (kind === "reeval") {
    const offer = o.offer;
    if (!offer || !offer.eligible) fail(`refused: the site offers no re-eval on this version (${offer?.reason ?? "no offer record"}).`);
    if (typeof offer.tokenCost !== "number" || !Number.isInteger(offer.runCount)) fail("refused: the re-eval offer carries no price or run count - nothing to check the click against.");
    if (o.runCount != null && o.runCount !== offer.runCount) fail(`refused: the re-eval offer changed (${offer.runCount} run(s) now, ${o.runCount} when it was read). Read it again: prechecks.mjs reeval <ID>.`);
    return { cost: offer.tokenCost, dialog: "^Re-evaluate " + offer.runCount + " rollouts?$", textRe: "^Re-eval " + offer.runCount + "( |$)", busy: (b.runs.runs || []).some((r) => active(r.status)) && "runs are in flight" };
  }
  fail(`unknown trigger ${kind}`);
}

// Did it start? Only a CHANGE against the read taken before the click counts: a job that was
// already running then is not evidence that this click did anything.
function started(kind, arg, pre, now) {
  const dc0 = pre.checks.dynamicChecks || {}, dc1 = now.checks.dynamicChecks || {};
  const moved = (k) => {
    const a = dc0[k] || {}, z = dc1[k];
    if (!z) return false;
    return (active(z.status) && !active(a.status)) || (z.jobId != null && z.jobId !== a.jobId) || (z._id != null && z._id !== a._id) || (z.startedAt != null && z.startedAt !== a.startedAt);
  };
  if (kind === "prechecks") {
    const t = (x) => Math.max(0, ...(x.checks.prechecks || []).map((s) => Number(s._creationTime || 0)));
    const act = (x) => (x.checks.prechecks || []).some((s) => active(s.status));
    return t(now) > t(pre) || (act(now) && !act(pre));
  }
  if (kind === "scopegate") {
    const a = pre.checks.scopeGateState || {}, z = now.checks.scopeGateState || {};
    return (!!z.inFlight && !a.inFlight) || (z.current?._id != null && z.current._id !== a.current?._id);
  }
  if (kind === "build") {
    const a = pre.checks.buildJob || {}, z = now.checks.buildJob || {};
    return (z._id != null && z._id !== a._id) || (active(z.status) && !active(a.status));
  }
  if (kind === "check") return moved(arg);
  if (kind === "step") return STEP_KEYS[arg].some(moved);
  if (kind === "trialqa") {
    // only a move into flight, or a new record: a record that merely went stale is not a start
    const a = pre.runs.falsePositiveCheck || {}, z = now.runs.falsePositiveCheck || {};
    return (active(z.state) && !active(a.state)) || (z._id != null && z._id !== a._id) || (z.startedAt != null && z.startedAt !== a.startedAt);
  }
  const rid = (r) => r.id ?? r._id;
  const isReeval = (r) => Number(r.reEvalRound) > 0 || /^re-?eval/i.test(String(r.batchTag ?? ""));
  const before = new Map((pre.runs.runs || []).map((r) => [rid(r), r]));
  const fresh = (now.runs.runs || []).filter((r) => !before.has(rid(r)));
  // a launch: new runs of the solver that was asked for, and not somebody's re-eval records
  if (kind === "rollouts") return fresh.filter((r) => !isReeval(r) && (!arg?.solver || r.taskAgentType === arg.solver)).length >= (arg?.count || 1);
  // a re-eval: re-eval records appear, or old runs go back into flight with a higher round
  if (kind === "reeval")
    return fresh.some(isReeval) || (now.runs.runs || []).some((r) => {
      const o = before.get(rid(r));
      return !!o && ((active(r.status) && !active(o.status)) || Number(r.reEvalRound || 0) > Number(o.reEvalRound || 0));
    });
  return false;
}

const CLICK_BODY = String.raw`
  await open(V.id);
  const m = await P('mark', V.kind, V.arg, V.__nonce);
  const stop = async (why) => { await P('unmark'); return { clicked: false, why }; };
  if (!m.found) return { clicked: false, why: m.why };
  if (m.disabled) return await stop('the button is disabled: "' + m.text + '"' + (m.title ? ' (' + m.title + ')' : ''));
  if (V.textRe && !new RegExp(V.textRe).test(m.text)) return await stop('the button reads "' + m.text + '", which is not what was expected (' + V.textRe + ')');
  if (V.noCharge) { if (!m.noCharge) return await stop('a free run was expected, but the button does not read "no charge": "' + m.text + '"'); }
  else if (m.cost == null) return await stop('the button shows no price: "' + m.text + '"');
  else if (!Number.isFinite(m.cost)) return await stop('the button shows no readable price: "' + m.text + '"');
  else if (V.cost != null && !same(m.cost, V.cost)) return await stop('the button reads ' + m.cost + ' tokens, ' + V.cost + ' were expected: "' + m.text + '"');
  else if (V.costMax != null && !(m.cost > 0 && m.cost <= V.costMax + 1e-9)) return await stop('the button reads ' + m.cost + ' tokens, outside what this step can cost (at most ' + V.costMax + '): "' + m.text + '"');
  if (V.dry) { await P('unmark'); return { clicked: false, dry: true, button: m }; }
  const want = V.noCharge ? null : (V.cost != null ? V.cost : m.cost);
  await clickMarked(m);
  const quiet = V.noDialog || V.noDialogOk;
  const dlg = await waitDialog(quiet ? 3000 : 8000);
  if (!dlg) return { clicked: true, button: m, dialog: null, dialogExpected: !quiet };
  const cancel = async (why) => { const closed = await closeDialog(); return { clicked: true, confirmed: false, why: why + ' - ' + (closed ? 'cancelled' : 'THE DIALOG IS STILL OPEN'), button: m, dialog: dlg }; };
  if (V.noDialog) return await cancel('a dialog opened where none belongs ("' + dlg.title + '")');
  const good = (d) => !!d && new RegExp(V.dialog).test(d.title) && same(d.cost, want) && d.buttons.some((b) => b.text === 'Confirm' && !b.disabled);
  if (!new RegExp(V.dialog).test(dlg.title)) return await cancel('an unexpected dialog opened ("' + dlg.title + '")');
  if (!good(dlg)) return await cancel('the dialog says "' + (dlg.costText || 'no Cost line') + '", exactly ' + want + ' tokens were expected');
  if (V.useGeneralTokens && dlg.usesTickets) { const t = await dialogClick('^Use tokens instead'); if (!t.ok) return await cancel('could not switch the dialog to tokens (' + t.why + ')'); await sleep(350); }
  const shown = await P('dialog');   // the dialog as it stands now: this is what gets confirmed
  if (!good(shown)) return await cancel('the dialog changed before Confirm ("' + ((shown && (shown.title + ' / ' + shown.costText)) || 'gone') + '")');
  if (V.useGeneralTokens && shown.usesTickets) return await cancel('the dialog still spends revision tickets after the switch');
  const c = await dialogClick('^Confirm$');
  if (!c.ok) return await cancel('no Confirm button to click (' + c.why + ')');
  await waitNoDialog(15000);
  return { clicked: true, confirmed: true, button: m, dialog: shown };
`;

// The Run Rollouts dialog: Custom configuration, ONE row (solver, evaluator, count), the hint
// box set as asked, the cost line and the launch button read back before the launch click.
const ROLLOUTS_BODY = String.raw`
  await open(V.id);
  const m = await P('mark', 'rollouts', null, V.__nonce);
  if (!m.found) return { clicked: false, why: m.why };
  if (m.disabled) { await P('unmark'); return { clicked: false, why: 'Run Rollouts is disabled (the page: prechecks and quality checks must pass, and the Scope Gate must be fresh)' }; }
  await clickMarked(m);
  let dlg = await waitDialog(8000);
  if (!dlg || !/^Run Rollouts$/.test(dlg.title)) { if (dlg) await closeDialog(); return { clicked: true, confirmed: false, why: 'the Run Rollouts dialog did not open' + (dlg ? ' (got "' + dlg.title + '", cancelled)' : '') }; }
  const bail = async (why) => { const closed = await closeDialog(); return { clicked: true, confirmed: false, launched: false, why: why + ' - ' + (closed ? 'cancelled, nothing was launched' : 'THE DIALOG IS STILL OPEN'), dialog: await P('dialog') }; };
  const custom = await dialogClick('^Custom configuration$');
  if (!custom.ok) return await bail('no Custom configuration button (' + custom.why + ')');
  await sleep(400);
  let mix = await P('mixRows');
  if (!mix.rows || mix.rows.length === 0) return await bail('the custom mix cannot be read (' + (mix.why || 'no rows') + ')');
  for (let guard = 0; mix.rows.length > 1 && guard < 6; guard++) {
    const rm = await P('mixMark', 'remove-last', V.__nonce);
    if (!rm.found || rm.disabled) return await bail('a row of the mix could not be removed (' + (rm.why || 'disabled') + ')');
    await clickMarked(rm);
    await sleep(250);
    mix = await P('mixRows');
    if (!mix.rows) return await bail('the custom mix cannot be read (' + mix.why + ')');
  }
  if (mix.rows.length !== 1) return await bail('could not reduce the custom mix to one row (' + mix.rows.length + ' rows)');
  const starts = (text, name) => new RegExp('^' + name + '\\b', 'i').test(text);
  const pick = async (which, name) => {
    let now = (await P('mixRows')).rows[0][which];
    if (starts(now, name) && !/Locked/i.test(now)) return true;
    const trig = await P('mixMark', which, V.__nonce);
    if (!trig.found) return trig.why;
    await clickMarked(trig);
    await sleep(350);
    const opt = await P('optionMark', name, 'prefix', V.__nonce);
    if (!opt.found) { await page.keyboard.press('Escape'); await sleep(250); return opt.why; }
    await clickMarked(opt);
    await sleep(300);
    const after = await P('mixRows');
    now = after.rows && after.rows.length === 1 ? after.rows[0][which] : '?';
    return starts(now, name) && !/Locked/i.test(now) ? true : 'the select reads "' + now + '" after choosing ' + name;
  };
  const s1 = await pick('solver', V.solverName);
  if (s1 !== true) return await bail('solver ' + V.solverName + ' could not be selected (' + s1 + ')');
  const s2 = await pick('evaluator', V.evaluatorName);
  if (s2 !== true) return await bail('evaluator ' + V.evaluatorName + ' could not be selected (' + s2 + ')');
  const sc = await P('mixSetCount', V.count);
  if (!sc.ok) return await bail('the count could not be set (' + sc.why + ')');
  await sleep(300);
  // the hint box exists only when the problem has a hint, and is then ticked by default
  let hs = await P('hintState');
  if (!hs.known) return await bail('the hint box cannot be read (' + hs.why + ')');
  if (!hs.present) {
    if (V.hinted) return await bail('a hinted run was asked for, but the dialog has no Include hint box (the problem has no hint)');
    if (V.hasHint) return await bail('the problem has a hint but the dialog shows no Include hint box: an unhinted launch cannot be guaranteed');
  } else if (hs.checked !== !!V.hinted) {
    const hb = await P('mixMark', 'hint', V.__nonce);
    if (!hb.found) return await bail('the hint box could not be reached (' + hb.why + ')');
    await clickMarked(hb);
    await sleep(250);
    hs = await P('hintState');
    if (!hs.known || hs.checked !== !!V.hinted) return await bail('the hint box reads ' + hs.checked + ' after the click, wanted ' + !!V.hinted);
  }
  if (V.batchName) { const bn = await P('setBatchName', V.batchName); if (!bn.ok) return await bail('the batch name could not be set (' + (bn.why || 'the input holds something else') + ')'); await sleep(250); }
  const readState = async () => {
    const mx = await P('mixRows'), d = await P('dialog'), h = await P('hintState');
    const launch = d ? d.buttons.find((b) => /^Run \d+ Agents?$/.test(b.text)) : null;
    return { rows: mx.rows, cost: d ? d.cost : null, costText: d ? d.costText : '', runs: d ? d.runs : null, hinted: h.known && h.present ? h.checked : false, hintKnown: h.known, launch: launch ? launch.text : null, launchDisabled: launch ? launch.disabled : null, usesTickets: d ? d.usesTickets : null, title: d ? d.title : null };
  };
  const wrong = (s) => {
    if (s.title !== 'Run Rollouts') return 'the dialog is no longer Run Rollouts';
    if (!s.rows || s.rows.length !== 1) return 'the mix does not read one row';
    if (!starts(s.rows[0].solver, V.solverName) || /Locked/i.test(s.rows[0].solver)) return 'the solver reads "' + s.rows[0].solver + '", wanted ' + V.solverName;
    if (!starts(s.rows[0].evaluator, V.evaluatorName) || /Locked/i.test(s.rows[0].evaluator)) return 'the evaluator reads "' + s.rows[0].evaluator + '", wanted ' + V.evaluatorName;
    if (s.rows[0].count !== V.count || s.runs !== V.count) return 'the dialog reads ' + s.rows[0].count + ' in the row and (' + s.runs + ' runs), wanted ' + V.count;
    if (s.launch !== 'Run ' + V.count + ' Agent' + (V.count === 1 ? '' : 's') || s.launchDisabled) return 'the launch button reads "' + s.launch + '"' + (s.launchDisabled ? ' (disabled)' : '') + ', wanted Run ' + V.count + ' Agent(s)';
    if (!same(s.cost, V.cost)) return 'the dialog says "' + (s.costText || 'no Cost line') + '", exactly ' + V.cost + ' tokens were expected';
    if (!s.hintKnown || s.hinted !== !!V.hinted) return 'the hint box reads ' + s.hinted + ', wanted ' + !!V.hinted;
    return null;
  };
  let state = await readState();
  let w = wrong(state);
  if (w) return await bail(w);
  if (V.useGeneralTokens && state.usesTickets) {
    const t = await dialogClick('^Use tokens instead');
    if (!t.ok) return await bail('could not switch the dialog to tokens (' + t.why + ')');
    await sleep(350);
    state = await readState(); w = wrong(state);
    if (w || state.usesTickets) return await bail(w || 'the dialog still spends revision tickets after the switch');
  }
  if (V.dry) { const closed = await closeDialog(); return { clicked: true, confirmed: false, launched: false, dry: true, state, why: 'dry run: the dialog was configured, read back and ' + (closed ? 'cancelled' : 'LEFT OPEN') }; }
  const go = await dialogClick('^Run ' + V.count + ' Agents?$');
  if (!go.ok) return await bail('the launch button could not be clicked (' + go.why + ')');
  await waitNoDialog(20000);
  return { clicked: true, confirmed: true, state };
`;

const unknownState = (label, id, why) =>
  `web ${label}: the command failed AFTER a click (${why}). What the page did is UNKNOWN. Do NOT click again: read olympus.sh status ${id} and the ledger (prechecks.mjs balance ${id} --ledger 5) first.`;

// Evaluate the canonical Bash policy against the board read under this trigger's lock.
export function assertCheckEligible(id, key, checks, checkMode) {
  const dir = mkdtempSync(join(tmpdir(), "olympus-quality-"));
  try {
    const snapshot = join(dir, "checks.json");
    writeFileSync(snapshot, JSON.stringify(checks));
    const sh = join(dirname(fileURLToPath(import.meta.url)), "olympus.sh");
    const args = [sh, "check-eligible", id, key, "--snapshot", snapshot];
    if (checkMode === "final" || checkMode === "target") args.push("--" + checkMode);
    const result = spawnSync("bash", args, { encoding: "utf8", env: { ...process.env, OLYMPUS_READONLY: "1" } });
    if (result.status !== 0) fail(result.stderr?.trim() || "Quality-check eligibility could not be established.");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export async function trigger(kind, id, o = {}) {
  needId(id);
  // a read-only session clicks nothing for real; a dry click (the button found, nothing pressed) is still a read
  if (truthy(process.env.OLYMPUS_READONLY) && !o.dry) fail(`OLYMPUS_READONLY is set: a trigger (${kind}) clicks on the page and spends tokens - refused. Nothing was done.`);
  const unlock = problemLock(id, `refused (${kind})`);
  try {
    return await triggerLocked(kind, id, o);
  } finally {
    unlock();
  }
}
async function triggerLocked(kind, id, o) {
  const arg = o.arg ?? null;
  stampGate(id);
  const pre = board(id);
  if (pre.dom?.header?.version != null && pre.dom.header.version !== pre.checks.version) fail(`refused: the page shows v${pre.dom.header.version} but the newest version is v${pre.checks.version}`);
  if (!o.dry) {
    if (kind === "check") assertCheckEligible(id, o.arg, pre.checks, o.checkMode);
    if (kind === "step") assertCheckEligible(id, "step-" + o.arg, pre.checks);
    const hold = intakeHold(kind, pre.checks, pre.runs.falsePositiveCheck);
    if (hold) fail(`refused: ${hold} Nothing was clicked.`);
  }
  const bal0 = pre.balance?.balance;
  let ex, body = CLICK_BODY, vars;
  if (kind === "rollouts") {
    const solver = o.solver, evaluator = o.evaluator, count = Number(o.count);
    if (!HARNESS_NAME[solver] || !HARNESS_NAME[evaluator] || !Number.isInteger(count) || count < 1 || count > 20) fail("rollouts: --solver nova|orion|vega, --evaluator nova|orion|vega and --count 1-20 are all required");
    ex = { cost: PRICES[solver] * count };
    body = ROLLOUTS_BODY;
    vars = { id, solverName: HARNESS_NAME[solver], evaluatorName: HARNESS_NAME[evaluator], count, cost: ex.cost, hinted: !!o.hinted, hasHint: !!pre.meta?.hasHint, batchName: o.batchName || null, useGeneralTokens: !!o.useGeneralTokens, dry: !!o.dry };
  } else {
    if (kind === "reeval") o = { ...o, offer: query("reEvalRuns:getReEvalOffer", { versionId: pre.meta.versionId }) };
    ex = expectation(kind, arg, pre, o);
    if (ex.busy) fail(`refused: ${ex.busy} - wait, do not re-trigger`); // no flag clicks a job that is already running
    vars = { id, kind, arg, cost: ex.cost ?? null, costMax: ex.costMax ?? null, dialog: ex.dialog ?? null, textRe: ex.textRe ?? null, noDialog: !!ex.noDialog, noDialogOk: !!ex.noDialogOk, noCharge: !!ex.noCharge, useGeneralTokens: !!o.useGeneralTokens, dry: !!o.dry };
  }
  const label = kind + (arg != null && typeof arg !== "object" ? " " + arg : kind === "rollouts" ? ` ${o.count} x ${HARNESS_NAME[o.solver]}` : "");
  say(`web ${label}: pre-read  balance ${bal0}  expected cost ${ex.noCharge ? "none (no charge)" : ex.cost ?? "the button's, at most " + ex.costMax}${o.dry ? "  (DRY RUN: nothing is spent)" : ""}`);
  let r;
  try {
    r = sjs(body, { vars, timeout: 180 });
  } catch (e) {
    if (e.afterClick) fail(unknownState(label, id, e.message.split("\n")[0] + (e.dialogLeftOpen ? "; A DIALOG IS STILL OPEN on the page" : "")));
    if (e.cutOff) fail(`web ${label}: ${e.message.split("\n")[0]} Nothing was clicked; read olympus.sh status ${id} before running it again.`);
    throw e;
  }
  if (r.dry) {
    say(`web ${label}: DRY RUN - ${r.why || `found "${r.button.text}"${r.button.title ? ` (${r.button.title})` : ""}, enabled, cost ${r.button.cost ?? "none"}; nothing was clicked`}`);
    return { web: true, dry: true, ...r };
  }
  if (!r.clicked) fail(`web ${label}: NOT clicked - ${r.why}`);
  const post = () => {
    const now = board(id);
    return { now, ok: started(kind, kind === "rollouts" ? { count: Number(o.count), solver: o.solver } : arg, pre, now), bal: now.balance?.balance };
  };
  if (r.confirmed === false) {
    // the dialog was not confirmed by this command - but say "nothing was spent" only after looking
    let p;
    try {
      await sleep(Math.min(2500, POLL_MS));
      p = post();
    } catch (e) {
      fail(unknownState(label, id, `${r.why}; and the board could not be read afterwards`));
    }
    if (p.ok || (bal0 != null && p.bal != null && p.bal < bal0 - EPS)) fail(`web ${label}: ${r.why} - BUT the board shows it started or the balance moved (${bal0} -> ${p.bal}). Treat it as fired. Do NOT click again: olympus.sh status ${id}.`);
    fail(`web ${label}: clicked, NOT confirmed - ${r.why}. The board shows nothing started and the balance is unchanged (${bal0}).`);
  }
  say(`web ${label}: clicked "${r.button?.text ?? "Run Rollouts"}"${r.dialog ? ` -> "${r.dialog.title}" (${r.dialog.costText || "Cost: -"}${r.dialog.usesTickets ? ", revision tickets first" : ""}) -> Confirm` : r.state ? ` -> ${r.state.rows[0].count} x ${r.state.rows[0].solver}, evaluator ${r.state.rows[0].evaluator}, ${r.state.hinted ? "hinted" : "no hint"} -> ${r.state.launch} (${r.state.costText})` : " (no dialog)"}`);
  let p = null;
  try {
    for (let i = 0; i < POLLS && !(p && p.ok); i++) {
      await sleep(i === 0 ? Math.min(1500, POLL_MS) : POLL_MS);
      p = post();
    }
  } catch (e) {
    fail(unknownState(label, id, `the board could not be read after the click: ${e.message.split("\n")[0]}`));
  }
  if (!p.ok) fail(`web ${label}: clicked, but the board does not show it started after ${Math.round((POLLS * POLL_MS) / 1000)} s (balance ${bal0} -> ${p.bal}). Do NOT click again: read olympus.sh status ${id} and the ledger (prechecks.mjs balance ${id} --ledger 5) first.`);
  say(`web ${label}: STARTED - post-read confirms it  (balance ${bal0} -> ${p.bal}, spent ${bal0 != null && p.bal != null ? Math.round((bal0 - p.bal) * 100) / 100 : "?"})`);
  return { web: true, started: true, kind, arg, balanceBefore: bal0, balanceAfter: p.bal, dialog: r.dialog ?? r.state ?? null };
}

// ---------------------------------------------------------------- prechecks.mjs's client
// c.query(ref, args) reads through the page; c.action(ref, payload) is one of the clicks.
const refName = (r) => (typeof r === "string" ? r : r?.__oly ?? fail("not a function reference"));
function apiProxy(path = []) {
  return new Proxy(function () {}, {
    get: (_, k) => (k === "__oly" ? (path.length < 2 ? undefined : path.slice(0, -1).join("/") + ":" + path[path.length - 1]) : typeof k === "symbol" ? undefined : apiProxy([...path, String(k)])),
  });
}
export function webClient({ checkMode } = {}) {
  let problemId = null, versionId = null;
  const need = (payload) => {
    if (!problemId) fail("the web client has no problem id yet (problems.getWithLatestVersion was not read first)");
    if (payload && payload.versionId && versionId && payload.versionId !== versionId) fail("the web client was handed a version id that is not the one it read for this problem: refused");
    return problemId;
  };
  const done = (r) => {
    // a dry trigger clicked nothing: the caller must not go on to print "triggered"
    if (r && r.dry) fail("DRY RUN (OLYMPUS_WEB_DRY=1): the button was found and nothing was clicked - nothing was triggered.");
    return r;
  };
  const c = {
    query: async (ref, args) => {
      const name = refName(ref);
      const out = query(name, args);
      if (name === "problems:getWithLatestVersion" && args?.problemId) {
        problemId = needId(args.problemId);
        versionId = out?.latestVersion?._id ?? null;
      }
      return out;
    },
    mutation: async (ref) => fail(`refused on the website path: ${refName(ref)} is a direct backend write. Platform writes are clicks on the page (olympus.sh ...) while the CLI is down.`),
    action: async (ref, payload = {}) => {
      const name = refName(ref), o = { useGeneralTokens: !!payload.useGeneralTokens, dry: truthy(process.env.OLYMPUS_WEB_DRY) };
      switch (name) {
        case "contributorTokens:runAllChecksWithToken":
          if (payload.problemId && problemId && payload.problemId !== problemId) fail("the web client was handed another problem's id: refused");
          return done(await trigger("prechecks", need(payload), o));
        case "scopeGate:triggerScopeGate": return done(await trigger("scopegate", need(payload), o));
        case "dockerImage:buildVersionImage": return done(await trigger("build", need(payload), o));
        case "fpReview:requestFpCheck": return done(await trigger("trialqa", need(payload), o));
        case "runDynamicChecks:triggerDynamicCheck": return done(await trigger("check", need(payload), { ...o, arg: payload.checkKey, checkMode }));
        case "reEvalRuns:triggerReEvalRuns": return done(await trigger("reeval", need(payload), { ...o, runCount: payload.runCount ?? null }));
        case "runAgentRuns:triggerRuns": {
          const cfg = payload.configs || [];
          const solvers = new Set(cfg.map((x) => x.taskAgentType)), evals = new Set(cfg.map((x) => x.evalAgentType));
          if (cfg.length === 0 || solvers.size !== 1 || evals.size !== 1) fail("the website path launches one solver and one evaluator per batch");
          return done(await trigger("rollouts", need(payload), { ...o, solver: [...solvers][0], evaluator: [...evals][0], count: cfg.length, hinted: !!payload.hinted, batchName: payload.batchName }));
        }
        default: fail(`refused on the website path: no button is mapped to ${name} (references/web-map.md lists the eight that are)`);
      }
    },
  };
  return { c, api: apiProxy() };
}

// ---------------------------------------------------------------- the push (hash-verified)
function localText(path, key) {
  const bytes = readFileSync(path);
  const text = bytes.toString("utf8");
  const problems = [], notes = [];
  if (!Buffer.from(text, "utf8").equals(bytes)) problems.push("is not valid UTF-8 (it would not come back byte-identical)");
  if (text.charCodeAt(0) === 0xfeff) problems.push("starts with a byte-order mark");
  if (text.includes("\r")) problems.push(`contains ${text.split("\r").length - 1} carriage return(s): the page's editors turn CR and CRLF into LF, so it cannot round-trip`);
  if (bytes.length === 0) problems.push("is empty");
  if ((key === "testPatch" || key === "solutionPatch") && bytes.length && !/[^\n]\n$/.test(text)) notes.push(`${path} does not end in exactly one newline: the page rewrites that the next time someone clicks out of the editor, which changes its bytes`);
  return { path, bytes: bytes.length, text, sha: sha(bytes), problems, notes };
}

const SET_BODY = String.raw`
  await open(V.id);
  let f = await P('form');
  if (f.editorMode === 'ide') return { ok: false, why: 'the page is in the IDE editor mode (localStorage olympus-editor-mode=ide): the push drives the form editors only' };
  if (!f.fields.description) { const t = await P('mark', 'plain-tab', null, V.__nonce); if (t.found) { await clickMarked(t); await sleep(400); f = await P('form'); } }
  if (!f.fields[V.field]) return { ok: false, why: 'the ' + V.label + ' field is not on the page: ' + f.problems.join('; ') };
  if (f.fields[V.field].readOnly) return { ok: false, why: 'the ' + V.label + ' field is not editable (a locked, submitted or accepted version)' };
  // the editor under this label must hold the server's copy of THIS field before it is replaced
  const before = await P('stored', V.id);
  if (f.fields[V.field].value !== before[V.field]) return { ok: false, why: 'the ' + V.label + ' editor does not hold the server\'s ' + V.label + ' (' + f.fields[V.field].value.length + ' vs ' + before[V.field].length + ' chars): unsaved edits on the page, or the editors are not where the map says. Nothing was changed.' };
  const text = V.text;
  const set = V.field === 'description' ? await P('setTextarea', text) : await P('setEditor', V.field, text);
  if (!set.ok) return { ok: false, changed: true, why: 'setting the ' + V.label + ' editor failed: ' + set.why };
  let sawSaving = false, saved = false, last = null;
  const end = Date.now() + V.saveMs;
  while (Date.now() < end) {
    const st = await P('saveState');
    if (st === 'saving') sawSaving = true;
    last = await P('stored', V.id);
    if (last[V.field] === text && st !== 'saving') { saved = true; break; }
    await sleep(700);
  }
  return { ok: saved, changed: true, sawSaving, before: set.before, after: set.after, storedLen: last ? last[V.field].length : null, why: saved ? '' : 'the page did not save it within ' + Math.round(V.saveMs / 1000) + ' s: the server holds ' + (last ? last[V.field].length : '?') + ' chars, ' + text.length + ' were set (a save error toast, or a refused edit)' };
`;

const READBACK_BODY = String.raw`
  await open(V.id);
  await P('setSentinel', V.__nonce);
  await open(V.id, { reload: true });
  if (await P('hasSentinel', V.__nonce)) return { reloaded: false };
  let f = await P('form');
  if (!f.fields.description) { const t = await P('mark', 'plain-tab', null, V.__nonce); if (t.found) { await clickMarked(t); await sleep(400); } }
  const end = Date.now() + 20000;
  while (Date.now() < end) {
    f = await P('form');
    if (f.problems.length === 0 && f.saveState !== 'saving') break;
    await sleep(500);
  }
  return { reloaded: true, stored: await P('stored', V.id), form: f };
`;

// files: { description, dockerfile, testPatch, solutionPatch } -> local paths to SET;
// verify: the same keys -> local paths only COMPARED (a field that is not being pushed).
// A field in neither map must come back exactly as it was before the push.
export async function push(id, files, opts = {}) {
  needId(id);
  if (truthy(process.env.OLYMPUS_READONLY)) fail("OLYMPUS_READONLY is set: a push writes to the page - refused. Nothing was done.");
  const unlock = problemLock(id, "push refused");
  try {
    return await pushLocked(id, files, opts);
  } finally {
    unlock();
  }
}
async function pushLocked(id, files, { verify = {}, now = false } = {}) {
  const local = {};
  for (const k of Object.keys(files)) if (k in verify) fail(`push: ${FIELDS[k] ?? k} is given both to push and to verify - one or the other`);
  for (const [k, p] of [...Object.entries(files), ...Object.entries(verify)]) {
    if (!FIELDS[k]) fail(`push: unknown field ${k}`);
    if (typeof p !== "string" || !existsSync(p)) fail(`push: ${p} does not exist`);
    local[k] = localText(p, k);
    if (k in files && local[k].problems.length) fail(`push refused before anything was touched: ${p} ${local[k].problems.join("; ")}. Tell the user.`);
  }
  if (!Object.keys(files).length) fail("push: no fields to push");
  // what the last push through here left: an unverified one is not forgotten, and a stamp that is there but
  // cannot be read counts as one (the same rule as the CLI path)
  const prev = existsSync(stampPath(id)) ? (readStamp(id) ?? { ok: false, bad: ["the stamp of the last push could not be read"] }) : null;
  const b = board(id);
  const st0 = stored(id);
  if (st0.isLocked) fail(`push refused: v${st0.version} is LOCKED - its editors are read-only`);
  // runs are never cancelled: a push scratches every run in flight, whatever the flag
  if ((b.runs.runs || []).some((r) => active(r.status))) fail("push refused: rollouts are in flight on this version - a push would scratch them, and runs are never cancelled. olympus.sh rollouts-wait, then push.");
  const dc = b.checks.dynamicChecks || {};
  const busy = [
    ...Object.keys(dc).filter((k) => dc[k] && typeof dc[k] === "object" && active(dc[k].status)),
    ...(b.checks.prechecks || []).filter((s) => active(s.status)).map((s) => "precheck " + (s.stageId ?? s.stageName)),
    ...(b.checks.scopeGateState?.inFlight ? ["the Scope Gate"] : []),
    ...(active(b.checks.buildJob?.status) ? ["the image build"] : []),
    ...(b.runs.falsePositiveCheck?.state === "running" ? ["Trial QA"] : []),
  ];
  if (busy.length && !now) fail(`push refused: still running on this version: ${busy.join(", ")}. Wait for every triggered job, collect all feedback, then push one batched repair (--now is the user's word for these).`);
  // a field that is only compared is compared FIRST: a difference there stops before any editor is touched
  const early = Object.keys(verify).filter((k) => st0[k] !== local[k].text);
  if (early.length) {
    writeStamp(id, { version: st0.version, ok: false, bad: early.map((k) => `${FIELDS[k]} (not pushed) differs from ${local[k].path}`) });
    fail(`STOP - before anything was changed: ${early.map((k) => `the page's ${FIELDS[k]} (${s16(st0[k])}) is not ${local[k].path} (${local[k].sha.slice(0, 16)}), and it is not being pushed`).join("; ")}. Nothing is fired on this problem until all four fields match. Tell the user; push that file too (the Dockerfile: --with-dockerfile) or restore the local copy.`);
  }
  for (const k of Object.keys(local)) for (const n of local[k].notes) say("note: " + n);

  const todo = Object.keys(files).filter((k) => st0[k] !== local[k].text);
  say(`web push ${id} v${st0.version}: ${Object.keys(files).map((k) => `${FIELDS[k]} ${st0[k] === local[k].text ? "unchanged" : `${st0[k].length} -> ${local[k].text.length} chars`}`).join(", ")}`);
  // from here the page may be changed: the stamp says "not verified" until the read-back says otherwise
  writeStamp(id, { version: st0.version, ok: false, bad: ["a push started and has not been verified"] });
  const setLog = {};
  let died = null;
  for (const k of todo) {
    let r;
    try {
      r = sjs(SET_BODY, { vars: { id, field: k, label: FIELDS[k], text: local[k].text, saveMs: 90000 }, timeout: 180 });
    } catch (e) {
      r = { ok: false, why: "the snippet failed: " + e.message.split("\n")[0] };
      died = e;
    }
    setLog[k] = r;
    say(`  set ${FIELDS[k]}: ${r.ok ? `saved (${r.before} -> ${r.after} chars${r.sawSaving ? ', the page showed "Saving…" then "Saved"' : ""})` : "NOT SAVED - " + r.why}`);
    if (!r.ok) break; // stop setting; the read-back below still reports every field
  }
  let rb;
  try {
    rb = sjs(READBACK_BODY, { vars: { id }, timeout: 180 });
  } catch (e) {
    fail(`STOP - the push could not be read back (${e.message.split("\n")[0]}). The stamp reads "not verified": nothing is fired on ${id} until a push verifies. Tell the user.`);
  }
  if (!rb.reloaded) fail(`STOP - the page did not reload, so the read-back would only be the page's own memory. The stamp reads "not verified": nothing is fired on ${id}. Tell the user.`);
  const rows = [], bad = [];
  for (const k of Object.keys(FIELDS)) {
    const s = rb.stored[k] ?? "", e = rb.form.fields[k]?.value;
    const mode = k in files ? "pushed" : k in verify ? "compared" : "untouched";
    // pushed / compared: against the local file. untouched: against the server's copy before the push.
    const ref = local[k] ? local[k].sha : sha(st0[k] ?? "");
    const okS = sha(s) === ref, okE = e != null && sha(e) === ref;
    rows.push({ field: FIELDS[k], mode, local: ref.slice(0, 16), stored: s16(s), editor: e == null ? "MISSING" : s16(e), bytes: `${local[k] ? local[k].bytes : Buffer.byteLength(st0[k] ?? "")}/${Buffer.byteLength(s)}`, ok: okS && okE });
    if (!(okS && okE)) bad.push(`${FIELDS[k]} (${mode})`);
  }
  const against = rows.filter((r) => r.mode !== "untouched").length;
  // a field this push did not compare with a local file proves nothing about itself: after a push that did
  // not verify, only a push that compares all four clears the block
  const carried = !!prev && prev.ok !== true && against < 4 && bad.length === 0 && !died;
  writeStamp(id, { version: rb.stored.version, ok: bad.length === 0 && !died && !carried, bad: bad.length ? bad : died ? ["a set step failed although the read-back matches"] : carried ? [`an earlier push did not verify (${(prev.bad || ["no verified result"]).join(", ")}), and this one compared only ${against} of the 4 fields with local files`] : [], rows });
  console.log("--- round trip after reload: the reference vs the server's copy vs the editor's document (sha256) ---");
  console.log(["FIELD".padEnd(15), "HOW".padEnd(10), "REFERENCE".padEnd(17), "SERVER".padEnd(17), "EDITOR".padEnd(17), "BYTES ref/server".padEnd(18), "MATCH"].join(" "));
  for (const r of rows) console.log([r.field.padEnd(15), r.mode.padEnd(10), r.local.padEnd(17), r.stored.padEnd(17), r.editor.padEnd(17), r.bytes.padEnd(18), r.ok ? "yes" : "*** NO ***"].join(" "));
  console.log("(pushed, compared: the reference is the local file. untouched: the server's copy before this push.)");
  if (bad.length) fail(`STOP - the round trip is NOT byte-identical: ${bad.join(", ")}. Nothing is fired on this problem until a push verifies. Tell the user exactly this table.`);
  if (died) fail(`STOP - a set step failed (${died.message.split("\n")[0]}) although the read-back matches; push again so the result is verified by a run that did not fail.`);
  if (carried) fail(`STOP - this push verified the ${against} field(s) it compared, but an earlier push to ${id} did not verify (${(prev.bad || ["no verified result"]).join(", ")}), and a field that is not compared with a local file proves nothing about itself. Nothing is fired until ONE push compares all four fields with local files (olympus.sh push ${id} does: the three it pushes and the Dockerfile it verifies). Tell the user.`);
  console.log(`all 4 fields byte-identical after reload (${against} against local files, ${4 - against} unchanged from before the push) - the stamp is written (${stampPath(id)})`);
  if (against < 4) console.log(`note: ${4 - against} field(s) were not compared with a local file. The rule is all four: give each one to push or to --verify-*.`);
  return { ok: true, rows, setLog };
}

// ---------------------------------------------------------------- artifacts
function unzip(zip, dir) {
  mkdirSync(dir, { recursive: true });
  let r = spawnSync("unzip", ["-o", "-q", zip, "-d", dir], { encoding: "utf8" });
  if (r.error || r.status !== 0) r = spawnSync("python3", ["-I", "-c", "import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])", zip, dir], { encoding: "utf8" });
  if (r.error || r.status !== 0) fail(`could not unpack ${zip}: ${(r.stderr || r.error?.message || "").slice(0, 200)}`);
}
function runsIndex(dir) {
  const idx = {};
  if (!existsSync(dir)) return idx;
  for (const d of readdirSync(dir)) {
    const p = join(dir, d, "run.txt");
    if (!existsSync(p)) continue;
    const m = readFileSync(p, "utf8").match(/^Run ID:\s*(\S+)/m);
    if (m) idx[m[1]] = join(dir, d);
  }
  return idx;
}
export function downloadAllRuns(id) {
  needId(id);
  const root = join(WEB_HOME, id, "runs");
  const zip = join(root, "agent-runs.zip"), dir = join(root, "unzipped");
  mkdirSync(root, { recursive: true });
  const r = sjs(
    `await open(V.id);
     const m = await P('mark', 'download-all', null, V.__nonce);
     if (!m.found) return { ok: false, why: m.why };
     if (m.disabled) { await P('unmark'); return { ok: false, why: 'the button is disabled: ' + m.text }; }
     const waiting = page.waitForEvent('download', { timeout: 240000 });
     waiting.catch(() => {});
     await clickMarked(m);
     const dl = await waiting;
     await dl.saveAs(V.zip);
     return { ok: true, button: m.text, name: dl.suggestedFilename() };`,
    { vars: { id, zip }, timeout: 300 },
  );
  if (!r.ok) fail(`runs download: ${r.why}`);
  rmSync(dir, { recursive: true, force: true });
  unzip(zip, dir);
  say(`web: clicked "${r.button}" -> ${r.name} -> ${dir}`);
  return runsIndex(dir);
}
export function runArtifact(id, sel, key) {
  const file = RUN_FILES[key] ?? fail(`runs artifact: unknown key ${key} (keys: ${Object.keys(RUN_FILES).join(" ")})`);
  if (typeof sel !== "string" || !sel) fail("runs artifact: which run? (its id, an id prefix, or its label)");
  const rv = runsView(id);
  const runs = Array.isArray(rv.runs) ? rv.runs : [];
  const rid = (r) => String(r.id ?? r._id);
  const hits = runs.filter((r) => rid(r) === sel || r.label === sel);
  const pre = hits.length ? hits : runs.filter((r) => rid(r).startsWith(sel));
  if (pre.length !== 1) fail(`runs artifact: "${sel}" matches ${pre.length} run(s) on this version`);
  const run = rid(pre[0]);
  const dir = join(WEB_HOME, id, "runs", "unzipped");
  let idx = runsIndex(dir);
  if (!idx[run] || !existsSync(join(idx[run], file))) idx = downloadAllRuns(id);
  if (!idx[run]) fail(`runs artifact: run ${run} is not in "Download All" (the page excludes stale and scratched runs from it)`);
  const p = join(idx[run], file);
  if (!existsSync(p)) fail(`runs artifact: "${key}" not found for run ${run} (${existsSync(join(dir, "_download-errors.txt")) ? readFileSync(join(dir, "_download-errors.txt"), "utf8").trim().split("\n")[0] : "the zip has no " + file})`);
  return readFileSync(p, "utf8");
}
export function checkArtifact(id, check, key) {
  if (!CHECK_LABELS[check]) fail(`checks artifact: unknown check ${check} (keys: ${Object.keys(CHECK_LABELS).join(" ")})`);
  if (key === "p2pTests" || key === "f2pTests" || key === "flakyTests") {
    const out = checksView(id).dynamicChecks?.[check]?.output ?? {};
    const v = key === "p2pTests" ? out.passToPassTests : key === "f2pTests" ? out.failToPassTests : out.flakyTests;
    return (Array.isArray(v) ? v.join("\n") : JSON.stringify(v ?? null, null, 2)) + "\n";
  }
  const label = LOG_LABEL[key] ?? fail(`checks artifact: unknown key ${key} (keys: ${Object.keys(LOG_LABEL).join(" ")} p2pTests f2pTests flakyTests)`);
  const r = sjs(
    `await open(V.id);
     const m = await P('mark', 'log', { key: V.check, label: V.label }, V.__nonce);
     if (!m.found) return { ok: false, why: m.why };
     await clickMarked(m);
     const dlg = await waitDialog(10000);
     if (!dlg) return { ok: false, why: 'the log viewer did not open' };
     // the viewer must be this check's, and the tab must be the log asked for
     if (dlg.title.indexOf(V.checkLabel) !== 0) { await closeDialog(); return { ok: false, why: 'the viewer that opened is titled "' + dlg.title + '", not ' + V.checkLabel }; }
     const tab = await dialogClick('^' + V.label + '$');
     if (!tab.ok) { await closeDialog(); return { ok: false, why: 'the viewer has no ' + V.label + ' tab (' + tab.why + ')' }; }
     let text = null, prev = null;
     for (let i = 0; i < 40; i++) { await sleep(500); text = await P('dialogPre'); if (text != null && text === prev) break; prev = text; }
     await closeDialog();
     return { ok: text != null, text, why: 'the viewer shows no log text' };`,
    { vars: { id: needId(id), check, checkLabel: CHECK_LABELS[check], label }, timeout: 120 },
  );
  if (!r.ok) fail(`checks artifact ${check} ${key}: ${r.why}`);
  return r.text.endsWith("\n") ? r.text : r.text + "\n";
}

// ---------------------------------------------------------------- create (author)
// The site's Create flow: opening /challenges/new makes an empty draft and lands on its page;
// the form fields are then set and read back. A draft cannot be deleted, so once the id is
// known it is ALWAYS returned, whatever fails afterwards.
const CREATE_BODY = String.raw`
  await page.goto(V.__base + '/challenges/new', { waitUntil: 'domcontentloaded', timeout: 60000 });
  let id = null;
  const end = Date.now() + (V.waitMs || 60000);
  while (Date.now() < end) {
    const m = String(page.url()).match(/\/challenges\/([a-z0-9]{20,48})(?:[/?#]|$)/);
    if (m) { id = m[1]; break; }
    await sleep(400);
  }
  if (!id) return { ok: false, why: 'the site did not open a new draft (still at ' + page.url() + '): creation may be paused for this tier, or the session is signed out' };
  __note({ id });   // on disk at once: the draft exists from here on, whatever happens to this snippet
  const notes = [], info = [];
  try {
    await open(id, { panelMs: 6000 });
    const settle = async (field, want) => {
      const end2 = Date.now() + 30000;
      while (Date.now() < end2) { const s = await P('stored', id); if (String(s[field] ?? '') === want) return true; await sleep(700); }
      return false;
    };
    for (const [field, want] of V.inputs) {
      const r = await P('setInput', field, want);
      if (!r.ok) { notes.push(field + ': ' + r.why); continue; }
      const held = await settle(field, want);
      // the repository and issue inputs open a search popover as they change: close it
      if (field === 'githubRepoUrl' || field === 'githubIssueUrl') { await page.keyboard.press('Escape'); await sleep(200); }
      if (!held) notes.push(field + ': set on the page but the server does not hold "' + want + '"');
    }
    for (const [label, field, want, candidates] of V.selects) {
      const trig = await P('comboMark', label, V.__nonce);
      if (!trig.found) { notes.push(field + ': ' + trig.why); continue; }
      await clickMarked(trig);
      await sleep(350);
      const opt = await P('optionMark', candidates, 'exact', V.__nonce);
      if (!opt.found) { await page.keyboard.press('Escape'); await sleep(250); notes.push(field + ': no option for "' + want + '" - ' + opt.why); continue; }
      await clickMarked(opt);
      if (!(await settle(field, want))) notes.push(field + ': chosen on the page but the server does not hold "' + want + '"');
      else if (field === 'language') info.push('dockerfile: choosing the language made the site fill the Dockerfile with its ' + want + ' template - the first push must carry the Dockerfile');
    }
    return { ok: true, id, notes, info, stored: await P('stored', id) };
  } catch (e) {
    notes.push('the draft exists but setting its fields failed: ' + String((e && e.message) || e).split('\n')[0]);
    return { ok: true, id, notes, info, failed: true };
  }
`;
export function create(a) {
  const inputs = [["title", a.title], ["githubRepoUrl", a.repo], ["githubCommitHash", a.commit], ["githubIssueUrl", a["github-issue-url"]]].filter(([, v]) => typeof v === "string" && v);
  const selects = [];
  if (typeof a.language === "string" && a.language) selects.push(["Language", "language", a.language, [a.language, LANGUAGE_LABEL[a.language]].filter(Boolean)]);
  if (typeof a.category === "string" && a.category) selects.push(["Category", "category", a.category, [a.category]]);
  let r;
  try {
    r = sjs(CREATE_BODY, { vars: { inputs, selects, waitMs: Number(process.env.OLYMPUS_WEB_CREATE_WAIT_MS) || 0 }, timeout: 420 });
  } catch (e) {
    if (e.note?.id) r = { ok: true, id: e.note.id, notes: ["the draft was created but the command was cut off while setting its fields: " + e.message.split("\n")[0]], info: [], failed: true };
    else if (e.cutOff) fail(`problems create: ${e.message.split("\n")[0]} A DRAFT MAY EXIST: read \`problems mine --json\` before creating again - a draft cannot be deleted.`);
    else throw e;
  }
  if (!r.ok) fail(`problems create: ${r.why}`);
  for (const k of ["difficulty", "estimated-loc", "description"]) if (a[k]) r.info.push(`${k}: the page has no field for it (${k === "description" ? "it goes in with the push" : "record it in handoff.md and metadata.md"})`);
  return r;
}

// ---------------------------------------------------------------- the command line
// Every flag is known or the command stops: a mistyped --dry-run must never become a real click.
const STR_FLAGS = new Set(["out", "key", "status", "limit", "solver", "evaluator", "count", "batch-name", "description-file", "dockerfile", "test-patch", "solution-patch", "verify-description-file", "verify-dockerfile", "verify-test-patch", "verify-solution-patch", "title", "description", "repo", "commit", "language", "category", "difficulty", "estimated-loc", "github-issue-url", "hint-file", "solution-approach-file"]);
const BOOL_FLAGS = new Set(["target", "final", "json", "force", "dry-run", "now", "hinted", "use-general-tokens"]);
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
    } else fail(`unknown option --${name}; nothing was done (a mistyped --dry-run would otherwise be a real click)`);
  }
  return o;
}
// which options each command takes. --dry-run exists for `web click` alone: a command that cannot
// honour it must refuse it, or "dry" would write and click for real.
const EDIT_FLAGS = ["json", "now", "description-file", "dockerfile", "test-patch", "solution-patch", "verify-description-file", "verify-dockerfile", "verify-test-patch", "verify-solution-patch", "title", "description", "repo", "commit", "language", "category", "difficulty", "hint-file", "solution-approach-file", "github-issue-url"];
const FLAGS = {
  "source": [], "auth status": [], "checks view": ["json"], "runs view": ["json"], "problems view": ["json"],
  "problems mine": ["json", "status", "limit"], "problems download": ["json", "out", "force"],
  "problems edit": EDIT_FLAGS, "problems create": ["json", "title", "description", "repo", "commit", "language", "category", "difficulty", "estimated-loc", "github-issue-url"],
  "problems submit": ["json"], "problems version": ["json"], "runs artifact": ["json", "key"], "runs download": ["json"], "checks artifact": ["json", "key"],
  "web board": [], "web dom": [], "web form": [], "web check": [],
  "web click": ["target", "final", "dry-run", "use-general-tokens", "solver", "evaluator", "count", "hinted", "batch-name"],
};
const out = (v) => console.log(JSON.stringify(v, null, 2));
const NEVER_MSG = (what) => `refused: "${what}" is the user's own click on the website (the rule: the skill never clicks Submit or Lock Version). Tell the user the board is ready and give them the page: ${BASE}/challenges/<ID>`;
const codename = (v, what) => CODENAME[String(v ?? "").toLowerCase()] ?? fail(`--${what} must be nova, orion or vega (got "${v ?? ""}"); nothing was done`);

async function main(argv) {
  const a = parse(argv);
  const [g, s, x, y] = a._;
  const cmd = `${g ?? ""} ${s ?? ""}`.trim();
  if (FLAGS[cmd]) for (const k of Object.keys(a)) if (k !== "_" && !FLAGS[cmd].includes(k)) fail(`--${k} is not an option of "${cmd}"; nothing was done${k === "dry-run" ? " (this command has no dry run - it would have run for real)" : ""}`);
  if ((cmd === "problems edit" || cmd === "problems create") && truthy(process.env.OLYMPUS_WEB_DRY)) fail(`OLYMPUS_WEB_DRY is set and "${cmd}" has no dry run: nothing was done`);
  switch (cmd) {
    case "source": return console.log(source());
    case "auth status": {
      const st = authStatus();
      if (!st.ok) {
        console.log(`  NOT SIGNED IN on the website: ${st.text.split("\n").pop()}`);
        process.exit(1);
      }
      // the snippet contract, checked once here so a mismatch is found before a click depends on it
      let probe;
      try {
        probe = sjs(`await home(); return { url: String(page.url()) };`, { timeout: 90 });
      } catch (e) {
        console.log(`  Signed in to shipd.ai as ${st.user}, but \`shipd js\` does not run this skill's snippets: ${e.message.split("\n")[0]}`);
        process.exit(1);
      }
      return console.log(`  Signed in to shipd.ai as ${st.user} (the website session; the CLI is not used). shipd js answers; the page is at ${probe.url}`);
    }
    case "checks view": return out(checksView(x));
    case "runs view": return out(runsView(x));
    case "problems view": return out(problemView(x));
    case "problems mine": {
      const list = (sjs(`await home(); return await P('mine', V.status);`, { vars: { status: a.status ?? null } }) ?? []).sort((p, q2) => (q2._creationTime ?? 0) - (p._creationTime ?? 0));
      return out(list.slice(0, Number(a.limit) || 50));
    }
    case "problems download": {
      const st = stored(x);
      const dir = resolve(a.out ?? `olympus-${x}-v${st.version}`);
      if (existsSync(dir) && readdirSync(dir).length && !a.force) fail(`${dir} is not empty (use --force)`);
      mkdirSync(dir, { recursive: true });
      writeFileSync(join(dir, "task.md"), st.description);
      for (const [f, k] of [["Dockerfile", "dockerfile"], ["test.patch", "testPatch"], ["solution.patch", "solutionPatch"]]) if (st[k]) writeFileSync(join(dir, f), st[k]);
      writeFileSync(join(dir, "metadata.json"), JSON.stringify({ problemId: x, version: st.version, title: st.title, githubRepoUrl: st.githubRepoUrl, githubCommitHash: st.githubCommitHash, language: st.language, category: st.category, source: "web" }, null, 2) + "\n");
      return a.json ? out({ problemId: x, version: st.version, directory: dir }) : console.log(`  Downloaded ${x} v${st.version} to ${dir}`);
    }
    case "problems edit": {
      const files = {}, verify = {};
      for (const [flag, k] of [["description-file", "description"], ["dockerfile", "dockerfile"], ["test-patch", "testPatch"], ["solution-patch", "solutionPatch"]]) {
        if (a[flag] !== undefined) files[k] = a[flag];
        if (a["verify-" + flag] !== undefined) verify[k] = a["verify-" + flag];
      }
      const other = ["title", "description", "repo", "commit", "language", "category", "difficulty", "hint-file", "solution-approach-file", "github-issue-url"].filter((k) => a[k] !== undefined);
      if (other.length) fail(`problems edit on the website path sets the four editors only (--description-file --dockerfile --test-patch --solution-patch); not: ${other.map((k) => "--" + k).join(" ")}`);
      if (!Object.keys(files).length) fail("problems edit: no fields to update");
      await push(x, files, { verify, now: !!a.now });
      return;
    }
    case "problems create": {
      const r = create(a);
      if (a.json) out({ problemId: r.id, notes: r.notes, info: r.info });
      else console.log(`\n  Created challenge draft ${r.id}`);
      for (const n of r.info) say(`note: ${n}`);
      for (const n of r.notes) say(`NOT SET: ${n}`);
      if (r.failed || r.notes.length) {
        say(`the draft ${r.id} EXISTS and cannot be deleted: do not create another - fix what is listed above on this one.`);
        process.exit(3);
      }
      return;
    }
    case "problems submit": fail(NEVER_MSG("Submit"));
    case "problems version":
      if (x === "list") return out(sjs(`await home(); return await P('query', 'problems:listVersions', { problemId: V.id });`, { vars: { id: needId(y) } }));
      fail(NEVER_MSG("Lock Version"));
    case "runs artifact": {
      if (!a.key) fail("runs artifact: --key is required");
      const t = runArtifact(x, y, a.key);
      return void process.stdout.write(t.endsWith("\n") ? t : t + "\n");
    }
    case "runs download": return out(downloadAllRuns(x));
    case "checks artifact":
      if (!a.key) fail("checks artifact: --key is required");
      return void process.stdout.write(checkArtifact(x, y, a.key));
    case "web board": return out(board(x));
    case "web dom": return out(sjs(`await open(V.id); return await P('dom');`, { vars: { id: needId(x) } }));
    case "web form": {
      const f = sjs(`await open(V.id); return await P('form');`, { vars: { id: needId(x) } });
      for (const k of Object.keys(f.fields)) if (typeof f.fields[k].value === "string" && f.fields[k].value.length > 120) f.fields[k] = { chars: f.fields[k].value.length, sha256: sha(f.fields[k].value), readOnly: f.fields[k].readOnly };
      return out(f);
    }
    case "web check": {
      const b = board(x);
      const rows = crossCheck(b);
      console.log(["ROW".padEnd(24), "DATA".padEnd(18), "PAGE".padEnd(22), "MATCH"].join(" "));
      for (const r of rows) console.log([r.what.padEnd(24), r.data.padEnd(18), r.page.padEnd(22), r.ok ? "yes" : "*** DIFF ***"].join(" "));
      const ns = b.dom?.nextStep;
      console.log(`NEXT STEP (the page's own banner): ${ns ? ns.text + (ns.cta ? `   [${ns.cta.text}${ns.cta.disabled ? ", disabled" : ""}]` : "") : "none shown"}`);
      console.log(`save indicator: ${b.dom?.saveState}   editor mode: ${b.dom?.editorMode}   Submit / Lock Version: on the page, never clicked`);
      if (rows.some((r) => !r.ok)) {
        say("the board read from the page's data and what the page shows DIFFER on the rows marked - re-read once (a row may have moved between the two reads); if it stays, the page changed: references/web-map.md, then tell the user");
        process.exit(1);
      }
      return;
    }
    case "web click": {
      const kind = x, id = needId(y);
      const o = { dry: !!a["dry-run"] || truthy(process.env.OLYMPUS_WEB_DRY), useGeneralTokens: !!a["use-general-tokens"] };
      if (!["prechecks", "scopegate", "build", "trialqa", "reeval", "check", "step", "rollouts"].includes(kind)) fail(`web click: unknown trigger "${kind ?? ""}"`);
      if (a.target || a.final) {
        if (kind !== "check" || (a.target && a.final)) fail("--target or --final selects one web check.");
        o.checkMode = a.target ? "target" : "final";
      }
      if (kind === "check") o.arg = a._[4] ?? fail("web click check <ID> <checkKey>: the check key is missing");
      if (kind === "step") o.arg = [1, 2, 3].includes(Number(a._[4])) ? Number(a._[4]) : fail("web click step <ID> <1|2|3>: the step is missing");
      const extra = a._[kind === "check" || kind === "step" ? 5 : 4];
      if (extra !== undefined) fail(`web click ${kind}: unexpected extra argument "${extra}"; nothing was done`);
      if (kind === "rollouts") {
        if (!/^\d+$/.test(String(a.count ?? ""))) fail("web click rollouts: --count N is required (1-20); nothing was done");
        Object.assign(o, { solver: codename(a.solver, "solver"), evaluator: codename(a.evaluator, "evaluator"), count: Number(a.count), hinted: !!a.hinted, batchName: a["batch-name"] ?? null });
      } else for (const k of ["solver", "evaluator", "count", "batch-name", "hinted"]) if (a[k] !== undefined) fail(`--${k} belongs to "web click rollouts"; nothing was done`);
      return out(await trigger(kind, id, o));
    }
    default:
      fail(
        `shipd-web.mjs: unknown command "${a._.join(" ")}"\n  reads:    checks view <ID> --json | runs view <ID> --json | problems view <ID> --json | problems mine --json | problems download <ID> --out DIR --force\n            runs artifact <ID> <run> --key K | checks artifact <ID> <check> --key K | auth status | source\n            web board <ID> | web dom <ID> | web form <ID> | web check <ID>\n  writes:   problems edit <ID> --description-file F --test-patch F --solution-patch F [--dockerfile F | --verify-dockerfile F] [--now]\n            problems create --title T --repo URL --commit SHA --language L --category C --json\n  clicks:   web click prechecks|scopegate|build|trialqa|reeval <ID> [--dry-run]\n            web click check <ID> <checkKey> | web click step <ID> <1|2|3>\n            web click rollouts <ID> --solver nova|orion|vega --evaluator nova|orion|vega --count N [--hinted] [--batch-name NAME] [--dry-run]\n  never:    problems submit, problems version create (Submit and Lock Version are the user's clicks)`,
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
