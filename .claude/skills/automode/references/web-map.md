# The website map (shipd.ai problem page), read 2026-11-18

> **Since 21 Nov 2026 this is the FALLBACK.** The platform's CLI is back (`shipd`, npm `@shipd-ai/cli`;
> `references/shipd-cli.md`) and is the source by default. Everything in this file applies only when the
> user has said to use the browser (`OLYMPUS_USER_WORD='web: <their sentence>' olympus.sh source web`).
> The page itself was last read on 2026-11-18; the rollout rows it shows were revised on 2026-11-21
> (`references/platform-v4.md`, first section), so re-read the page (`olympus.sh webcheck <ID>`) before
> the first click of a fallback session.

This is the record `scripts/shipd-web.mjs` and `scripts/web-inpage.js` are written against: where
each thing on the problem page is, how it was learned, and what has not been exercised yet. The
site was redeployed twice on 2026-11-18 alone (script bundles `main-DWuN7C55.js`, then
`main-Cb0e-ZCD.js`), so every row carries how it was learned:

- **LIVE** - read off the real page that day, signed in, on a draft with a full board
  (`https://shipd.ai/quests/olympus/challenges/<kh7 id>`). Reading only.
- **SCRIPT** - read from the site's own public script bundle. The code says so; nobody has watched
  it happen. Rows marked SCRIPT are the ones the first approved live use has to confirm.

Nothing in this file was learned by clicking a button that spends tokens or changes a problem. One
log viewer (Build Log) was opened and closed. Two independent reviews of the code against the site's
script followed the first draft (25 findings), and a third pass by three more reviewers attacked the
fixed code (9 more, each confirmed by a second reader); all are fixed and pinned by a test. The rows
they corrected are marked "(review)".

## 1. Why the website, and the rule

Since 2026-11-18 about 06:30 UTC every `olympus` CLI call fails with
`{"code":"NoAuthProvider","message":"No auth provider found matching the given token"}`. The CLI
signs in with its own token type and the backend no longer has a provider for it; signing in again
does not help. The user's rule: the CLI (`olympus`, and the direct backend calls `prechecks.mjs`
made with the CLI's token) is not used until they say it is back. Everything platform-side goes
through the website.

The tool is `shipd` (`/opt/shipd/shipd` in the cloud environments): a headless Playwright Chromium
signed in from the `SHIPD_SESSION` environment variable (Clerk cookies, base64 JSON).

| command | what it does |
| --- | --- |
| `shipd start` | prints `SIGNED IN as <user>` or `NOT SIGNED IN` |
| `shipd js [timeout_s] <<'JS' ... JS` | runs async JS with `page` (Playwright Page), `ctx` (BrowserContext) and `require`; prints `OK` + what it returns, or `ERR` + the stack; one persistent page |
| `shipd login <email>` / `shipd code <6 digits>` | sign in; the user's to run |
| `shipd export` / `shipd stop` | export the session / stop the browser |

`shipd-web.mjs` sends each snippet on stdin, as a function body. It does not parse `shipd`'s
output: the snippet writes its result to a temp file and the script reads that first, whatever the
process printed. The snippet also leaves a mark when it begins and one before every click, so a
snippet the runner cut off (its own time limit, a dead page) is told apart from one that never ran:
it is never sent a second time, and the error says either "it had not clicked anything yet" or
"it had already clicked N time(s): the state of the page is UNKNOWN" (review).

There is one page, so **one command uses it at a time** (`~/.olympus-web/page.lock`: a second
command waits its turn; a background watcher can no longer reload the page under a trigger's
dialog), and **one trigger or push runs on a problem at a time** (`~/.olympus-web/<ID>/busy.lock`:
the second is refused, so nothing fires while a push is half way). A lock whose owner is gone is
cleared. If `return` is refused at the top level it retries once as an expression and then
waits the snippet's whole budget for that file, because such a runner does not wait for it. `olympus.sh
auth` runs one harmless snippet so a runner that does not fit is found before a click depends on it.
Every page expression is a call into `web-inpage.js`; no other JavaScript is sent to the page.

## 2. The board: the page's own data

The page is a TanStack Start app on a Convex backend. Its client is reachable from the page
(LIVE):

```js
window.__TSR_ROUTER__.options.context   // { queryClient, convexClient, convexQueryClient }
convexClient.query({ [Symbol.for("functionName")]: "module:function" }, args)   // one read
```

`web-inpage.js` reads the same queries the page subscribes to, once each, through that client -
queries only, never a mutation or an action - and composes exactly what the CLI printed:

| the CLI's JSON | the queries |
| --- | --- |
| `checks view --json` = `{prechecks, dynamicChecks, readiness, scopeGateState, imageStatus, buildJob, version}` | `problems:getWithLatestVersion {problemId}` for the version, then `stages:getByVersion`, `runDynamicChecks:getDynamicChecks`, `scopeGate:getScopeGate`, `dockerImage:getImageStatus`, `dockerImage:getLatestBuildJobForVersion` (all `{versionId}`), `submissionReadiness:getSubmissionReadiness {problemId}`. `prechecks` is the newest run's five stages, in the CLI's order. The CLI's client-computed `strict` block is not reproduced; no reader uses it. |
| `runs view --json` = `{runs, criteria, falsePositiveCheck, version}` | `runAgentRuns:getAgentRuns`, `runAgentRuns:getAgentRunCriteria`, `fpReview:getFpCheckForVersion` (`{versionId}`) |
| `problems view --json` = the problem + `latestVersion` + `checks` + `runs` + `reviews` | the above plus `reviews:getReviewHistory {problemId}` |
| `problems mine --json` | `problems:listByUser {}` |
| balance, ledger | `contributorTokens:getBalance {}`, `contributorTokens:getTransactions {}` |
| prices, step order, re-eval offer | `questConfig:getConfig {slug:"olympus"}`, `runDynamicChecks:getCheckOrder`, `reEvalRuns:getReEvalOffer` |

`problems:getWithLatestVersion` also gives what no board document carries and a trigger needs: the
version id, whether the version is locked, and whether the problem has a hint (`hintText`).

**Verified LIVE on 2026-11-18:** on the test draft, the three JSON documents read through the page
were hashed (keys sorted) against the files the CLI had written for the same problem the day
before. Every part matched: prechecks, dynamicChecks, readiness, scopeGateState, imageStatus,
buildJob, runs, criteria, falsePositiveCheck, latestVersion, reviews and the problem's own fields.
Twenty-one read commands of `olympus.sh` were then run on that JSON through the website path;
nineteen printed byte-for-byte what the CLI path had printed the day before, and the other two
(`tokens`, `reeval`) differed only in data the test stand-in did not hold.

The data is what the page renders from, so it is the page. What the page computes on top of it and
no query returns - the NEXT STEP banner, which buttons are enabled - is read from the DOM
(section 3), and `olympus.sh webcheck <ID>` compares the two row by row. LIVE on 2026-11-18 with the
shipped library: all sixteen rows matched on the test draft (balance, version, the seven checks with
their stale flags, prechecks, Scope Gate stale and running, image, valid runs, step 2 and 3 open).

## 3. The page (no `data-testid` anywhere)

Sections are found from their help buttons, rows from their label text. All LIVE.

| thing | how it is found | notes |
| --- | --- | --- |
| a section's card | `button[title="<X> docs"]` (X: `Prechecks`, `Scope Gate`, `Build`, `Quality checks`, `Rollouts`, `Trial QA`), then `closest('[class*="rounded-lg"]')`; for Build `closest('[class*="border"]')` because Build and the quality checks share a card | a button is searched INSIDE its own card only. A climb past the card once returned the Scope Gate's `Re-run 4` for a Trial QA section that had no button. A card that also holds another section's help button is not used at all: the layout moved. |
| prechecks | text `All checks passed`, `N successful`; rows `GitHub Repository 1/1`, `Problem Description & Tests`, `Plagiarism Review 1/1`, `Dockerfile 2/2`, `Solution Patch 1/1`; button `Re-run Checks 0.50` | first run: `Run Checks` (SCRIPT) |
| Scope Gate | button `Re-run 4` (`Run 4` before the first run, `Running…` in flight - SCRIPT); `Stale — the content was edited since this verdict`; `Passed — the rest of the funnel is unlocked.`; disabled with "Run and pass the prechecks first" while the prechecks are stale | |
| image | `Build ready` / `Image built and up to date.` / size; button `Rebuild 0.5` whose `title` is the image URL | |
| quality summary | e.g. `Task Prompt Quality failed` / `1 failing, 1 skipped, 5 successful` | |
| a step | a leaf with text `Step 1` / `Step 2` / `Step 3`; its header reads `Starts right away`, `Starts after Verify Solution passes`, `Starts after Solution Quality passes`; button `Re-run (4) 5.5`, `Re-run (2) 14`, `Re-run (1) 12` (count of checks, then the cost) | disabled while the step is locked. The climb from the label stops at the first element that holds another step's label, so one step's button is never taken for another's (review). A read-only version shows the headers with no button. |
| a check row | a leaf with the label; its row is the first ancestor holding a button (on a read-only version: its status icon), and the climb never enters an element that holds another check's label (review): `Verify Tests`, `Verify Solution`, `Verify Flakiness`, `Task Prompt Quality` (= `descriptionQuality`), `Solution Quality`, `Reward Hacking`, `Test Quality` (= `verifyFairness`) | status icon: `lucide-check` pass (amber while stale), `lucide-x` fail, `lucide-minus` not run, a spinner running; badge `STALE`; the run button's text is the cost alone (`0.5`, `4`, `12`, `2`) and its `title` is `Re-run (0.5 token)`; a locked one is disabled with title `Verify Solution must pass before this check can run.` |
| logs | buttons beside a verifier row, in the check's own wrapper: `Build Log`, `Test Log`, `Base Test Log`, `New Test Log`, `P2P (n)`, `F2P (n)` | they open a viewer (section 6). A wrapper that holds another check's label is not searched. |
| rollouts (the checks panel's card) | `Run Rollouts` (disabled until prechecks, Scope Gate and checks allow it); text `Rollouts` / `Rollouts running...` / `N valid runs, M scratched`; with runs also `Run More` and a results toggle `Re-evaluation 2/16 solves` (not a trigger) | the re-eval trigger, when the site offers one, reads `Re-eval <runs> <cost>` (SCRIPT) |
| the runs viewer | `section#agent-runs-section` in the form column, its own subtree with no help button: `No rollouts yet` + a second `Run Rollouts`, or the run tabs with `Download selected` and `Download All (n)` | LIVE on an accepted problem: `Download All (16)` is here, not in the card above (review). Only the card's `Run Rollouts` is ever clicked. |
| NEXT STEP | a leaf `NEXT STEP`, the text beside it and one button (`Run Quick Check`, `Run Full Evaluation`, `Submit as Mars` ...) | computed by the page; `webcheck` prints it. The CTA is never clicked by the skill: `Run Quick Check` is the site's 1-Nova preset and `Run Full Evaluation` its 4+4+4 preset, and the drive fires its own probe (1 Orion) through `rollouts-run`. |
| Trial QA | the card `Trial QA` / `Checks every graded rollout's result: no wrong passes, no unfair fails.`; a button appears only when it can run | button text: `Run` / `Re-run` / `Finish` + the cost or `no charge`; `Starting…`; `View` opens the report (SCRIPT). A run whose price is 0 shows `no charge` and starts with no dialog (review). |
| header | `Draft` / status, `v0`, the save indicator, `Submit`; top bar: `1,141/1500 Diamond` (balance / cap, tier) | |
| versions | `v0 Draft`, `Lock Version`, `Compare versions` | never clicked |
| the form | `input#problem-title`; `textarea#problem-description` (Task Prompt, with `Plain` / `Markdown` tabs); repository input (placeholder `Search GitHub or paste https://github.com/owner/repo`); commit input (placeholder `abc123def456... (paste a 40-char SHA or a short hex prefix)`); two `button[role="combobox"]` under `Language *` and `Category *`; three CodeMirror 6 editors labelled `Dockerfile *`, `Test Patch *`, `Solution Patch *` | the page shows display names (`TypeScript`, `Feature Request`); the server stores slugs (`typescript`, `feature_request`; C++ is `cpp`). No field for difficulty or estimated LOC was on the page. **Whether an editor can be edited is its `contenteditable` attribute** - LIVE: `true` on a draft, `false` on an accepted version, while CodeMirror's own read-only flag reads false on both (review). An editor that is not editable takes a transaction and tells nobody, so nothing would be saved; it is refused. The description textarea is absent on a read-only version. |

## 4. The spend dialog (SCRIPT, one component for every confirm)

A Radix dialog (`[role="dialog"]`, title in an `h2`): the title is the action, then `Cost: N
tokens`, sometimes `Typically takes ...`, a panel `Tokens  N / balance` or `Revision tickets  N / M`,
a toggle `Use tokens instead →` / `← Use revision tickets instead` when the account holds revision
tickets, and two buttons: `Cancel`, `Confirm`. The component can also show a struck-out price with a
note (a discount); no call site passes one today, and **only the plain `Cost: N tokens` counts as a
price**: anything else parses to no price, and a dialog with no price is cancelled, never confirmed.
The search boxes of the repository and issue inputs are Radix popovers that also carry
`role="dialog"`; they sit in a popper wrapper and are not treated as dialogs.

| trigger | button | dialog title | price expected |
| --- | --- | --- | --- |
| prechecks | `Re-run Checks 0.50` | `Run Prechecks` | 0.5 |
| Scope Gate | `Re-run 4` | `Run Scope Gate` / `Re-run Scope Gate` | 4 |
| one check | the cost button of its row | `Run <label>`, with a box `Don't show again for single runs` | 0.5 / 0.5 / 0.5 / 4 / 12 / 2 / 12 |
| a step | `Re-run (n) <cost>` | `Run Step N checks` | the button's own number, which must be above 0 and at most the sum of the step's checks; the dialog must say the same |
| Trial QA | `Run <cost>` | `Run Trial QA`; a free run (`tokenCost` 0) reads `no charge` and has no dialog | `tokenCost` of the Trial QA record (30 + 5 per run beyond 8 since 9 Dec 2026; 12 before); a record with no price is refused |
| re-eval | `Re-eval <runs> <cost>` beside Run Rollouts | `Re-evaluate N rollouts` | the offer's `tokenCost` and `runCount` (`reEvalRuns:getReEvalOffer`); the button must name the same run count |
| image | `Rebuild 0.5` | none: it starts at once. Any dialog after this click is cancelled as unexpected. | 0.5 |

`shipd-web.mjs` never ticks `Don't show again` (it would set `localStorage
olympus.skipSingleRunSpendConfirm = "1"`). When that flag is already set in the browser, a single
check starts with no dialog; the click is then judged by the post-read alone.

**What a click does** (`trigger()` in `shipd-web.mjs`):

1. reads the board and the page (`pre-read`), and refuses when the job is already running, when
   the last push did not round-trip (section 5), when the page shows another version than the
   newest, when the button is missing, disabled, shows no price, or shows a price other than the
   one expected;
2. tags that one button (`Submit` and `Lock Version` cannot be tagged - by text, title or
   aria-label), reads the tagged element once more, and clicks it with a real pointer event only
   if it still reads the same and is enabled;
3. waits for the dialog, checks its title against the one expected and its parsed `Cost: N tokens`
   against the price, reads the dialog again right before `Confirm` (after the tokens toggle, when
   that was asked for) and clicks `Confirm` only if that second read is still right - otherwise
   `Cancel`, and it says which;
4. reads the board again every 3 s for up to 90 s (`post-read`) and reports `STARTED` only for
   **this click's own start, against the pre-read**: a newer precheck run, the Scope Gate going in
   flight, a new build job, the check's job changing or going active, Trial QA going in flight (a
   record that merely went stale is not a start), new runs **of the solver that was launched**
   that are not re-eval records, or - for a re-eval - re-eval records. A job that was already
   running before the click is not evidence, and no flag clicks one: `--force` does not exist on
   this path. The balance before and after is printed.

Three endings are errors, each with one instruction. "Clicked, but the board does not show it
started": do not click again, read `status` and the ledger first. "The command failed AFTER a click"
(the snippet died, the browser stopped answering): the state is unknown, same instruction; an open
dialog is closed with Escape on the way out. "Clicked, NOT confirmed": the board is read once before
anything is said about spending - "the balance is unchanged", or "the board shows it started".

Flags are strict, in `shipd-web.mjs`, in `prechecks.mjs` and at the door of `olympus.sh`: an unknown
or misspelled option, a boolean given a value, an option that belongs to another command, or an
evaluator that is not nova, orion or vega stops the command before anything is opened - a mistyped
`--dry-run` must never become a real click. `--dry-run` itself exists in two places only:
`prechecks-run --dry-run` (prints the payload, fires nothing) and `webdry`. Every other command
that fires or writes (`run-one`, `run-phase`, `scopegate-run`, `build-run`, `rollouts-run`,
`reeval-run`, `trialqa-run`, `push`, `platform problems edit|create`) refuses it instead of
ignoring it (review). A problem id that is not a kh7 code is refused the same way (`new` in
its place would have opened the create page).

**Not exercised live yet: every click.** The buttons are located LIVE and their states read; the
dialog and what follows are SCRIPT. `olympus.sh webdry <kind> <ID>` does steps 1-2 without the
click, on the real page, at no cost.

## 5. The push: the editors, never paste or typing

Pasting into the editors has silently truncated multi-kilobyte patches. The push does this
instead:

1. **Before anything is touched**, each local file must be valid UTF-8 without a BOM and without a
   carriage return. CodeMirror and the textarea turn CR and CRLF into LF, so a file holding one
   cannot come back byte-identical; it is refused with the count, and the user is told.
2. The page must be in form mode (`localStorage olympus-editor-mode` not `ide`), the version not
   locked, nothing running on it (`--now` is the user's word for a running check or Trial QA; runs
   in flight always block), and each field editable. A field that is only compared (the frozen
   Dockerfile) is compared **first**: if the page's copy is not the local file, the push stops
   before any editor is touched. Then the stamp is written `ok: false, "a push started and has not
   been verified"` - before the first change, so a push that dies half way blocks every trigger
   exactly like one that mismatched.
3. Each field whose stored text differs is set **whole**, after checking that the editor under
   that label holds the server's copy of that very field (so a moved label or an unsaved edit is
   never overwritten): the three editors through CodeMirror's
   own transaction, `view.dispatch({changes: {from: 0, to: view.state.doc.length, insert:
   text}})`, the view reached at `editor.querySelector(".cm-content").cmTile.view` (older builds:
   `cmView`) - LIVE for the read, SCRIPT for the write; the Task Prompt through the textarea's
   native value setter and an `input` event. The editor's document is compared with the text at
   once.
4. The page saves by itself (SCRIPT): each field has its own 500 ms debounce and its own
   `problems.updateDraft` call; the header reads `Saving…` and then `Saved`. `Saved` is also what
   it reads before the debounce fires, so the push does not trust the word: it waits until the
   **server's copy** of the field equals the text. A failed save shows a toast and the page drops
   the edit - the field goes back to the old text - which is why step 5 exists.
5. The page is **reloaded** - a mark left on the old document must be gone, or the read-back does
   not count - and all four fields - Task Prompt, Dockerfile, Test Patch, Solution Patch - are read
   back in full twice over: the server's copy and the editor's document. Each is hashed with sha256
   in Node and compared with its reference: the local file for a field that was pushed or compared,
   the server's copy from before the push for a field given neither way (the table says which, and
   says so when fewer than four were compared with a file).
6. The table is printed. All identical: the stamp `~/.olympus-web/<ID>/roundtrip.json` reads
   `ok: true`. Any mismatch, a set step that failed, a read-back that could not run: exit 1,
   `STOP`, the stamp stays `ok: false`, and **every trigger on that problem is refused** until a
   push verifies - a stamp that cannot be read refuses too. Tell the user exactly what the table
   shows.

The page also rewrites a patch to end in exactly one newline when someone clicks out of its editor
(SCRIPT); the push does not trigger that, and notes a patch file that does not end that way.

LIVE on 2026-11-18: the read half. On the test draft the four fields read from the form (1,462 /
1,030 / 72,502 / 37,369 characters) hashed identical to the server's copy, none read-only. The
write half has not been run on a real problem.

## 6. Artifacts

**Runs: the Download buttons** (the button LIVE, the download SCRIPT). `Download All (n)` sits in
the runs viewer (`section#agent-runs-section`), builds `agent-runs.zip` in the page after fetching
every artifact and downloads it (`page.waitForEvent("download")`, up to four minutes); it holds
valid runs only - stale and scratched ones are left out. Layout: one folder per run named `<Solver>_<Evaluator>` or
`<Solver>_<Evaluator>_<n>` (for example `Orion_Vega_2`), each with `run.txt` (`Run ID: ...`, the
run's URL, `Solver: X · Eval: Y`) and the artifacts:

| key (`runs artifact --key`) | file |
| --- | --- |
| `solutionPatch` | `solution-patch.patch` |
| `trajectory` | `trajectory.json` |
| `testLog` | `test-log.txt` |
| `evalResult` | `eval-result.json` |
| `junitNewXml` / `junitBaselineXml` | `junit-new.xml` / `junit-baseline.xml` |
| `workspaceDiff` | `workspace-diff.patch` |

`runs artifact <ID> <run> --key K` unpacks the zip under `~/.olympus-web/<ID>/runs/`, finds the
run by the `Run ID` in `run.txt`, and downloads again only when the run is not in the copy it
has. `_download-errors.txt` at the root lists what the site could not fetch. Other buttons seen in
the script: `Download selected (n)`, `Download diamond (n)`.

**Check logs: the viewer** (LIVE). `Build Log`, `Test Log`, `Base Test Log`, `New Test Log` open a
dialog titled with the check's name, tabs `Overview` and the logs, the text in a `<pre>`, and
`Close`. There is no download button; the viewer's title must be the check asked for and its tab
must be the log asked for, then the text is read from the `<pre>` and the dialog is closed.
Keys: `buildLog`, `testLog`, `testShBaseLog`, `testShNewLog`; `p2pTests`, `f2pTests` and
`flakyTests` come from the check's output in the data.

## 7. Run Rollouts (SCRIPT)

`Run Rollouts` opens a dialog titled `Run Rollouts` ("Configure which rollouts to run and how
many. Token cost varies by agent type."): a re-eval callout, `Batch name`, `Preset` buttons
(`Quick Check` = 1 Nova, `Full Evaluation` = 4 Nova + 4 Orion + 4 Vega, and a third titled `Custom
configuration`), the custom mix (rows of Solver select, Evaluator select, a count input 1-20 with
minus and plus, the row's cost, an icon-only remove button; `Add agent type`), `Include hint` - a
checkbox that **exists only when the problem has a hint, and is then ticked by default** - `Cost: N
tokens (M runs)`, the tickets/tokens panel, and `Cancel` / `Run M Agents`. Names in the selects:
`Nova`, `Orion`, `Vega` (and `Castor`); a model the tier cannot run reads `Locked` and is disabled.
`Custom configuration` resets the mix to one row.

A launch beside runs that are still in flight is not refused here: that is the driver's decision
(`rollouts-run` reads the board first and has its own rule), and the dialog itself allows it. What
`rollouts-run` does refuse is to plan from a board it could not read: a failed read of the runs or
of the re-eval offer stops it, and `gate`, `tick` and `score` the same (review: an empty board in
place of a failed read once launched a fifth Orion run).

`rollouts-run` chooses `Custom configuration`, reduces the mix to one row if it is not, selects the
solver and the evaluator (both are required: nothing is left to the dialog's default), sets the
count, and sets the hint box to what was asked: off unless `--hinted`; `--hinted` with no box is
refused; a problem that has a hint but shows no box is refused, because an unhinted launch could
not be guaranteed. Then it reads everything back: one row, the solver, the evaluator, the count,
`(M runs)`, `Cost: N tokens` equal to count × price (Nova 8, Orion 16, Vega 20 since 8 Dec 2026), the hint box, the
launch button reading `Run M Agents`. Anything else: `Cancel`, nothing launched, the reason
printed. `webdry rollouts <ID> --solver S --evaluator E --count N` does all of it and then cancels
(it opens the dialog to do so, which is why a dry session refuses it).

## 8. Creating a draft (SCRIPT)

Opening `/quests/olympus/challenges/new` creates an empty draft at once (`problems.createDraft({})`
on load) and lands on `/challenges/<new id>`. **Opening that URL is the create**: it is never
opened to look, and an id that is not a kh7 code is never put in a problem URL. A draft cannot be
deleted, so once its id is known `problems create` always prints it, whatever fails afterwards, and
exits 3 with what did not hold. It sets title, repository, commit and issue URL through their inputs
(in that order: a repository change clears the other two, and the issue input enables only after
it; the two search popovers are closed with Escape) and language and category through their
dropdowns (`cpp` finds the `C++` option), waiting for the server to hold each. **Choosing the
language makes the site fill the Dockerfile with its template for that language**, so the first
push after a create must carry the Dockerfile, and that dropdown is never touched on an existing
draft. `--difficulty`, `--estimated-loc` and `--description` have no field (the description goes in
with the push).

## 8b. What else is switched off while the CLI is

- **The `dd` collector's watcher.** `confirm` and `push` used to start it; it reads the platform
  with the olympus CLI and the CLI's token, so on the website path it is not started. Its local
  records (`ingest`, `event`) are still written.
- **`platform`** forwards only the commands it names (`problems mine|create|edit|view|download`,
  `checks view|artifact`, `runs view|artifact`, `auth status`). It is not a second way to click.
- **The CLI as a fallback** needs both the user's word and a CLI the backend answers: `olympus auth
  status` only decodes the stored token and reads "Logged in" all through the outage, so the test
  is `auth status` **and** one read (`problems mine`) the backend has to answer (review).

## 9. Never

`Submit` and `Lock Version` are never clicked: every click target passes one gate in
`web-inpage.js` that refuses them by text, title and aria-label, `problems submit` and `problems
version create` are refused by `shipd-web.mjs`, and `olympus.sh submit` prints the page for the
user. The new-version control is the user's too. No terms modal is ever accepted: a dialog that is
not the one a trigger expects is cancelled, never confirmed.

## 10. What is owed: the three steps on a test problem, with the user's approval

Read-only, done 2026-11-18: the board matches the page (sixteen rows, with the shipped library);
`status` and `next` print the rows the CLI used to print; every locator finds its own button on a
draft and on an accepted problem with 148 runs, and finds nothing where there is nothing.

Still to do in a cloud session, where `shipd` exists, each after the user says yes:

0. `olympus.sh auth` (signed in, and `shipd js` runs this skill's snippets), `olympus.sh webcheck
   <ID>` (free).
1. **One cheap click, end to end.** `olympus.sh webdry prechecks <ID>` first (free), then
   `olympus.sh prechecks-run <ID> --force` (0.5 tokens): the three lines `pre-read`, `clicked ...
   -> "Run Prechecks" (Cost: 0.5 tokens) -> Confirm`, `STARTED`, then `prechecks-wait` and the
   result read back.
2. **One patch round trip.** `olympus.sh push <ID>` on a draft: the table with four `yes` rows.
3. The paths that then remain unexercised, each confirmed by its first real use: a single check, a
   step, the Scope Gate, the image rebuild, Run Rollouts (`webdry rollouts` first), Trial QA,
   re-eval, `Download All`, the Create flow.

## 11. When the page and this map disagree

The symptoms: `webcheck` prints a `DIFF` row twice running; a trigger says `no button matching`,
`an unexpected dialog opened`, or names a price that was not expected; the push says an editor is
not on the page. Stop there. Read `olympus.sh web dom <ID>` (what the page shows, section by
section) and `olympus.sh web form <ID>`, tell the user what moved, and change the selector in
`web-inpage.js` and its row here together. A button is never guessed, and nothing that spends
tokens or changes a problem is clicked to find out what it does.
