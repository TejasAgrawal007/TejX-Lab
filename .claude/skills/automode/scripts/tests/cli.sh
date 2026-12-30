#!/usr/bin/env bash
# cli.sh - the shipd CLI data source, THE DEFAULT since 2026-11-21 (shipd-cli.mjs, the _cli wrapper of
# olympus.sh, the CLI client of prechecks.mjs) walked end to end against fake-cli.mjs. No network, no
# real CLI, no token, no real problem: SHIPD_CLI, SHIPD_HOME, OLYMPUS_WEB_HOME, HOME and TMPDIR all
# point into one temporary directory, and the board is the synthetic one fake-cli.mjs seeds. Every
# scenario runs WITHOUT the `use-website` marker (tests/web.sh covers the browser fallback).
#
# What it holds the drivers to:
#   reads     the old CLI's JSON shapes out of the new CLI's --json; a failed read stops the command
#   push      `shipd problems push`, then a pull, all four fields compared by sha256; the stamp
#   triggers  one CLI command each, with its evidence lines (balance before, the command, balance after)
#   never     submit without the user's own word, a new version, a backend write, run-all, a preset
#   direct    the balance, the re-eval offer, the prices, a check's logs: the stub `convex` package,
#             with the token of SHIPD_HOME/credentials.json and only to https://<name>.convex.cloud|site
#   reviews   what the two reviews of 2026-11-21 changed and the lines above did not yet hold (15a, 15b): an
#             outcome that is not known is never called "not started", an argument nobody defined never
#             spends, a read that failed stops, a submit being verified is not a submit
# A check that fails names a defect in the scripts under test, not in this file: none is bent to pass.
#
# The sections run in six lanes at once, each in a world of its own (its problem id, the fake's
# state, both homes, the workspace), so the whole file takes about a minute instead of three.
#   CLI_SH_SERIAL=1   one lane after another (to read a failure in order)
#   CLI_SH_TIMES=1    print the seconds each section took
set -u
HERE="$(cd "$(dirname "$0")" && pwd -P)"; SCRIPTS="$(dirname "$HERE")"; FAKE="$HERE/fake-cli.mjs"
T="$(mktemp -d "${TMPDIR:-/tmp}/olympus-cli-test.XXXXXX")"; T="$(cd "$T" && pwd -P)"
IDTAIL="$(printf '%025d' "$$")"             # the problem ids of this run alone: olympus.sh keeps /tmp/olympus-*-<ID>* files
trap 'rm -rf "$T"; rm -rf /tmp/olympus-*-kh7cli?"$IDTAIL"* 2>/dev/null' EXIT
mkdir -p "$T/bin-helper" "$T/tools"
export SHIPD_CLI="$T/npm/bin/shipd"
export OLYMPUS_COLLECT=0 NO_COLOR=1 OLYMPUS_SNAP_RETRY_S=0 OLYMPUS_NO_UPSTREAM_NOTICE=1 OLYMPUS_NO_SELFSYNC=1
# never used: each world's config file names the deployment. If a script ever asked the quest for it, the request would die on a closed local port
export SHIPD_OLYMPUS_URL="http://127.0.0.1:9/quests/olympus"
unset OLYMPUS_SOURCE OLYMPUS_WEB_DRY OLYMPUS_READONLY OLYMPUS_COLLECTOR OLYMPUS_COLLECT_WATCH OLYMPUS_USER_WORD OLYMPUS_SUBMIT_OK
unset NODE_ENV SHIPD_OLYMPUS_CONVEX_URL OLYMPUS_URL OLYMPUS_ID OLYMPUS_WS OLYMPUS_RUNS_FILE OLYMPUS_EVAL OLYMPUS_FIRST
unset OLYMPUS_TOKEN OLYMPUS_CONVEX_URL OLYMPUS_CLI_DIR OLYMPUS_HUMAN_REVIEW OLYMPUS_SCOPEGATE_EARLY OLYMPUS_WAIT_S OLYMPUS_POLL_S CLAUDE_PROJECT_DIR
printf '#!/bin/sh\necho "usage: shipd start | js"\nexit 1\n' > "$T/bin-helper/shipd"; chmod +x "$T/bin-helper/shipd"   # a `shipd` that is not the CLI
ln -s "$(command -v node)" "$T/tools/node"; ln -s "$(command -v jq)" "$T/tools/jq"                                    # a PATH with node and jq and no shipd on it
node "$FAKE" __install "$T/npm" > /dev/null || { echo "cli.sh: the fake CLI could not be installed"; exit 99; }

pass=0; failn=0
ok()  { pass=$((pass+1)); }
bad() { failn=$((failn+1)); echo "FAIL: $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -12 | cut -c1-400 | sed 's/^/      /'; }
has() { case "$2" in *"$1"*) ok ;; *) bad "$3 (wanted: $1)" "$2" ;; esac; }
hasnt() { case "$2" in *"$1"*) bad "$3 (not wanted: $1)" "$2" ;; *) ok ;; esac; }
rc_is() { [ "$1" = "$2" ] && ok || bad "$3 (exit $1, wanted $2)" "${4:-}"; }
nonzero() { [ "$1" != 0 ] && ok || bad "$2 (exit 0, wanted a failure)" "${3:-}"; }
is() { [ "$1" = "$2" ] && ok || bad "$3 (got: $1, wanted: $2)"; }
j() { printf '%s' "$o" | jq -c "$1" 2>/dev/null; }                                  # a jq read of the last output
# the drivers, always from the workspace, never with a terminal on stdin
os()  { (cd "$L/ws" && bash "$SCRIPTS/olympus.sh" "$@" 2>&1 </dev/null); }
pc()  { (cd "$L/ws" && node "$SCRIPTS/prechecks.mjs" "$@" 2>&1 </dev/null); }
cli() { (cd "$L/ws" && node "$SCRIPTS/shipd-cli.mjs" "$@" 2>&1 </dev/null); }
direct() { FAKE_CLI_TRACE= "$SHIPD_CLI" "$@"; }                                     # this file calling the fake itself: kept out of the trace
# what the fake received in this scenario: every CLI invocation; the ones that write or spend; the calls to the quest
calls() { jq -r '.log[] | select(.argv) | .argv | join(" ")' "$FAKE_CLI_STATE"; }
WRITES='^(problems (push|create|submit)|checks run-|image (build|cancel)|runs (start|cancel)|login|logout|update|quest (mutation|action reEvalRuns))'
spent() { jq -r '.log[] | if .argv then (.argv | join(" ")) else "quest \(.convex) \(.fn)" end' "$FAKE_CLI_STATE" | grep -E "$WRITES"; }
quest() { jq -r '.log[] | select(.convex) | "\(.convex) \(.fn)"' "$FAKE_CLI_STATE"; }
get() { jq -c --arg id "$ID" "$1" "$FAKE_CLI_STATE"; }                              # a read of the fake's state; $id is the problem
stamp() { jq -c '[.ok, (.bad | join("; "))]' "$L/home/$ID/roundtrip.json" 2>/dev/null; }   # the round-trip stamp: [ok, what is bad]
pending() { jq -r '.pending' "$L/home/$ID/prechecks-fired.json" 2>/dev/null || echo none; }   # this machine's precheck mark: true = fired and never answered, false = answered, none = no mark
tweak() { ID="$ID" node -e 'const fs=require("fs"),f=process.env.FAKE_CLI_STATE,s=JSON.parse(fs.readFileSync(f,"utf8")),P=s.problems[process.env.ID];eval(process.argv[1]);fs.writeFileSync(f,JSON.stringify(s))' "$1"; }
# Exercise the transport on a genuinely missing verifier; other policy cases seed their own board.
fresh_transport() {
  fresh "$@"
  tweak 'delete P.dynamicChecks.verifyTests; P.dynamicChecks.descriptionQuality.output.verdict="PASS"'
}
more() { echo "+ ${2:-one more line}" >> "$D/$1"; }
creds() { printf '{"token":"test-token","expiresAt":"2026-12-01T00:00:00.000Z"}\n' > "$L/shipd/credentials.json"; printf '{"convexUrl":"%s"}\n' "${1:-https://fake-deploy-1.convex.cloud}" > "$L/shipd/config-olympus.json"; }
fresh() {  # fresh [scenario-json]: a new board (fake-cli.mjs lists the switches), matching local files, no stamp, no ledger
  node "$FAKE" __seed "${1:-}" "$ID" "$D" || { echo "cli.sh: the fake could not seed a board"; exit 99; }
  rm -rf "$L/home" "$L/ws/fp"; rm -f "$L/ws/handoff.md"; mkdir -p "$L/home"
}
# client '<js with c, api, ID, V>': one call through prechecks.mjs's CLI client -> "OK <json>" | "ERR <message>" (exit 1)
client() {
  MOD="$SCRIPTS/shipd-cli.mjs" node --input-type=module -e '
    import { pathToFileURL } from "node:url";
    const { cliClient } = await import(pathToFileURL(process.env.MOD).href);
    const { c, api } = cliClient(), ID = process.argv[1];
    try {
      const p = await c.query(api.problems.getWithLatestVersion, { problemId: ID }), V = p.latestVersion._id;
      const r = await eval("(async () => (" + process.argv[2] + "))()");
      console.log("OK " + JSON.stringify(r));
    } catch (e) { console.log("ERR " + String(e && e.message).split("\n")[0]); process.exit(1); }' "$ID" "$1" 2>&1
}
world() {  # world <lane>: this lane's own problem id, fake state, homes and workspace; nothing real is reachable from it
  L="$T/lane$1"; ID="kh7cli$1$IDTAIL"; D="$L/ws/deliverables"
  mkdir -p "$L/bin" "$L/home" "$L/shipd" "$L/userhome" "$L/tmp" "$D"
  export FAKE_CLI_STATE="$L/state.json" FAKE_CLI_TRACE="$L/trace.jsonl"
  export SHIPD_HOME="$L/shipd" OLYMPUS_WEB_HOME="$L/home" HOME="$L/userhome" TMPDIR="$L/tmp"
  # two programs that must never run here: the browser helper (the website path) and the old `olympus` CLI.
  # Each stand-in writes a line when it is called; the last section reads both files.
  printf '#!/bin/sh\necho "$*" >> "%s/helper.calls"\necho "NOT SIGNED IN"\nexit 1\n' "$L" > "$L/bin/helper"
  printf '#!/bin/sh\necho "$*" >> "%s/olympus.calls"\nexit 1\n' "$L" > "$L/bin/olympus"
  chmod +x "$L/bin/helper" "$L/bin/olympus"
  export SHIPD_BIN="$L/bin/helper" OLYMPUS_BIN="$L/bin/olympus" PATH="$L/bin:$PATH"
  creds
  ALL4="--description-file=$D/Description.md --test-patch=$D/test.patch --solution-patch=$D/solution.patch --verify-dockerfile=$D/Dockerfile"
  PUSHED="problems push $ID --description-file $D/Description.md --test-patch-file $D/test.patch --solution-patch-file $D/solution.patch --json"
  pass=0; failn=0
}
GREEN='"green":true'
PWW='"trialQa":{"state":"passed_with_warnings","canRun":true,"hasEligibleRuns":true,"hasMinimumRunCohort":true,"tokenCost":0,"workingRunCount":8}'
RUNS='[{"id":"rd7runaaa0001","codename":"Orion","verdict":"PASS_LEGITIMATE","seq":300000,"label":"Orion #1","artifacts":{"solutionPatch":"diff --git a b\n","trajectory":"{\"steps\":[1]}\n"}},{"id":"rd7runaab0002","codename":"Vega","verdict":"FAIL_MISSED_REQUIREMENT","seq":200000,"label":"Vega #1","artifacts":{"testLog":"new_tests_passed=False (3/5)\n"}}]'

# ---- 0. the stand-in: what the rest relies on ---------------------------------------------------------
s_standin() {
  fresh
  is "$(direct version 2>&1)" "0.4.0" "the fake CLI answers version"
  is "$(MOD="$SCRIPTS/shipd-web.mjs" node --input-type=module -e 'import { pathToFileURL } from "node:url"; const m = await import(pathToFileURL(process.env.MOD).href); console.log(m.isOfficialCli(process.argv[1]), m.isOfficialCli(process.argv[2]))' "$SHIPD_CLI" "$T/bin-helper/shipd" 2>&1)" "true false" "the fake is installed where the adapter looks for the real CLI, and another shipd is not taken for it"
  direct checks view "$ID" --json > /dev/null 2>&1; rc_is $? 0 "the fake: a read exits 0"
  direct checks view "$ID" --jsno > /dev/null 2>&1; rc_is $? 2 "the fake: an option the real command does not have exits 2"
  fresh '{"refuse":{"prechecks":"no"}}'; direct checks run-prechecks "$ID" --json > /dev/null 2>&1; rc_is $? 1 "the fake: a refusal by the quest exits 1"
  fresh '{"signedOut":true}'; o=$(direct problems list --json 2>&1); rc_is $? 2 "the fake: signed out exits 2" "$o"; has "Run: shipd login" "$o" "the fake: with the CLI's sign-in message"
  is "$(calls | wc -l | tr -d ' ')" 1 "the fake logs every invocation in its state"
}

# ---- 1. the source rule: the shipd CLI, unless the user said to use the website --------------------------
s_source() {
  fresh
  is "$(node "$SCRIPTS/shipd-web.mjs" source 2>&1)" cli "with no marker the source is the CLI"
  is "$(OLYMPUS_SOURCE=web node "$SCRIPTS/shipd-web.mjs" source 2>&1)" cli "an environment variable alone does not switch to the website"
  o=$(os source); rc_is $? 0 "olympus.sh source" "$o"
  has "source: cli" "$o" "olympus.sh source names the CLI"; has "Logged in as Test Author (@testauthor)" "$o" "the sign-in line: who"
  has "author edition" "$o" "the sign-in line: the edition"; has "token until 2026-12-01" "$o" "the sign-in line: the expiry"; has "shipd CLI 0.4.0" "$o" "the sign-in line: the CLI's version"
  is "$(calls | sort | tr '\n' ' ')" "version whoami --json " "the sign-in line costs whoami and version, nothing else"
  o=$(os auth); rc_is $? 0 "olympus.sh auth" "$o"; has "Logged in as Test Author" "$o" "olympus.sh auth prints the sign-in line"
  # signed out: an error to tell the user about, never a reason to switch
  fresh '{"signedOut":true}'
  o=$(cli auth status); rc_is $? 1 "auth status fails when the CLI is signed out" "$o"
  has "NOT signed in to the shipd CLI" "$o" "auth status says not signed in"; has '`shipd login` is the user'"'"'s to run' "$o" "and that the login is the user's to run"
  hasnt "): }" "$o" "the reason printed for a signed-out CLI is words, not the last brace of whoami's JSON"
  o=$(os auth); rc_is $? 1 "olympus.sh auth fails when signed out" "$o"; has "shipd login" "$o" "olympus.sh auth names the login"
  o=$(os source); has "source: cli" "$o" "signed out, the source is still the CLI"; has "NOT signed in" "$o" "and the sign-in line says so"
  o=$(cli checks view "$ID" --json); rc_is $? 1 "a read fails when signed out" "$o"; has "not signed in" "$o" "the read says why"; has '`shipd login` is the user'"'"'s to run' "$o" "the read names the login as the user's"
  hasnt '"prechecks"' "$o" "no board is printed by a signed-out read"
  o=$(pc check-run "$ID" descriptionQuality); rc_is $? 1 "a trigger fails when signed out" "$o"; has "shipd login" "$o" "and names the login"
  more test.patch; o=$(cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "a push fails when signed out" "$o"; has "shipd login" "$o" "and names the login"; [ ! -f "$L/home/$ID/roundtrip.json" ] && ok || bad "a push that could not start writes no stamp"
  [ ! -f "$L/home/use-website" ] && ok || bad "a signed-out CLI must not switch the source to the website"
  is "$(spent)" "" "nothing was written or fired while signed out"
  # not installed: says how to install it, fails, and does not fall back to the website
  fresh
  if [ -e /usr/local/bin/shipd ] || [ -e /opt/homebrew/bin/shipd ]; then
    echo "cli.sh: a shipd exists at /usr/local/bin or /opt/homebrew/bin, where the adapter also looks: the not-installed checks are skipped (they would find it, and no real CLI is run here)"
  else
    NOCLI=(env SHIPD_CLI="$L/bin/none" PATH="$T/tools:/usr/bin:/bin" HOME="$L/nohome")
    o=$(cd "$L/ws" && "${NOCLI[@]}" bash "$SCRIPTS/olympus.sh" status "$ID" 2>&1 </dev/null); nonzero $? "with no CLI installed a read fails" "$o"
    has "npm install -g @shipd-ai/cli" "$o" "a missing CLI says how to install it"; hasnt "STATUS  " "$o" "no empty board after a missing CLI"
    o=$(cd "$L/ws" && "${NOCLI[@]}" bash "$SCRIPTS/olympus.sh" platform checks view "$ID" --json 2>&1 </dev/null); rc_is $? 1 "the passthrough fails the same way" "$o"; has "shipd login" "$o" "and says the login is the user's"
    o=$(cd "$L/ws" && "${NOCLI[@]}" node "$SCRIPTS/prechecks.mjs" balance "$ID" 2>&1 </dev/null); rc_is $? 1 "prechecks.mjs fails with no CLI" "$o"; has "npm install -g @shipd-ai/cli" "$o" "prechecks.mjs says how to install it"
    o=$(cd "$L/ws" && "${NOCLI[@]}" bash "$SCRIPTS/olympus.sh" source 2>&1 </dev/null); has "source: cli" "$o" "a missing CLI leaves the source on the CLI"; has "npm install -g @shipd-ai/cli" "$o" "olympus.sh source says how to install it"
    [ ! -f "$L/home/use-website" ] && ok || bad "a missing CLI must not write the website marker"
    is "$(calls)" "" "nothing reached any CLI while none was installed"
  fi
  # the browser is the user's decision, in their words; `source cli` comes back with no word
  o=$(os source web); rc_is $? 1 "source web needs the user's word" "$o"; has "the user's word" "$o" "says so"; [ ! -f "$L/home/use-website" ] && ok || bad "a refused switch writes no marker"
  o=$(OLYMPUS_USER_WORD='web: use the browser instead please' os source web); rc_is $? 0 "source web with the user's word" "$o"; has "source: web" "$o" "switched to the fallback"
  is "$(node "$SCRIPTS/shipd-web.mjs" source 2>&1)" web "the marker makes the source web"; has "use the browser instead please" "$(cat "$L/home/use-website" 2>/dev/null)" "the marker records their words"
  o=$(os source cli); rc_is $? 0 "source cli needs no word" "$o"; has "source: cli" "$o" "back on the CLI"; [ ! -f "$L/home/use-website" ] && ok || bad "source cli removes the marker"
  # two programs are called shipd: the CLI finder passes over one that is not the CLI
  is "$(SHIPD_CLI= PATH="$T/bin-helper:$T/npm/bin:$T/tools:/usr/bin:/bin" MOD="$SCRIPTS/shipd-cli.mjs" node --input-type=module -e 'import { pathToFileURL } from "node:url"; const m = await import(pathToFileURL(process.env.MOD).href); console.log(m.cliBin())' finder 2>&1)" "$T/npm/bin/shipd" "the CLI finder passes over a shipd on PATH that is not the CLI"
}

# ---- 2. reads: the old CLI's JSON shapes out of the new CLI's --json --------------------------------------
s_reads() {
  fresh
  o=$(cli checks view "$ID" --json); rc_is $? 0 "checks view" "$o"
  is "$(j '[has("prechecks"), has("dynamicChecks"), has("readiness"), has("scopeGateState"), has("imageStatus"), has("buildJob"), has("trialQa"), has("version")] | all')" true "checks view carries the keys the board readers parse"
  is "$(j '.prechecks | type')" '"array"' "prechecks is a list"
  is "$(j '[.prechecks[].stageId]')" '["github_setup","problem_and_tests","plagiarism_review","dockerfile","solution_patch"]' "the five stages, in the stage order"
  is "$(j '.prechecks[0] | [.stageName, .status, .stale, (.checks[0] | [.key, .name, .status])]')" '["GitHub Repository","pass",true,["github_setup_ready","GitHub Repository is in order","pass"]]' "a stage record: stageName, lower-case status, stale, check rows keyed key / name"
  is "$(j '[.prechecks[] | .status, .checks[].status] | all(. == ascii_downcase)')" true "every precheck status is lower-case"
  is "$(j '[.prechecks[] | has("_creationTime") and has("completedAt")] | all')" true "a finished stage carries _creationTime and completedAt"
  is "$(j '[.scopeGateState.latestVerdict, .scopeGateState.canRunDynamicChecks, .imageStatus.hasImage, .buildJob.status, .trialQa.state, .version]')" '["pass",true,true,"completed","not_run",0]' "the Scope Gate, the image, its build, Trial QA and the version come through"
  is "$(j '.dynamicChecks.descriptionQuality | [.status, .stale, .output.verdict]')" '["completed",true,"FAIL"]' "a quality check comes through as the quest gives it"
  is "$(j '[.readiness.canSubmit, (.readiness.criteria | map(.id) | index("prechecks") != null)]')" '[false,true]' "the readiness list comes through"
  is "$(calls | tr '\n' ' ')" "checks view $ID --json image status $ID --json " "checks view = shipd checks view + shipd image status"
  is "$(get '[.log[] | select(.argv) | .env | [.SHIPD_NO_UPDATE_CHECK, .NO_COLOR]] | unique')" '[["1","1"]]' "the CLI is always run with its update check off and without colour"
  tweak 'P.stages.dockerfile.status="PENDING"; P.stages.solution_patch.status="RUNNING"; P.stages.github_setup.status="WARNING"'
  o=$(cli checks view "$ID" --json)
  is "$(j '[.prechecks[] | select(.stageId == "dockerfile" or .stageId == "solution_patch") | [.status, has("completedAt")]]')" '[["pending",false],["running",false]]' "a stage still pending or running carries no completedAt"
  is "$(j '.prechecks[0] | [.status, has("completedAt")]')" '["warning",true]' "a warning stage is a finished one"
  fresh "{$GREEN,\"runs\":$RUNS}"
  o=$(cli runs view "$ID" --json); rc_is $? 0 "runs view" "$o"
  is "$(j '[has("runs"), has("criteria"), has("falsePositiveCheck"), has("version")] | all')" true "runs view = {runs, criteria, falsePositiveCheck, version}"
  is "$(j '[(.runs | length), .runs[0].taskAgentCodename, .runs[0].verdict, .falsePositiveCheck.state, .version]')" '[2,"Orion","PASS_LEGITIMATE","not_run",0]' "the runs and the Trial QA record come through"
  is "$(j '.criteria.olympusV2Pools.orion | [.working, .passes, .minPassSequenceLength]')" '[1,1,300000]' "criteria carries the server's pools"
  o=$(cli problems view "$ID" --json); rc_is $? 0 "problems view" "$o"
  is "$(j '[(.checks.stages | type), ([.checks.stages[].stageId] | length), (.runs.agentRuns | length), (.runs | has("criteria")), .latestVersion.isLocked, .title, .status]')" '["array",5,2,true,false,"CLI test draft","draft"]' "problems view: checks.stages is the stage list, runs.agentRuns the runs"
  is "$(j '[.checks.stages[0].status, (.checks | has("dynamicChecks") and has("readiness")), (.latestVersion.description | length > 200)]')" '["pass",true,true]' "problems view keeps the checks and the version content"
  o=$(cli problems mine --json); rc_is $? 0 "problems mine" "$o"; is "$(j 'map(.title)')" '["CLI test draft","An older draft"]' "problems mine lists the challenges, newest first"
  o=$(cli problems mine --json --status draft --limit 1); is "$(j 'map(._id)')" "[\"$ID\"]" "problems mine passes status and limit on"
  has "problems list --limit 1 --status draft --json" "$(calls)" "problems mine = shipd problems list"
  o=$(cli problems version list "$ID"); rc_is $? 0 "problems version list" "$o"; is "$(j 'map([.version, .isLocked])')" '[[0,false]]' "problems version list = shipd problems versions"
  o=$(cli problems download "$ID" --out "$L/dl" --force); rc_is $? 0 "problems download" "$o"
  cmp -s "$L/dl/task.md" "$D/Description.md" && cmp -s "$L/dl/Dockerfile" "$D/Dockerfile" && cmp -s "$L/dl/test.patch" "$D/test.patch" && cmp -s "$L/dl/solution.patch" "$D/solution.patch" && ok || bad "download writes task.md, Dockerfile, test.patch and solution.patch byte for byte" "$(ls -la "$L/dl" 2>&1)"
  is "$(jq -c '[.problemId, .title, .language, .githubCommitHash, .source]' "$L/dl/metadata.json" 2>/dev/null)" "[\"$ID\",\"CLI test draft\",\"go\",\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\",\"shipd-cli\"]" "download writes metadata.json"
  o=$(cli problems download "$ID" --out "$L/dl"); rc_is $? 1 "download into a directory that is not empty needs --force" "$o"; has "is not empty" "$o" "says so"
  is "$(spent)" "" "the reads write nothing and fire nothing"
  # a read never names anything but a problem id
  fresh; o=$(cli checks view new --json); rc_is $? 1 "an id that is not an id is refused" "$o"; has "is not a problem id" "$o" "says why"
  o=$(cli problems download "../$ID" --out "$L/dl2" --force); rc_is $? 1 "a path where the id belongs is refused" "$o"; has "is not a problem id" "$o" "says why"; is "$(calls)" "" "nothing reached the CLI for a bad id"
}

# ---- 3. the drivers: the same rows as ever, from the CLI's board ---------------------------------------------
s_drivers() {
  fresh
  o=$(os status "$ID"); rc_is $? 0 "olympus.sh status" "$o"
  has "STATUS     STEP  CHECK               VERDICT  STALE" "$o" "status prints its table"
  has "completed  1     verifyTests         PASS     STALE" "$o" "status: a stale pass"; has "completed  1     descriptionQuality  FAIL     STALE" "$o" "status: the failing row"; has "not_run    2     rewardHacking" "$o" "status: a key the board does not carry yet"
  o=$(os next "$ID"); rc_is $? 0 "olympus.sh next" "$o"
  has "RUN     1     descriptionQuality  stale" "$o" "next: the failing row fires first"; has "HOLD    1     verifyTests" "$o" "next: a stale pass waits behind it"; has "LOCKED  2     solutionQuality     verifySolution is not a fresh PASS" "$o" "next: step 2 is locked"
  o=$(os next "$ID" --final --tsv); rc_is $? 0 "read the QC watcher's plan" "$o"
  has $'RUN\t1\tdescriptionQuality\t' "$o" "the ordinary watcher can identify a runnable repair"
  has $'LOCKED\t2\tsolutionQuality\t' "$o" "the machine plan preserves the same platform prerequisite"
  o=$(os intake "$ID"); rc_is $? 0 "olympus.sh intake" "$o"
  has "[pass] github_setup" "$o" "intake: the precheck stages"; has "5 stage(s)" "$o" "intake: all five"; hasnt "1970" "$o" "intake: a run this machine did not fire has no made-up date"
  has "scope gate v0: verdict=pass fresh=false inFlight=false" "$o" "intake: the Scope Gate"; has "image v0: action=BUILT" "$o" "intake: the image"
  has "A neighbouring task touches the same package." "$o" "intake: the Scope Gate's finding"; hasnt '{"category"' "$o" "intake: a Scope Gate finding is printed as words, not as raw JSON"
  o=$(os readiness "$ID"); rc_is $? 0 "olympus.sh readiness" "$o"
  has "fail     prechecks" "$o" "readiness: the stale prechecks row"; has "Quality Checks 0/7" "$o" "readiness: the quality row"; has "canSubmit=false  cooldownAppliesToProblem=false  trialQa=not_run" "$o" "readiness: the summary line"
  o=$(os prechecks "$ID"); rc_is $? 0 "olympus.sh prechecks" "$o"
  has "pass    github_setup" "$o" "prechecks: a stage row"; has "stages seen: 5" "$o" "prechecks: five stages seen"; has "(all pass)" "$o" "prechecks: nothing failing"
  is "$(printf '%s\n' "$o" | awk '$1 == "pass" { print $3 }' | sort -u | tr '\n' ' ')" "? " "prechecks: the age of a run this machine did not fire reads ?"
  o=$(os criteria "$ID"); rc_is $? 0 "olympus.sh criteria" "$o"
  has "Orion 0/0 working | Vega 0/0 working" "$o" "criteria: the pools"; has "STATE: FIRST" "$o" "criteria: the plan state"; has "PLAN: 1 Orion -> evaluator orion, 16 tokens" "$o" "criteria: the probe"; has "Trial QA: state=not_run, price now 30" "$o" "criteria: Trial QA's record"
  o=$(os gate "$ID"); rc_is $? 1 "olympus.sh gate: NO-GO on a stale board" "$o"
  has "STATE: PRE-ROLLOUT (prechecks=fail" "$o" "gate: the rows that are not green"; has "ROLLOUTS: NO-GO" "$o" "gate: NO-GO"
  o=$(os sync "$ID"); rc_is $? 0 "olympus.sh sync" "$o"
  is "$(printf '%s\n' "$o" | grep -c ' yes$')" 4 "sync: the four files match"; hasnt "*** NO ***" "$o" "sync: no mismatch"
  o=$(os tokens "$ID"); rc_is $? 0 "olympus.sh tokens" "$o"
  has "tokens 1000/1500  (+20 at 2026-12-02T00:00:00Z; tier Test Tier)" "$o" "tokens: the balance"; has "prices (live): a run - Orion 16, Vega 20, Nova 8 (the 4 Orion the bar counts: 64, + 20 a Vega run, one at a time, only when Orion has no solve;" "$o" "tokens: the live prices (Vega 20 since 8 Dec 2026; 4 Orion counted since 9 Dec)"; has "spent since the ledger's first row: 0.00" "$o" "tokens: the ledger"
  o=$(os tick "$ID"); rc_is $? 0 "olympus.sh tick" "$o"
  has "STATE: prechecks=fail scopeGate=fail image=BUILT" "$o" "tick: the state line"; has "plan=FIRST (1 Orion, 16 tokens)" "$o" "tick: the plan"; has "NEXT: olympus.sh run-one $ID descriptionQuality" "$o" "tick targets the failure and holds stale prechecks"
  o=$(os confirm "$ID"); rc_is $? 0 "olympus.sh confirm" "$o"; is "$(j '[.title, .version, .locked, .repo, .language]')" '["CLI test draft",0,false,"https://github.com/fake-org/fake-notes","go"]' "confirm: title, version, lock, repo"
  o=$(os dupscan "$ID"); rc_is $? 0 "olympus.sh dupscan reads the duplicate verdict" "$o"; has "DUPSCAN: CLEAR" "$o" "dupscan: CLEAR"; has "its time is not known to the CLI" "$o" "dupscan: no made-up run time"
  o=$(os probe "$ID"); rc_is $? 0 "olympus.sh probe" "$o"; has "RUN     1     verifyTests         stale" "$o" "probe: a stale row may run"; has "LOCKED  2     rewardHacking" "$o" "probe: a locked row"
  o=$(os checklist "$ID"); rc_is $? 0 "olympus.sh checklist" "$o"; has "RERUN   descriptionQuality  completed  FAIL     stale" "$o" "checklist: the failing row"
  o=$(os trialqa "$ID"); rc_is $? 0 "olympus.sh trialqa" "$o"; has "trial qa v0: state=not_run (Not run) tokenCost=30" "$o" "trialqa: the record"
  o=$(os trialqa-verdict "$ID"); rc_is $? 3 "olympus.sh trialqa-verdict: not run yet" "$o"; has "TRIAL QA: NOT_RUN" "$o" "says so"
  # the waits return at once when nothing is in flight
  o=$(os scopegate-wait "$ID"); rc_is $? 0 "scopegate-wait with no run in flight" "$o"; has "NEXT: olympus.sh tick $ID" "$o" "names the next command"
  o=$(os build-wait "$ID"); rc_is $? 0 "build-wait on a built image" "$o"; has "action=BUILT" "$o" "reads BUILT"
  o=$(os trialqa-wait "$ID"); rc_is $? 0 "trialqa-wait with nothing running" "$o"; has "NEXT: olympus.sh trialqa-verdict $ID" "$o" "names the next command"
  is "$(spent)" "" "the read commands write nothing and fire nothing"
  # the green board: the gate opens; the block every turn ends with
  fresh "{$GREEN,\"runs\":$RUNS}"
  o=$(os gate "$ID"); rc_is $? 0 "gate: GO on a green board" "$o"; has "STATE: ROLLOUTS (ORION)" "$o" "gate: the plan state"; has "ROLLOUTS: GO - 3 Orion now, 48 tokens, evaluator orion" "$o" "gate: the batch it names"
  o=$(os green "$ID"); rc_is $? 0 "olympus.sh green" "$o"; has "Board is green" "$o" "green says so"
  o=$(os rollouts "$ID"); rc_is $? 0 "olympus.sh rollouts" "$o"; has "Orion 1/1 working" "$o" "rollouts: the local recount"; has "Orion #1  Orion->Orion" "$o" "rollouts: a run row"; has "pass    passSequenceLength" "$o" "rollouts: the bar"
  o=$(os report "$ID"); rc_is $? 0 "olympus.sh report" "$o"
  has "INTAKE  prechecks=pass scopeGate=pass image=BUILT" "$o" "report: intake"; has "CHECKS  pass=7 fail=0 stale=0" "$o" "report: the checks"; has "POOL    Orion 1/1 (shortest solve 300K)  Vega 0/1" "$o" "report: the pools"
  has "tokens 1000/1500" "$o" "report: the balance"; has "TRIALQA state=not_run price=30" "$o" "report: Trial QA"; has "NEXT    olympus.sh rollouts-run $ID" "$o" "report: the next command"
  has "fake-org/fake-notes@aaaaaaa" "$o" "report: the pinned commit beside the repository"
  is "$(spent)" "" "the gate and the report fire nothing"
  # one transient failure of the board read is retried, not fatal
  fresh '{"fail":{"checks view":{"exit":1,"message":"Server Error","times":1}}}'
  o=$(os status "$ID"); rc_is $? 0 "a board read that fails once is tried again" "$o"; has "checks view failed (try 1 of 3)" "$o" "the retry is said"; has "verifyTests" "$o" "and the board is printed"
}

# ---- 4. a failed board read stops the command: no empty table, nothing judged ----------------------------------
s_failed_read() {
  fresh '{"signedOut":true}'
  for c in status next readiness prechecks criteria gate sync tokens tick confirm probe checklist green rollouts dupscan; do
    o=$(os $c "$ID"); nonzero $? "olympus.sh $c fails when the board cannot be read" "$o"
    case "$o" in *"STATUS  "*|*"DO  "*|*"ACTION  "*|*"FILE  "*|*"STATE:"*|*"Board is green"*|*"DUPSCAN"*) bad "olympus.sh $c printed a table or a verdict from a board it could not read" "$o" ;; *) ok ;; esac
  done
  o=$(os intake "$ID"); nonzero $? "olympus.sh intake fails when the board cannot be read" "$o"; has "shipd login" "$o" "intake says why"
  for c in stale keys messages scores; do o=$(os $c "$ID"); nonzero $? "olympus.sh $c fails when the board cannot be read" "$o"; done
  o=$(os probe-one "$ID" verifyTests); nonzero $? "olympus.sh probe-one fails when the board cannot be read" "$o"; hasnt "PUSH" "$o" "probe-one gives no probe answer for a board it could not read"
  o=$(os report "$ID"); has "TRIALQA state=-" "$o" "report: a Trial QA record that could not be read prints -, not a state"
  is "$(spent)" "" "nothing was fired from a board that was not read"
  fresh '{"fail":{"checks view":{"exit":0,"stdout":""}}}'
  o=$(os status "$ID"); nonzero $? "a board read that comes back empty stops the command" "$o"; hasnt "STATUS  " "$o" "and prints no table"
  fresh "{$GREEN,\"fail\":{\"runs list\":{\"exit\":1,\"message\":\"Server Error\"}}}"
  o=$(os gate "$ID"); rc_is $? 1 "gate with unreadable runs" "$o"; has "could not be read" "$o" "gate says the board was not read"; hasnt "ROLLOUTS: GO" "$o" "and gives no GO"
  o=$(os rollouts-run "$ID" --ignore-fp); rc_is $? 1 "rollouts-run with unreadable runs" "$o"; has "could not be read" "$o" "says the board was not read"; is "$(spent)" "" "and fires nothing"
  fresh '{"balanceUnreadable":true}'; o=$(os tokens "$ID"); nonzero $? "tokens fails when the balance cannot be read" "$o"; hasnt "tokens -/-" "$o" "and prints no empty balance"
}

# ---- 5. the push: shipd problems push, then a pull, all four compared by sha256 --------------------------------
s_push() {
  fresh "{$GREEN}"; printf 'A new last line.\n' >> "$D/Description.md"; more test.patch
  o=$(cli problems edit "$ID" $ALL4); rc_is $? 0 "push round trip" "$o"
  is "$(calls | tr '\n' '|')" "problems pull $ID --json|$PUSHED|problems pull $ID --json|" "a push is a pull, shipd problems push with absolute paths, and a pull"
  has "Task Prompt     pushed" "$o" "the table: a pushed field"; has "Dockerfile      compared" "$o" "the table: the Dockerfile is compared, not pushed"; is "$(printf '%s\n' "$o" | grep -cE '(pushed|compared) .* yes$')" 4 "the table: four rows, all matching"
  has "all 4 fields byte-identical on the read-back (4 against local files, 0 unchanged" "$o" "all four verified against local files"
  is "$(stamp)" '[true,""]' "the stamp reads ok"
  is "$(get '.problems[$id].doc.latestVersion | [(.testPatch | endswith("+ one more line\n")), (.description | endswith("A new last line.\n"))]')" '[true,true]' "the quest holds the pushed bytes"
  o=$(cli checks view "$ID" --json); is "$(j '[.dynamicChecks.verifyTests.stale, .scopeGateState.fresh, .prechecks[0].stale, .imageStatus.stale]')" '[true,false,true,false]' "the push staled the checks, the Scope Gate and the prechecks, not the image"
  o=$(pc check-run "$ID" descriptionQuality --target); rc_is $? 0 "a targeted stale check after a verified push" "$o"; has "triggered descriptionQuality" "$o" "is fired"
  # a read-back that differs: STOP, the stamp says no, and every trigger on the problem is refused before the CLI
  fresh "{$GREEN,$PWW,\"pushAlter\":{\"field\":\"testPatch\",\"how\":\"dropFinalNewline\"}}"; more test.patch
  o=$(cli problems edit "$ID" $ALL4); rc_is $? 1 "a save that drops the final newline stops the push" "$o"
  has "STOP - the round trip is NOT byte-identical: Test Patch (pushed)" "$o" "names the field"; has "*** NO ***" "$o" "the table marks it"; is "$(stamp)" '[false,"Test Patch (pushed)"]' "the stamp reads not ok"
  tweak 'P.trialQa.state="passed_with_warnings"; s.log=[]'
  for c in "run $ID" "scopegate-run $ID" "build-run $ID --force" "check-run $ID verifyTests" "runs-run $ID --solver orion --evaluator orion --count 1" "trialqa-run $ID"; do
    o=$(pc $c); nonzero $? "prechecks.mjs ${c%% *} is refused after a push that did not verify" "$o"; has "did NOT round-trip" "$o" "prechecks.mjs ${c%% *} says why"; hasnt "triggered" "$o" "prechecks.mjs ${c%% *} does not say triggered"
  done
  o=$(os run-one "$ID" verifyTests --force); rc_is $? 1 "olympus.sh run-one --force is refused too" "$o"; has "did NOT round-trip" "$o" "and says why"
  is "$(spent)" "" "no trigger reached the CLI after the failed round trip"; is "$(quest)" "" "nor the quest: the stamp is read first"
  tweak 's.scenario={}'; o=$(cli problems edit "$ID" $ALL4); rc_is $? 0 "a push that verifies" "$o"; is "$(stamp)" '[true,""]' "writes the stamp ok again"
  tweak 'delete P.dynamicChecks.verifyTests; P.dynamicChecks.descriptionQuality.output.verdict="PASS"'
  o=$(pc check-run "$ID" verifyTests); rc_is $? 0 "and the triggers work again" "$o"; has "triggered verifyTests" "$o" "the check is fired"
  # a field that is only compared and differs: STOP before anything is sent
  fresh; printf 'FROM other\n' > "$D/Dockerfile"; more test.patch
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch" --verify-dockerfile="$D/Dockerfile"); rc_is $? 1 "an unpushed Dockerfile that differs stops before anything is sent" "$o"
  has "STOP - before anything was sent" "$o" "says nothing was sent"; has "it is not being pushed" "$o" "names the field"; is "$(calls)" "problems pull $ID --json" "the CLI was asked for the saved content and nothing else"
  is "$(jq -c '[.ok, (.bad[0] | startswith("Dockerfile (not pushed) differs"))]' "$L/home/$ID/roundtrip.json" 2>/dev/null)" '[false,true]' "the stamp reads not ok, and says which field"
  o=$(pc check-run "$ID" descriptionQuality); rc_is $? 1 "and nothing fires while the four do not match" "$o"; has "did NOT round-trip" "$o" "the trigger says why"; is "$(spent)" "" "no trigger reached the CLI"
  # the push command itself refused or failed: STOP, the table still says what the platform holds
  fresh '{"refuse":{"push":"The patch is over the size ceiling."}}'; more test.patch
  o=$(cli problems edit "$ID" $ALL4); rc_is $? 1 "a push the quest refuses" "$o"
  has "STOP - the push was refused or failed" "$o" "says the push failed"; has "The patch is over the size ceiling." "$o" "in the quest's own words"; has "Test Patch      pushed" "$o" "the table is still printed"; has "*** NO ***" "$o" "and shows the platform kept its copy"
  is "$(stamp)" '[false,"Test Patch (pushed)"]' "the stamp reads not ok"
  fresh '{"pushSavesThenFails":true}'; more test.patch
  o=$(cli problems edit "$ID" $ALL4); rc_is $? 1 "a push that saved and then failed is still a STOP" "$o"; has "STOP - the push was refused or failed" "$o" "says so"; is "$(printf '%s\n' "$o" | grep -cE '(pushed|compared) .* yes$')" 4 "though the table shows four matches"; is "$(stamp)" '[false,"the push command failed"]' "and the stamp says the command failed"
  fresh '{"fail":{"problems pull":{"exit":1,"message":"Server Error","after":1}}}'; more test.patch
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "a push whose read-back cannot be made" "$o"; is "$(stamp)" '[false,"a push started and has not been verified"]' "leaves the stamp at not verified"
  o=$(pc check-run "$ID" descriptionQuality); rc_is $? 1 "which blocks the triggers too" "$o"; has "did NOT round-trip" "$o" "with the stamp's reason"
  # what cannot come back byte-identical is refused before anything is sent
  fresh; : > "$D/test.patch"
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "an empty file is refused" "$o"; has "refused before anything was sent" "$o" "before anything is sent"; has "is empty" "$o" "says it is empty"
  printf 'ok \377\376 bytes\n' > "$D/solution.patch"
  o=$(cli problems edit "$ID" --solution-patch="$D/solution.patch"); rc_is $? 1 "a file that is not UTF-8 is refused" "$o"; has "is not valid UTF-8" "$o" "says why"
  printf 'diff --git a/x b/x\n+one\r\n' > "$D/solution.patch"
  o=$(cli problems edit "$ID" --solution-patch="$D/solution.patch"); rc_is $? 1 "a patch with a carriage return is refused" "$o"; has "contains 1 carriage return(s), which the grader drops" "$o" "says why"
  printf 'A line like `https://conda.example.com/ours::scipy` counts.\n' > "$D/url.md"
  o=$(cli problems edit "$ID" --description-file="$D/url.md"); rc_is $? 1 "a prompt with a URL is refused" "$o"; has "holds the URL https://conda.example.com/ours::scipy" "$o" "names it"
  o=$(cli problems edit "$ID" --test-patch="$D/nope.patch"); rc_is $? 1 "a file that does not exist is refused" "$o"; has "does not exist" "$o" "says so"
  o=$(cli problems edit "$ID" --dockerfile="$D/Dockerfile" --verify-dockerfile="$D/Dockerfile"); rc_is $? 1 "a field given to push and to verify is refused" "$o"; has "both to push and to verify" "$o" "says so"
  o=$(cli problems edit "$ID" --verify-dockerfile="$D/Dockerfile"); rc_is $? 1 "nothing to push is refused" "$o"; has "no fields to update" "$o" "says so"
  is "$(calls)" "" "none of these reached the CLI"; [ ! -f "$L/home/$ID/roundtrip.json" ] && ok || bad "a push refused before it started writes no stamp"
  fresh; more test.patch; o=$(cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 0 "a one-field push still reads all four back" "$o"; has "(1 against local files, 3 unchanged" "$o" "and says how many were compared with a file"
  is "$(spent)" "problems push $ID --test-patch-file $D/test.patch --json" "only the field given is sent"
  fresh '{"locked":true}'; more test.patch; o=$(cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "a push to a locked version is the quest's refusal" "$o"; has "This version is locked" "$o" "in its words"
}
s_push_driver() {  # through olympus.sh push (the gates it runs first are switched off with their own flags)
  fresh; more test.patch
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 0 "olympus.sh push" "$o"
  has "pushing through the shipd CLI" "$o" "push says which path"; has "all 4 fields byte-identical on the read-back (4 against local files" "$o" "push gives all four to the round trip"
  is "$(spent)" "$PUSHED" "olympus.sh push = one shipd problems push: three files, the Dockerfile only compared"
  has "draft-edit timestamp: moved at once" "$o" "the save is read off the problem"; has "remote description length: 310 chars" "$o" "the description is read back"; hasnt "uploaded a PATH" "$o" "and is not a path"
  is "$(cut -f6 "$L/ws/fp/push-log.tsv" 2>/dev/null)" first "the push ledger has its row"; is "$(stamp)" '[true,""]' "the stamp reads ok"
  fresh; printf 'FROM scratch\nWORKDIR /srv\n' > "$D/Dockerfile"
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "olympus.sh push with a changed Dockerfile it was not told to push" "$o"; has "STOP - before anything was sent" "$o" "stops before anything is sent"; is "$(spent)" "" "nothing was sent"
  o=$(os push "$ID" --no-shape --no-2x2 --with-dockerfile); rc_is $? 0 "olympus.sh push --with-dockerfile" "$o"
  is "$(spent)" "problems push $ID --description-file $D/Description.md --dockerfile-file $D/Dockerfile --test-patch-file $D/test.patch --solution-patch-file $D/solution.patch --json" "the Dockerfile is sent only when asked"
  o=$(cli checks view "$ID" --json); is "$(j '.imageStatus.stale')" true "and the image reads stale after it"
  fresh; more test.patch; o=$(os push "$ID" --no-shape); rc_is $? 1 "olympus.sh push without a 2x2 stamp" "$o"; has "no twobytwo stamp" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh '{"locked":true}'; more test.patch; o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "olympus.sh push to a locked version" "$o"; has "LOCKED" "$o" "says locked"; is "$(spent)" "" "nothing was sent"
  fresh "{$GREEN,\"trialQa\":{\"state\":\"passed\"}}"; more test.patch; o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "olympus.sh push over a passed Trial QA" "$o"; has "Trial QA reads 'passed'" "$o" "says why"
  o=$(os push "$ID" --no-shape --no-2x2 --unfreeze); rc_is $? 1 "--unfreeze alone is not the user's word" "$o"; has "the user's word" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh '{"checks":{"verifyTests":{"status":"running"}}}'; more test.patch
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "a push waits for a running check" "$o"; has "quality check(s) running: verifyTests" "$o" "names what runs"; is "$(spent)" "" "nothing was sent"
  o=$(os push "$ID" --no-shape --no-2x2 --now); rc_is $? 0 "--now is the user's word for a running check" "$o"; is "$(spent)" "$PUSHED" "and the push carries no stray option"
  fresh '{"fail":{"checks view":{"exit":1,"message":"Server Error"}}}'; more test.patch
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "olympus.sh push when the board cannot be read" "$o"; has "the board could not be read" "$o" "says so"; is "$(spent)" "" "nothing was sent"
}

# ---- 6. triggers: each one is one CLI command, with the evidence around it ----------------------------------------
s_triggers() {
  fresh_transport; o=$(pc run "$ID"); rc_is $? 0 "prechecks.mjs run" "$o"
  is "$(spent)" "checks run-prechecks $ID --json" "the prechecks = shipd checks run-prechecks, once"
  has "cli prechecks: pre-read  balance 1000  expected cost 0.5" "$o" "evidence: the balance before and the price"; has "\`shipd checks run-prechecks $ID\` -> the quest accepted it" "$o" "evidence: the command the CLI ran"
  has "cli prechecks: STARTED - post-read" "$o" "evidence: the post-read"; has "spent 0.5" "$o" "evidence: what was spent"; has "triggered all prechecks" "$o" "prechecks.mjs prints its line"
  is "$(quest | tr '\n' ' ')" "query contributorTokens:getBalance query contributorTokens:getBalance " "the balance is read before and after, and nothing else is asked of the quest"
  is "$(get '.balance.balance')" 999.5 "the quest charged the price once"
  o=$(pc wait "$ID" --since 1); rc_is $? 0 "the run this machine fired is the latest one" "$o"; has "new run: 5/5 stages complete" "$o" "prechecks-wait sees it at once"
  # ... and its age is known from then on (the time this machine fired it: home/<ID>/prechecks-fired.json)
  printf '{"at":%s}' "$(( ($(date +%s) - 90) * 1000 ))" > "$L/home/$ID/prechecks-fired.json"
  o=$(os prechecks "$ID"); is "$(printf '%s\n' "$o" | awk '$1 == "pass" { print $3 }' | sort -u | tr '\n' ' ')" "1m " "a run fired 90 s ago reads 1m old"
  # read in the very second it was fired (the stamp is in milliseconds, `date +%s` cuts to the second) the age is 0m, never negative
  printf '{"at":%s}' "$(( ($(date +%s) + 2) * 1000 ))" > "$L/home/$ID/prechecks-fired.json"
  o=$(os prechecks "$ID"); is "$(printf '%s\n' "$o" | awk '$1 == "pass" { print $3 }' | sort -u | tr '\n' ' ')" "0m " "a run read in the second it was fired is 0m old, not -1m"
  fresh_transport; o=$(pc run "$ID" --use-general-tokens); rc_is $? 0 "prechecks with general tokens" "$o"; is "$(spent)" "checks run-prechecks $ID --use-general-tokens --json" "--use-general-tokens passes through"; has "general tokens asked for" "$o" "the evidence says which balance was read"
  fresh_transport; o=$(os prechecks-run "$ID"); rc_is $? 1 "olympus.sh prechecks-run asks first" "$o"; has "Ask the user first" "$o" "says so"; is "$(spent)" "" "and fires nothing"
  o=$(os prechecks-run "$ID" --force --dry-run); rc_is $? 0 "prechecks-run --dry-run prints the payload" "$o"; has '"versionId"' "$o" "the payload"; is "$(spent)" "" "and fires nothing"
  o=$(os prechecks-run "$ID" --force); rc_is $? 0 "olympus.sh prechecks-run --force" "$o"; is "$(spent)" "checks run-prechecks $ID --json" "is the one command"; has "cli prechecks: STARTED" "$o" "with its evidence"
  fresh_transport; o=$(os dupscan "$ID" --force); rc_is $? 0 "olympus.sh dupscan --force" "$o"; is "$(spent)" "checks run-prechecks $ID --json" "fires one precheck run"; has "DUPSCAN: CLEAR" "$o" "and reads its verdict"; hasnt "its time is not known" "$o" "with the time of the run it fired"
  # the Scope Gate
  fresh "{$GREEN,\"scopeGate\":{\"fresh\":false,\"freshPass\":false}}"
  o=$(os scopegate-run "$ID"); rc_is $? 1 "scopegate-run asks first" "$o"; has "Ask the user first" "$o" "says so"; is "$(spent)" "" "and fires nothing"
  o=$(os scopegate-run "$ID" --force); rc_is $? 0 "olympus.sh scopegate-run --force" "$o"; is "$(spent)" "checks run-scope-gate $ID --json" "the Scope Gate = shipd checks run-scope-gate, once"
  has "cli scopegate: pre-read  balance 1000  expected cost 4" "$o" "evidence: the price"; has "spent 4" "$o" "evidence: the spend"; has "scope gate started" "$o" "prechecks.mjs prints its line"
  o=$(pc scopegate-run "$ID"); rc_is $? 1 "a Scope Gate in flight is not fired again" "$o"; has "already in flight" "$o" "says so"; is "$(spent | wc -l | tr -d ' ')" 1 "still one command"
  fresh "{$GREEN,\"scopeGate\":{\"fresh\":false,\"freshPass\":false}}"; o=$(pc scopegate-run "$ID" --use-general-tokens); is "$(spent)" "checks run-scope-gate $ID --use-general-tokens --json" "--use-general-tokens passes through to the Scope Gate"
  # the image
  fresh '{"image":{"hasImage":false},"build":null}'
  o=$(os build-run "$ID"); rc_is $? 1 "build-run asks first" "$o"; has "Ask the user first" "$o" "says so"; is "$(spent)" "" "and fires nothing"
  o=$(os build-run "$ID" --force); rc_is $? 0 "olympus.sh build-run --force" "$o"; is "$(spent)" "image build $ID --json" "the image = shipd image build, once"
  has "cli build: pre-read  balance 1000  expected cost 0.5" "$o" "evidence: the price"; has "build queued" "$o" "prechecks.mjs prints its line"
  o=$(os build-run "$ID" --force); rc_is $? 1 "a build in flight is not queued again" "$o"; has "already pending/running" "$o" "says so"; is "$(spent | wc -l | tr -d ' ')" 1 "still one command"
  fresh; o=$(os build-run "$ID" --force); rc_is $? 1 "an image that is built and current is not rebuilt" "$o"; has "built and fresh" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  # Direct callers share the same protection as the driver, even with its consent flag.
  fresh "{$GREEN}"
  for c in run scopegate-run build-run; do
    if [ "$c" = run ]; then o=$(pc run "$ID"); else o=$(pc "$c" "$ID" --force); fi
    [ $? -ne 0 ] && ok || bad "a fresh $c refused --force" "$o"
  done
  is "$(spent)" "" "no fresh precheck, Scope Gate or image incurred a charge"
  fresh_transport; tweak 'P.stages.dockerfile.status="FAIL"; P.stages.dockerfile.stale=false'
  o=$(pc run "$ID"); [ $? -ne 0 ] && ok || bad "unrelated stale prechecks do not refresh an unchanged failure" "$o"
  is "$(spent)" "" "the failing stage needs a correction first"
  fresh_transport; tweak 'P.dynamicChecks.autoReview={status:"completed",output:{verdict:"FAIL"}}'
  o=$(pc run "$ID"); rc_is $? 0 "a retired review does not block genuinely stale prechecks" "$o"
  # one quality check
  fresh; tweak 'P.doc.latestVersion.specHash="a".repeat(64)'
  o=$(OLYMPUS_QC_REVISION="$(printf 'b%.0s' {1..64})" os run-one "$ID" descriptionQuality)
  has 'QC sequence revision changed before dispatch' "$o" "a stale watcher is refused just before dispatch"
  is "$(spent)" "" "a changed revision has no QC charge"
  o=$(OLYMPUS_QC_REVISION="$(printf 'a%.0s' {1..64})" os run-one "$ID" descriptionQuality); rc_is $? 0 "run one check on the watcher's verified revision" "$o"
  is "$(spent)" "checks run-check $ID --check descriptionQuality --json" "a check = shipd checks run-check --check <key>, once"
  has "cli check descriptionQuality: pre-read  balance 1000  expected cost 4" "$o" "evidence: the price"; has "\`shipd checks run-check $ID --check descriptionQuality\` -> the quest accepted it" "$o" "evidence: the command"
  has "cli check descriptionQuality: STARTED - post-read" "$o" "evidence: the post-read"; has "balance 1000 -> 996, spent 4" "$o" "evidence: the spend"; has "triggered descriptionQuality" "$o" "prechecks.mjs prints its line"
  o=$(os status "$ID"); has "running    1     descriptionQuality" "$o" "the board shows it running"
  o=$(os run-one "$ID" descriptionQuality); rc_is $? 1 "a running check is not fired again" "$o"; has "wait, do not re-trigger" "$o" "says to wait"; is "$(spent | wc -l | tr -d ' ')" 1 "still one command"
  fresh; o=$(pc check-run "$ID" descriptionQuality --use-general-tokens); is "$(spent)" "checks run-check $ID --check descriptionQuality --use-general-tokens --json" "--use-general-tokens passes through to a check"
  fresh; o=$(pc check-run "$ID" bogusKey); rc_is $? 1 "an unknown check key is refused" "$o"; has "unknown check key bogusKey" "$o" "says so"; is "$(spent)" "" "before any trigger reaches the CLI"
  o=$(os run-one "$ID" bogusKey); rc_is $? 1 "olympus.sh run-one refuses a key that is not one of the seven" "$o"; has "is not one of the seven check keys" "$o" "says so"
  o=$(os run-one "$ID" taskQuality); rc_is $? 1 "and a key removed from the platform" "$o"; has "was removed from the platform" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  o=$(pc check-run "$ID" descriptionQuality --dry-run); rc_is $? 0 "check-run --dry-run prints the payload" "$o"; has '"checkKey": "descriptionQuality"' "$o" "the payload"; is "$(spent)" "" "and fires nothing"
}
s_trigger_outcomes() {
  # what the quest refuses is a refusal, never "triggered"
  fresh_transport; tweak 'P.dynamicChecks.verifySolution.stale=false; delete P.dynamicChecks.solutionQuality; s.scenario.refuse={"check:solutionQuality":"Verify Solution must pass before this check can run."}'; o=$(pc check-run "$ID" solutionQuality); rc_is $? 1 "a check the quest refuses" "$o"
  has "cli check solutionQuality: NOT started" "$o" "is reported NOT started"; has "Verify Solution must pass before this check can run." "$o" "in the quest's own words"; has "balance unchanged: 1000" "$o" "with the balance it left alone"
  hasnt "triggered solutionQuality" "$o" "not as triggered"; hasnt "STARTED - post-read" "$o" "and with no STARTED line"; is "$(spent)" "checks run-check $ID --check solutionQuality --json" "the one command was sent once"
  fresh_transport '{"refuse":{"prechecks":"Not enough tokens."}}'; o=$(pc run "$ID"); rc_is $? 2 "prechecks the quest refuses" "$o"; has "NOT started" "$o" "are reported NOT started"; has "Not enough tokens." "$o" "in its words"; hasnt "triggered all prechecks" "$o" "not as triggered"
  o=$(os dupscan "$ID" --force); rc_is $? 1 "dupscan --force when the quest refuses" "$o"; has "was not started" "$o" "says nothing was started"; has "cli prechecks: pre-read" "$o" "and shows the evidence"
  # a refusal that still cost tokens, a CLI that died, an answer that is not JSON: the outcome is not known
  fresh_transport '{"refuse":{"check:verifyTests":"The quest said no."},"chargeOnRefuse":true}'; o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "a refusal after which the balance moved" "$o"
  has "cli check verifyTests: UNKNOWN" "$o" "is an unknown outcome"; has "Treat it as fired" "$o" "to be treated as fired"; has "1000 -> 999.5" "$o" "with both balances"; hasnt "NOT started -" "$o" "not a clean refusal"
  fresh_transport '{"crash":{"check:verifyTests":true}}'; o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "a CLI that dies after the quest took the trigger" "$o"; has "UNKNOWN" "$o" "is an unknown outcome"; has "Treat it as fired" "$o" "to be treated as fired"; hasnt "triggered verifyTests" "$o" "not as triggered"
  fresh_transport '{"garble":{"check:verifyTests":true}}'; o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "an answer that is not JSON" "$o"; has "UNKNOWN" "$o" "is an unknown outcome"; has "did not print JSON" "$o" "says what came back"
  fresh_transport '{"crash":{"prechecks":true}}'; o=$(os dupscan "$ID" --force); rc_is $? 1 "dupscan --force with an unknown outcome" "$o"; has "Do not fire it again" "$o" "says not to fire again"
  # a price that is not the expected one, and a balance the quest does not hand over
  fresh_transport '{"price":{"check:verifyTests":3}}'; o=$(pc check-run "$ID" verifyTests --json); rc_is $? 0 "a spend that differs from the price" "$o"; has "spent 3" "$o" "is stated"; has "the expected price was 0.5" "$o" "beside the expected price"
  fresh_transport '{"balanceUnreadable":true}'; o=$(pc check-run "$ID" verifyTests); rc_is $? 0 "a trigger still runs when the balance cannot be read" "$o"
  has "balance not readable" "$o" "the pre-read says so"; has "STARTED - post-read" "$o" "the trigger is reported started"; is "$(spent)" "checks run-check $ID --check verifyTests --json" "and the command was sent"
  # (until the review of 2026-11-21 this read "is still a refusal", and passed on the words "was NOT started cleanly" of prechecks.mjs's own banner)
  fresh_transport '{"balanceUnreadable":true,"refuse":{"check:verifyTests":"The quest said no."}}'; o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "a refusal with an unreadable balance" "$o"; has "cli check verifyTests: UNKNOWN" "$o" "is an unknown outcome: with no balance read there is no evidence either way"; has "the balance could not be read" "$o" "says so"; hasnt "cli check verifyTests: NOT started" "$o" "and is not called NOT started"; has "The quest said no." "$o" "in the quest's words"
  # a token that ran out between the read and the trigger: nothing was started, and the login is the user's
  fresh_transport '{"fail":{"checks run-check":{"exit":2,"message":"Not logged in or the token has expired. Run: shipd login"}}}'; o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "a trigger the CLI could not sign in for" "$o"
  has "cli check verifyTests: NOT started" "$o" "is reported NOT started"; has "is the user's to run" "$o" "and names the login as the user's"; hasnt "UNKNOWN" "$o" "not as an unknown outcome"
  # what has no command stays refused, before the CLI and before the quest
  fresh "{$GREEN}"
  o=$(client 'c.action(api.runDynamicChecks.triggerAllDynamicChecks, { versionId: V })'); rc_is $? 1 "the client has no run-all" "$o"; has "no shipd command is mapped" "$o" "says so"
  o=$(client 'c.action(api.stages.runPrecheckStage, { versionId: V })'); rc_is $? 1 "nor the old precheck action" "$o"; has "no shipd command is mapped" "$o" "says so"
  o=$(client 'c.action(api.runDynamicChecks.triggerDynamicCheck, { versionId: "kd7someotherversion0000000000000", checkKey: "verifyTests" })'); rc_is $? 1 "a version id that is not this problem's is refused" "$o"; has "version id that is not the one" "$o" "says so"
  o=$(client 'c.action(api.contributorTokens.runAllChecksWithToken, { problemId: "kh7otherdraft0000000000000000000", versionId: V })'); rc_is $? 1 "another problem's id is refused" "$o"; has "another problem's id" "$o" "says so"
  o=$(client 'c.action(api.runAgentRuns.triggerRuns, { versionId: V, configs: [{ taskAgentType: "codex_cli", evalAgentType: "codex_cli" }, { taskAgentType: "codex_cli", evalAgentType: "claude_code" }] })'); rc_is $? 1 "two evaluators for one solver are refused" "$o"; has "one row per solver" "$o" "says so"
  o=$(client 'c.action(api.runAgentRuns.triggerRuns, { versionId: V, configs: [{ taskAgentType: "taiga", evalAgentType: "codex_cli" }] })'); rc_is $? 1 "a solver with no codename is refused" "$o"; has "unknown solver taiga" "$o" "says so"
  o=$(client 'c.action(api.runAgentRuns.triggerRuns, { versionId: V, configs: [] })'); rc_is $? 1 "an empty batch is refused" "$o"; has "at least one run" "$o" "says so"
  is "$(spent)" "" "none of these reached the CLI or the quest"
}
s_rollouts() {
  fresh "{$GREEN}"; o=$(pc runs-run "$ID" --solver orion --evaluator orion --count 1 --batch-name r1-orion); rc_is $? 0 "prechecks.mjs runs-run" "$o"
  is "$(spent)" "runs start $ID --mix Orion:1/Orion --batch-name r1-orion --json" "rollouts = shipd runs start --mix <Solver>:<n>/<Evaluator>, once"
  has "cli rollouts Orion:1/Orion: pre-read  balance 1000  expected cost 16" "$o" "evidence: the price of the batch"; has "spent 16" "$o" "evidence: the spend"; has "triggered 1 orion run(s), evaluator orion" "$o" "prechecks.mjs prints its line"
  o=$(cli runs view "$ID" --json); is "$(j '[.runs[] | [.status, .taskAgentCodename, .evalAgentCodename, .batchName, .hinted]]')" '[["pending","Orion","Orion","r1-orion",false]]' "one pending Orion run, unhinted, in the named batch"
  fresh "{$GREEN}"; o=$(pc runs-run "$ID" --solver nova --evaluator vega --count 3 --batch-name "my batch" --use-general-tokens); rc_is $? 0 "another mix" "$o"
  is "$(get '[.log[] | select(.argv and .argv[1] == "start") | .argv[3:]]')" '[["--mix","Nova:3/Vega","--batch-name","my batch","--use-general-tokens","--json"]]' "gemini_cli is Nova, claude_code is Vega; the batch name is one argument; --use-general-tokens passes through"
  has "expected cost 24" "$o" "three Nova runs are 24 tokens"
  fresh "{$GREEN}"; o=$(client 'c.action(api.runAgentRuns.triggerRuns, { versionId: V, batchName: "mixed", configs: [{ taskAgentType: "gemini_cli", evalAgentType: "codex_cli" }, { taskAgentType: "codex_cli", evalAgentType: "claude_code" }, { taskAgentType: "claude_code", evalAgentType: "gemini_cli" }, { taskAgentType: "claude_code", evalAgentType: "gemini_cli" }] })'); rc_is $? 0 "a batch of three solvers" "$o"
  is "$(get '[.log[] | select(.argv and .argv[1] == "start") | .argv[4]]')" '["Nova:1/Orion,Orion:1/Vega,Vega:2/Nova"]' "the mix: gemini_cli -> Nova, codex_cli -> Orion, claude_code -> Vega, one row per solver"
  fresh "{$GREEN,\"hint\":true}"; o=$(pc runs-run "$ID" --solver vega --evaluator orion --count 2 --hinted); rc_is $? 0 "a hinted batch" "$o"
  has "expected cost 40" "$o" "two Vega runs are expected at 40 tokens (Vega 20 a run, live on 8 Dec 2026)"; has "spent 40" "$o" "the quest charges that"; hasnt "the expected price was" "$o" "so no price mismatch is reported"
  is "$(spent)" "runs start $ID --mix Vega:2/Orion --hinted --json" "--hinted passes through, and no batch name is made up"; o=$(cli runs view "$ID" --json); is "$(j '[.runs[].hinted] | unique')" '[true]' "the runs are hinted"
  fresh; o=$(pc runs-run "$ID" --solver orion --evaluator orion --count 1); rc_is $? 1 "rollouts the quest refuses" "$o"; has "cli rollouts Orion:1/Orion: NOT started" "$o" "are reported NOT started"; has "Rollouts are locked until the checks pass" "$o" "in its words"; hasnt "triggered 1" "$o" "not as triggered"
  for a in "--solver orion --evaluator orin --count 1" "--solver orion --count 1" "--solver codex_cli --evaluator orion --count 1" "--solver orion --evaluator orion --count 17" "--solver orion --evaluator orion"; do o=$(pc runs-run "$ID" $a); rc_is $? 1 "runs-run $a is refused" "$o"; has "usage: prechecks.mjs runs-run" "$o" "runs-run $a prints the usage"; done
  o=$(pc runs-run "$ID" --solver orion --evaluator orion --count 2 --dry-run); rc_is $? 0 "runs-run --dry-run prints the payload" "$o"; has '"taskAgentType": "codex_cli"' "$o" "the payload"
  is "$(spent)" "runs start $ID --mix Orion:1/Orion --json" "of all these only the refused batch reached the CLI"
  # through olympus.sh rollouts-run: the gate, the pregate (the user's word over a NO-GO), then the one command
  fresh; o=$(os rollouts-run "$ID"); rc_is $? 1 "rollouts-run behind a NO-GO gate" "$o"; has "the gate is NO-GO" "$o" "says so"; is "$(spent)" "" "and fires nothing"
  fresh "{$GREEN}"; o=$(os rollouts-run "$ID"); rc_is $? 1 "rollouts-run behind a NO-GO pregate" "$o"; has "the pregate is NO-GO" "$o" "says so"; is "$(spent)" "" "and fires nothing"
  o=$(os rollouts-run "$ID" --ignore-fp); rc_is $? 1 "--ignore-fp alone is not the user's word" "$o"; has "the user's word" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  o=$(OLYMPUS_USER_WORD="$ID: fire the probe over the pregate" os rollouts-run "$ID" --ignore-fp); rc_is $? 0 "olympus.sh rollouts-run with the user's word" "$o"
  is "$(spent)" "runs start $ID --mix Orion:1/Orion --batch-name r1-orion --json" "the probe = shipd runs start --mix Orion:1/Orion, once"
  has "orion  x1 -> orion (batch r1-orion) ... triggered" "$o" "rollouts-run reports the batch"; has "cli rollouts Orion:1/Orion: STARTED - post-read" "$o" "with its evidence"; has "balance 1000 -> 984, spent 16" "$o" "and the spend"
  o=$(os rollouts-run "$ID" --ignore-fp); rc_is $? 1 "no batch beside one in flight" "$o"; has "1 run(s) in flight" "$o" "says what runs"; is "$(spent | wc -l | tr -d ' ')" 1 "still one command"
  o=$(os tick "$ID"); has "plan=WAIT" "$o" "tick reads the batch in flight"; has "NEXT: olympus.sh rollouts-wait $ID" "$o" "and names the wait"
  more test.patch; o=$(os push "$ID" --no-shape --no-2x2 --now); rc_is $? 1 "no push while runs are in flight, whatever the flag" "$o"; has "runs are never cancelled" "$o" "says why"; is "$(spent | wc -l | tr -d ' ')" 1 "and nothing was sent"
}
s_trialqa_report() {
  # The report shape the platform sends since late Nov 2026 (InvokeAI #10056): the findings in
  # resultSummary.authorReport, the ruling on each run in runs view .runs[].verdict. Before this the drivers
  # read .trials/.findings/.testRulings: over a failed report trialqa-verdict printed "BLOCKING FINDINGS: 0"
  # and trialqa "0 wrong pass(es) and 0 unfair fail(s) of 0 run(s)".
  local rep='"trialQa":{"state":"failed","canRun":true,"hasEligibleRuns":true,"hasMinimumRunCohort":true,"tokenCost":30,"workingRunCount":8,"resultSummary":{"summary":"Found 1 blocking issues and 0 non-blocking issues.","authorReport":{"summary":"Found 1 blocking issues and 0 non-blocking issues.","blockingTitle":"BLOCKING: 1 issues","blocking":[{"severity":"CRITICAL","confidence":"HIGH","where":"pkg/store.py:921","text":["The reference answers 404 for an unusable file."],"fields":[{"label":"Suggested change","value":"Answer 409 and leave the file untouched."}]}],"notBlockingTitle":"NOT BLOCKING","notBlocking":[]}}}'
  local runs='"runs":[{"id":"rd7tqpass0001","codename":"Orion","label":"Orion #1","verdict":"PASS_VERIFIED","seq":2068595},{"id":"rd7tqfalse002","codename":"Vega","label":"Vega #4","verdict":"FAIL_FALSE_PASS","seq":578790,"artifacts":{"solutionPatch":"diff --git a/x b/x\n"}},{"id":"rd7tqold00003","codename":"Vega","label":"Vega #4","verdict":"FAIL_UNFAIR_TEST","stale":true}]'
  fresh "{$GREEN,$rep,$runs}"; o=$(os trialqa-verdict "$ID"); rc_is $? 1 "trialqa-verdict on a failed authorReport" "$o"
  has "[CRITICAL/HIGH] pkg/store.py:921" "$o" "the blocking finding, with where it is"; has "The reference answers 404" "$o" "and its text"
  has "Suggested change: Answer 409 and leave the file untouched." "$o" "and its suggested change"; has "BLOCKING: 1 issues - 1 listed" "$o" "the platform's own title"
  has "1 wrong pass(es) [FAIL_FALSE_PASS], 0 unfair fail(s) [FAIL_UNFAIR_TEST], 0 not reviewed" "$o" "the per-run verdicts count live runs only"
  has "Vega #4  rd7tqfalse00  FAIL_FALSE_PASS  seq 578K   <- wrong pass" "$o" "the wrong pass is named"; hasnt "rd7tqold0000" "$o" "a stale run is not listed"
  hasnt "BLOCKING FINDINGS: 0" "$o" "no empty legacy count"
  o=$(pc trialqa "$ID"); has "report: 1 blocking finding(s), 0 not blocking (resultSummary.authorReport)" "$o" "trialqa reads the same shape"; has "[CRITICAL/HIGH] pkg/store.py:921" "$o" "and lists the blocker"
  hasnt "of 0 run(s)" "$o" "no empty run count in trialqa"
  # ledger-sync (the first step of the FAILED route, and of trialqa-gate and pregate) reads the same shape and the per-run rulings
  o=$(os ledger-sync "$ID"); rc_is $? 0 "ledger-sync on a failed authorReport" "$o"
  is "$(awk -F'\t' '$2 == "OPEN"' "$L/ws/fp/ledger.tsv" | wc -l | tr -d ' ')" 2 "two OPEN rows: the blocking finding and the live wrong pass"
  has "CRITICAL/HIGH | pkg/store.py:921 | Suggested change: Answer 409" "$(cat "$L/ws/fp/ledger.tsv")" "the finding's row carries where and the suggested change"
  is "$(awk -F'\t' '$4 == "rd7tqfalse002" { print $2 "/" $3 }' "$L/ws/fp/ledger.tsv")" "OPEN/trialqa-fp" "the live wrong pass is an OPEN trialqa-fp row"
  is "$(awk -F'\t' '$4 == "rd7tqold00003" { print $2 "/" $3 }' "$L/ws/fp/ledger.tsv")" "TRIAGE/trialqa-fn" "the stale unfair fail is a TRIAGE row"
  has "flagged patch kept: fp/flagged/rd7tqfalse002.patch" "$o" "the wrong pass's patch is kept in fp/flagged/"
  o=$(os ledger-sync "$ID"); has "ledger-sync: 0 new row(s)" "$o" "ledger-sync twice adds nothing"
  # a push stales the run: its ruling keeps its one row (the fixture is re-seeded; the workspace ledger is kept)
  cp "$L/ws/fp/ledger.tsv" "$L/ledger.keep"; fresh "{$GREEN,$rep,${runs/\"rd7tqfalse002\",/\"rd7tqfalse002\",\"stale\":true,}}"; mkdir -p "$L/ws/fp"; cp "$L/ledger.keep" "$L/ws/fp/ledger.tsv"
  o=$(os ledger-sync "$ID"); has "ledger-sync: 0 new row(s)" "$o" "a ruling recorded live is not added again once its run is stale"
  is "$(awk -F'\t' '$4 == "rd7tqfalse002"' "$L/ws/fp/ledger.tsv" | wc -l | tr -d ' ')" 1 "the stale wrong pass still has exactly one row"
  # a record that still carries the old keys, empty, beside the authorReport is read as the new shape
  local rep_empty="${rep/\"resultSummary\":\{/\"resultSummary\":\{\"trials\":[],\"findings\":[],\"testRulings\":[],}"
  fresh "{$GREEN,$rep_empty,$runs}"; o=$(os trialqa-verdict "$ID"); has "[CRITICAL/HIGH] pkg/store.py:921" "$o" "empty legacy arrays do not hide the authorReport"
  o=$(pc trialqa "$ID"); has "report: 1 blocking finding(s)" "$o" "nor in trialqa"
  local ok_rep='"trialQa":{"state":"passed","canRun":true,"hasEligibleRuns":true,"hasMinimumRunCohort":true,"tokenCost":30,"workingRunCount":8,"resultSummary":{"summary":"Found 0 blocking issues and 0 non-blocking issues.","authorReport":{"summary":"Found 0 blocking issues and 0 non-blocking issues.","blockingTitle":"BLOCKING: 0 issues","blocking":[],"notBlockingTitle":"NOT BLOCKING","notBlocking":[]}}}'
  local ok_runs='"runs":[{"id":"rd7tqpass0001","codename":"Orion","label":"Orion #1","verdict":"PASS_VERIFIED","seq":2068595},{"id":"rd7tqfail0002","codename":"Vega","label":"Vega #4","verdict":"FAIL_VERIFIED","seq":578790}]'
  fresh "{$GREEN,$ok_rep,$ok_runs}"; o=$(os trialqa-verdict "$ID"); rc_is $? 0 "trialqa-verdict on a passed authorReport" "$o"
  has "TRIAL QA: PASSED" "$o" "says passed"; has "Orion #1  rd7tqpass000  PASS_VERIFIED  seq 2068K" "$o" "and shows the verified solve"
  has "0 wrong pass(es) [FAIL_FALSE_PASS], 0 unfair fail(s) [FAIL_UNFAIR_TEST], 0 not reviewed" "$o" "with nothing misgraded"
  # a saved runs view that is the cache file itself is read, not refused
  o=$(OLYMPUS_RUNS_FILE="/tmp/olympus-runs-$ID.json" os trialqa-verdict "$ID"); rc_is $? 0 "OLYMPUS_RUNS_FILE naming the cache file" "$o"; hasnt "cannot read" "$o" "no false read failure"
  # a solve is any PASS_*: after a re-eval the solve reads PASS_UNVERIFIED, and trialqa-gate hands it to the panel
  local reruns='[{"id":"rd7tqreev0001","codename":"Orion","verdict":"PASS_UNVERIFIED","fault":"pass","seq":2068595,"reEvalRound":1},{"codename":"Orion","verdict":"FAIL_UNVERIFIED","seq":310000},{"codename":"Orion","verdict":"FAIL_UNVERIFIED","seq":320000},{"codename":"Orion","verdict":"FAIL_UNVERIFIED","seq":330000},{"codename":"Vega","verdict":"FAIL_UNVERIFIED","seq":200000},{"codename":"Vega","verdict":"FAIL_UNVERIFIED","seq":210000},{"codename":"Vega","verdict":"FAIL_UNVERIFIED","seq":220000},{"codename":"Vega","verdict":"FAIL_UNVERIFIED","seq":230000}]'
  fresh "{$GREEN,\"runs\":$reruns,\"trialQa\":{\"state\":\"not_run\",\"canRun\":true,\"hasEligibleRuns\":true,\"hasMinimumRunCohort\":true,\"tokenCost\":30,\"workingRunCount\":8},\"agentRows\":\"pass\"}"
  o=$(os trialqa-gate "$ID"); has "TRIALQA-GATE" "$o" "trialqa-gate reaches its verdict"; hasnt "no live pass was handed to the gate" "$o" "trialqa-gate sees the PASS_UNVERIFIED solve of a re-eval"
}
s_trialqa_refunded() {
  # A request that ended with no verdict and its charge returned (gVisor #5270, 9 Dec 2026: the record read state
  # not_run, refunded true, refundedCharge.tokens 30, no resultSummary). trialqa-verdict printed NOT_RUN and the
  # watcher stopped as if nothing had run. It reads REFUNDED (exit 4) in all three readers, and nothing is fired.
  local cohort='"canRun":true,"hasEligibleRuns":true,"hasMinimumRunCohort":true,"tokenCost":30,"workingRunCount":8,"minWorkingRuns":4,"includedRuns":8,"requestedAt":1796814060000'
  local ref="\"trialQa\":{\"state\":\"not_run\",\"refunded\":true,\"refundedCharge\":{\"tokens\":30},$cohort}"
  local line="TRIAL QA: REFUNDED - the last request ended without a verdict (refunded: true, 30 tokens returned): a platform-side abort, nothing in the inputs was named, and no verdict changed. Re-firing is the user's call -> olympus.sh trialqa-run $ID (the user fires it)"
  fresh "{$GREEN,$ref}"
  o=$(os trialqa-verdict "$ID"); rc_is $? 4 "trialqa-verdict on a refunded request" "$o"
  has "$line" "$o" "the REFUNDED line: no verdict, the tokens returned, a platform abort, the user's call"; hasnt "TRIAL QA: NOT_RUN" "$o" "a refunded request is not read as never run"
  is "$(jq -c '[.state, .refunded, .refundedCharge.tokens, .requestedAt]' "/tmp/olympus-trialqa-$ID.json")" '["not_run",true,30,1796814060000]' "_tq_record passes refunded, refundedCharge and requestedAt through"
  o=$(pc trialqa "$ID" --json); is "$(j '[.state, .refunded, .refundedCharge.tokens, (.resultSummary // null)]')" '["not_run",true,30,null]' "trialqa --json carries the refund fields"
  o=$(pc trialqa "$ID"); has "refunded: true (refundedCharge: 30 tokens returned)" "$o" "trialqa prints the tokens returned"; has "$line" "$o" "and the same line"; hasnt "next: wait for the bar" "$o" "not the never-run next step"
  o=$(os trialqa-wait "$ID"); rc_is $? 4 "trialqa-wait stops on a refunded request" "$o"; has "$line" "$o" "with the same line"
  hasnt "NEXT: olympus.sh trialqa-verdict" "$o" "not the nothing-running next step"; has "NEXT: olympus.sh trialqa-run $ID      (REFUNDED: re-firing is the user's call" "$o" "the next step is the user's re-fire"
  is "$(spent)" "" "a refunded record fires nothing"
  # no refundedCharge on the record: still REFUNDED, and no number is made up
  fresh "{$GREEN,\"trialQa\":{\"state\":\"not_run\",\"refunded\":true,$cohort}}"
  o=$(os trialqa-verdict "$ID"); rc_is $? 4 "a refund with no refundedCharge" "$o"; has "(refunded: true): a platform-side abort" "$o" "names no token count"
  # a later state wins over an old refund flag, and a record that was never refunded is NOT_RUN as before
  fresh "{$GREEN,\"trialQa\":{\"state\":\"running\",\"refunded\":true,\"refundedCharge\":{\"tokens\":30},$cohort}}"
  o=$(os trialqa-verdict "$ID"); rc_is $? 3 "a re-fire in flight after a refund" "$o"; has "TRIAL QA: RUNNING" "$o" "reads RUNNING"; hasnt "REFUNDED" "$o" "not REFUNDED"
  fresh "{$GREEN,\"trialQa\":{\"state\":\"not_run\",\"refunded\":false,$cohort}}"
  o=$(os trialqa-verdict "$ID"); rc_is $? 3 "a record never refunded" "$o"; has "TRIAL QA: NOT_RUN" "$o" "reads NOT_RUN"; hasnt "REFUNDED" "$o" "not REFUNDED"
}
s_trialqa_reeval() {
  # Trial QA: its gate first; the price is the record's
  fresh "{$GREEN,$PWW}"; o=$(os trialqa-run "$ID"); rc_is $? 0 "olympus.sh trialqa-run (one more run, no charge)" "$o"
  is "$(spent)" "checks run-trial-qa $ID --json" "Trial QA = shipd checks run-trial-qa, once"; has "cli trialqa: pre-read  balance 1000  expected cost 0" "$o" "evidence: the record's price"; has "Trial QA started" "$o" "prechecks.mjs prints its line"
  o=$(pc trialqa "$ID"); has "state=running" "$o" "the record reads running"; o=$(os trialqa-run "$ID"); rc_is $? 1 "Trial QA in flight is not fired again" "$o"; has "already running" "$o" "says so"; is "$(spent | wc -l | tr -d ' ')" 1 "still one command"
  TQ='"trialQa":{"state":"not_run","canRun":true,"hasEligibleRuns":true,"hasMinimumRunCohort":true,"tokenCost":30,"workingRunCount":8}'
  fresh "{$GREEN,$TQ}"; o=$(os trialqa-run "$ID"); rc_is $? 1 "trialqa-run behind a NO-GO gate" "$o"; has "trialqa-gate is NO-GO" "$o" "says so"
  o=$(os trialqa-run "$ID" --override); rc_is $? 1 "--override alone is not the user's word" "$o"; has "the user's word" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  o=$(OLYMPUS_USER_WORD="$ID: fire trial qa now please" os trialqa-run "$ID" --override --use-general-tokens); rc_is $? 0 "trialqa-run with the user's word" "$o"
  is "$(spent)" "checks run-trial-qa $ID --use-general-tokens --json" "the one command, --use-general-tokens passed through"; has "expected cost 30" "$o" "the price is the record's"; has "balance 1000 -> 970, spent 30" "$o" "and so is the spend"
  # the re-eval: no CLI command; the quest is asked directly and decides
  OFFER='"reevalOffer":{"eligible":true,"runCount":2,"tokenCost":6.8,"cohortHash":"cohort-fake-1","keepPaths":{"paths":[],"canEdit":true},"sources":[{"runId":"rd7runaaa0001","label":"Orion #1","verdict":"PASS_LEGITIMATE","batchTag":"batch-fakeseed","batchName":"r1-orion","createdAt":1},{"runId":"rd7runaab0002","label":"Vega #1","verdict":"FAIL_MISSED_REQUIREMENT","batchTag":"batch-fakeseed","batchName":"r1-orion","createdAt":1}]}'
  OLD='"runs":[{"id":"rd7runaaa0001","codename":"Orion","verdict":"PASS_LEGITIMATE","seq":300000,"stale":true},{"id":"rd7runaab0002","codename":"Vega","verdict":"FAIL_MISSED_REQUIREMENT","seq":200000,"stale":true}]'
  local no_runs='"reevalOffer":{"eligible":false,"reason":"no_runs"}'
  fresh "{$GREEN,$no_runs}"
  o=$(os gate "$ID"); rc_is $? 0 "no_runs on an empty board still allows the first rollout" "$o"; has "ROLLOUTS: GO - 1 Orion" "$o" "empty board's first rollout"
  fresh "{$GREEN,$OLD,$no_runs}"
  o=$(pc reeval "$ID" --json); is "$(j '.')" '{"eligible":false,"reason":"no_runs"}' "raw re-eval JSON still matches the service"
  o=$(pc reeval "$ID"); has "2 stale graded run(s)" "$o" "historical grades can coexist with no_runs"; has "signed-in Rollouts panel" "$o" "shows where to confirm eligibility"
  o=$(os gate "$ID"); rc_is $? 0 "a conflicting offer does not change rollout readiness" "$o"; has "ROLLOUTS: GO" "$o" "the platform gates are green"; has "signed-in Rollouts panel" "$o" "the gate preserves the re-evaluation choice"; hasnt "then olympus.sh rollouts-run" "$o" "the gate does not steer directly into a fresh spend"
  is "$(spent)" "" "offer, history and gate reads never dispatch"
  # no_sources beside stale grades (pixi #4569): the normal rollout line stays, and the page is named first
  fresh "{$GREEN,$OLD,\"reevalOffer\":{\"eligible\":false,\"reason\":\"no_sources\"}}"
  o=$(pc reeval "$ID"); has "2 stale graded run(s)" "$o" "historical grades can coexist with no_sources"
  o=$(os gate "$ID"); rc_is $? 0 "no_sources beside stale grades" "$o"; has "ROLLOUTS: GO - 1 Orion" "$o" "the rollout line stays"; has "First look at the Re-eval preview" "$o" "the page is named"
  fresh "{$GREEN,\"reevalOffer\":{\"eligible\":false,\"reason\":\"no_sources\"}}"
  o=$(os gate "$ID"); hasnt "First look at the Re-eval preview" "$o" "no stale grade, no note"
  fresh "{$GREEN,$OLD,$no_runs}"
  tweak 'P.runs[0].tokensAutoRefunded=true; P.runs[1].scratched=true'
  o=$(os gate "$ID"); rc_is $? 0 "refunded and scratched history does not count as a preserved grade" "$o"; has "ROLLOUTS: GO - 1 Orion" "$o" "normal first rollout"
  fresh "{$GREEN,$OLD,$OFFER}"
  o=$(pc reeval "$ID"); rc_is $? 0 "prechecks.mjs reeval reads an open offer" "$o"; has "eligible=true runs=2 cost=6.8" "$o" "the offer"; has "Orion #1  PASS_LEGITIMATE" "$o" "and its preview"
  tweak 'P.reevalOffer.sources[0].verdict="PASS_VERIFIED"; P.reevalOffer.sources[1].verdict="PASS_UNVERIFIED"'
  o=$(pc reeval "$ID"); has "passes now: 2" "$o" "verified and provisional official solves both appear in the preview"
  o=$(os gate "$ID"); rc_is $? 0 "gate with a re-eval offer open" "$o"; has "ROLLOUTS: GO - olympus.sh reeval-run $ID : the re-eval offer is open (2 preserved run(s), 6.8 tokens" "$o" "names the re-eval instead of a batch"
  o=$(os rollouts-run "$ID" --ignore-fp); rc_is $? 1 "no fresh batch while the offer is open" "$o"; has "offers a RE-EVAL" "$o" "says so"
  o=$(pc reeval-run "$ID"); rc_is $? 1 "reeval-run behind its NO-GO pregate" "$o"; has "the pregate is NO-GO" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  # a bare "Server Error" does not say whether the action ran: it is never called "not started" (2026-11-21 review)
  o=$(OLYMPUS_USER_WORD="$ID: re-grade the two runs" pc reeval-run "$ID" --ignore-fp); rc_is $? 1 "a re-eval the quest answers with a bare Server Error" "$o"
  has "cli reeval: UNKNOWN" "$o" "is an unknown outcome, not a refusal"; hasnt "cli reeval: NOT started" "$o" "and is not called not started"; hasnt "Nothing was spent" "$o" "nor said to have spent nothing"
  has "The shipd CLI has no re-eval command" "$o" "says the CLI has no command for it"; has "Re-eval button" "$o" "and names the page's button"; has "olympus.sh rollouts $ID" "$o" "and where to see whether it ran"
  # the quest's own refusal (an application error with its reason) with the balance unchanged IS a refusal
  tweak 's.scenario.convexRefuse = { "reEvalRuns:triggerReEvalRuns": "Re-evaluation is not available to CLI tokens." }; s.log=[]'
  o=$(OLYMPUS_USER_WORD="$ID: re-grade the two runs" pc reeval-run "$ID" --ignore-fp); rc_is $? 1 "a re-eval the quest refuses in its own words" "$o"
  has "cli reeval: NOT started" "$o" "is reported NOT started"; has "The shipd CLI has no re-eval command" "$o" "says the CLI has no command for it"; has "Re-eval button" "$o" "and names the page's button"
  tweak 'delete s.scenario.convexRefuse'
  is "$(spent)" "quest action reEvalRuns:triggerReEvalRuns" "the quest was asked once, and no CLI command was made up"
  tweak 's.scenario.reevalAccept=true; s.log=[]'
  o=$(OLYMPUS_USER_WORD="$ID: re-grade the two runs" pc reeval-run "$ID" --ignore-fp); rc_is $? 0 "a re-eval the quest takes" "$o"; has "cli reeval: STARTED - post-read" "$o" "is reported started"; has "spent 6.8" "$o" "at the offer's price"; has "batch reeval-fake" "$o" "with its batch"
  is "$(get '[.log[] | select(.convex == "action") | [.fn, .args.cohortHash, .args.runCount, .token]]')" '[["reEvalRuns:triggerReEvalRuns","cohort-fake-1",2,"test-token"]]' "the previewed cohort is pinned, with the CLI's token"
  fresh "{$GREEN,$OLD,$OFFER,\"reevalDies\":true}"; o=$(OLYMPUS_USER_WORD="$ID: re-grade the two runs" pc reeval-run "$ID" --ignore-fp); rc_is $? 1 "a re-eval call that died on the way" "$o"; has "UNKNOWN" "$o" "is an unknown outcome"; has "Treat it as fired" "$o" "to be treated as fired"
  fresh "{$GREEN,$OLD,$OFFER,\"reevalAccept\":true,\"minCliVersion\":\"0.4.0\"}"; o=$(OLYMPUS_USER_WORD="$ID: re-grade the two runs" pc reeval-run "$ID" --ignore-fp); rc_is $? 0 "a re-eval on a quest that wants cliVersion" "$o"; has "spent 6.8" "$o" "charged once"
  is "$(get '[.log[] | select(.convex == "action") | [.fn, (.args.cliVersion // null), .ok]]')" '[["reEvalRuns:triggerReEvalRuns","0.4.0",true]]' "the spending action is sent once, already carrying the version"
  fresh "{$GREEN}"
  tweak 'P.runs=[["PASS_VERIFIED","pass"],["PASS_UNVERIFIED","pass"],["FAIL_REGRESSION","agent"],[null,"infra"]].map(([verdict,fault],i)=>({id:"test-rollout-"+i,batchTag:"reeval-example",status:"completed",verdict,fault}));'
  o=$(pc reeval-wait "$ID" --batch reeval-example); rc_is $? 0 "read a finished re-evaluation with one ungraded row" "$o"; has "completed 4, solve verdicts 2" "$o" "finished rows are distinct from solve verdicts"; is "$(spent)" "" "waiting for a finished mock batch is read-only"
}

# ---- 7. the locks the drivers hold before any trigger ------------------------------------------------------------
s_locks() {
  local norm
  fresh
  for opts in "" "--force" "--final" "--force --final"; do
    o=$(os run-one "$ID" verifyTests $opts); rc_is $? 1 "a stale pass waits during repair ($opts)" "$o"
    o=$(os run-phase "$ID" 1 $opts); rc_is $? 1 "a phase waits during repair ($opts)" "$o"
  done
  o=$(pc check-run "$ID" verifyTests --final); rc_is $? 1 "the direct check entry also holds stale peers" "$o"
  is "$(spent)" "" "no stale peer or blanket step fired during repair"
  o=$(os run-one "$ID" descriptionQuality); rc_is $? 0 "the corrected target fires alone" "$o"
  is "$(spent)" "checks run-check $ID --check descriptionQuality --json" "only the failed row reached the CLI"
  # The pinned handoff target wins over another failure and survives a stale prior PASS. All entry
  # points share the same planner, so flags and the direct adapter cannot switch targets.
  fresh '{"green":true,"prechecksStale":true,"checks":{"descriptionQuality":{"verdict":"FAIL","stale":true},"verifyFairness":{"verdict":"FAIL","stale":true}}}'
  printf 'ACTIVE_FAILING_TARGET: verifyFairness\n' > "$L/ws/handoff.md"
  o=$(os next "$ID"); norm=$(printf '%s\n' "$o" | tr -s ' '); has "HOLD 1 descriptionQuality" "$norm" "the non-target failure is held"; has "active repair is verifyFairness" "$o" "the hold names the pinned target"; has "RUN 3 verifyFairness" "$norm" "the pinned failure alone is runnable"
  o=$(os run-one "$ID" descriptionQuality --force --final); rc_is $? 1 "flags cannot switch away from the pinned target" "$o"
  o=$(pc check-run "$ID" descriptionQuality --target); rc_is $? 1 "the direct adapter cannot switch away from the pinned target" "$o"
  o=$(os run-phase "$ID" 3 --force); rc_is $? 1 "a phase launch is held during a pinned repair" "$o"
  o=$(os prechecks-run "$ID" --force); rc_is $? 1 "stale prechecks are held during the pinned repair" "$o"
  is "$(spent)" "" "the deferred failure, phase and prechecks spend nothing"
  o=$(os run-one "$ID" verifyFairness); rc_is $? 0 "the pinned failure can fire alone after its fix" "$o"
  is "$(spent)" "checks run-check $ID --check verifyFairness --json" "only the pinned target reached the CLI"
  fresh '{"green":true,"checks":{"descriptionQuality":{"verdict":"FAIL","stale":true},"verifyFairness":{"stale":true}}}'
  printf 'ACTIVE_FAILING_TARGET: verifyFairness\n' > "$L/ws/handoff.md"
  o=$(os next "$ID"); norm=$(printf '%s\n' "$o" | tr -s ' '); has "RUN 3 verifyFairness" "$norm" "a stale prior PASS does not clear the pinned target"; has "HOLD 1 descriptionQuality" "$norm" "a simultaneous failure remains deferred behind that stale target"
  o=$(os run-one "$ID" verifyFairness); rc_is $? 0 "the stale pinned target is recertified by itself" "$o"
  tweak 'P.dynamicChecks.verifyFairness.status="completed"; P.dynamicChecks.verifyFairness.stale=false; P.dynamicChecks.verifyFairness.output={verdict:"PASS"}'
  o=$(os next "$ID"); norm=$(printf '%s\n' "$o" | tr -s ' '); has "RUN 1 descriptionQuality" "$norm" "a fresh target PASS releases the next failure"; has "ACTIVE TARGET: descriptionQuality" "$o" "the next failure is named for the handoff marker"
  fresh '{"checks":{"descriptionQuality":{"stale":false}}}'
  o=$(os run-one "$ID" descriptionQuality --force --final); rc_is $? 1 "uncorrected fail held even with both flags" "$o"
  is "$(spent)" "" "no identical failure reroll"
  fresh '{"green":true,"checks":{"verifyFairness":{"verdict":"FAIL","stale":true},"solutionQuality":{"stale":true},"rewardHacking":{"stale":true}}}'
  o=$(os run-one "$ID" rewardHacking --final); rc_is $? 1 "unrelated stale row held behind failed fairness" "$o"
  o=$(os run-one "$ID" solutionQuality); rc_is $? 0 "refresh only the hard prerequisite of the corrected fairness check" "$o"
  is "$(spent)" "checks run-check $ID --check solutionQuality --json" "the gating prerequisite alone"
  fresh '{"green":true,"checks":{"verifySolution":{"stale":true},"verifyTests":{"stale":true}}}'
  o=$(os run-one "$ID" verifyTests --force); rc_is $? 1 "stale prior pass held until final" "$o"
  o=$(os run-phase "$ID" 4); rc_is $? 0 "final certification starts the next stale key" "$o"
  o=$(os run-phase "$ID" 4); is "$(spent)" "checks run-check $ID --check verifyTests --json" "final waits for the in-flight key"
  tweak 'P.dynamicChecks.verifyTests.status="completed"; P.dynamicChecks.verifyTests.output={verdict:"FAIL"}'
  o=$(os run-phase "$ID" 4 --force); rc_is $? 1 "final stops immediately after a new fail" "$o"
  is "$(spent)" "checks run-check $ID --check verifyTests --json" "no later certification spent"
  fresh '{"green":true,"checks":{"verifyTests":{"stale":true},"verifySolution":{"stale":true}}}'
  o=$(pc check-run "$ID" verifySolution --target); rc_is $? 0 "a chosen stale check is eligible before final certification" "$o"
  is "$(spent)" "checks run-check $ID --check verifySolution --json" "explicit target spends for a single selected stale row"
  fresh '{"green":true,"checks":{"verifyTests":{"status":"queued"}}}'
  o=$(os run-one "$ID" verifyTests --force --final); rc_is $? 1 "queued check cannot repeat" "$o"; is "$(spent)" "" "nothing queued twice"
  fresh '{"green":true,"checks":{"verifyTests":{"status":"error"}}}'
  o=$(os run-one "$ID" verifyTests); rc_is $? 0 "a verifier error with no verdict can be retried in isolation" "$o"
  # a prerequisite that is not a fresh PASS locks the step: never fired, --force or not
  fresh '{"checks":{"descriptionQuality":{"verdict":"PASS"}}}'
  o=$(os run-one "$ID" solutionQuality); rc_is $? 1 "a check behind a stale prerequisite is not fired" "$o"; has "solutionQuality is LOCKED: verifySolution is not a fresh PASS" "$o" "says what locks it"
  o=$(os run-one "$ID" solutionQuality --force); rc_is $? 1 "--force does not lift a lock" "$o"; has "LOCKED" "$o" "still locked"
  o=$(os run-phase "$ID" 2); rc_is $? 0 "run-phase on a locked step" "$o"; has "solutionQuality      skipped - LOCKED" "$o" "skips the row"; has "nothing fired in step 2" "$o" "and says nothing fired"
  o=$(os run-phase "$ID" 3 --force); has "verifyFairness       skipped - LOCKED" "$o" "step 3 is locked behind it, --force or not"
  is "$(spent)" "" "no locked check reached the CLI"
  fresh '{"checks":{"descriptionQuality":{"verdict":"PASS"}},"scopeGate":{"canRunDynamicChecks":false,"latestVerdict":null,"fresh":false}}'
  o=$(os run-one "$ID" verifyTests); rc_is $? 1 "no check before the Scope Gate has passed" "$o"; has "the Scope Gate has not passed" "$o" "says so"
  fresh '{"checks":{"descriptionQuality":{"verdict":"PASS"}},"image":{"stale":true}}'
  o=$(os run-one "$ID" verifyTests); rc_is $? 1 "no check without a current image" "$o"; has "no current image" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  # a check that is completed, PASS and not stale is done: never fired again
  fresh "{$GREEN}"
  o=$(os run-one "$ID" verifyTests); rc_is $? 1 "a fresh PASS is not re-fired" "$o"; has "already passing on the live inputs" "$o" "says why"
  o=$(os run-phase "$ID" 1); rc_is $? 0 "run-phase over a finished step" "$o"; has "verifyTests          skipped - DONE" "$o" "skips every row"; has "nothing fired in step 1" "$o" "and says nothing fired"
  o=$(os run-phase "$ID" 4); rc_is $? 0 "the FINAL sweep over a finished board" "$o"; has "no stale or never-run row is open to fire" "$o" "has nothing to fire"
  is "$(spent)" "" "a finished check never reached the CLI"
  # the recapture of a stale Scope Gate waits for the loop to converge
  fresh; o=$(os scopegate-run "$ID" --force); rc_is $? 1 "the Scope Gate recapture waits for the quality loop" "$o"; has "the quality loop has not converged" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  o=$(os scopegate-run "$ID" --force --early); rc_is $? 1 "--early does not refresh it while a check is failing" "$o"; has "until quality repairs finish" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  fresh "{$GREEN,\"scopeGate\":{\"fresh\":false,\"freshPass\":false},\"checks\":{\"solutionQuality\":{\"stale\":true}}}"; o=$(os scopegate-run "$ID" --force); rc_is $? 1 "it waits for a check that is only stale" "$o"; has "add --early" "$o" "and names the way round"; is "$(spent)" "" "nothing was fired"
  o=$(os scopegate-run "$ID" --early); rc_is $? 1 "--early alone still asks first" "$o"; is "$(spent)" "" "nothing was fired"
  o=$(os scopegate-run "$ID" --force --early); rc_is $? 0 "--early refreshes it before the last checks" "$o"; is "$(spent)" "checks run-scope-gate $ID --json" "once, and the CLI never sees the flag"
  # A refusal or an unknown outcome stops an initial phase before it can spend on another row.
  fresh_transport '{"refuse":{"check:verifyTests":"The quest said no."}}'
  o=$(os run-phase "$ID" 1); rc_is $? 1 "a refused phase stops" "$o"
  has "verifyTests          NOT STARTED:" "$o" "the refused row says so"; has "The quest said no." "$o" "quest wording"
  is "$(spent | wc -l | tr -d ' ')" 1 "no spending after refusal"
  fresh_transport '{"crash":{"check:verifyTests":true}}'
  o=$(os run-phase "$ID" 1); rc_is $? 1 "run-phase stops at an unknown outcome" "$o"
  has "run-phase STOPPED at verifyTests" "$o" "says where it stopped"; has "Treat it as fired" "$o" "passes the warning on"
  is "$(spent | wc -l | tr -d ' ')" 1 "later rows were not fired"

}

# ---- 7b. a check that ended without a verdict: an error record that reads completed ------------------------------------
# Test Quality on InvokeAI #7518 v7 (8 Dec 2026; boards/72-*): status completed, not stale, no verdict, output.error
# "Check could not complete. Please retry." The plan called it FIX and refused run-one --final and --force alike. It is
# a retry of that key alone. The guards around it stand: an in-flight check and another active target hold it, a stale
# prerequisite locks it, and a completed record with no verdict and no error message is still FIX. A stale error record is
# an ordinary stale row in the order, and report lists the record under retry=, not fail=.
s_error_record() {
  local fx k want got
  fx=$(ls "$HERE"/boards/*-checks-view-test-quality-error-record.json)
  # board72 [js]: a fresh fake board with the fixture's checks, Scope Gate and image laid over it, then <js>
  board72() { fresh; tweak "const fx = JSON.parse(fs.readFileSync('$fx', 'utf8')); Object.assign(P.dynamicChecks, fx.dynamicChecks); Object.assign(P.scopeGate, fx.scopeGateState); Object.assign(P.image, fx.imageStatus); ${1:-}"; }
  board72
  for mode in "" --final; do
    o=$(os next "$ID" $mode --tsv); rc_is $? 0 "next $mode on the error-record board" "$o"
    for k in $(jq -r '._expectNext | keys_unsorted[]' "$fx"); do
      want=$(jq -r --arg k "$k" '._expectNext[$k]' "$fx"); got=$(printf '%s\n' "$o" | awk -F'\t' -v k="$k" '$3 == k { print $1 }')
      is "$got" "$want" "error record, next $mode: $k"
    done
    has $'RUN\t3\tverifyFairness\texecution error without a verdict ("Check could not complete. Please retry."); a retry, not a sample: read the error first and, in an outage, wait for the user; then run this key alone' "$o" "the retry row quotes the error and runs the key alone, after it is read ($mode)"
    has $'HOLD\t1\tverifyTests\trepair verifyFairness first' "$o" "a stale pass waits behind the retry ($mode)"
    hasnt "unexpected check status" "$o" "an error record is not FIX ($mode)"
  done
  o=$(os next "$ID"); has "ACTIVE TARGET: verifyFairness" "$o" "the retry is the active target, for the handoff marker"
  o=$(os status "$ID"); has "-+ERROR" "$o" "status marks the record +ERROR"
  o=$(os tick "$ID"); has "NEXT: olympus.sh run-one $ID verifyFairness" "$o" "tick names the retry"
  o=$(os report "$ID"); has "fail=0 " "$o" "report: an error record is not a fail"; has "fail=[] retry=[verifyFairness]" "$o" "report lists it as a retry"
  has "3: verifyFairness=error" "$o" "report: its step reads error, not completed"
  o=$(os run-one "$ID" verifyTests --final); rc_is $? 1 "a stale pass is not certified ahead of the retry" "$o"; has "repair verifyFairness first" "$o" "says why"
  o=$(os run-phase "$ID" 4); rc_is $? 1 "the final sweep waits for the retry" "$o"
  is "$(spent)" "" "nothing spent before the retry"
  o=$(os run-one "$ID" verifyFairness --final); rc_is $? 0 "run-one --final retries the error record (refused as FIX on 8 Dec 2026)" "$o"
  is "$(spent)" "checks run-check $ID --check verifyFairness --json" "the retry alone reached the CLI"
  board72; o=$(os run-one "$ID" verifyFairness); rc_is $? 0 "run-one retries it without a flag" "$o"
  is "$(spent)" "checks run-check $ID --check verifyFairness --json" "the plain retry reached the CLI"
  board72; o=$(pc check-run "$ID" verifyFairness); rc_is $? 0 "the direct check entry retries it too" "$o"
  is "$(spent)" "checks run-check $ID --check verifyFairness --json" "once"
  # the error message is read from an output stored as a JSON string, and from the record itself
  board72 'P.dynamicChecks.verifyFairness.output = JSON.stringify(P.dynamicChecks.verifyFairness.output)'
  o=$(os next "$ID" --tsv); has $'RUN\t3\tverifyFairness\texecution error without a verdict ("Check could not complete. Please retry.")' "$o" "an output stored as a JSON string is read too"
  board72 'P.dynamicChecks.verifyFairness.output = { completed: false }; P.dynamicChecks.verifyFairness.error = "Timed out"'
  o=$(os next "$ID" --tsv); has $'RUN\t3\tverifyFairness\texecution error without a verdict ("Timed out")' "$o" "an error on the record itself is read too"
  # only a completed, not stale record is an error record: a stale one is a stale row, a not_run one never an error record
  board72 'P.dynamicChecks.verifyFairness.stale = true'
  o=$(os status "$ID"); hasnt "-+ERROR" "$o" "a stale error record is a stale row, not the active target"
  board72 'P.dynamicChecks.verifyFairness.status = "not_run"'
  o=$(os probe-one "$ID" verifyFairness); hasnt "error-record" "$o" "a not_run record is never called an error record"
  # no error message: still FIX, never fired
  board72 'P.dynamicChecks.verifyFairness.output = { completed: false }'
  o=$(os next "$ID" --tsv); has $'FIX\t3\tverifyFairness\tunexpected check status (completed/-); inspect before spending' "$o" "a completed record with no verdict and no error message stays FIX"
  o=$(os run-one "$ID" verifyFairness --final); rc_is $? 1 "and is not fired" "$o"; is "$(spent)" "" "nothing spent on it"
  # an in-flight check holds the retry
  board72 'P.dynamicChecks.verifyTests = { status: "running", stale: false, jobId: "jobverifyTests0001", output: null }'
  o=$(os next "$ID" --tsv); has $'HOLD\t3\tverifyFairness\twait for the in-flight check (verifyTests)' "$o" "an in-flight check holds the retry"
  o=$(os run-one "$ID" verifyFairness --final); rc_is $? 1 "the retry waits while a check runs" "$o"; is "$(spent)" "" "nothing spent while a check runs"
  # an earlier failure is the active target: the retry is deferred, not cleared
  board72 'P.dynamicChecks.descriptionQuality.output = { completed: true, verdict: "FAIL" }'
  o=$(os next "$ID" --tsv); has $'HOLD\t3\tverifyFairness\tactive repair is descriptionQuality' "$o" "another active target holds the retry"; has $'FIX\t1\tdescriptionQuality' "$o" "that failure reads FIX"
  o=$(os report "$ID"); has "fail=1 " "$o" "report: the FAIL counts, the error record does not"; has "fail=[descriptionQuality] retry=[verifyFairness]" "$o" "report names each"
  board72 'P.dynamicChecks.descriptionQuality.output = { completed: true, verdict: "FAIL" }; P.dynamicChecks.verifyTests.output = { completed: true, verdict: "FAIL" }'
  o=$(os report "$ID"); has "fail=2 " "$o" "report counts two fails as two"
  board72 'P.dynamicChecks.descriptionQuality.output = { completed: true, verdict: "FAIL" }'
  o=$(os run-one "$ID" verifyFairness --final); rc_is $? 1 "the deferred retry is not fired" "$o"; is "$(spent)" "" "nothing spent on the deferred retry"
  # a handoff marker that pins it keeps it runnable
  board72; printf 'ACTIVE_FAILING_TARGET: verifyFairness\n' > "$L/ws/handoff.md"
  o=$(os next "$ID" --tsv); has $'RUN\t3\tverifyFairness\tactive repair pinned in handoff.md; run only verifyFairness' "$o" "a pinned retry stays runnable"
  # a stale prerequisite locks it; that prerequisite alone runs
  board72 'P.dynamicChecks.solutionQuality.stale = true'
  o=$(os next "$ID" --tsv); has $'LOCKED\t3\tverifyFairness' "$o" "a stale prerequisite locks the retry"
  has $'RUN\t2\tsolutionQuality\tplatform prerequisite for the corrected failed check (verifyFairness); run this key alone' "$o" "and opens that prerequisite alone"; has $'HOLD\t2\trewardHacking' "$o" "its step peer is held"
  o=$(os run-one "$ID" verifyFairness --final --force); rc_is $? 1 "a locked retry is not fired, --force or not" "$o"; has "LOCKED" "$o" "says so"
  o=$(os run-one "$ID" solutionQuality); rc_is $? 0 "the prerequisite fires" "$o"
  is "$(spent)" "checks run-check $ID --check solutionQuality --json" "the prerequisite alone reached the CLI"
  # a stale error record (a push landed on it) is a missing result in the order, not a repair target
  board72 'for (const r of Object.values(P.dynamicChecks)) if (r && typeof r === "object") r.stale = true'
  o=$(os next "$ID" --final --tsv); has $'RUN\t1\tdescriptionQuality' "$o" "a stale error record does not hold Task Prompt Quality"
  hasnt "corrected failed check (verifyFairness)" "$o" "nor reads as a corrected failure"; has $'LOCKED\t3\tverifyFairness' "$o" "Test Quality keeps its place in the order"
}

# ---- 8. never without the user's own word: submit. Never at all: a new version, a backend write ---------------------
s_never() {
  READY="{$GREEN,\"trialQa\":{\"state\":\"passed\"},\"agentRows\":\"pass\"}"
  fresh "$READY"
  o=$(cli problems submit "$ID"); rc_is $? 1 "shipd-cli.mjs problems submit is refused by itself" "$o"; has "submit goes through \`olympus.sh submit $ID\` only" "$o" "says the one way"
  o=$(OLYMPUS_SUBMIT_OK=kh7someotherproblem0000000000000 cli problems submit "$ID"); rc_is $? 1 "another problem's go-ahead does not open it" "$o"; has "submit goes through" "$o" "says the one way"
  o=$(os platform problems submit "$ID"); rc_is $? 1 "olympus.sh platform problems submit is refused" "$o"; has "submit never goes through 'platform'" "$o" "says so"
  o=$(os platform problems version create "$ID"); rc_is $? 1 "olympus.sh platform problems version create is refused" "$o"; has "a version is created on the page" "$o" "says where a version is made"
  o=$(cli problems version create "$ID"); rc_is $? 1 "shipd-cli.mjs problems version create is refused" "$o"; has "create it on the page" "$o" "says to create it on the page"
  o=$(os newversion "$ID" --force); rc_is $? 1 "olympus.sh newversion is refused" "$o"; has "created on the page" "$o" "says to create it on the page"
  o=$(os platform problems version list "$ID"); rc_is $? 0 "platform problems version list still reads" "$o"; is "$(j 'map(.version)')" '[0]' "the versions"
  o=$(client 'c.mutation(api.problems.updateDraft, { problemId: ID, description: "x" })'); rc_is $? 1 "a mutation through the CLI client is refused" "$o"; has "is a direct backend write" "$o" "says why"
  o=$(client 'c.mutation("problems:submitDraft", { problemId: ID })'); rc_is $? 1 "the submit mutation too" "$o"; has "problems:submitDraft is a direct backend write" "$o" "says why"
  o=$(os submit "$ID"); rc_is $? 1 "olympus.sh submit without the user's word" "$o"; has "that is the user's word" "$o" "asks for it"
  is "$(spent)" "" "none of these reached the CLI or the quest"; is "$(get '.submitted')" "[]" "nothing was submitted"
  for b in "{$GREEN,\"trialQa\":{\"state\":\"passed_with_warnings\"},\"agentRows\":\"pass\"}" "{$GREEN,\"trialQa\":{\"state\":\"not_run\"},\"agentRows\":\"pass\"}" "{$GREEN,\"trialQa\":{\"state\":\"passed\"}}" "{$GREEN,\"trialQa\":{\"state\":\"passed\"},\"agentRows\":\"pass\",\"runs\":[{\"codename\":\"Orion\",\"status\":\"running\",\"verdict\":null}]}"; do
    fresh "$b"; o=$(OLYMPUS_USER_WORD="$ID: submit it now please" os submit "$ID"); rc_is $? 1 "submit is refused while a guard does not hold, the user's word or not" "$o"; has "submit refused" "$o" "says which guard"; is "$(spent)" "" "nothing was submitted"
  done
  fresh "$READY"; o=$(OLYMPUS_USER_WORD="$ID: submit it now please" os submit "$ID"); rc_is $? 0 "olympus.sh submit with its guards met and the user's word" "$o"
  is "$(spent)" "problems submit $ID --yes --json" "the CLI received exactly shipd problems submit <ID> --yes --json"; has "submitted: status=accepted" "$o" "the status is read back"
  has "submit it now please" "$(cat "$L/ws/fp/overrides.log" 2>/dev/null)" "the user's words are recorded"
  o=$(os gate "$ID"); rc_is $? 2 "after submit the gate reads DONE" "$o"; has "STATE: DONE" "$o" "says done"
  o=$(OLYMPUS_USER_WORD="$ID: submit it now please" os submit "$ID"); rc_is $? 0 "a second submit has nothing to do" "$o"; has "nothing to do" "$o" "says so"; is "$(spent | wc -l | tr -d ' ')" 1 "and sends nothing more"
}

# ---- 9. what the CLI has no command for: asked of the quest with the CLI's own token ----------------------------------
s_direct() {
  fresh
  o=$(pc balance "$ID"); rc_is $? 0 "prechecks.mjs balance" "$o"; has "tokens 1000/1500  (+20 at 2026-12-02T00:00:00Z)" "$o" "the balance"
  o=$(pc reeval "$ID"); rc_is $? 0 "prechecks.mjs reeval" "$o"; has "re-eval v0: eligible=false" "$o" "the re-eval offer"; has "reason=no_runs" "$o" "and its reason"
  o=$(pc config); rc_is $? 0 "prechecks.mjs config" "$o"; has "Orion (codex_cli) 16" "$o" "the quest's prices"
  o=$(pc checkorder "$ID"); rc_is $? 0 "prechecks.mjs checkorder" "$o"; has "verifySolution=blocked" "$o" "the step locks"
  o=$(cli checks artifact "$ID" verifyTests --key buildLog); rc_is $? 0 "checks artifact --key buildLog" "$o"; is "$o" "fake buildLog of verifyTests (job jobverifyTests0000)" "the check's log, fetched from where the quest pointed"
  o=$(os artifact "$ID" verifySolution testLog); rc_is $? 0 "olympus.sh artifact" "$o"; has "fake testLog of verifySolution" "$o" "another check's log"
  is "$(quest | tr '\n' '|')" "query contributorTokens:getBalance|query reEvalRuns:getReEvalOffer|query questConfig:getConfig|query runDynamicChecks:getCheckOrder|action artifactProxy:fetchArtifact|action artifactProxy:fetchArtifact|" "each one is one call to the quest"
  is "$(get '[.log[] | select(.convex) | [.url, .token]] | unique')" '[["https://fake-deploy-1.convex.cloud","test-token"]]' "every call goes to the configured deployment with the token of credentials.json"
  is "$(get '[.log[] | select(.fn == "artifactProxy:fetchArtifact")][0].args | [.jobId, .artifactKey, (.versionId | startswith("kd7"))]')" '["jobverifyTests0000","buildLog",true]' "the log is asked for by the check's own job"
  is "$(get '[.log[] | select(.fn == "reEvalRuns:getReEvalOffer") | .args.versionId] == [.problems[$id].doc.latestVersion._id]')" true "the offer is asked for the version the CLI read"
  o=$(cli checks artifact "$ID" verifyTests --key f2pTests); rc_is $? 0 "checks artifact --key f2pTests" "$o"; is "$o" "TestCounter/moves_on_change
TestCounter/still_on_same_text" "the fail-to-pass list comes off the board, not from the quest"
  o=$(cli checks artifact "$ID" rewardHacking --key buildLog); rc_is $? 1 "a check that never ran has no log" "$o"; has "has no job on this version yet" "$o" "says so"
  o=$(cli checks artifact "$ID" verifyTests --key nosuchlog); rc_is $? 1 "a log the quest does not have" "$o"; has 'the quest has no "nosuchlog"' "$o" "says so"
  o=$(cli checks artifact "$ID" bogus --key buildLog); rc_is $? 1 "an unknown check" "$o"; has "unknown check bogus" "$o" "says so"
  o=$(cli checks artifact "$ID" verifyTests); rc_is $? 1 "--key is required" "$o"; has "--key is required" "$o" "says so"
  is "$(spent)" "" "the direct reads write nothing"
  # the token goes to https://<name>.convex.cloud|site and nowhere else
  for u in "https://evil.example.com" "http://fake-deploy-1.convex.cloud" "https://fake-deploy-1.convex.cloud.evil.example" "https://fake-deploy-1.convex.cloud/x" "https://convex.cloud" "https://user@fake-deploy-1.convex.cloud"; do
    fresh; creds "$u"; o=$(pc balance "$ID"); rc_is $? 1 "the token is not sent to $u" "$o"; has "refusing to send the CLI token to $u" "$o" "the refusal names $u"; is "$(quest)" "" "no call was made to $u"
  done
  fresh; creds "https://fake-deploy-1.convex.site"; o=$(pc balance "$ID"); rc_is $? 0 "a .convex.site deployment is one of the quest's" "$o"; has "tokens 1000/1500" "$o" "the balance is read there"
  fresh; creds; o=$(SHIPD_OLYMPUS_CONVEX_URL=https://evil.example.com pc balance "$ID"); rc_is $? 0 "an override in the environment is ignored outside development" "$o"; is "$(get '[.log[] | select(.convex) | .url] | unique')" '["https://fake-deploy-1.convex.cloud"]' "the token went to the configured deployment"
  fresh; creds "https://evil.example.com"; o=$(NODE_ENV=development pc balance "$ID"); nonzero $? "NODE_ENV=development does not open the token to a host that is neither a convex one nor localhost (the CLI's own rule)" "$o"; is "$(quest)" "" "no call was made there"
  creds
  fresh; rm -f "$L/shipd/credentials.json"; o=$(pc balance "$ID"); rc_is $? 1 "no credentials file" "$o"; has "not signed in" "$o" "reads as not signed in"; has "shipd login" "$o" "and names the login"; is "$(quest)" "" "no call was made"; creds
  fresh '{"signedOut":true}'; o=$(pc balance "$ID"); rc_is $? 1 "a token the quest no longer takes" "$o"; hasnt "tokens " "$o" "prints no balance"
  # cliVersion (7 Dec 2026, again 8 Dec; gVisor #13688): the quest refuses a call without the CLI's version ("Update the Shipd CLI to
  # 0.4.3"). The refused call is made once more with the installed CLI's own version (`shipd version`, 0.4.0 here), and
  # every later call of the same process carries it; any other refusal, or the same one again, is not retried.
  vq() { get '[.log[] | select(.convex) | [.fn, (.args.cliVersion // null), .ok]]'; }
  vasked() { calls | grep -c '^version$'; }
  fresh '{"minCliVersion":"0.4.0"}'; o=$(pc balance "$ID"); rc_is $? 0 "a balance read the quest refuses for want of cliVersion" "$o"; has "tokens 1000/1500" "$o" "is answered on the second call"
  is "$(vq)" '[["contributorTokens:getBalance",null,false],["contributorTokens:getBalance","0.4.0",true]]' "refused once without cliVersion, then answered with the CLI's own version"
  is "$(vasked)" 1 "the version is asked of the CLI once"
  fresh '{"minCliVersion":"0.4.0"}'; o=$(pc check-run "$ID" descriptionQuality); rc_is $? 0 "a trigger on a quest that wants cliVersion" "$o"
  has "cli check descriptionQuality: pre-read  balance 1000  expected cost 4" "$o" "the pre-read has its balance"; has "balance 1000 -> 996, spent 4" "$o" "and the post-read its spend"
  is "$(vq)" '[["contributorTokens:getBalance",null,false],["contributorTokens:getBalance","0.4.0",true],["contributorTokens:getBalance","0.4.0",true]]' "only the first call of the process is refused: the post-read carries the version at once"
  is "$(vasked)" 1 "the version is still asked once"
  fresh '{"convexRefuse":{"contributorTokens:getBalance":"the balance is not handed to this token"}}'; o=$(pc balance "$ID"); rc_is $? 1 "another refusal" "$o"; has "the balance is not handed to this token" "$o" "is passed on"
  is "$(vq)" '[["contributorTokens:getBalance",null,false]]' "another refusal is one call, not retried"; is "$(vasked)" 0 "and the version is not asked for"
  fresh '{"minCliVersion":"0.4.3"}'; o=$(pc balance "$ID"); rc_is $? 1 "a CLI older than the quest wants" "$o"; has "Update the Shipd CLI to 0.4.3" "$o" "the quest's words are passed on"; has "sent cliVersion 0.4.0" "$o" "with the version that was sent"
  is "$(vq)" '[["contributorTokens:getBalance",null,false],["contributorTokens:getBalance","0.4.0",false]]' "refused again with the version: two calls, no third"
  is "$(spent)" "" "no refused read wrote anything"
  fresh '{"minCliVersion":"0.4.0"}'; o=$(cli checks artifact "$ID" verifyTests --key buildLog); rc_is $? 0 "a check's log on a quest that wants cliVersion (the 7 Dec 2026 refusal)" "$o"; is "$o" "fake buildLog of verifyTests (job jobverifyTests0000)" "is fetched on the second call"
  is "$(get '[.log[] | select(.fn == "artifactProxy:fetchArtifact") | [(.args.cliVersion // null), .ok]]')" '[[null,false],["0.4.0",true]]' "the action: refused once without the version, answered with it"
  is "$(vasked)" 1 "the version is asked of the CLI once"
}

# ---- 10. run artifacts: shipd runs download, one file ------------------------------------------------------------------
s_artifacts() {
  fresh "{$GREEN,\"runs\":$RUNS}"
  o=$(cli runs artifact "$ID" rd7runaaa0001 --key solutionPatch); rc_is $? 0 "runs artifact by run id" "$o"; is "$o" "diff --git a b" "the run's patch"
  has "runs download $ID --run rd7runaaa0001 --artifact solutionPatch -d " "$(calls)" "runs artifact = shipd runs download --run <id> --artifact <key> -d <dir>"
  o=$(cli runs artifact "$ID" "Vega #1" --key testLog); rc_is $? 0 "runs artifact by label" "$o"; has "new_tests_passed=False (3/5)" "$o" "the run's test log"
  o=$(cli runs artifact "$ID" rd7runaab --key testLog); rc_is $? 0 "runs artifact by id prefix" "$o"; has "new_tests_passed=False (3/5)" "$o" "the same log"
  o=$(cli runs artifact "$ID" rd7runaa --key testLog); rc_is $? 1 "a prefix two runs share is refused" "$o"; has "matches 2 run(s)" "$o" "says how many"
  o=$(cli runs artifact "$ID" nosuchrun --key testLog); rc_is $? 1 "a run that is not there" "$o"; has "matches 0 run(s)" "$o" "says so"
  o=$(cli runs artifact "$ID" rd7runaaa0001 --key bogus); rc_is $? 1 "an unknown artifact key" "$o"; has "unknown key bogus" "$o" "says so"
  o=$(cli runs artifact "$ID" rd7runaaa0001 --key testLog); rc_is $? 1 "a file the quest did not hand over" "$o"; has "was not handed over" "$o" "says so"
  case "$o" in *"not available"*|*"Nothing downloaded"*) ok ;; *) bad "the CLI's own reason is passed on, not the tail of its JSON" "$o" ;; esac
  is "$(ls "$L/tmp" | grep -c shipd-run)" 0 "the download directories are removed"
  NOVA='[{"id":"rd7runnova0001","codename":"Nova","verdict":"FAIL_MISSED_REQUIREMENT","seq":900000,"label":"Nova #1","artifacts":{"testLog":"new_tests_passed=False (4/5)\n--- FAIL: TestCounter/moves_on_change (0.00s)\n"}},{"id":"rd7runnova0002","codename":"Nova","verdict":"FAIL_MISSED_REQUIREMENT","seq":800000,"label":"Nova #2","artifacts":{"testLog":"new_tests_passed=False (2/5)\n--- FAIL: TestCounter/a (0.00s)\n--- FAIL: TestCounter/b (0.00s)\n--- FAIL: TestCounter/c (0.00s)\n"}}]'
  fresh "{$GREEN,\"runs\":$NOVA}"; mark=$(wc -l < "$FAKE_CLI_TRACE")
  o=$(os nearmiss "$ID"); has "4      5       1  TestCounter/moves_on_change" "$o" "olympus.sh nearmiss reads each run's test log through the CLI"
  is "$(tail -n +$((mark + 1)) "$FAKE_CLI_TRACE" | jq -r 'select(.argv and .argv[1] == "download") | .argv[6]' | sort | tr '\n' ' ')" "testLog testLog " "one download a run"
}

# ---- 11. OLYMPUS_READONLY=1: reads work, every write and trigger is refused before the CLI ---------------------------
s_readonly() {
  fresh "{$GREEN,$PWW}"; more test.patch
  for c in "run-one $ID verifyTests --force" "run-phase $ID 1 --force" "prechecks-run $ID --force" "scopegate-run $ID --force --early" "build-run $ID --force" "rollouts-run $ID" "reeval-run $ID" "trialqa-run $ID" "push $ID --no-shape --no-2x2" "submit $ID" "newversion $ID --force" "platform problems edit $ID --test-patch=$D/test.patch" "platform problems create --title T" "platform problems submit $ID"; do
    o=$(OLYMPUS_READONLY=1 os $c); rc_is $? 1 "a dry session refuses olympus.sh ${c%% --*}" "$o"; has "OLYMPUS_READONLY=1" "$o" "olympus.sh ${c%% --*} says why"
  done
  for c in "run $ID" "scopegate-run $ID" "build-run $ID --force" "check-run $ID verifyTests" "runs-run $ID --solver orion --evaluator orion --count 1" "trialqa-run $ID" "reeval-run $ID"; do
    o=$(OLYMPUS_READONLY=1 pc $c); rc_is $? 98 "a dry session refuses prechecks.mjs ${c%% *}" "$o"
  done
  o=$(OLYMPUS_READONLY=1 cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "the adapter itself refuses a push in a dry session" "$o"; has "OLYMPUS_READONLY=1" "$o" "says why"; has "Nothing was done" "$o" "and that nothing was done"
  o=$(OLYMPUS_READONLY=1 cli problems create --title T --json); rc_is $? 1 "the adapter refuses problems create in a dry session" "$o"; has "OLYMPUS_READONLY=1" "$o" "says why"
  o=$(OLYMPUS_READONLY=1 OLYMPUS_SUBMIT_OK="$ID" cli problems submit "$ID"); rc_is $? 1 "the adapter refuses problems submit in a dry session, go-ahead or not" "$o"; has "OLYMPUS_READONLY=1" "$o" "says why"
  o=$(OLYMPUS_READONLY=1 client 'c.action(api.runDynamicChecks.triggerDynamicCheck, { versionId: V, checkKey: "verifyTests" })'); rc_is $? 1 "the adapter refuses a trigger through the client in a dry session" "$o"; has "OLYMPUS_READONLY=1: a trigger (check verifyTests)" "$o" "and names it"
  o=$(OLYMPUS_READONLY=1 client 'c.action(api.runAgentRuns.triggerRuns, { versionId: V, configs: [{ taskAgentType: "codex_cli", evalAgentType: "codex_cli" }] })'); rc_is $? 1 "and a batch" "$o"; has "OLYMPUS_READONLY=1: a trigger (rollouts" "$o" "by name"
  o=$(OLYMPUS_READONLY=1 client 'c.action(api.reEvalRuns.triggerReEvalRuns, { versionId: V })'); rc_is $? 1 "and a re-eval" "$o"; has "OLYMPUS_READONLY=1: a trigger (reeval)" "$o" "by name"
  for c in "status $ID" "next $ID" "gate $ID" "sync $ID" "tokens $ID" "platform problems mine --json" "platform checks view $ID --json"; do o=$(OLYMPUS_READONLY=1 os $c); case $? in 0|2) ok ;; *) bad "a dry session allows the read: olympus.sh $c" "$o" ;; esac; done
  o=$(OLYMPUS_READONLY=1 pc balance "$ID"); rc_is $? 0 "a dry session allows prechecks.mjs balance" "$o"; has "tokens 1000/1500" "$o" "and prints it"
  o=$(OLYMPUS_READONLY=1 pc check-run "$ID" verifyTests --dry-run); rc_is $? 0 "a dry session allows a payload preview" "$o"; has '"checkKey": "verifyTests"' "$o" "the payload"
  is "$(spent)" "" "in a dry session no write and no trigger reached the CLI or the quest"
}

# ---- 12. options: every one is known or nothing runs; a dry run that does not exist is refused --------------------------
s_options() {
  fresh; more test.patch
  for f in "--dry-run" "--dryrun" "-n" "--json=true" "--frobnicate" "--force" "--now=1" "--description=text"; do o=$(cli problems edit "$ID" --test-patch="$D/test.patch" $f); rc_is $? 1 "problems edit $f is refused" "$o"; has "nothing was done" "$o" "problems edit $f: nothing was done"; done
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch" --title=X); rc_is $? 1 "problems edit --title is not a push of the four files" "$o"; has "pushes the four content files" "$o" "says so"
  o=$(cli problems edit "$ID" --test-patch); rc_is $? 1 "an option without its value is refused" "$o"; has "needs a value" "$o" "says so"
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch" --dry-run); has "no dry run" "$o" "an asked-for dry run is answered: there is none"
  o=$(cli checks view "$ID" --json --dry-run); rc_is $? 1 "a read with an unknown option is refused" "$o"; has "nothing was done" "$o" "says so"
  o=$(cli problems create --dry-run --title T); rc_is $? 1 "problems create --dry-run is refused" "$o"; has "nothing was done" "$o" "says so"
  o=$(cli problems mine --out x); rc_is $? 1 "an option of another command is refused" "$o"; has 'is not an option of "problems mine"' "$o" "says so"
  o=$(cli frobnicate "$ID"); rc_is $? 1 "an unknown command is refused" "$o"; has "unknown command" "$o" "says so"
  is "$(calls)" "" "nothing reached the CLI behind a bad option"
  o=$(OLYMPUS_WEB_DRY=1 cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "a session that asked for dry runs (OLYMPUS_WEB_DRY) does not push for real" "$o"; is "$(spent)" "" "and nothing was sent"
  fresh; o=$(OLYMPUS_WEB_DRY=1 pc check-run "$ID" descriptionQuality); nonzero $? "a session that asked for dry runs (OLYMPUS_WEB_DRY) does not fire a check for real" "$o"; hasnt "triggered descriptionQuality" "$o" "nor print triggered"; is "$(spent)" "" "and nothing was fired"
  fresh "{$GREEN}"
  for c in "run-one $ID descriptionQuality --dry-run" "run-one $ID descriptionQuality --dryrun" "run-phase $ID 1 --dry-run" "scopegate-run $ID --force --early --dry-run" "build-run $ID --force --dry-run" "rollouts-run $ID --dry-run" "trialqa-run $ID -n" "push $ID --dry-run" "submit $ID --dry-run"; do
    o=$(os $c); rc_is $? 1 "olympus.sh $c is refused" "$o"; has "has no dry run" "$o" "olympus.sh $c: there is no dry run"
  done
  o=$(pc check-run "$ID" descriptionQuality --dryrun); rc_is $? 1 "prechecks.mjs refuses a mistyped option" "$o"; has "unknown option --dryrun" "$o" "says so"
  o=$(pc scopegate-run "$ID" --dry-run); rc_is $? 1 "prechecks.mjs scopegate-run has no dry run" "$o"; has "has no dry run" "$o" "says so"
  for c in "web click prechecks $ID" "checks run-prechecks $ID" "runs start $ID --mix Orion:1" "image build $ID" "checks run-all $ID"; do o=$(os platform $c); rc_is $? 1 "platform does not forward: $c" "$o"; has "platform takes only" "$o" "platform $c: says what it takes"; done
  o=$(os web click prechecks "$ID"); rc_is $? 1 "olympus.sh web click is not offered" "$o"; has "usage: olympus.sh web" "$o" "says so"
  o=$(os webcheck "$ID"); rc_is $? 1 "webcheck is the website's" "$o"; has "the source is the CLI" "$o" "and says so"
  is "$(spent)" "" "nothing was fired behind any of these"
}

# ---- 13. create: shipd problems create, the new id printed ---------------------------------------------------------------
s_create() {
  B40=$(printf 'b%.0s' $(seq 40))
  fresh; o=$(cli problems create --json --title "My title" --repo https://github.com/a/b --commit "$B40" --language go --category feature_request --difficulty hard --estimated-loc 300 --github-issue-url https://github.com/a/b/issues/7 --description "A literal description."); rc_is $? 0 "create" "$o"
  is "$(j '[.problemId, (.notes | length), (.info | length)]')" '["kh7newdraft000000000000000000000",0,0]' "create returns the new id in the shape the callers read"
  is "$(get '[.log[] | select(.argv and .argv[1] == "create") | .argv[2:18]]')" "[[\"--title\",\"My title\",\"--repo\",\"https://github.com/a/b\",\"--commit\",\"$B40\",\"--language\",\"go\",\"--category\",\"feature_request\",\"--difficulty\",\"hard\",\"--estimated-loc\",\"300\",\"--issue\",\"https://github.com/a/b/issues/7\"]]" "create = shipd problems create with the CLI's own option names"
  is "$(get '.problems.kh7newdraft000000000000000000000.doc | [.title, .latestVersion.description, .latestVersion.githubCommitHash, .latestVersion.estimatedLOC]')" "[\"My title\",\"A literal description.\",\"$B40\",300]" "the draft holds the fields, the description as text"
  is "$(ls "$L/tmp" | grep -c shipd-desc)" 0 "the description's temporary file is removed"
  o=$(os platform problems mine --json); has '"title": "My title"' "$o" "the new draft is listed"
  fresh; o=$(cli problems create --title T); rc_is $? 0 "create without --json" "$o"; has "Created challenge draft kh7newdraft000000000000000000000" "$o" "prints the id"
  fresh '{"refuse":{"create":"A draft with this title already exists."}}'; o=$(cli problems create --json --title T); rc_is $? 1 "a create the quest refuses" "$o"; has "A draft with this title already exists." "$o" "in its words"; hasnt '"problemId"' "$o" "prints no id"
}

# ---- 14. one trigger or push at a time on a problem; a stamp that cannot be read ---------------------------------------------
s_lock_stamp() {
  fresh; mkdir -p "$L/home/$ID/busy.lock"; echo "$$ now" > "$L/home/$ID/busy.lock/owner"
  o=$(pc check-run "$ID" descriptionQuality); rc_is $? 1 "a trigger while another holds the problem" "$o"; has "another trigger or push" "$o" "says so"
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "a push while another holds the problem" "$o"; has "another trigger or push" "$o" "says so"; is "$(calls | grep -vcE ' (view|status|list) ')" 0 "and nothing but reads reached the CLI"
  echo "999999 then" > "$L/home/$ID/busy.lock/owner"; o=$(pc check-run "$ID" descriptionQuality); rc_is $? 0 "a lock whose owner is gone is cleared" "$o"; [ ! -d "$L/home/$ID/busy.lock" ] && ok || bad "the problem lock was left behind"
  fresh; mkdir -p "$L/home/$ID"; echo '{"ok": tr' > "$L/home/$ID/roundtrip.json"
  o=$(pc check-run "$ID" descriptionQuality); rc_is $? 1 "a stamp that cannot be read refuses the trigger" "$o"; has "cannot be read" "$o" "says so"; is "$(spent)" "" "nothing was fired"
  # the dd collector's watcher reads the platform with the old CLI: it is not started; local ingest still happens
  printf '#!/bin/sh\necho "$@" >> "%s/collector.log"\n' "$L" > "$L/bin/collector.sh"; chmod +x "$L/bin/collector.sh"; : > "$L/collector.log"
  fresh; o=$(OLYMPUS_COLLECT=1 OLYMPUS_COLLECTOR="$L/bin/collector.sh" os confirm "$ID"); rc_is $? 0 "confirm with the collector hooked" "$o"; hasnt "start" "$(cat "$L/collector.log")" "the collector's watcher is not started"; has "ingest problem $ID" "$(cat "$L/collector.log")" "local ingest still happens"
}

# ---- 15. the scripts under another path: a symlinked skills directory, a directory with a space in its name -----------------
s_paths() {
  fresh; ln -s "$SCRIPTS" "$L/link"; more test.patch
  o=$(node "$L/link/shipd-cli.mjs" checks view "$ID" --json 2>&1); rc_is $? 0 "shipd-cli.mjs run through a symlinked directory" "$o"; has '"prechecks"' "$o" "still prints the board (it must not exit 0 having done nothing)"
  is "$(node "$L/link/shipd-web.mjs" source 2>&1)" cli "shipd-web.mjs source through a symlinked directory still answers"
  o=$(node "$L/link/shipd-cli.mjs" problems edit "$ID" --test-patch="$D/test.patch" 2>&1); has "byte-identical" "$o" "a push through a symlinked directory is carried out and verified, not dropped in silence"
  o=$(cd "$L/ws" && bash "$L/link/olympus.sh" status "$ID" 2>&1 </dev/null); has "verifyTests" "$o" "olympus.sh through a symlinked directory reads the board"
  mkdir -p "$L/a b/scripts"; cp "$SCRIPTS"/*.mjs "$SCRIPTS"/*.js "$SCRIPTS"/olympus.sh "$L/a b/scripts/" 2>/dev/null
  fresh "{$GREEN}"
  o=$(cd "$L/ws" && bash "$L/a b/scripts/olympus.sh" status "$ID" 2>&1 </dev/null); has "verifyTests" "$o" "the scripts under a directory with a space in its name read the board"
  o=$(cd "$L/ws" && bash "$L/a b/scripts/olympus.sh" criteria "$ID" 2>&1 </dev/null); has "STATE: FIRST" "$o" "and criteria prints the bar there"
  o=$(cd "$L/ws" && bash "$L/a b/scripts/olympus.sh" gate "$ID" 2>&1 </dev/null); rc_is $? 0 "and the gate reads GO on a green board there" "$o"; has "ROLLOUTS: GO" "$o" "with its ROLLOUTS line"
}

# ---- 15a. the reviews of 2026-11-21, what may fire and how its outcome is read: A1 A8 A10 T3 (adapter), P9 (planner) ------------
# Two reviews of that day (the adapter and olympus.sh: findings A1-A12, T1-T11; the planner: P1-P15) each ended in a
# change. Sections 15a and 15b hold the changes the sections above do not reach; the letters are the reviews' own.
# A block marked OPEN held a check that failed when it was written: the change it belongs to stops short of it.
# Such a check stays as it is until the script is right.
s_review_fire() {
  # A1 - exit 1 from the CLI is a refusal only on evidence: the quest's own words, a balance read before and after
  #      that did not move, and no general tokens. A call cut off on the way is not known, and is treated as fired.
  fresh_transport '{"crash":{"check:verifyTests":{"exit":1,"message":"fetch failed"}},"price":{"check:verifyTests":0}}'
  o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "a trigger cut off after the quest took it (exit 1, fetch failed, no charge showing yet)" "$o"
  has "cli check verifyTests: UNKNOWN" "$o" "is an unknown outcome"; has "Treat it as fired" "$o" "to be treated as fired"; hasnt "cli check verifyTests: NOT started" "$o" "and is never called NOT started"
  is "$(get '.problems[$id].dynamicChecks.verifyTests.status')" '"running"' "the quest had in fact started it: NOT started would have been false"
  fresh_transport '{"fail":{"checks run-check":{"exit":1,"message":"fetch failed"}}}'
  o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "the same error when the quest never saw the call" "$o"; has "cli check verifyTests: UNKNOWN" "$o" "reads the same: the two cannot be told apart from here"; hasnt ": NOT started -" "$o" "so neither is called NOT started"
  # the quest's own refusal: NOT started needs both balance reads, and proves nothing when general tokens were asked for
  fresh_transport; tweak 'P.dynamicChecks.verifySolution.stale=false; delete P.dynamicChecks.solutionQuality; s.scenario.refuse={"check:solutionQuality":"Verify Solution must pass before this check can run."}'; o=$(pc check-run "$ID" solutionQuality --use-general-tokens); rc_is $? 1 "the quest's refusal when general tokens were asked for" "$o"
  has "cli check solutionQuality: UNKNOWN" "$o" "is an unknown outcome"; has "general tokens were asked for" "$o" "because the balance read is the other pool"; hasnt "cli check solutionQuality: NOT started" "$o" "not a NOT started"
  has "Verify Solution must pass before this check can run." "$o" "the quest's words are still passed on"
  # (the same refusal with a balance that cannot be read: section 6, "a refusal with an unreadable balance")
  # exit 2 = the CLI stopped before the quest was asked: NOT started, whatever else is not known
  fresh_transport '{"balanceUnreadable":true,"fail":{"checks run-check":{"exit":2,"message":"Unknown option --use-general-tokens"}}}'
  o=$(pc check-run "$ID" verifyTests --use-general-tokens); rc_is $? 1 "a trigger the CLI stopped at its own command line (exit 2)" "$o"
  has "cli check verifyTests: NOT started" "$o" "is NOT started, with no balance to read and general tokens asked for"; hasnt "UNKNOWN" "$o" "not an unknown outcome"
  hasnt "not signed in" "$o" "and a usage error that names --use-general-tokens is not taken for an expired token"
  # Through run-phase an uncertain first spend stops the phase.
  fresh_transport '{"crash":{"check:verifyTests":{"exit":1,"message":"fetch failed"}},"price":{"check:verifyTests":0}}'
  o=$(os run-phase "$ID" 1); rc_is $? 1 "run-phase over a row cut off in flight" "$o"
  has "verifyTests          OUTCOME NOT KNOWN:" "$o" "unknown outcome retained"; has "run-phase STOPPED at verifyTests" "$o" "the phase stops there"
  is "$(spent | wc -l | tr -d ' ')" 1 "the other rows did not fire"

  # A8 - an argument nobody defined never spends and never writes
  fresh; more test.patch
  o=$(os push "$ID" --no-shape --no-2x2 --check-only); rc_is $? 1 "push --check-only" "$o"; has "nothing was" "$o" "says nothing was done"
  o=$(os push "$ID" --no-shape --no-2x2 --with-docker); rc_is $? 1 "push with a mistyped option" "$o"; has "push: unknown option '--with-docker'" "$o" "names it"
  o=$(os push "$ID" --no-shape --no-2x2 deliverables/test.patch); rc_is $? 1 "push with a file name after the id" "$o"; has "unexpected argument" "$o" "says so"
  is "$(spent)" "" "none of the three pushed anything"; [ ! -f "$L/home/$ID/roundtrip.json" ] && ok || bad "a push stopped at its options writes no stamp"
  o=$(os run-one "$ID" descriptionQuality --use-general-token); rc_is $? 1 "run-one with a mistyped option" "$o"; has "unknown option or stray argument '--use-general-token'" "$o" "names it"
  o=$(os run-one "$ID" descriptionQuality verifyTests); rc_is $? 1 "run-one with a second key" "$o"; has "nothing was fired" "$o" "says nothing was fired"
  is "$(spent)" "" "neither fired anything"
  o=$(os run-one "$ID" descriptionQuality --use-general-tokens); rc_is $? 0 "run-one --use-general-tokens" "$o"; is "$(spent)" "checks run-check $ID --check descriptionQuality --use-general-tokens --json" "reaches the CLI as --use-general-tokens"
  has '-> the quest accepted it ({"jobId":"jobdescriptionQuality0001"})' "$o" "the evidence line carries a short summary of what the quest answered"
  # (the user's word and --ignore-fp are given, so that the option alone stands between the command and a batch)
  fresh "{$GREEN}"
  for a in "--frobnicate" "--count abc" "--count 0" "--count 17" "--count"; do
    o=$(OLYMPUS_USER_WORD="$ID: fire it over the pregate please" os rollouts-run "$ID" --ignore-fp $a); rc_is $? 1 "rollouts-run $a is refused" "$o"; has "nothing was fired" "$o" "rollouts-run $a: says nothing was fired"
  done
  o=$(pc runs-run "$ID" --solver orion --evaluator orion --count); rc_is $? 1 "prechecks.mjs runs-run --count with no value (it used to read as 1)" "$o"; has "--count needs a value" "$o" "says so"
  o=$(pc runs-run "$ID" --count --solver orion --evaluator orion); rc_is $? 1 "the same with the value missing before another option" "$o"; has "--count needs a value" "$o" "says so"
  o=$(pc check-run "$ID" verifyTests --use-general-tokens false); rc_is $? 1 "prechecks.mjs: an option that takes no value, given one" "$o"; has "takes no value" "$o" "says so"
  is "$(spent)" "" "no batch and no check was fired behind any of them"
  fresh; more test.patch
  o=$(os dupscan "$ID" --force --dry-run); rc_is $? 1 "dupscan --force --dry-run" "$o"; has "has no dry run" "$o" "there is no dry run"
  o=$(cli problems edit "$ID" --test-patch "$D/test.patch" "$D/solution.patch"); rc_is $? 1 "shipd-cli.mjs problems edit with a file name left over" "$o"; has "it does not take" "$o" "names what is left over"
  is "$(spent)" "" "no precheck run was fired and nothing was pushed"
  # OPEN - the same rule has not reached run-phase and dupscan --force: an option they do not have is dropped and they fire
  fresh '{"freshChecks":true,"checks":{"descriptionQuality":{"verdict":"PASS"}}}'
  o=$(os run-phase "$ID" 2 --only rewardHacking); is "$(spent)" "" "run-phase with an option it does not have (--only rewardHacking) fires nothing - it fired the whole step, solutionQuality too"
  fresh; o=$(os dupscan "$ID" --force --frobnicate); is "$(spent)" "" "dupscan --force with an option it does not have fires no precheck run"

  # A10 - a precheck run whose answer never came leaves a pending mark, and a second run waits for it
  fresh_transport '{"crash":{"prechecks":true}}'
  o=$(os prechecks-run "$ID" --force); rc_is $? 2 "a precheck run cut off in flight" "$o"; has "cli prechecks: UNKNOWN" "$o" "is an unknown outcome"; is "$(pending)" true "and leaves a pending mark"
  o=$(pc wait "$ID" --since 1 --for 15); rc_is $? 0 "the wait for it completes: the mark carries the time it was fired" "$o"; has "new run: 5/5 stages complete" "$o" "and sees the run"
  o=$(OLYMPUS_PRECHECKS_AGAIN=1 os prechecks-run "$ID" --force); rc_is $? 1 "a current precheck pass is held even after the caller previously lost its reply" "$o"
  is "$(spent | wc -l | tr -d ' ')" 1 "a fresh precheck result costs no additional charge"
  tweak 'Object.values(P.stages).forEach(x => x.stale = true)'
  o=$(os prechecks-run "$ID" --force); rc_is $? 2 "a second run within 20 minutes" "$o"; has "cli prechecks: NOT started - a precheck run was fired from here" "$o" "is refused as NOT started, and says why"
  is "$(spent | wc -l | tr -d ' ')" 1 "nothing more reached the CLI"; is "$(pending)" true "and the mark stays pending"
  tweak 's.scenario={}'
  o=$(OLYMPUS_PRECHECKS_AGAIN=1 os prechecks-run "$ID" --force); rc_is $? 0 "OLYMPUS_PRECHECKS_AGAIN=1 fires another" "$o"; is "$(spent | wc -l | tr -d ' ')" 2 "one more command"; is "$(pending)" false "and its clean answer clears the mark"
  # a run the quest refused fired nothing: no pending mark, and the mark of an earlier clean run is put back as it was
  fresh_transport '{"refuse":{"prechecks":"Not enough tokens."}}'; o=$(pc run "$ID"); rc_is $? 2 "a precheck run the quest refuses" "$o"; has "cli prechecks: NOT started" "$o" "is NOT started"; is "$(pending)" none "and leaves no mark"
  o=$(pc run "$ID"); is "$(spent | wc -l | tr -d ' ')" 2 "so the next run reaches the quest again"
  fresh_transport; o=$(pc run "$ID"); m=$(cat "$L/home/$ID/prechecks-fired.json" 2>/dev/null); tweak 'Object.values(P.stages).forEach(x => x.stale = true); s.scenario={refuse:{prechecks:"Not enough tokens."}}'; o=$(pc run "$ID")
  has '"pending":false' "$m" "a clean run's mark is not pending"; is "$(cat "$L/home/$ID/prechecks-fired.json" 2>/dev/null)" "$m" "and a refused run after it puts that mark back, its time included"
  # the 20 minutes: an older pending mark no longer holds a run back
  fresh_transport; mkdir -p "$L/home/$ID"; printf '{"at":%s,"pending":true}' "$(( ($(date +%s) - 21 * 60) * 1000 ))" > "$L/home/$ID/prechecks-fired.json"
  o=$(pc run "$ID"); rc_is $? 0 "a pending mark 21 minutes old does not refuse a run" "$o"; is "$(pending)" false "and the run's answer clears it"
  # OPEN - a run refused before the CLI was called (here: the push before it did not verify) fired nothing either, yet the
  #        mark written ahead of the call is left pending, and the prechecks are then refused for 20 minutes as "fired from here"
  fresh "{$GREEN,\"pushAlter\":{\"field\":\"testPatch\",\"how\":\"dropFinalNewline\"}}"; more test.patch; o=$(cli problems edit "$ID" $ALL4)
  o=$(pc run "$ID"); rc_is $? 2 "a precheck run after a push that did not verify" "$o"; has "did NOT round-trip" "$o" "is refused by the stamp"; hasnt "run-prechecks" "$(spent)" "and never reaches the CLI"
  is "$(pending)" none "a precheck run refused before the CLI was called leaves no pending mark"
  tweak 's.scenario={}'; o=$(cli problems edit "$ID" $ALL4); o=$(pc run "$ID"); rc_is $? 0 "once a push verifies, the prechecks fire: they are not held back 20 minutes for a run that never was" "$o"

  # T3 - on the CLI source OLYMPUS_WEB_DRY=1 (the website's dry mode) is a read-only session, in all three scripts
  fresh "{$GREEN,$PWW}"; more test.patch
  for c in "run-one $ID verifyTests --force" "run-phase $ID 1 --force" "prechecks-run $ID --force" "rollouts-run $ID" "trialqa-run $ID" "push $ID --no-shape --no-2x2" "platform problems edit $ID --test-patch=$D/test.patch" "submit $ID"; do
    o=$(OLYMPUS_WEB_DRY=1 os $c); rc_is $? 1 "OLYMPUS_WEB_DRY=1: olympus.sh ${c%% --*} is refused" "$o"; has "writes to the platform - refused" "$o" "OLYMPUS_WEB_DRY=1: olympus.sh ${c%% --*} is refused as a write in a dry session, before any other guard"
  done
  for c in "run $ID" "runs-run $ID --solver orion --evaluator orion --count 1" "trialqa-run $ID"; do
    o=$(OLYMPUS_WEB_DRY=1 pc $c); rc_is $? 98 "OLYMPUS_WEB_DRY=1: prechecks.mjs ${c%% *} is refused" "$o"
  done
  o=$(OLYMPUS_WEB_DRY=1 client 'c.action(api.runDynamicChecks.triggerDynamicCheck, { versionId: V, checkKey: "verifyTests" })'); rc_is $? 1 "OLYMPUS_WEB_DRY=1: the adapter refuses a trigger through its client" "$o"; has "OLYMPUS_WEB_DRY=1 (a dry session): a trigger (check verifyTests)" "$o" "and names it"
  o=$(OLYMPUS_WEB_DRY=1 cli problems create --title T --json); rc_is $? 1 "OLYMPUS_WEB_DRY=1: the adapter refuses problems create" "$o"; has "OLYMPUS_WEB_DRY=1 (a dry session)" "$o" "and says why"
  o=$(OLYMPUS_WEB_DRY=1 os status "$ID"); rc_is $? 0 "OLYMPUS_WEB_DRY=1: a read still works" "$o"
  is "$(spent)" "" "in a session that asked for dry runs nothing was written or fired through any of the three"

  # P9 - a batch shaped by --only / --count is the user's own: under a GO gate too it needs their word
  fresh "{$GREEN}"
  o=$(os rollouts-run "$ID" --only vega --count 2 --ignore-fp); rc_is $? 1 "rollouts-run --only vega --count 2 under a GO gate, no word" "$o"; has "fire the user's own batch (vega x2)" "$o" "asks for the user's word for that batch"
  o=$(os rollouts-run "$ID" --count 2 --ignore-fp); rc_is $? 1 "rollouts-run --count 2 under a GO gate, no word" "$o"; has "fire orion x2 where the plan says '1 Orion'" "$o" "asks for the user's word for that number"
  is "$(spent)" "" "neither fired anything"
  o=$(OLYMPUS_USER_WORD="$ID: two Vega runs first please" os rollouts-run "$ID" --only vega --count 2 --ignore-fp); rc_is $? 0 "the same with the user's word" "$o"; is "$(spent)" "runs start $ID --mix Vega:2/Orion --batch-name r1-vega --json" "fires exactly the batch they asked for"
  # OPEN - A1 through rollouts-run: a batch cut off in flight is printed as FAILED, and the filter over the trigger's words
  #        drops the one line that says not to fire it again (run-one and run-phase pass it on)
  fresh "{$GREEN,\"crash\":{\"rollouts\":{\"exit\":1,\"message\":\"fetch failed\"}},\"price\":{\"rollouts\":0}}"
  o=$(OLYMPUS_USER_WORD="$ID: fire the probe over the pregate" os rollouts-run "$ID" --ignore-fp); rc_is $? 1 "rollouts-run when the batch is cut off after the quest took it" "$o"; has "cli rollouts Orion:1/Orion: UNKNOWN" "$o" "shows the unknown outcome"
  has "Treat it as fired" "$o" "rollouts-run passes on the warning of a batch whose outcome is not known: treat it as fired, do not fire it again"
}

# ---- 15b. the reviews of 2026-11-21, what holds a write, a submit or a batch back: A3 A4 A5 A6 A9 A11 A12 (adapter), P1 (planner) ----
s_review_hold() {
  # A3 - after a push that did not verify, a field this push did not compare with a local file proves nothing about
  #      itself: only a push that compares all four (to push or to --verify-*) clears the block
  fresh "{$GREEN,\"pushAlter\":{\"field\":\"testPatch\",\"how\":\"dropFinalNewline\"}}"; more test.patch
  o=$(cli problems edit "$ID" $ALL4); rc_is $? 1 "a push whose round trip mismatched" "$o"
  tweak 's.scenario={}; s.log=[]'
  o=$(cli problems edit "$ID" --description-file="$D/Description.md"); rc_is $? 1 "a push of one field alone after it" "$o"
  has "STOP - this push verified the 1 field(s) it compared, but an earlier push" "$o" "is a STOP"; has "Test Patch      untouched" "$o" "the field that had mismatched was not compared with its file"
  is "$(jq -c '[.ok, (.bad[0] | startswith("an earlier push did not verify (Test Patch (pushed))"))]' "$L/home/$ID/roundtrip.json" 2>/dev/null)" '[false,true]' "the stamp stays not ok and keeps the field's name"
  o=$(pc check-run "$ID" verifyTests); rc_is $? 1 "the next trigger" "$o"; has "did NOT round-trip" "$o" "is still refused"
  o=$(cli problems edit "$ID" --description-file="$D/Description.md" --test-patch="$D/test.patch" --solution-patch="$D/solution.patch"); rc_is $? 1 "a push of three fields" "$o"; has "this push verified the 3 field(s) it compared" "$o" "is one short of all four: a STOP too"
  is "$(spent | grep -c '^checks run-')" 0 "no trigger reached the CLI meanwhile"
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch" --verify-description-file="$D/Description.md" --verify-solution-patch="$D/solution.patch" --verify-dockerfile="$D/Dockerfile"); rc_is $? 0 "a push that gives all four, one to push and three to verify" "$o"
  has "(4 against local files, 0 unchanged" "$o" "compares all four with local files"; is "$(stamp)" '[true,""]' "and clears the block"
  tweak 'delete P.dynamicChecks.verifyTests; P.dynamicChecks.descriptionQuality.output.verdict="PASS"'
  o=$(pc check-run "$ID" verifyTests); rc_is $? 0 "after which a trigger fires" "$o"; has "triggered verifyTests" "$o" "the check is started"
  # A12 - the push failed and the read-back failed too: both are said
  fresh '{"refuse":{"push":"The patch is over the size ceiling."},"fail":{"problems pull":{"exit":1,"message":"Server Error","after":1}}}'; more test.patch
  o=$(cli problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "a push that was refused and whose read-back failed as well" "$o"
  has "The patch is over the size ceiling." "$o" "the push's own error is not lost"; has "the read-back failed too" "$o" "beside the read-back's"; is "$(stamp)" '[false,"a push started and has not been verified"]' "and the stamp reads not verified"

  # A4 - `platform problems edit` is a push and is guarded like one
  E="platform problems edit $ID --test-patch=$D/test.patch"
  fresh "{$GREEN,\"runs\":[{\"codename\":\"Orion\",\"status\":\"running\",\"verdict\":null}]}"; more test.patch
  o=$(os $E); rc_is $? 1 "platform problems edit with a run in flight" "$o"; has "1 run(s) in flight" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh '{"locked":true}'; more test.patch; o=$(os $E); rc_is $? 1 "platform problems edit on a locked version" "$o"; has "this version is LOCKED" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh '{"status":"submitted"}'; more test.patch; o=$(os $E); rc_is $? 1 "platform problems edit on a submitted problem" "$o"; has "submitted / accepted (DONE)" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh "{$GREEN,\"trialQa\":{\"state\":\"passed\"}}"; more test.patch; o=$(os $E); rc_is $? 1 "platform problems edit over a passed Trial QA" "$o"; has "Trial QA reads 'passed'" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh '{"fail":{"problems view":{"exit":1,"message":"Server Error"}}}'; more test.patch; o=$(os $E); rc_is $? 1 "platform problems edit when the problem cannot be read" "$o"; has "the problem could not be read" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh; printf 'FROM scratch\nWORKDIR /srv\n' > "$D/Dockerfile"
  o=$(os platform problems edit "$ID" --dockerfile="$D/Dockerfile"); rc_is $? 1 "platform problems edit --dockerfile on a board whose image is built" "$o"; has "the Dockerfile is frozen" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  # ... and `problems create` does not make a second draft of the same title (a draft cannot be deleted)
  o=$(cli problems create --json --title "  cli   TEST draft "); rc_is $? 1 "problems create with the title of a draft the user already has (case and spacing aside)" "$o"
  has "already carry this title ($ID draft)" "$o" "names the draft to use"; hasnt '"problemId"' "$o" "prints no id"; is "$(spent)" "" "and nothing was created"
  o=$(OLYMPUS_CREATE_AGAIN=1 cli problems create --json --title "CLI test draft"); rc_is $? 0 "OLYMPUS_CREATE_AGAIN=1 lets it through" "$o"; is "$(spent)" "problems create --title CLI test draft --json" "one create reached the CLI"
  o=$(cli problems create --json --title "An older draft"); rc_is $? 0 "the title of a problem that is finished (accepted) is free" "$o"
  fresh; N=kh7newdraft000000000000000000000
  o=$(os platform problems create --json --title "A new ask"); rc_is $? 0 "olympus.sh platform problems create" "$o"; is "$(j '.problemId')" "\"$N\"" "prints the new draft's id"
  o=$(os platform problems create --json --title "A new ask"); rc_is $? 1 "the same create a second time" "$o"; has "already carry this title ($N draft)" "$o" "is refused, naming the first"
  is "$(get '[.problems | keys[] | select(startswith("kh7newdraft"))] | length')" 1 "and there is one draft, not two"
  # the fresh draft has no image yet: all four files go through, the Dockerfile with them
  o=$(os platform problems edit "$N" --description-file="$D/Description.md" --dockerfile="$D/Dockerfile" --test-patch="$D/test.patch" --solution-patch="$D/solution.patch"); rc_is $? 0 "platform problems edit on a fresh draft with no image, all four files" "$o"
  has "all 4 fields byte-identical on the read-back (4 against local files" "$o" "is pushed and verified"
  is "$(spent | tail -1)" "problems push $N --description-file $D/Description.md --dockerfile-file $D/Dockerfile --test-patch-file $D/test.patch --solution-patch-file $D/solution.patch --json" "one push, the Dockerfile in it"

  # A5 - a read that failed is never "nothing there": the push and the gate stop
  fresh '{"fail":{"problems view":{"exit":1,"message":"Server Error"}}}'; more test.patch
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "olympus.sh push when the problem cannot be read" "$o"; has "push refused: the problem could not be read" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh '{"fail":{"runs list":{"exit":1,"message":"Server Error","after":1}}}'; more test.patch
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "olympus.sh push when the runs cannot be read" "$o"; has "the runs could not be read, so it is not known whether a run is in flight" "$o" "says so"; is "$(spent)" "" "nothing was sent"
  fresh "{$GREEN,\"fail\":{\"problems view\":{\"exit\":1,\"message\":\"Server Error\"}}}"
  o=$(os gate "$ID"); rc_is $? 1 "gate when the problem cannot be read" "$o"; has "the problem could not be read" "$o" "says so"; hasnt "STATE:" "$o" "judges nothing"; hasnt "ROLLOUTS:" "$o" "and gives no GO and no HOLD"

  # A11 - the go-ahead for a submit is a one-time word olympus.sh leaves in a file: the variable alone opens nothing
  READY="{$GREEN,\"trialQa\":{\"state\":\"passed\"},\"agentRows\":\"pass\"}"; W="$L/home/$ID/submit-ok"
  fresh "$READY"; mkdir -p "$L/home/$ID"
  o=$(OLYMPUS_SUBMIT_OK="$ID" cli problems submit "$ID"); rc_is $? 1 "OLYMPUS_SUBMIT_OK=<the id> with no one-time file" "$o"; has "submit goes through" "$o" "is refused"
  echo "word-1" > "$W"; node -e 'const fs = require("fs"), t = Date.now() / 1000 - 180; fs.utimesSync(process.argv[1], t, t)' "$W"
  o=$(OLYMPUS_SUBMIT_OK=word-1 cli problems submit "$ID"); rc_is $? 1 "the right word in a file older than two minutes" "$o"; has "submit goes through" "$o" "is refused"; [ ! -e "$W" ] && ok || bad "an old word is used up by the attempt"
  echo "word-2" > "$W"; o=$(OLYMPUS_SUBMIT_OK="$ID" cli problems submit "$ID"); rc_is $? 1 "a fresh file whose word is not the variable's" "$o"; [ ! -e "$W" ] && ok || bad "a word that did not match is used up too: a second guess finds no file"
  : > "$W"; o=$(cli problems submit "$ID"); rc_is $? 1 "an empty file and no variable do not match each other" "$o"; [ ! -e "$W" ] && ok || bad "an empty file is removed as well"
  is "$(spent)" "" "none of them reached the CLI"; is "$(get '.submitted')" "[]" "and nothing was submitted"

  # A6 - a submit the platform verifies first is not a submit yet
  fresh "${READY%\}},\"submitVerifies\":true}"; more test.patch
  o=$(OLYMPUS_USER_WORD="$ID: submit it now please" os submit "$ID"); rc_is $? 0 "olympus.sh submit when the platform starts its own verification" "$o"
  has "NOT SUBMITTED YET" "$o" "says it is not submitted yet"; hasnt "submitted:" "$o" "and reports no submit"; is "$(spent)" "problems submit $ID --yes --json" "the one command was sent"
  is "$(get '[.submitted, .problems[$id].doc.status, .problems[$id].doc.latestVersion.isLocked]')" '[[],"draft",false]' "the quest still holds an unlocked draft"; [ ! -e "$W" ] && ok || bad "olympus.sh submit's one-time word is used up by its one submit"
  o=$(os gate "$ID"); rc_is $? 2 "gate while the submission is being verified" "$o"; has "STATE: SUBMIT (verifying)" "$o" "reads SUBMIT (verifying)"; has "ROLLOUTS: HOLD" "$o" "a HOLD"; has "Building the delivery image" "$o" "with the step the platform is at"
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 1 "a push meanwhile" "$o"; has "push while the platform is verifying the submission of $ID (status verifying): an edit cancels the pending submission: that is the user's word" "$o" "needs the user's word, and says what it would cancel"
  o=$(os platform problems edit "$ID" --test-patch="$D/test.patch"); rc_is $? 1 "platform problems edit meanwhile" "$o"; has "push while the platform is verifying the submission of $ID (status verifying)" "$o" "needs it too, for the same reason"
  o=$(OLYMPUS_USER_WORD="$ID: push the fix and cancel the submission" os push "$ID" --no-shape --no-2x2); rc_is $? 1 "with the user's word the push passes that guard and meets the next one" "$o"; has "Trial QA reads 'passed'" "$o" "the freeze over a passed Trial QA"
  is "$(spent | wc -l | tr -d ' ')" 1 "nothing but the one submit was sent"
  # OPEN - nothing stops a second submit while the first is being verified: tick and report still name submit as the next
  #        command (below), and submit sends it. (This call and the one marked the same way further down keep a trace of
  #        their own: each is judged on its own line, and the whole-run count of submits stays that of the sanctioned ones.)
  o=$(FAKE_CLI_TRACE="$L/apart.jsonl" OLYMPUS_USER_WORD="$ID: submit it now please" os submit "$ID"); is "$(spent | wc -l | tr -d ' ')" 1 "a second olympus.sh submit while the first is being verified sends nothing more"
  FULLRUNS='[{"codename":"Orion","verdict":"PASS_LEGITIMATE","seq":300000},{"codename":"Orion","seq":310000},{"codename":"Orion","seq":320000},{"codename":"Orion","seq":330000},{"codename":"Vega","seq":200000},{"codename":"Vega","seq":210000},{"codename":"Vega","seq":220000},{"codename":"Vega","seq":230000}]'
  fresh "{$GREEN,\"runs\":$FULLRUNS,\"trialQa\":{\"state\":\"passed\"},\"agentRows\":\"pass\",\"submitVerification\":{\"status\":\"verifying\",\"progressStep\":\"Building the delivery image\"}}"
  o=$(os tick "$ID"); has "plan=FULL" "$o" "tick on a board that is ready, its submission being verified"; hasnt "NEXT: olympus.sh submit" "$o" "tick does not name submit as the next command while the platform is verifying the submission"
  # a verification that ended without a submit: the platform's reason is told, and nothing is fired
  fresh "${READY%\}},\"submitVerification\":{\"status\":\"failed\",\"failureSummary\":\"The delivery image did not build.\"}}"
  o=$(os gate "$ID"); rc_is $? 2 "gate after the verification failed" "$o"; has "STATE: SUBMIT (verification failed)" "$o" "says it failed"; has "The delivery image did not build." "$o" "in the platform's words"; has "ROLLOUTS: HOLD" "$o" "a HOLD: the user decides"
  # OPEN - the CLI's own list of what a verification reads (dist/model.d.ts of 0.4.0) is verifying | submitted | failed |
  #        voided | errored. The last two are over, like failed (the CLI prints "Not submitted. Fix the draft and submit
  #        again." for all three); here both are read as still verifying: a HOLD that never ends, and a push that asks for
  #        the user's word over a submission that is no longer pending.
  fresh "${READY%\}},\"submitVerification\":{\"status\":\"errored\",\"failureSummary\":\"The verifier stopped with an error.\"}}"
  o=$(os gate "$ID"); hasnt "STATE: SUBMIT (verifying)" "$o" "gate: a verification that reads errored is over - it is not reported as still verifying"
  fresh "${READY%\}},\"submitVerification\":{\"status\":\"voided\"}}"
  o=$(os gate "$ID"); hasnt "STATE: SUBMIT (verifying)" "$o" "gate: a verification that reads voided is over - it is not reported as still verifying"
  fresh '{"submitVerification":{"status":"voided"}}'; more test.patch
  o=$(os push "$ID" --no-shape --no-2x2); rc_is $? 0 "a push to a draft whose verification was voided needs no word about a pending submission" "$o"
  # OPEN - submit takes the id and nothing else, and drops what follows in silence: an option of the real `shipd problems
  #        submit` (--include-coauthorship, --as) never reaches the CLI and the one irreversible step goes out without it
  fresh "$READY"; o=$(FAKE_CLI_TRACE="$L/apart.jsonl" OLYMPUS_USER_WORD="$ID: submit it now please" os submit "$ID" --include-coauthorship)
  is "$(spent)" "" "olympus.sh submit with an option it does not have sends nothing"

  # P1 - the platform's own rows: one that no run repairs (fair) reads fail -> no plan and no batch, --more or not
  SROWS='{"id":"solvable","label":"Solvable","status":"pass"},{"id":"codenameCoverage","label":"Rollouts on Orion and Vega","status":"pending"},{"id":"orionPassRate","label":"Orion rarely solves it","status":"pending"},{"id":"passSequenceLength","label":"Long Orion runs","status":"pass"},{"id":"noCheating","label":"No cheating","status":"pass"},{"id":"noEnvBlocker","label":"No environment blocker","status":"pass"}'
  fresh "{$GREEN,\"runs\":$RUNS,\"criteriaRows\":[$SROWS,{\"id\":\"fair\",\"label\":\"Fair\",\"status\":\"pass\"}]}"
  o=$(os gate "$ID"); rc_is $? 0 "gate with the server's rows agreeing and none failing" "$o"; has "ROLLOUTS: GO - 3 Orion now" "$o" "is GO, as it is without them"
  fresh "{$GREEN,\"runs\":$RUNS,\"criteriaRows\":[$SROWS,{\"id\":\"fair\",\"label\":\"Fair\",\"status\":\"fail\",\"detail\":\"Orion #1 flagged a hidden test as unfair\"}]}"
  o=$(os gate "$ID"); rc_is $? 2 "gate on the same board with its fair row failing" "$o"; has "ROLLOUTS (BOARD_HOLD" "$o" "reads BOARD_HOLD"; has "Orion #1 flagged a hidden test as unfair" "$o" "with the row's own detail"; hasnt "ROLLOUTS: GO" "$o" "and no GO"
  o=$(os rollouts-run "$ID"); rc_is $? 1 "rollouts-run over it" "$o"; has "the gate is HOLD" "$o" "is refused at the gate"
  o=$(OLYMPUS_USER_WORD="$ID: one more Orion run please" os rollouts-run "$ID" --more --only orion --count 1 --ignore-fp); rc_is $? 1 "rollouts-run --more over it, the user's word given" "$o"; has "refused, --more included" "$o" "is refused all the same"
  is "$(spent)" "" "no run was bought on a board the platform has already failed"
  # P9 - ... and --more does not reach past a hold no batch can lift: an Orion solve under 256K fails the length row for good
  fresh "{$GREEN,\"runs\":[{\"codename\":\"Orion\",\"verdict\":\"PASS_LEGITIMATE\",\"seq\":200000}]}"
  o=$(OLYMPUS_USER_WORD="$ID: one more Orion run please" os rollouts-run "$ID" --more --only orion --count 1 --ignore-fp); rc_is $? 1 "rollouts-run --more over a short Orion solve, the user's word given" "$o"
  has "refused, --more included: an Orion solving run is under 256K" "$o" "is refused: no batch of any model can pass the row on this version"; is "$(spent)" "" "and nothing was fired"

  # A9 - the token goes to https://<name>.convex.cloud|site in every mode: NODE_ENV=development opens no other host
  fresh
  for u in "http://localhost:3210" "http://fake-deploy-1.convex.cloud" "https://localhost:3210"; do
    creds "$u"; o=$(NODE_ENV=development pc balance "$ID"); rc_is $? 1 "in development mode the token is not sent to $u" "$o"; has "refusing to send the CLI token to $u" "$o" "the refusal names $u"; is "$(quest)" "" "no call was made to $u"
  done
  creds; o=$(NODE_ENV=development SHIPD_OLYMPUS_CONVEX_URL=https://evil.example.com pc balance "$ID"); rc_is $? 0 "in development mode an address in the environment is not read" "$o"
  is "$(get '[.log[] | select(.convex) | [.url, .token]] | unique')" '[["https://fake-deploy-1.convex.cloud","test-token"]]' "the token went to the configured deployment and nowhere else"
  rm -f "$L/shipd/config-olympus.json"; o=$(NODE_ENV=development SHIPD_OLYMPUS_CONVEX_URL=https://evil.example.com pc balance "$ID"); rc_is $? 1 "with no cached address the quest is asked, and only at https://shipd.ai" "$o"
  has "only https://shipd.ai is asked" "$o" "any other address is refused"; is "$(quest | wc -l | tr -d ' ')" 1 "and no call followed"; creds
  # ... and it is the CLI's own binary that is run: SHIPD_CLI is that program or an error, and a program that merely
  #     answers `version` like the CLI does not come before the npm package on PATH
  fresh; o=$(SHIPD_CLI="$T/bin-helper/shipd" PATH="$T/npm/bin:$PATH" cli checks view "$ID" --json); rc_is $? 1 "SHIPD_CLI naming a program that is not the CLI, with the CLI itself on PATH" "$o"
  has "is not the shipd CLI" "$o" "is an error that says so"; is "$(calls)" "" "and the CLI on PATH is not run in its place"
  mkdir -p "$L/imp"; printf '#!/bin/sh\n[ "$1" = version ] && { echo 9.9.9; exit 0; }\necho "$*" >> "%s/impostor.calls"\nexit 0\n' "$L" > "$L/imp/shipd"; chmod +x "$L/imp/shipd"
  is "$(SHIPD_CLI= PATH="$L/imp:$T/npm/bin:$T/tools:/usr/bin:/bin" MOD="$SCRIPTS/shipd-cli.mjs" node --input-type=module -e 'import { pathToFileURL } from "node:url"; const m = await import(pathToFileURL(process.env.MOD).href); console.log(m.cliBin())' finder 2>&1)" "$T/npm/bin/shipd" "the CLI finder takes the npm package over an earlier program on PATH that only answers version"
  [ ! -s "$L/impostor.calls" ] && ok || bad "the program that is not the CLI was run with more than version" "$(cat "$L/impostor.calls")"
}

# ---- 15c. the fp/ files a read writes: in the problem's workspace only -------------------------------------------------------------
s_ws_writes() {
  # gVisor #5270, 9 Dec 2026: a read run from the repository root (another problem's deliverables/ and handoff.md, OLYMPUS_WS
  # unset) wrote fp/dq-rolls.tsv there. OLYMPUS_WS names the workspace; without it the current directory must be one, and
  # not another problem's. Inside the problem's workspace nothing changes.
  from() { local d="$1"; shift; (cd "$d" && bash "$SCRIPTS/olympus.sh" "$@" 2>&1 </dev/null); }
  local E="$L/away" R="$L/root" W="$L/ws" other; other="kh7$(printf '%029d' 7)"
  fresh; rm -rf "$E" "$R" "$W/fp"; mkdir -p "$E" "$R/deliverables"; printf '**Problem ID** `%s`\n' "$other" > "$R/handoff.md"
  o=$(from "$E" status "$ID"); rc_is $? 0 "status from a directory that is not a workspace" "$o"
  [ ! -e "$E/fp" ] && ok || bad "status outside a workspace created fp/ there" "$(ls -R "$E")"
  has "fp/dq-rolls.tsv not written: $E is not a workspace" "$o" "says the row was not written, and why"; has "Set OLYMPUS_WS" "$o" "and names OLYMPUS_WS"
  o=$(from "$R" status "$ID"); [ ! -e "$R/fp" ] && ok || bad "status from another problem's workspace created fp/ there" "$(ls -R "$R/fp")"
  has "$R/handoff.md names another problem, not $ID" "$o" "another problem's handoff.md is not this problem's workspace"
  o=$(from "$R" status "$ID"); hasnt "dq-rolls.tsv not written" "$o" "the note is printed once for a row, not on every read"
  o=$(from "$W" status "$ID"); is "$(wc -l < "$W/fp/dq-rolls.tsv" 2>/dev/null | tr -d ' ')" 1 "in the workspace the row is written"; hasnt "not written" "$o" "with no note"
  printf '**Problem ID** `%s`\n' "$ID" > "$W/handoff.md"; rm -rf "$W/fp"
  o=$(from "$W" status "$ID"); is "$(wc -l < "$W/fp/dq-rolls.tsv" 2>/dev/null | tr -d ' ')" 1 "a workspace whose handoff.md names the problem is written as before"
  rm -rf "$W/fp"; o=$(OLYMPUS_WS="$W" from "$E" status "$ID")
  is "$(wc -l < "$W/fp/dq-rolls.tsv" 2>/dev/null | tr -d ' ')" 1 "OLYMPUS_WS names the workspace from anywhere"; [ ! -e "$E/fp" ] && ok || bad "OLYMPUS_WS set and fp/ made in the current directory" "$(ls -R "$E")"
  # the testLog cache of nearmiss / closest / failmap: outside the workspace it is kept in /tmp
  rm -rf "$W/fp"; o=$(from "$E" nearmiss "$ID"); [ ! -e "$E/fp" ] && ok || bad "nearmiss outside a workspace created fp/ there" "$(ls -R "$E")"
  has "the testLog cache is kept in /tmp/olympus-nearmiss-$ID.tsv" "$o" "says where the cache went"; has "Set OLYMPUS_WS" "$o" "and names OLYMPUS_WS"
  o=$(from "$W" nearmiss "$ID"); [ -f "$W/fp/nearmiss.tsv" ] && ok || bad "nearmiss in the workspace keeps fp/nearmiss.tsv" "$o"; hasnt "testLog cache is kept in" "$o" "with no note"
  is "$(spent)" "" "none of these fired anything"
}

# ---- the lanes -----------------------------------------------------------------------------------------------------------------
lane() {  # lane <n> <section>...: the sections in order in world <n>; the FAIL lines and the count go to a file of its own
  local n="$1" s t0; shift
  ( world "$n"
    for s in "$@"; do t0=$(date +%s); "$s"; echo "@T lane $n  $(( $(date +%s) - t0 ))s  $s"; done
    echo "@@ $pass $failn" ) > "$T/lane$n.out" 2>&1
}
LANES="1 2 3 4 5 6"
if [ "${CLI_SH_SERIAL:-0}" = 1 ]; then
  lane 1 s_standin s_source s_reads s_drivers s_failed_read
  lane 2 s_push s_push_driver s_locks
  lane 3 s_triggers s_trigger_outcomes s_never s_direct
  lane 4 s_rollouts s_trialqa_report s_trialqa_refunded s_trialqa_reeval s_artifacts s_readonly s_options s_create s_lock_stamp s_paths
  lane 5 s_review_fire s_error_record s_ws_writes
  lane 6 s_review_hold
else
  lane 1 s_standin s_source s_reads s_drivers s_failed_read &
  lane 2 s_push s_push_driver s_locks &
  lane 3 s_triggers s_trigger_outcomes s_never s_direct &
  lane 4 s_rollouts s_trialqa_report s_trialqa_refunded s_trialqa_reeval s_artifacts s_readonly s_options s_create s_lock_stamp s_paths &
  lane 5 s_review_fire s_error_record s_ws_writes &
  lane 6 s_review_hold &
  wait
fi
for n in $LANES; do
  grep -v '^@[@T] ' "$T/lane$n.out"
  [ "${CLI_SH_TIMES:-0}" = 1 ] && grep '^@T ' "$T/lane$n.out" | cut -c4-
  read -r _ p f <<< "$(grep '^@@ ' "$T/lane$n.out" | tail -1)"
  case "${p:-}${f:-}" in ''|*[!0-9]*) bad "lane $n did not finish: its sections after the last line above never ran" "$(tail -5 "$T/lane$n.out")" ;; *) pass=$((pass + p)); failn=$((failn + f)) ;; esac
done

# ---- 16. over the whole run: what must never have happened ---------------------------------------------------------------------
cat "$T"/lane*/trace.jsonl > "$T/trace.jsonl" 2>/dev/null
ALLC=$(jq -r 'select(.argv) | .argv | join(" ")' "$T/trace.jsonl")
[ "$(printf '%s\n' "$ALLC" | grep -c .)" -gt 300 ] && ok || bad "the trace of the whole run is missing or short: the checks below would pass on nothing" "$(printf '%s\n' "$ALLC" | wc -l)"
hasnt "run-all" "$ALLC" "no path ever called shipd checks run-all"; hasnt "--preset" "$ALLC" "no path ever started a preset"
hasnt "runs cancel" "$ALLC" "no path ever cancelled a run"; hasnt "image cancel" "$ALLC" "no path ever cancelled a build"
is "$(printf '%s\n' "$ALLC" | grep -cE '^(login|logout|update)')" 0 "shipd login, logout and update are the user's to run: never called"
is "$(printf '%s\n' "$ALLC" | grep -c '^problems submit')" 2 "problems submit ran twice in the whole suite, the two times the user's word was given with nothing pending: the submit of section 8, and the one the quest answers with its own verification (15b)"
is "$(jq -r 'select(.convex) | .url' "$T/trace.jsonl" | sort -u | tr '\n' ' ')" "https://fake-deploy-1.convex.cloud https://fake-deploy-1.convex.site " "every call to the quest, answered or not, went to the configured deployment: no other host was ever handed the token"
is "$(jq -r 'select(.convex == "mutation") | .fn' "$T/trace.jsonl" | wc -l | tr -d ' ')" 0 "no mutation ever reached the quest"
is "$(jq -r 'select(.convex and .ok) | .token' "$T/trace.jsonl" | sort -u)" "test-token" "every call the quest answered carried the CLI's token"
is "$(jq -r 'select(.argv) | .env.SHIPD_NO_UPDATE_CHECK' "$T/trace.jsonl" | sort -u)" "1" "every CLI call ran with the update check off"
is "$(jq -r 'select(.argv) | .env.SHIPD_HOME' "$T/trace.jsonl" | sed 's|/lane[0-9]*/shipd$|/lane/shipd|' | sort -u)" "$T/lane/shipd" "every CLI call ran on the test's own SHIPD_HOME"
for n in $LANES; do
  [ ! -s "$T/lane$n/helper.calls" ] && ok || bad "the browser helper was run on the CLI source (lane $n)" "$(cat "$T/lane$n/helper.calls")"
  [ ! -s "$T/lane$n/olympus.calls" ] && ok || bad "the old olympus CLI was run (lane $n)" "$(cat "$T/lane$n/olympus.calls")"
  [ ! -e "$T/lane$n/userhome/.shipd" ] && [ ! -e "$T/lane$n/userhome/.olympus-web" ] && ok || bad "something was written under HOME instead of SHIPD_HOME / OLYMPUS_WEB_HOME (lane $n)" "$(ls -la "$T/lane$n/userhome")"
done

echo "cli.sh: $pass passed, $failn failed"
[ "$failn" = 0 ]
