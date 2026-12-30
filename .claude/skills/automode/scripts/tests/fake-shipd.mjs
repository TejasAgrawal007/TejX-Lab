#!/usr/bin/env node
// fake-shipd.mjs - a stand-in for /opt/shipd/shipd, for tests/web.sh only.
//
// `shipd js` here runs the snippet for real (same contract: an async function body with `page`,
// `ctx`, `require`; prints OK + the return value or ERR + the stack), against a simulated page
// whose state lives in $FAKE_SHIPD_STATE. Every string handed to page.evaluate is compiled
// (never run) so a syntax error in a page expression fails the test, and every one must be a
// call into web-inpage.js (`__oly.<fn>(...)`), answered from the state. It simulates the
// platform just enough to walk each path: a click opens the spend dialog, Confirm starts the
// job and charges the balance, an editor set is saved two reads later (or truncated, or never,
// when the scenario says so). What the locators do on a real DOM is tests/dom.mjs's job.
import { copyFileSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";

const STATE = process.env.FAKE_SHIPD_STATE;
const S = JSON.parse(readFileSync(STATE, "utf8"));
const save = () => writeFileSync(STATE, JSON.stringify(S));
const log = (e) => (S.log = [...(S.log || []), e]);
const sc = S.scenario || {};
const LABELS = { verifyTests: "Verify Tests", verifySolution: "Verify Solution", verifyFlakiness: "Verify Flakiness", descriptionQuality: "Task Prompt Quality", solutionQuality: "Solution Quality", rewardHacking: "Reward Hacking", verifyFairness: "Test Quality" };
const PRICE = { verifyTests: 0.5, verifySolution: 0.5, verifyFlakiness: 0.5, descriptionQuality: 4, solutionQuality: 12, rewardHacking: 2, verifyFairness: 12 };
const STEPS = { 1: ["verifyTests", "verifySolution", "verifyFlakiness", "descriptionQuality"], 2: ["solutionQuality", "rewardHacking"], 3: ["verifyFairness"] };
const RUN_PRICE = { Nova: 8, Orion: 16, Vega: 20 }; // the run prices live on 8 Dec 2026 (Vega was 10)
const HARNESS = { Nova: "gemini_cli", Orion: "codex_cli", Vega: "claude_code" };
// the runner giving up on its own: it prints ERR and exits; the snippet's catch never runs
const cut = (why) => { save(); console.log("ERR Error: snippet timed out (" + why + ")"); process.exit(1); };
const verdict = (c) => String(c?.output?.verdict ?? c?.verdict ?? "");
const isActive = (s) => ["running", "pending", "queued"].includes(String(s));
const passFresh = (c) => !!c && !c.stale && /pass/i.test(verdict(c)) && !isActive(c.status);
const tail = (t) => { const m = String(t).match(/(?:^|\s)(\d+(?:\.\d+)?)\s*$/); return m ? Number(m[1]) : null; };
const B = (text, o = {}) => ({ text, title: o.title || "", disabled: !!o.disabled, cost: tail(text) });

function checkRow(k) {
  const c = (S.checks.dynamicChecks || {})[k];
  const icon = !c || !c.status ? "none" : isActive(c.status) ? "running" : /pass/i.test(verdict(c)) ? "pass" : /fail/i.test(verdict(c)) ? "fail" : "none";
  const locked = (STEPS[2].includes(k) && !passFresh(S.checks.dynamicChecks.verifySolution)) || (k === "verifyFairness" && !passFresh(S.checks.dynamicChecks.solutionQuality));
  const price = sc.buttonCost?.[k] ?? PRICE[k];
  return { text: LABELS[k] + (c?.stale ? " STALE " : " ") + price, icon, stale: !!c?.stale, button: B(String(price), { title: locked ? "Verify Solution must pass before this check can run." : `Re-run (${price} token)`, disabled: locked }) };
}
function stepBtn(n) {
  const cost = sc.stepCost?.[n] ?? STEPS[n].reduce((a, k) => a + PRICE[k], 0);
  const locked = (n === 2 && !passFresh(S.checks.dynamicChecks.verifySolution)) || (n === 3 && !passFresh(S.checks.dynamicChecks.solutionQuality));
  return { text: `Step ${n} Re-run (${STEPS[n].length}) ${cost}`, button: B(`Re-run (${STEPS[n].length}) ${cost}`, { disabled: locked }) };
}
function dom() {
  const pcAll = (S.checks.prechecks || []).every((s) => s.status === "pass");
  const sg = S.checks.scopeGateState || {};
  const runs = S.runs.runs || [];
  const valid = runs.filter((r) => !r.stale && r.scratched !== true && ["completed", "failed"].includes(r.status));
  const rt = runs.length === 0 ? "Rollouts Run rollouts to test problem difficulty" : runs.some((r) => isActive(r.status)) ? "Rollouts running..." : `${valid.length} valid runs`;
  const out = {
    url: S.url, search: "", title: "fake", saveState: S.pendingSave ? "saving" : "saved", editorMode: sc.editorMode || "form", skipSingleRunConfirm: !!sc.skipConfirm,
    nextStep: { text: "Run one agent to verify your tests and problem setup work before committing to a full batch.", cta: B("Run Quick Check", { disabled: true }) },
    header: { balance: sc.domBalance ?? S.balance.balance, cap: 1500, tier: "Diamond", version: sc.domVersion ?? S.view.latestVersion.version, submit: B("Submit"), lockVersion: B("Lock Version") },
    sections: {
      prechecks: { text: (pcAll ? "All checks passed 14 successful" : "2 checks failed") + " Re-run Checks 0.50", buttons: [B("Re-run Checks 0.50")] },
      scopegate: { text: "Scope Gate Verifies your task is original" + (sg.inFlight ? " Running…" : "") + (sg.fresh === false && sg.latestVerdict ? " Stale — the content was edited" : ""), buttons: [B("Re-run 4", { disabled: !!sc.scopeDisabled })] },
      build: { text: (S.checks.imageStatus?.hasImage && !S.checks.imageStatus?.stale ? "Build ready Image built and up to date." : "Build needed") + " Rebuild 0.5", buttons: [B(sc.buildButton ?? "Rebuild 0.5")] },
      quality: { text: "quality", buttons: [] },
      rollouts: { text: rt, buttons: [B("Run Rollouts", { disabled: !!sc.rolloutsDisabled }), ...(sc.reevalButton ? [B(sc.reevalButton)] : [])] },
      trialqa: { text: "Trial QA Checks every graded rollout's result", buttons: sc.trialqaButton ? [B(sc.trialqaButton)] : [] },
    },
    checks: {}, steps: { 1: stepBtn(1), 2: stepBtn(2), 3: stepBtn(3) }, downloads: [], dialog: dialogInfo(),
  };
  for (const k of Object.keys(LABELS)) out.checks[k] = checkRow(k);
  if (sc.domFlip) out.checks[sc.domFlip].icon = "fail";
  return out;
}
function dialogInfo() {
  const d = S.dialog;
  if (!d) return null;
  if (d.kind === "rollouts") {
    const cost = sc.dialogCost ?? d.rows.reduce((a, x) => a + x.count * (RUN_PRICE[x.solver.split(" ")[0]] ?? 0), 0), n = d.rows.reduce((a, x) => a + x.count, 0);
    return { title: "Run Rollouts", text: `Run Rollouts Cost: ${cost} tokens (${n} runs)`, cost, costText: `Cost: ${cost} tokens (${n} runs)`, runs: n, usesTickets: !!d.tickets, pre: null, buttons: [B("Cancel"), { text: "", title: "Custom configuration", disabled: false }, B(`Run ${n} Agent${n === 1 ? "" : "s"}`)] };
  }
  if (d.kind === "log") return { title: sc.logTitle ?? d.title, text: d.title, cost: null, costText: "", runs: null, usesTickets: false, pre: d.pre.length, buttons: [B("Overview"), B(d.label), B("Close")] };
  const costText = sc.dialogCostText ?? `Cost: ${d.cost} tokens`;
  const m = costText.match(/Cost:\s*([\d.,]+)\s*tokens?\b/);
  return { title: d.title, text: `${d.title} ${costText}`, cost: m ? Number(m[1]) : null, costText, runs: null, usesTickets: !!d.tickets, pre: null, buttons: [B("Cancel"), ...(d.tickets ? [B("Use tokens instead →")] : sc.tickets ? [B("← Use revision tickets instead")] : []), B("Confirm")] };
}
const setMark = (kind, arg, nonce, b) => {
  S.marked = { kind, arg, nonce, text: b.text, title: b.title || "" };
  return { found: true, text: b.text, title: b.title || "", disabled: !!b.disabled, cost: b.cost ?? tail(b.text), noCharge: /no charge/i.test(b.text), nonce };
};
function mark(kind, arg, nonce) {
  S.marked = null;
  const d = dom();
  let b = null, why = "";
  if (kind === "prechecks") b = d.sections.prechecks.buttons[0];
  else if (kind === "scopegate") b = d.sections.scopegate.buttons[0];
  else if (kind === "build") b = d.sections.build.buttons[0];
  else if (kind === "check") b = d.checks[arg]?.button;
  else if (kind === "step") b = d.steps[arg]?.button;
  else if (kind === "rollouts") b = d.sections.rollouts.buttons[0];
  else if (kind === "trialqa") { b = d.sections.trialqa.buttons[0]; why = "no button matching /^(Re-run|Run|Finish)/ in the trialqa section (its buttons: none)"; }
  else if (kind === "reeval") { b = d.sections.rollouts.buttons.find((x) => /^Re-eval \d+/.test(x.text)); why = "no button matching /^Re-eval \\d+/ in the rollouts section"; }
  else if (kind === "download-all") { b = (S.runs.runs || []).length ? B(`Download All (${S.runs.runs.length})`) : null; why = "0 'Download All (n)' buttons in the runs section"; }
  else if (kind === "log") b = sc.noLog ? null : B(arg.label);
  else if (kind === "plain-tab") b = B("Plain");
  else if (kind === "dialog-button") {
    const di = dialogInfo();
    const re = new RegExp(arg);
    const hits = di ? di.buttons.filter((x) => re.test(x.text) || (x.text === "" && re.test(x.title))) : [];
    b = hits.length === 1 ? hits[0] : null;
    why = `${hits.length} dialog buttons match /${arg}/`;
  }
  if (!b) return { found: false, why: why || "not found" };
  if (/^(Submit|Lock Version)\b/i.test(b.text)) return { found: false, why: "refused" };
  return setMark(kind, arg, nonce, b);
}
function startJob(a) {
  if (sc.noStart) return;
  const dc = S.checks.dynamicChecks;
  const charge = (n) => (S.balance.balance = Math.round((S.balance.balance - n) * 100) / 100);
  if (a.kind === "prechecks") { S.checks.prechecks = S.checks.prechecks.map((s) => ({ ...s, _creationTime: Date.now(), status: "running" })); charge(0.5); }
  else if (a.kind === "check") { dc[a.arg] = { ...(dc[a.arg] || {}), status: "running", stale: false, jobId: "j" + Date.now() }; charge(PRICE[a.arg]); }
  else if (a.kind === "step") { for (const k of STEPS[a.arg]) dc[k] = { ...(dc[k] || {}), status: "running", stale: false, jobId: "j" + Date.now() }; charge(STEPS[a.arg].reduce((x, k) => x + PRICE[k], 0)); }
  else if (a.kind === "scopegate") { S.checks.scopeGateState.inFlight = true; charge(4); }
  else if (a.kind === "build") { S.checks.buildJob = { _id: "job" + Date.now(), status: "running" }; charge(0.5); }
  else if (a.kind === "trialqa") { S.runs.falsePositiveCheck = { ...S.runs.falsePositiveCheck, state: "running" }; charge(S.runs.falsePositiveCheck.tokenCost ?? 0); }
  else if (a.kind === "reeval") { for (const r of S.runs.runs) r.status = "pending"; charge(sc.reevalOffer?.tokenCost ?? 0); }
}
function click() {
  const m = S.marked;
  if (!m) throw new Error("fake: click with nothing marked");
  log({ click: m.kind, arg: m.arg ?? null, text: m.text || m.title });
  if (/^(Submit|Lock Version)/.test(m.text)) throw new Error("fake: SUBMIT OR LOCK VERSION WAS CLICKED");
  S.clicks = (S.clicks || 0) + 1;
  if (m.kind === "dialog-button") {
    const d = S.dialog;
    if (/^Confirm$/.test(m.text)) { startJob(d.action); S.dialog = null; }
    else if (/^Run \d+ Agents?$/.test(m.text)) {
      if (!sc.noStart) { for (const r of d.rows) for (let i = 0; i < r.count; i++) S.runs.runs.push({ id: "run" + (S.runs.runs.length + 1), status: "pending", taskAgentType: HARNESS[r.solver], hinted: !!d.hint }); S.balance.balance -= d.rows.reduce((a, x) => a + x.count * RUN_PRICE[x.solver], 0); }
      if (sc.strayRun) S.runs.runs.push({ id: "stray" + (S.runs.runs.length + 1), status: "pending", ...sc.strayRun });
      S.dialog = null;
    } else if (/^(Cancel|Close)$/.test(m.text)) S.dialog = null;
    else if (/^Use tokens instead/.test(m.text)) d.tickets = sc.ticketsStick ? true : false;
    else if (m.title === "Custom configuration") d.rows = Array.from({ length: sc.customRows ?? 1 }, (_, i) => ({ solver: i ? "Vega" : "Nova", evaluator: "Vega", count: 5 }));
  } else if (m.kind === "mix-remove") S.dialog.rows.pop();
  else if (m.kind === "mix-combo") S.dialog.selectOpen = m.arg;
  else if (m.kind === "mix-option") { S.dialog.rows[0][S.dialog.selectOpen] = m.arg; S.dialog.selectOpen = null; }
  else if (m.kind === "mix-hint") S.dialog.hint = !S.dialog.hint;
  else if (m.kind === "create-combo") S.selectOpen = true;
  else if (m.kind === "create-option") { S.view.latestVersion[S.createField] = m.arg; S.selectOpen = false; }
  else if (m.kind === "rollouts") S.dialog = { kind: "rollouts", tickets: !!sc.tickets, rows: [{ solver: "Nova", evaluator: "Vega", count: 4 }, { solver: "Orion", evaluator: "Vega", count: 4 }, { solver: "Vega", evaluator: "Vega", count: 4 }], hint: sc.hasHint && !sc.hintMissing ? sc.hintDefault !== false : null };
  else if (m.kind === "log") S.dialog = { kind: "log", title: LABELS[m.arg.key], label: m.arg.label, pre: `fake ${m.arg.label} of ${m.arg.key}\nline 2\n` };
  else if (m.kind === "build") { if (!sc.buildSilent) startJob({ kind: "build" }); if (sc.buildDialog) S.dialog = { kind: "confirm", title: sc.buildDialog, cost: 0.5, action: { kind: "none" } }; }
  else if (m.kind === "check" && sc.skipConfirm) startJob({ kind: "check", arg: m.arg });
  else if (m.kind === "trialqa" && /no charge/.test(m.text)) startJob({ kind: "trialqa" });
  else if (["prechecks", "scopegate", "check", "step", "trialqa", "reeval"].includes(m.kind)) {
    const cost = m.kind === "prechecks" ? 0.5 : m.kind === "scopegate" ? 4 : m.kind === "check" ? PRICE[m.arg] : m.kind === "step" ? STEPS[m.arg].reduce((a, k) => a + PRICE[k], 0) : m.kind === "trialqa" ? S.runs.falsePositiveCheck.tokenCost : sc.reevalOffer?.tokenCost;
    const title = m.kind === "prechecks" ? "Run Prechecks" : m.kind === "scopegate" ? "Re-run Scope Gate" : m.kind === "check" ? "Run " + LABELS[m.arg] : m.kind === "step" ? `Run Step ${m.arg} checks` : m.kind === "trialqa" ? "Run Trial QA" : `Re-evaluate ${sc.reevalOffer?.runCount} rollouts`;
    if (!sc.noDialog) S.dialog = { kind: "confirm", title: sc.dialogTitle ?? title, cost: sc.dialogCost ?? cost, tickets: !!sc.tickets, action: { kind: m.kind, arg: m.arg } };
  }
  S.marked = null;
  if (sc.fpDrift && m.kind === "trialqa") S.runs.falsePositiveCheck = { ...S.runs.falsePositiveCheck, state: sc.fpDrift };
  if (sc.cutAfterClicks && S.clicks >= sc.cutAfterClicks) cut("after click " + S.clicks);
}
function storedNow() {
  if (S.pendingSave && ++S.pendingSave.reads >= 2) {
    const f = S.pendingSave.field;
    if (sc.saveFails !== f) S.fields[f] = sc.truncate === f ? S.form[f].slice(0, sc.truncateAt ?? 65536) : S.form[f];
    else S.form[f] = S.fields[f]; // the page drops the pending value when the save errors
    S.pendingSave = null;
  }
  const lv = S.view.latestVersion;
  return { version: lv.version, isLocked: !!sc.locked, title: S.view.title, ...S.fields, githubRepoUrl: lv.githubRepoUrl ?? null, githubCommitHash: lv.githubCommitHash ?? null, githubIssueUrl: lv.githubIssueUrl ?? null, language: lv.language ?? null, category: lv.category ?? null, lastDraftEditedAt: 1 };
}
const QUERIES = {
  "problems:getWithLatestVersion": () => ({ ...S.view, latestVersion: { ...S.view.latestVersion, ...S.fields } }),
  "stages:getByVersion": () => S.checks.prechecks, "runDynamicChecks:getDynamicChecks": () => S.checks.dynamicChecks,
  "submissionReadiness:getSubmissionReadiness": () => S.checks.readiness, "scopeGate:getScopeGate": () => S.checks.scopeGateState,
  "dockerImage:getImageStatus": () => S.checks.imageStatus, "dockerImage:getLatestBuildJobForVersion": () => S.checks.buildJob,
  "runAgentRuns:getAgentRuns": () => S.runs.runs, "runAgentRuns:getAgentRunCriteria": () => S.runs.criteria, "fpReview:getFpCheckForVersion": () => S.runs.falsePositiveCheck,
  "contributorTokens:getBalance": () => S.balance, "contributorTokens:getTransactions": () => [], "problems:listVersions": () => [{ version: 0 }],
  "reEvalRuns:getReEvalOffer": () => sc.reevalOffer ?? { eligible: false, reason: "no_runs" },
};
function lib(fn, args) {
  if (!S.signedIn) throw new Error("NOT SIGNED IN: the site redirected to /quests/olympus/sign-in");
  if (sc.throwOn === fn && (S.clicks || 0) >= (sc.throwAfterClicks ?? 0)) throw new Error("fake: " + fn + " failed (scenario)");
  if (sc.cutOn === fn && (S.clicks || 0) >= (sc.cutAfterClicksOn ?? 0)) cut("at " + fn);
  const d = S.dialog;
  switch (fn) {
    case "ready": return { ok: true, url: S.url };
    case "checksView": return S.checks;
    case "runsView": return S.runs;
    case "problemView": return { ...S.view, latestVersion: { ...S.view.latestVersion, ...S.fields } };
    case "balance": return S.balance;
    case "meta": return { problemId: S.view._id, versionId: S.view.latestVersion._id, version: S.view.latestVersion.version, isLocked: !!sc.locked, status: S.view.status, hasHint: !!sc.hasHint };
    case "mine": return [S.view];
    case "query": return S.extra && args[0] in S.extra ? S.extra[args[0]] : (QUERIES[args[0]] || (() => null))();
    case "stored": return storedNow();
    case "form": {
      const fields = Object.fromEntries(Object.keys(S.form).map((k) => [k, { value: sc.editorMismatch === k ? S.form[k] + "x" : S.form[k], readOnly: !!sc.readOnlyEditors }]));
      return { saveState: S.pendingSave ? "saving" : "saved", editorMode: sc.editorMode || "form", problems: [], fields };
    }
    case "saveState": return S.pendingSave ? "saving" : "saved";
    case "setEditor": { const [f, t] = args; const before = S.form[f].length; S.form[f] = t; S.pendingSave = { field: f, reads: 0 }; return { ok: true, before, after: t.length, why: "" }; }
    case "setTextarea": { const before = S.form.description.length; S.form.description = args[0]; S.pendingSave = { field: "description", reads: 0 }; return { ok: true, before, after: args[0].length, why: "" }; }
    case "setInput": { const [f, v] = args; if (sc.inputFails !== f) { if (f === "title") S.view.title = v; else S.view.latestVersion[f] = v; } return { ok: true, after: v.length, why: "" }; }
    case "dom": return dom();
    case "dialog": return dialogInfo();
    case "dialogPre": return d?.pre ?? null;
    case "mark": return mark(...args);
    case "markedInfo": return S.marked && S.marked.nonce === args[0] ? { text: sc.rerender ? "Something else" : S.marked.text, title: S.marked.title, disabled: false, visible: true } : null;
    case "unmark": S.marked = null; return true;
    case "setSentinel": S.sentinel = args[0]; return true;
    case "hasSentinel": return S.sentinel === args[0];
    case "mixRows": return d?.kind === "rollouts" ? { rows: d.rows.map((r) => ({ ...r })) } : { rows: null, why: "no dialog is open" };
    case "mixMark": {
      const [what, nonce] = args;
      if (what === "remove-last") return d.rows.length > 1 ? setMark("mix-remove", null, nonce, { text: "" }) : { found: false, why: "one row left: nothing to remove" };
      if (what === "hint") return d.hint === null ? { found: false, why: "no Include hint box in the dialog" } : setMark("mix-hint", null, nonce, { text: "" });
      return setMark("mix-combo", what, nonce, { text: d.rows[0][what] });
    }
    case "optionMark": {
      const [names, mode, nonce] = args;
      if (mode === "prefix") {
        if (sc.lockedSolver === names) return { found: false, why: "the option is locked: " + names + " Locked" };
        return setMark("mix-option", names, nonce, { text: names });
      }
      if (sc.noOption === S.createField) return { found: false, why: "0 options match " + JSON.stringify(names) + " (options: Go | Python)" };
      return setMark("create-option", names[0], nonce, { text: names[names.length - 1] });
    }
    case "hintState": return sc.hintUnknown ? { known: false, why: "an Include hint label without a checkbox" } : d.hint === null ? { known: true, present: false, checked: null } : { known: true, present: true, checked: !!d.hint };
    case "mixSetCount": d.rows[0].count = sc.countSticks === false ? d.rows[0].count : Number(args[0]); return { ok: true };
    case "setBatchName": d.batch = args[0]; return { ok: true };
    case "comboMark": { S.createField = String(args[0]).toLowerCase(); return setMark("create-combo", null, args[1], { text: "current" }); }
    default: throw new Error("fake: no answer for __oly." + fn);
  }
}
const page = {
  url: () => S.url,
  goto: async (u) => {
    log({ goto: u });
    if (!sc.noReload) S.sentinel = null;
    if (/\/challenges\/new$/.test(u)) {
      if (sc.createPaused) { S.url = u; return; }
      S.url = u.replace(/new$/, "kh7newdraft0000000000000000000000");
      S.view = { _id: "kh7newdraft0000000000000000000000", title: "", status: "draft", latestVersion: { _id: "vnew", version: 0, isLocked: false } };
      S.fields = { description: "", dockerfile: "", testPatch: "", solutionPatch: "" }; S.form = { ...S.fields };
    } else S.url = u;
    S.dialog = null;
  },
  reload: async () => log({ reload: true }),
  evaluate: async (expr) => {
    if (typeof expr !== "string") throw new Error("fake: page.evaluate expects a string here");
    new Function("return " + expr); // compile only: a syntax error in a page expression fails the test
    const m = expr.match(/return await __oly\.(\w+)\(\.\.\.(\[[\s\S]*\])\);\}\)\(\)$/);
    if (!m) throw new Error("fake: a page expression that is not a call into web-inpage.js: " + expr.slice(-160));
    return lib(m[1], JSON.parse(m[2]));
  },
  locator: (sel) => ({ click: async () => { const n = (sel.match(/data-oly-target="([^"]+)"/) || [])[1]; if (!S.marked || S.marked.nonce !== n) throw new Error("fake: locator " + sel + " matches nothing marked"); click(); } }),
  keyboard: { press: async (k) => { log({ key: k }); if (k === "Escape") { if (S.dialog?.selectOpen != null) S.dialog.selectOpen = null; else if (S.selectOpen) S.selectOpen = false; else if (!sc.dialogSticks) S.dialog = null; } } },
  waitForEvent: (ev) => { log({ waitFor: ev }); return Promise.resolve({ saveAs: async (p) => copyFileSync(process.env.FAKE_SHIPD_ZIP, p), suggestedFilename: () => "agent-runs.zip" }); },
};

const [cmd] = process.argv.slice(2);
if (cmd === "start") {
  console.log(S.signedIn ? "SIGNED IN as fakeuser" : "NOT SIGNED IN");
} else if (cmd === "js") {
  const code = readFileSync(0, "utf8");
  const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor;
  if (sc.scriptMode) {
    // a runner that evaluates a script, not a function body: `return` is illegal at the top
    try { new Function(code); } catch (e) { /* unreachable: a function body always compiles here */ }
    if (/^\s*return 'olyweb';\s*$/m.test(code)) { console.log("ERR SyntaxError: Illegal return statement"); process.exit(1); }
    const p = (0, eval)("(page, ctx, require) => " + code.trim().replace(/;?\s*$/, ""))(page, {}, createRequire(import.meta.url));
    console.log("OK [object Promise]");
    await p; // the fake still lets it finish so the test can see the late result
    save();
  } else {
    try {
      const v = await new AsyncFunction("page", "ctx", "require", code)(page, {}, createRequire(import.meta.url));
      save();
      console.log("OK " + JSON.stringify(v));
    } catch (e) {
      save();
      console.log("ERR " + (e?.stack ?? e));
      process.exit(1);
    }
  }
} else {
  console.error("fake-shipd: " + cmd + "?");
  process.exit(2);
}
