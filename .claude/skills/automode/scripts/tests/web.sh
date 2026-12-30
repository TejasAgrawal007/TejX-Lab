#!/usr/bin/env bash
# web.sh - the website data source, THE FALLBACK since 2026-11-21 (shipd-web.mjs, the _cli wrapper of
# olympus.sh, the web client of prechecks.mjs) walked end to end against fake-shipd.mjs. No network,
# no tokens, no real page. Every scenario here runs with the user's `use-website` marker in place
# (fresh() writes it): without it the source is the shipd CLI, which tests/cli.sh covers.
# The locators themselves run on a small DOM in dom.mjs (called at the end). What neither can
# show - that the live page still has the buttons web-map.md records - is what
# `olympus.sh webcheck <ID>` and `olympus.sh webdry <kind> <ID>` read off the real page.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"; SCRIPTS="$(dirname "$HERE")"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home" "$T/ws/deliverables"
printf '#!/bin/sh\nexec node "%s/fake-shipd.mjs" "$@"\n' "$HERE" > "$T/bin/shipd"; chmod +x "$T/bin/shipd"
export SHIPD_BIN="$T/bin/shipd" FAKE_SHIPD_STATE="$T/state.json" FAKE_SHIPD_ZIP="$T/agent-runs.zip" OLYMPUS_WEB_HOME="$T/home" OLYMPUS_COLLECT=0 NO_COLOR=1
export OLYMPUS_WEB_POLL_MS=150 OLYMPUS_WEB_POLLS=4   # the post-read waits 90 s on the real site
unset OLYMPUS_SOURCE OLYMPUS_BIN OLYMPUS_WEB_DRY OLYMPUS_READONLY OLYMPUS_COLLECTOR
# three stand-ins for the olympus CLI; the broken one is the default, so no real CLI is ever run here
printf '#!/bin/sh\necho "{\\"code\\":\\"NoAuthProvider\\"}" >&2; exit 1\n' > "$T/bin/olympus-broken"
printf '#!/bin/sh\necho "  You are signed out."; exit 0\n' > "$T/bin/olympus-out"
# the outage itself: `auth status` reads the stored token and says Logged in, every backend call is refused
printf '#!/bin/sh\ncase "$1 $2" in "auth status") echo "  Logged in as someone"; exit 0 ;; *) echo "{\\"code\\":\\"NoAuthProvider\\",\\"message\\":\\"No auth provider found matching the given token\\"}" >&2; exit 1 ;; esac\n' > "$T/bin/olympus-outage"
cat > "$T/bin/olympus" <<EOF
#!/bin/sh
case "\$1 \$2" in "auth status") echo "  Logged in as someone"; exit 0 ;; "problems mine") echo "[]" ;; "checks view") node -e 'console.log(JSON.stringify(JSON.parse(require("fs").readFileSync(process.env.FAKE_SHIPD_STATE,"utf8")).checks))' ;; "runs view") node -e 'console.log(JSON.stringify(JSON.parse(require("fs").readFileSync(process.env.FAKE_SHIPD_STATE,"utf8")).runs))' ;; *) echo "{}" ;; esac
EOF
chmod +x "$T/bin/olympus" "$T/bin/olympus-broken" "$T/bin/olympus-out" "$T/bin/olympus-outage"
export OLYMPUS_BIN="$T/bin/olympus-broken" OLYMPUS_WEB_LOCK_WAIT_MS=1500
WEB="node $SCRIPTS/shipd-web.mjs"; OS="bash $SCRIPTS/olympus.sh"; ID=kh7testdraft00000000000000000000; D="$T/ws/deliverables"
pass=0; failn=0
ok()  { pass=$((pass+1)); }
bad() { failn=$((failn+1)); echo "FAIL: $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -12 | sed 's/^/      /'; }
has() { case "$2" in *"$1"*) ok ;; *) bad "$3 (wanted: $1)" "$2" ;; esac; }
hasnt() { case "$2" in *"$1"*) bad "$3 (not wanted: $1)" "$2" ;; *) ok ;; esac; }
rc_is() { [ "$1" = "$2" ] && ok || bad "$3 (exit $1, wanted $2)" "${4:-}"; }
is() { [ "$1" = "$2" ] && ok || bad "$3 (got: $1, wanted: $2)"; }
clicks() { node -e 'const s=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));console.log((s.log||[]).filter(e=>e.click).map(e=>e.click+":"+e.text).join(" "))' "$FAKE_SHIPD_STATE"; }
gotos() { node -e 'const s=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));console.log((s.log||[]).filter(e=>e.goto).length)' "$FAKE_SHIPD_STATE"; }
get() { node -e 'const s=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));console.log(JSON.stringify(eval("s."+process.argv[2])))' "$FAKE_SHIPD_STATE" "$1"; }
tweak() { node -e 'const f=process.env.FAKE_SHIPD_STATE,s=JSON.parse(require("fs").readFileSync(f));eval(process.argv[1]);require("fs").writeFileSync(f,JSON.stringify(s))' "$1"; }
missing_step_one() {
  tweak 'for (const key of ["verifyTests","verifySolution","verifyFlakiness","descriptionQuality"]) delete s.checks.dynamicChecks[key]'
}
more() { (cat "$D/$1"; echo "+ ${2:-one more line}") > "$D/.t" && mv "$D/.t" "$D/$1"; }

fresh() {  # fresh [scenario-json]: a draft whose checks all passed and went stale, no runs
  node -e '
    const sc = JSON.parse(process.argv[2] || "{}");
    const chk = (v, stale) => ({ status: "completed", stale, output: { verdict: v }, jobId: "j1", startedAt: 1 });
    const mk = (n, c) => (c + "\n").repeat(n);
    const fields = { description: "Make the counter move only when content changes.\n", dockerfile: "FROM scratch\n", testPatch: mk(4000, "+ test line"), solutionPatch: mk(900, "+ solution line") };
    const state = { url: "about:blank", signedIn: sc.signedOut ? false : true, scenario: sc, log: [], dialog: null, marked: null, pendingSave: null, clicks: 0,
      fields, form: { ...fields }, balance: { balance: 1000, cap: 1500 },
      checks: { prechecks: ["github_setup","problem_and_tests","plagiarism_review","dockerfile","solution_patch"].map((s) => ({ stageId: s, status: "pass", _creationTime: 1000, checks: [] })),
        dynamicChecks: { verifyTests: chk("PASS", sc.freshChecks ? false : true), verifySolution: chk("PASS", sc.freshChecks ? false : true), verifyFlakiness: chk("PASS", true), descriptionQuality: chk("FAIL", true), solutionQuality: chk("PASS", true), verifyFairness: chk("PASS", true) },
        readiness: { canSubmit: false, criteria: [], trialQa: { state: "not_run" } }, scopeGateState: { fresh: false, inFlight: false, canRunDynamicChecks: true, latestVerdict: "pass", current: { _id: "sg1", status: "completed" } },
        imageStatus: { hasImage: true, stale: false }, buildJob: { _id: "b1", status: "completed" }, version: 0 },
      runs: { runs: sc.runs || [], criteria: { allPassing: false, criteria: [] }, falsePositiveCheck: sc.fp || { state: "not_run", tokenCost: 30 }, version: 0 },
      view: { _id: process.argv[1], title: "Test draft", status: "draft", lastDraftEditedAt: 1, latestVersion: { _id: "v1", version: 0, isLocked: false, githubRepoUrl: "https://github.com/o/r", githubCommitHash: "a".repeat(40), language: "go", category: "feature_request" } } };
    require("fs").writeFileSync(process.env.FAKE_SHIPD_STATE, JSON.stringify(state));
    for (const [f, k] of [["Description.md","description"],["Dockerfile","dockerfile"],["test.patch","testPatch"],["solution.patch","solutionPatch"]]) require("fs").writeFileSync(process.argv[3] + "/" + f, fields[k]);
  ' "$ID" "${1:-}" "$D"
  rm -rf "$T/home"; mkdir -p "$T/home"
  # the website is the fallback: it is the source only while the user's word says so
  printf '2026-11-21T00:00:00Z  web: use the browser for this one please\n' > "$T/home/use-website"
}

fresh_prechecks() {
  fresh "$@"
  tweak 's.checks.prechecks.forEach(x => x.stale = true); s.checks.dynamicChecks.descriptionQuality.output.verdict = "PASS"'
}
fresh_build() {
  fresh "$@"
  tweak 's.checks.imageStatus.stale = true'
}

fresh_scopegate() {
  fresh "$@"
  tweak 's.checks.dynamicChecks.descriptionQuality.output.verdict = "PASS"'
}

# ---- 1. reads: the same JSON keys the CLI printed ------------------------------------------------
fresh
o=$($WEB checks view $ID --json 2>&1); rc_is $? 0 "checks view" "$o"
has '"prechecks"' "$o" "checks view has prechecks"; has '"scopeGateState"' "$o" "checks view has scopeGateState"; has '"imageStatus"' "$o" "checks view has imageStatus"
o=$($WEB runs view $ID --json 2>&1); has '"falsePositiveCheck"' "$o" "runs view has falsePositiveCheck"; has '"criteria"' "$o" "runs view has criteria"
o=$($WEB problems view $ID --json 2>&1); has '"latestVersion"' "$o" "problems view has latestVersion"
o=$($WEB auth status 2>&1); has "Signed in to shipd.ai as fakeuser" "$o" "auth status"; has "shipd js answers" "$o" "auth status probes the snippet contract"
o=$($WEB problems download $ID --out "$T/dl" --force 2>&1); cmp -s "$T/dl/test.patch" "$D/test.patch" && cmp -s "$T/dl/task.md" "$D/Description.md" && ok || bad "download writes the stored fields" "$o"
is "$(clicks)" "" "reads click nothing"
# a read never opens anything but a problem page: `new` would create a draft
fresh; o=$($WEB checks view new --json 2>&1); rc_is $? 1 "an id that is not an id is refused" "$o"; has "is not a problem id" "$o" "says why"; is "$(gotos)" 0 "nothing was opened for a bad id"
o=$($WEB web click check descriptionQuality $ID 2>&1); rc_is $? 1 "swapped arguments are refused" "$o"; is "$(gotos)" 0 "nothing was opened for swapped arguments"
# the other snippet form: a runner that evaluates a script instead of a function body
fresh '{"scriptMode":true}'; o=$($WEB checks view $ID --json 2>&1); rc_is $? 0 "the expression form is used when return is illegal" "$o"; has '"prechecks"' "$o" "and its result is read"

# ---- 2. the source rule (2026-11-21): the shipd CLI, unless the user said to use the website --------
fresh
has web "$($WEB source)" "with the user's marker the source is web"
rm -f "$T/home/use-website"
is "$($WEB source)" cli "without the marker the source is the CLI"
is "$(OLYMPUS_SOURCE=web $WEB source 2>&1)" cli "an environment variable alone does not switch to the website"
NOCLI=(env SHIPD_CLI="$T/bin/none" PATH="/usr/bin:/bin:$(dirname "$(command -v node)"):$(dirname "$(command -v jq)")" HOME="$T/nohome" OLYMPUS_SNAP_RETRY_S=0)
o=$(cd "$T/ws" && "${NOCLI[@]}" $OS status $ID 2>&1); [ $? != 0 ] && ok || bad "with no CLI installed a read must fail, not fall back to the website" "$o"
is "$(gotos)" 0 "a missing CLI never opens the website by itself"
has "npm install -g @shipd-ai/cli" "$o" "a missing CLI says how to install it"
hasnt "STATUS  STEP" "$o" "no empty board is printed after a failed read"
o=$(cd "$T/ws" && "${NOCLI[@]}" $OS platform checks view $ID --json 2>&1); rc_is $? 1 "the passthrough fails the same way" "$o"; has "shipd login" "$o" "and says the login is the user's"
printf '2026-11-21T00:00:00Z  web: use the browser for this one please\n' > "$T/home/use-website"
has web "$($WEB source)" "the marker back: web again"
# the browser helper is also called shipd: the CLI finder must not take it, and the helper finder must not take the CLI
mkdir -p "$T/npm/lib/node_modules/@shipd-ai/cli/dist" "$T/npm/bin"
printf '#!/bin/sh\necho 0.4.0\n' > "$T/npm/lib/node_modules/@shipd-ai/cli/dist/index.js"; chmod +x "$T/npm/lib/node_modules/@shipd-ai/cli/dist/index.js"; ln -sf "$T/npm/lib/node_modules/@shipd-ai/cli/dist/index.js" "$T/npm/bin/shipd"
is "$(node --input-type=module -e 'import { isOfficialCli } from "'"$SCRIPTS"'/shipd-web.mjs"; console.log(isOfficialCli(process.argv[1]), isOfficialCli(process.argv[2]))' "$T/npm/bin/shipd" "$T/bin/shipd")" "true false" "the npm CLI is told from the browser helper"
is "$(SHIPD_BIN= PATH="$T/npm/bin:/usr/bin:/bin:$(dirname "$(command -v node)")" node --input-type=module -e 'import { shipdBin } from "'"$SCRIPTS"'/shipd-web.mjs"; let b = null; try { b = shipdBin(); } catch (e) { b = null; } console.log(b && String(b).includes("/npm/bin/") ? "took-the-cli" : "ok")' 2>&1)" ok "the browser-helper finder skips the npm CLI on PATH"

# ---- 3. status / next: the same rows from either source ------------------------------------------
for sub in status next; do
  a=$(cd "$T/ws" && OLYMPUS_BIN="$T/bin/olympus" $OS $sub $ID 2>&1)
  rm -f "$T/home/cli-is-back" "$T/home/cli-auth-ok"
  b=$(cd "$T/ws" && $OS $sub $ID 2>&1)
  echo "2026-11-20 the user: the CLI is back" > "$T/home/cli-is-back"
  [ -n "$a" ] && [ "$a" = "$b" ] && ok || bad "olympus.sh $sub prints the same from the CLI and from the website" "$(diff <(echo "$a") <(echo "$b") | head -8)"
  has "verifyTests" "$b" "olympus.sh $sub prints real rows"
done
rm -f "$T/home/cli-is-back" "$T/home/cli-auth-ok"
has "source: web" "$(cd "$T/ws" && $OS source 2>&1)" "olympus.sh source"

# ---- 4. the board against the page ----------------------------------------------------------------
fresh; o=$($WEB web check $ID 2>&1); rc_is $? 0 "web check matches" "$o"; has "NEXT STEP" "$o" "web check prints the page's banner"; hasnt "DIFF" "$o" "no DIFF row"
fresh '{"domFlip":"verifyTests"}'; o=$($WEB web check $ID 2>&1); rc_is $? 1 "web check exits 1 on a difference" "$o"; has "*** DIFF ***" "$o" "the differing row is marked"

# ---- 5. a click: pre-read, the one button, the dialog, Confirm, post-read -------------------------
fresh_prechecks; o=$($WEB web click prechecks $ID --dry-run 2>&1); rc_is $? 0 "dry run" "$o"; has "DRY RUN" "$o" "dry run says so"; is "$(clicks)" "" "dry run clicks nothing"
o=$($WEB web click prechecks $ID 2>&1); rc_is $? 0 "prechecks click" "$o"
has 'clicked "Re-run Checks 0.50" -> "Run Prechecks" (Cost: 0.5 tokens) -> Confirm' "$o" "the click line names button, dialog and cost"; has "STARTED" "$o" "post-read confirms the start"; has "spent 0.5" "$o" "the spend is read off the balance"
is "$(clicks)" "prechecks:Re-run Checks 0.50 dialog-button:Confirm" "exactly two clicks"
o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "a running job is not re-triggered" "$o"; has "already in flight" "$o" "says it is running"
fresh; o=$($WEB web click check $ID descriptionQuality 2>&1); rc_is $? 0 "single check click" "$o"; has '"Run Task Prompt Quality" (Cost: 4 tokens)' "$o" "single check dialog"
fresh '{"skipConfirm":true}'; missing_step_one; o=$($WEB web click check $ID verifyTests 2>&1); rc_is $? 0 "single check with the confirm skipped in the browser" "$o"; has "(no dialog)" "$o" "reports no dialog"; has STARTED "$o" "still verified by the post-read"
fresh; o=$($WEB web click step $ID 1 2>&1); rc_is $? 1 "the raw browser refuses a blanket step during repair" "$o"; is "$(clicks)" "" "no raw step click during repair"
fresh; o=$($WEB web click check $ID verifyTests --final 2>&1); rc_is $? 1 "the raw browser holds an unrelated stale pass even with --final" "$o"; is "$(clicks)" "" "no raw check click during repair"
fresh; tweak 's.checks.dynamicChecks.descriptionQuality.output.verdict="PASS"'; o=$($WEB web click check $ID verifyTests --target 2>&1); rc_is $? 0 "the raw browser can select one stale repair target" "$o"; has STARTED "$o" "one stale target started"
fresh; missing_step_one; o=$($WEB web click step $ID 1 2>&1); rc_is $? 0 "step 1 click" "$o"; has '"Run Step 1 checks" (Cost: 5.5 tokens)' "$o" "step dialog and cost"
fresh_build; o=$($WEB web click build $ID 2>&1); rc_is $? 0 "rebuild starts with no dialog" "$o"; has "(no dialog)" "$o" "build has no dialog"; has "spent 0.5" "$o" "build spend"
fresh_scopegate '{"tickets":true}'; o=$($WEB web click scopegate $ID --use-general-tokens 2>&1); rc_is $? 0 "tokens instead of revision tickets" "$o"; has "dialog-button:Use tokens instead" "$(clicks)" "the toggle was clicked"; hasnt "revision tickets first" "$o" "the line does not claim tickets after the switch"
fresh_scopegate '{"tickets":true}'; o=$($WEB web click scopegate $ID 2>&1); rc_is $? 0 "revision tickets are the default" "$o"; has "revision tickets first" "$o" "the line says tickets are in use"

fresh; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "current passing stages refuse a repeat" "$o"; is "$(clicks)" "" "fresh prechecks were not clicked"
fresh; o=$($WEB web click build $ID 2>&1); rc_is $? 1 "current image refuses a rebuild" "$o"; is "$(clicks)" "" "a current image costs nothing"
fresh; tweak 's.checks.scopeGateState.fresh=true'; o=$($WEB web click scopegate $ID 2>&1); rc_is $? 1 "current Scope Gate refuses a repeat" "$o"; is "$(clicks)" "" "a current Scope Gate costs nothing"
fresh '{"fp":{"state":"passed","runsChangedSinceCheck":false,"tokenCost":30}}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 1 "Trial QA already passed on this cohort" "$o"; is "$(clicks)" "" "the graded cohort was not charged twice"

# ---- 6. refusals: wrong price, unparsed price, wrong dialog, disabled, absent, nothing started ----
fresh '{"dialogCost":5}'; o=$($WEB web click check $ID descriptionQuality 2>&1); rc_is $? 1 "a dialog price that differs stops the click" "$o"; has 'the dialog says "Cost: 5 tokens", exactly 4 tokens were expected - cancelled' "$o" "names both prices"
hasnt "Confirm" "$(clicks)" "Confirm was not clicked on a wrong price"; has "1000" "$(get balance.balance)" "nothing was spent"; has "the balance is unchanged" "$o" "said only after a post-read"
fresh_scopegate '{"dialogCostText":"Cost: 4 free"}'; o=$($WEB web click scopegate $ID 2>&1); rc_is $? 1 "a price that cannot be parsed is never confirmed" "$o"; hasnt "Confirm" "$(clicks)" "Confirm not clicked on an unparsed price"; has "1000" "$(get balance.balance)" "nothing spent on an unparsed price"
fresh '{"dialogCostText":"Cost: 5.5 2 tokens"}'; missing_step_one; o=$($WEB web click step $ID 1 2>&1); rc_is $? 1 "a discounted step price is not confirmed" "$o"; hasnt "Confirm" "$(clicks)" "Confirm not clicked on a discounted price"
fresh '{"stepCost":{"1":50}}'; missing_step_one; o=$($WEB web click step $ID 1 2>&1); rc_is $? 1 "a step price above the whole step is refused" "$o"; has "outside what this step can cost" "$o" "says so"; is "$(clicks)" "" "nothing clicked for an impossible step price"
fresh_build '{"buildButton":"Rebuild"}'; o=$($WEB web click build $ID 2>&1); rc_is $? 1 "a button with no price is not clicked" "$o"; has "shows no price" "$o" "says so"; is "$(clicks)" "" "nothing clicked without a price"
fresh '{"buttonCost":{"descriptionQuality":6}}'; o=$($WEB web click check $ID descriptionQuality 2>&1); rc_is $? 1 "a button price that differs is not clicked" "$o"; has "the button reads 6 tokens, 4 were expected" "$o" "names both"; is "$(clicks)" "" "nothing clicked on a wrong button price"
fresh_prechecks '{"dialogTitle":"Delete this problem?"}'; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "an unexpected dialog is cancelled" "$o"; has "unexpected dialog" "$o" "says so"; hasnt "Confirm" "$(clicks)" "Confirm not clicked on an unexpected dialog"
fresh_build '{"buildDialog":"Delete this problem?","buildSilent":true}'; o=$($WEB web click build $ID 2>&1); rc_is $? 1 "any dialog after Rebuild is cancelled" "$o"; has "a dialog opened where none belongs" "$o" "says so"; hasnt "Confirm" "$(clicks)" "Confirm never clicked after Rebuild"
fresh_build '{"buildDialog":"Something"}'; o=$($WEB web click build $ID 2>&1); rc_is $? 1 "a dialog after a Rebuild that did start" "$o"; has "BUT the board shows it started or the balance moved" "$o" "does not claim nothing was spent"
fresh; missing_step_one; o=$($WEB web click step $ID 2 2>&1); rc_is $? 1 "a locked step is not clicked" "$o"; has "LOCKED" "$o" "names the required prerequisite"; is "$(clicks)" "" "locked step not clicked"
fresh; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 1 "Trial QA with no button is not clicked" "$o"; has "NOT clicked" "$o" "says not clicked"; is "$(clicks)" "" "no button was clicked for Trial QA"
fresh_scopegate '{"noStart":true}'; o=$($WEB web click scopegate $ID 2>&1); rc_is $? 1 "clicked but not started is an error" "$o"; has "Do NOT click again" "$o" "tells not to click again"
fresh_prechecks; tweak 's.checks.prechecks.forEach(x=>x.status="running")'; o=$($WEB web click prechecks $ID --force 2>&1); rc_is $? 1 "no flag clicks a job that is already running" "$o"; is "$(clicks)" "" "nothing clicked with --force"
fresh '{"fp":{"state":"running","tokenCost":30},"trialqaButton":"Run 30"}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 1 "Trial QA in flight is refused" "$o"; has "Trial QA is already in flight" "$o" "says so"; is "$(clicks)" "" "nothing clicked on a running Trial QA"
fresh_prechecks '{"rerender":true}'; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "a button that changed after it was found is not clicked" "$o"; has "nothing was clicked" "$o" "says nothing was clicked"; is "$(clicks)" "" "really nothing clicked"
fresh_prechecks '{"throwOn":"dialog","throwAfterClicks":1}'; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "a failure after the click is an unknown state" "$o"; has "UNKNOWN" "$o" "says unknown"; has "Do NOT click again" "$o" "and not to click again"
fresh_prechecks '{"domVersion":3}'; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "the page on another version is refused" "$o"; has "the page shows v3" "$o" "says which"; is "$(clicks)" "" "nothing clicked on the wrong version"
fresh '{"signedOut":true}'; o=$($WEB checks view $ID --json 2>&1); rc_is $? 1 "signed out is an error" "$o"; has "NOT SIGNED IN" "$o" "says not signed in"
# flags: a typo must never turn a dry run into a click
fresh_prechecks; for f in "--dryrun" "-n" "--dry-run=true" "--hinted=false" "--force" "--force=false" "--json"; do o=$($WEB web click prechecks $ID $f 2>&1); rc_is $? 1 "flag $f is refused" "$o"; done; is "$(clicks)" "" "no click behind a bad flag"
o=$($WEB web click rollouts $ID --solver orion --evaluator orin --count 1 2>&1); rc_is $? 1 "an unknown evaluator is refused" "$o"; has "must be nova, orion or vega" "$o" "says so"
o=$($WEB web click rollouts $ID --solver orion --count 1 2>&1); rc_is $? 1 "a missing evaluator is refused" "$o"
o=$($WEB problems edit $ID --test-patch 2>&1); rc_is $? 1 "a flag without its value is refused" "$o"; has "needs a value" "$o" "says so"; is "$(gotos)" 0 "nothing opened behind bad flags"

# ---- 7. Trial QA and re-eval: the price comes from the record, never from the button -----------------
fresh '{"trialqaButton":"Run 30"}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 0 "Trial QA at its price" "$o"; has '"Run Trial QA" (Cost: 30 tokens)' "$o" "Trial QA dialog"; has "spent 30" "$o" "Trial QA spend"
fresh '{"trialqaButton":"Finish no charge","fp":{"state":"passed_with_warnings","tokenCost":0}}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 0 "a free Trial QA run" "$o"; has "(no dialog)" "$o" "free run has no dialog"; has "spent 0" "$o" "free run costs nothing"
fresh '{"trialqaButton":"Re-run 30","fp":{"state":"passed_with_warnings","tokenCost":0}}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 1 "a free run whose button shows a price is not clicked" "$o"; has 'does not read "no charge"' "$o" "says so"; is "$(clicks)" "" "not clicked"
fresh '{"trialqaButton":"Run 30","fp":{"state":"not_run"}}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 1 "Trial QA with no price on record is refused" "$o"; has "carries no price" "$o" "says so"
fresh '{"trialqaButton":"Run 35","fp":{"state":"not_run","tokenCost":30}}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 1 "Trial QA button at another price is refused" "$o"; is "$(clicks)" "" "not clicked at another price"
RUNS='[{"id":"runA","status":"completed","label":"a"},{"id":"runB","status":"completed","label":"b"}]'
fresh "{\"runs\":$RUNS,\"reevalButton\":\"Re-eval 2 6.8\",\"reevalOffer\":{\"eligible\":true,\"runCount\":2,\"tokenCost\":6.8}}"; o=$($WEB web click reeval $ID 2>&1); rc_is $? 0 "re-eval at the offer's price" "$o"; has '"Re-evaluate 2 rollouts" (Cost: 6.8 tokens)' "$o" "re-eval dialog"
fresh "{\"runs\":$RUNS,\"reevalButton\":\"Re-eval 3 6.8\",\"reevalOffer\":{\"eligible\":true,\"runCount\":2,\"tokenCost\":6.8}}"; o=$($WEB web click reeval $ID 2>&1); rc_is $? 1 "a re-eval button for another run count is not clicked" "$o"; is "$(clicks)" "" "not clicked"
fresh "{\"runs\":$RUNS,\"reevalButton\":\"Re-eval 2 6.8\"}"; o=$($WEB web click reeval $ID 2>&1); rc_is $? 1 "no offer, no re-eval" "$o"; has "offers no re-eval" "$o" "says so"

# ---- 8. never: Submit, Lock Version ---------------------------------------------------------------
fresh; o=$($WEB problems submit $ID 2>&1); rc_is $? 1 "submit refused"; has "never clicks Submit or Lock Version" "$o" "submit message"
o=$($WEB problems version create $ID 2>&1); rc_is $? 1 "version create refused"; is "$(clicks)" "" "nothing was clicked"
o=$(cd "$T/ws" && $OS newversion $ID --force 2>&1); rc_is $? 1 "olympus.sh newversion refused on the website"; has "never clicked by this skill" "$o" "newversion message"

# ---- 9. the push: set, saved, reload, all four read back by sha256 ---------------------------------
ALL4="--description-file=$D/Description.md --test-patch=$D/test.patch --solution-patch=$D/solution.patch --verify-dockerfile=$D/Dockerfile"
fresh; printf 'A new first line.\n' > "$D/Description.md"; more test.patch
o=$($WEB problems edit $ID $ALL4 2>&1); rc_is $? 0 "push round trip" "$o"
has "all 4 fields byte-identical after reload (4 against local files, 0 unchanged" "$o" "all four verified against local files"; has "set Task Prompt: saved" "$o" "description set"; has "set Test Patch: saved" "$o" "test patch set"; hasnt "set Solution Patch" "$o" "an unchanged field is not set"
has '"ok": true' "$(cat "$T/home/$ID/roundtrip.json")" "the stamp reads ok"; is "$(clicks)" "" "the push clicks nothing"
fresh '{"truncate":"testPatch","truncateAt":20000}'; more test.patch
o=$($WEB problems edit $ID $ALL4 2>&1); rc_is $? 1 "a truncated save stops the push" "$o"
has "STOP - the round trip is NOT byte-identical: Test Patch" "$o" "names the field"; has "*** NO ***" "$o" "the table marks it"
o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "nothing fires after a failed round trip" "$o"; has "did NOT round-trip" "$o" "the trigger says why"; is "$(clicks)" "" "no trigger clicked after a failed round trip"
fresh '{"saveFails":"testPatch"}'; more test.patch; o=$($WEB problems edit $ID $ALL4 2>&1); rc_is $? 1 "a save the page drops stops the push" "$o"; has "NOT SAVED" "$o" "says not saved"; has '"ok": false' "$(cat "$T/home/$ID/roundtrip.json")" "stamp reads not ok"
# the stamp is written before the first change: a push that dies half way blocks triggers too
fresh; o=$($WEB problems edit $ID $ALL4 2>&1); rc_is $? 0 "a first push verifies" "$o"
tweak 's.scenario={throwOn:"setEditor"}'; more test.patch; o=$($WEB problems edit $ID $ALL4 2>&1); rc_is $? 1 "a push that throws while setting" "$o"; has '"ok": false' "$(cat "$T/home/$ID/roundtrip.json")" "the earlier ok stamp did not survive it"
tweak 's.scenario={}'; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "and the trigger is refused" "$o"; is "$(clicks)" "" "no click after a push that threw"
echo '{"ok": tr' > "$T/home/$ID/roundtrip.json"; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "an unreadable stamp refuses too" "$o"; has "cannot be read" "$o" "says so"
fresh; printf 'FROM other\n' > "$D/Dockerfile"; more test.patch
o=$($WEB problems edit $ID --test-patch=$D/test.patch --verify-dockerfile=$D/Dockerfile 2>&1); rc_is $? 1 "an unpushed Dockerfile that differs stops before anything is set" "$o"; has "it is not being pushed" "$o" "names it"; has "before anything was changed" "$o" "says nothing was changed"; cmp -s <(get fields.testPatch) <(get form.testPatch) && ok || bad "an editor was set before the stop"
o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "and nothing fires while the four do not match" "$o"
fresh; printf 'line one\r\nline two\r\n' > "$D/test.patch"
o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "a CR in the file is refused before anything is touched" "$o"; has "carriage return" "$o" "says why"; is "$(get 'log.length')" 0 "the page was not touched"
fresh '{"locked":true}'; o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "a locked version is refused" "$o"; has LOCKED "$o" "says locked"
fresh; tweak 's.checks.dynamicChecks.verifyTests.status="running"'; more test.patch
o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "a push waits for a running check" "$o"; has "still running on this version: verifyTests" "$o" "names what runs"
o=$($WEB problems edit $ID --test-patch=$D/test.patch --now 2>&1); rc_is $? 0 "--now is the user's word for a running check" "$o"
fresh '{"runs":[{"id":"r1","status":"running"}]}'; more test.patch; o=$($WEB problems edit $ID --test-patch=$D/test.patch --now 2>&1); rc_is $? 1 "--now never covers rollouts in flight" "$o"; has "runs are never cancelled" "$o" "says so"
fresh; more test.patch; o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 0 "a one-field push still reads all four back" "$o"; has "(1 against local files, 3 unchanged" "$o" "and says how many were compared with a file"
fresh; o=$($WEB problems edit $ID --dockerfile=$D/Dockerfile --verify-dockerfile=$D/Dockerfile 2>&1); rc_is $? 1 "a field given to push and to verify is refused" "$o"
fresh '{"editorMismatch":"testPatch"}'; more test.patch; o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "an editor that does not hold the server's copy is not overwritten" "$o"; has "does not hold the server" "$o" "says so"
fresh '{"noReload":true}'; more test.patch; o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "a read-back without a real reload does not count" "$o"; has "did not reload" "$o" "says so"; has '"ok": false' "$(cat "$T/home/$ID/roundtrip.json")" "stamp not ok without a reload"
fresh '{"readOnlyEditors":true}'; more test.patch; o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "editors that are not editable are not set" "$o"; has "not editable" "$o" "says so"
# through olympus.sh push (the gates it runs first are switched off with their own flags)
fresh; more test.patch
o=$(cd "$T/ws" && $OS push $ID --no-shape --no-2x2 2>&1); rc_is $? 0 "olympus.sh push through the website" "$o"; has "pushing through the website editors" "$o" "push says which path"; has "byte-identical after reload (4 against local files" "$o" "push gives all four to the round trip"

# ---- 10. artifacts -----------------------------------------------------------------------------------
fresh "{\"runs\":$RUNS}"
mkdir -p "$T/z/Orion_Nova_1" "$T/z/Orion_Nova_2"
printf 'Run ID: runA\nSolver: Orion\n' > "$T/z/Orion_Nova_1/run.txt"; echo '{"steps":[1]}' > "$T/z/Orion_Nova_1/trajectory.json"
printf 'Run ID: runB\nSolver: Orion\n' > "$T/z/Orion_Nova_2/run.txt"; echo 'diff --git a b' > "$T/z/Orion_Nova_2/solution-patch.patch"
(cd "$T/z" && python3 -c 'import zipfile,os,sys
z=zipfile.ZipFile(sys.argv[1],"w")
for d,_,fs in os.walk("."):
    for f in fs: z.write(os.path.join(d,f))
z.close()' "$FAKE_SHIPD_ZIP")
o=$($WEB runs artifact $ID runB --key solutionPatch 2>/dev/null); has "diff --git a b" "$o" "run artifact from the Download All zip"
o=$($WEB runs artifact $ID runA --key trajectory 2>/dev/null); has '"steps"' "$o" "second artifact from the cached zip"
is "$(clicks)" "download-all:Download All (2)" "one download click serves both"
fresh; o=$($WEB checks artifact $ID verifyTests --key buildLog 2>/dev/null); has "fake Build Log of verifyTests" "$o" "check log from the viewer"; is "$(get dialog)" null "the log viewer was closed"
fresh '{"logTitle":"Verify Solution"}'; o=$($WEB checks artifact $ID verifyTests --key buildLog 2>&1); rc_is $? 1 "a viewer for another check is not read" "$o"; has 'not Verify Tests' "$o" "says whose it is"; is "$(get dialog)" null "and it is closed"

# ---- 11. rollouts: the dialog configured, read back, launched ----------------------------------------
RO="--solver orion --evaluator vega"
fresh '{"freshChecks":true}'; o=$($WEB web click rollouts $ID $RO --count 4 --dry-run 2>&1); rc_is $? 0 "rollouts dry run" "$o"; has "dry run: the dialog was configured, read back and cancelled" "$o" "dry run cancels"; has "[]" "$(get runs.runs)" "dry run launched nothing"
fresh '{"freshChecks":true}'; o=$($WEB web click rollouts $ID $RO --count 4 2>&1); rc_is $? 0 "rollouts launch" "$o"; has "4 x Orion, evaluator Vega, no hint -> Run 4 Agents (Cost: 64 tokens" "$o" "launch line"; has STARTED "$o" "runs appeared"; is "$(get 'runs.runs.length')" 4 "four runs"
fresh '{"freshChecks":true,"customRows":2}'; o=$($WEB web click rollouts $ID $RO --count 1 2>&1); rc_is $? 0 "a second row is removed first" "$o"; has "mix-remove" "$(clicks)" "the extra row was removed"; is "$(get 'runs.runs.length')" 1 "one run"
fresh '{"freshChecks":true,"dialogCost":70}'; o=$($WEB web click rollouts $ID $RO --count 4 2>&1); rc_is $? 1 "rollouts: a wrong cost cancels" "$o"; has 'exactly 64 tokens were expected' "$o" "names the price"; has "[]" "$(get runs.runs)" "nothing launched"
fresh '{"freshChecks":true,"lockedSolver":"Orion"}'; o=$($WEB web click rollouts $ID $RO --count 1 2>&1); rc_is $? 1 "rollouts: a locked solver cancels" "$o"; has "could not be selected" "$o" "says the solver is locked"
fresh '{"freshChecks":true,"countSticks":false}'; o=$($WEB web click rollouts $ID $RO --count 2 2>&1); rc_is $? 1 "rollouts: a count that did not take cancels" "$o"; has "[]" "$(get runs.runs)" "nothing launched with the wrong count"
fresh '{"freshChecks":true,"hasHint":true}'; o=$($WEB web click rollouts $ID --solver vega --evaluator vega --count 2 2>&1); rc_is $? 0 "rollouts: the hint box is cleared" "$o"; has "mix-hint" "$(clicks)" "the hint box was unticked"; is "$(get 'runs.runs[0].hinted')" false "the runs are unhinted"
has "(Cost: 40 tokens" "$o" "two Vega runs are expected at 40 tokens, the dialog's price (Vega 20 a run, live on 8 Dec 2026)"
fresh '{"freshChecks":true,"hasHint":true}'; o=$($WEB web click rollouts $ID --solver vega --evaluator vega --count 1 --hinted 2>&1); rc_is $? 0 "rollouts: a hinted run keeps the box ticked" "$o"; is "$(get 'runs.runs[0].hinted')" true "the run is hinted"
fresh '{"freshChecks":true}'; o=$($WEB web click rollouts $ID $RO --count 1 --hinted 2>&1); rc_is $? 1 "rollouts: --hinted with no hint box is refused" "$o"; has "no Include hint box" "$o" "says so"; has "[]" "$(get runs.runs)" "nothing launched unhinted by mistake"
fresh '{"freshChecks":true,"hasHint":true,"hintMissing":true}'; o=$($WEB web click rollouts $ID $RO --count 1 2>&1); rc_is $? 1 "rollouts: a problem with a hint but no box is refused" "$o"; has "cannot be guaranteed" "$o" "says so"
fresh '{"freshChecks":true,"hintUnknown":true}'; o=$($WEB web click rollouts $ID $RO --count 1 2>&1); rc_is $? 1 "rollouts: an unreadable hint box is refused" "$o"; has "[]" "$(get runs.runs)" "nothing launched"

# ---- 12. prechecks.mjs through the website client ------------------------------------------------------
fresh; o=$(node "$SCRIPTS/prechecks.mjs" balance $ID 2>&1); has "tokens 1000/1500" "$o" "prechecks.mjs balance reads through the page"
o=$(node "$SCRIPTS/prechecks.mjs" check-run $ID descriptionQuality 2>&1); rc_is $? 0 "prechecks.mjs check-run is the click" "$o"; has STARTED "$o" "check-run post-read"; has "triggered descriptionQuality" "$o" "check-run prints its line"
fresh_prechecks; o=$(node "$SCRIPTS/prechecks.mjs" run $ID 2>&1); rc_is $? 0 "prechecks.mjs run is the Re-run Checks click" "$o"; is "$(clicks)" "prechecks:Re-run Checks 0.50 dialog-button:Confirm" "prechecks.mjs run clicks"
fresh_prechecks; o=$(node "$SCRIPTS/prechecks.mjs" run $ID --legacy 2>&1); has "no button is mapped" "$o" "an unmapped backend call is refused"
fresh; o=$(OLYMPUS_WEB_DRY=1 node "$SCRIPTS/prechecks.mjs" check-run $ID descriptionQuality 2>&1); [ $? != 0 ] && ok || bad "a dry trigger must not exit 0" "$o"; has "DRY RUN" "$o" "says dry run"; hasnt "triggered descriptionQuality" "$o" "does not print triggered"; is "$(clicks)" "" "a dry trigger clicks nothing"

# ---- 13. olympus.sh: the passthrough, the dry button finder, the dry session, the source switch ----------
fresh; o=$(cd "$T/ws" && $OS platform problems mine --json 2>&1); has '"title": "Test draft"' "$o" "platform problems mine"
o=$(cd "$T/ws" && $OS webdry prechecks $ID 2>&1); rc_is $? 0 "webdry" "$o"; has "DRY RUN" "$o" "webdry says dry run"; is "$(clicks)" "" "webdry clicks nothing"
o=$(cd "$T/ws" && $OS web click prechecks $ID 2>&1); rc_is $? 1 "olympus.sh web click is not offered" "$o"; is "$(clicks)" "" "web click clicked nothing"
o=$(cd "$T/ws" && OLYMPUS_READONLY=1 $OS platform problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "a dry session refuses a platform write" "$o"; has "OLYMPUS_READONLY=1" "$o" "says why"
o=$(cd "$T/ws" && OLYMPUS_READONLY=1 $OS platform problems mine --json 2>&1); rc_is $? 0 "a dry session allows a platform read" "$o"
o=$(cd "$T/ws" && OLYMPUS_READONLY=1 $OS webdry rollouts $ID --solver orion --evaluator vega --count 1 2>&1); rc_is $? 1 "a dry session does not open the Run Rollouts dialog" "$o"; is "$(clicks)" "" "nothing clicked in a dry session"
o=$(cd "$T/ws" && $OS platform problems submit $ID 2>&1); rc_is $? 1 "platform problems submit refused" "$o"; has "never clicked" "$o" "submit message"
o=$(cd "$T/ws" && $OS source cli 2>&1 </dev/null); rc_is $? 0 "source cli needs no word (it is the default)" "$o"; has "source: cli" "$o" "back on the CLI"; [ ! -f "$T/home/use-website" ] && ok || bad "source cli removes the marker"
o=$(cd "$T/ws" && $OS source web 2>&1 </dev/null); rc_is $? 1 "source web needs the user's word" "$o"; has "the user's word" "$o" "says so"; [ ! -f "$T/home/use-website" ] && ok || bad "a refused switch writes no marker"
o=$(cd "$T/ws" && OLYMPUS_USER_WORD='web: use the browser instead please' $OS source web 2>&1 </dev/null); rc_is $? 0 "source web with the user's word" "$o"; has "source: web" "$o" "switched to the fallback"
has "source: web" "$(cd "$T/ws" && $OS source 2>&1)" "and it stays web"; has "use the browser instead please" "$(cat "$T/home/use-website")" "the marker records their words"

# ---- 14. create: the site's Create flow, fields read back ----------------------------------------------
B40=$(printf 'b%.0s' $(seq 40))
fresh; o=$($WEB problems create --json --title "My title" --repo https://github.com/a/b --commit $B40 --language go --category feature_request --difficulty hard --estimated-loc 300 2>&1); rc_is $? 0 "create" "$o"
has '"problemId": "kh7newdraft0000000000000000000000"' "$o" "create returns the new id"; has "difficulty: the page has no field" "$o" "difficulty is reported as not settable"; has "the first push must carry the Dockerfile" "$o" "the Dockerfile template is announced"
is "$(node -e 'const s=JSON.parse(require("fs").readFileSync(process.env.FAKE_SHIPD_STATE));console.log(s.log.filter(e=>e.goto&&/challenges\/new$/.test(e.goto)).length, s.view.title, s.view.latestVersion.language, s.view.latestVersion.category)')" "1 My title go feature_request" "create opened the new page once and the fields hold"
fresh; o=$($WEB problems create --json --title T --language cpp 2>&1); rc_is $? 0 "create: the cpp slug finds the C++ option" "$o"; is "$(get view.latestVersion.language)" '"cpp"' "language holds cpp"
fresh '{"noOption":"language"}'; o=$($WEB problems create --json --title T2 --repo https://github.com/a/b --commit $B40 --language cobol --category feature_request 2>&1); rc_is $? 3 "create exits 3 when a field did not hold" "$o"; has 'language: no option' "$o" "names the field"; has '"problemId"' "$o" "the id is still printed"; has "do not create another" "$o" "warns against a second draft"
fresh '{"throwOn":"setInput"}'; o=$($WEB problems create --json --title T4 2>&1); rc_is $? 3 "create: a failure after the draft exists still returns its id" "$o"; has '"problemId": "kh7newdraft0000000000000000000000"' "$o" "the id survives the failure"
fresh '{"createPaused":true}'; o=$(OLYMPUS_WEB_CREATE_WAIT_MS=1500 $WEB problems create --json --title T3 2>&1); rc_is $? 1 "create fails when the site opens no draft" "$o"; has "did not open a new draft" "$o" "says so"

# ---- 15. what the final verification found (2026-11-18): each one stays fixed ---------------------------------
# a snippet cut off by the runner after it clicked: the state is unknown, and it is never sent twice
fresh_prechecks '{"cutAfterClicks":2}'; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "a snippet cut off after Confirm" "$o"; has "UNKNOWN" "$o" "is an unknown state"; has "Do NOT click again" "$o" "and says not to click again"; is "$(clicks)" "prechecks:Re-run Checks 0.50 dialog-button:Confirm" "and was sent once"
fresh_prechecks '{"cutOn":"mark"}'; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "a snippet cut off before any click" "$o"; has "Nothing was clicked" "$o" "says nothing was clicked"; hasnt "UNKNOWN" "$o" "and does not cry unknown"; is "$(clicks)" "" "really nothing clicked"
fresh '{"cutAfterClicks":2}'; o=$(node "$SCRIPTS/prechecks.mjs" check-run $ID descriptionQuality 2>&1); [ $? != 0 ] && ok || bad "prechecks.mjs must not exit 0 after a cut-off" "$o"; hasnt "refused" "$o" "prechecks.mjs does not call it a refusal"; has "Do NOT click again" "$o" "prechecks.mjs passes the warning on"
# run-phase stops at an unknown outcome instead of printing "nothing fired" and clicking the next row
fresh '{"noStart":true}'; missing_step_one; o=$(cd "$T/ws" && $OS run-phase $ID 1 2>&1); [ $? != 0 ] && ok || bad "run-phase must not exit 0 after an unverified click" "$o"; has "run-phase STOPPED" "$o" "run-phase says it stopped"; hasnt "nothing fired" "$o" "and does not say nothing fired"
is "$(node -e 'const s=JSON.parse(require("fs").readFileSync(process.env.FAKE_SHIPD_STATE));console.log(s.log.filter(e=>e.click&&e.click==="check").length)')" 1 "run-phase clicked one row, not the next ones"
# nothing is fired from a board that was not read
fresh '{"freshChecks":true,"throwOn":"runsView"}'; o=$(cd "$T/ws" && $OS rollouts-run $ID --force 2>&1); rc_is $? 1 "rollouts-run with an unreadable board" "$o"; has "could not be read" "$o" "says the board was not read"; is "$(clicks)" "" "and fires nothing"
fresh '{"throwOn":"runsView"}'; o=$(cd "$T/ws" && $OS gate $ID 2>&1); rc_is $? 1 "gate with an unreadable board" "$o"; has "could not be read" "$o" "gate says so"
# a dry run that does not exist is refused, wherever it is asked for
fresh; (cat "$D/test.patch"; echo "+ z") > "$D/.t" && mv "$D/.t" "$D/test.patch"
o=$($WEB problems edit $ID --test-patch=$D/test.patch --dry-run 2>&1); rc_is $? 1 "problems edit --dry-run is refused" "$o"; is "$(get 'log.length')" 0 "and touches nothing"
o=$(OLYMPUS_WEB_DRY=1 $WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "problems edit under OLYMPUS_WEB_DRY is refused" "$o"; is "$(get 'log.length')" 0 "and touches nothing either"
o=$($WEB problems create --dry-run --title T 2>&1); rc_is $? 1 "problems create --dry-run is refused" "$o"; is "$(gotos)" 0 "and opens nothing (opening the page is the create)"
for c in "run-one $ID descriptionQuality --dry-run" "run-one $ID descriptionQuality --dryrun" "run-phase $ID 1 --dry-run" "scopegate-run $ID --force --early --dry-run" "build-run $ID --force --dry-run" "rollouts-run $ID --dry-run" "trialqa-run $ID -n"; do
  fresh; o=$(cd "$T/ws" && $OS $c 2>&1); rc_is $? 1 "olympus.sh $c is refused" "$o"; is "$(clicks)" "" "olympus.sh $c clicks nothing"
done
fresh; o=$(node "$SCRIPTS/prechecks.mjs" check-run $ID descriptionQuality --dryrun 2>&1); rc_is $? 1 "prechecks.mjs refuses a mistyped option" "$o"; is "$(clicks)" "" "and clicks nothing"
o=$(node "$SCRIPTS/prechecks.mjs" scopegate-run $ID --dry-run 2>&1); rc_is $? 1 "prechecks.mjs scopegate-run has no dry run" "$o"; is "$(clicks)" "" "and clicks nothing"
# the first real click the user is told to make, through the driver itself
fresh_prechecks; o=$(cd "$T/ws" && $OS prechecks-run $ID --force 2>&1); rc_is $? 0 "olympus.sh prechecks-run --force" "$o"; has "STARTED" "$o" "prechecks-run reports the start"; is "$(clicks)" "prechecks:Re-run Checks 0.50 dialog-button:Confirm" "prechecks-run clicks the button and Confirm"
fresh_prechecks; o=$(cd "$T/ws" && $OS prechecks-run $ID --force --dry-run 2>&1); rc_is $? 0 "olympus.sh prechecks-run --dry-run prints the payload" "$o"; is "$(clicks)" "" "and clicks nothing"
fresh_prechecks; o=$(cd "$T/ws" && $OS prechecks-run $ID 2>&1); rc_is $? 1 "prechecks-run without --force asks first" "$o"; is "$(clicks)" "" "and clicks nothing"
# platform is not a way round the gates
fresh_prechecks; o=$(cd "$T/ws" && $OS platform web click prechecks $ID 2>&1); rc_is $? 1 "platform does not forward a click" "$o"; is "$(clicks)" "" "nothing clicked through platform"
o=$(cd "$T/ws" && OLYMPUS_READONLY=1 $OS webdry --solver orion rollouts $ID --evaluator vega --count 1 2>&1); rc_is $? 1 "a dry session refuses webdry rollouts wherever the word sits" "$o"; is "$(clicks)" "" "nothing clicked"
# the dd collector reads the platform with the olympus CLI: it is not started on the website path
printf '#!/bin/sh\necho "$@" >> "%s/collector.log"\n' "$T" > "$T/bin/collector.sh"; chmod +x "$T/bin/collector.sh"
fresh; : > "$T/collector.log"; o=$(cd "$T/ws" && OLYMPUS_COLLECT=1 OLYMPUS_COLLECTOR="$T/bin/collector.sh" $OS confirm $ID 2>&1); rc_is $? 0 "confirm on the website path" "$o"; hasnt "start" "$(cat "$T/collector.log")" "the collector's watcher is not started on the website path"; has "ingest" "$(cat "$T/collector.log")" "local ingest still happens"
# STARTED only for this click's own start
fresh '{"trialqaButton":"Finish no charge","fp":{"state":"passed_with_warnings","tokenCost":0},"noStart":true,"fpDrift":"stale"}'; o=$($WEB web click trialqa $ID 2>&1); rc_is $? 1 "a Trial QA record that only went stale is not a start" "$o"; hasnt STARTED "$o" "no STARTED for a stale record"
fresh '{"freshChecks":true,"noStart":true,"strayRun":{"taskAgentType":"gemini_cli"}}'; o=$($WEB web click rollouts $ID --solver orion --evaluator vega --count 1 2>&1); rc_is $? 1 "another solver's new run is not this launch" "$o"; hasnt STARTED "$o" "no STARTED for a stray run"
fresh '{"freshChecks":true,"noStart":true,"strayRun":{"taskAgentType":"codex_cli","reEvalRound":1}}'; o=$($WEB web click rollouts $ID --solver orion --evaluator vega --count 1 2>&1); rc_is $? 1 "a re-eval record is not this launch" "$o"; hasnt STARTED "$o" "no STARTED for a re-eval record"
fresh '{"freshChecks":true,"runs":[{"id":"old1","status":"running","taskAgentType":"claude_code"}]}'; o=$($WEB web click rollouts $ID --solver orion --evaluator vega --count 2 2>&1); rc_is $? 0 "a launch beside a batch in flight is the driver's call, not refused here" "$o"; has STARTED "$o" "and its own runs are what count"
# one command at a time on the page; one trigger or push at a time on a problem
fresh_prechecks; mkdir -p "$T/home/$ID/busy.lock"; echo "$$ now" > "$T/home/$ID/busy.lock/owner"; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 1 "a trigger while another holds the problem" "$o"; has "another trigger or push" "$o" "says so"; is "$(clicks)" "" "and clicks nothing"
o=$($WEB problems edit $ID --test-patch=$D/test.patch 2>&1); rc_is $? 1 "a push while another holds the problem" "$o"
echo "999999 then" > "$T/home/$ID/busy.lock/owner"; o=$($WEB web click prechecks $ID 2>&1); rc_is $? 0 "a lock whose owner is gone is cleared" "$o"; [ ! -d "$T/home/$ID/busy.lock" ] && ok || bad "the problem lock was left behind"
fresh; mkdir -p "$T/home/page.lock"; echo "$$ now" > "$T/home/page.lock/owner"; o=$($WEB checks view $ID --json 2>&1); rc_is $? 1 "a read while another command holds the page" "$o"; has "the browser page is held" "$o" "says so"; rm -rf "$T/home/page.lock"
# create: the new draft's id survives a cut-off
fresh '{"cutOn":"setInput"}'; o=$($WEB problems create --json --title T5 2>&1); rc_is $? 3 "create cut off after the draft exists" "$o"; has '"problemId": "kh7newdraft0000000000000000000000"' "$o" "still prints its id"; has "do not create another" "$o" "and warns against a second draft"

# ---- 16. the locators on a DOM -------------------------------------------------------------------------
o=$(node "$HERE/dom.mjs" 2>&1); rc_is $? 0 "dom.mjs (the locators of web-inpage.js on a small DOM)" "$o"; echo "$o" | tail -1

echo "web.sh: $pass passed, $failn failed"
[ "$failn" = 0 ]
