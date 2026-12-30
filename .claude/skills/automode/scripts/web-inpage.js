// web-inpage.js - the part of the website data source that runs INSIDE the shipd.ai page.
//
// shipd-web.mjs reads this file as text and evaluates it in the page (Playwright page.evaluate
// of a string); the last statement leaves `__oly` in scope. Everything here is a READ, except
// the setters at the bottom (setEditor, setTextarea, setInput, mixSetCount, setBatchName), which
// change the page's own form state through the element's API and are called only by the push,
// the create flow and the Run Rollouts dialog. Nothing in this file clicks: a click is a real
// pointer event that shipd-web.mjs sends through Playwright, on an element this file has only
// LOCATED and tagged (tag()). Every tagged element passes one gate, tag(), which refuses
// Submit and Lock Version by text, title and aria-label.
//
// Selectors are recorded, with how each was learned, in references/web-map.md. The page carries
// no data-testid: sections are found from their "<Section> docs" help buttons, rows from their
// label text, and a button is only ever searched inside its own section or row.
const __oly = (() => {
  "use strict";
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const T = (el) => ((el && (el.innerText || el.textContent)) || "").replace(/\s+/g, " ").trim();
  const vis = (el) => {
    if (!el || !el.getBoundingClientRect) return false;
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0;
  };
  const rctx = () => {
    try {
      return window.__TSR_ROUTER__.options.context || null;
    } catch (e) {
      return null;
    }
  };
  const fref = (name) => ({ [Symbol.for("functionName")]: name });
  const PRECHECK_STAGES = ["github_setup", "problem_and_tests", "plagiarism_review", "dockerfile", "solution_patch"];
  const CHECK_LABELS = {
    verifyTests: "Verify Tests",
    verifySolution: "Verify Solution",
    verifyFlakiness: "Verify Flakiness",
    descriptionQuality: "Task Prompt Quality",
    solutionQuality: "Solution Quality",
    rewardHacking: "Reward Hacking",
    verifyFairness: "Test Quality",
  };
  const SECTION_DOCS = {
    prechecks: "Prechecks docs",
    scopegate: "Scope Gate docs",
    build: "Build docs",
    quality: "Quality checks docs",
    rollouts: "Rollouts docs",
    trialqa: "Trial QA docs",
  };
  const EDITOR_LABELS = { dockerfile: "Dockerfile", testPatch: "Test Patch", solutionPatch: "Solution Patch" };
  const NEVER = /^\s*(Submit|Lock Version)\b/i; // the user's rule: these two are never clicked

  // ------------------------------------------------------------------ readiness
  const signedOut = () => /\/sign-(in|up)(\/|$)/.test(location.pathname);

  async function ready(timeoutMs) {
    const limit = timeoutMs || 45000;
    const end = Date.now() + limit;
    let last = "";
    while (Date.now() < end) {
      if (signedOut()) throw new Error("NOT SIGNED IN: the site redirected to " + location.pathname + " (shipd start; shipd login <email>, shipd code <6 digits> are the user's)");
      const c = rctx();
      if (c && c.convexClient) {
        try {
          const b = await Promise.race([
            c.convexClient.query(fref("contributorTokens:getBalance"), {}),
            sleep(8000).then(() => {
              throw new Error("the balance read timed out");
            }),
          ]);
          if (b && typeof b === "object") return { ok: true, url: location.href };
          last = "the balance read returned " + JSON.stringify(b) + " (signed out?)";
        } catch (e) {
          last = String((e && e.message) || e);
        }
      } else last = "the page's data layer is not up yet";
      await sleep(500);
    }
    throw new Error("page not ready after " + Math.round(limit / 1000) + " s: " + last);
  }

  // ------------------------------------------------------------------ data (the page's own client)
  // The same Convex queries the page subscribes to, read once through the page's own
  // authenticated client. Queries only: this file never calls a mutation or an action.
  const q = (name, args) => rctx().convexClient.query(fref(name), args || {});
  const soft = (p, d) => p.catch(() => d);

  function latestStages(stages) {
    const list = Array.isArray(stages) ? stages : [];
    if (list.length === 0) return [];
    const newest = Math.max(...list.map((s) => Number(s._creationTime || 0)));
    const latest = new Map();
    for (const s of list.filter((x) => Number(x._creationTime || 0) >= newest - 1000)) {
      const key = String(s.stageId || s.stageName || s._id || "unknown");
      const cur = latest.get(key);
      if (!cur || Number(s._creationTime || 0) >= Number(cur._creationTime || 0)) latest.set(key, s);
    }
    return PRECHECK_STAGES.map((k) => latest.get(k)).filter(Boolean);
  }

  async function pv(id) {
    const data = await q("problems:getWithLatestVersion", { problemId: id });
    if (!data) throw new Error("challenge not found, or not this account's: " + id);
    if (!data.latestVersion) throw new Error("no version on " + id);
    return { problem: data, version: data.latestVersion };
  }

  // `olympus checks view <ID> --json`
  async function checksView(id) {
    const { version } = await pv(id);
    const v = { versionId: version._id };
    const [stages, dynamicChecks, readiness, scopeGateState, imageStatus, buildJob] = await Promise.all([
      q("stages:getByVersion", v),
      q("runDynamicChecks:getDynamicChecks", v),
      q("submissionReadiness:getSubmissionReadiness", { problemId: id }),
      q("scopeGate:getScopeGate", v),
      q("dockerImage:getImageStatus", v),
      q("dockerImage:getLatestBuildJobForVersion", v),
    ]);
    return { prechecks: latestStages(stages), dynamicChecks, readiness, scopeGateState, imageStatus, buildJob, version: version.version };
  }

  // `olympus runs view <ID> --json`
  async function runsView(id) {
    const { version } = await pv(id);
    const v = { versionId: version._id };
    const [runs, criteria, fp] = await Promise.all([q("runAgentRuns:getAgentRuns", v), q("runAgentRuns:getAgentRunCriteria", v), q("fpReview:getFpCheckForVersion", v)]);
    return { runs, criteria, falsePositiveCheck: fp, version: version.version };
  }

  // `olympus problems view <ID> --json`
  async function problemView(id) {
    const { problem, version } = await pv(id);
    const v = { versionId: version._id };
    const [stages, dynamicChecks, runs, criteria, readiness, reviews] = await Promise.all([
      soft(q("stages:getByVersion", v), []),
      soft(q("runDynamicChecks:getDynamicChecks", v), null),
      soft(q("runAgentRuns:getAgentRuns", v), null),
      soft(q("runAgentRuns:getAgentRunCriteria", v), null),
      soft(q("submissionReadiness:getSubmissionReadiness", { problemId: id }), null),
      soft(q("reviews:getReviewHistory", { problemId: id }), []),
    ]);
    return { ...problem, checks: { stages, dynamicChecks, readiness }, runs: { agentRuns: runs, criteria }, reviews };
  }

  // the four pushed fields as the server stores them, in full
  async function stored(id) {
    const { problem, version } = await pv(id);
    const nz = (v) => (v == null ? null : v);
    return {
      version: version.version,
      isLocked: !!version.isLocked,
      title: nz(problem.title),
      description: version.description == null ? "" : version.description,
      dockerfile: version.dockerfile == null ? "" : version.dockerfile,
      testPatch: version.testPatch == null ? "" : version.testPatch,
      solutionPatch: version.solutionPatch == null ? "" : version.solutionPatch,
      githubRepoUrl: nz(version.githubRepoUrl),
      githubCommitHash: nz(version.githubCommitHash),
      githubIssueUrl: nz(version.githubIssueUrl),
      language: nz(version.language),
      category: nz(version.category),
      lastDraftEditedAt: nz(problem.lastDraftEditedAt),
    };
  }

  // what a trigger needs to know about the version and no board document carries
  async function meta(id) {
    const { problem, version } = await pv(id);
    return { problemId: id, versionId: version._id, version: version.version, isLocked: !!version.isLocked, status: problem.status == null ? null : problem.status, hasHint: !!(version.hintText && String(version.hintText).trim()) };
  }

  // ------------------------------------------------------------------ DOM (what the page shows)
  const buttons = (root) => [...(root || document).querySelectorAll("button")].filter(vis);
  const leafWithText = (text, root) =>
    [...(root || document).querySelectorAll("span,p,div,h1,h2,h3,h4,label")].filter((e) => e.children.length === 0 && T(e) === text && vis(e));
  function costOf(b) {
    // "Re-run Checks 0.50" / "Re-run 4" / "Re-run (4) 5.5" / "0.5" / "Rebuild 0.5" / "Re-eval 12 40.8": the trailing number
    const m = T(b).match(/(?:^|\s)(\d+(?:\.\d+)?)\s*$/);
    return m ? Number(m[1]) : null;
  }
  const btnInfo = (b) => (b ? { text: T(b), title: b.title || "", disabled: !!b.disabled, cost: costOf(b) } : null);
  const iconOf = (row) => {
    // the row's first status icon: check = pass (amber while stale), x = fail, minus = not run, a spinner = running
    for (const s of row.querySelectorAll("svg")) {
      const c = " " + (s.getAttribute("class") || "") + " ";
      if (/animate-spin|lucide-loader/.test(c)) return "running";
      if (/ lucide-(circle-)?check(-big)? /.test(c) || / lucide-check-/.test(c)) return "pass";
      if (/ lucide-(circle-)?x /.test(c) || / lucide-x-/.test(c)) return "fail";
      if (/ lucide-minus /.test(c)) return "none";
      if (/ lucide-(triangle-alert|circle-alert|alert-[a-z]+) /.test(c)) return "warn";
    }
    return "unknown";
  };

  function docsButton(section) {
    const title = SECTION_DOCS[section];
    return title ? [...document.querySelectorAll("button")].find((b) => b.title === title && vis(b)) || null : null;
  }
  // The section's own card, or the reason there is none. A card that also holds another
  // section's help button is not this section's card: the layout moved, nothing is found in it.
  function sectionCard(section) {
    const d = docsButton(section);
    if (!d) return { card: null, why: "section anchor not on the page: button[title='" + SECTION_DOCS[section] + "']" };
    const card = (section === "build" ? d.closest('[class*="border"]') : d.closest('[class*="rounded-lg"]')) || null;
    if (!card) return { card: null, why: "the " + section + " section has no card around its help button" };
    const foreign = Object.keys(SECTION_DOCS).filter((k) => k !== section && !(section === "quality" && k === "build"));
    const others = [...card.querySelectorAll("button")].filter((b) => foreign.some((k) => b.title === SECTION_DOCS[k]));
    if (others.length) return { card: null, why: "the card around '" + SECTION_DOCS[section] + "' also holds '" + others[0].title + "': the page layout changed (references/web-map.md section 11)" };
    return { card };
  }
  // ONE visible button matching `re` INSIDE the section's own card. Never further out: a climb past
  // the card once returned the Scope Gate's "Re-run 4" for a Trial QA section that had no button.
  function sectionButton(section, re) {
    const c = sectionCard(section);
    if (!c.card) return { el: null, why: c.why };
    const hits = buttons(c.card).filter((b) => re.test(T(b)));
    if (hits.length === 1) return { el: hits[0], card: c.card };
    if (hits.length > 1) return { el: null, why: hits.length + " buttons match " + re + " in the " + section + " section: " + hits.map(T).join(" | ") };
    return { el: null, why: "no button matching " + re + " in the " + section + " section (its buttons: " + (buttons(c.card).map(T).filter(Boolean).join(" | ") || "none") + ")" };
  }
  const otherCheckLabelIn = (el, label) => Object.values(CHECK_LABELS).some((l) => l !== label && leafWithText(l, el).length > 0);
  // A check's row: climbing from its label, the first ancestor that holds a button (the row with its
  // run button, or the check's own wrapper with its log buttons) - or, on a page with no buttons for
  // it (a read-only version), the first one that holds its status icon. The climb never crosses into
  // an element that holds another check's label: that is a group, and nothing in it is this check's.
  function checkRow(key) {
    const label = CHECK_LABELS[key];
    if (!label) return null;
    for (const e of leafWithText(label)) {
      let a = e, withBtn = null, withSvg = null;
      for (let i = 0; i < 6 && a.parentElement && !withBtn; i++) {
        a = a.parentElement;
        if (otherCheckLabelIn(a, label)) break;
        if (!withSvg && a.querySelector("svg")) withSvg = a;
        if (a.querySelector("button")) withBtn = a;
      }
      const row = withBtn || withSvg;
      if (row && T(row).startsWith(label)) return row;
    }
    return null;
  }
  function checkButton(key) {
    const row = checkRow(key);
    if (!row) return { el: null, why: "no row of its own labelled '" + CHECK_LABELS[key] + "' on the page" };
    const hits = buttons(row).filter((b) => /^(Re-run|Run)\b/.test(b.title || "") || /must pass before/.test(b.title || "") || /^\d+(\.\d+)?$/.test(T(b)));
    if (hits.length !== 1) return { el: null, why: hits.length + " run buttons in the '" + CHECK_LABELS[key] + "' row" };
    return { el: hits[0], card: row };
  }
  function stepButton(n) {
    const otherStepIn = (el) => [1, 2, 3].some((m) => m !== n && leafWithText("Step " + m, el).length > 0);
    for (const e of leafWithText("Step " + n)) {
      let a = e;
      for (let i = 0; i < 6 && a.parentElement; i++) {
        a = a.parentElement;
        if (otherStepIn(a)) break; // past this step's own header: never take another step's button
        const hits = buttons(a).filter((b) => /^(Re-run|Run)( \(\d+\))?( [\d.]+)?$/.test(T(b)));
        if (hits.length === 1 && T(a).startsWith("Step " + n)) return { el: hits[0], card: a };
        if (hits.length > 1) break;
      }
    }
    return { el: null, why: "no 'Step " + n + "' header with a run button of its own on the page" };
  }

  function saveState() {
    const spans = [...document.querySelectorAll("span")].filter((s) => vis(s) && !s.closest("[aria-live]") && /^(Saved|Saving…|Saving\.\.\.)$/.test(T(s)));
    const nearSubmit = spans.find((s) => {
      let a = s;
      for (let i = 0; i < 5 && a.parentElement; i++) {
        a = a.parentElement;
        if (buttons(a).some((b) => T(b) === "Submit")) return true;
      }
      return false;
    });
    const el = nearSubmit || spans[0];
    return el ? (T(el) === "Saved" ? "saved" : "saving") : "absent";
  }

  function nextStep() {
    const lab = leafWithText("NEXT STEP")[0];
    if (!lab) return null;
    let a = lab, box = null;
    for (let i = 0; i < 5 && a.parentElement; i++) {
      a = a.parentElement;
      if (!box && T(a).length > 12) box = a;
      if (buttons(a).length > 0) break;
    }
    if (buttons(a).length > 3) a = box || a; // climbed into the whole card: keep the banner's own box
    const cta = buttons(a).length <= 3 ? buttons(a)[0] : null;
    let text = T(box || a).replace(/^NEXT STEP\s*/, "");
    if (cta && text.endsWith(T(cta))) text = text.slice(0, text.length - T(cta).length).trim();
    return { text, cta: btnInfo(cta) };
  }

  // What the page SHOWS, section by section: the cross-check for the data above, and the only
  // source of the NEXT STEP banner (the page computes it; no query returns it).
  function dom() {
    const out = { url: location.href, search: location.search || "", title: document.title, saveState: saveState(), nextStep: nextStep(), editorMode: null, sections: {}, checks: {}, steps: {}, header: {} };
    try {
      out.editorMode = localStorage.getItem("olympus-editor-mode") === "ide" ? "ide" : "form";
    } catch (e) {}
    try {
      out.skipSingleRunConfirm = localStorage.getItem("olympus.skipSingleRunSpendConfirm") === "1";
    } catch (e) {}
    const bal = buttons().find((b) => /^[\d,]+(\.\d+)?\s*\/\s*[\d,]+/.test(T(b)));
    if (bal) {
      const m = T(bal).match(/^([\d,]+(?:\.\d+)?)\s*\/\s*([\d,]+)\s*(.*)$/);
      out.header.balance = m ? Number(m[1].replace(/,/g, "")) : null;
      out.header.cap = m ? Number(m[2].replace(/,/g, "")) : null;
      out.header.tier = m ? m[3] : null;
    }
    const vb = buttons().find((b) => /^v\d+( |$)/.test(T(b)));
    out.header.version = vb ? Number(T(vb).match(/^v(\d+)/)[1]) : null;
    out.header.submit = btnInfo(buttons().find((b) => T(b) === "Submit"));
    out.header.lockVersion = btnInfo(buttons().find((b) => T(b) === "Lock Version"));
    for (const s of Object.keys(SECTION_DOCS)) {
      const c = sectionCard(s);
      out.sections[s] = c.card ? { text: T(c.card).slice(0, 400), buttons: buttons(c.card).map(btnInfo).filter((b) => b.text).slice(0, 14) } : null;
    }
    for (const k of Object.keys(CHECK_LABELS)) {
      const row = checkRow(k);
      if (!row) {
        out.checks[k] = null;
        continue;
      }
      const b = checkButton(k).el;
      out.checks[k] = { text: T(row).slice(0, 160), icon: iconOf(row), stale: /\bSTALE\b/.test(T(row)), button: btnInfo(b) };
    }
    for (const n of [1, 2, 3]) {
      const s = stepButton(n);
      out.steps[n] = s.el ? { text: T(s.card).slice(0, 120), button: btnInfo(s.el) } : null;
    }
    out.downloads = buttons().filter((b) => /^Download /.test(T(b))).map(btnInfo);
    const dlg = openDialog();
    out.dialog = dlg ? dialogInfo(dlg) : null;
    return out;
  }

  // ------------------------------------------------------------------ dialogs
  // A modal dialog. Radix popovers (the repository and issue search boxes), selects and menus also
  // carry role="dialog" or sit in the same layer; they live in a popper wrapper and are not dialogs.
  const openDialog = () =>
    [...document.querySelectorAll('[role="dialog"],[role="alertdialog"]')].filter((d) => vis(d) && !d.closest("[data-radix-popper-content-wrapper]") && d.getAttribute("data-slot") !== "popover-content").pop() || null;
  function dialogInfo(d) {
    const title = T(d.querySelector("h2,h1") || d.firstElementChild);
    const text = T(d);
    // only the plain form counts as a price: "Cost: 4 tokens". A struck-out price with a note
    // (a discount) parses to null, and a null price is never confirmed.
    const m = text.match(/Cost:\s*([\d.,]+)\s*tokens?\b/);
    const runs = (text.match(/\((\d+)\s+runs?\)/) || [])[1];
    const price = m ? Number(m[1].replace(/,/g, "")) : NaN; // "1.2.3" or "." is not a number, and not a price
    return {
      title,
      text: text.slice(0, 600),
      cost: Number.isFinite(price) ? price : null,
      costText: (text.match(/Cost:.{0,48}/) || [""])[0],
      runs: runs == null ? null : Number(runs),
      usesTickets: /Use tokens instead/.test(text), // the toggle offers tokens = revision tickets are what is in use
      buttons: buttons(d).map((b) => ({ text: T(b), title: b.title || "", disabled: !!b.disabled })),
      pre: d.querySelector("pre") ? d.querySelector("pre").textContent.length : null,
    };
  }
  const dialog = () => {
    const d = openDialog();
    return d ? dialogInfo(d) : null;
  };
  const dialogPre = () => {
    const d = openDialog();
    const p = d && d.querySelector("pre");
    return p ? p.textContent : null;
  };

  // ------------------------------------------------------------------ locating (never clicking)
  // tag() is the one gate every click target passes: ONE element gets data-oly-target=<nonce>,
  // and never Submit or Lock Version. shipd-web.mjs then clicks [data-oly-target=<nonce>] with a
  // real pointer event, after reading the tagged element once more (markedInfo) - or does not.
  const unmark = () => {
    for (const e of document.querySelectorAll("[data-oly-target]")) e.removeAttribute("data-oly-target");
    return true;
  };
  function tag(r, nonce) {
    unmark();
    if (!r || !r.el) return { found: false, why: (r && r.why) || "not found" };
    const el = r.el;
    const names = [T(el), el.title || "", el.getAttribute("aria-label") || ""];
    if (names.some((s) => NEVER.test(s))) return { found: false, why: "refused: '" + names.filter(Boolean).join(" / ") + "' is never clicked (the user's rule)" };
    el.setAttribute("data-oly-target", nonce);
    if (el.scrollIntoView) el.scrollIntoView({ block: "center" });
    return { found: true, text: T(el), title: el.title || "", disabled: !!el.disabled || el.getAttribute("aria-disabled") === "true" || el.hasAttribute("data-disabled"), cost: costOf(el), noCharge: /no charge/i.test(T(el)), nonce };
  }
  function markedInfo(nonce) {
    const els = [...document.querySelectorAll("[data-oly-target]")].filter((e) => e.getAttribute("data-oly-target") === nonce);
    if (els.length !== 1) return null;
    const el = els[0];
    return { text: T(el), title: el.title || "", disabled: !!el.disabled || el.getAttribute("aria-disabled") === "true" || el.hasAttribute("data-disabled"), visible: vis(el) };
  }
  function locate(kind, arg) {
    const dlg = openDialog();
    if (kind === "prechecks") return sectionButton("prechecks", /^(Re-run|Run) Checks\b/);
    if (kind === "scopegate") return sectionButton("scopegate", /^(Re-run|Run)( [\d.]+)?$/);
    if (kind === "build") return sectionButton("build", /^(Rebuild|Build|Retry build|Retry)( [\d.]+)?$/);
    if (kind === "check") return checkButton(arg);
    if (kind === "step") return stepButton(Number(arg));
    if (kind === "rollouts") return sectionButton("rollouts", /^Run Rollouts$/);
    if (kind === "trialqa") return sectionButton("trialqa", /^(Re-run|Run|Finish)\s*(no charge|[\d.]+)?$/);
    if (kind === "reeval") return sectionButton("rollouts", /^Re-eval \d+( [\d.,]+)?$/);
    if (kind === "download-all") {
      // the runs viewer is its own section of the form, not the checks panel's Rollouts card
      const sec = document.querySelector("#agent-runs-section");
      if (!sec) return { el: null, why: "no #agent-runs-section on the page" };
      const hits = buttons(sec).filter((b) => /^Download All \(\d+\)$/.test(T(b)));
      return hits.length === 1 ? { el: hits[0] } : { el: null, why: hits.length + " 'Download All (n)' buttons in the runs section (it shows once a run has completed)" };
    }
    if (kind === "log") {
      const row = checkRow(arg.key);
      if (!row) return { el: null, why: "no row labelled '" + CHECK_LABELS[arg.key] + "' on the page" };
      const is = (b) => T(b) === arg.label || T(b).startsWith(arg.label + " (");
      let hits = buttons(row).filter(is);
      const group = row.parentElement;
      // the log buttons sit beside the row, in the check's own wrapper - never in a group of several checks
      if (hits.length === 0 && group && !otherCheckLabelIn(group, CHECK_LABELS[arg.key])) hits = buttons(group).filter(is);
      return hits.length === 1 ? { el: hits[0] } : { el: null, why: hits.length + " '" + arg.label + "' buttons belonging to the '" + CHECK_LABELS[arg.key] + "' row" };
    }
    if (kind === "dialog-button") {
      if (!dlg) return { el: null, why: "no dialog is open" };
      const re = new RegExp(arg);
      const hits = buttons(dlg).filter((b) => re.test(T(b)) || (T(b) === "" && re.test(b.title || "")));
      return hits.length === 1 ? { el: hits[0] } : { el: null, why: hits.length + " dialog buttons match /" + arg + "/" };
    }
    if (kind === "plain-tab") {
      const hits = buttons().filter((b) => T(b) === "Plain");
      return hits.length === 1 ? { el: hits[0] } : { el: null, why: hits.length + " 'Plain' buttons" };
    }
    return { el: null, why: "unknown target kind " + kind };
  }
  const mark = (kind, arg, nonce) => tag(locate(kind, arg), nonce);

  // ------------------------------------------------------------------ the Run Rollouts dialog
  // (references/web-map.md section 7). Rows of the custom mix: a Solver select, an Evaluator
  // select, a count input with minus and plus, the row's cost, a remove button.
  function rolloutsDialog() {
    const d = openDialog();
    if (!d) return { d: null, why: "no dialog is open" };
    if (!/^Run Rollouts$/.test(T(d.querySelector("h2,h1")))) return { d: null, why: "the open dialog is not Run Rollouts" };
    return { d };
  }
  function mixRowEls(d) {
    const rows = [];
    for (const inp of d.querySelectorAll('input[type="number"]')) {
      let a = inp, row = null;
      for (let i = 0; i < 5 && a.parentElement; i++) {
        a = a.parentElement;
        if (a.querySelectorAll('button[role="combobox"]').length >= 2) {
          row = a;
          break;
        }
      }
      if (!row || row.querySelectorAll('input[type="number"]').length !== 1 || row.querySelectorAll('button[role="combobox"]').length !== 2) return { rows: null, why: "a count input whose row does not hold exactly two selects and one count" };
      rows.push(row);
    }
    return { rows };
  }
  function mixRows() {
    const r = rolloutsDialog();
    if (!r.d) return { rows: null, why: r.why };
    const m = mixRowEls(r.d);
    if (!m.rows) return { rows: null, why: m.why };
    return {
      rows: m.rows.map((row) => {
        const c = [...row.querySelectorAll('button[role="combobox"]')];
        return { solver: T(c[0]), evaluator: T(c[1]), count: Number(row.querySelector('input[type="number"]').value) };
      }),
    };
  }
  function mixMark(what, nonce) {
    const r = rolloutsDialog();
    if (!r.d) return tag({ el: null, why: r.why }, nonce);
    if (what === "hint") {
      const h = hintBox(r.d);
      return tag(h ? { el: h } : { el: null, why: "no Include hint box in the dialog" }, nonce);
    }
    const m = mixRowEls(r.d);
    if (!m.rows || m.rows.length === 0) return tag({ el: null, why: (m.why || "the custom mix shows no rows") }, nonce);
    if (what === "solver" || what === "evaluator") {
      if (m.rows.length !== 1) return tag({ el: null, why: m.rows.length + " rows in the mix; one is expected" }, nonce);
      return tag({ el: [...m.rows[0].querySelectorAll('button[role="combobox"]')][what === "solver" ? 0 : 1] }, nonce);
    }
    if (what === "remove-last") {
      if (m.rows.length < 2) return tag({ el: null, why: "one row left: nothing to remove" }, nonce);
      const row = m.rows[m.rows.length - 1];
      const plain = [...row.querySelectorAll("button")].filter((b) => vis(b) && !b.getAttribute("role"));
      const el = plain[plain.length - 1];
      // order in a row: the two selects, minus, plus, remove. The remove button is an icon: no text.
      if (!el || plain.length !== 3 || T(el) !== "") return tag({ el: null, why: "the last row does not end in an icon-only remove button (" + plain.length + " plain buttons)" }, nonce);
      return tag({ el }, nonce);
    }
    return tag({ el: null, why: "unknown mix target " + what }, nonce);
  }
  const norm = (s) => String(s).toLowerCase().replace(/[^a-z0-9+#]+/g, "_").replace(/^_+|_+$/g, "");
  // the open select's options: mode "prefix" = text starts with the name (a locked model reads
  // "<Name> Locked"), mode "exact" = text equals one of the candidates, compared as slugs
  function optionMark(names, mode, nonce) {
    const want = (Array.isArray(names) ? names : [names]).map(norm);
    const opts = [...document.querySelectorAll('[role="option"]')].filter(vis);
    const hits = opts.filter((o) => (mode === "prefix" ? want.some((w) => norm(T(o)) === w || norm(T(o)).startsWith(w + "_")) : want.includes(norm(T(o)))));
    if (hits.length !== 1) return tag({ el: null, why: hits.length + " options match " + JSON.stringify(names) + " (options: " + (opts.map(T).join(" | ") || "none shown") + ")" }, nonce);
    const r = tag({ el: hits[0] }, nonce);
    if (r.found && r.disabled) {
      unmark();
      return { found: false, why: "the option is locked: " + r.text };
    }
    return r;
  }
  function hintBox(d) {
    const l = [...d.querySelectorAll("label")].find((x) => /Include hint/i.test(T(x)));
    return l ? l.querySelector('input[type="checkbox"]') : null;
  }
  // null = the dialog has no hint box (the site shows it only when the problem has a hint)
  function hintState() {
    const r = rolloutsDialog();
    if (!r.d) return { known: false, why: r.why };
    const labelled = [...r.d.querySelectorAll("label")].some((x) => /Include hint/i.test(T(x)));
    const h = hintBox(r.d);
    if (labelled && !h) return { known: false, why: "an Include hint label without a checkbox" };
    return { known: true, present: !!h, checked: h ? !!h.checked : null };
  }

  // ------------------------------------------------------------------ the form (reads)
  function editorView(field) {
    const label = EDITOR_LABELS[field];
    const eds = [...document.querySelectorAll(".cm-editor")];
    // the editor whose nearest labelled ancestor starts with "<Label> *" / "<Label>"
    const hits = eds.filter((ed) => {
      let a = ed.parentElement;
      for (let i = 0; a && i < 6; i++, a = a.parentElement) {
        const own = [...a.querySelectorAll("label,span,p,h3,h4")].find((l) => l.children.length <= 1 && new RegExp("^" + label + "( \\*)?$").test(T(l)) && !ed.contains(l));
        if (own) return a.querySelectorAll(".cm-editor").length === 1;
        if (a.querySelectorAll(".cm-editor").length > 1) return false;
      }
      return false;
    });
    if (hits.length !== 1) return { view: null, why: hits.length + " editors labelled '" + label + "' (of " + eds.length + " on the page)" };
    const content = hits[0].querySelector(".cm-content");
    const view = (content && content.cmTile && content.cmTile.view) || (content && content.cmView && (content.cmView.view || (content.cmView.root && content.cmView.root.view))) || null;
    if (!view || !view.state || !view.state.doc) return { view: null, why: "the '" + label + "' editor's EditorView is not reachable (cmTile/cmView)" };
    // the site switches editing off with the `editable` facet, not the read-only one: a view that is not
    // editable takes a transaction and tells nobody, so nothing would be saved
    const readOnly = content.getAttribute("contenteditable") !== "true" || !!view.state.readOnly;
    return { view, el: hits[0], readOnly };
  }
  const textareaEl = () => document.querySelector("textarea#problem-description");
  const INPUTS = {
    title: () => document.querySelector("input#problem-title"),
    githubRepoUrl: () => [...document.querySelectorAll("input")].find((i) => /github\.com\/owner\/repo/.test(i.placeholder || "")) || null,
    githubCommitHash: () => [...document.querySelectorAll("input")].find((i) => /40-char SHA/.test(i.placeholder || "")) || null,
    githubIssueUrl: () => [...document.querySelectorAll("input")].find((i) => /issues\//.test(i.placeholder || "")) || null,
  };
  function comboUnder(labelRe) {
    for (const b of buttons().filter((x) => x.getAttribute("role") === "combobox")) {
      let a = b.parentElement;
      for (let i = 0; a && i < 4; i++, a = a.parentElement) {
        if (T(a).length > T(b).length + 3) break;
      }
      if (a && labelRe.test(T(a)) && a.querySelectorAll('button[role="combobox"]').length === 1) return b;
    }
    return null;
  }
  const comboMark = (label, nonce) => {
    const b = comboUnder(new RegExp("^" + label));
    return tag(b ? { el: b } : { el: null, why: "no dropdown under '" + label + "' on the page" }, nonce);
  };

  // what the form holds right now, in full (the read-back half of the push)
  function form() {
    const out = { saveState: saveState(), editorMode: null, fields: {}, problems: [] };
    try {
      out.editorMode = localStorage.getItem("olympus-editor-mode") === "ide" ? "ide" : "form";
    } catch (e) {}
    const ta = textareaEl();
    if (ta) out.fields.description = { value: ta.value, readOnly: !!(ta.readOnly || ta.disabled) };
    else out.problems.push("textarea#problem-description is not on the page (the Markdown preview tab, a read-only version, or the IDE editor mode)");
    for (const f of Object.keys(EDITOR_LABELS)) {
      const r = editorView(f);
      if (!r.view) {
        out.problems.push(r.why);
        continue;
      }
      out.fields[f] = { value: r.view.state.doc.toString(), readOnly: r.readOnly, lines: r.view.state.doc.lines };
    }
    for (const k of Object.keys(INPUTS)) {
      const el = INPUTS[k]();
      if (el) out.fields[k] = { value: el.value, readOnly: !!(el.readOnly || el.disabled) };
    }
    const lang = comboUnder(/^Language/), cat = comboUnder(/^Category/);
    out.fields.language = { value: lang ? T(lang) : null };
    out.fields.category = { value: cat ? T(cat) : null };
    return out;
  }

  // ------------------------------------------------------------------ writes (push, create, the rollouts dialog)
  // No typing, no paste: the element's own API, then the page's own handlers do the rest.
  function setEditor(field, text) {
    const r = editorView(field);
    if (!r.view) return { ok: false, why: r.why };
    if (r.readOnly) return { ok: false, why: "the '" + EDITOR_LABELS[field] + "' editor is not editable (a locked, submitted or accepted version)" };
    const view = r.view;
    const before = view.state.doc.length;
    view.dispatch({ changes: { from: 0, to: before, insert: text } });
    const now = view.state.doc.toString();
    return { ok: now === text, before, after: now.length, why: now === text ? "" : "the editor holds " + now.length + " chars after the transaction, " + text.length + " were set (line-break normalisation?)" };
  }
  function setReactValue(el, text) {
    const proto = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
    Object.getOwnPropertyDescriptor(proto, "value").set.call(el, text);
    el.dispatchEvent(new Event("input", { bubbles: true }));
    el.dispatchEvent(new Event("change", { bubbles: true }));
  }
  function setTextarea(text) {
    const ta = textareaEl();
    if (!ta) return { ok: false, why: "textarea#problem-description is not on the page" };
    if (ta.readOnly || ta.disabled) return { ok: false, why: "the Task Prompt field is read-only" };
    const before = ta.value.length;
    setReactValue(ta, text);
    return { ok: ta.value === text, before, after: ta.value.length, why: ta.value === text ? "" : "the textarea holds " + ta.value.length + " chars, " + text.length + " were set" };
  }
  function setInput(field, text) {
    const el = INPUTS[field] && INPUTS[field]();
    if (!el) return { ok: false, why: "no input for " + field + " on the page" };
    if (el.readOnly || el.disabled) return { ok: false, why: field + " is read-only or not enabled yet" };
    setReactValue(el, text);
    return { ok: el.value === text, after: el.value.length, why: el.value === text ? "" : "the input holds '" + el.value.slice(0, 60) + "'" };
  }
  function mixSetCount(n) {
    const r = rolloutsDialog();
    if (!r.d) return { ok: false, why: r.why };
    const m = mixRowEls(r.d);
    if (!m.rows || m.rows.length !== 1) return { ok: false, why: m.why || (m.rows.length + " rows in the mix; one is expected") };
    const inp = m.rows[0].querySelector('input[type="number"]');
    setReactValue(inp, String(n));
    return { ok: true };
  }
  function setBatchName(text) {
    const r = rolloutsDialog();
    if (!r.d) return { ok: false, why: r.why };
    const l = [...r.d.querySelectorAll("label")].find((x) => /^Batch name$/i.test(T(x)));
    let a = l && l.parentElement, inp = null;
    if (a) inp = [...a.querySelectorAll("input")].find((x) => x.type !== "number" && x.type !== "checkbox") || null;
    if (!inp) return { ok: false, why: "no Batch name input in the dialog" };
    setReactValue(inp, text);
    return { ok: inp.value === text };
  }
  // a mark on the document itself: gone after a real reload
  const setSentinel = (nonce) => {
    window.__oly_sentinel = nonce;
    return true;
  };
  const hasSentinel = (nonce) => window.__oly_sentinel === nonce;

  return {
    ready, signedOut, query: q, checksView, runsView, problemView, stored, meta,
    mine: (status) => q("problems:listByUser", status ? { status } : {}),
    balance: () => q("contributorTokens:getBalance", {}),
    dom, form, saveState, nextStep, dialog, dialogPre, mark, markedInfo, unmark,
    mixRows, mixMark, optionMark, hintState, comboMark,
    setEditor, setTextarea, setInput, mixSetCount, setBatchName, setSentinel, hasSentinel,
    CHECK_LABELS, SECTION_DOCS,
  };
})();
