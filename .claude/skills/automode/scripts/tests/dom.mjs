#!/usr/bin/env node
// dom.mjs - the locators of web-inpage.js on a small DOM (domshim.mjs). The first page mirrors
// what was read off the live problem page on 2026-11-18 (references/web-map.md section 3); the
// others are the shapes that could send a click to the wrong place: a section with no button of
// its own, a row whose button is gone, a label that appears twice, a layout that moved.
import { h, load } from "./domshim.mjs";

let pass = 0, failn = 0;
const eq = (name, got, want) => {
  const g = JSON.stringify(got), w = JSON.stringify(want);
  if (g === w) pass++;
  else {
    failn++;
    console.log(`FAIL: ${name}\n      got:    ${g}\n      wanted: ${w}`);
  }
};
const N = "nTEST";
const btn = (text, attrs = {}) => h("button", attrs, text);
const icon = (title) => h("button", { title }, h("svg", { class: "lucide lucide-book" }));
const docs = (t) => icon(t + " docs");
const svg = (c) => h("svg", { class: "lucide " + c });
// a check as the live page lays it out: a wrapper holding the row and, beside it, its log buttons
const check = (label, cost, o = {}) =>
  h("div", { class: "check" },
    h("div", { class: "row", "data-flex": "" }, svg(o.icon || "lucide-check text-amber-500"), h("span", null, label), ...(o.stale === false ? [] : [h("span", null, "STALE")]), ...(o.note ? [h("span", null, o.note)] : []),
      ...(o.noRun ? [] : [h("button", { title: o.locked ? "Verify Solution must pass before this check can run." : `Re-run (${cost} token)`, ...(o.locked ? { disabled: "" } : {}) }, svg("lucide-rotate-cw"), String(cost))])),
    ...(o.logs ? [h("div", { class: "logs", "data-flex": "" }, ...o.logs.map((l) => btn(l)))] : []));
const step = (n, sub, run, ...checks) => h("div", { class: "step" }, h("div", { class: "hdr", "data-flex": "" }, h("span", null, "Step " + n), h("span", null, sub), ...(run ? [run] : [])), h("div", { class: "checks" }, ...checks));
const card = (...kids) => h("div", { class: "rounded-lg border bg-card" }, ...kids);
const head = (title, ...kids) => h("div", { class: "head", "data-flex": "" }, h("p", null, title), ...kids);

function livePage(o = {}) {
  return h("body", null,
    h("header", { "data-flex": "" }, btn("1,141/1500 Diamond"), h("span", null, "Draft"), h("span", null, "Saved"), btn("Submit")),
    h("section", { id: "agent-runs-section" }, h("p", null, "Rollouts"), ...(o.runs ? [btn("Download selected", { disabled: "" }), btn(`Download All (${o.runs})`)] : [h("p", null, "No rollouts yet"), btn("Run Rollouts")])),
    h("div", { class: "versions", "data-flex": "" }, btn("v0 Draft"), btn("Lock Version"), btn("Compare versions", { disabled: "" })),
    card(head("All checks passed", docs("Prechecks"), btn("Re-run Checks 0.50"))),
    card(head("Scope Gate", docs("Scope Gate"), btn("Re-run 4", { disabled: "" })), h("p", null, "Stale — the content was edited since this verdict")),
    card(
      h("div", { class: "border-b build", "data-flex": "" }, h("p", null, "Build ready"), docs("Build"), h("button", { title: "463865447569.dkr.ecr.us-west-2.amazonaws.com/x" }, "Rebuild", h("span", null, "0.5"))),
      head("Task Prompt Quality failed", docs("Quality checks")),
      step(1, "Starts right away", o.step1 === undefined ? btn("Re-run (4) 5.5") : o.step1,
        check("Verify Tests", 0.5, { logs: ["Build Log", "Test Log"], ...(o.verifyTests || {}) }),
        check("Verify Solution", 0.5, { logs: ["Build Log", "Base Test Log", "New Test Log", "P2P (1306)", "F2P (54)"] }),
        check("Verify Flakiness", 0.5, { logs: ["Build Log", "Test Log"] }),
        check("Task Prompt Quality", 4, { icon: "lucide-x" })),
      step(2, "Starts after Verify Solution passes", btn("Re-run (2) 14", { disabled: "" }),
        check("Solution Quality", 12, { locked: true, note: "Runs after Verify Solution passes" }),
        check("Reward Hacking", 2, { locked: true, icon: "lucide-minus", stale: false })),
      step(3, "Starts after Solution Quality passes", btn("Re-run (1) 12", { disabled: "" }), check("Test Quality", 12, { locked: true }))),
    card(head("Rollouts", docs("Rollouts"), ...(o.reeval ? [btn(o.reeval)] : []), btn("Run Rollouts", { disabled: "" })),
      h("div", { class: "next", "data-flex": "" }, h("span", null, "NEXT STEP"), h("p", null, "Run one agent to verify your tests and problem setup work before committing to a full batch."), btn("Run Quick Check", { disabled: "" }))),
    card(head("Trial QA", docs("Trial QA"), ...(o.trialqa ? [btn(o.trialqa)] : [])), h("p", null, "Checks every graded rollout's result: no wrong passes, no unfair fails.")),
    ...(o.extra || []));
}
const text = (r) => (r.found ? r.text + (r.disabled ? " (D)" : "") : "NOT FOUND");

// ---- 1. the page as read live: every trigger finds its own button -----------------------------------
{
  const o = load(livePage());
  eq("prechecks", text(o.mark("prechecks", null, N)), "Re-run Checks 0.50");
  eq("scopegate", text(o.mark("scopegate", null, N)), "Re-run 4 (D)");
  eq("build", text(o.mark("build", null, N)), "Rebuild 0.5");
  eq("build cost", o.mark("build", null, N).cost, 0.5);
  eq("step 1", text(o.mark("step", 1, N)), "Re-run (4) 5.5");
  eq("step 1 cost", o.mark("step", 1, N).cost, 5.5);
  eq("step 2", text(o.mark("step", 2, N)), "Re-run (2) 14 (D)");
  eq("step 3", text(o.mark("step", 3, N)), "Re-run (1) 12 (D)");
  eq("check verifyTests", [text(o.mark("check", "verifyTests", N)), o.mark("check", "verifyTests", N).title], ["0.5", "Re-run (0.5 token)"]);
  eq("check descriptionQuality", [text(o.mark("check", "descriptionQuality", N)), o.mark("check", "descriptionQuality", N).cost], ["4", 4]);
  eq("check solutionQuality is locked", text(o.mark("check", "solutionQuality", N)), "12 (D)");
  eq("rollouts", text(o.mark("rollouts", null, N)), "Run Rollouts (D)");
  eq("trialqa: the section has no button", text(o.mark("trialqa", null, N)), "NOT FOUND");
  eq("reeval: no button", text(o.mark("reeval", null, N)), "NOT FOUND");
  eq("download-all: no runs yet", text(o.mark("download-all", null, N)), "NOT FOUND");
  eq("log verifySolution / New Test Log", text(o.mark("log", { key: "verifySolution", label: "New Test Log" }, N)), "New Test Log");
  eq("log verifyTests / Build Log", text(o.mark("log", { key: "verifyTests", label: "Build Log" }, N)), "Build Log");
  eq("log verifySolution / P2P", text(o.mark("log", { key: "verifySolution", label: "P2P" }, N)), "P2P (1306)");
  eq("log descriptionQuality has none", text(o.mark("log", { key: "descriptionQuality", label: "Build Log" }, N)), "NOT FOUND");
  const d = o.dom();
  eq("dom: icons", Object.fromEntries(Object.entries(d.checks).map(([k, v]) => [k, v.icon + (v.stale ? " STALE" : "")])), { verifyTests: "pass STALE", verifySolution: "pass STALE", verifyFlakiness: "pass STALE", descriptionQuality: "fail STALE", solutionQuality: "pass STALE", rewardHacking: "none", verifyFairness: "pass STALE" });
  eq("dom: next step", [d.nextStep.text, d.nextStep.cta.text, d.nextStep.cta.disabled], ["Run one agent to verify your tests and problem setup work before committing to a full batch.", "Run Quick Check", true]);
  eq("dom: header", [d.header.balance, d.header.cap, d.header.version, d.saveState], [1141, 1500, 0, "saved"]);
  eq("dom: sections present", Object.keys(d.sections).filter((k) => d.sections[k]), ["prechecks", "scopegate", "build", "quality", "rollouts", "trialqa"]);
  eq("only one element is tagged at a time", (o.mark("prechecks", null, N), o.mark("build", null, N), o.markedInfo(N).text), "Rebuild 0.5");
  eq("markedInfo for another nonce", o.markedInfo("other"), null);
}
// ---- 2. the same page with runs: the downloads live in the runs section, the re-eval in the card ----
{
  const o = load(livePage({ runs: 16, reeval: "Re-eval 12 40.8", trialqa: "Run 30" }));
  eq("download-all", text(o.mark("download-all", null, N)), "Download All (16)");
  eq("reeval", [text(o.mark("reeval", null, N)), o.mark("reeval", null, N).cost], ["Re-eval 12 40.8", 40.8]);
  eq("trialqa", [text(o.mark("trialqa", null, N)), o.mark("trialqa", null, N).cost, o.mark("trialqa", null, N).noCharge], ["Run 30", 30, false]);
  eq("a results toggle is not the re-eval trigger", text(load(livePage({ runs: 16, reeval: "Re-evaluation 2/16 solves" })).mark("reeval", null, N)), "NOT FOUND");
  eq("trialqa free run", [text(load(livePage({ trialqa: "Finish no charge" })).mark("trialqa", null, N)), load(livePage({ trialqa: "Finish no charge" })).mark("trialqa", null, N).noCharge], ["Finish no charge", true]);
}
// ---- 3. never: Submit, Lock Version - by text, by title, by aria-label -------------------------------
{
  const dlg = h("div", { role: "dialog" }, h("h2", null, "Are you sure?"), btn("Cancel"), btn("Submit"), btn("Lock Version"), h("button", { title: "Submit" }, svg("lucide-send")), h("button", { "aria-label": "Lock Version" }, svg("lucide-lock")), btn("Confirm"));
  const o = load(livePage({ extra: [dlg] }));
  eq("dialog Submit is refused", o.mark("dialog-button", "^Submit$", N).found, false);
  eq("dialog Lock Version is refused", o.mark("dialog-button", "^Lock Version$", N).found, false);
  eq("an icon button titled Submit is refused", o.mark("dialog-button", "^Submit", N).found, false);
  eq("nothing is left tagged after a refusal", o.markedInfo(N), null);
  eq("Confirm is found", text(o.mark("dialog-button", "^Confirm$", N)), "Confirm");
}
// ---- 4. shapes that could send a click elsewhere ----------------------------------------------------------
{
  // Step 1's own button reads "Running…": Step 2's must not be taken for it
  const o = load(livePage({ step1: btn("Running…", { disabled: "" }) }));
  eq("step 1 with no run button of its own", text(o.mark("step", 1, N)), "NOT FOUND");
  eq("step 2 is still its own", text(o.mark("step", 2, N)), "Re-run (2) 14 (D)");
}
{
  // a row whose run button is gone (running): a sibling's 0.5 must not be taken
  const o = load(livePage({ verifyTests: { noRun: true, icon: "animate-spin", logs: ["Build Log", "Test Log"] } }));
  eq("a check with no run button of its own", text(o.mark("check", "verifyTests", N)), "NOT FOUND");
  eq("its neighbour is unaffected", text(o.mark("check", "verifyFlakiness", N)), "0.5");
}
{
  // the label twice: a summary line names the check before its row
  const summary = h("div", { class: "summary", "data-flex": "" }, h("span", null, "Task Prompt Quality"), h("span", null, "failed"));
  const page = h("body", null, card(head("Quality", docs("Quality checks")), summary, step(1, "Starts right away", btn("Re-run (4) 5.5"), check("Verify Tests", 0.5), check("Task Prompt Quality", 4, { icon: "lucide-x" }))));
  const o = load(page);
  eq("a label that also heads a summary line", [text(o.mark("check", "descriptionQuality", N)), o.dom().checks.descriptionQuality.icon], ["4", "fail"]);
}
{
  // rows with no wrapper of their own: the log buttons of one check must not serve another
  const flat = (label, cost, logs) => h("div", { class: "row", "data-flex": "" }, svg("lucide-check"), h("span", null, label), ...(logs || []).map((l) => btn(l)), h("button", { title: `Re-run (${cost} token)` }, String(cost)));
  const page = h("body", null, card(head("Quality", docs("Quality checks")), h("div", { class: "rows" }, flat("Verify Tests", 0.5, ["Build Log"]), flat("Verify Solution", 0.5), flat("Verify Flakiness", 0.5))));
  const o = load(page);
  eq("a log button of another check", text(o.mark("log", { key: "verifySolution", label: "Build Log" }, N)), "NOT FOUND");
  eq("its own log button", text(o.mark("log", { key: "verifyTests", label: "Build Log" }, N)), "Build Log");
}
{
  // the layout moved: one card around two sections. Nothing is found in it.
  const page = h("body", null, card(head("Scope Gate", docs("Scope Gate"), btn("Re-run 4")), head("Trial QA", docs("Trial QA"))));
  const o = load(page);
  eq("trialqa inside the Scope Gate's card", text(o.mark("trialqa", null, N)), "NOT FOUND");
  eq("scopegate in a shared card", text(o.mark("scopegate", null, N)), "NOT FOUND");
  eq("and the reason is said", /also holds/.test(o.mark("scopegate", null, N).why), true);
}
{
  // two buttons that both match inside one section
  const page = h("body", null, card(head("All checks passed", docs("Prechecks"), btn("Re-run Checks 0.50"), btn("Run Checks 0.50"))));
  eq("two candidates in one section", text(load(page).mark("prechecks", null, N)), "NOT FOUND");
}
{
  // a read-only version (accepted): no run buttons, verifiers keep their log buttons, the rest have none
  const ro = (label, o = {}) => h("div", { class: "check" }, h("div", { class: "row", "data-flex": "" }, svg(o.icon || "lucide-check"), h("span", null, label), ...(o.stale ? [h("span", null, "STALE")] : [])), ...(o.logs ? [h("div", { class: "logs", "data-flex": "" }, ...o.logs.map((l) => btn(l)))] : []));
  const page = h("body", null, card(head("All checks passed", docs("Quality checks")),
    h("div", { class: "step" }, h("p", null, "Step 1 ", h("span", null, "Starts right away")), h("div", { class: "checks" }, ro("Verify Tests", { logs: ["Build Log", "Test Log"] }), ro("Verify Solution", { logs: ["Build Log", "Base Test Log"] }), ro("Verify Flakiness", { logs: ["Build Log"] }), ro("Task Prompt Quality", { stale: true, icon: "lucide-x" }))),
    h("div", { class: "step" }, h("p", null, "Step 2 ", h("span", null, "Starts after Verify Solution passes")), h("div", { class: "checks" }, ro("Solution Quality"), ro("Reward Hacking", { icon: "lucide-minus" })))));
  const o = load(page);
  const d = o.dom();
  eq("read-only page: every row is still read", Object.fromEntries(Object.entries(d.checks).filter(([, v]) => v).map(([k, v]) => [k, v.icon + (v.stale ? " STALE" : "")])), { verifyTests: "pass", verifySolution: "pass", verifyFlakiness: "pass", descriptionQuality: "fail STALE", solutionQuality: "pass", rewardHacking: "none" });
  eq("read-only page: no run button to click", [text(o.mark("check", "verifyTests", N)), text(o.mark("check", "descriptionQuality", N)), text(o.mark("step", 1, N))], ["NOT FOUND", "NOT FOUND", "NOT FOUND"]);
  eq("read-only page: its own log", text(o.mark("log", { key: "verifySolution", label: "Base Test Log" }, N)), "Base Test Log");
}
// ---- 5. dialogs ----------------------------------------------------------------------------------------------
const confirmDlg = (title, cost, ...more) => h("div", { role: "dialog" }, h("h2", null, title), h("p", null, cost), ...more, h("div", { "data-flex": "" }, btn("Cancel"), btn("Confirm")));
{
  const info = (...a) => load(livePage({ extra: [confirmDlg(...a)] })).dialog();
  eq("Cost: 4 tokens", [info("Run Scope Gate", "Cost: 4 tokens").title, info("Run Scope Gate", "Cost: 4 tokens").cost], ["Run Scope Gate", 4]);
  eq("Cost: 0.5 tokens", info("Run Prechecks", "Cost: 0.5 tokens").cost, 0.5);
  eq("a struck-out price with a note is not a price", info("Run Scope Gate", "Cost: 4 free").cost, null);
  eq("a struck-out price with a new price is not a price", info("Run Scope Gate", "Cost: 4 2 tokens").cost, null);
  eq("no Cost line", info("Something", "Are you sure?").cost, null);
  eq("a cost that is not a number is not a price", [info("Run Scope Gate", "Cost: 1.2.3 tokens").cost, info("Run Scope Gate", "Cost: . tokens").cost, info("Run Scope Gate", "Cost: ... tokens").cost], [null, null, null]);
  eq("a thousands separator is read", info("Run Trial QA", "Cost: 1,030 tokens").cost, 1030);
  eq("revision tickets in use", info("Run Scope Gate", "Cost: 4 tokens", btn("Use tokens instead →")).usesTickets, true);
  eq("tokens in use after the switch", info("Run Scope Gate", "Cost: 4 tokens", btn("← Use revision tickets instead")).usesTickets, false);
  // a popover (the repository search) carries role=dialog too: it is not a dialog
  const pop = h("div", { "data-radix-popper-content-wrapper": "" }, h("div", { role: "dialog", "data-slot": "popover-content" }, h("p", null, "vitejs/vite")));
  eq("a popover is not a dialog", load(livePage({ extra: [pop] })).dialog(), null);
  eq("a dialog above a popover is the dialog", load(livePage({ extra: [confirmDlg("Run Prechecks", "Cost: 0.5 tokens"), pop] })).dialog().title, "Run Prechecks");
}
// ---- 6. the Run Rollouts dialog --------------------------------------------------------------------------------
{
  const combo = (t) => h("button", { role: "combobox" }, t);
  const mixRow = (s, e, n) => h("div", { class: "mixrow", "data-flex": "" }, combo(s), combo(e), h("div", { "data-flex": "" }, h("button", null, svg("lucide-minus")), h("input", { type: "number", value: String(n) }), h("button", null, svg("lucide-plus"))), h("span", null, String(n * 8)), h("button", null, svg("lucide-trash")));
  const rollouts = (rows, o = {}) => h("div", { role: "dialog" }, h("h2", null, "Run Rollouts"), h("p", null, "Configure which rollouts to run and how many."),
    h("div", null, h("label", null, "Batch name"), h("input", { placeholder: "nov-18" })),
    h("div", { class: "mix" }, ...rows, btn("Add agent type")),
    ...(o.hint === undefined ? [] : [h("label", null, h("input", { type: "checkbox", ...(o.hint ? { checked: "" } : {}) }), h("span", null, "Include hint"))]),
    h("div", { "data-flex": "" }, h("span", null, "Cost: "), h("span", null, `${o.cost ?? 64} tokens`), h("span", null, `(${o.runs ?? 4} runs)`)),
    h("div", { "data-flex": "" }, btn("Cancel"), h("button", { title: "Custom configuration" }, svg("lucide-settings")), btn(`Run ${o.runs ?? 4} Agents`)));
  const one = load(livePage({ extra: [rollouts([mixRow("Orion", "Vega", 4)], { hint: true })] }));
  eq("mixRows", one.mixRows().rows, [{ solver: "Orion", evaluator: "Vega", count: 4 }]);
  eq("dialog cost and runs", [one.dialog().cost, one.dialog().runs, one.dialog().title], [64, 4, "Run Rollouts"]);
  eq("launch button by its own text", text(one.mark("dialog-button", "^Run 4 Agents?$", N)), "Run 4 Agents");
  eq("the icon button by its title", one.mark("dialog-button", "^Custom configuration$", N).title, "Custom configuration");
  eq("hint box read", one.hintState(), { known: true, present: true, checked: true });
  eq("one row: nothing to remove", one.mixMark("remove-last", N).found, false);
  eq("solver select", text(one.mixMark("solver", N)), "Orion");
  eq("evaluator select", text(one.mixMark("evaluator", N)), "Vega");
  const two = load(livePage({ extra: [rollouts([mixRow("Nova", "Vega", 5), mixRow("Vega", "Vega", 5)])] }));
  eq("no hint box", two.hintState(), { known: true, present: false, checked: null });
  const rm = two.mixMark("remove-last", N);
  eq("remove-last tags an icon button of the last row", [rm.found, rm.text], [true, ""]);
  eq("with two rows a select is not offered", two.mixMark("solver", N).found, false);
  // options render outside the dialog, in a popper
  const opts = (...names) => h("div", { "data-radix-popper-content-wrapper": "" }, h("div", { role: "listbox" }, ...names.map((n) => h("div", { role: "option", ...(/Locked/.test(n) ? { "data-disabled": "" } : {}) }, n))));
  const sel = load(livePage({ extra: [rollouts([mixRow("Nova", "Vega", 5)]), opts("Vega", "Orion Locked", "Nova", "Castor")] }));
  eq("an option by name", text(sel.optionMark("Vega", "prefix", N)), "Vega");
  eq("a locked option is refused", sel.optionMark("Orion", "prefix", N).found, false);
  eq("an unknown option", sel.optionMark("Sirius", "prefix", N).found, false);
  const lang = load(livePage({ extra: [opts("Python", "TypeScript", "JavaScript", "Go", "Rust", "C++", "Java")] }));
  eq("the cpp slug finds C++", text(lang.optionMark(["cpp", "C++"], "exact", N)), "C++");
  eq("java does not match JavaScript", text(lang.optionMark(["java", "Java"], "exact", N)), "Java");
  eq("an unknown language", lang.optionMark(["cobol"], "exact", N).found, false);
  // not the Run Rollouts dialog: the mix helpers answer nothing
  const other = load(livePage({ extra: [confirmDlg("Run Prechecks", "Cost: 0.5 tokens")] }));
  eq("mix helpers outside Run Rollouts", [other.mixRows().rows, other.hintState().known], [null, false]);
}
// ---- 7. the form: which editor is which, and whether it can be edited -----------------------------------------
{
  const ed = (label, doc, editable) => {
    const content = h("div", { class: "cm-content", contenteditable: editable ? "true" : "false" });
    content.cmTile = { view: { state: { doc: { toString: () => doc, length: doc.length, lines: doc.split("\n").length }, readOnly: false }, dispatch() {} } };
    return h("div", { class: "field" }, h("label", null, label + " *"), h("div", { class: "cm-editor" }, h("div", { class: "cm-scroller" }, content)));
  };
  const formPage = (editable) => h("body", null, h("div", { class: "fields" },
    h("div", null, h("label", null, "Language *"), h("button", { role: "combobox" }, "TypeScript")), h("div", null, h("label", null, "Category *"), h("button", { role: "combobox" }, "Feature Request")),
    ed("Dockerfile", "FROM x\n", editable), ed("Test Patch", "diff a\n", editable), ed("Solution Patch", "diff b\n", editable)));
  const f = load(formPage(true)).form();
  eq("each editor under its own label", [f.fields.dockerfile.value, f.fields.testPatch.value, f.fields.solutionPatch.value], ["FROM x\n", "diff a\n", "diff b\n"]);
  eq("editable editors", [f.fields.testPatch.readOnly, f.fields.language.value, f.fields.category.value], [false, "TypeScript", "Feature Request"]);
  const ro = load(formPage(false));
  eq("contenteditable=false is read-only, whatever the state facet says", ro.form().fields.testPatch.readOnly, true);
  eq("and it is not written to", ro.setEditor("testPatch", "x").ok, false);
  eq("comboMark by label", text(load(formPage(true)).comboMark("Category", N)), "Feature Request");
}
console.log(`dom.mjs: ${pass} passed, ${failn} failed`);
process.exit(failn ? 1 : 0);
