#!/usr/bin/env bash
# olympus.sh — one action per command, for the Olympus quality-check loop.
#
# SINCE 2026-11-21 THE PLATFORM IS REACHED THROUGH THE NEW CLI: `shipd` (npm @shipd-ai/cli). The old
# `olympus` CLI is gone. Every platform call of this script goes through _cli -> scripts/shipd-cli.mjs
# -> `shipd`, and prechecks.mjs reads and triggers the same way. The website (scripts/shipd-web.mjs,
# the browser helper) is the FALLBACK, used only when the user says so: `olympus.sh source web`.
# See "the data source" below, `olympus.sh source`, references/shipd-cli.md and references/web-map.md.
#
# THE PROBE RULE — this script enforces it, do not work around it.
#   Before re-running any check, probe it. Its current state dictates the next action:
#     running / pending   -> WAIT.  Do not trigger. `olympus.sh wait <ID>`
#     completed, stale    -> RUN.   Its verdict is out of date, so a re-run is meaningful.
#     failed / no verdict -> RUN.   An error record (timeout, "Check could not complete") is
#                                   not a verdict; re-running it is a retry, not a sample.
#     completed, NOT stale-> PUSH.  Its verdict already describes the live version.
#                                   Re-running it burns a cycle and returns the same answer.
#                                   Push your local changes first; that marks it stale.
#   THE LOCKS (the platform's, since 2026-11-17; references/platform-v4.md sections 1-2): the Scope
#   Gate and the image unlock the quality checks; verifySolution unlocks step 2 (solutionQuality,
#   rewardHacking); solutionQuality unlocks step 3 (verifyFairness). A row that would fire behind a
#   prerequisite that is not a fresh PASS probes LOCKED and is never fired: --force does not lift it.
#   TOKEN RULE: a check that reads completed / PASS / not-stale is DONE. Never re-fire it
#   "to be sure" — every trigger costs platform tokens. `checklist` is the ledger. But the
#   rollout gate needs EVERY quality check fresh, so a stale PASS is a RUN, not DONE.
#   STALENESS LAGS THE PUSH: _problemLastDraftEditedAt moves 2-3 min after `problems edit`;
#   `status` prints its age. Read stale flags only once it has stopped moving. (The boards read on
#   2026-11-17 carry no such timestamp: there the stale flags are read as they stand.)
#
# Requires: the shipd CLI (npm install -g @shipd-ai/cli; SHIPD_CLI=/path/to/shipd for an unusual install),
# node, jq. `shipd login` is the user's to run (the author token lasts 7 days).

set -uo pipefail

# ---------------------------------------------------------------- internals --

# THREE STEPS, as the platform runs the quality checks since 2026-11-17 (criteria v4;
# references/platform-v4.md section 2). A step opens only when its prerequisite reads a fresh PASS,
# and the steps get more expensive as they go, so nothing is fired behind a prerequisite that is
# failing, stale or still running. Intake comes first: `intake` reads prechecks + Scope Gate + image
# in one call; `prechecks-run`, `scopegate-run`, `build-run` drive them (all spend tokens). The
# Scope Gate and the image lock every quality check; only then does `probe` tell you which ones you
# are allowed to fire.
#   1  starts right away                    verifyTests verifySolution verifyFlakiness descriptionQuality   0.5 + 0.5 + 0.5 + 4
#   2  after verifySolution, fresh PASS     solutionQuality rewardHacking                                   12 + 2
#   3  after solutionQuality, fresh PASS    verifyFairness (the portal calls it Test Quality)               12
#   4  FINAL: certify a required stale or missing row on frozen inputs, then read its result.
#   Then `gate`: prechecks, Scope Gate, image and the seven keys fresh and green -> pregate ->
#   rollouts-run (the probe: 1 Orion; Orion to 4; since 9 Dec 2026 Vega only when Orion has no solve, one at a time to the first Vega solve - Nova is not judged and not run) -> the local review of every
#   graded run (replay, the shadow panel, failmap) -> trialqa-gate -> trialqa-run -> PASSED ->
#   submit = accepted and paid.
# Read results independently and stop spending on the remaining rows when a check fails.
STEP1=(verifyTests verifySolution verifyFlakiness descriptionQuality)
STEP2=(solutionQuality rewardHacking)
STEP3=(verifyFairness)
# The seven keys of the catalogue, in step order.
QUALITY_KEYS=(verifyTests verifySolution verifyFlakiness descriptionQuality solutionQuality rewardHacking verifyFairness)

# THE FACT MAP — what a push stales. This is the pre-v4 measurement (before 17 Nov 2026) with the
# removed checks taken out: plan pushes and re-runs from it; when the platform's own stale flag
# disagrees, the platform wins.
#   ANY push                  -> prechecks + scopeGate (recapture: prechecks-run THEN scopegate-run,
#                                once per batch of pushes, after the last edit; the checks unlock
#                                when the gate has passed and stay open while that pass is stale -
#                                the rollout gate and submit want it fresh) + EVERY rollout run, every agent*
#                                readiness criterion and Trial QA (runs are version-bound)
#   Description.md only       -> descriptionQuality verifyFairness solutionQuality
#                                (the three verifiers stay fresh)
#   solution.patch            -> verifySolution verifyFlakiness solutionQuality
#                                (verifyTests sometimes survives - read the flag). A stale
#                                verifySolution locks step 2 again, a stale solutionQuality step 3
#   test.patch                -> EVERYTHING (the image survives)
#   Dockerfile                -> the image: the whole board blocks behind a rebuild (build-run)
#   rewardHacking             -> unmeasured on v4 - the board's stale flag is the truth
#   second order              -> a precheck run recaptures f2p/p2p and can re-stale quality
#                                checks; new rollouts stale Trial QA. The platform's stale flag WINS.
#
# Repair a corrected failure one check at a time. If the platform locks it behind
# a stale prerequisite, refresh just that prerequisite. Hold other stale passes until
# final certification on frozen inputs. Fresh passes and in-flight jobs never repeat.
FACTMAP_DESC=(descriptionQuality verifyFairness solutionQuality)
FACTMAP_SOL=(verifySolution verifyFlakiness solutionQuality)

# Removed from the platform on 2026-11-17 (references/platform-v4.md section 2). A record of one of
# these may still sit on an old board: it is history - listed GONE, never fired, never a blocker.
RETIRED_KEYS=(taskQuality environmentQuality autoReview verifyBuild crossRunAnalysis verifierIncompleteness)
RETIRED_NOTE="was removed from the platform on 2026-11-17 (references/platform-v4.md section 2)"

# Live check keys on this board, object-valued only (the map also holds metadata: scalars, and
# `_`-prefixed entries such as the admin overrides `_<key>Overridden`).
live_keys() {
  jq -r '(.checks.dynamicChecks // .dynamicChecks) | to_entries[]
         | select(.value|type=="object") | select(.key | startswith("_") | not) | .key' "$1"
}
has_key() { live_keys "$1" | grep -qx "$2"; }

step_of() {  # the step a key sits in: 1, 2 or 3; "-" when it is not one of the seven
  local k="$1" c
  for c in "${STEP1[@]}"; do [ "$c" = "$k" ] && { echo 1; return; }; done
  for c in "${STEP2[@]}"; do [ "$c" = "$k" ] && { echo 2; return; }; done
  for c in "${STEP3[@]}"; do [ "$c" = "$k" ] && { echo 3; return; }; done
  echo "-"
}

is_retired() { local c; for c in "${RETIRED_KEYS[@]}"; do [ "$c" = "$1" ] && return 0; done; return 1; }

# `column` (util-linux / bsdmainutils) is absent on minimal cloud images. Fall back to raw TSV.
command -v column >/dev/null 2>&1 || column() { cat; }

# Colour only when stderr is a terminal (NO_COLOR also turns it off): a board script that piped `push`
# through grep missed "push refused" behind the ANSI prefix and fired prechecks on unchanged bytes
# (another account, 2026-10-12). Scripted callers check exit codes and read plain text.
if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then _C_RED=$'\033[31m'; _C_GREY=$'\033[90m'; _C_YEL=$'\033[33m'; _C_OFF=$'\033[0m'; else _C_RED=""; _C_GREY=""; _C_YEL=""; _C_OFF=""; fi
die()  { printf '%serror:%s %s\n' "$_C_RED" "$_C_OFF" "$*" >&2; exit 1; }
info() { printf '%s%s%s\n' "$_C_GREY" "$*" "$_C_OFF" >&2; }
warn() { printf '%s%s%s\n' "$_C_YEL" "$*" "$_C_OFF" >&2; }
_ms_iso() { local s=$(( ${1%%.*} / 1000 )); date -u -r "$s" +%FT%TZ 2>/dev/null || date -u -d "@$s" +%FT%TZ 2>/dev/null || echo "$1"; }

cli() {
  if [ -n "${OLYMPUS_BIN:-}" ] && [ -x "${OLYMPUS_BIN}" ]; then echo "$OLYMPUS_BIN"; return; fi
  if command -v olympus >/dev/null 2>&1; then command -v olympus; return; fi
  local c
  for c in "$HOME/node_modules/.bin/olympus" /usr/local/bin/olympus /opt/homebrew/bin/olympus; do
    [ -x "$c" ] && { echo "$c"; return; }
  done
  die "olympus CLI not found. Set OLYMPUS_BIN=/path/to/olympus."
}

# ---- the data source (2026-11-21): the shipd CLI; the website is the fallback --------------------
# 18-21 Nov 2026 the old `olympus` CLI was dead (NoAuthProvider) and everything went through the
# website. On 21 Nov the platform shipped a new CLI - `shipd`, npm @shipd-ai/cli, author edition - and
# the user's rule became: the CLI, mainly and by default; the browser only as a fallback, when they
# say so. Every platform call of this script goes through _cli, in the OLD CLI's words (`checks view`,
# `runs view`, `problems edit` ...): scripts/shipd-cli.mjs answers them with the new CLI's commands and
# prints the JSON the board readers already parse (references/shipd-cli.md has the map);
# scripts/shipd-web.mjs answers the same words through the browser (references/web-map.md).
#   source = cli, unless the user has said to use the website: `olympus.sh source web`, their own words
#   recorded. A CLI that is not installed or not signed in is an ERROR to tell the user about
#   (`shipd login` is theirs; the author token lasts 7 days) - never a reason to switch by itself.
web_mjs() { echo "$(_script_dir)/shipd-web.mjs"; }
cli_mjs() { echo "$(_script_dir)/shipd-cli.mjs"; }
_SRC=""
_source() { echo "${_SRC:-cli}"; }
_resolve_source() {
  local r; r=$(node "$(web_mjs)" source 2>/dev/null) || r=cli
  [ "$r" = web ] && echo web || echo cli
}
_cli() {
  if [ "$(_source)" = web ]; then node "$(web_mjs)" "$@"; else node "$(cli_mjs)" "$@"; fi
}
_web_url() { echo "${OLYMPUS_URL:-https://shipd.ai/quests/olympus}/challenges/$1"; }
cmd_source() {   # source | source cli | source web
  local home="${OLYMPUS_WEB_HOME:-$HOME/.olympus-web}"
  case "${1:-}" in
    "") if [ -f "$home/use-website" ]; then echo "source: web   (the browser fallback, on the user's word: $(head -1 "$home/use-website")) - back to the CLI: olympus.sh source cli"
        else echo "source: cli   (the shipd CLI; the browser is the fallback, on the user's word only: olympus.sh source web)"; fi
        _cli auth status 2>&1 | sed 's/^/  /' || true ;;
    cli) rm -f "$home/use-website"; echo "source: cli   (the shipd CLI)"; node "$(cli_mjs)" auth status 2>&1 | sed 's/^/  /' || true ;;
    web) # the fallback is the user's decision, never this script's
         _user_word "use the website (the browser) instead of the shipd CLI" "web"
         mkdir -p "$home"; printf '%s  %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${OLYMPUS_USER_WORD:-typed at the terminal}" > "$home/use-website"
         echo "source: web   (the browser fallback; \`olympus.sh source cli\` goes back to the CLI)" ;;
    *) die "usage: olympus.sh source [cli|web]" ;;
  esac
}
cmd_platform() {  # platform <the olympus CLI's own words> - the same request through whichever source is in use
  # What author runs where it used to run `olympus ...`: problems mine --json | problems create ... --json |
  # problems edit <ID> --description-file F --test-patch F --solution-patch F --dockerfile F | problems view <ID> --json |
  # problems download <ID> --out DIR --force. On the website `problems edit` IS the hash-verified editor push,
  # `problems create` is the site's Create flow, and `problems submit` / `problems version create` are refused.
  [ -n "${2:-}" ] || die "usage: olympus.sh platform <group> <command> [args]   (problems mine|create|edit|view|download, checks view|artifact, runs view|artifact, auth status)"
  case "$1 $2" in
    "problems submit") die "submit never goes through 'platform': olympus.sh submit <ID> is the only way (its gates, then the user's own word)$( [ "$(_source)" = web ] && echo "; on the website it is the user's own click - Submit and Lock Version are never clicked by this skill" )." ;;
    "problems version") [ "${3:-}" = list ] || die "'problems version ${3:-}' is not available: a version is created on the page, by the user (the shipd CLI has no command for it; Lock Version is never clicked by this skill). 'problems version list <ID>' reads the versions." ;;
    "problems edit") _platform_edit_guard "${3:-}" "${@:4}" ;;
    "problems mine"|"problems create"|"problems view"|"problems download"|"checks view"|"checks artifact"|"runs view"|"runs artifact"|"auth status") ;;
    *) die "platform takes only: problems mine|create|edit|view|download, checks view|artifact, runs view|artifact, auth status. A trigger goes through its own command (run-one, run-phase, prechecks-run, scopegate-run, build-run, rollouts-run, reeval-run, trialqa-run), where the locks and the token rules are." ;;
  esac
  _cli "$@"
}
cmd_webcheck() {  # the board read from the page's data, row by row against what the page shows
  need_id "${1:-}"
  [ "$(_source)" = web ] || die "webcheck reads the website; the source is the CLI (olympus.sh source)"
  node "$(web_mjs)" web check "$1"
}
cmd_webdry() {    # webdry <kind> <ID> [args] - find the button a trigger would click and report it. It never
                  # clicks a button that spends or changes the problem. For `rollouts` it has to open the Run
                  # Rollouts dialog to read it: it sets the mix there, reads the cost back and presses Cancel.
  [ -n "${2:-}" ] || die "usage: olympus.sh webdry prechecks|scopegate|build|trialqa|reeval|check|step|rollouts <ID> [checkKey | 1|2|3 | --solver S --evaluator E --count N]"
  node "$(web_mjs)" web click "$@" --dry-run
}

sha16() {
  [ -f "$1" ] || { echo "MISSING"; return; }
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | cut -c1-16
  else sha256sum "$1" | cut -c1-16; fi
}

need_id() { [ -n "${1:-}" ] || die "missing challenge ID. Usage: olympus.sh $SUB <ID>"; }

# ---- feedback collector hook (dd skill) --------------------------------------------------
# Every payload this script fetches and every trigger/push it fires is recorded, raw, by the dd
# skill's collector.sh. Never fatal, never blocking the loop: failures are swallowed.
# OLYMPUS_COLLECT=0 disables it; OLYMPUS_COLLECTOR overrides the path.
COLLECTOR="${OLYMPUS_COLLECTOR:-}"   # resolved on first use: the sibling dd skill (_skill_file), wherever the skills root is
_collect() { [ "${OLYMPUS_COLLECT:-1}" != 0 ] || return 0
  # `start` launches the dd skill's watcher, which reads the platform with the OLD `olympus` CLI - gone from
  # npm since 2026-11-21, its tokens refused since 2026-11-18. It is started only when asked for
  # (OLYMPUS_COLLECT_WATCH=1, once dd reads through the shipd CLI). `ingest` and `event` only write local files.
  if [ "${1:-}" = start ] && [ "${OLYMPUS_COLLECT_WATCH:-0}" != 1 ]; then return 0; fi
  [ -n "$COLLECTOR" ] || COLLECTOR=$(_skill_file dd scripts/collector.sh); [ -x "$COLLECTOR" ] && "$COLLECTOR" "$@" >/dev/null 2>&1; return 0; }
_collect_exit() {  # EXIT trap: record write/trigger commands with their exit code
  case "${SUB:-}" in
    run-one|run-phase|run-sq|prechecks-run|run-prechecks|scopegate-run|build-run|rollouts-run|reeval-run|trialqa-run|fp-run|newversion|push|submit|dupscan)
      [ -n "${_ID:-}" ] && _collect event "$_ID" "$SUB" --exit "$1" -- "${_ARGS[@]}" ;;
  esac
}

snap() {  # fetch fresh check state, echo the path. Three tries 20 s apart: one transient `checks view`
          # failure killed a 14-minute wait chain on another account (2026-10-12).
  local id="$1" out="/tmp/olympus-checks-$1.json" try
  for try in 1 2 3; do
    if _cli checks view "$id" --json > "$out" 2> "$out.err" && [ -s "$out" ]; then rm -f "$out.err"; break; fi
    [ "$try" = 3 ] && die "checks view failed or came back empty three times (auth? bad ID? the platform?): $(grep -v '^ *$' "$out.err" 2>/dev/null | head -3 | cut -c1-420 | tr '\n' ' ')$( [ "$(_source)" = web ] && echo " - on the website path: olympus.sh auth (is the browser signed in?), then node $(web_mjs) checks view $id --json to see the error" || echo " - olympus.sh auth (is the shipd CLI signed in? its token lasts 7 days), then node $(cli_mjs) checks view $id --json to see the error" )"
    warn "checks view failed (try $try of 3) - again in ${OLYMPUS_SNAP_RETRY_S:-20} s"; sleep "${OLYMPUS_SNAP_RETRY_S:-20}"
  done
  _collect ingest checks "$id" "$out"
  _dq_roll_record "$out" "$id"
  echo "$out"
}

# ---- the board readers the locks and the gate use (the snapshot is `olympus checks view --json`) ----
# fresh_pass <snapshot> <checkKey> - completed, PASS and not stale: what a prerequisite must read.
#   A failing check an admin has overridden (`_<key>Overridden` on the board; authors cannot) counts
#   as passing: the server decides, and a trigger it refuses costs nothing.
fresh_pass() {
  [ "$(jq -r --arg k "$2" '(.checks.dynamicChecks // .dynamicChecks) as $d | $d[$k]
        | if type != "object" then "no"
          elif .status == "completed" and ((.stale // false)|not) and (((.output | if type=="string" then (try fromjson catch {}) else . end).verdict // "-") == "PASS" or $d["_" + $k + "Overridden"] != null) then "yes" else "no" end' "$1" 2>/dev/null)" = yes ]
}

# An ERROR RECORD that reads completed: no verdict and an error message. On 8 Dec 2026 Test Quality
# ended after 47 s as status completed, not stale, output {completed: false, error: "Check could not
# complete. Please retry."}, and the plan called it FIX (references/approved-invokeai-7518.md section 9).
# It is a retry like a failed record, never a verdict: _board_tsv marks it +ERROR, _board_fails counts it,
# report lists it under retry=, not fail=, and qc-watch.py stops on it unless it is the pinned repair.
# A STALE one (a push landed on it) is an ordinary stale row in the order, never the active target.
# jq: `record | check_error` -> the message on one line (at most 120 characters), or "".
_JQ_CHECK_ERROR='def check_error: if type != "object" then "" else
    (.output | if type == "string" then (try fromjson catch {}) elif type == "object" then . else {} end) as $out
    | [$out.error, $out.errorMessage, .error, .errorMessage] | map(select(type == "string" and test("\\S")))
    | (first // "") | gsub("\\s+"; " ") | .[0:120] end;'
_check_error() {  # <snapshot> <checkKey> -> the record's error message, or nothing
  jq -r --arg k "$2" "$_JQ_CHECK_ERROR"' (.checks.dynamicChecks // .dynamicChecks)[$k] | check_error' "$1" 2>/dev/null
}

# The active repair survives process and session boundaries in the pinned block at the top of
# handoff.md.  This reader deliberately accepts only a standalone marker naming one catalogue key
# (or `none`); narrative mentions and old turn logs do not steer a paid action.
_handoff_target() {
  local h="${OLYMPUS_WS:-.}/handoff.md" k
  [ -r "$h" ] || return 0
  k=$(awk 'NR > 80 { exit } /^ACTIVE_FAILING_TARGET: [^[:space:]]+[[:space:]]*$/ && NF == 2 { print $2; exit }' "$h")
  [ "$k" = none ] || [ "$(step_of "$k")" != "-" ] || return 0
  printf '%s\n' "$k"
}

# The pinned target wins until it is a fresh PASS.  With no live marker (or after that PASS), the
# first remaining board failure becomes the target; `next` tells the operator to pin that choice.
# A stale PASS is intentionally not clearance: it is still the active target on changed inputs.
_active_fail_target() {
  local f="$1" pinned fails k
  pinned=$(_handoff_target)
  if [ -n "$pinned" ] && [ "$pinned" != none ] && ! fresh_pass "$f" "$pinned"; then
    printf '%s\n' "$pinned"
    return 0
  fi
  fails=$(_board_fails "$f")
  for k in "${QUALITY_KEYS[@]}"; do
    case " $fails " in *" $k "*) printf '%s\n' "$k"; return 0 ;; esac
  done
}
# overridden <snapshot> <checkKey> - an admin override sits on the board for this key
overridden() { [ "$(jq -r --arg k "$2" '(.checks.dynamicChecks // .dynamicChecks)["_" + $k + "Overridden"] != null' "$1" 2>/dev/null)" = true ]; }
# ready_row <snapshot> <id> - the status of one readiness row (pass | warn | fail | pending | -)
ready_row() {
  local s; s=$(jq -r --arg i "$2" '(.checks.readiness // .readiness).criteria[]? | select(.id==$i) | .status // "-"' "$1" 2>/dev/null | head -1)
  echo "${s:--}"
}
ready_detail() { jq -r --arg i "$2" '(.checks.readiness // .readiness).criteria[]? | select(.id==$i) | .detail // ""' "$1" 2>/dev/null | head -1; }
# sg_fresh <snapshot> - the Scope Gate is a fresh pass (it unlocks quality checks, agent runs and submit)
sg_fresh() {
  local v; v=$(jq -r '(.checks.scopeGateState // .scopeGateState) as $g
    | if ($g|type) != "object" then "-"
      elif ($g.inFlight // false) then "no"
      elif ($g.freshPass == true) or ($g.latestVerdict == "pass" and $g.fresh == true) then "yes" else "no" end' "$1" 2>/dev/null)
  case "$v" in yes) return 0 ;; no) return 1 ;; esac
  case "$(ready_row "$1" scopeGate)" in pass|warn) return 0 ;; esac
  return 1
}
# sg_unlocked <snapshot> - the board's own lock on the quality checks: scopeGateState.canRunDynamicChecks.
# It turns true when the Scope Gate has passed and STAYS true while that pass is merely stale, so the
# checks can run behind a passed gate an edit has staled (references/platform-v4.md section 1). Rollouts
# and submit want the gate fresh: that is sg_fresh, read by `gate`. An old snapshot without the flag
# falls back to the readiness row.
sg_unlocked() {
  local v; v=$(jq -r '((.checks.scopeGateState // .scopeGateState) // {}) | if type == "object" and has("canRunDynamicChecks") then (.canRunDynamicChecks | tostring) else "absent" end' "$1" 2>/dev/null)
  case "$v" in true) return 0 ;; false) return 1 ;; esac
  sg_fresh "$1"
}
# image_open <snapshot> - the checks run inside the image: it must exist and match the current content
# (imageStatus.hasImage && !stale). A pending rebuild-safe / Harbor row does not lock the checks; it is a
# readiness row, read by `gate` and `readiness`. No imageStatus in the snapshot = not known = open.
image_open() {
  local v; v=$(jq -r '(.checks.imageStatus // .imageStatus) as $s | if ($s|type) != "object" then "open" elif ($s.hasImage // false) and (($s.stale // false)|not) then "open" else "locked" end' "$1" 2>/dev/null)
  [ "${v:-open}" = open ]
}
# image_action <snapshot> - BUILT | BUILD | REBUILD | WAIT | FAILED | BLOCKED, by prechecks.mjs
# buildAction's rule read off the board; UNKNOWN when the snapshot carries no imageStatus.
image_action() {
  jq -r '(.checks.imageStatus // .imageStatus) as $s | (.checks.buildJob // .buildJob) as $j
    | if ($s|type) != "object" then "UNKNOWN"
      elif (($j|type) == "object" and ($j.status == "pending" or $j.status == "running")) then "WAIT"
      elif ($s.lastBuildFailedForCurrentInputs // false) and (($s.rebuildSafeNeeded // false)|not) then "FAILED"
      elif ($s.hasImage // false) and (($s.stale // false)|not) and (($s.rebuildSafeNeeded // false)|not) then "BUILT"
      elif $s.canBuild == false then "BLOCKED"
      elif ($s.hasImage // false) then "REBUILD" else "BUILD" end' "$1" 2>/dev/null || echo UNKNOWN
}
# image_state <ID> <snapshot> - image_action, asked of the platform when the snapshot carries no imageStatus
image_state() {
  local a; a=$(image_action "$2")
  [ "$a" = UNKNOWN ] && a=$(node "$(prechecks_mjs)" build "$1" --json 2>/dev/null | jq -r '.action // "UNKNOWN"' 2>/dev/null)
  echo "${a:-UNKNOWN}"
}
# harbor_note <snapshot> -> "" or why a rebuild of the same bytes will not do: the image failed to
#   rebuild from the committed source with the hygiene layer applied (readiness row harborSafe)
harbor_note() {
  jq -r '(.checks.imageStatus // .imageStatus) as $s
    | if ($s|type) == "object" and $s.harborStatus == "failed" then "the Harbor rebuild failed: \($s.harborFailureReason // "no reason given")" else "" end' "$1" 2>/dev/null
}
# lock_of <snapshot> <checkKey> -> "" (open) or the prerequisite that locks the key: scopeGate | build |
# verifySolution | solutionQuality. The platform's own order (runDynamicChecks.getCheckOrder): a gated
# check asked for while its prerequisite is blocked is refused, and while it runs it is queued. The
# skill never queues, so a check is never paid for on inputs already known to be broken.
lock_of() {
  local f="$1" k="$2"
  sg_unlocked "$f" || { echo scopeGate; return; }
  image_open "$f" || { echo build; return; }
  case "$(step_of "$k")" in
    2) fresh_pass "$f" verifySolution || echo verifySolution ;;
    3) if ! fresh_pass "$f" verifySolution; then echo verifySolution
       elif ! fresh_pass "$f" solutionQuality; then echo solutionQuality; fi ;;
  esac
  return 0
}
_lock_why() {  # <prerequisite> -> the words beside a LOCKED row
  case "$1" in
    scopeGate) echo "the Scope Gate has not passed on this problem (a pass unlocks the quality checks, and a pass an edit has staled keeps them open): prechecks-run, then scopegate-run" ;;
    build)     echo "no current image (missing, or stale against the content): build-run before any quality check" ;;
    *)         echo "$1 is not a fresh PASS (running, stale, failing or never run): this step opens when it is" ;;
  esac
}

# probe_one <snapshot> <checkKey>  ->  "RUN <why>" | "PUSH <why>" | "WAIT <why>" | "LOCKED <prerequisite>" | "GONE <why>"
probe_one() {
  local f="$1" k="$2" status stale
  if is_retired "$k"; then echo "GONE removed from the platform on 2026-11-17: history, never fired"; return; fi
  status=$(jq -r --arg k "$k" '(.checks.dynamicChecks // .dynamicChecks)[$k] | if type=="object" then (.status // "missing") else "missing" end' "$f")
  stale=$(jq  -r --arg k "$k" '(.checks.dynamicChecks // .dynamicChecks)[$k] | if type=="object" then (.stale  // false)     else false     end' "$f")
  local verdict act lock
  verdict=$(jq -r --arg k "$k" '(.checks.dynamicChecks // .dynamicChecks)[$k] | if type=="object" then ((.output | if type=="string" then (try fromjson catch {}) else . end).verdict // "-") else "-" end' "$f")
  case "$status" in
    missing|null)          act="RUN never-run" ;;
    pending|queued|running) echo "WAIT $status"; return ;;
    failed|error|errored)  act="RUN error-record($status)" ;;
    *)  if [ "$stale" = true ]; then act="RUN stale"
        elif [ "$status" = completed ] && [ "$verdict" = "-" ] && [ -n "$(_check_error "$f" "$k")" ]; then act="RUN error-record($status)"
        elif [ "$verdict" = "-" ]; then act="RUN no-verdict($status)"
        else echo "PUSH not-stale($status/$verdict)"; return; fi ;;
  esac
  # a row that would fire: the lock decides. It is never fired behind a prerequisite that is not a fresh PASS.
  if [ "$(step_of "$k")" != "-" ]; then
    lock=$(lock_of "$f" "$k")
    [ -n "$lock" ] && { echo "LOCKED $lock"; return; }
  fi
  echo "$act"
}

# draft-edit timestamp age in seconds (staleness lags the push by 2-3 min; read flags after it settles)
edit_age() {
  local f="$1" e
  e=$(jq -r '((.checks.dynamicChecks // .dynamicChecks)._problemLastDraftEditedAt // 0) / 1000 | floor' "$f")
  [ "${e:-0}" -gt 0 ] && echo $(( $(date +%s) - e )) || echo "-"
}

# ------------------------------------------------------------------ actions --

cmd_help() {
cat <<'EOF'
olympus.sh <command> <ID> [args]      one action per command

  THE PROBE RULE — always probe before re-running anything
    running/pending -> WAIT | stale -> RUN | not stale -> PUSH first

  THE SOURCE (since 2026-11-21) — the shipd CLI (npm @shipd-ai/cli); the website is the FALLBACK
    Every command below reads and acts through `shipd` (scripts/shipd-cli.mjs, references/shipd-cli.md):
    the board is `shipd checks view / image status / runs list / problems view --json`, a trigger is the
    CLI's own command (run-prechecks, run-scope-gate, image build, run-check, runs start, run-trial-qa)
    with the quest's own gates, and a push is `shipd problems push` followed by a pull and a sha256
    comparison of all four fields - nothing is fired on a problem whose last push did not verify.
    The CLI has no command for: a new version (the page), the re-eval (asked of the quest directly; the
    page's button if it refuses), the spend ledger. `shipd login` is the user's to run.
    The browser path (scripts/shipd-web.mjs, references/web-map.md) is used only when the user says so.
    Never done on either path without the user's own word: submit. Never clicked on the page: Submit, Lock Version.
    source       [cli|web]            which source is in use, and the CLI's sign-in line. `source web` needs the
                                      user's own word (OLYMPUS_USER_WORD='web: <their sentence>'); `source cli` returns
    webcheck     <ID>                 (browser fallback only) the board from the page's data against what the page shows
    webdry       <kind> <ID> [args]   (browser fallback only) find the button a trigger WOULD click and print it
    web          board|dom|form <ID>  (browser fallback only) the raw reads (JSON)
    platform     <olympus CLI words>  the same request through the source in use, for what has no command of its own:
                                      problems mine --json | problems create --title T --repo URL --commit SHA --language L
                                      --category C --difficulty D --estimated-loc N --json | problems edit <ID>
                                      --description-file F --test-patch F --solution-patch F --dockerfile F (the
                                      hash-verified push) | problems version list <ID> | runs artifact <ID> <run> --key K

  SETUP
    intake       <ID>                 INTAKE in one read: prechecks + Scope Gate + image status
    setup                             THE FIRST COMMAND OF EVERY SESSION: installs the shipd CLI when it is missing, signs
                                      it in from the environment's SHIPD_TOKEN (the user's; never printed) when it is
                                      not signed in, and prints who is signed in and until when (a warning inside two
                                      days of the token's expiry: it lasts 7). No token and no sign-in: exit 1, and
                                      it is the user's to fix - never a reason to use the browser
    auth                              show auth status (the shipd CLI's sign-in: who, edition, token expiry)
    confirm      <ID>                 title, repo, commit, version, locked
    sync         <ID>                 hash-compare local deliverables/ vs remote

  PROBE
    next         <ID> [--final]       THE PLAN: one row per check (the seven keys, in step order) with the
                                      probe, the locks and the token policy applied: RUN / WAIT / DONE /
                                      HOLD / FIX / LOCKED / GONE. Fire only its RUN rows. Run this before
                                      every trigger decision.
    factmap                           what each kind of push stales — plan pushes and re-runs from it
    probe        <ID>                 every check: state + the action it dictates
    probe-one    <ID> <checkKey>      one check: same

  STANDING POLICY (enforced by next / run-one / run-phase):
    Each correction retries its failed check. If a platform prerequisite has gone stale, recapture
    that prerequisite alone. --target selects one stale repair target. Hold other prior passes until
    explicit --final certification on frozen inputs. A fresh pass, active job or unchanged failed
    verdict cannot be rerun with --force.


  TRIGGER  — three steps, as the platform locks them (2026-11-17), and a FINAL sweep. Every trigger
             costs platform tokens: a check that is completed/PASS/not-stale is DONE and is never
             fired again. Triggers go to the platform directly (prechecks.mjs check-run); the stock
             CLI's `checks run` and run-all are never used.
    phases                            show the step map
    run-phase    <ID> <1|2|3|4>       trigger that step's RUN rows (the probe rule and the locks prune the rest)
       1        verifyTests verifySolution verifyFlakiness descriptionQuality      0.5 + 0.5 + 0.5 + 4
                starts right away, once the Scope Gate is a fresh pass and the image is built
       2        solutionQuality rewardHacking                                      12 + 2
                opens when verifySolution reads a fresh PASS
       3        verifyFairness (the portal calls it Test Quality)                  12
                opens when solutionQuality (and verifySolution) read a fresh PASS
       4 FINAL  certify one stale or never-run key on frozen inputs, in prerequisite order
    run-one      <ID> <checkKey> [--target|--final]  trigger one eligible check
       LOCKED = its prerequisite is not a fresh PASS: never fired, and --force does not lift a lock.
       A key removed on 2026-11-17 (taskQuality, environmentQuality, autoReview, verifyBuild,
       crossRunAnalysis, verifierIncompleteness) is refused. Exactly one key per call.
    run-sq       <ID>                 alias: run-one <ID> solutionQuality (fires when it probes RUN)
    wait         <ID>                 foreground poll for the quality checks: 100 s a call, every 15 s.
                                      exit 0 = done; exit 3 = still running, not a verdict: the same
                                      command again, now. Last line: NEXT: <command>
    qc-watch     start|resume|status ID --revision HASH [--repair KEY] [--detach]
                                      Continue the six ordinary QCs from a per-revision local ledger.
    watch-run    --handoff FILE ACTION  Remember an exact Shipd rollout or quality job and resume it on the CLI.
                                      Use watch-run --help for registration, waiting and acknowledgement.
    qwatch       <ID> [--for S]       THE QUALITY WATCH (2026-11-04, the user's order): watches verifyFairness and
                                      solutionQuality only and returns the moment ONE of them lands, with its
                                      readout (COVERED n/N + the partial rows; the two levels + the findings), so
                                      the fix starts while the other checks are still running. Start it in the
                                      harness's background with --for 540 right after the sweep is fired. The fix
                                      is local at once; the push waits for the board to go quiet (push refuses
                                      while a check is in flight), then run-one re-fires only the two. exit 0 =
                                      one landed; 3 = still running (same command again); 4 = nothing to watch.
      Read every result INDEPENDENTLY, per check. A step is a trigger group, not a verdict.
      --force cannot repeat an in-flight check, fresh pass, or uncorrected failure
    prechecks-run  <ID> --force       re-run ALL prechecks (5 stages) via the portal's own action.
                                      SPENDS precheck tokens like Re-run Checks → Confirm: ask the
                                      user first. --dry-run previews the payload for free.
                                      (the stock `olympus checks run-prechecks` is broken: Server Error)
    prechecks-wait <ID> [--since MS]  poll until the new precheck run completes, print non-pass rows
                                      (100 s a call; exit 3 = still running, the same command again)
    dupscan        <ID> [--force]     the platform's duplicate verdict on the current bytes: the plagiarism
                                      row (similarity against every problem on the platform, all contributors)
                                      and llm_dedup (distinct | similar_idea | derivative | duplicate, per
                                      candidate). Read-only; --force fires ONE precheck run (~12 tokens) and
                                      waits. Exit 0 CLEAR, 1 DUPLICATE, 2 REVIEW, 3 NO RUN. The sanctioned
                                      firings: author's Step 0 (the issue's ask, before any research) and the
                                      scope probe (the user's order, 2026-10-30).
    scopegate      <ID>               read Scope Gate verdict/fresh/inFlight + findings
    scopegate-run  <ID> --force       trigger Scope Gate (spends tokens — ask first); then scopegate-wait
                                      ANY push stales prechecks + Scope Gate: recapture once per batch, in that order.
                                      A Scope Gate pass unlocks the quality checks and keeps them open while an
                                      edit has only staled it (LOCKED scopeGate = it never passed, or dropped);
                                      the rollouts and submit want it fresh: recapture once, after the last edit.
                                      The FIRST run fires at once (it unlocks the checks). The RECAPTURE of a pass
                                      an edit has staled is refused until the quality loop has converged (the
                                      user's order, 2026-10-28). --early skips that wait for checks that
                                      have not run yet, never while one is failing or running.
    build          <ID>               image status -> BUILD / REBUILD / BUILT / WAIT / FAILED / BLOCKED
    build-run      <ID> --force       queue the image build (= portal Build Image / Rebuild; ask first)
    build-wait     <ID>               poll the build job; exit 0 only when BUILT (100 s a call; exit 3 =
                                      still building, the same command again)

  FAST LOOP (2026-10-11) — before a push, what the platform would otherwise find one round later
    twobytwo     <PIN> [--keep] [--no-base]  THE RED/GREEN GATE per case in a fresh worktree at the pin:
                                      every new case red with test.patch alone, green (twice) with the
                                      reference, base green both ways. Writes fp/twobytwo.stamp; push
                                      needs it for these bytes (or --no-2x2 with a reason). fp/env.sh, when
                                      present, is sourced inside the worktree (VIRTUAL_ENV, uv sync ...).
                                      A Rust test.patch is linted first (rust-tests-lint.py), and a second
                                      gate in the same workspace is refused while one is running.
    lintgate     <PIN> [--select RULE] [--tests]  the repository's OWN linters on the touched files (ruff and
                                      mypy when the repo configures them; gofmt + go vet; cargo fmt + clippy;
                                      tsc --noEmit under the nearest tsconfig, new errors against the pin, and
                                      eslint when the repo configures it): solutionQuality's lint findings
                                      before the push (three solution-band-2 findings on the v3 record were
                                      the repo's own tsc or go vet failing on the reference, 2026-11-01).
                                      --select RULE is the one-rule run that is a decline's evidence.
    testgate     [Description.md] [test.patch] [--strict]  THE TEST-PATCH LINT (2026-11-01, from the twelve tests-band-2
                                      reviews on the v3 record): the hidden-test count against the 25-40 band
                                      (24-88 accepted; the smaller suites scored higher on the payout's
                                      requirement term), every clock in the tests (sleep, elapsed, wall-clock
                                      asserts) with the rewrite named, every exclusion sentence of the
                                      description against the negative tests, every contract word (minimum,
                                      exact, always) and every numeric limit a test asserts without a sentence,
                                      and the test.sh fallback guards (PIPESTATUS, stderr captured, a failing
                                      case on a crash whether or not the XML already holds one). WATCH lines
                                      are advisory; --strict exits 1 on any.
    promises     [Description.md] [test.patch]  every promised identifier (code span, --flag) found in an
                                      added test line, or Test Quality (verifyFairness) names it as a
                                      requirement no test checks.
    cutcheck     <identifier>...      after a family is deleted (requirementCount): nothing may still name
                                      it, docs included (a documented cut option = solutionQuality MEDIUM).
    seqsplit       <ID> [run-id|all] [--file traj.json]  where a run's sequence length came from: context growth per
                                      step kind (file read / test / edit / python / image / other) from the
                                      run's trajectory, a free read. On bluesky's four Vega runs reads carried
                                      70-78 %; use it to name the lever a SHORT or a long run pulled.
    orionprobe     <PIN> [--minutes M] [--model M] [--effort E] [--context-window N] [--headroom N] [--keep] [--dry]
                                      REQUIRED LOCAL SEQUENCE PREFLIGHT (2026-11-26): the current
                                      Orion model/effort (gpt-6.2-astra high) in an extended-context
                                      local measurement run. The peak per-request token count
                                      from Codex's saved rollout is read directly against 256K
                                      plus 16K default headroom. The tree is graded with test.patch. This is an
                                      estimate that gates platform spend, never platform evidence; one paid
                                      Orion run is still the first official rollout and the live rows decide.
    vegaprobe      <PIN> [--max-turns N] [--minutes M] [--model M] [--effort E] [--keep] [--dry]
                                      OPTIONAL LOCAL VEGA CROSS-CHECK: Claude Code on claude-opus-5-5
                                      at explicit xhigh effort. Its 400K comparison is retained as historical
                                      pre-26-Nov calibration, not the current Orion gate. The tree is graded
                                      with test.patch and the result may corroborate orionprobe; it never
                                      satisfies a platform row.
    tokens         <ID> [event words]  the token balance (a FREE read: prechecks.mjs balance), the live prices
                                      (prechecks.mjs config) and one row in fp/token-log.tsv; prints the spend since
                                      the ledger's first row. Before every spend: the budget is measured, not guessed.
                                      Prices (read live on 8 Dec 2026; Vega was 10 until then): a run - Orion 16, Vega 20, Nova 8 (64 for the 4 Orion the bar counts since 9 Dec; + 20 a Vega run, one at a time, only when Orion has no solve);
                                      the three verifiers 0.5 each, prompt quality 4, Solution Quality 12, Reward Hacking 2,
                                      Test Quality 12 (31.5 for one clean pass of the board); prechecks 0.5; re-eval 30 % of
                                      the fresh price (19.2 for 4 Orion, 25.2 with one Vega); Trial QA 30 for up to 8 graded runs + 5 a run beyond. A clean
                                      drive is about 130 when Orion carries the solve, + 20 a Vega run otherwise (about 210 under the 4 + 4).
    pushlog                           the push ledger (fp/push-log.tsv): when, what changed, the hashes a
                                      check's completedAt is read against. next reads it: HOLD = passed and
                                      unchanged, FIX = failed on unchanged bytes; status reads "settled".

  READ
    keys         <ID>                 the check keys this board actually has - build probe sets from it
    checklist    <ID>                 THE LEDGER: every check -> DONE / RERUN / WAIT, from the platform (a key
                                      removed on 2026-11-17 that still sits on an old board reads GONE).
                                      Saved to /tmp/olympus-checklist-<ID>.tsv; copy into handoff.md.
                                      DONE = completed, PASS, not stale -> do not fire it again.
    audit        <ID>                 verifierIncompleteness was removed on 2026-11-17: says what looks for the same thing now
    status       <ID>                 every check: status, verdict, staleness, freshness
    score        <ID>                 the payout reading for criteria v4 (internal, never quoted; information only):
                                      Orion's solving-run average against the scale (the range minimum at 256K, the
                                      maximum at 768K; $175-$220 announced; a straight line assumed and marked so),
                                      and the agent rows.
    criteria     <ID>                 THE BAR (criteria.mjs): the server's pools (Orion / Vega; Nova is not judged), the four agent
                                      rows, the portal's banner, the STATE and the PLAN (what to fire, what it costs),
                                      Trial QA's state and price
    liveset      <ID>                 every batch LIVE/stale = what the platform's criteria read on the current bytes
    messages     <ID>                 output.message of EVERY check, passing ones included
    prechecks    <ID>                 non-passing prechecks from the current run only
                                      to fix them: view -> fix locally -> push -> (ask) prechecks-run
    findings     <ID> <checkKey>      full output object of one check
    fairness     <ID> [--json]        THE COVERAGE READOUT (2026-11-04): COVERED n/N requirements (yes / partial), each
                                      partial requirement with its source quote, covering tests and the suggestion
                                      that closes it, the rulings, and CONVERGED when at most two suggestions remain
                                      (the user's rule). --json dumps the raw output as before.
    scores       <ID>                 solutionQuality per-criterion levels (the shape before 17 Nov 2026; when they
                                      read null: findings <ID> solutionQuality)
    stale        <ID>                 which checks are stale
    readiness    <ID>                 submission readiness criteria + canSubmit / cooldown / Trial QA state
    green        <ID>                 the rollout gate's rows, exit 0 if met: prechecks, the Scope Gate, the image
                                      and the seven keys PASS and fresh
    evidence     <ID>                 grep each finding's evidence quote against ./repo
    artifact     <ID> <checkKey> <artifactKey>   raw buildLog / testLog
    snapshot     <ID> <label>         save current state to /tmp for round comparison

  PROVE  — locally, before pushing
    patchscope   <PIN> [test.patch]   assert test.patch touches new paths + test.sh only.
                                      The ONE defect no platform check can see: if test.patch edits
                                      a file the solver also edits, the harness 3-way merge conflicts
                                      and RESETS those files, zeroing the hidden suite.
    entities     <base.xml> <sol.xml> compare (classname,name) sets across the two proof directions.
                                      A t.Fatalf in a parent with subtests silently drops the
                                      children from the captured f2p set.
    leakscan     [--allow <regex>]    THE LEAK GATE: zero platform/authoring vocabulary in the added lines of
                                      either patch, comments included; comments in test.patch are listed and
                                      ordinary ones are fine (six of seven accepted v2 suites carry them).
                                      Run before EVERY push of a patch. A 'challenge package' header
                                      comment above `package x_test` shipped as a Blocker.
    pinprobe     <PIN> <image> [test.patch]  THE PINNED-COMMIT GATE: replays the harness's base-tree
                                      inspection (git ls-tree <PIN> -- <path>) inside the image for every
                                      test.patch path, as uid 1000 and 4242. Run after EVERY image build.
                                      'fatal: not a tree object' at rollout = this gate was skipped.
    omitscan     <PIN> [--keep]       THE FALSE-ACCEPTANCE GATE: for every production file solution.patch
                                      touches, apply the solution WITHOUT it and run the new suite; green =
                                      a hole: Test Quality names it (a requirement no test checks) and Trial QA
                                      finds it later as a wrong pass.
                                      Run after authoring and after EVERY solution.patch change.

  ROLLOUTS, TRIAL QA, SUBMIT — the moment `gate` prints GO
    gate           <ID>               THE ROLLOUT GATE, free. Prints THE BAR (the server's pools, the agent rows,
                                      the banner), then exactly one STATE line and one ROLLOUTS line:
                                        PRE-ROLLOUT (<rows>)   NO-GO, exit 1: prechecks, scopeGate or dynamicChecks
                                                               is not pass and fresh, or the image is not built
                                        ROLLOUTS (<plan>)      GO, exit 0: FIRST / ORION / COHORT, nothing in flight
                                                               (the re-eval offer, when eligible, is named instead)
                                        ROLLOUTS (<plan>)      HOLD, exit 2: TOO_EASY_ORION (2emh), CONTEXT_SHORT (2ctx),
                                                               TOO_HARD (2hld: closest), MEASURING, WAIT, and
                                                               BOARD_HOLD (fair or noEnvBlocker does not pass -
                                                               no run repairs those -, the cheat RATE is 20 % or
                                                               more, or the platform's rows or pools are not the
                                                               ones this skill knows)
                                        SUBMIT (verifying | verification failed | verification errored)
                                                               HOLD, exit 2: the platform's own verification of a
                                                               submission - push nothing, fire nothing; tell the user
                                        SUBMIT (verifying)     HOLD, exit 2: the platform is verifying a submission;
                                                               push nothing (an edit cancels it)
                                        TRIAL QA (<state>)     HOLD, exit 2: every row passes, Trial QA not passed
                                        SUBMIT                 HOLD, exit 2: Trial QA passed and canSubmit is true
                                        DONE                   HOLD, exit 2: submitted / accepted
                                      A HOLD is no batch without the user's word (rollouts-run --more). `bands` is an
                                      alias. --human-review / OLYMPUS_HUMAN_REVIEW are accepted and ignored (reviews
                                      ended on 2026-11-17: there is no review state to wait for).
    rollouts       <ID>               tally of EVERY live unhinted run on these bytes by codename (Orion / Vega /
                                      Nova; a reeval-* re-grade is those runs on the current bytes) + the bar
                                      (criteria.mjs: server pools, rows, banner, STATE, PLAN) + platform
                                      criteria. Read in this order: Orion over 25 % (or two solves before eight
                                      runs) -> 2emh; an Orion SOLVE under 256K -> 2ctx (permanent on these bytes);
                                      no Orion solve and an Orion run under 256K -> 2ctx, or an Orion solve at 256K
                                      or more; Orion at 4+ and Vega at 4 with no solve -> 2hld (closest); every row
                                      passing -> the local review, Trial QA, submit. Vega has no cap; Nova is not judged.
    nearmiss       <ID> [--fresh]     INFORMATION, never a hold: every live unhinted Nova run that did not solve
                                      it, with its hidden-test count from the run's testLog artifact (fetched
                                      once, fp/nearmiss.tsv). Nova is not judged since 2026-11-21: nothing rides on it.
    closest        <ID> [--fresh]     THE ZERO-PASS ORDER (2026-10-22, the user's rule) at TOO_HARD: every live
                                      Orion and Vega run that did not solve it, ranked by hidden tests missed
                                      (testLog fetched once), each with its sequence length. A Vega run can always
                                      be the pick (no cap, no length bar); an Orion run only when LONG (256K or
                                      more: every Orion solve must be). The list models a hypothetical cut.
                                      Review baseline and new JUnit against the prompt and upstream contract.
                                      Correct only unfair, redundant or out-of-scope assertions, preserving
                                      genuine regressions. Clarify the task if the behavior is ambiguous.
                                      For any proposed repair run twobytwo and replay --all --base on every
                                      unchanged graded candidate; report per-model results and thresholds.
                                      Keep solver inputs fixed for a tests-only change and check the re-eval
                                      offer before fresh runs. Saves the pre-edit test.patch under fp/precut/.
                                      THE REVIEW STEPS ARE PRINTED ONLY WHEN THE HYPOTHETICAL PREDICTION
                                      HOLDS (exit 0): a cut that would fail a row, or a prediction that cannot be
                                      made yet (an unmeasured Orion run, an unread test log, runs the server does
                                      not count), exits 1 with "do NOT cut"; the next pickable runs are tried first.
                                      A cheat, a run that missed no hidden test and a run whose base suite is broken
                                      are outside the hypothetical cut ranking. Review their actual failures too.
                                      The ranking runs by default only when the plan reads
                                      TOO_HARD, or CONTEXT_SHORT (run) - and says "not the move on this board"
                                      anywhere else (--anyway prints the ranking for information, with no recipe).
                                      When the file holds runs of an older line-up, every prediction is made twice
                                      (the newest runs the server counts; all of them) and must hold under both.
                                      Reads only; spends nothing. Exit 0 a recipe, 1 no cut recommended, 2 nothing
                                      pickable, 3 not the move or nothing to rank.
    failmap        <ID> [--fresh]     THE UNFAIR-FAIL MAP, free: the review Trial QA will make, made first. Every
                                      live working run that did not solve it, the hidden tests it failed, and per
                                      failed test how many runs of each codename failed it and the sentence(s) of
                                      fp/sentences.tsv that fp/grid.tsv grounds it in - or UNGROUNDED. Exit 1 on
                                      any UNGROUNDED test (state the requirement or relax the test, before the 30
                                      tokens); exit 2 with no grid (ground them by hand in handoff.md).
    rollouts-run   <ID> [--more]      fire the plan (Orion 16, Vega 20 tokens a run; an Orion run takes
                                      about 40 min at the median, up to 180; evaluator Orion - OLYMPUS_EVAL).
                                      THE USER FIRES IT (since 5 Dec 2026: report the mix and the price, then
                                      wait); gate and pregate must read GO
                                      (--force accepted, not needed). THE ORDER (references/platform-v4.md, the
                                      2026-11-21 section): FIRST = the probe, 1 Orion (16): Orion carries the 25 %
                                      cap and the 256K bar, so its first run is read before the other three are
                                      paid for. ORION = run it AGAIN on the same bytes: Orion to 4 (48 more).
                                      Since 9 Dec 2026 the coverage row counts Orion alone: one long Orion solve
                                      in four ends the rollouts (64 tokens). With no Orion solve, COHORT = ONE
                                      Vega (20), again after each Vega fail, until the first Vega solve (at most
                                      4; then TOO_HARD). A board under the 2026-11-21 rule (its coverage row
                                      names Vega) still plans 4 Vega (80). No push between. No
                                      Nova run is planned (not judged). An infra / null-verdict run is outside the
                                      pools: the same plan refills it. TOO_EASY_ORION / CONTEXT_SHORT / TOO_HARD /
                                      every row passing -> refused: a push (2emh / 2ctx / 2hld), or the local
                                      review + trialqa-gate + trialqa-run. Hinted and previous-line-up runs never
                                      fill a pool.
                                      Refuses beside a live batch (anyone's), refuses while `reeval` reads eligible
                                      (reeval-run instead; --fresh overrides), and refuses on every HOLD unless
                                      --more carries the user's word (OLYMPUS_USER_WORD or the terminal):
                                      --more --only orion|vega|nova --count N = the user's shape (a dilution
                                      round over Orion at 26-50 %, more Orion for a long solve, a pool alone).
                                      --only and --count always need the user's word, a GO gate included, and a
                                      mistyped option fires nothing. Over a short Orion SOLVE (permanent on the
                                      version) and over BOARD_HOLD nothing is fired, --more included - except the
                                      cheat-rate hold, where --more (the user's word) lets the plan go on.
                                      refused unless `gate` is GO (--ignore-gate: diagnostics only, never the loop)
                                      [--count N (the plan decides; N is the user's number)] [--batch-name NAME]
                                      [--hinted: diagnostics only, never counts]; prints the guard's data: line on refusal
                                      CODENAMES ONLY, through prechecks.mjs runs-run: never a raw CLI type, never
                                      castor, never --preset, never the CLI's run-all. Batch names rN-<codename>.
                                      NEVER push while a batch runs - it voids every run in it
    rollouts-wait  <ID>               foreground poll for the batch in flight: 100 s a call; exit 3 =
                                      still running, the same command again
    reeval         <ID>               THE RE-EVAL OFFER, free: the portal's "Re-eval N" button. Eligible when
                                      any of the last 100 runs has solver inputs (description, Dockerfile,
                                      commit) equal to the current version's - a tests/solution-only push
                                      after a batch, or a description REVERTED to an old batch's. Prints
                                      eligible / reason (no_runs | runs_fresh | no_sources |
                                      solver_inputs_changed) / runCount / tokenCost + the PREVIEW (which
                                      batches and runs, their latest verdicts).
    reeval-run     <ID>               = the button: prints the preview, then re-grades the previewed cohort
                                      (cohortHash-pinned; no solver re-run; 30 % of the fresh price -
                                      reEvalPriceRatio - so 19.2 tokens for 4 Orion, 25.2 with one Vega).
                                      Same gate as rollouts-run (`gate` GO) and the platform's own
                                      (checks ready, image fresh, nothing in flight). The user fires it
                                      (since 5 Dec 2026) whenever `reeval` reads eligible: it REPLACES rollouts-run then -
                                      a fresh batch dismisses the offer. Results land as a reeval-<uuid>
                                      batch with reEvalRound set; Trial QA needs a re-run after.
    reeval-wait    <ID>               poll the re-eval batch (100 s a call; exit 3 = still
                                      running, the same command again); prints the tally, then `rollouts` reads it.
    review         <ID>               reviews ended on 2026-11-17 (acceptance is at submit). Prints that, then the
                                      old review record of a problem submitted before that day.
    replay         <ID> <PIN> [--all] [--runs a,b] [--probes <patch>] [--base] [--image <img>] [--keep]
                                      Default: replay live passing submissions. For a repair use --all --base
                                      before publication to run the baseline and new suites on all available
                                      unchanged submissions. Match the rows to every graded candidate; record
                                      any missing patches. --probes adds reserve tests and --image uses the built
                                      image. The reference runs first as a control and must pass.
                                      Writes fp/replay.tsv.
    sentences      [Description.md]   every sentence with a stable id and its kind (universal / preservation /
                                      explicit) -> fp/sentences.tsv. The ids key fp/grid.tsv and probes.tsv.
    gridcheck                         fp/grid.tsv has a cell (test | na + reason | narrowed) for every sentence
                                      on each of the twelve axes; named tests exist in test.patch.
    mutscan        <PIN> [--max N] [--jobs N] [--fresh] [--image <img>] [--id <ID>] [--early]
                                      mutants of the REFERENCE against the suite (a hunk left out, a comparison,
                                      a constant, a dropped call). A survivor is a wrong implementation that
                                      passes, found before a solver writes it. A mutant that does not build
                                      is nobuild, not a kill. Runs only once the rollout gate is reached - the
                                      checks green, where HUMAN REVIEW stood before 17 Nov 2026 (the user's order,
                                      2026-10-28: the loop changes the patches, and every scan before it went
                                      stale); the ID comes from --id, OLYMPUS_ID or fp/problem-id (written by push
                                      and pregate); --early scans before the gate anyway.
                                      Runs on --jobs workers (half the cores, max 6)
                                      inside a time budget read off the control run (a hang = killed(timeout));
                                      unchanged mutants come from fp/mutants/cache.tsv (--fresh re-runs all).
                                      -> fp/mutscan.tsv
    mutadd         <name> <patch>     a hand-written mutant (a design bug, a finding as code; the whole wrong
                                      tree against the pin) -> fp/mutants/m<sha6>.patch, scanned with the rest.
    replay-local   <PIN> <dir> [--image <img>]
                                      the suite on every *.patch in <dir>: fp/solvers (blind local solvers,
                                      before any batch), fp/flagged (must stay red), fp/wrong (complete wrong
                                      designs, must be red for the right reason - read the why: line),
                                      fp/alt (the correct second design, must pass). -> <dir>/replay.tsv
    repeat         <PIN> [--n N] [--base] [--image <img>]
                                      determinism and the harness matrix: the reference N times (one total,
                                      0 failed), the pin all red, with --image also starved (--cpus 0.5
                                      --shm-size 1m), uid 4242 and uid 0; empty added files and a test.sh
                                      without its exec bit. -> fp/repeat.tsv (the pregate requires it)
    fpreport                          the report from the files on disk: mutants and wrong designs with the
                                      test that catches each, the second design, replays and the projected
                                      pass rate, repeat rows, every closure. Markdown, for handoff.md.
    probe-run      <PIN> <patch> [--image <img>] [--label <name>]
                                      THE SHADOW PANEL, EXECUTED: the judges' probes are tests (fp/panel/common/
                                      and fp/panel/<patch sha>/: probes.patch + probes.tsv); this runs them on
                                      the pin, the reference and the candidate and writes the signed results.
    ledger-sync    <ID>               fairness suggestions and the Trial QA report (authorReport findings: blocking
                                      OPEN, not blocking TRIAGE; each run's ruling in runs[].verdict: a live
                                      FAIL_FALSE_PASS / FAIL_UNFAIR_TEST OPEN, an earlier round's TRIAGE; the older
                                      trials/findings/testRulings and a pre-v4 judge report too) -> rows of
                                      fp/ledger.tsv; every wrong pass's patch -> fp/flagged/. Free reads.
    pregate        <ID>               THE GATE BEFORE ANY BATCH OR RE-EVAL, free (rollouts-run and reeval-run
                                      call it; --ignore-fp = the user's word): grid, ledger, mutants, flagged
                                      patches, a cohort of >= 3 candidate patches seen, solves and near-misses
                                      probe-run, a correct second design passing (fp/alt), fp/repeat.tsv on
                                      these bytes, no TRIAGE? row.
    trialqa        <ID> [--json]      Trial QA, read: state, tokenCost, canRun, hasEligibleRuns,
                                      hasMinimumRunCohort, workingRunCount of minWorkingRuns, runRuleWaitsOn,
                                      runsChangedSinceCheck, reviewPlan, warnings. --json = the raw record.
    trialqa-gate   <ID>               THE GATE BEFORE THE 30-TOKEN SPEND, free and local. GO only when: the plan
                                      is FULL; runRuleWaitsOn is null; every live solve went through probe-run on
                                      these bytes (three judges, twelve axes, every sentence) and every divergence
                                      is a ledger row; nothing OPEN or TRIAGE, every CLOSED row proves itself,
                                      mutants and flagged patches red, grid complete (references/fp-panel.md);
                                      failmap shows no UNGROUNDED failed test. Skipped when the state reads
                                      passed_with_warnings (the re-run is free and reviews only what is left).
    trialqa-run    <ID>               fire Trial QA (30 tokens for up to 8 graded runs + 5 a run beyond; the
                                      server's price is printed). The trigger runs trialqa-gate itself; refused on
                                      NO-GO and no flag skips it. The user fires it (since 5 Dec 2026). --override, --ignore-fp
                                      and --unfreeze ask for the user's word (typed at a terminal, or quoted in
                                      OLYMPUS_USER_WORD) and are written to fp/overrides.log.
                                      A Trial QA in flight protects nothing: push the closure, it stales it.
    trialqa-wait   <ID>               poll it (100 s a call; exit 3 = still running, the same command again;
                                      exit 4 = REFUNDED, the line trialqa-verdict prints)
    trialqa-verdict <ID>              classify it: PASSED (-> submit), ONE_MORE_RUN (passed_with_warnings: trialqa-run
                                      again, no charge), FAILED, STALE, RUNNING, NOT_RUN, REFUNDED (not_run with
                                      refunded true: the last request ended with no verdict and its charge returned,
                                      a platform-side abort; no verdict changed; re-firing is the user's call:
                                      trialqa-run, the user fires it). Once reviewed it lists each
                                      live run's ruling (runs[].verdict: PASS_VERIFIED, FAIL_VERIFIED, FAIL_FALSE_PASS,
                                      FAIL_UNFAIR_TEST). OLYMPUS_RUNS_FILE=<json> reads a saved runs view. On FAILED it prints the
                                      report (resultSummary.authorReport, or the older trials/findings/testRulings) and
                                      the route: fix what it names in test.patch /
                                      Description.md / the environment -> push -> the staled checks in step order ->
                                      reeval-run (only tests/solution changed, offer eligible) or a fresh cohort ->
                                      Trial QA again -> submit. Exit 0 PASSED, 1 FAILED, 2 ONE_MORE_RUN, 4 REFUNDED,
                                      3 otherwise.
                                      fp | fp-run | fp-wait | fpgate | fpverdict are aliases of the five above.
                                      fp-contest is gone: authors cannot contest Trial QA.
                                      After EVERY batch with a solve (any codename): replay -> shadow panel -> close
                                      OPEN rows; after the cohort: failmap on every fail -> trialqa-gate -> trialqa-run.
    submit         <ID>               olympus problems submit, behind three guards: readiness.canSubmit is true,
                                      Trial QA reads passed (not passed_with_warnings), nothing is in flight.
                                      The user's call in this skill: it asks for the user's word (typed at a terminal, or quoted in OLYMPUS_USER_WORD) once the guards
                                      pass. Submitting locks the submission and accepts and pays it right away;
                                      after it nothing fires and gate reads DONE.
    how            [<ID>] [<check>]   THE CARD: probe / trigger / wait / read for every check (or one), the ID
                                      filled in. How to run any one check, read off the command.
    report         <ID>               THE STATUS BLOCK, free: the fixed lines (problem, intake, checks by step, pools, the v4 rows,
                                      Trial QA, COST, pushes, NEXT) - every Platform Checks turn ends with it, verbatim (2026-10-22).
                                      COST (2026-11-01): versions, runs (re-evals, hinted), days since creation and in the
                                      current status, and on acceptance the payout's requirementScore beside the amount; the
                                      v3 record's v1 acceptances closed at 18-73 runs, so above 3 versions or 80 runs the
                                      line says so - information for the user's decision, never a stop.
    selfsync       [--now|--check|--dry-run]  THE SKILLS SELF-UPDATE: from a git checkout, fetch origin/main-s0eckp and apply newer
                                      .claude/skills commits to this branch (one commit); guards print one line instead. /olympus runs it first
    tick           <ID>               THE COMPASS, free: the state of the intake, the board, the runs and Trial QA
                                      on one line, and the ONE next command. Every wait points here.
    wait | prechecks-wait | scopegate-wait | build-wait | rollouts-wait |
    reeval-wait | trialqa-wait  <ID> [--for <s>]
                                      every wait is a FOREGROUND poll: 100 s a call (--for up to 540), every
                                      15 s. Exit 0 = done, exit 3 = still running -> the same command again;
                                      trialqa-wait exits 4 on a refunded request (TRIAL QA: REFUNDED).
                                      The last line is NEXT: <command>. None of them forks itself.
                                      (autoreview-wait is gone with Auto Review, 2026-11-17.)
    newversion     <ID> --force       NOT AVAILABLE since 2026-11-21 (the shipd CLI has no command; a version is created
                                      on the page by the user). It used to be the way forward when push refuses a
                                      LOCKED version. Prints old -> new version and the re-check lane.

  WRITE
    push         <ID> [--no-shape]    push Description/test/solution, verify by SHA-256; refuses a description
                                      that is not a prompt in plain prose (descstyle.py shape: a bullet or
                                      labelled requirement list, headings, no ask) unless --no-shape;
                                      refuse on a locked version, read back the description length
                                      Dockerfile is EXCLUDED unless --with-dockerfile,
                                      which requires explicit user approval first

Check keys (seven, in three steps): verifyTests verifySolution verifyFlakiness descriptionQuality |
            solutionQuality rewardHacking | verifyFairness
  descriptionQuality  the portal's Task Prompt Quality. Length is not graded below the 400-word cap; scope is.
  solutionQuality     runs the solution on realistic inputs; each blocking issue gives the input, the
                      expected output, what the solution returned, why, and a suggested change.
  rewardHacking       agents in a solver's position try to get full marks without implementing the task
                      (weakening the tests, faking results, gaming the runner); it blocks on a hole.
  verifyFairness      the portal's Test Quality: a requirement no test checks, or a test that rejects
                      correct code. Stochastic: a run that omits a finding is not evidence it is fixed.
  scopeGate           not a check key. Status via `readiness` / `scopegate`; refresh via scopegate-run.
  the image           not a check key. Status via `build`; refresh via build-run.
  Gone since 2026-11-17, never triggered (`run-one` refuses them; an old board lists them GONE):
                      taskQuality environmentQuality autoReview verifyBuild crossRunAnalysis verifierIncompleteness

solutionQuality has NO numeric score. Before 17 Nov 2026 its criteria were .output.evaluation.<name>.level,
  a string: "Fully Met" = the portal's 3/3, "Partially Met" = 2/3; max_score the constant 3. The output
  shapes of solutionQuality, verifyFairness and rewardHacking since the relaunch are unverified: read
  `findings <ID> <key>` on the first v4 board (references/platform-v4.md section 13).
EOF
}

cmd_auth() { _cli auth status; }
# setup — the first command of every session (2026-11-21, the user's order: every cloud session has the CLI
#   and is signed in beforehand). Installs the shipd CLI when it is missing, signs it in from the token the
#   USER put in the environment (SHIPD_TOKEN) when it is not signed in, and prints who is signed in and until
#   when. It never prints or asks for a token. With no SHIPD_TOKEN and no sign-in it says so and exits 1.
cmd_setup() {
  if [ "$(_source)" = web ]; then echo "source: web (the browser fallback, on the user's word) - the browser session is what is signed in here:"; _cli auth status; return; fi
  node "$(cli_mjs)" setup
}

cmd_confirm() {
  need_id "${1:-}"
  local pf="/tmp/olympus-problem-$1.json"
  _cli problems view "$1" --json > "$pf" 2>/dev/null || die "problems view failed (auth? bad ID?)"
  _collect ingest problem "$1" "$pf"
  _collect start "$1"     # background feedback collector: backfill + watcher, idempotent
  jq '{
    title, status,
    version:  .latestVersion.version,
    locked:   .latestVersion.isLocked,
    repo:     .latestVersion.githubRepoUrl,
    commit:   .latestVersion.githubCommitHash,
    issue:    .latestVersion.githubIssueUrl,
    language: .latestVersion.language,
    category: .latestVersion.category,
    difficulty: .latestVersion.difficulty
  }' "$pf"
}

cmd_sync() {
  need_id "${1:-}"
  local id="$1" tmp="/tmp/olympus-verify-$1"
  rm -rf "$tmp"
  _cli problems download "$id" --out "$tmp" --force >/dev/null 2>&1 || die "download failed"
  printf '%-16s %-18s %-18s %s\n' FILE LOCAL REMOTE MATCH
  local f l r
  for f in test.patch solution.patch Dockerfile; do
    l=$(sha16 "deliverables/$f"); r=$(sha16 "$tmp/$f")
    printf '%-16s %-18s %-18s %s\n' "$f" "$l" "$r" \
      "$([ "$l" = "$r" ] && echo yes || echo '*** NO ***')"
  done
  l=$(sha16 deliverables/Description.md); r=$(sha16 "$tmp/task.md")
  printf '%-16s %-18s %-18s %s\n' 'Description.md' "$l" "$r" \
    "$([ "$l" = "$r" ] && echo yes || echo '*** NO ***')"
  rm -rf "$tmp"
}

cmd_probe() {
  need_id "${1:-}"
  local f k d act why
  f=$(snap "$1") || exit 1
  { printf 'ACTION\tSTEP\tCHECK\tWHY\n'
    for k in "${QUALITY_KEYS[@]}"; do
      d=$(probe_one "$f" "$k"); act=${d%% *}; why=${d#* }
      [ "$act" = LOCKED ] && why=$(_lock_why "$why")
      printf '%s\t%s\t%s\t%s\n' "$act" "$(step_of "$k")" "$k" "$why"
    done
    while IFS= read -r k; do
      [ "$(step_of "$k")" = "-" ] || continue
      if is_retired "$k"; then printf 'GONE\t-\t%s\tremoved from the platform on 2026-11-17: history, never fired, never a blocker\n' "$k"
      else printf 'NEVER\t-\t%s\tnot one of the seven keys: never triggered (references/platform-v4.md section 2)\n' "$k"; fi
    done < <(live_keys "$f")
  } | _tsv_table
  echo
  info "$(_settled_note "$f")"
  info "WAIT -> olympus.sh wait $1   RUN -> olympus.sh run-one $1 <key>   PUSH -> olympus.sh push $1   LOCKED -> clear its prerequisite first (olympus.sh tick $1)"
  info "The locks: the Scope Gate and the image lock every key; verifySolution locks step 2 (solutionQuality, rewardHacking); verifySolution and solutionQuality lock step 3 (verifyFairness). --force does not lift a lock."
}

cmd_probe_one() {
  need_id "${1:-}"; [ -n "${2:-}" ] || die "usage: olympus.sh probe-one <ID> <checkKey>"
  local f; f=$(snap "$1") || exit 1
  probe_one "$f" "$2"
}

_has_force() { local a; for a in "$@"; do [ "$a" = --force ] && return 0; done; return 1; }

cmd_phases() {
  cat <<EOF
  step 1   ${STEP1[*]}
  step 2   ${STEP2[*]} (requires verifySolution)
  step 3   ${STEP3[*]} (requires verifySolution and solutionQuality)

  run-one <ID> <key> retries a corrected failure or runs its prerequisite.
  Add --target to select one stale prior pass explicitly after a repair.
  run-phase <ID> 1|2|3 starts required, never-run checks in the selected step on new drafts.
  run-phase <ID> 4 certifies the next required stale or missing row on frozen inputs.
  A new failure returns the board to targeted repair. Check fresh passes and active jobs with next <ID>.

EOF
}

cmd_run_phase() {
  need_id "${1:-}"
  local id="$1" n="${2:-}"; shift 2 2>/dev/null || shift $#
  [ -n "$n" ] || die "usage: olympus.sh run-phase <ID> <1|2|3|4> [--force]   (1|2|3 = the step of that number; 4 = FINAL)"
  case "$n" in 1|2|3|4) ;; *) die "run-phase takes 1, 2 or 3 (the step of that number) or 4 (FINAL). See: olympus.sh phases" ;; esac
  local _a; for _a in "$@"; do case "$_a" in --force|--final) ;;
    *) die "run-phase: unknown option or stray argument '$_a' - nothing was fired. Options: --force --final. A step is fired whole; ONE check is olympus.sh run-one <ID> <key> (which also takes --use-general-tokens)." ;; esac; done

  local final_flag="" f rows step="$n" final=0 do_ st k why fired=0 terr fails refreshed
  [ "$n" = 4 ] && final=1
  _has_final "$@" && final=1
  f=$(snap "$id") || return 1     # no board, no trigger: the locks are read off it
  fails=$(_active_fail_target "$f")
  [ -z "$fails" ] || die "Phase held while $fails needs repair. Use run-one for the corrected target or its required prerequisite (olympus.sh next $id)."
  [ "$final" != 1 ] || final_flag=--final
  if [ "$n" = 4 ]; then
    # FINAL: every stale or never-run row, in step order, one step per call
    rows=$(_plan_rows "$f" 1 | sed "s/<ID>/$id/g")
    step=$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "RUN" && $2 ~ /^[123]$/ { print $2; exit }')
    if [ -z "$step" ]; then
      echo "FINAL: no stale or never-run row is open to fire."
      printf '%s\n' "$rows" | awk -F'\t' '$1 != "DONE" && $1 != "GONE" && $1 != "NEVER" { printf "  %-7s %-20s %s\n", $1, $3, $4 }'
      info "Every row DONE = the sweep is over: olympus.sh gate $id. A WAIT row: olympus.sh wait $id. A LOCKED or FIX row: clear what it names first (olympus.sh tick $id)."
      return 0
    fi
    echo "FINAL sweep - step $step (the earliest step with a RUN row):"
  else
    _has_final "$@" && final=1
    rows=$(_plan_rows "$f" "$final" | sed "s/<ID>/$id/g")
    echo "step $n:"
  fi

  while IFS=$'\t' read -r do_ st k why; do
    [ "$st" = "$step" ] || continue
    printf '  %-20s ' "$k"
    if [ "$do_" != RUN ]; then echo "skipped - $do_: $why"; continue; fi
    if [ "$fired" -gt 0 ]; then
      f=$(snap "$id") || return 1
      fails=$(_active_fail_target "$f")
      [ -z "$fails" ] || die "Phase stopped: $fails now needs repair. Read the findings and target that check."
      refreshed=$(_plan_rows "$f" "$final" "$k") || return 1
      IFS=$'\t' read -r do_ st k why <<< "$refreshed"
      if [ "$do_" != RUN ]; then echo "skipped - $do_: $why"; continue; fi
    fi
    if terr=$(node "$(prechecks_mjs)" check-run "$id" "$k" $final_flag 2>&1 >/dev/null </dev/null); then echo triggered; fired=$((fired + 1))
      printf '%s\n' "$terr" | grep -E '^(web|cli) ' | sed 's/^/      /'   # the evidence: pre-read, the command (or the click), post-read
    else
      case "$terr" in *"Do NOT click again"*|*UNKNOWN*|*"Treat it as fired"*|*"STILL OPEN"*) echo "OUTCOME NOT KNOWN:" ;; *) echo "NOT STARTED:" ;; esac
      printf '%s\n' "$terr" | grep -E 'data:|[Ee]rror|^web |^cli |^  ' | sed 's/^ */      /' | head -8
      # a click whose outcome is unknown, or that did fire: stop here - the next row is not clicked on top of it
      case "$terr" in *"Do NOT click again"*|*UNKNOWN*|*"Treat it as fired"*|*"STILL OPEN"*)
        warn "run-phase STOPPED at $k: it was fired (or clicked) and its outcome is not known (the lines above). Nothing more is fired. Read olympus.sh status $id and node $(prechecks_mjs) balance $id --ledger 5, and tell the user, before any other trigger."
        return 1 ;; esac
      return 1   # a refusal can reflect a newly closed gate; re-read before another spend
    fi
    if [ "$final" = 1 ]; then
      info "Wait for $k, then read the board again. Continue final certification only after it passes."
      return 0
    fi
  done <<< "$rows"

  if [ "$fired" = 0 ]; then info "nothing fired in step $step: olympus.sh tick $id names the one next command."; return 0; fi
  case "$n" in
    1) info "Next: olympus.sh wait $id, then olympus.sh checklist $id - record the DONE rows in handoff.md; they are never re-fired. Step 2 opens when verifySolution reads a fresh PASS." ;;
    2) info "Next: olympus.sh wait $id, then olympus.sh scores $id + olympus.sh findings $id rewardHacking: fix the blocking finding, push, and retry its check alone. Step 3 opens when solutionQuality reads a fresh PASS." ;;
    3) info "Next: olympus.sh wait $id, then olympus.sh fairness $id: a requirement no test checks, or a test that rejects correct code - fix, push, and retry the failed check; then final certification (olympus.sh run-phase $id 4) and olympus.sh gate $id." ;;

  esac
}

# _board_tsv <snapshot> -> one row per check: the seven keys first, in step order (a key the board
#   does not carry yet reads not_run), then whatever else sits on the board. Columns:
#   key  step  status  verdict  stale(true|false)  fresh(fresh|pre-push|never run)  kind(seven|gone|other)  marks
#   marks: +RC +AI (descriptionQuality), +ERROR (completed, not stale, no verdict and an error message), +OVERRIDDEN
_board_tsv() {
  jq -r --arg s1 "${STEP1[*]}" --arg s2 "${STEP2[*]}" --arg s3 "${STEP3[*]}" --arg gone "${RETIRED_KEYS[*]}" "$_JQ_CHECK_ERROR"'
    ($s1 | split(" ")) as $S1 | ($s2 | split(" ")) as $S2 | ($s3 | split(" ")) as $S3 | ($S1 + $S2 + $S3) as $S | ($gone | split(" ")) as $G
    | (.checks.dynamicChecks // .dynamicChecks // {}) as $d
    | (($d._problemLastDraftEditedAt) // 0) as $edit
    | ($d | to_entries | map(select(.value|type=="object") | select(.key | startswith("_") | not)) | from_entries) as $o
    | (($S | map({key: ., value: ($o[.] // {status: "not_run"})})) + ($o | to_entries | map(select(.key as $k | ($S | index($k)) == null))))[]
    | .key as $k | .value as $v
    | ($v.output | if type=="string" then (try fromjson catch {}) elif type=="object" then . else {} end) as $out
    | [ $k,
        (if ($S1 | index($k)) != null then "1" elif ($S2 | index($k)) != null then "2" elif ($S3 | index($k)) != null then "3" else "-" end),
        ($v.status // "-"),
        (($out.verdict // "-") | tostring),
        (($v.stale // false) | tostring),
        (if ($v.status // "") == "not_run" then "never run" elif $edit == 0 then "?" elif (($v.completedAt // 0) > $edit) then "fresh" else "pre-push" end),
        (if ($G | index($k)) != null then "gone" elif ($S | index($k)) != null then "seven" else "other" end),
        ((if $k == "descriptionQuality" then ((if ($out.evaluation.requirementCount.blocking // false) then "+RC" else "" end) + (if ($out.evaluation.aiDetection.blocking // false) then "+AI" else "" end)) else "" end)
         + (if ($v.status // "") == "completed" and (($v.stale // false) | not) and (($out.verdict // "-") | tostring) == "-" and (($v | check_error) != "") then "+ERROR" else "" end)
         + (if $d["_" + $k + "Overridden"] != null then "+OVERRIDDEN" else "" end))
      ] | @tsv' "$1"
}

# checklist — the ledger. One row per check, straight from the platform, so the
# agent never re-fires a check that already PASSed. DONE rows cost tokens to re-run and
# return the same answer; only RERUN rows are worth a trigger. A removed key that still sits
# on an old board reads GONE.
cmd_checklist() {
  need_id "${1:-}"
  local f out="/tmp/olympus-checklist-$1.tsv"
  f=$(snap "$1") || exit 1
  _board_tsv "$f" | awk -F'\t' -v OFS='\t' '{
      act = ($7 == "gone") ? "GONE" : ($7 == "other") ? "NEVER" : ($3 == "pending" || $3 == "queued" || $3 == "running") ? "WAIT" : ($3 == "completed" && $5 == "false" && ($4 == "PASS" || $8 ~ /OVERRIDDEN/)) ? "DONE" : "RERUN"
      print act, $1, $3, $4 ($8 ~ /OVERRIDDEN/ ? "+OVERRIDDEN" : ""), ($5 == "true" ? "stale" : ""), $6 }' | sort > "$out"
  { printf 'ACTION\tCHECK\tSTATUS\tVERDICT\tSTALE\tFRESH\n'; cat "$out"; } | _tsv_table
  echo
  info "$(_settled_note "$f")"
  info "saved -> $out   (copy the table into the pinned block of handoff.md; update it every round)"
  info "DONE  = completed, PASS, not stale. Do NOT trigger it again — tokens for the same answer."
  info "RERUN = failed, stale or never run. These are the only rows a trigger is allowed to touch, and only once their step is open (olympus.sh next $1 applies the locks and the token policy)."
  info "GONE  = removed from the platform on 2026-11-17 (${RETIRED_KEYS[*]}): history, never fired, never a blocker."
  info "A DONE row can flip to RERUN later (pushes mark it stale; checks are stochastic). That is"
  info "why the FINAL sweep (olympus.sh run-phase $1 4) re-reads this table before the gate."
  info "Use next to identify the corrected failed target or its prerequisite. A stale prior pass can be selected individually with run-one $1 <key> --target; otherwise hold it until final certification."

}

# audit — verifierIncompleteness was never run by policy (2026-09-12) and was removed from the
# platform on 2026-11-17. Kept as a command so old habits get an answer.
cmd_audit() {
  need_id "${1:-}"
  echo "verifierIncompleteness $RETIRED_NOTE: never run, never read."
  info "What looks for the same thing now: Test Quality (olympus.sh fairness $1: a requirement no test checks, a test that rejects correct code), Reward Hacking (olympus.sh findings $1 rewardHacking) and Trial QA on the graded runs (olympus.sh trialqa $1)."
}

_has_final() { local a; for a in "$@"; do [ "$a" = --final ] && return 0; done; return 1; }

cmd_factmap() {
  sed -n '/^# THE FACT MAP/,/^FACTMAP_DESC/p' "${BASH_SOURCE[0]}" | grep '^#' | sed 's/^# \{0,1\}//'
}

# _plan_rows <snapshot> <final?1> -> one line per check: DO<TAB>STEP<TAB>CHECK<TAB>WHY
#   The seven keys in step order (a key the board does not carry yet is never-run), then whatever
#   else sits on the board: a removed key reads GONE, any other key is never triggered.
#   DO: RUN | WAIT | DONE | HOLD | FIX | LOCKED | GONE | NEVER. The probe, the locks and the token
#   policy are applied here once: `next` prints the rows, `run-phase` fires the RUN rows of a step,
#   `tick` reads the first RUN and the first FIX. <ID> in a WHY is filled in by the caller.
_plan_rows() {
  local f="$1" final="${2:-0}" only="${3:-}" target="${4:-0}" k d act why st fails allfails focus running fk prereqs="" locked
  local board status verdict stale freshness kind marks err
  board=$(_board_tsv "$f") || return 1
  allfails=$(_board_fails "$f")
  focus=$(_active_fail_target "$f")
  fails="$focus"
  running=$(awk -F'\t' '$7=="seven" && $3 ~ /^(pending|queued|running)$/ {print $1}' <<< "$board" | xargs)
  # The one exception during repair is the direct platform prerequisite of a corrected target.
  # A fresh failure still needs a fix, so do not recertify its prerequisites in anticipation.
  for fk in $fails; do
    if awk -F'\t' -v key="$fk" '$1==key && (($4 != "FAIL" && ($3 ~ /^(failed|error|errored)$/ || $8 ~ /\+ERROR/)) || $3 ~ /^(not_run|missing)$/) {found=1} END {exit !found}' <<< "$board" ||
       { [ "$(jq -r --arg k "$fk" '(.checks.dynamicChecks // .dynamicChecks)[$k].stale // false' "$f")" = true ] &&
         [ "$(_inputs_changed_since "$f" "$fk")" != no ]; }; then
      locked=$(lock_of "$f" "$fk")
      [ -z "$locked" ] || prereqs="$prereqs $locked"
    fi
  done
  while IFS=$'\t' read -r k st status verdict stale freshness kind marks; do
    [ "$kind" = seven ] || continue
    [ -z "$only" ] || [ "$only" = "$k" ] || continue
    d=$(probe_one "$f" "$k"); act=${d%% *}; why=${d#* }
    if [ "$act" = WAIT ]; then
      why="$why - wait, do not re-trigger"
    elif [ -n "$focus" ] && [[ " $allfails " == *" $k "* ]] && [ "$k" != "$focus" ] && [[ "$prereqs " != *" $k "* ]]; then
      act=HOLD; why="active repair is $focus; this failure remains deferred, not cleared"
    elif [ "$verdict" = FAIL ] && [[ "$marks" != *OVERRIDDEN* ]] && { [ "$stale" != true ] || [ "$(_inputs_changed_since "$f" "$k")" = no ]; }; then
      act=FIX; why="fix the reported issue and push changed inputs before retrying $k"
    elif [ "$act" = LOCKED ]; then
      why=$(_lock_why "$why")
    elif [ "$status" = completed ] && { [ "$verdict" = PASS ] || [[ "$marks" == *OVERRIDDEN* ]]; } && [ "$stale" != true ]; then
      act=DONE; why="already passing on the live inputs"
    elif [ -n "$running" ]; then
      act=HOLD; why="wait for the in-flight check ($running) before starting another check"
    elif [ -n "$focus" ] && [ "$k" = "$focus" ] && [ "$act" = RUN ] && [ "$(_handoff_target)" = "$focus" ]; then
      why="active repair pinned in handoff.md; run only $k"
    elif [[ " $fails " == *" $k "* ]]; then
      act=RUN
      if [ "$verdict" = FAIL ]; then why="stale after correction; run only $k"
      else
        err=$(_check_error "$f" "$k")
        if [ "$status" = completed ]; then why="execution error without a verdict${err:+ (\"$err\")}; a retry, not a sample: read the error first and, in an outage, wait for the user; then run this key alone"
        else why="execution error without a verdict${err:+ (\"$err\")}; retry this check alone after diagnosis"; fi
      fi
    elif [ -n "$fails" ]; then
      if [[ "$prereqs " == *" $k "* ]] && [ "$act" = RUN ]; then
        why="platform prerequisite for the corrected failed check ($fails); run this key alone"
      else
        act=HOLD; why="repair $fails first"
      fi
    elif [ "$status" = completed ] && { [ "$verdict" = PASS ] || [[ "$marks" == *OVERRIDDEN* ]]; }; then
      if [ "$target" = 1 ] && [ "$only" = "$k" ]; then act=RUN; why="explicitly selected stale repair target"
      elif [ "$final" = 1 ]; then act=RUN; why="stale prior pass on final inputs"
      else act=HOLD; why="stale prior pass; certify once on final inputs with --final"; fi
    elif [ "$act" = PUSH ] || { [ "$status" != not_run ] && [ "$status" != missing ] && [ "$stale" != true ]; }; then
      act=FIX; why="unexpected check status ($status/$verdict); inspect before spending"
    fi
    printf '%s\t%s\t%s\t%s\n' "$act" "$st" "$k" "$why"
  done <<< "$board"
  [ -z "$only" ] || return 0
  while IFS= read -r k; do
    [ "$(step_of "$k")" = "-" ] || continue
    if is_retired "$k"; then printf 'GONE\t-\t%s\tremoved from the platform on 2026-11-17: history, never fired, never a blocker\n' "$k"
    elif [ "$k" = rolloutCoach ]; then printf 'NEVER\t-\t%s\tnot a gate: never triggered (run-one hung 120 s on it, 2026-10-12)\n' "$k"
    else printf 'NEVER\t-\t%s\tnot one of the seven keys: never triggered (the board wins - read references/platform-v4.md section 2)\n' "$k"; fi
  done < <(live_keys "$f")
}

# next — the plan: one row per check, policy + probe + locks applied. Fire ONLY what it says.
cmd_next() {
  need_id "${1:-}"
  local f final=0 focus pinned tsv=0 arg
  for arg in "${@:2}"; do
    case "$arg" in --final) final=1 ;; --tsv) tsv=1 ;; *) die "unknown next option: $arg" ;; esac
  done
  [ "$tsv" = 1 ] || _upstream_notice
  f=$(snap "$1") || exit 1
  if [ "$tsv" = 1 ]; then _plan_rows "$f" "$final"; return; fi
  focus=$(_active_fail_target "$f"); pinned=$(_handoff_target)
  { printf 'DO\tSTEP\tCHECK\tWHY\n'; _plan_rows "$f" "$final" | sed "s/<ID>/$1/g"; } | _tsv_table
  echo
  info "Fire ONLY the RUN rows: olympus.sh run-one $1 <key>, or olympus.sh run-phase $1 <step> for a whole step. HOLD/DONE/FIX/LOCKED/GONE/NEVER rows cost tokens for nothing (FIX = the same bytes it already judged: fix, push, then fire; LOCKED = its prerequisite is not a fresh PASS, and --force does not lift a lock)."
  info "Repair one failed key at a time. Run its required prerequisite only when the platform locks it. After repairs, --final certifies stale passes on frozen inputs."
  if [ -n "$focus" ]; then
    info "ACTIVE TARGET: $focus. Keep the exact top-level handoff line 'ACTIVE_FAILING_TARGET: $focus' through edits and stale results; replace it only after this key is a fresh PASS."
  elif [ -n "$pinned" ] && [ "$pinned" != none ]; then
    info "ACTIVE TARGET CLEARED: $pinned is a fresh PASS. Change the handoff marker to 'ACTIVE_FAILING_TARGET: none' before the final sweep."
  else
    info "ACTIVE TARGET: none. Keep the exact top-level handoff line 'ACTIVE_FAILING_TARGET: none'; when a check fails, replace none with that key before editing."
  fi
  info "$(_settled_note "$f")"
  info "Fact map (what your next push will stale): olympus.sh factmap"
}

cmd_run_one() {
  need_id "${1:-}"; [ -n "${2:-}" ] || die "usage: olympus.sh run-one <ID> <checkKey> [--target|--final] [--force]"
  local id="$1" k="$2"; shift 2 || true
  local _a gen=""
  for _a in "$@"; do case "$_a" in --force|--final|--target) ;; --use-general-tokens) gen="--use-general-tokens" ;;
    *) die "run-one: unknown option or stray argument '$_a' - nothing was fired. Options: --target --final --use-general-tokens --force." ;; esac; done
  [ "$k" = scopeGate ] && die "scopeGate is not a valid check key. Read it with 'olympus.sh scopegate $id'; refresh it with 'olympus.sh scopegate-run $id --force' (after prechecks-run)."
  is_retired "$k" && die "$k $RETIRED_NOTE"
  [ "$(step_of "$k")" != "-" ] || die "$k is not one of the seven check keys (${QUALITY_KEYS[*]})."
  local mode=""
  if _has_flag --target "$@"; then
    _has_final "$@" && die "Choose either --target or --final for the selected check."
    mode=--target
  elif _has_final "$@"; then mode=--final; fi
  node "$(prechecks_mjs)" check-run "$id" "$k" $gen $mode
}

# Shared by the Bash driver and direct prechecks.mjs check-run. Reads only.
cmd_check_eligible() {
  need_id "${1:-}"
  local id="$1" k="${2:-}"
  shift 2
  local f="" final=0 target=0 row act st key why step
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --snapshot) [ -r "${2:-}" ] || die "Missing quality-check snapshot."; f="$2"; shift ;;
      --final) final=1 ;;
      --target) target=1 ;;
      *) die "Unknown check eligibility option: $1" ;;
    esac
    shift
  done
  if [ -z "$f" ]; then f=$(snap "$id") || return 1; fi
  jq -e '(.checks.dynamicChecks // .dynamicChecks) | type == "object"' "$f" >/dev/null || die "Quality checks could not be read."
  case "$k" in
    step-[123])
      step=${k#step-}
      [ -z "$(_active_fail_target "$f")" ] || die "Use run-one to repair the active check; this phase is held."
      local rows
      rows=$(_plan_rows "$f" 0) || return 1
      while IFS=$'\t' read -r act st key why; do
        [ "$st" != "$step" ] || [ "$act" = RUN ] || die "$key is $act: $why. Use run-phase to select eligible checks."
      done <<< "$rows"
      ;;
    *)
      [ "$(step_of "$k")" != "-" ] || die "unknown check key $k"
      row=$(_plan_rows "$f" "$final" "$k" "$target") || return 1
      IFS=$'\t' read -r act st key why <<< "$row"
      [ "$act" = RUN ] || die "$k is ${act:-unknown}: ${why:-no eligible row on the live board}"
      ;;
  esac
}

# run-sq — alias kept for old habits: solutionQuality alone, fired when it probes RUN.
cmd_run_sq() { local id="${1:-}"; shift || true; cmd_run_one "$id" solutionQuality "$@"; }

# Prechecks: the stock `olympus checks run-prechecks` calls stages.runPrecheckStage and
# returns a bare "Server Error" for every stage. The portal's Re-run Checks button calls
# a different action (contributorTokens.runAllChecksWithToken). prechecks.mjs, beside this
# script, replays that call. It SPENDS precheck tokens exactly like the portal click, so
# it is gated the same way a Dockerfile push is: ask the user before every run.
# setup.sh links this script into /usr/local/bin on the web; the helpers live beside the real file.
_script_dir() {
  local s="${BASH_SOURCE[0]}" d
  while [ -L "$s" ]; do
    d="$(CDPATH= cd -P "$(dirname "$s")" && pwd)"; s="$(readlink "$s")"
    case "$s" in /*) ;; *) s="$d/$s" ;; esac
  done
  CDPATH= cd -P "$(dirname "$s")" && pwd
}

# the skills root(s): the checkout this script lives in (symlinks followed), the project's .claude/skills, a home's.
_skills_roots() {
  printf '%s\n' "$(cd "$(_script_dir)/../.." 2>/dev/null && pwd -P)" "${CLAUDE_PROJECT_DIR:+$CLAUDE_PROJECT_DIR/.claude/skills}" "$PWD/.claude/skills" "$HOME/.claude/skills" /root/.claude/skills | awk 'NF && !seen[$0]++'
}
_skill_file() {  # _skill_file <skill> <relative path>: the first existing copy across the roots
  local r; while IFS= read -r r; do [ -e "$r/$1/$2" ] && { printf '%s\n' "$r/$1/$2"; return 0; }; done < <(_skills_roots); return 1
}
prechecks_mjs() { echo "$(_script_dir)/prechecks.mjs"; }
fpwall_py()     { echo "$(_script_dir)/fpwall.py"; }

cmd_run_prechecks() {
  need_id "${1:-}"
  local id="$1"; shift || true
  _has_force "$@" || die "prechecks-run spends platform tokens (same as the portal's Re-run Checks → Confirm).
  Ask the user first, then re-run with --force:  olympus.sh prechecks-run $id --force
  Preview the payload without spending:          olympus.sh prechecks-run $id --dry-run"
  local args=() a
  for a in "$@"; do [ "$a" = --force ] || args+=("$a"); done
  _has_flag --dry-run "$@" || _prechecks_eligible "$id" || return 1
  node "$(prechecks_mjs)" run "$id" ${args[@]+"${args[@]}"}   # bash 3.2 calls an empty "${args[@]}" unbound under set -u
}

cmd_prechecks_wait() {
  need_id "${1:-}"
  local id="$1"; shift || true
  node "$(prechecks_mjs)" wait "$id" "$@"
}

# dupscan — the platform's duplicate verdict on the current bytes: the `plagiarism` row of the
# problem_and_tests stage (embedding similarity against every problem on the platform, all
# contributors; fail over ~0.9 or a byte-identical patch) and the `llm_dedup` row of the
# plagiarism_review stage (overall distinct | similar_idea | derivative | duplicate, one verdict per
# candidate). Read-only by default; --force fires ONE precheck run (the portal action, the five
# stages together, about 12 tokens) and waits for it. The two sanctioned firings are author's Step 0
# (the dedup probe on the issue's own ask, before any research) and the scope probe (the user's
# standing order of 2026-10-30: "scan them on the platform for duplication before working on them").
# Exit 0 CLEAR, 1 DUPLICATE, 2 REVIEW (similar_idea, or similarity at or over 0.8: read the
# candidates), 3 NO RUN (no completed run on the current version, a stage skipped for a missing
# field, or still running).
cmd_dupscan() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local out since rc _a
  for _a in "$@"; do case "$_a" in --force) ;; *) die "dupscan: unknown option or stray argument '$_a' - nothing was fired. Its one option is --force (fire a precheck run, then read it); without it dupscan only reads." ;; esac; done
  if _has_force "$@"; then
    _prechecks_eligible "$id" || return 1
    out=$(node "$(prechecks_mjs)" run "$id" --json 2>&1) || {
      # the trigger's own words decide: "NOT clicked" is a refusal, "Do NOT click again" / UNKNOWN is a click whose outcome is not known
      printf '%s\n' "$out" | grep -E '^web |^cli |"error"|[Ee]rror|UNKNOWN' | sed 's/^ */  /' | head -8 >&2
      case "$out" in *"Do NOT click again"*|*UNKNOWN*|*"Treat it as fired"*) die "dupscan: the precheck run was CLICKED and its outcome is not known (the lines above). Do not fire it again: olympus.sh status $id and node $(prechecks_mjs) balance $id --ledger 5 first." ;; esac
      die "dupscan: the precheck run was not started (the lines above say why; nothing was spent)"; }
    since=$(printf '%s' "$out" | jq -r '.since // empty' 2>/dev/null)
    info "dupscan: precheck run triggered on $id (one run, the five stages); waiting"
    node "$(prechecks_mjs)" wait "$id" ${since:+--since "$since"} >&2; rc=$?
    [ "$rc" = 3 ] && { echo "DUPSCAN: NO RUN - still running; read it with: olympus.sh dupscan $id"; return 3; }
  fi
  local f; f=$(snap "$id") || exit 1
  jq -r '
    def newest(st): ([.prechecks[]? | select(.stageId==st)] | sort_by(._creationTime) | last) // {};
    (newest("problem_and_tests")) as $pt | (newest("plagiarism_review")) as $pr |
    (first($pt.checks[]? | select(.key=="plagiarism")) // {}) as $pl |
    (first($pr.checks[]? | select(.key=="llm_dedup")) // {}) as $dd |
    ($pl.details.similarProblems // []) as $sp |
    ($dd.details.perCandidate // []) as $pc |
    {
      run_at: (if ($pt._creationTime // 0) > 1000 then ($pt._creationTime / 1000 | todate) else "-" end),
      age_min: (if ($pt._creationTime // 0) > 1000 then ([0, ((now - ($pt._creationTime / 1000)) / 60 | floor)] | max) else -1 end),
      pt_status: ($pt.status // "missing"), pr_status: ($pr.status // "missing"),
      pl_status: ($pl.status // "missing"), pl_msg: ($pl.message // ""),
      pl_max: (([$sp[].similarity] | max) // 0), pl_n: ($sp | length),
      dd_status: ($dd.status // "missing"), dd_overall: ($dd.details.overall // "-"), dd_msg: ($dd.message // ""),
      dd_counts: ([$pc[].verdict] | group_by(.) | map({(.[0]): length}) | add // {}),
      dd_terminal: ([$pc[] | select(.verdict=="derivative" or .verdict=="duplicate")] | length),
      cands: [$pc[] | {verdict, confidence, isOlder, line: ((.one_liner // .reason // (if .submission_summary then "(describes OUR draft, not theirs) " + .submission_summary else "" end)) | .[0:150])}]
    } |
    "RUN\t\(.run_at)\t\(.age_min)\t\(.pt_status)\t\(.pr_status)",
    "PLAG\t\(.pl_status)\t\(.pl_max)\t\(.pl_n)\t\(.pl_msg)",
    "DEDUP\t\(.dd_status)\t\(.dd_overall)\t\(.dd_terminal)\t\(.dd_counts | to_entries | map("\(.key) \(.value)") | join(", "))\t\(.dd_msg)",
    (.cands[] | "CAND\t\(.verdict)\t\(.confidence // "-")\t\(.isOlder // "-")\t\(.line)")
  ' "$f" > "/tmp/olympus-dupscan-$id.tsv" || die "dupscan: could not read the precheck rows"
  local run_at age pt pr pls plmax pln plmsg dds ddo ddt ddc ddm verdict why
  IFS=$'\t' read -r _ run_at age pt pr < <(grep '^RUN' "/tmp/olympus-dupscan-$id.tsv")
  IFS=$'\t' read -r _ pls plmax pln plmsg < <(grep '^PLAG' "/tmp/olympus-dupscan-$id.tsv")
  IFS=$'\t' read -r _ dds ddo ddt ddc ddm < <(grep '^DEDUP' "/tmp/olympus-dupscan-$id.tsv")
  echo "DUPSCAN $id  latest precheck run $run_at ($( [ "$age" -ge 0 ] 2>/dev/null && echo "$age min ago" || { [ "$pt" = missing ] && echo "none" || echo "its time is not known to the CLI"; } ); stages problem_and_tests=$pt plagiarism_review=$pr)"
  printf '  plagiarism   %-8s max similarity %.3f over %s candidates%s\n' "$pls" "${plmax:-0}" "${pln:-0}" "${plmsg:+  ($plmsg)}"
  printf '  llm_dedup    %-8s overall %s%s%s\n' "$dds" "$ddo" "${ddc:+  [$ddc]}" "${ddm:+  ($ddm)}"
  grep '^CAND' "/tmp/olympus-dupscan-$id.tsv" | awk -F'\t' '{ printf "    - %-12s conf %-5s older %-5s %s\n", $2, $3, $4, $5 }'
  local plmax_i; plmax_i=$(awk -v x="${plmax:-0}" 'BEGIN { printf "%d", x * 1000 }'); plmax=$(awk -v x="${plmax:-0}" 'BEGIN { printf "%.3f", x }')
  if [ "$pt" = missing ] || [ "$pls" = missing ]; then verdict="NO RUN"; why="no precheck run on this problem yet - fire one: olympus.sh dupscan $id --force (about 12 tokens)"
  elif [ "$pls" = skipped ] || [ "$dds" = skipped ] && [ "$ddo" = "-" ] && [ "$pls" != pass ]; then verdict="NO RUN"; why="a stage skipped for a missing field (commit hash, test patch, description): complete the draft, fire again"
  elif [ "$pls" = fail ] || [ "$ddo" = derivative ] || [ "$ddo" = duplicate ] || [ "${ddt:-0}" -gt 0 ]; then verdict="DUPLICATE"; why="plagiarism $pls ($plmsg), llm_dedup $ddo${ddt:+, $ddt terminal candidate(s)} - do not build this seed; burn it and take the next backup"
  elif [ "$ddo" = similar_idea ] || [ "$plmax_i" -ge 800 ]; then verdict="REVIEW"; why="llm_dedup $ddo, max similarity ${plmax} - read the candidates above; the contract must not share their core"
  elif [ -z "$pt" ] || [ "$pt" = running ] || [ "$pt" = pending ] || [ -z "$pls" ]; then verdict="NO RUN"; why="the run is still in flight: prechecks-wait $id, then dupscan again"
  else verdict="CLEAR"; why="plagiarism $pls at ${plmax}, llm_dedup ${ddo} - not a duplicate on the platform as of this run"
  fi
  echo "DUPSCAN: $verdict - $why"
  case "$verdict" in CLEAR) return 0 ;; DUPLICATE) return 1 ;; REVIEW) return 2 ;; *) return 3 ;; esac
}
# The other waits live in prechecks.mjs too (scopegate-wait, build-wait, trialqa-wait, reeval-wait):
# 100 s a call, exit 3 = still running, last line `NEXT:`.

# ------------------------------------------------- rollouts, Trial QA, submit --

# score — the payout reading under criteria v4 (2026-11-17; references/platform-v4.md section 5),
# information only. INTERNAL: printed for the operator, never quoted in chat, handoff.md or any
# artifact; decisions are reported as solve counts and context (sequence length). The reward rises
# with the average sequence length of ORION'S SOLVING RUNS, from the range minimum at 256K to the
# maximum at 768K ($175-$220 announced on 17 Nov); when only Vega solves the task, the SHORTEST Orion
# run is the measure instead (the portal's guide, read 2026-11-21). The shape between the two ends
# is unverified: a straight line is assumed here and marked so (about $0.09 per 1K). Orion's solve
# rate is a row (at most 25 %; 0 is fine when Vega solves it), never a lever. A problem accepted
# before 17 Nov 2026 carries the older payoutBreakdown (scale v2); it is printed as recorded.
cmd_score() {
  need_id "${1:-}"
  local id="$1" f="/tmp/olympus-problem-$1.json" rf="/tmp/olympus-runs-$1.json" j
  _cli problems view "$id" --json > "$f" 2>/dev/null || die "problems view failed"
  { _cli runs view "$id" --json > "$rf" 2>/dev/null && jq -e 'type=="object" and has("runs") and has("criteria")' "$rf" >/dev/null 2>&1; } || die "the runs could not be read - nothing is fired, and nothing is judged, on a board that was not read. olympus.sh auth (is the shipd CLI signed in? on the browser fallback: is the session up?), then run this again."
  j=$(_bar "$rf")
  printf '%s' "$j" | jq -r --arg id "$id" '
    def k: if . == null then "-" else "\((. / 1000) | round)K" end;
    (.pools // {}) as $p | ($p.orion // {}) as $o | ($p.vega // {}) as $v
    | (if ($o.passes // 0) > 0 then $o.avgPassSequenceLength elif ($v.passes // 0) > 0 then $o.minSequenceLength else null end) as $a
    | (if ($o.passes // 0) > 0 then "the average of the solving Orion runs" elif ($v.passes // 0) > 0 then "the shortest Orion run (only Vega solved it)" else "-" end) as $what
    | (if $a == null then null else ([0, ([1, (($a - 256000) / 512000)] | min)] | max) end) as $s
    | "payout reading for \($id) (criteria v4, rows of 2026-11-21)   [internal: never quoted in chat, handoff.md or any artifact; information only]",
      "  context     the measure: \($what) = \($a | k)   (Orion: \($o.passes // 0) solve(s), \($o.passesMeasured // 0) measured; shortest run \($o.minSequenceLength | k); the scale: the range minimum at 256K, the maximum at 768K)",
      (if ([.rows[]? | select(.id == "passSequenceLength") | .status] | first) == "fail" then "  position    passSequenceLength FAILS on these runs (the shortest \(if ($o.passes // 0) > 0 then "solving run \($o.minPassSequenceLength | k)" else "run \($o.minSequenceLength | k)" end), under 256K): there is no payout to read on this version (2ctx)"
       elif $a == null then "  position    no solve on Orion or Vega yet (or not measured): nothing to place on the scale"
       elif $a < 256000 then "  position    under 256K: passSequenceLength FAILS on these runs - there is no payout to read until the length row passes (2ctx)"
       else "  position    \(($s * 100) | round) % of the way from 256K to 768K -> about $\((175 + 45 * $s) | round) of the announced $175-$220   (a STRAIGHT LINE is assumed; the shape between the ends is unverified)" end),
      "  solves      Orion \($o.passes // 0)/\($o.working // 0)  Vega \($v.passes // 0)/\($v.working // 0)   (the bar since 9 Dec 2026: 4 Orion runs, Vega only for the solve; Orion at most 25 %, 0 is fine when Vega solves it; a solve on either; Nova is not judged)",
      "  rows        \([.rows[]? | "\(.id)=\(.status)"] | join("  "))",
      "  lever       on the assumed line +10K on the measure is about +$0.88; nothing else moves the reading"' 2>/dev/null \
    || warn "the bar could not be read (criteria.mjs / node?)"
  jq -r 'if .payoutBreakdown then (.payoutBreakdown as $b | "  recorded on acceptance (criteria v\($b.criteriaVersion // "?"), scale \($b.scaleVersion // "v1")): amount \($b.amount // "-") of \($b.min // "-")-\($b.max // "-")  combined \($b.combinedScore // "-")  passRate \($b.passRateScore // "-")  sequence \($b.sequenceScore // "-") (avg \($b.avgSequenceLength // "-"))  metric(v1) \($b.metricScore // "-")  rubric \($b.rubricScore // "-")") else empty end' "$f"
}

# criteria — THE BAR, free: criteria.mjs on a fresh `runs view --json` (the server's pools, the four
# agent rows, the portal's banner, the STATE and the PLAN with its cost, Trial QA's state and price).
# --json passes through.
cmd_criteria() {
  need_id "${1:-}"
  _upstream_notice
  local id="$1"; shift || true
  local rf="/tmp/olympus-runs-$id.json"
  _cli runs view "$id" --json > "$rf" 2>/dev/null || die "runs view failed"
  _collect ingest runs "$id" "$rf"
  node "$(criteria_mjs)" "$id" --file "$rf" --eval "$ROLLOUT_EVAL" --first "$FIRST_CODENAME" "$@"
}

# liveset — every batch with LIVE/stale: what the platform's criteria read on the current bytes.
# Staleness is content-keyed: a byte-exact revert brings an older batch back to LIVE and drops
# every fix bundled since (2026-09-23 research, three problems).
cmd_liveset() {
  need_id "${1:-}"
  local f="/tmp/olympus-runs-$1.json"
  _cli runs view "$1" --json > "$f" 2>/dev/null || die "runs view failed"
  jq -r '(if type=="array" then . else (.runs // []) end)
    | group_by(.batchTag)
    | map({tag: (.[0].batchTag // "?"), name: (.[0].batchName // "-"), t: (map(.createdAt // 0) | min), n: length,
           live: (map(select((.stale // false)|not)) | length),
           pass: (map(select(((.stale // false)|not) and ((.verdict // .output.verdict // "") | tostring | startswith("PASS")))) | length),
           hinted: (.[0].hinted // false)})
    | sort_by(.t) | .[]
    | "\(if .live > 0 then "LIVE " else "stale" end)  \(.name)\t\(.tag|tostring|.[0:14])\t\(.t/1000 | todate)\tn=\(.n) live=\(.live) pass(live)=\(.pass)\(if .hinted then " hinted" else "" end)"' "$f"
  info "LIVE = on the current content. The bar's pools (Orion / Vega; Nova is not judged) and Trial QA read the live unhinted runs of the CURRENT agent line-up: a run made under a previous line-up is LIVE here and still outside the pools (olympus.sh rollouts <ID> reads the server pools). A byte-exact revert brings an older batch back to LIVE and drops every fix bundled since: revert with the test-name and constant diff in front of you."
}

# review — reviews ended on 2026-11-17: a submission is accepted and paid at submit, once Trial QA has
# passed, and nobody reviews it afterwards. What is left to read is the record of a problem that
# was submitted before that day (its review, and the payout recorded on acceptance). Read-only.
cmd_review() {
  need_id "${1:-}"
  local f="/tmp/olympus-problem-$1.json"
  _cli problems view "$1" --json > "$f" 2>/dev/null || die "problems view failed"
  _collect ingest problem "$1" "$f"
  echo "Reviews ended on 2026-11-17: acceptance is at submit, once Trial QA has passed (olympus.sh trialqa-verdict $1, then olympus.sh submit $1). Nothing here is waited for."
  jq -r '
    def sc: if . == null then "-" else tostring end;
    {status, verdict: .managerVerdict, reviewState: .latestVersion.reviewState, version: .latestVersion.version,
     n: ((.reviews // [])|length)} as $h
    | "status=\($h.status)  state=\($h.reviewState // "-")  v\($h.version)  records before 17 Nov 2026: \($h.n)\(if $h.verdict then "  (closing verdict then: \($h.verdict))" else "" end)",
      (if ($h.n // 0) == 0 then empty else
        (.reviews | sort_by(.submittedAt) | last) as $r
        | "--- the last record (pre-v4): \($r.outcome // "-") by \($r.reviewerName // "?") on v\($r.versionNumber // "?") at \(($r.submittedAt // 0) / 1000 | todate)",
          "scores then: description=\($r.fieldBands.description.band|sc) tests=\($r.fieldBands.tests.band|sc) solution=\($r.fieldBands.solution.band|sc)  quality=\($r.qualityScore // "-")",
          "--- feedback", ($r.feedback // "(none)"),
          "--- tests reasoning", ($r.fieldBands.tests.reasoning // "(none)"),
          "--- solution reasoning", ($r.fieldBands.solution.reasoning // "(none)"),
          "--- other notes", ($r.otherNotes // "(none)"),
          "--- inline comments (\(($r.inlineComments // [])|length))",
          (($r.inlineComments // [])[] | "  [\(.file // .field // "?")\(if .line then ":\(.line)" else "" end)] \(.body // .comment // .text // tostring)")
      end)' "$f"
  jq -r 'if .payoutBreakdown then (.payoutBreakdown as $b | "payout recorded on acceptance (criteria v\($b.criteriaVersion // "?")): amount \($b.amount // "-") of \($b.min // "-")-\($b.max // "-")  combined \($b.combinedScore // "-")") else "payout: not recorded (it appears on acceptance) - the v4 reading: olympus.sh score <ID>" end' "$f"
}

# The rollouts under criteria v4 as the platform revised it on 2026-11-21 (references/platform-v4.md,
# the 2026-11-21 section). The bar is four agent rows on the live, unhinted runs of the current
# line-up. Two models are judged, Orion and Vega; NOVA IS OPTIONAL AND NOT JUDGED:
# codenameCoverage (since 2026-12-09 "Rollouts on Orion": at least 4 runs complete on Orion; before, on EACH of Orion and Vega),
# orionPassRate ("Orion rarely solves it": at most 25 %; 0 % is fine when Vega solves it),
# solvable ("Solvable": Orion or Vega solves it in at least one run; its own row, passStructure, for a few hours on 21 Nov) and
# passSequenceLength ("Long Orion runs": EVERY Orion run that solves it carries at least 256K tokens
# of sequence length; when no Orion run solves it, EVERY Orion run must - the shortest run is read,
# not the average). Gone since 2026-11-18: "Nova never solves it", "Vega rarely solves it" (Vega has
# no cap), "at least one Orion solve" and the average. The codenames are slots the platform binds to
# a hidden CLI + model + effort; a line-up change drops every older run from the pools, so the
# SERVER's pools (runs view --json .criteria.olympusV2Pools = { nova, orion, vega } - the key kept
# its v2 name) are the truth and criteria.mjs reads them. criteria.mjs is the planner; nothing here
# recomputes it. Entry gate: `gate` must print GO (prechecks, the Scope Gate, the image and the
# seven checks fresh and green). The course, by plan state:
#   FIRST           nothing live: the probe - 1 Orion (16 tokens). Orion carries every row that can
#                   fail for good on a version (the 25 % cap, the length bar): its first run is read
#                   before the other three are paid for
#   ORION           Orion short of 4: the rest of it
#   COHORT          Orion at 4 within the cap, the length row not failing and no solve yet: ONE Vega on
#                   the same bytes (the 2026-12-09 rule: Vega is not counted for coverage, only its solve),
#                   again after each Vega fail, at most 4. A long Orion solve in four goes straight to FULL.
#                   Under the 2026-11-21 rule (a board whose coverage row names Vega): Vega to 4
#   TOO_EASY_ORION  Orion over 25 %, or two solves before eight runs       -> 2emh (--more = one dilution round)
#   CONTEXT_SHORT   solve: an Orion SOLVING run under 256K (permanent on these bytes)        -> 2ctx
#                   run:   no Orion solve, Orion at 4+, its shortest run under 256K          -> 2ctx, or an Orion
#                          solve at 256K or more (more Orion on the user's word)
#                   probe: no Orion solve yet, Orion short of 4, a run under 256K: the no-solve route is
#                          closed on these bytes                                              -> 2ctx (--more continues)
#   TOO_HARD        Orion at 4+ and Vega at 4 with no solve -> 2hld in the user's order (2026-10-22):
#                   `closest` (the closest run of either model; an Orion pick must be at 256K or more),
#                   review the failures against the contract; replay every unchanged graded candidate
#                   on baseline and new tests after a justified repair.
#   MEASURING       the worker has not measured an Orion run yet: wait, nothing to fire
#   WAIT            runs in flight: rollouts-wait; push nothing
#   FULL            every row passes: no batch - replay + the shadow panel on every solve, failmap on
#                   every fail, trialqa-gate -> trialqa-run -> trialqa-verdict. PASSED -> submit =
#                   accepted and paid. FAILED -> fix what the report names -> push -> the staled
#                   checks in step order -> reeval-run (a tests/solution-only repair) or a fresh cohort.
# Evaluator: Orion (codex_cli) - the platform's own choice for this account; OLYMPUS_EVAL overrides.
# Always the codenames (orion|vega; nova only on the user's word), never a preset (the platform's
# "full" preset still buys 4 Nova) and never run-all. The trigger is prechecks.mjs runs-run, which
# on the CLI source is `shipd runs start <ID> --mix "<Solver>:<n>/<Evaluator>"`.
ROLLOUT_EVAL="${OLYMPUS_EVAL:-orion}"
# The probe codename (v4): orion. OLYMPUS_FIRST=vega|all is another shape on the user's word.
# Runs are never cancelled (the user's rule, 2026-10-18): push and newversion refuse while any run
# is in flight, whatever the reason.
FIRST_CODENAME="${OLYMPUS_FIRST:-orion}"
NEAR_MISS="${OLYMPUS_NEAR_MISS:-1}"       # a Nova run that misses a solve by this many hidden tests or fewer is reported: information only (Nova is not judged since 2026-11-21)
MIN_RUNS=4; MAX_PCT=25; ORION_MIN_PASS_SEQ=256000   # the platform's v4 constants, for messages and `closest` (criteria.mjs holds the arithmetic)
POOL="${OLYMPUS_POOL:-8}"                 # the runs Trial QA's base price covers (30 for the first 8 graded runs since 2026-12-09, 12 before; +5 a run beyond); the bar counts 4 Orion and one solve on either

criteria_mjs() { echo "$(_script_dir)/criteria.mjs"; }
# _bar <runs.json> [--more] - the whole v4 read as JSON (pools, rows, banner, plan, Trial QA).
_bar() {
  local f="$1"; shift || true
  node "$(criteria_mjs)" --file "$f" --json --eval "$ROLLOUT_EVAL" --first "$FIRST_CODENAME" "$@" 2>/dev/null || echo '{}'
}
# _plan_fields <bar json> - STATE|batches|tokens|why|kind   (batches as "3 Orion" or "4 Vega")
_plan_fields() {
  printf '%s' "$1" | jq -r '[(.plan.state // "UNKNOWN"), ((.plan.batches // []) | map("\(.count) \(.codename)") | join(" + ")), ((.plan.tokens // 0)|tostring), (.plan.why // "criteria.mjs could not read the runs"), (.plan.kind // "")] | join("|")' 2>/dev/null || echo "UNKNOWN|||criteria.mjs failed|"
}
# _pool_state <runs.json> [--more] - the same five fields, straight from a runs file
_pool_state() { _plan_fields "$(_bar "$1" "${@:2}")"; }
# _pool_line <bar json> - "Orion 1/4 Vega 0/4" (solves/working of the server's pools, +n running; Nova
#   is appended only when it has runs, marked as not judged)
_pool_line() {
  printf '%s' "$1" | jq -r '([(.pools.orion // {codename: "Orion"}), (.pools.vega // {codename: "Vega"})]
      | map("\(.codename // "?") \(.passes // 0)/\(.working // 0)\(if (.running // 0) > 0 then "+\(.running) running" else "" end)") | join(" "))
    + ((.pools.nova // {}) as $n | if (($n.working // 0) + ($n.running // 0)) > 0 then " (Nova \($n.passes // 0)/\($n.working // 0)\(if ($n.running // 0) > 0 then "+\($n.running) running" else "" end), not judged)" else "" end)' 2>/dev/null || echo "Orion 0/0 Vega 0/0"
}
# _tq_record <ID> <runs.json> - the server's Trial QA record as JSON: off the runs view when it
#   carries one (.falsePositiveCheck - the old FP check's endpoint with a new job), else asked of
#   the platform (prechecks.mjs trialqa --json). {} when there is none.
_tq_record() {
  local r; r=$(jq -c 'if (type == "object" and has("falsePositiveCheck")) then (.falsePositiveCheck // {}) else empty end' "$2" 2>/dev/null)
  if [ -z "$r" ]; then r=$(node "$(prechecks_mjs)" trialqa "$1" --json 2>/dev/null | jq -c '. // {}' 2>/dev/null); fi
  [ -n "$r" ] && [ "$r" != null ] || r='{}'
  printf '%s' "$r"
}
# _tq_refunded <ID> <record.json> - a request that ended with no verdict and its charge returned (state not_run
#   or none, refunded true) prints the REFUNDED line and returns 0; any other record returns 1. Trial QA did run:
#   it is not NOT_RUN (gVisor #5270, 9 Dec 2026: refundedCharge.tokens 30, no resultSummary; the watcher read
#   NOT_RUN and stopped). prechecks.mjs trialqa and trialqa-wait print the same line.
_tq_refunded() {
  local tok
  jq -e '((.state // "not_run") == "not_run") and (.refunded == true)' "$2" >/dev/null 2>&1 || return 1
  tok=$(jq -r '.refundedCharge | if type == "object" then (.tokens // empty) elif type == "number" then . else empty end' "$2" 2>/dev/null)
  echo "TRIAL QA: REFUNDED - the last request ended without a verdict (refunded: true${tok:+, $tok tokens returned}): a platform-side abort, nothing in the inputs was named, and no verdict changed. Re-firing is the user's call -> olympus.sh trialqa-run $1 (the user fires it)"
}
# _tq_run_verdicts <runs.json> - Trial QA's ruling on each live graded run, read where the platform
#   writes it: `runs view --json .runs[].verdict` (InvokeAI #10056, Dec 2026). Reviewed runs read
#   PASS_VERIFIED, FAIL_VERIFIED, FAIL_FALSE_PASS (a wrong pass) or FAIL_UNFAIR_TEST (an unfair fail);
#   PASS_UNVERIFIED / FAIL_UNVERIFIED are not reviewed yet. Live = completed, not stale, not scratched.
_tq_run_verdicts() {
  jq -r '[(.runs // [])[] | select(.status == "completed" and (.stale // false) == false and (.scratched // false) == false)] as $l
    | if ($l | length) == 0 then "  per-run verdicts: no live graded run" else
      ($l | map(select(.verdict == "FAIL_FALSE_PASS")) | length) as $fp
      | ($l | map(select(.verdict == "FAIL_UNFAIR_TEST")) | length) as $uf
      | ($l | map(select((.verdict // "") | test("UNVERIFIED$"))) | length) as $uv
      | "  per-run verdicts (\($l | length) live graded run(s), runs view .runs[].verdict): \($fp) wrong pass(es) [FAIL_FALSE_PASS], \($uf) unfair fail(s) [FAIL_UNFAIR_TEST], \($uv) not reviewed",
        ($l | sort_by(.taskAgentCodename // "", .label // "")[]
          | "    \(.label // "?")  \((.id // "?") | tostring | .[0:12])  \(.verdict // "-")\((.output.sequenceLength // null) as $s | if $s then "  seq \(($s / 1000) | floor)K" else "" end)\(if .verdict == "FAIL_FALSE_PASS" then "   <- wrong pass" elif .verdict == "FAIL_UNFAIR_TEST" then "   <- unfair fail" else "" end)")
      end' "$1" 2>/dev/null || true
}
# _is_done <problem status> <review state> - submitted or accepted: nothing fires any more
_is_done() { [ "$1" = accepted ] || printf '%s %s' "$1" "$2" | grep -qiE 'accepted|finalizing|submitted'; }
# _prechecks_state <snapshot> -> none | running | fail | ok : the newest entry of every precheck stage, off the board
_prechecks_state() {
  jq -r '(.checks.stages // .prechecks // []) as $s
    | if ($s | length) == 0 then "none"
      else ($s | group_by(.stageId) | map(max_by(._creationTime // 0))) as $l
        | if any($l[]; .status == "pending" or .status == "queued" or .status == "running") then "running"
          elif any($l[]; .status == "fail" or .status == "failed") then "fail" else "ok" end end' "$1" 2>/dev/null || echo none
}
_prechecks_eligible() {
  local id="$1" f st aggregate stale fails
  f=$(snap "$id") || return 1
  st=$(_prechecks_state "$f")
  aggregate=$(ready_row "$f" prechecks)
  stale=$(jq -r '(.checks.readiness // .readiness).criteria[]? | select(.id=="prechecks") | .stale // false' "$f")
  [ "$st" != running ] || die "Prechecks are in flight. Wait for the current run."
  if [ "$stale" != true ] && { [ "$aggregate" = pass ] || [ "$aggregate" = warn ]; }; then
    die "Prechecks already pass on the live inputs. Read their results without triggering another run."
  fi
  if [ "$st" = fail ] && [ "$stale" != true ]; then
    die "Prechecks failed on the live inputs. Correct and push the reported issue before retrying."
  fi
  if [ "$st" = ok ] && sg_unlocked "$f"; then
    fails=$(_active_fail_target "$f")
    [ -z "$fails" ] || die "Stale prechecks are held while $fails is being repaired; the Scope Gate already unlocks quality checks."
  fi
}
# _prerollout <ID> <snapshot> -> "" when the rollout gate's rows are green, else the rows that are not,
#   "; "-joined: the readiness rows prechecks / scopeGate / dynamicChecks (pass or warn is green; a
#   stale row reads fail) and the image (built and current).
_prerollout() {
  local id="$1" f="$2" out="" r st d img
  for r in prechecks scopeGate dynamicChecks; do
    st=$(ready_row "$f" "$r")
    case "$st" in
      pass|warn) ;;
      *) d=$(ready_detail "$f" "$r"); out="${out:+$out; }$r=$st${d:+ ($d)}" ;;
    esac
  done
  img=$(image_state "$id" "$f")
  if [ "$img" != BUILT ]; then d=$(harbor_note "$f"); out="${out:+$out; }image=$img${d:+ ($d)}"; fi
  printf '%s' "$out"
}

# gate (alias: bands, kept for old habits) — THE ROLLOUT GATE, free. Since 2026-11-17 there is no
# review to wait for: rollouts open when the platform's own locks are open - the readiness rows
# prechecks, scopeGate and dynamicChecks ("Quality Checks n/7") all pass and fresh, and the image
# built and current. It prints the bar (criteria.mjs --brief), then exactly one STATE line and one
# ROLLOUTS line:
#   STATE: DONE                     HOLD   exit 2   submitted / accepted: nothing fires
#   STATE: PRE-ROLLOUT (<rows>)     NO-GO  exit 1   a row above is not green: the pre-rollout steps first
#   STATE: SUBMIT                   HOLD   exit 2   Trial QA passed and canSubmit is true: olympus.sh submit
#   STATE: TRIAL QA (<its state>)   HOLD   exit 2   every row passes; Trial QA has not passed yet
#   STATE: ROLLOUTS (<plan state>)  GO     exit 0   FIRST / ORION / COHORT with nothing in flight - or the
#                                                   re-eval offer when it is eligible, named instead
#   STATE: ROLLOUTS (<plan state>)  HOLD   exit 2   TOO_EASY_* (2emh), CONTEXT_SHORT (2ctx), TOO_HARD
#                                                   (2hld: closest), MEASURING, WAIT. TOO_EASY_VEGA (no longer
#                                                   emitted by criteria.mjs) is not 2emh: Vega has no cap, read the bar again
# A HOLD is never a batch without the user's word (rollouts-run --more). --human-review and
# OLYMPUS_HUMAN_REVIEW are accepted and ignored: there is no review state to assert any more.
cmd_gate() {
  _upstream_notice
  need_id "${1:-}"
  local id="$1"; shift || true
  local hr=0 a; for a in "$@"; do [ "$a" = --human-review ] && hr=1; done
  [ "${OLYMPUS_HUMAN_REVIEW:-0}" = 1 ] && hr=1
  [ "$hr" = 1 ] && info "--human-review / OLYMPUS_HUMAN_REVIEW: accepted and ignored - reviews ended on 2026-11-17 and the gate reads the platform's own rows."
  local f; f=$(snap "$id") || return 1
  local pj="/tmp/olympus-problem-$id.json" pstatus="-" rstate="-" rvf="/tmp/olympus-runs-$id.json" j
  { _cli problems view "$id" --json > "$pj" 2>/dev/null && jq -e 'type=="object" and (.status|type)=="string"' "$pj" >/dev/null 2>&1; } \
    || die "refused: the problem could not be read, so it is not known whether it is already submitted or accepted - nothing is fired, and nothing is judged, on a problem that was not read. olympus.sh auth, then run this again."
  pstatus=$(jq -r '.status // "-"' "$pj"); rstate=$(jq -r '.latestVersion.reviewState // "-"' "$pj")
  local sv svs; sv=$(_submit_verify "$(cat "$pj")" "$id")
  if [ -n "$sv" ] && ! _is_done "$pstatus" "$rstate"; then
    svs=$(_sv_summary "$sv"); [ "$svs" = "-" ] && svs=""
    case "$(_sv_kind "$sv")" in
      verifying) echo "STATE: SUBMIT (verifying)"; echo "ROLLOUTS: HOLD - the platform is verifying the submission (step $(_sv_field "$sv" 2), $(_sv_field "$sv" 4) min so far; it says 10 to 40 minutes and submits by itself when the verification passes): it is not submitted yet. Push NOTHING - an edit cancels the pending submission - fire nothing and do not submit again: olympus.sh gate $id again in a few minutes."; return 2 ;;
      failed)    echo "STATE: SUBMIT (verification failed)"; echo "ROLLOUTS: HOLD - the platform's verification of the submission failed: ${svs:-the reference solution did not pass on the rebuilt delivery environment}. It is NOT submitted. Tell the user exactly this; nothing is fired until they decide (a fix is a push, and a push voids the board; after it this gate judges the board again)."; return 2 ;;
      errored)   echo "STATE: SUBMIT (verification errored)"; echo "ROLLOUTS: HOLD - the platform's verification of the submission could not complete (${svs:-an infrastructure error interrupted it}): it is NOT submitted, and the draft was not judged. Tell the user: submitting again retries it - olympus.sh submit $id, on their word again. Nothing else is fired."; return 2 ;;
      unknown)   echo "STATE: SUBMIT (verification status '${sv%%|*}')"; echo "ROLLOUTS: HOLD - the platform's verification of the submission reads '${sv%%|*}', a status this skill does not know${svs:+ ($svs)}. Push nothing and fire nothing; tell the user what it reads."; return 2 ;;
      voided)    info "an earlier submission was cancelled by an edit to the draft while the platform was verifying it (voided): it is NOT submitted, and the problem is a draft again - judged below as it stands." ;;
      past)      info "an earlier submission did not go through (the platform's verification ${sv%%|*}${svs:+: $svs}) and the draft has been edited since: judged below as it stands." ;;
    esac
  fi
  { _cli runs view "$id" --json > "$rvf" 2>/dev/null && jq -e 'type=="object" and has("runs") and (.criteria|type)=="object"' "$rvf" >/dev/null 2>&1; } || die "refused: the runs could not be read - nothing is fired, and nothing is judged, on a board that was not read. olympus.sh auth (is the shipd CLI signed in? on the browser fallback: is the session up?), then run this again."
  j=$(_bar "$rvf")
  node "$(criteria_mjs)" "$id" --file "$rvf" --brief --eval "$ROLLOUT_EVAL" --first "$FIRST_CODENAME" 2>/dev/null | sed 's/^/  /' || true
  local pstate pbatches ptokens pwhy pkind p_act tqj tq tqcost cansubmit open
  IFS='|' read -r pstate pbatches ptokens pwhy pkind <<< "$(_plan_fields "$j")"
  p_act=$(printf '%s' "$j" | jq -r '[(.inFlight // 0), (.plan.running // 0)] | max' 2>/dev/null || echo 0)
  tqj=$(_tq_record "$id" "$rvf")
  tq=$(printf '%s' "$tqj" | jq -r '.state // "not_run"' 2>/dev/null || echo not_run)
  tqcost=$(printf '%s' "$tqj" | jq -r '.tokenCost // "?"' 2>/dev/null || echo "?")
  local tqwait; tqwait=$(printf '%s' "$tqj" | jq -r '.runRuleWaitsOn // empty' 2>/dev/null)
  cansubmit=$(jq -r '(.checks.readiness // .readiness).canSubmit // false' "$f" 2>/dev/null)
  # DONE (2026-10-05): a submitted or accepted problem fires nothing more.
  if _is_done "$pstatus" "$rstate"; then
    echo "STATE: DONE (problem status=$pstatus state=$rstate) - submitted or accepted: nothing to fire, push nothing. Write the run summary."
    echo "ROLLOUTS: HOLD - DONE: a batch here is the user's word only (rollouts-run $id --more)"; return 2
  fi
  open=$(_prerollout "$id" "$f")
  if [ -n "$open" ]; then
    echo "STATE: PRE-ROLLOUT ($open)"
    echo "ROLLOUTS: NO-GO (rollouts open when prechecks, the Scope Gate and the seven checks read pass and fresh and the image is built and current: olympus.sh tick $id names the one next command)"; return 1
  fi
  if [ "$tq" = passed ] && [ "$cansubmit" = true ]; then
    echo "STATE: SUBMIT (Trial QA passed and canSubmit is true)"
    echo "ROLLOUTS: HOLD - nothing more is fired: olympus.sh submit $id (accepted and paid at submit; a batch now would stale Trial QA)"; return 2
  fi
  case "$pstate" in
    FULL)
      echo "STATE: TRIAL QA ($tq$( [ "$tq" = passed ] && echo ", canSubmit $cansubmit" )${tqwait:+; the platform still waits on: $tqwait})"
      case "$tq" in
        passed)               echo "ROLLOUTS: HOLD - Trial QA passed but canSubmit is not true: olympus.sh readiness $id shows the row that still blocks submit" ;;
        passed_with_warnings) echo "ROLLOUTS: HOLD - ONE_MORE_RUN: olympus.sh trialqa-run $id once more (no charge; it keeps every review it has and reviews only what is left; the user fires it: report it, then wait)" ;;
        running|pending|requested)
                              echo "ROLLOUTS: HOLD - Trial QA is running: olympus.sh trialqa-wait $id ; push nothing" ;;
        failed)               echo "ROLLOUTS: HOLD - Trial QA failed: olympus.sh trialqa-verdict $id prints the report and the fix route" ;;
        *)                    echo "ROLLOUTS: HOLD - every agent row passes, no batch: replay + probe-run on every solve, olympus.sh failmap $id on every fail, olympus.sh trialqa-gate $id, then olympus.sh trialqa-run $id ($tqcost tokens; the user fires it: report it and the price, then wait)" ;;
      esac
      return 2 ;;
    FIRST|ORION|COHORT)
      # The portal's Re-eval offer: when only tests/solution changed since the last batch(es), the
      # preserved solver patches are re-graded instead of a fresh batch (reeval-run replaces
      # rollouts-run; rollouts-run refuses while the offer is open).
      local offer oe
      offer=$(node "$(prechecks_mjs)" reeval "$id" --json 2>/dev/null) || die "refused: the re-eval offer could not be read - nothing is fired, and nothing is judged, on a board that was not read. olympus.sh auth (is the shipd CLI signed in? on the browser fallback: is the session up?), then run this again."
      oe=$(printf '%s' "$offer" | jq -r '.eligible // false' 2>/dev/null)
      echo "STATE: ROLLOUTS ($pstate${pkind:+, $pkind})"
      local staled='any(.runs[]; .stale and (.scratched | not) and (.tokensAutoRefunded | not)
          and .status == "completed" and (.verdict // .output.verdict) and .fault != "infra" and .fault != "cancelled")'
      if [ "$oe" = true ]; then
        echo "ROLLOUTS: GO - olympus.sh reeval-run $id : the re-eval offer is open ($(printf '%s' "$offer" | jq -r '.runCount') preserved run(s), $(printf '%s' "$offer" | jq -r '.tokenCost') tokens; only tests/solution changed since they ran). It replaces a fresh batch, which would dismiss the offer; preview: olympus.sh reeval $id. The user fires it since 5 Dec 2026: report the runs and the price, then wait."
      elif jq -e --argjson offer "$offer" "\$offer.reason == \"no_runs\" and $staled" "$rvf" > /dev/null; then
        echo "ROLLOUTS: GO - the CLI offer returned no_runs and the board lists stale graded runs. Check the Re-eval preview in the signed-in Rollouts panel before starting fresh agents."
      else
        echo "ROLLOUTS: GO - $pbatches now, $ptokens tokens, evaluator $ROLLOUT_EVAL: olympus.sh pregate $id, then olympus.sh rollouts-run $id (the user fires it since 5 Dec 2026: report the mix and the price and wait; it runs this gate and the pregate itself; push NOTHING while a batch runs)"
        # no_sources is not the last word either: on pixi #4569 the page re-graded the run that the query had denied
        if jq -e --argjson offer "$offer" "\$offer.reason == \"no_sources\" and $staled" "$rvf" > /dev/null; then
          echo "  First look at the Re-eval preview in the signed-in Rollouts panel: the board lists stale graded runs, and the CLI's no_sources has been wrong."
        fi
      fi
      return 0 ;;
    WAIT)          echo "STATE: ROLLOUTS (WAIT)"; echo "ROLLOUTS: HOLD - $p_act run(s) in flight: olympus.sh rollouts-wait $id ; push nothing" ;;
    MEASURING)     echo "STATE: ROLLOUTS (MEASURING)"; echo "ROLLOUTS: HOLD - $pwhy -> olympus.sh tick $id in a few minutes" ;;
    TOO_EASY_NOVA|TOO_EASY_ORION)
                   echo "STATE: ROLLOUTS ($pstate)"; echo "ROLLOUTS: HOLD - 2emh: $pwhy" ;;
    TOO_EASY_VEGA) # retired: criteria.mjs has emitted no Vega cap since the rows of 2026-11-21
                   echo "STATE: ROLLOUTS ($pstate)"; echo "ROLLOUTS: HOLD - TOO_EASY_VEGA is a retired state: Vega has no cap (any number of Vega passes, 4 of 4 included, is fine), so nothing is deepened for Vega. Read the bar again: olympus.sh criteria $id" ;;
    CONTEXT_SHORT) echo "STATE: ROLLOUTS (CONTEXT_SHORT${pkind:+, $pkind})"; echo "ROLLOUTS: HOLD - 2ctx: $pwhy" ;;
    TOO_HARD)      echo "STATE: ROLLOUTS (TOO_HARD)"; echo "ROLLOUTS: HOLD - 2hld, olympus.sh closest $id : $pwhy" ;;
    *)             echo "STATE: ROLLOUTS ($pstate)"; echo "ROLLOUTS: HOLD - $pstate: $pwhy" ;;
  esac
  return 2
}

# trialqa-verdict (alias: fpverdict) — classify Trial QA from the server's record (the old FP
# check's endpoint with a new job since 2026-11-17: it reviews every graded rollout, passing and
# failing, and rules on wrong passes AND unfair fails; references/platform-v4.md section 7).
#   PASSED        state passed: every reviewed run was graded correctly            -> submit      exit 0
#   ONE_MORE_RUN  passed_with_warnings: run it again before submitting, no charge   -> trialqa-run exit 2
#   FAILED        a run was misgraded or a finding blocks submission: the report is printed - the
#                 wrong passes, the unfair fails, every blocking finding, every unfair test ruling -
#                 and the route                                                                   exit 1
#   STALE / RUNNING / NOT_RUN                                                                     exit 3
#   REFUNDED      not_run with refunded true: the last request ended with no verdict and its charge
#                 was returned; no verdict changed; re-firing is the user's call                  exit 4
# The words of the pre-v4 FP check (CLEAN, CAVEAT, FALSE_POSITIVE, APPROVED) are printed only when
# an old problem still carries its list-shaped report.
cmd_trialqa_verdict() {
  need_id "${1:-}"
  local id="$1" rf="/tmp/olympus-runs-$1.json" tqj="/tmp/olympus-trialqa-$1.json" state cost waits elig rtype
  if [ -n "${OLYMPUS_RUNS_FILE:-}" ]; then [ "$OLYMPUS_RUNS_FILE" -ef "$rf" ] || cp "$OLYMPUS_RUNS_FILE" "$rf" 2>/dev/null || die "OLYMPUS_RUNS_FILE: cannot read $OLYMPUS_RUNS_FILE"   # offline: a saved runs view
  else _cli runs view "$id" --json > "$rf" 2>/dev/null || die "runs view failed (auth? bad ID?)"; fi
  _tq_record "$id" "$rf" > "$tqj"
  state=$(jq -r '.state // "not_run"' "$tqj" 2>/dev/null || echo not_run)
  cost=$(jq -r '.tokenCost // "?"' "$tqj" 2>/dev/null); waits=$(jq -r '.runRuleWaitsOn // empty' "$tqj" 2>/dev/null)
  elig=$(jq -r 'if has("hasEligibleRuns") then (.hasEligibleRuns|tostring) elif has("hasEligiblePasses") then (.hasEligiblePasses|tostring) else "-" end' "$tqj" 2>/dev/null)
  rtype=$(jq -r '.resultSummary | type' "$tqj" 2>/dev/null || echo null)
  echo "trial qa: state=$state price=${cost:-?} canRun=$(jq -r 'if has("canRun") then (.canRun|tostring) else "-" end' "$tqj" 2>/dev/null) eligibleRuns=${elig:--} working=$(jq -r '"\(.workingRunCount // "-")/\(.minWorkingRuns // 4)"' "$tqj" 2>/dev/null)${waits:+ waits-on=[$waits]}"
  if [ "$rtype" = array ]; then
    # a problem checked before 17 Nov 2026: the old FP check's report, a list of runs. Its words are history.
    jq -r '.resultSummary | (map(select((.finalSignal // "") == "false_positive")) | length) as $fp
      | "  pre-v4 report (the old FP check, a list of \(length) run(s)): \($fp) flagged false_positive - it read \(if $fp > 0 then "FALSE_POSITIVE" else "CLEAN or CAVEAT = APPROVED" end) under that flow. The state above is what counts now."' "$tqj" 2>/dev/null
  fi
  case "$state" in passed|passed_with_warnings|failed) _tq_run_verdicts "$rf" ;; esac
  case "$state" in
    passed)
      echo "TRIAL QA: PASSED - every reviewed run was graded correctly -> olympus.sh submit $id (accepted and paid at submit; nothing fires after)"; return 0 ;;
    passed_with_warnings)
      echo "TRIAL QA: ONE_MORE_RUN (passed_with_warnings: no misgraded run and no blocking finding, but it did not finish cleanly) -> olympus.sh trialqa-run $id again before submitting: no charge, it keeps every review it has and reviews only what is left; the user fires it. Not a pass for submit."
      jq -r '(.warnings // []) | if length > 0 then "  warnings: \(map(tostring) | join(", "))" else empty end' "$tqj" 2>/dev/null
      return 2 ;;
    running|pending|requested)
      echo "TRIAL QA: RUNNING$(jq -r 'if .currentStep then " (\(.currentStep)\(if .progress != null then ", \(.progress) %" else "" end))" else "" end' "$tqj" 2>/dev/null) -> olympus.sh trialqa-wait $id   (100 s a call; exit 3 = the same command again)"; return 3 ;;
    stale)
      echo "TRIAL QA: STALE (the task or its graded runs changed since the last check: new rollouts stale it, an edit to the task stales everything) -> the bar first (olympus.sh gate $id), then olympus.sh trialqa-gate $id and olympus.sh trialqa-run $id (the user fires it)${waits:+ ; the platform still waits on: $waits}"; return 3 ;;
    failed) ;;
    *)
      _tq_refunded "$id" "$tqj" && return 4
      if [ "$elig" = false ]; then echo "TRIAL QA: NOT_RUN - no graded rollout to check yet -> olympus.sh gate $id (the rollouts come first)"; return 3; fi
      if [ -n "$waits" ]; then echo "TRIAL QA: NOT_RUN - it opens once Orion has its four rollouts, one run on Orion or Vega solves it, and the agent rows pass; the platform still waits on: $waits -> olympus.sh gate $id"; return 3; fi
      echo "TRIAL QA: NOT_RUN -> the local review first (replay + probe-run on every solve, olympus.sh failmap $id on every fail), olympus.sh trialqa-gate $id, then olympus.sh trialqa-run $id (${cost:-?} tokens; the trigger runs the gate itself; the user fires it since 5 Dec 2026)"; return 3 ;;
  esac
  echo "TRIAL QA: FAILED - a run was misgraded or a finding blocks submission. The report (validate each item before fixing):"
  if [ "$rtype" = object ] && jq -e '(.resultSummary.authorReport | type) == "object" and ([.resultSummary.trials, .resultSummary.findings, .resultSummary.testRulings] | map(. // [] | length) | add) == 0' "$tqj" >/dev/null 2>&1; then
    # the shape the platform sends since late Nov 2026 (InvokeAI #10056): resultSummary = {summary,
    # authorReport: {summary, blockingTitle, blocking[], notBlockingTitle, notBlocking[]}}; each item
    # {severity, confidence, where, text[], fields[{label, value}]}. The rulings on single runs are
    # not in it: they are the per-run verdicts printed above.
    jq -r '
      def one: tostring | gsub("\\s+"; " ");
      def item: "    - [\(.severity // "-")\(if .confidence then "/\(.confidence)" else "" end)] \(.where // "-")",
        ((.text // []) | if type == "array" then .[] else . end | "        \(one)"),
        ((.fields // [])[] | "        \(.label // "-"): \((.value // "-") | one)");
      .resultSummary.authorReport as $a
      | "  summary: \(($a.summary // .resultSummary.summary // "-") | one)",
        "  \($a.blockingTitle // "BLOCKING") - \(($a.blocking // []) | length) listed",
        (($a.blocking // [])[] | item),
        "  \($a.notBlockingTitle // "NOT BLOCKING") - \(($a.notBlocking // []) | length) listed",
        (($a.notBlocking // [])[] | item)' "$tqj" 2>/dev/null \
      || warn "the report could not be read: node prechecks.mjs trialqa $id --json | jq .resultSummary.authorReport"
  elif [ "$rtype" = object ]; then
    jq -r '
      def one: tostring | gsub("\\s+"; " ");
      .resultSummary as $r
      | ($r.trials // []) as $t
      | ($t | map({key: (.runId | tostring), value: ((.label // .runId) | tostring)}) | from_entries) as $lab
      | "  summary: \(($r.authorReport.summary // $r.summary // "-") | one)",
        "  WRONG PASSES (FALSE_POSITIVE: a solution that does not meet the task got through the tests): \([$t[] | select(.classification == "FALSE_POSITIVE")] | length)",
        ($t[] | select(.classification == "FALSE_POSITIVE") | "    - \(.label // "?") \(.runId | tostring | .[0:12]): \((.reasoning // .error // "-") | one)"),
        "  UNFAIR FAILS (FALSE_NEGATIVE: a valid solution failed on something the task never asks for): \([$t[] | select(.classification == "FALSE_NEGATIVE")] | length)",
        ($t[] | select(.classification == "FALSE_NEGATIVE") | "    - \(.label // "?") \(.runId | tostring | .[0:12]): \((.reasoning // .error // "-") | one)"),
        "  BLOCKING FINDINGS: \([($r.findings // [])[] | select(.blocking == true)] | length)   (not blocking: \([($r.findings // [])[] | select(.blocking != true)] | length))",
        (($r.findings // [])[] | select(.blocking == true)
          | "    - [\(.owner // "?")] \((.defectType // .failureType // "-") | one) (\(.severity // "-")) at \(.location.path // "-"):\(.location.line // "-")\(if .location.symbol then " (\(.location.symbol))" else "" end)\(if .testId then "  test \(.testId)" else "" end)",
            "        \((.description // "-") | one)",
            (if .requiredChange then "        required change: \(.requiredChange | one)" else empty end),
            (if ((.affectedRunIds // []) | length) > 0 then "        runs: \([.affectedRunIds[] | tostring | ($lab[.] // .[0:12])] | join(", "))" else empty end)),
        "  UNFAIR TEST RULINGS: \([($r.testRulings // [])[] | select(.fair == false)] | length) of \(($r.testRulings // []) | length) failing test(s) ruled on",
        (($r.testRulings // [])[] | select(.fair == false)
          | "    - \(.testId // "?")",
            (if .assertion then "        asserts\(if .assertionLine then " (test.patch:\(.assertionLine))" else "" end): \(.assertion | one)" else empty end),
            (if .alternative then "        valid behavior it rejects: \(.alternative | one)" else empty end))' "$tqj" 2>/dev/null \
      || warn "the report could not be read: node prechecks.mjs trialqa $id --json"
  else
    info "the record carries no v4 report object (resultSummary is $rtype): node prechecks.mjs trialqa $id --json"
  fi
  echo "ROUTE: olympus.sh ledger-sync $id (the report's rows into fp/ledger.tsv, the wrong passes' patches into fp/flagged/) -> fix what the report names: a gap in the tests = strengthen them so a wrong solution cannot pass; a test that asserts something the task prompt does not require = relax the test or state the requirement; an environment finding = the Dockerfile -> olympus.sh push $id -> the checks the push staled, in step order (olympus.sh tick $id walks them) -> olympus.sh reeval-run $id when only tests/solution changed and the offer is eligible, a fresh cohort (olympus.sh rollouts-run $id) otherwise -> Trial QA again (the user fires the re-eval, the cohort and Trial QA) -> olympus.sh submit $id."
  echo "       If push refuses because the version is locked: a new version is created on the page (the user's click; the CLI has no command), then the same route. Authors cannot contest Trial QA."
  return 1
}

# newversion — olympus problems version create. Consequential (a new version resets every agent
# criterion and Trial QA); it is the way forward when push refuses a LOCKED version (whether a
# failed Trial QA locks one is unverified on v4), and the old version stays frozen as evidence.
cmd_newversion() {
  need_id "${1:-}"
  local id="$1"; shift || true
  _has_force "$@" || die "newversion creates a new problem version (resets the agent criteria and Trial QA). The reason is a LOCKED version that push refuses (after olympus.sh trialqa-verdict $id read FAILED) or the user's word; add --force."
  local nrun; nrun=$(_runs_inflight "$id") || exit 1
  [ "${nrun:-0}" -gt 0 ] 2>/dev/null && die "newversion refused: $nrun run(s) in flight - a new version would cancel them, and runs are never cancelled (the user's rule, 2026-10-18). olympus.sh rollouts-wait $id first."
  # neither source creates a version: the shipd CLI has no command for it, and on the website it is the user's click
  die "a new version is created on the page (the Versions panel) - the shipd CLI has no command for it, and Lock Version and the new-version control are never clicked by this skill. Tell the user why a new version is needed and give them the page: $(_web_url "$id")"
  local before after out="/tmp/olympus-newversion-$id.json"
  before=$(_cli problems view "$id" --json 2>/dev/null | jq -r '.latestVersion.version // "?"')
  _cli problems version create "$id" --json > "$out" 2>&1 || { cat "$out" >&2; die "version create failed"; }
  after=$(_cli problems view "$id" --json 2>/dev/null | jq -r '.latestVersion.version // "?"')
  echo "version: v$before -> v$after (v$before stays frozen as evidence)"
  info "THE RE-CHECK LANE on v$after: repair what the report names -> leakscan / omitscan on what changed -> push -> olympus.sh tick $id walks the recapture (prechecks-run, scopegate-run) and the checks the push staled, in step order -> olympus.sh run-phase $id 4 (FINAL) -> gate -> reeval (eligible when only tests/solution changed: reeval-run re-grades the preserved patches at 30 % of the price, no new batch) else rollouts-run (the probe: 1 Orion; Orion to $MIN_RUNS; then $MIN_RUNS Vega, no cap; Nova is not judged and not run) -> the local review -> trialqa-gate -> trialqa-run -> trialqa-verdict -> submit."
  info "Record v$before -> v$after, the misgraded run(s) and the hole class in handoff.md."
}

cmd_rollouts_run() {
  need_id "${1:-}"
  local id="$1"; shift || true
  # Since 5 Dec 2026 the user fires every batch (SKILL.md); `gate` GO and `pregate` GO are still required.
  # --force is accepted for old habits and not required. The two gates below are the guard.
  info "rollouts-run: platform tokens (Orion 16, Vega 20 a run, live on 8 Dec 2026; 64 for the 4 Orion the bar counts since 9 Dec, + 20 a Vega run only when Orion has no solve; Nova is not judged and not run); an Orion run takes about 40 min at the median, up to 180. Since 5 Dec 2026 the user fires it; gate and pregate must read GO. Evaluator $ROLLOUT_EVAL. The order: the probe (1 Orion), Orion to $MIN_RUNS, then - only with no Orion solve - one Vega at a time until a Vega solve (at most $MIN_RUNS). NEVER push while a batch runs."
  local ignore_gate=0 hr_flag="" more=0 a grc=0 only="" count="" batch="" named=0 hinted="" prev=""
  for a in "$@"; do
    case "$prev" in
      --only) only="$a"; prev=""; continue ;;
      --count) count="$a"; prev=""; continue ;;
      --batch|--batch-name) batch="$a"; named=1; prev=""; continue ;;
    esac
    case "$a" in
      --ignore-gate|--ignore-bands) ignore_gate=1 ;; --human-review) hr_flag=--human-review ;; --more) more=1 ;; --hinted) hinted="--hinted" ;;
      --only|--count|--batch|--batch-name) ;;
      --force|--fresh|--ignore-fp|--override) ;;
      *) die "rollouts-run: unknown option or stray argument '$a' - nothing was fired. Options: --more [--only orion|vega|nova --count N] --batch-name NAME --hinted --fresh --ignore-fp." ;;
    esac
    prev="$a"
  done
  case "$prev" in --only|--count|--batch|--batch-name) die "rollouts-run: $prev needs a value - nothing was fired." ;; esac
  if [ -n "$count" ]; then case "$count" in ''|*[!0-9]*) die "rollouts-run: --count takes a whole number from 1 to 16 (got '$count') - nothing was fired." ;; esac
    count=$((10#$count))      # decimal, whatever zeros lead it: bash reads 08 as bad octal and 010 as 8
    { [ "$count" -ge 1 ] && [ "$count" -le 16 ]; } || die "rollouts-run: --count takes a whole number from 1 to 16 (got '$count') - nothing was fired."; fi
  # an option that skips a guard is the user's own word, on any state
  for a in "$@"; do case "$a" in
    --hinted) _user_word "fire HINTED runs on $id (they never count toward the bar: diagnostics only)" "$id" ;;
    --ignore-gate|--ignore-bands) _user_word "fire a batch on $id without the rollout gate (it is where a submitted problem, a submission being verified and a passed Trial QA are read)" "$id" ;;
    --fresh) _user_word "fire a fresh batch on $id while a re-eval may be on offer (a fresh batch dismisses the offer)" "$id" ;;
  esac; done
  [ -z "$hinted" ] || warn "--hinted: hinted runs never count toward the bar (the stop rule ignores them) - diagnostics only."
  if [ "$ignore_gate" = 1 ]; then
    warn "--ignore-gate: skipping the rollout gate. Diagnostics only - the platform itself refuses a batch behind a row that is not green."
  else
    if cmd_gate "$id" $hr_flag; then grc=0; else grc=$?; fi
    case "$grc" in
      0) ;;
      2) # HOLD: DONE, SUBMIT, TRIAL QA (every row passing), runs in flight, a measurement pending, or
         # a state only a push answers (TOO_EASY_* / CONTEXT_SHORT / TOO_HARD). A batch here re-opens
         # a closed state, samples, or dilutes: the user's word.
         [ "$more" = 1 ] || die "rollouts-run refused: the gate is HOLD (printed above). Another batch here is the user's word only: --more [--only nova|orion|vega --count N], and say what it is for."
         _user_word "fire a batch over a HOLD gate (DONE, SUBMIT, every row passing, a measurement pending, a failing No cheating row, or TOO_EASY / CONTEXT_SHORT / TOO_HARD on unchanged bytes)" "$id" ;;
      *) die "rollouts-run refused: the gate is NO-GO - PRE-ROLLOUT (printed above): prechecks, the Scope Gate, the image and the seven checks fresh and green first. olympus.sh tick $id names the next command." ;;
    esac
  fi
  # The pregate (2026-09-27): what can be known before the solvers run is known before they run -
  # Trial QA reviews every graded run of the batch. --ignore-fp is the user's word only.
  local ignore_fp=0; for a in "$@"; do [ "$a" = --ignore-fp ] && ignore_fp=1; done
  # Guards learned from the record: never beside a live batch (a second batch fired beside a
  # running one read stale); never a repeat on unchanged bytes the plan does not call for (0/N
  # twice on one version four hours apart taught nothing - the plan's repeats are the deficits:
  # the pools do not count an infra / null-verdict run, so a gap is refilled by the same
  # arithmetic); and the portal's Re-eval offer (2026-09-25): when only test.patch /
  # solution.patch changed since the last batch(es), the platform re-grades the preserved solver
  # patches at 30 % of the fresh price (reEvalPriceRatio). A fresh batch DISMISSES that offer, so
  # it is refused while the offer is open; --fresh is the override (the user's word).
  local fresh=0
  for a in "$@"; do [ "$a" = --fresh ] && fresh=1; done
  if [ "$fresh" = 0 ]; then
    local offer; offer=$(node "$(prechecks_mjs)" reeval "$id" --json 2>/dev/null) || die "refused: the re-eval offer could not be read - nothing is fired, and nothing is judged, on a board that was not read. olympus.sh auth (is the shipd CLI signed in? on the browser fallback: is the session up?), then run this again."
    if [ "$(printf '%s' "$offer" | jq -r '.eligible // false')" = true ]; then
      die "rollouts-run refused: the platform offers a RE-EVAL of $(printf '%s' "$offer" | jq -r '.runCount') preserved run(s) for $(printf '%s' "$offer" | jq -r '.tokenCost') tokens (only tests/solution changed since the last batch). Report that to the user instead (the user fires it): olympus.sh reeval-run $id   - a fresh batch dismisses the offer. --fresh overrides (the user's word only)."
    fi
  fi
  local rvf="/tmp/olympus-runs-$id.json" live cur_v pstate pbatches ptokens pwhy pkind cohort=0
  { _cli runs view "$id" --json > "$rvf" 2>/dev/null && jq -e 'type=="object" and has("runs") and has("criteria")' "$rvf" >/dev/null 2>&1; } || die "refused: the runs could not be read - nothing is fired, and nothing is judged, on a board that was not read. olympus.sh auth (is the shipd CLI signed in? on the browser fallback: is the session up?), then run this again."
  # in flight = EVERY unscratched run, own or not: a batch fired beside a live one has read stale
  live=$(jq '[(.runs // [])[] | select((.scratched // false)|not) | select(.status=="pending" or .status=="running" or .status=="queued")] | length' "$rvf" 2>/dev/null || echo 0)
  [ "${live:-0}" -gt 0 ] && die "rollouts-run refused: $live run(s) are still running (own, hinted or the platform's). Wait for them (olympus.sh rollouts-wait $id); a batch fired beside a live one has read stale."
  cur_v=$(_cli problems view "$id" --json 2>/dev/null | jq -r '.latestVersion.version // "-"')
  # THE PLAN (criteria.mjs, the server's pools): FIRST = the probe (1 Orion); ORION = Orion to 4;
  # COHORT = one Vega for the solve (2026-12-09; Vega to 4 under the 2026-11-21 rule) on unchanged bytes (a dilution round only with --more). Everything else is a HOLD the gate already printed.
  IFS='|' read -r pstate pbatches ptokens pwhy pkind <<< "$(_pool_state "$rvf" $( [ "$more" = 1 ] && echo --more ))"
  info "v$cur_v: $pstate - $pwhy"
  case "$pstate" in
    FIRST)  cohort=0 ;;
    ORION)  cohort=1 ;;
    COHORT) cohort=1
            if [ "$pkind" = vega-solve ]; then info "ONE VEGA for the solve: $pbatches on unchanged bytes ($ptokens tokens; push NOTHING between). Then rollouts-wait: a Vega solve -> the local review of every graded run (replay + the shadow panel on every solve, failmap on every fail), trialqa-gate, trialqa-run; a Vega fail -> rollouts-run again (one more Vega, at most 4; then TOO_HARD / closest)."
            else info "THE COHORT: $pbatches on unchanged bytes ($ptokens tokens; push NOTHING between). Then the local review of every graded run (replay + the shadow panel on every solve, failmap on every fail), trialqa-gate, trialqa-run."; fi ;;
    *)      [ "$more" = 1 ] || die "rollouts-run refused: $pstate on v$cur_v - $pwhy"
            case "$pstate:$pkind" in
              CONTEXT_SHORT:solve|TOO_EASY_ORION:short-solve) die "rollouts-run refused, --more included: an Orion solving run is under 256K on v$cur_v, and that fails the length row for good on this version - no batch of any model can pass it. $pwhy" ;;
              BOARD_HOLD:*) die "rollouts-run refused, --more included: $pwhy" ;;
              MEASURING:*) die "rollouts-run refused, --more included: a sequence length is not in yet, and what it reads decides whether a batch can help. $pwhy" ;;
            esac
            cohort=1; [ -n "$only" ] || die "--more over $pstate needs --only orion|vega|nova --count N (the user's number, recorded on the batch line)." ;;
  esac
  # --only / --count: the user's shape (a dilution round, one pool alone).
  local -a solvers=() counts=()
  if [ -n "$only" ]; then
    case "$only" in nova|orion|vega) ;; *) die "--only takes orion, vega or nova (the codenames; never a raw CLI type, never castor)";; esac
    [ "$only" = nova ] && warn "--only nova: Nova is not judged since 2026-11-21 - these runs fill no row, cost 8 tokens each, and Trial QA reviews (and prices) every graded run. The user's word only."
    if [ "$only" = vega ] && { [ "$pstate:$pkind" = "CONTEXT_SHORT:run" ] || [ "$pstate:$pkind" = "CONTEXT_SHORT:probe" ]; }; then
      die "rollouts-run refused: --only vega over $pstate ($pkind) - no Orion solve and an Orion run under 256K: no Vega run repairs the length row. 2ctx, or an Orion solve at 256K or more (--only orion --count N)."
    fi
    local defcount=$MIN_RUNS; [ "$only" = vega ] && defcount=1   # since 9 Dec 2026 Vega runs only for the solve, one at a time
    solvers=("$only"); counts=("${count:-$defcount}")
    warn "--only $only x${counts[0]}: the plan said '${pbatches:-nothing}' - the user's shape, recorded on the batch line"
    _user_word "fire the user's own batch ($only x${counts[0]}) where the plan says '${pbatches:-nothing}' ($pstate)" "$id"
  else
    local n c
    while read -r n c; do [ -n "$c" ] && { solvers+=("$(printf '%s' "$c" | tr '[:upper:]' '[:lower:]')"); counts+=("$n"); }; done < <(printf '%s\n' "$pbatches" | tr '+' '\n' | sed 's/^ *//')
    [ "${#solvers[@]}" -gt 0 ] || die "rollouts-run: the plan has no batch to fire ($pstate: $pwhy)"
    if [ -n "$count" ]; then counts=("$count"); solvers=("${solvers[0]}"); warn "--count $count: the plan said '$pbatches' - the user's number, recorded on the batch line"
      _user_word "fire ${solvers[0]} x$count where the plan says '$pbatches' ($pstate)" "$id"; fi
  fi
  # The pregate. A batch on the bytes the probe ran on reads the evidence that let the probe go
  # and does not ask for the probe's solves to be panelled before it fires: that panel runs while
  # the batch runs.
  if ! cmd_pregate "$id" $( [ "$cohort" = 1 ] && echo --cohort ); then
    [ "$ignore_fp" = 1 ] || die "rollouts-run refused: the pregate is NO-GO (printed above)."
    _user_word "fire a batch over a NO-GO pregate" "$id"
  fi
  [ -n "$batch" ] || batch="r$(( $(jq '[(.runs // [])[] | select((.batchTag // "")|startswith("batch-")) | .batchTag]|unique|length' "$rvf" 2>/dev/null || echo 0) + 1 ))"
  local i sol n bname err rc fired=0 total=0
  for i in "${!solvers[@]}"; do
    sol="${solvers[$i]}"; n="${counts[$i]}"; bname="$batch-$sol"
    [ "$named" = 1 ] && [ "${#solvers[@]}" = 1 ] && bname="$batch"
    printf '  %-6s x%s -> %s (batch %s) ... ' "$sol" "$n" "$ROLLOUT_EVAL" "$bname"
    # the trigger goes to the platform directly (runAgentRuns.triggerRuns): some builds of the stock
    # CLI gate `runs run` client-side on checks that no longer exist
    err=$(node "$(prechecks_mjs)" runs-run "$id" --solver "$sol" --evaluator "$ROLLOUT_EVAL" --count "$n" --batch-name "$bname" $hinted 2>&1 >/dev/null </dev/null); rc=$?
    if [ "$rc" = 0 ]; then echo triggered; fired=$((fired + 1)); total=$((total + n))
      printf '%s\n' "$err" | grep -E '^(web|cli) ' | sed 's/^/    /'   # the evidence: pre-read, the command (or the dialog as read back), post-read
    else
      # a batch the quest may have taken (the call was cut off, or its answer says nothing either way) is not a
      # failure to retry: the trigger's own warning is passed on whole, and nothing more is fired
      case "$err" in *"Do NOT click again"*|*UNKNOWN*|*"Treat it as fired"*|*"STILL OPEN"*)
        echo "OUTCOME NOT KNOWN"
        printf '%s\n' "$err" | grep -E 'data:|[Ee]rror|refused|UNKNOWN|^web |^cli |^  ' | sed 's/^ */    /' | head -8
        warn "rollouts-run STOPPED at $sol x$n: the batch was sent and its outcome is not known (the lines above). Treat it as fired: do NOT fire it again. olympus.sh rollouts $id shows whether the runs exist, then node $(prechecks_mjs) balance $id --ledger 5; tell the user before any other trigger."
        return 1 ;;
      esac
      echo FAILED
      # The guard's instruction is on the `data:` line; the banner alone says nothing.
      printf '%s\n' "$err" | grep -E 'data:|[Ee]rror|refused|NOT started|^web |^cli ' | sed 's/^/    /' | head -5
      warn "A ConvexError data: line is a to-do, not a retry: stale prechecks -> prechecks-run; stale gate -> scopegate-run;"
      warn "stale/running quality checks -> olympus.sh next; 'must not have failures' -> fix the FAIL first."
      [ "$fired" = 0 ] && return 1
      warn "the earlier batch(es) of this plan are in flight; the rest is fired after rollouts-wait (rollouts-run reads the deficits again)."
      break
    fi
  done
  echo "batch: $batch  fired: $fired batch(es), $total run(s)  (plan: $pstate $pbatches, $ptokens tokens; evaluator $ROLLOUT_EVAL; Trial QA is priced on the graded runs: 30 for the first $POOL + 5 a run beyond)"
  echo "NEXT: olympus.sh rollouts-wait $id      (100 s a call; exit 3 = the same command again; push NOTHING; local work between calls)"
}

cmd_rollouts_wait() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local budget start now rf="/tmp/olympus-runs-$id.json" line tag="" tot=0 act=0 pass=0 seen=0
  budget=$(_wait_budget "$@"); start=$(date +%s)
  while :; do
    _cli runs view "$id" --json > "$rf" 2>/dev/null || die "runs view failed"
    # every unscratched run on the problem is watched (a plan fires several batches at once, and a
    # batch beside a live one reads stale); the tally is the live unhinted runs on these bytes
    line=$(jq -r '(.runs // []) | map(select((.scratched // false)|not)) as $all
        | ($all | map(select(((.batchTag // "")|startswith("batch-")) or ((.batchTag // "")|startswith("reeval-"))))) as $o
        | ($o | max_by(.createdAt // 0) | .batchTag) as $t
        | ($all | map(select((.stale // false)|not) | select((.hinted // false)|not))) as $live
        | [($t // "-"), ($live|length), ([$all[]|select(.status=="pending" or .status=="running" or .status=="queued")]|length),
           ([$live[]|select((.verdict // .output.verdict // "")|test("^PASS_(LEGITIMATE|VERIFIED|UNVERIFIED)$"))]|length)] | @tsv' "$rf" 2>/dev/null)
    IFS=$'\t' read -r tag tot act pass <<< "$line"
    now=$(date +%s)
    if [ "${act:-0}" -gt 0 ]; then
      seen=1
      printf '  %4ss  %s: %s in flight, %s live unhinted run(s) on these bytes, %s solve(s) so far\n' "$(( now - start ))" "${tag:0:18}" "$act" "$tot" "${pass:-0}"
    elif [ "$seen" = 1 ] || [ $(( now - start )) -ge 30 ]; then
      echo "ROLLOUTS-WAIT: done - latest ${tag:-no batch}: ${tot:-0} live unhinted run(s), none in flight, ${pass:-0} solve(s) (PASS_*) ($(( now - start ))s)"
      echo "NEXT: olympus.sh rollouts $id"
      return 0
    fi
    [ $(( now - start + WAIT_POLL_S )) -gt "$budget" ] && break
    sleep "$WAIT_POLL_S"
  done
  _collect ingest runs "$id" "$rf"
  if [ "$seen" = 0 ]; then
    echo "ROLLOUTS-WAIT: done - no run was seen in flight in ${budget}s (latest ${tag:-no batch}; ${tot:-0} live unhinted run(s), ${pass:-0} solve(s) (PASS_*))"
    echo "NEXT: olympus.sh rollouts $id"
    return 0
  fi
  echo "ROLLOUTS-WAIT: still running after ${budget}s (an Orion rollout takes about 40 min at the median, up to 180 on a big repo or a hard task; a re-eval about 4). Push NOTHING."
  echo "NEXT: olympus.sh rollouts-wait $id      <- the same command, now. Local work fits in between: replay, probes, the ledger."
  return 3
}

# reeval-run — the portal's "Re-eval N" button (reEvalRuns.triggerReEvalRuns via prechecks.mjs).
# Offered by the platform when ONLY test.patch / solution.patch changed since the last batch(es):
# the solver patches are preserved and only grading + evaluation re-run, at 30 % of the fresh price
# (reEvalPriceRatio: 4.8 an Orion run, 6.0 a Vega run at the 8 Dec 2026 prices; 19.2 for 4 Orion, 25.2 with one Vega). Same gate as
# rollouts-run (`gate` GO: prechecks, the Scope Gate, the image and the seven checks fresh and green
# on the current bytes) - a re-eval is the cohort on the current bytes, so it runs where the batch
# would. Since 5 Dec 2026 the user fires it, once `reeval` reads eligible and `gate` prints GO. The platform's
# own gates (checks ready, image fresh, nothing in flight) are enforced server-side and by prechecks.mjs.
cmd_reeval_run() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local ignore_gate=0 a pass=()
  # The pregate is run by the trigger itself (prechecks.mjs reeval-run -> olympus.sh reeval-gate):
  # what will solve it after the re-grade is predicted (replay --all) and panelled BEFORE the
  # re-eval is fired - Trial QA reviews every re-graded run.
  for a in "$@"; do case "$a" in --ignore-gate|--ignore-bands) ignore_gate=1;; --human-review|--force) ;; *) pass+=("$a");; esac; done
  if [ "$ignore_gate" = 1 ]; then
    warn "--ignore-gate: skipping the rollout gate. Diagnostics only - the platform itself refuses a re-eval behind a row that is not green."
  else
    cmd_gate "$id" > /dev/null || die "reeval-run refused: the gate is not GO (olympus.sh gate $id prints why): prechecks, the Scope Gate, the image and the seven checks fresh and green on the current bytes. Walk the line from where the push landed (olympus.sh tick $id), then retry."
  fi
  info "reeval-run: re-grades the preserved solver patches (no solver re-run; 30 % of the fresh price); the user fires it since 5 Dec 2026. NEVER push while it runs - a push stales the re-graded runs like any batch."
  node "$(prechecks_mjs)" reeval-run "$id" ${pass[@]+"${pass[@]}"} || return 1
  info "NEXT: olympus.sh reeval-wait $id   (100 s a call; exit 3 = the same command again)   then: olympus.sh rollouts $id  ->  the local review  ->  olympus.sh trialqa-gate $id  ->  olympus.sh trialqa-run $id (Trial QA needs a re-run once the re-graded runs land; the user fires it)"
}

# rollouts — tally of every live run by codename, the bar, the platform criteria and the reading order.
cmd_rollouts() {
  need_id "${1:-}"
  local f="/tmp/olympus-runs-$1.json"
  _cli runs view "$1" --json > "$f" 2>/dev/null || die "runs view failed"
  _collect ingest runs "$1" "$f"
  # Runs carry `batchTag` (batch-<uuid> = a fresh batch; reeval-<uuid> = a re-grade of preserved
  # solver patches - yours via `reeval-run`, or the platform's own - each with `reEvalRound`),
  # `taskAgentCodename` (Nova / Orion / Vega: the slot, whatever CLI it runs on today), a top-level
  # `verdict` (== .output.verdict) and `fault` (pass|agent|problem|infra|cancelled|cheat). The bar
  # reads EVERY live (stale:false, scratched:false), unhinted run of the current line-up, by
  # codename pool - never one batch; a re-eval batch is those runs re-graded on the current bytes.
  # infra/cancelled are neither pass nor fail. The server's pools (criteria.mjs) are the truth: a
  # run of a previous line-up is live here and outside the pools there.
  jq -r '
    (.runs | map(select((.stale // false)|not) | select((.scratched // false)|not))) as $live
    | ($live | map(select((.hinted // false)|not))) as $own
    | def working: select(.status=="completed" and .verdict != null and .fault != "infra" and .fault != "cancelled");
      "version v\(.version)  live runs: \($live|length) (unhinted: \($own|length); fresh batch-*: \([$own[]|select((.batchTag // "")|startswith("batch-"))]|length), re-eval reeval-*: \([$own[]|select(((.batchTag // "")|startswith("reeval-")) or (.reEvalRound != null))]|length); hinted: \([$live[]|select(.hinted)]|length))",
      "  by codename (live, unhinted; local recount): \($own | group_by(.taskAgentCodename // .taskAgentType) | map("\(.[0].taskAgentCodename // .[0].taskAgentType // "?") \([.[]|select(.fault=="pass")]|length)/\([.[]|working]|length) working, \([.[]|select(.status=="pending" or .status=="running")]|length) running, \([.[]|select((.status != "pending" and .status != "running") and ((.status=="completed" and .verdict != null and .fault != "infra" and .fault != "cancelled")|not))]|length) infra/null") | join(" · "))",
      "  env blockers    = \([$own[]|select(.output.environmentBlocker.detected==true)]|length)   unfair-blame flags = \([$own[]|select(.output.environmentBlocker.agentBlameUnfair==true)]|length)",
      (($own[]|select(.output.environmentBlocker.agentBlameUnfair==true or .output.environmentBlocker.detected==true)) | "    ! \(.id|tostring|.[:12]) \(.output.environmentBlocker.type // "?"): \(.output.environmentBlocker.finding // "")"),
      "--- per run (live, unhinted; newest first)",
      ($own | sort_by(-(.createdAt // 0)) | .[] | "  \(.id|tostring|.[:12])  \(.label // "?")  \(.taskAgentCodename // .taskAgentType)->\(.evalAgentCodename // .evalAgentType)  \(.batchName // (.batchTag|tostring|.[:14]))  \(.status)  fault=\(.fault // "-")  \(.verdict // .output.verdict // "-")\(if .reEvalRound != null then "  reeval=r\(.reEvalRound)" else "" end)  files=\(.output.filesModified // "-") newTests=\(.output.newTestsPassed // "-") loc=\(.output.solutionLOC // "-") traj=\(.output.trajectoryLength // "-")  \(.output.summary // "" | .[:90])"),
      "--- platform criteria (reset to pending by ANY push; runs of a previous line-up drop out)",
      "  observedPassRate=\(.criteria.observedPassRate // "-")  computedDifficulty=\(.criteria.computedDifficulty // "-")  allPassing=\(.criteria.allPassing // "-")  olympusV2=\(.criteria.olympusV2 // "-")",
      (.criteria.criteria[]? | "  \(.status)\t\(.id)\(if .label then " (\(.label))" else "" end)\t\(.detail // "")")' "$f"
  echo "--- the bar (criteria.mjs: the server pools, the four agent rows, the banner, the plan, Trial QA's price)"
  node "$(criteria_mjs)" "$1" --file "$f" --eval "$ROLLOUT_EVAL" --first "$FIRST_CODENAME" 2>/dev/null || warn "criteria.mjs failed (node?)"
  if [ "$(jq '[(.runs // [])[] | select((.stale // false) | not) | select((.scratched // false) | not) | select((.taskAgentCodename // "") == "Nova")] | length' "$f" 2>/dev/null || echo 0)" != 0 ]; then
    echo "--- the near-miss table (information only: Nova is not judged since 2026-11-21)"
    cmd_nearmiss "$1" || true
  fi
  echo
  info "READ IT IN THIS ORDER (criteria v4, the rows of 9 Dec 2026: 4+ working Orion runs - Vega is not counted and runs only for the solve when Orion has none, one at a time; a board planned under the 2026-11-21 rule wants 4 on each; Nova is optional and not judged; Orion solves it in at most $MAX_PCT % of its runs, 0 is fine when Vega solves it; Orion or Vega solves it at least once; every Orion run that solves it reads 256K or more of sequence length, and when no Orion run solves it every Orion run must. The STATE line above says which applies):"
  info "  WAIT -> olympus.sh rollouts-wait $1 ; MEASURING -> olympus.sh tick $1 in a few minutes (the worker's sequence-length backfill). Push nothing in either."
  info "  Orion over $MAX_PCT %, or two Orion solves before eight runs (TOO_EASY_ORION) -> 2emh against Orion's solving patches, never against a correct Vega pass (Vega has no cap). rollouts-run $1 --more = ONE dilution round on the user's word"
  info "      (two solves need eight runs; every solve must still read 256K or more; every graded run beyond 8 adds its own price and 5 tokens to Trial QA)."
  info "  an Orion SOLVE under 256K (CONTEXT_SHORT, solve) -> 2ctx NOW: it is permanent on these bytes - every solving run is judged, no further run removes it. The task does not force"
  info "      exploration: a cross-cutting change, forced reading of the repo's conventions, long test cycles. Push, the staled checks, a fresh probe."
  info "  no Orion solve and an Orion run under 256K (CONTEXT_SHORT, run / probe) -> the no-solve route is closed on these bytes. Two exits: 2ctx, or an Orion solve at 256K or more"
  info "      (it satisfies the row on its own; solving runs tend to run shorter than failing ones). rollouts-run $1 --more continues on the user's word (at 4+: --only orion --count N)."
  info "      (length is turns and the code the solver writes, never words or tests; olympus.sh seqsplit $1 <run> shows where a run's length came from)"
  info "  ORION / COHORT -> olympus.sh rollouts-run $1 fires what the plan prints on the same bytes (Orion to $MIN_RUNS; then, only with no Orion solve, one Vega at a time until it solves); the user fires it. Push NOTHING between. While it runs:"
  info "      olympus.sh replay $1 <PIN>, then the shadow panel on every solve you have (references/fp-panel.md: probes as tests, olympus.sh probe-run <PIN> fp/patches/<run>.patch)."
  info "  Orion at $MIN_RUNS or more and Vega at $MIN_RUNS with no solve (TOO_HARD) -> 2hld in the user's order (2026-10-22): olympus.sh closest $1 - the closest run of either model and the tests it failed"
  info "      Inspect the official baseline and new JUnit and the public contract. Correct unfair, redundant or out-of-scope assertions; keep genuine regressions."
  info "      Clarify real ambiguity if needed. Prove any change with twobytwo and replay $1 <PIN> --all --base on the unchanged cohort, then check the re-eval offer before fresh runs."
  info "  every row passing (FULL) -> no batch: the local review of every graded run - olympus.sh replay $1 <PIN> + probe-run on every solve (wrong passes), olympus.sh failmap $1 on every"
  info "      fail (unfair fails) -> every DIVERGES line and every UNGROUNDED test a ledger row or a fix -> olympus.sh trialqa-gate $1 -> GO -> olympus.sh trialqa-run $1 (the user fires it; 30 tokens for"
  info "      the first 8 graded runs + 5 a run beyond) -> trialqa-wait -> trialqa-verdict. PASSED -> olympus.sh submit $1 = accepted and paid. ONE_MORE_RUN -> trialqa-run again, no charge; the user fires it."
  info "      FAILED -> fix what the report names in test.patch / Description.md / the environment -> push -> the staled checks in step order -> reeval-run when only tests/solution"
  info "      changed and the offer is eligible, a fresh cohort otherwise -> Trial QA again (the user fires each). Authors cannot contest Trial QA."
  info "fault=problem (FAIL_TEST_MISMATCH / FAIL_TEST_BROKEN) is author-side. An infra / null-verdict run is outside every pool: the same plan refills it, no push."
  info "Every run counts, including any added later; only runs on the current task and the current agent line-up count. After submit nothing fires: gate reads DONE."
  info "Artifacts: olympus runs artifact $1 <run-id> --key trajectory|workspaceDiff|solutionPatch|testLog|evalResult   (runs show is broken)"
}

# intake — the pre-rollout intake in one read. Prechecks (latest run, non-pass rows), Scope Gate, image.
cmd_intake() {
  need_id "${1:-}"
  local id="$1"
  local bad=0 o
  echo "=== prechecks (latest run) ==="
  o=$(node "$(prechecks_mjs)" show "$id" 2>&1) || bad=1; printf '%s\n' "$o"
  echo; echo "=== scope gate ==="
  o=$(node "$(prechecks_mjs)" scopegate "$id" 2>&1) || bad=1; printf '%s\n' "$o" | head -4
  echo; echo "=== image ==="
  o=$(node "$(prechecks_mjs)" build "$id" 2>&1) || bad=1; printf '%s\n' "$o"
  echo
  if [ "$bad" = 1 ]; then warn "intake: a read failed (the lines above say which). Nothing is decided from a board that was not read: olympus.sh auth, then intake again."; return 1; fi
  info "Intake is done when: no precheck 'fail', scope gate verdict=pass fresh=true, image action=BUILT. The Scope Gate and the image lock the quality checks: nothing in step 1 fires before them."
  info "Triggers (each spends tokens, ask first): prechecks-run | scopegate-run | build-run  <ID> --force"
}

# Poll budget per quality check, in minutes: about twice the slowest job the platform has shown
# for that key (dd collector + the September 2026 research archive, all before the 2026-11-17
# relaunch: verifyFlakiness 28 max, verifySolution 16, solutionQuality 12.5, verifyFairness 9,
# descriptionQuality 4, verifyTests 3.5; rewardHacking has no timing on record yet).
# Those figures are what a job takes IN ALL. What one CALL of a wait takes is short, and that is
# deliberate (2026-09-27): every wait is a FOREGROUND poll of 100 s by default, so it returns
# inside any tool timeout, prints where the job stands, and ends with `NEXT: <command>`. A wait
# never detaches itself - one that did returned at once, the session finished its other work and
# nothing woke it again. Exit 0 = done. Exit 3 = still running on the platform: not a verdict,
# not a failure; run the same command again, now. `--for <seconds>` (up to 540) is for a wait
# started in the harness's own background, which wakes the session when the command exits.
WAIT_CALL_S="${OLYMPUS_WAIT_S:-100}"; WAIT_CALL_MAX_S=540; WAIT_POLL_S="${OLYMPUS_POLL_S:-15}"
_wait_budget() {  # [--for <s>] [--timeout <min>] -> seconds for this call
  local s="$WAIT_CALL_S" prev="" a
  for a in "$@"; do
    case "$prev" in --for) s="$a" ;; --timeout) case "$a" in ''|*[!0-9]*) ;; *) s=$(( a * 60 )) ;; esac ;; esac
    prev="$a"
  done
  case "$s" in ''|*[!0-9]*) s=100 ;; esac
  [ "$s" -gt "$WAIT_CALL_MAX_S" ] && s="$WAIT_CALL_MAX_S"
  [ "$s" -lt 15 ] && s=15
  echo "$s"
}
_check_budget() {
  case "$1" in
    verifyFlakiness|verifySolution)        echo 30 ;;
    solutionQuality)                       echo 25 ;;
    verifyFairness)                        echo 20 ;;
    descriptionQuality|verifyTests)        echo 8 ;;
    *)                                     echo 10 ;;
  esac
}

cmd_wait() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local budget start now keys="" f k b expect=0 seen=0
  budget=$(_wait_budget "$@"); start=$(date +%s)
  while :; do
    f=$(snap "$id") || return 1
    keys=$(jq -r '[(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select(.value.status=="pending" or .value.status=="queued" or .value.status=="running") | .key] | join(" ")' "$f" 2>/dev/null)
    now=$(date +%s)
    if [ -n "$keys" ]; then
      seen=1
      for k in $keys; do b=$(_check_budget "$k"); [ "$b" -gt "$expect" ] && expect=$b; done
      printf '  %4ss  running: %s\n' "$(( now - start ))" "$keys"
    elif [ "$seen" = 1 ] || [ $(( now - start )) -ge 30 ]; then
      # nothing registered: finished - or never fired. The first ~45 s after a trigger the rows
      # do not exist yet, which is why the loop does not leave on the first empty read.
      echo "WAIT: done - no quality check is pending or running ($(( now - start ))s)."
      echo "NEXT: olympus.sh status $id   then   olympus.sh next $id"
      return 0
    fi
    [ $(( now - start + WAIT_POLL_S )) -gt "$budget" ] && break
    sleep "$WAIT_POLL_S"
  done
  if [ "$seen" = 0 ]; then
    echo "WAIT: done - nothing was seen pending or running in ${budget}s."
    echo "NEXT: olympus.sh tick $id"
    return 0
  fi
  echo "WAIT: still running after ${budget}s: $keys   (in all, up to ~${expect} min on this platform's history)"
  echo "NEXT: olympus.sh wait $id      <- the same command, now. Not a verdict, not a failure; never re-trigger, push nothing."
  return 3
}

# qwatch <ID> [--for S] - THE QUALITY WATCH (2026-11-04, the user's order: "run test quality and solution quality
#   with a separate watch to fix them asap while other checks run"). Watches verifyFairness and solutionQuality
#   only (OLYMPUS_QWATCH overrides the list) and returns the moment ONE of them lands - completed, with a
#   completedAt newer than when the watch began - printing its readout so the fix starts while verifyTests,
#   verifySolution, verifyFlakiness and descriptionQuality are still running (since 2026-11-17 the two watched checks sit in steps 2 and 3: each is fired when its step opens). The fix is local at
#   once (edit, twobytwo, testgate, lintgate); the push waits for the board to go quiet (push refuses while a
#   check is in flight: a push stales it with its tokens spent; --now is the user's word), then run-one re-fires
#   only the two. Exit 0 = one landed; 3 = budget spent, still running (the same command again, in the harness's
#   background with --for 540); 4 = neither watched check is pending or running (nothing to watch: fire them).
cmd_qwatch() {
  need_id "${1:-}"; local id="$1"; shift || true
  local keys="${OLYMPUS_QWATCH:-verifyFairness solutionQuality}" budget start now f k st ca ca0 landed running others seen=0 base
  budget=$(_wait_budget "$@"); start=$(date +%s)
  f=$(snap "$id") || return 1
  base=$(mktemp "${TMPDIR:-/tmp}/qwatch.XXXXXX")
  for k in $keys; do printf '%s\t%s\n' "$k" "$(jq -r --arg k "$k" '(.checks.dynamicChecks // .dynamicChecks)[$k] | (.completedAt // 0) | floor' "$f" 2>/dev/null || echo 0)" >> "$base"; done
  while :; do
    landed=""; running=""
    for k in $keys; do
      read -r st ca <<< "$(jq -r --arg k "$k" '(.checks.dynamicChecks // .dynamicChecks)[$k] | "\(.status // "absent") \((.completedAt // 0) | floor)"' "$f" 2>/dev/null || echo "absent 0")"
      ca0=$(awk -F'\t' -v k="$k" '$1 == k {print $2; exit}' "$base")
      case "$st" in pending|running) running="$running $k"; seen=1 ;; completed) [ "${ca:-0}" -gt "${ca0:-0}" ] 2>/dev/null && landed="$landed $k" ;; esac
    done
    others=$(jq -r --arg w " $keys " '[(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select(.value.status=="pending" or .value.status=="queued" or .value.status=="running") | .key | . as $k | select(($w | index(" " + $k + " ")) == null)] | join(" ")' "$f" 2>/dev/null)
    now=$(date +%s)
    if [ -n "$landed" ]; then
      for k in $landed; do
        echo "QWATCH: $k LANDED after $(( now - start ))s - verdict $(jq -r --arg k "$k" '(.checks.dynamicChecks // .dynamicChecks)[$k].output.verdict // "-"' "$f")"
        case "$k" in
          verifyFairness)  cmd_fairness "$id" | sed 's/^/  /' ;;
          solutionQuality) cmd_scores "$id" 2>/dev/null | sed 's/^/  /'
                           jq -r '((.checks.dynamicChecks // .dynamicChecks).solutionQuality.output.evaluation // {}) as $e
                                  | ([$e | to_entries[] | select(.value|type=="object") | "  \(.key): \(.value.level // "-") (score \(.value.score // "-")/3)\n    reasoning: \(.value.reasoning // "-" | tostring | .[0:700])"]
                                     + [ ($e.issues // [])[] | "  ISSUE: \(. | tostring | .[0:400])" ]
                                     + [ "  summary: \($e.summary // $e.overall_feedback // "-" | tostring | .[0:500])" ]) | .[]' "$f" 2>/dev/null ;;
          *)               "$0" findings "$id" "$k" 2>/dev/null | head -60 | sed 's/^/  /' ;;
        esac
      done
      [ -n "$running" ] && echo "QWATCH: still running:$running"
      if [ -n "$others" ]; then echo "others still running: $others - a push now stales them with their tokens spent: fix LOCALLY now (edit, twobytwo, testgate, lintgate), push when 'olympus.sh wait $id' reads done (--now is the user's word), then run-one $id <key> for the two only."
      else echo "the board is quiet: fix, push, then run-one $id <key> for what the push staled (olympus.sh next $id)."; fi
      echo "NEXT: fix the findings above now; $( [ -n "$running" ] && echo "then olympus.sh qwatch $id --for 540 for the other" || echo "then olympus.sh wait $id" )"
      rm -f "$base"; return 0
    fi
    if [ -z "$running" ] && { [ "$seen" = 1 ] || [ $(( now - start )) -ge 30 ]; }; then
      echo "QWATCH: nothing to watch - none of [$keys ] is pending or running ($(( now - start ))s; the rows appear ~45 s after a trigger). Fire them first: run-one $id verifyFairness / solutionQuality."
      echo "NEXT: olympus.sh next $id"; rm -f "$base"; return 4
    fi
    printf '  %4ss  watching:%s   others:%s\n' "$(( now - start ))" "${running:- -}" "${others:- -}"
    [ $(( now - start + WAIT_POLL_S )) -gt "$budget" ] && break
    sleep "$WAIT_POLL_S"; f=$(snap "$id") || { rm -f "$base"; return 1; }
  done
  echo "QWATCH: still running after ${budget}s:$running   (others: ${others:--}; verifyFairness takes ~$(_check_budget verifyFairness) min, solutionQuality ~$(_check_budget solutionQuality) min in all)"
  echo "NEXT: olympus.sh qwatch $id --for 540      <- the same command, in the harness's background. Not a verdict; push nothing."
  rm -f "$base"; return 3
}

cmd_status() {
  need_id "${1:-}"
  _upstream_notice
  local f; f=$(snap "$1") || exit 1
  { printf 'STATUS\tSTEP\tCHECK\tVERDICT\tSTALE\tFRESH\n'
    _board_tsv "$f" | awk -F'\t' -v OFS='\t' '{ print ($7 == "gone" ? "GONE" : $3), $2, $1, $4 $8, ($5 == "true" ? "STALE" : ""), ($6 == "fresh" ? "yes" : ($6 == "pre-push" ? "NO" : ($6 == "?" ? "?" : "-"))) }'
  } | _tsv_table
  info "$(_settled_note "$f")"
  info "descriptionQuality +RC = requirementCount blocking (obligations, not words), +AI = the authorship gate blocking: olympus.sh findings <ID> descriptionQuality reads them first."
  info "+ERROR = completed, not stale, with no verdict and an error message (\"Check could not complete. Please retry.\"): an execution error, not a verdict. next names the retry of that key alone."
  info "GONE = a key removed from the platform on 2026-11-17 that still sits on this board: history, never fired, never a blocker. not_run = one of the seven keys the board does not carry yet."
  info "FRESH=NO means the check completed BEFORE your last push. Legitimate when the push could not"
  info "affect its inputs (a description edit does not invalidate verifyTests). A DEFECT when it can:"
  info "an archived pre-fix record can resurface reading PASS + stale:false. Ask which push it saw before believing it."
  info "FRESH=? means this board carries no draft-edit timestamp to compare with: read the STALE column."
}

cmd_messages() {
  need_id "${1:-}"
  local _snapf; _snapf=$(snap "$1") || exit 1
  jq -r '(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object")
         | select(.value.output.message // empty)
         | "=== \(.key) [\(.value.output.verdict // "-")] ===\n\(.value.output.message)\n"' "$_snapf"
  info "A PASS verdict does not mean the check had nothing to say. Watch for the offline-eval hazard on verifySolution."
}

cmd_prechecks() {
  need_id "${1:-}"
  # Statuses are lower-case. The array holds one entry PER STAGE, appended across runs -
  # [-1] is the last STAGE, not the last RUN, and silently hides every other stage's findings.
  # Render the NEWEST entry of EVERY stage (a partial re-run re-creates only some stages) and
  # say how old each is, so a stage that did not re-run is visible instead of silently wrong.
  local f n
  f=$(snap "$1") || exit 1
  n=$(jq -r '(.checks.stages // .prechecks // []) | group_by(.stageId) | length' "$f")
  { printf 'STATUS\tSTAGE\tAGE\tCHECK\tMESSAGE\n'
    jq -r --arg now "$(date +%s)" '(.checks.stages // .prechecks // [])
           | group_by(.stageId) | map(max_by(._creationTime)) | .[]
           | .stageId as $stage | .status as $sst
           | (if (._creationTime // 0) > 1000 then ([0, ((($now|tonumber) - (._creationTime / 1000)) / 60 | floor)] | max | tostring + "m") else "?" end) as $age
           | ([ .checks[]? | select(.status != "pass") ] as $bad
              | if ($bad|length) == 0 then [ $sst, $stage, $age, "-", "(all pass)" ]
                else $bad[] | [ .status, $stage, $age, (.key // .name), (.message // "" | .[:160]) ] end)
           | @tsv' "$f"
  } | _tsv_table
  info "stages seen: $n (expect github_setup, problem_and_tests, plagiarism_review, dockerfile, solution_patch). pending stages are NOT listed - confirm with intake."
  [ "${n:-0}" -lt 5 ] && warn "fewer than 5 stages - a stage has never run or the run is still pending." 
  info "To fix: edit deliverables/ locally, 'olympus.sh push $1', then ask the user and 'olympus.sh prechecks-run $1 --force'."
  info "Only 'fail' blocks. 'warning' is advisory — decline any that would break a tested requirement."
}

cmd_findings() {
  need_id "${1:-}"; [ -n "${2:-}" ] || die "usage: olympus.sh findings <ID> <checkKey>"
  local f; f=$(snap "$1") || exit 1
  if ! has_key "$f" "$2"; then
    is_retired "$2" && warn "$2 $RETIRED_NOTE."
    warn "$2 is not on the board right now: a key never triggered was never there (rewardHacking appears once step 2 has fired)."
    warn "Read: olympus.sh next $1   (the seven keys, their steps and what locks them)"; return 1
  fi
  if [ "$2" = descriptionQuality ]; then
    # the two blocking gates hide behind a positive summary line: majors 0 + minors 0 + FAIL = one of these
    jq -r '(.checks.dynamicChecks // .dynamicChecks).descriptionQuality | (.output | if type=="string" then (try fromjson catch {}) else (. // {}) end) as $o
           | "READ FIRST: verdict=\($o.verdict // "-")  requirementCount.blocking=\($o.evaluation.requirementCount.blocking // "-")  aiDetection: fractionAi=\($o.evaluation.aiDetection.fractionAi // "-") prediction=\($o.evaluation.aiDetection.prediction // "-") blocking=\($o.evaluation.aiDetection.blocking // "-") words=\($o.evaluation.aiDetection.wordCount // "-")  majors=\($o.evaluation.verdictBasis.majors // "-") minors=\($o.evaluation.verdictBasis.minors // "-")"' "$f" 2>/dev/null
    echo "  (requirementCount counts obligations, not words - no count or threshold is exposed: cut whole families; aiDetection is deterministic on identical bytes)"
  fi
  jq --arg k "$2" '(.checks.dynamicChecks // .dynamicChecks)[$k] | if .output == null then {status, stale, note: "no output yet (running, or an error record with no verdict)"} else .output end' "$f"
}

# fairness <ID> [--json] - THE COVERAGE READOUT (2026-11-04, the user's order: "look for n/n covered and use that
#   text to reach fully covered or 1-2 suggestions faster"). verifyFairness.output carries requirements[] (each
#   with `covered` yes|partial, `coveringTests`, `sourceQuote` - the description sentence the panel read),
#   coverageSuggestions[] (`area`, `gapKind`, `requirement`, `sourceIfAdded`, `suggestion`; one per partial
#   requirement as a rule) and tests[] (`name`, `fairness` Prompt-stated|Repo-discoverable|..., `concerns`).
#   The readout prints COVERED n/N, every partial requirement with the suggestion that closes it, the rulings,
#   and the verdict: CONVERGED when at most OLYMPUS_COVERAGE_SLACK (2) suggestions remain. The two problems
#   that settled the rule read 8/10 (two partials, two suggestions) and 12/12 covered.
cmd_fairness() {
  need_id "${1:-}"; local f; f=$(snap "$1") || exit 1
  if [ "${2:-}" = --json ]; then jq '(.checks.dynamicChecks // .dynamicChecks).verifyFairness.output' "$f"; return; fi
  jq -r --argjson slack "${OLYMPUS_COVERAGE_SLACK:-2}" '
    (.checks.dynamicChecks // .dynamicChecks).verifyFairness as $v
    | if ($v|type) != "object" then "verifyFairness: not on the board (never fired, or running)" else
      ($v.output // {}) as $o | ($o.requirements // []) as $r | ($o.coverageSuggestions // []) as $s
      | ([$r[] | select(.covered == "yes")] | length) as $yes | ([$r[] | select(.covered == "partial")] | length) as $part
      | ([$r[] | select(.covered != "yes" and .covered != "partial")] | length) as $no
      | ($s | length) as $ns
      | [ "verifyFairness  status=\($v.status // "-")  stale=\($v.stale // false)  verdict=\($o.verdict // "-")  unfairTestCount=\($o.unfairTestCount // "-")  \($o.message // "")",
          "COVERED \($yes)/\($r|length) requirements (yes \($yes), partial \($part), no \($no))   coverage suggestions \($ns)   -> " +
            (if $ns <= $slack then "CONVERGED (at most \($slack) may remain: the user'"'"'s rule, 2026-11-04 - the FINAL sweep, the prechecks and Scope Gate recapture, then the rollout gate)"
             else "NOT CONVERGED (\($ns - $slack) too many: close the partial requirements below, fair ones first)" end) ]
        + [ $r[] | select(.covered != "yes") | . as $q
            | "PARTIAL  [\(.covered)] \(.requirement // "")",
              "         source: \(.sourceQuote // "-" | tostring | .[0:220])",
              "         covering tests: \(if ((.coveringTests // []) | length) == 0 then "none" else ((.coveringTests // []) | join(", ")) end)",
              ([$s[] | select(.requirement == $q.requirement)] | if length == 0 then "         suggestion: none matched by requirement text (read the SUGGESTION rows)" else (.[] | "         suggestion [\(.gapKind // "-"), \(.area // "-"), \(.sourceIfAdded // "-")]: \(.suggestion // "")") end) ]
        + [ $s[] | . as $g | select(([$r[] | select(.covered != "yes" and .requirement == $g.requirement)] | length) == 0)
            | "SUGGESTION [\(.gapKind // "-"), \(.area // "-"), \(.sourceIfAdded // "-")] on \"\(.requirement // "" | .[0:120])\": \(.suggestion // "")" ]
        + [ ($o.tests // [])[] | select((((.concerns // []) | length) > 0) or ((.fairness // "") | test("unfair|unsupport|not (stated|supported|discoverable|derivable)|brittle|invent|over-?specif"; "i")))
            | "RULING   \(.name // "?"): \(.fairness // "-")  \((.concerns // []) | tostring | .[0:220])" ]
        + [ "overall: \($o.overall // "" | .[0:400])" ]
      | .[] end' "$f"
}

cmd_scores() {
  need_id "${1:-}"
  local _snapf; _snapf=$(snap "$1") || exit 1
  # There is NO numeric score and NO .evaluation.criteria object. The criteria are top-level
  # keys of .output.evaluation, each carrying a string `level` and a constant max_score of 3.
  jq '(.checks.dynamicChecks // .dynamicChecks).solutionQuality as $sq
      | if $sq == null then {note: "solutionQuality is not on the board (never fired, or running)"} else
        {status: $sq.status, stale: $sq.stale, verdict: $sq.output.verdict,
         code_quality:               $sq.output.evaluation.code_quality.level,
         solution_comprehensiveness: $sq.output.evaluation.solution_comprehensiveness.level,
         summary:                    $sq.output.evaluation.summary,
         contested:                  $sq.output._solutionQualityContested} end' "$_snapf"
  info 'Target is "Fully Met" on BOTH criteria. "Partially Met" is what the portal renders as 2/3.'
  info 'max_score is the constant 3 - never test for a literal 3, it reads as a permanent pass.'
  info 'That is the shape before 17 Nov 2026. Since the relaunch each blocking issue gives the input, the expected output, what the solution returned, why, and a suggested change; code-quality notes do not block. When the levels above read null: olympus.sh findings <ID> solutionQuality.'
}

cmd_stale() {
  need_id "${1:-}"
  local _snapf; _snapf=$(snap "$1") || exit 1
  jq -r '(.checks.dynamicChecks // .dynamicChecks) | to_entries[]
         | select(.value|type=="object") | select(.value.stale) | .key' "$_snapf" \
    | while IFS= read -r k; do if is_retired "$k"; then echo "GONE   $k   (removed on 2026-11-17: its stale flag is history)"; else echo "STALE  $k"; fi; done
  info "Stale verdicts describe a version that no longer exists. The rollout gate needs NOTHING stale, and a stale prerequisite locks the steps behind it."
}

cmd_readiness() {
  need_id "${1:-}"
  local f; f=$(snap "$1") || exit 1
  { printf 'STATUS\tID\tCRITERION\tDETAIL\n'
    jq -r '(.checks.readiness // .readiness).criteria[]?
           | [ .status, (.id // "-"), (.label // .id // "-"), (.detail // "") ] | @tsv' "$f"
  } | _tsv_table
  jq -r 'def b: if . == null then "-" else tostring end;
         (.checks.readiness // .readiness) | "canSubmit=\(.canSubmit | b)  cooldownAppliesToProblem=\(.cooldownAppliesToProblem | b)  trialQa=\(.trialQa.state // "-")"' "$f"
  info "The platform's own answer (the Submission criteria panel), and the ONLY CLI view of the agent* rows, rebuildSafe and harborSafe. Any stale check reads fail here."
  info "The four agent rows (9 Dec 2026): codenameCoverage (>= $MIN_RUNS working Orion runs, submit-only; Vega is not counted - 4 on each under the 2026-11-21 rule; Nova is optional and not judged), orionPassRate (Orion at most $MAX_PCT %, submit-only; 0 is fine when Vega solves it), solvable (Orion or Vega solves it at least once), passSequenceLength (every Orion run that solves it reads 256K tokens or more; when no Orion run solves it, every Orion run must)."
  info "agentNoFalsePositives is Trial QA (the row appears once runs exist): every graded rollout's result must hold up - no wrong passes, no unfair fails. Only runs of the current agent line-up count: olympus.sh rollouts <ID> reads the server pools."
  info "canSubmit is the gate of olympus.sh submit: Trial QA passed with no warnings and every row green. Accepted and paid at submit - nobody reviews it afterwards. Every agent* row resets on any push."
}

# green — the rollout gate's rows as a yes/no: prechecks, the Scope Gate, the image and the seven
# keys PASS and fresh. Exit 0 when all of them are.
cmd_green() {
  need_id "${1:-}"
  local f r st img ok=1 cq sc fresh
  f=$(snap "$1") || exit 1
  for r in prechecks scopeGate; do
    st=$(ready_row "$f" "$r")
    case "$st" in
      pass|warn) printf '  ok    %-22s %s\n' "$r" "$st" ;;
      *) printf '  NOT   %-22s %s  %s\n' "$r" "$st" "$(ready_detail "$f" "$r")"; ok=0 ;;
    esac
  done
  img=$(image_state "$1" "$f")
  if [ "$img" = BUILT ]; then printf '  ok    %-22s %s\n' image BUILT; else printf '  NOT   %-22s %s\n' image "$img"; ok=0; fi
  _board_tsv "$f" | awk -F'\t' '$7 == "seven" { g = ($3 == "completed" && $5 == "false" && ($4 == "PASS" || $8 ~ /OVERRIDDEN/)); printf "  %s %-22s %s/%s/%s\n", (g ? "ok   " : "NOT  "), $1, $3, $4 ($8 ~ /OVERRIDDEN/ ? "+OVERRIDDEN" : ""), ($3 == "not_run" ? "never run" : ($5 == "true" ? "stale" : "fresh")); if (!g) bad = 1 } END { exit bad + 0 }' || ok=0
  # the levels of the pre-v4 solutionQuality shape, when the board still carries them: information
  cq=$(jq -r '(.checks.dynamicChecks // .dynamicChecks).solutionQuality.output.evaluation.code_quality.level // empty' "$f" 2>/dev/null)
  sc=$(jq -r '(.checks.dynamicChecks // .dynamicChecks).solutionQuality.output.evaluation.solution_comprehensiveness.level // empty' "$f" 2>/dev/null)
  [ -n "$cq$sc" ] && printf '  solutionQuality levels (information): code_quality=%s  solution_comprehensiveness=%s\n' "${cq:--}" "${sc:--}"
  # Freshness. stale:false is NOT proof a result describes your current tree - an archived
  # pre-fix record can resurface with an old completedAt. This is a WARNING, not a gate: a
  # check whose inputs your push could not touch is legitimately older than the push, and
  # making it fatal would render `green` unsatisfiable.
  fresh=$(_board_tsv "$f" | awk -F'\t' '$7 == "seven" && $6 == "pre-push" { printf "%s ", $1 }')
  if [ -n "$fresh" ]; then
    printf '  older than your last push: %s\n' "$fresh"
    printf '    ^ legitimate only if that push could not affect those inputs. Record which, in handoff.md.\n'
  fi
  echo
  if [ "$ok" = 1 ]; then
    echo "Board is green: prechecks, the Scope Gate, the image and the seven keys PASS and fresh. That is the rollout gate's condition: olympus.sh gate $1."
    echo "Read the non-blocking notes once before the rollouts are paid for (olympus.sh fairness $1, olympus.sh scores $1, olympus.sh findings $1 rewardHacking):"
    echo "a requirement no test checks is where Trial QA later finds a wrong pass, and a test that asks for more than the task is where it rules an unfair fail."
    echo "Then, in order: gate -> pregate -> rollouts-run (the probe: 1 Orion) -> Orion to $MIN_RUNS -> (only with no Orion solve) one Vega at a time until a Vega solve, at most $MIN_RUNS -> the local review (replay, the shadow panel, failmap) -> trialqa-gate -> trialqa-run -> submit."
  else
    echo "Not green yet. Fix in dependency order (olympus.sh tick $1 names the one next command) — see check-playbook.md."
  fi
  [ "$ok" = 1 ]
}

cmd_evidence() {
  need_id "${1:-}"
  local _snapf; _snapf=$(snap "$1") || exit 1
  local q n=0
  while IFS= read -r q; do
    [ -z "$q" ] && continue; n=$((n+1))
    if grep -rqF "$q" repo/ 2>/dev/null; then printf 'LIVE  %s\n' "$q"
    else printf 'GONE  %s\n' "$q"; fi
  done < <(jq -r '(.checks.dynamicChecks // .dynamicChecks) as $d
                  | [ ($d[]? | select(type=="object") | .output.issues[]?.evidence.quote),
                      ($d[]? | select(type=="object") | .output.findings[]?.evidence.quote),
                      ($d[]? | select(type=="object") | .output[]? | objects | .evidence.quote?) ]
                  | map(select(type=="string" and length>0)) | unique | .[]? // empty' "$_snapf")
  if [ "$n" = 0 ]; then
    info "No source-line evidence quotes in this payload. Only findings that quote a source line carry them;"
    info "verifyFairness puts PROSE in .output.tests[].evidence, which will not grep. When the user"
    info "pastes a report instead, grep its quotes by hand before spending a round on it."
  fi
  info "GONE means the finding predates your push — already fixed. Do not re-fix it."
}

cmd_artifact() {
  need_id "${1:-}"; [ -n "${3:-}" ] || die "usage: olympus.sh artifact <ID> <checkKey> <artifactKey>"
  _cli checks artifact "$1" "$2" --key "$3"
}

cmd_snapshot() {
  need_id "${1:-}"; [ -n "${2:-}" ] || die "usage: olympus.sh snapshot <ID> <label>"
  local f; f=$(snap "$1") || exit 1
  cp "$f" "/tmp/olympus-checks-$1-$2.json"
  echo "/tmp/olympus-checks-$1-$2.json"
}

cmd_keys() {
  need_id "${1:-}"
  local f; f=$(snap "$1") || exit 1
  live_keys "$f"
  info "Only these keys exist on this board. The catalogue is seven keys (${QUALITY_KEYS[*]}): one that is missing here has never run."
  info "A key removed on 2026-11-17 (${RETIRED_KEYS[*]}) may still sit on an old board: history, never triggered."
}

# patchscope — the one defect no platform check can see.
# test.patch must not edit a file the solver will edit: the harness re-applies test.patch on
# top of the solver's tree, the 3-way merge conflicts, and it RESETS those files to base,
# zeroing the hidden suite (new_tests_passed 0/N, fault=problem).
# leakscan — THE HIDDEN-TEST LEAK GATE. Zero comment/docstring lines in test.patch (the
# //go:build, // +build and #! directives are exempt) and zero platform/authoring vocabulary in
# either patch. Precedent: a header comment above `package runmetric_test` saying the tests lived
# in the "challenge package" shipped as a Blocker (platform_content_leak). Exit 1 on any hit.
# --allow <regex> exempts justified domain words (record the reason in handoff.md).
LEAK_VOCAB='payout|acceptance score|thousandths|challenge|platform|grader|grading|reviewer|hidden[ -]?test|benchmark|(^|[^a-z])solver|olympus|shipd|(^|[^a-z0-9_])mars([^a-z0-9_]|$)|(^|[^a-z0-9_])quest([^a-z0-9_]|$)|base[ -]?(spec|suite)|baseline|pinned|(^|[^a-z0-9_])f2p([^a-z0-9_]|$)|(^|[^a-z0-9_])p2p([^a-z0-9_]|$)|fail[ -]?to[ -]?pass|pass[ -]?to[ -]?pass|the agent|(^|[^a-z0-9_])prompt([^a-z0-9_]|$)|evaluation|reference (impl|solution)|the solution|solution\.patch|test\.patch|(^|[^a-z0-9_])captured([^a-z0-9_]|$)|regression suite|pre-solution|(^|[^a-z0-9_])candidate([^a-z0-9_]|$)|the task'
cmd_leakscan() {
  local tp="deliverables/test.patch" sp="deliverables/solution.patch" allow="" a prev="" bad=0 cm=0
  for a in "$@"; do [ "$prev" = --allow ] && allow="$a"; prev="$a"; done
  [ -f "$tp" ] || die "no $tp (run from the workspace root)"
  local added; added=$(mktemp)
  # added lines of test.patch, tab-separated: file <TAB> line
  awk '/^\+\+\+ b\//{f=substr($0,7); next} /^(---|@@)/{next} /^\+/{print f "\t" substr($0,2)}' "$tp" > "$added"
  echo "--- comments / docstrings in test.patch (must be none: the author's zero-comment rule)"
  if ! awk -F'\t' '
    function ext(f, n, p){ n=split(f,p,"."); return (n>1)?tolower(p[n]):"" }
    { f=$1; l=$2; sub(/^[ \t]+/,"",l); if (l=="") next
      e=ext(f); base=f; sub(/.*\//,"",base); hit=""
      if (e ~ /^(go|rs|js|jsx|ts|tsx|java|kt|kts|c|cc|cpp|h|hpp|cs|swift|scala|dart|proto)$/) {
        if (l ~ /^\/\/go:build/ || l ~ /^\/\/ \+build/) next
        if (l ~ /^\/\// || l ~ /^\/\*/ || l ~ /^\*/) hit="COMMENT  "
        else if (l ~ /[^:]\/\/[ \t]/) hit="TRAILING?"
      } else if (e ~ /^(py|sh|bash|rb|pl|yaml|yml|toml|cfg|ini|mk)$/ || base=="test.sh" || base=="Makefile" || base=="Dockerfile" || base==".dockerignore") {
        if (l ~ /^#!/) next
        if (l ~ /^#/) hit="COMMENT  "
        else if (l ~ /^("""|\047\047\047)/) hit="DOCSTRING"
        else if (l ~ /[ \t]#[ \t]/) hit="TRAILING?"
      } else if (e ~ /^(sql|lua|hs)$/) { if (l ~ /^--/) hit="COMMENT  " }
      if (hit!="") { printf "  %s %s: %s\n", hit, f, $2; bad=1 } }
    END { exit bad ? 1 : 0 }' "$added"; then
    cm=1; echo "  (author's rule: zero comments in test.patch - delete each COMMENT or DOCSTRING line and check each TRAILING? line by hand; the exit status counts only the vocabulary below)"
  else echo "  none"; fi
  echo "--- platform / authoring vocabulary in added lines of both patches (must be none)"
  local hits="" f h
  for f in "$tp" "$sp"; do
    [ -f "$f" ] || continue
    # match on the line CONTENT only - the file name itself contains "test.patch"
    h=$( { grep -nE '^\+[^+]' "$f" || true; } | grep -iE "$LEAK_VOCAB" | { if [ -n "$allow" ]; then grep -viE "$allow"; else cat; fi; } | sed "s|^|$f:|" || true)
    [ -n "$h" ] && hits="${hits:+$hits
}$h"
  done
  # a word the repository itself uses at the pin is its vocabulary, not a leak (dvc.prompt, "candidate
  # pairs" in resolve.py): allowed automatically and named, so no --allow round is spent on it
  if [ -n "$hits" ] && [ -d repo ]; then
    local kept="" l w repo_words=""
    while IFS= read -r l; do
      w=$(printf '%s' "${l#*:*:}" | grep -oiE "$LEAK_VOCAB" | head -1 | sed 's/[^A-Za-z ]//g; s/^ *//; s/ *$//' | tr '[:upper:]' '[:lower:]')
      if [ -n "$w" ] && git -C repo grep -qiwE "$w" HEAD -- ':!*test*' ':!*spec*' 2>/dev/null; then
        case " $repo_words " in *" $w "*) ;; *) repo_words="$repo_words $w" ;; esac
      else kept="${kept:+$kept
}$l"; fi
    done <<< "$hits"
    [ -n "$repo_words" ] && echo "  repo words, allowed (the repository's own source at HEAD uses them):$repo_words"
    hits="$kept"
  fi
  if [ -n "$hits" ]; then printf '%s\n' "$hits" | sed 's/^/  /'; bad=1; else echo "  none"; fi
  rm -f "$added"
  if [ "$bad" = 1 ]; then
    warn "LEAK GATE FAILED. Delete every comment/docstring in test.patch (the test name carries the meaning);"
    warn "rename or reword every vocabulary hit so it reads as an ordinary PR to the repo. A genuine domain word"
    warn "(a 'platform' package, an election 'candidate') is exempted with --allow '<regex>' and a line in handoff.md."
    return 1
  fi
  if [ "$cm" = 1 ]; then echo "OK — no platform vocabulary in either patch; the comments listed above must still go before a push."; else echo "OK — no comments in test.patch, no platform vocabulary in either patch."; fi
}

# pinprobe — THE PINNED-COMMIT GATE. Replays the grading harness's base-tree inspection inside the
# built image, for every path test.patch touches, as uid 1000 and as uid 4242 with no home.
# Precedent: "Failed to inspect base tree for test-patch file '...': fatal: not a tree object.
# Test environment is corrupt" — the image's .git no longer resolved the pin; the batch was spent.
cmd_pinprobe() {
  local pin="${1:-}" img="${2:-}" patch="${3:-deliverables/test.patch}" rc=0 uid paths
  [ -n "$pin" ] && [ -n "$img" ] || die "usage: olympus.sh pinprobe <pinned-commit> <image> [test.patch]"
  [ -f "$patch" ] || die "no such patch: $patch"
  command -v docker >/dev/null 2>&1 || die "docker not found"
  paths=$(grep '^+++ b/' "$patch" | sed 's|^+++ b/||' | tr '\n' ' ')
  for uid in 1000:1000 4242:4242 0:0; do
    echo "--- inside $img as uid $uid (HOME=/nonexistent, --network none)"
    docker run --rm --network none -u "$uid" -e HOME=/nonexistent -e PIN="$pin" -e PATHS="$paths" "$img" bash -c '
      cd /app 2>/dev/null || { echo "  FAIL no /app"; exit 1; }
      bad=0
      if git rev-parse --verify -q "$PIN^{commit}" >/dev/null 2>&1; then echo "  OK   pin is a commit in .git"
      else echo "  FAIL pin does not resolve: $(git rev-parse --verify "$PIN^{commit}" 2>&1 | head -1)"; bad=1; fi
      if git cat-file -e "$PIN^{tree}" 2>/dev/null; then echo "  OK   pin tree readable"
      else echo "  FAIL pin tree unreadable - the harness prints: fatal: not a tree object"; bad=1; fi
      for f in $PATHS; do
        if out=$(git ls-tree "$PIN" -- "$f" 2>&1); then
          if [ -n "$out" ]; then echo "  OK   pre-existing at pin: $f"; else echo "  OK   new at pin:          $f"; fi
        else echo "  FAIL inspect $f: $out"; bad=1; fi
      done
      if git status --porcelain >/dev/null 2>&1; then echo "  OK   git accepts the worktree for this uid (safe.directory)"
      else echo "  FAIL git refuses the worktree for this uid: $(git status 2>&1 | head -1)"; bad=1; fi
      exit $bad' || rc=1
  done
  if [ "$rc" = 0 ]; then echo "OK — the harness inspection succeeds for every test.patch path as uids 1000, 4242 and 0."; return 0; fi
  warn "PIN GATE FAILED. On the platform this is a spent batch: 'Failed to inspect base tree ... fatal: not a tree object'."
  warn "Fix the IMAGE: keep the real .git of the clone at the pin (never rm -rf .git / git init / git commit / git checkout"
  warn "in a RUN layer, no .dockerignore line dropping .git), git config --system safe.directory '*', chmod so the"
  warn "solver uid can read .git. Rebuild, re-run pinprobe, then build-run (ask first)."
  return 1
}

# omitscan — THE FALSE-ACCEPTANCE GATE (reference-file coverage). For every production file
# solution.patch touches: fresh worktree at the pin, test.patch applied, solution.patch applied
# WITHOUT that file, then `./test.sh --output_path out.xml new`. A file whose omission leaves the
# suite green is a hole: Test Quality (verifyFairness) names it as a requirement no test checks, and
# Trial QA finds it on the graded runs as a wrong pass ("an implementation can leave <file>
# unchanged and pass"). Host toolchain, workspace root.
cmd_omitscan() {
  local pin="${1:-}" keep=0 a
  for a in "$@"; do [ "$a" = --keep ] && keep=1; done
  [ -n "$pin" ] && [ "$pin" != --keep ] || die "usage: olympus.sh omitscan <pinned-commit> [--keep]   (workspace root; needs ./repo + host toolchain)"
  [ -d repo ] && [ -f deliverables/test.patch ] && [ -f deliverables/solution.patch ] || die "needs ./repo, deliverables/test.patch and deliverables/solution.patch"
  local tp sp files f wt out log total fails bad=0 hole skipped=0 tested=0 noreport=0
  tp="$(pwd)/deliverables/test.patch"; sp="$(pwd)/deliverables/solution.patch"
  files=$(grep '^+++ b/' "$sp" | sed 's|^+++ b/||' | grep -v '^/dev/null$')
  [ -n "$files" ] || die "solution.patch touches no files"
  for f in $files; do
    hole=0
    wt=$(mktemp -d "${TMPDIR:-/tmp}/omitscan.XXXXXX"); rm -rf "$wt"
    git -C repo worktree add -q --detach "$wt" "$pin" 2>/dev/null || die "cannot create a worktree at $pin (is repo/ at the pin?)"
    if ! ( cd "$wt" && git apply "$tp" && git apply --exclude="$f" "$sp" ) >/dev/null 2>&1; then
      printf 'SKIP  %-56s patches do not apply without it (a dependent hunk) - judge it hunk by hunk\n' "$f"
      skipped=$((skipped+1)); git -C repo worktree remove --force "$wt" 2>/dev/null; continue
    fi
    out="$wt/omitscan.xml"; log="$wt/omitscan.log"
    tested=$((tested+1))
    ( cd "$wt" && chmod +x test.sh 2>/dev/null; ./test.sh --output_path "$out" new ) >"$log" 2>&1
    if [ -f "$out" ]; then
      total=$(grep -o '<testcase' "$out" | wc -l | tr -d ' '); fails=$(grep -oE '<(failure|error)' "$out" | wc -l | tr -d ' ')
    else total=0; fails=0; fi
    if [ "$total" = 0 ]; then printf 'ERR   %-56s no report - see %s\n' "$f" "$log"; bad=1; hole=1; noreport=$((noreport+1))
    elif [ "$fails" = 0 ]; then printf 'GREEN %-56s %s/%s pass with this file left unchanged   <- HOLE\n' "$f" "$total" "$total"; bad=1; hole=1
    else printf 'red   %-56s %s of %s fail without it\n' "$f" "$fails" "$total"; fi
    if [ "$hole" = 1 ] && [ "$keep" = 1 ]; then info "kept worktree: $wt"; else git -C repo worktree remove --force "$wt" 2>/dev/null; fi
  done
  git -C repo worktree prune 2>/dev/null
  if [ "$tested" -gt 0 ] && [ "$noreport" = "$tested" ]; then
    warn "OMIT GATE SKIPPED: the harness produced no report for ANY file - it did not run on this host (a container-shaped"
    warn "test.sh: cd /app, absolute toolchain paths). This is NOT a hole verdict. Run the sweep inside the image, or fix"
    warn "the harness, then re-run. The gate is not satisfied until every file prints red."
    return 3
  fi
  if [ "$bad" = 1 ]; then
    warn "OMIT GATE FAILED: a production file the reference changes is reached by no new test. Test Quality (verifyFairness)"
    warn "names exactly this (a requirement no test checks: 'leave <file> unchanged and pass') and Trial QA finds it as a wrong pass. Add a test through the"
    warn "PRODUCTION entry point that reaches the file (the integration surface, not the unit beneath it), anchored in a"
    warn "sentence of the description - or drop the hunk from the reference and its promise from the prose."
    return 1
  fi
  [ "$tested" -gt 0 ] || die "OMIT GATE: no file could be tested (every omission left the patches unappliable). Judge each file hunk by hunk in a worktree; the gate is NOT satisfied."
  if [ "$skipped" -gt 0 ]; then
    warn "OMIT GATE INCOMPLETE: $skipped file(s) skipped (patch depends on them). Every tested file is red, but the skipped ones"
    warn "are unjudged - omit their hunks by hand in a worktree and record file -> failing tests in handoff.md before pushing."
    return 2
  fi
  echo "OK — every production file the reference touches turns the new suite red when omitted."
}

# ---- the FP firewall: replay / trialqa-gate / trialqa-run --------------------------------------
# What it defends against is Trial QA since 2026-11-17 (wrong passes, and unfair fails: failmap).
# 77 wrong-pass verdicts on record before that day (references/fp-panel.md): about three in ten were holes the
# log had already written down, three in ten were fired with no executed passing-patch differential,
# two in ten after a differential whose corpus lacked the axis. These three commands make the order
# mechanical: pull and replay every pass, panel it, close every OPEN row, and only then fire.

_junit_tally() {  # <xml> -> "total<TAB>failed<TAB>name,name,...<TAB>name=first failure message ; ..." ; "0<TAB>0<TAB>-<TAB>-" when unreadable
  # The fourth field is why each test failed (120 chars each): a kill by a build error, a panic in
  # a helper or an unrelated test is not a kill for the right reason, and only the message shows it.
  python3 - "$1" <<'PY'
import sys, re, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    print("0\t0\t-\t-"); sys.exit(0)
total, bad, msgs = 0, [], []
for c in root.iter('testcase'):
    total += 1
    f = c.find('failure')
    if f is None:
        f = c.find('error')
    if f is not None:
        name = c.get('name') or '?'
        bad.append(name)
        m = (f.get('message') or '').strip() or (f.text or '').strip()
        m = re.sub(r'\s+', ' ', m)[:120]
        msgs.append("%s=%s" % (name, m or '?'))
print("%d\t%d\t%s\t%s" % (total, len(bad), ",".join(bad) if bad else "-", " ; ".join(msgs) if msgs else "-"))
PY
}

# _run_timed <secs|""> <cmd...> - the command in its own process group; past the limit the group is
#   killed (TERM, then KILL after 10 s) and the exit code is 124. "" or 0 = no limit. python3 stands
#   in for GNU timeout, which macOS lacks; stdin is /dev/null.
_run_timed() {
  local secs="$1"; shift
  if [ -z "$secs" ] || [ "$secs" = 0 ]; then "$@" </dev/null; return; fi
  python3 - "$secs" "$@" <<'PY'
import os, signal, subprocess, sys
secs = float(sys.argv[1]); cmd = sys.argv[2:]
p = subprocess.Popen(cmd, start_new_session=True, stdin=subprocess.DEVNULL)
try:
    rc = p.wait(timeout=secs)
except subprocess.TimeoutExpired:
    for sig, grace in ((signal.SIGTERM, 10), (signal.SIGKILL, None)):
        try:
            os.killpg(p.pid, sig)
        except OSError:
            pass
        try:
            p.wait(timeout=grace); break
        except subprocess.TimeoutExpired:
            continue
    rc = 124
sys.exit(rc)
PY
}

# _replay_run <pin> <agent.patch|""> <test.patch> <probes|""> <mode> <image|""> <keep> [<xml copy>]
#   -> one line "apply<TAB>total<TAB>failed<TAB>names<TAB>messages<TAB>where". apply is ok | agent-patch
#   | test-patch | probes-patch | no-report (the suite produced no test case: the tree does not build,
#   or the harness did not run - the caller decides which) | timeout (OLYMPUS_RUN_TIMEOUT seconds, default 1785 = the platform's hidden-suite wall clock, 2026-10-12; a kill is a FAIL there too
#   passed; mutscan sets it from the control run, nothing else does). The harness applies the solver's tree
#   first and test.patch on top. An empty agent patch is the pin itself. <probes> is one patch or
#   several joined by ':', applied in that order after test.patch. <xml copy> keeps the junit report
#   after the tree is removed. In --image mode OLYMPUS_DOCKER_OPTS adds run flags (`--cpus 0.5
#   --shm-size 1m` for the starved run) and OLYMPUS_DOCKER_UID replaces 1000:1000 (4242:4242, 0:0).
_replay_run() {
  local pin="$1" ap="$2" tp="$3" pp="$4" mode="$5" image="$6" keep="$7" xcopy="${8:-}" wt xml log res p i=0
  local plist=(); [ -n "$pp" ] && IFS=':' read -r -a plist <<< "$pp"
  if [ -n "$image" ]; then
    local st; st=$(mktemp -d "${TMPDIR:-/tmp}/replay.XXXXXX"); chmod 777 "$st"
    : > "$st/agent.patch"; [ -n "$ap" ] && [ -s "$ap" ] && cp "$ap" "$st/agent.patch"
    cp "$tp" "$st/test.patch"
    for p in ${plist[@]+"${plist[@]}"}; do i=$((i+1)); cp "$p" "$st/probes$i.patch"; done
    local rc_docker=0 lim="${OLYMPUS_RUN_TIMEOUT:-1785}"
    _run_timed "${lim:+$((lim + 60))}" docker run --rm --network none -u "${OLYMPUS_DOCKER_UID:-1000:1000}" ${OLYMPUS_DOCKER_OPTS:-} -e HOME=/tmp -e MODE="$mode" -e RUN_TIMEOUT="$lim" -v "$st":/fp "$image" bash -c '
      cd /app || exit 90
      if [ -s /fp/agent.patch ]; then git apply --whitespace=nowarn /fp/agent.patch 2>/fp/apply.log || { echo agent-patch > /fp/apply; exit 0; }; fi
      git apply --whitespace=nowarn /fp/test.patch 2>>/fp/apply.log || { echo test-patch > /fp/apply; exit 0; }
      for p in /fp/probes*.patch; do [ -f "$p" ] || continue
        git apply --whitespace=nowarn "$p" 2>>/fp/apply.log || { echo probes-patch > /fp/apply; exit 0; }; done
      echo ok > /fp/apply; chmod +x test.sh 2>/dev/null
      if [ -n "${RUN_TIMEOUT:-}" ] && command -v timeout >/dev/null 2>&1; then
        timeout -k 10 "$RUN_TIMEOUT" ./test.sh --output_path /fp/out.xml "$MODE" > /fp/run.log 2>&1 </dev/null; [ "$?" = 124 ] && echo timeout > /fp/apply
      else ./test.sh --output_path /fp/out.xml "$MODE" > /fp/run.log 2>&1 </dev/null; fi; exit 0' >/dev/null 2>&1 </dev/null
    rc_docker=$?; [ "$rc_docker" = 124 ] && echo timeout > "$st/apply"
    res=$(cat "$st/apply" 2>/dev/null || echo no-report); xml="$st/out.xml"; wt="$st"
  else
    wt=$(mktemp -d "${TMPDIR:-/tmp}/replay.XXXXXX"); rm -rf "$wt"
    [ -z "${OLYMPUS_WT_ENV:-}" ] && [ -f fp/env.sh ] && export OLYMPUS_WT_ENV="$(pwd)/fp/env.sh"
    git -C repo worktree add -q --detach "$wt" "$pin" 2>/dev/null || { printf 'no-worktree\t0\t0\t-\t-\t-\n'; return; }
    xml="$wt/replay-$mode.xml"; log="$wt/replay-$mode.log"; res=ok; : > "$log"
    if   [ -n "$ap" ] && [ -s "$ap" ] && ! ( cd "$wt" && git apply --whitespace=nowarn "$ap" ) >>"$log" 2>&1; then res=agent-patch
    elif ! ( cd "$wt" && git apply --whitespace=nowarn "$tp" ) >>"$log" 2>&1; then res=test-patch
    else
      for p in ${plist[@]+"${plist[@]}"}; do
        ( cd "$wt" && git apply --whitespace=nowarn "$p" ) >>"$log" 2>&1 || { res=probes-patch; break; }
      done
      if [ "$res" = ok ]; then
        ( cd "$wt" && _wt_env; chmod +x test.sh 2>/dev/null; _run_timed "${OLYMPUS_RUN_TIMEOUT:-1785}" ./test.sh --output_path "$xml" "$mode" ) >>"$log" 2>&1 </dev/null
        [ "$?" = 124 ] && res=timeout
      fi
    fi
  fi
  local tally="0	0	-	-"
  [ "$res" = ok ] && [ -f "$xml" ] && tally=$(_junit_tally "$xml")
  [ "$res" = ok ] && [ "$(printf '%s' "$tally" | cut -f1)" = 0 ] && res=no-report
  [ -n "$xcopy" ] && { rm -f "$xcopy"; [ "$res" = ok ] && [ -f "$xml" ] && cp "$xml" "$xcopy"; }
  printf '%s\t%s\t%s\n' "$res" "$tally" "$wt"
  if [ "$keep" != 1 ] || [ "$res" = ok ]; then
    if [ -n "$image" ]; then [ "$keep" = 1 ] || rm -rf "$wt"
    else git -C repo worktree remove --force "$wt" 2>/dev/null; fi
  fi
}

# how — the card: for every check, the four commands that run it, with the ID filled in.
cmd_how() {
  local id="${1:-<ID>}" only="${2:-}" o="olympus.sh"
  {
    printf 'CHECK\tPROBE (free)\tTRIGGER\tWAIT (100 s a call; exit 3 = again)\tREAD\n'
    printf 'prechecks\t%s prechecks %s\t%s prechecks-run %s --force\t%s prechecks-wait %s\t%s prechecks %s\n' $o $id $o $id $o $id $o $id
    printf 'scopeGate\t%s scopegate %s\t%s scopegate-run %s --force   (it unlocks the quality checks, the rollouts and submit)\t%s scopegate-wait %s\t%s scopegate %s\n' $o $id $o $id $o $id $o $id
    printf 'imageBuild\t%s build %s\t%s build-run %s --force   (ask the user first)\t%s build-wait %s\t%s build %s\n' $o $id $o $id $o $id $o $id
    local k
    for k in verifyTests verifySolution verifyFlakiness; do
      printf '%s\t%s probe-one %s %s\t%s run-one %s %s   (step 1: 0.5 tokens)\t%s wait %s\t%s findings %s %s\n' $k $o $id $k $o $id $k $o $id $o $id $k
    done
    printf 'descriptionQuality\t%s probe-one %s descriptionQuality\t%s run-one %s descriptionQuality   (step 1, Task Prompt Quality: 4 tokens; after its first PASS add --final, the FINAL sweep only)\t%s wait %s\t%s findings %s descriptionQuality\n' $o $id $o $id $o $id $o $id
    printf 'solutionQuality\t%s probe-one %s solutionQuality\t%s run-one %s solutionQuality   (step 2: opens on a fresh verifySolution PASS; 12 tokens; retry the corrected failed check, or recertify once on final inputs)\t%s wait %s\t%s scores %s ; %s findings %s solutionQuality\n' $o $id $o $id $o $id $o $id $o $id
    printf 'rewardHacking\t%s probe-one %s rewardHacking\t%s run-one %s rewardHacking   (step 2: opens on a fresh verifySolution PASS; 2 tokens)\t%s wait %s\t%s findings %s rewardHacking\n' $o $id $o $id $o $id $o $id
    printf 'verifyFairness\t%s probe-one %s verifyFairness\t%s run-one %s verifyFairness   (step 3, Test Quality: opens on a fresh solutionQuality PASS; 12 tokens)\t%s wait %s\t%s fairness %s\n' $o $id $o $id $o $id $o $id
    printf 'rollouts\t%s gate %s ; %s pregate %s\t%s rollouts-run %s   (the probe: 1 Orion; run again for Orion to 4; with no Orion solve, one Vega at a time until it solves)\t%s rollouts-wait %s\t%s rollouts %s\n' $o $id $o $id $o $id $o $id $o $id
    printf 'reEval\t%s reeval %s\t%s reeval-run %s   (offered when only test.patch / solution.patch changed; 30 %% of the fresh price)\t%s reeval-wait %s\t%s rollouts %s\n' $o $id $o $id $o $id $o $id
    printf 'trialQa\t%s trialqa %s ; %s failmap %s ; %s trialqa-gate %s\t%s trialqa-run %s   (every row passing and trialqa-gate GO; 30 tokens for up to 8 graded runs + 5 a run beyond)\t%s trialqa-wait %s\t%s trialqa-verdict %s\n' $o $id $o $id $o $id $o $id $o $id $o $id
    printf 'submit\t%s readiness %s   (canSubmit)\t%s submit %s   (Trial QA PASSED, canSubmit true, nothing in flight: accepted and paid)\t-\t%s gate %s   (DONE)\n' $o $id $o $id $o $id
  } | { if [ -n "$only" ]; then awk -F'\t' -v k="$only" 'NR == 1 || tolower($1) == tolower(k)'; else cat; fi; } \
    | awk -F'\t' '{ if (NR == 1) next; printf "%s\n    probe    %s\n    trigger  %s\n    wait     %s\n    read     %s\n", $1, $2, $3, $4, $5 }'
  echo
  info "One key per trigger. probe first: RUN = fire it; WAIT = it is running, wait; PUSH/DONE = its verdict is current, do not fire; LOCKED = its prerequisite is not a fresh PASS, never fired."
  info "Local and free, no trigger: replay | replay-local | mutscan | mutadd | repeat | probe-run | sentences | gridcheck | ledger-sync | pregate | closest | failmap | trialqa-gate | fpreport."
  info "Lost? olympus.sh tick $id prints the state and the one next command."
}

# tick — the compass. Free reads only. Prints where the problem stands and the ONE next
# command. Every wait ends by pointing here; a session that does not know what follows runs this.
# The order of the branches IS the course: DONE; whatever is in flight (prechecks, the Scope Gate,
# the image, quality checks, rollouts, Trial QA) is waited for; then intake / prechecks-run ->
# scopegate-run -> build-run -> the first RUN row of `next` (step order) -> a FIX row -> the FINAL
# sweep -> gate -> pregate -> reeval-run or rollouts-run -> the plan's hold route (2emh / 2ctx /
# closest) -> failmap + trialqa-gate -> trialqa-run -> trialqa-verdict -> submit.
cmd_tick() {
  need_id "${1:-}"
  _upstream_notice
  local id="$1" f rf="/tmp/olympus-runs-$1.json" pj j keys act pre sg img pcs sgin pstatus rstate pstate pbatches ptokens pwhy pkind tqj tq tqcost cansubmit rows step next focus pinned
  f=$(snap "$id") || return 1
  { _cli runs view "$id" --json > "$rf" 2>/dev/null && jq -e 'type=="object" and has("runs") and has("criteria")' "$rf" >/dev/null 2>&1; } || die "the runs could not be read - nothing is fired, and nothing is judged, on a board that was not read. olympus.sh auth (is the shipd CLI signed in? on the browser fallback: is the session up?), then run this again."
  pj=$(_cli problems view "$id" --json 2>/dev/null) || pj='{}'
  pstatus=$(printf '%s' "$pj" | jq -r '.status // "-"' 2>/dev/null || echo -); rstate=$(printf '%s' "$pj" | jq -r '.latestVersion.reviewState // "-"' 2>/dev/null || echo -)
  keys=$(jq -r '[(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select(.value.status=="pending" or .value.status=="queued" or .value.status=="running") | .key] | join(" ")' "$f" 2>/dev/null)
  # in flight = EVERY unscratched run (own, hinted, the platform's): a batch beside a live one reads stale
  act=$(jq '[(.runs // [])[] | select((.scratched // false)|not) | select(.status=="pending" or .status=="running" or .status=="queued")] | length' "$rf" 2>/dev/null || echo 0)
  # the pools = the server's pools (criteria.mjs): what the bar, Trial QA and the stop rule read
  j=$(_bar "$rf")
  IFS='|' read -r pstate pbatches ptokens pwhy pkind <<< "$(_plan_fields "$j")"
  tqj=$(_tq_record "$id" "$rf")
  tq=$(printf '%s' "$tqj" | jq -r '.state // "not_run"' 2>/dev/null || echo not_run)
  tqcost=$(printf '%s' "$tqj" | jq -r '.tokenCost // "?"' 2>/dev/null || echo "?")
  pre=$(ready_row "$f" prechecks); sg=$(ready_row "$f" scopeGate); img=$(image_state "$id" "$f")
  pcs=$(_prechecks_state "$f"); sgin=$(jq -r '(.checks.scopeGateState // .scopeGateState).inFlight // false' "$f" 2>/dev/null)
  cansubmit=$(jq -r '(.checks.readiness // .readiness).canSubmit // false' "$f" 2>/dev/null)
  focus=$(_active_fail_target "$f"); pinned=$(_handoff_target)
  rows=$(_plan_rows "$f" 0 | sed "s/<ID>/$id/g")
  # Prioritize actionable checks. A stale pass may need final certification to unlock another step.
  step=$(printf '%s\n' "$rows" | awk -F'\t' '$2 ~ /^[123]$/ && ($1=="RUN" || $1=="FIX" || $1=="WAIT") { print $2; exit }')
  [ -n "$step" ] || step=$(printf '%s\n' "$rows" | awk -F'\t' '$2 ~ /^[123]$/ && $1 == "HOLD" { print "FINAL"; exit }')
  [ -n "$step" ] || step=$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "LOCKED" {print $2; exit}')
  echo "STATE: prechecks=$pre scopeGate=$sg image=$img checks-in-flight=[${keys}] step=${step:-green} active-target=${focus:-none} pools: $(_pool_line "$j") in-flight(all)=$act plan=$pstate${pbatches:+ ($pbatches, $ptokens tokens)} trialqa=$tq canSubmit=$cansubmit problem=$pstatus/$rstate"
  local run1s run1k nrun fix1k fix1w open
  run1s=$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "RUN" && $2 ~ /^[123]$/ { print $2; exit }')
  run1k=$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "RUN" && $2 ~ /^[123]$/ { print $3; exit }')
  fix1k=$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "FIX" { print $3; exit }')
  fix1w=$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "FIX" { print $4; exit }')
  local sv svk; sv=$(_submit_verify "$pj" "$id"); svk=$(_sv_kind "$sv")
  if _is_done "$pstatus" "$rstate"; then
    next="DONE (problem status=$pstatus state=$rstate): nothing to fire, push nothing. Write the run summary; the platform's own reeval-* runs after acceptance are read, never answered."
  elif [ "$svk" = verifying ]; then next="olympus.sh gate $id in a few minutes      (the platform is verifying the submission - step $(_sv_field "$sv" 2), $(_sv_field "$sv" 4) min so far: push nothing, fire nothing, do not submit again; it submits by itself when the verification passes)"
  elif [ "$svk" = failed ] || [ "$svk" = errored ] || [ "$svk" = unknown ]; then next="olympus.sh gate $id      (the platform's verification of the submission reads '${sv%%|*}': it is NOT submitted - the gate says why and what is the user's to decide)"
  elif [ "$pcs" = running ]; then next="olympus.sh prechecks-wait $id"
  elif [ "$sgin" = true ]; then next="olympus.sh scopegate-wait $id"
  elif [ "$img" = WAIT ]; then next="olympus.sh build-wait $id"
  elif [ -n "$keys" ]; then next="olympus.sh wait $id"
  elif [ "${act:-0}" -gt 0 ]; then next="olympus.sh rollouts-wait $id      (meanwhile, local: replay, probes, the ledger)"
  elif [ "$tq" = running ] || [ "$tq" = pending ] || [ "$tq" = requested ]; then next="olympus.sh trialqa-wait $id"
  elif [ "$pre" != pass ] && [ "$pre" != warn ] && ! { [ "$pcs" = ok ] && sg_unlocked "$f" && [ -n "$focus" ]; }; then
    case "$pcs" in
      none) next="olympus.sh intake $id      (prechecks have never run on this problem: read the three, then olympus.sh prechecks-run $id --force - it spends tokens)" ;;
      fail) next="olympus.sh prechecks $id      (a precheck stage fails: fix it locally, olympus.sh push $id, then olympus.sh prechecks-run $id --force)" ;;
      *)    next="olympus.sh prechecks-run $id --force      (prechecks read '$pre' - $(ready_detail "$f" prechecks): a re-run, it spends tokens; then the checks - the Scope Gate is recaptured once they are green, or first when it has never passed)" ;;
    esac
  elif ! sg_unlocked "$f"; then
    if [ "$sg" = fail ] && [ "$(jq -r '(.checks.scopeGateState // .scopeGateState) | if type == "object" and .fresh == true and (.latestVerdict // "pass") != "pass" then "yes" else "no" end' "$f" 2>/dev/null)" = yes ]; then
      next="olympus.sh scopegate $id      (the Scope Gate did not pass on these bytes: read its findings, fix, olympus.sh push $id, prechecks-run, then scopegate-run)"
    else next="olympus.sh scopegate-run $id --force      (the Scope Gate reads '$sg' - $(ready_detail "$f" scopeGate): it unlocks the quality checks, the rollouts and submit; it spends tokens)"; fi
  elif ! image_open "$f"; then
    case "$img" in
      FAILED|BLOCKED) next="olympus.sh build $id      (the image reads $img: read the job, fix the Dockerfile, push it on the user's word, then olympus.sh build-run $id --force)" ;;
      *)              if [ -n "$(harbor_note "$f")" ]; then next="olympus.sh build $id      ($(harbor_note "$f") Read the build first; a Dockerfile fix is pushed on the user's word, then olympus.sh build-run $id --force)"
                      else next="olympus.sh build-run $id --force      (the image reads $img: it is built before any quality check or rollout; ask the user first)"; fi ;;
    esac
  elif [ -n "$run1k" ]; then
    nrun=$(printf '%s\n' "$rows" | awk -F'\t' -v s="$run1s" '$1 == "RUN" && $2 == s' | wc -l | tr -d ' ')
    if [ -z "$focus" ] && [ "${nrun:-1}" -gt 1 ]; then next="olympus.sh run-phase $id $run1s      (step $run1s: $nrun rows read RUN - fired together, one key each; then olympus.sh wait $id)"
    else next="olympus.sh run-one $id $run1k      (step $run1s: the one row that reads RUN; then olympus.sh wait $id)"; fi
  elif [ -n "$fix1k" ]; then next="olympus.sh findings $id $fix1k      (FIX: $fix1w)"
  elif [ "$step" = FINAL ]; then next="olympus.sh run-phase $id 4      (once the edits are frozen, certify the next required stale check)"
  elif [ -n "$step" ]; then next="olympus.sh next $id      (step $step is not green and no row reads RUN or FIX: read the plan)"
  else
    open=$(_prerollout "$id" "$f")
    if [ -n "$open" ] && ! sg_fresh "$f"; then next="olympus.sh scopegate-run $id --force      (the recapture, once, after the last edit: the checks are green and the Scope Gate reads '$sg' - $(ready_detail "$f" scopeGate); the rollout gate and submit want it fresh; it spends tokens)"
    elif [ -n "$open" ] && [ "$img" != BUILT ]; then next="olympus.sh build $id      (the image reads $img$(d=$(harbor_note "$f"); [ -n "$d" ] && printf ': %s' "$d"): the rollouts want it built and current - read it first; a rebuild is olympus.sh build-run $id --force, a Dockerfile fix is pushed on the user's word)"
    elif [ -n "$open" ]; then next="olympus.sh readiness $id      (the seven keys read green here and the platform's rows do not yet: $open)"
    else
      case "$pstate" in
        FIRST)        next="olympus.sh gate $id      (the rows are green: GO -> olympus.sh pregate $id, then olympus.sh rollouts-run $id - the probe, $pbatches, $ptokens tokens - or olympus.sh reeval-run $id when the gate names the re-eval offer; the user fires either: report the mix and the price, then wait)" ;;
        ORION|COHORT) next="olympus.sh rollouts-run $id      ($pstate: $pbatches on the same bytes, $ptokens tokens; the user fires it: report the mix and the price, then wait; push nothing; it runs the gate and the pregate itself)" ;;
        WAIT)         next="olympus.sh rollouts-wait $id      (meanwhile, local: replay, probes, the ledger)" ;;
        MEASURING)    next="olympus.sh tick $id in a few minutes      ($pwhy)" ;;
        TOO_EASY_NOVA|TOO_EASY_ORION)
                      next="2emh (SKILL.md 'too easy'): $pwhy -> deepen in place, push, the staled checks in step order, olympus.sh gate $id (a fresh probe); or olympus.sh rollouts-run $id --more --only <codename> --count N = one dilution round on the user's word" ;;
        TOO_EASY_VEGA) next="olympus.sh criteria $id      (TOO_EASY_VEGA is a retired state: Vega has no cap, any number of Vega passes is fine, and nothing is deepened for Vega)" ;;
        CONTEXT_SHORT) next="2ctx (SKILL.md 'context short'${pkind:+, $pkind}): $pwhy -> a longer horizon (a cross-cutting change, forced exploration, long test cycles), push, the staled checks in step order, olympus.sh gate $id (a fresh probe)$( [ "$pkind" = solve ] || echo "; or, on the user's word, more Orion for a solve at 256K or more: olympus.sh rollouts-run $id --more$( [ "$pkind" = run ] && echo " --only orion --count N" )" )" ;;
        TOO_HARD)     next="olympus.sh closest $id      (review baseline/new JUnit against the contract; repair only unfair, redundant or out-of-scope assertions, or clarify real ambiguity. Run twobytwo and replay $id <PIN> --all --base on the unchanged cohort; check the re-eval offer before fresh runs)" ;;
        FULL)
          case "$tq" in
            passed) if [ "$cansubmit" = true ]; then next="olympus.sh submit $id      (Trial QA PASSED and canSubmit is true: accepted and paid at submit; nothing fires after)"
                    else next="olympus.sh readiness $id      (Trial QA PASSED but canSubmit is not true: the row that still blocks submit is there)"; fi ;;
            passed_with_warnings) next="olympus.sh trialqa-run $id      (ONE_MORE_RUN: Trial QA needs one more run before submit - no charge, it keeps every review it has and reviews only what is left; the user fires it)" ;;
            failed) next="olympus.sh trialqa-verdict $id      (FAILED: the report - wrong passes, unfair fails, blocking findings - and the fix route)" ;;
            *)      next="olympus.sh failmap $id ; olympus.sh trialqa-gate $id      (every agent row passes, no batch: the local review first - replay + probe-run on every solve, failmap on every fail; GO -> olympus.sh trialqa-run $id, $tqcost tokens; the user fires it: report it and the price, then wait)" ;;
          esac ;;
        *)            next="olympus.sh criteria $id      ($pstate: $pwhy)" ;;
      esac
    fi
  fi
  if [ -n "$focus" ] && [ "$pinned" != "$focus" ]; then
    echo "FOCUS: record 'ACTIVE_FAILING_TARGET: $focus' at the top of handoff.md before editing; a stale failure is not cleared."
  elif [ -z "$focus" ] && [ -n "$pinned" ] && [ "$pinned" != none ]; then
    echo "FOCUS: $pinned is now a fresh PASS; change the marker to 'ACTIVE_FAILING_TARGET: none'."
  fi
  echo "NEXT: $next"
}

# nearmiss — INFORMATION, never a hold (the 2026-10-11 hold was withdrawn on 2026-10-22: the
#   platform's rows are the only requirements). SINCE 2026-11-21 NOVA IS NOT JUDGED: this table is
#   information only and nothing rides on it. (Before that revision one Nova solve failed novaUnsolved
#   for good, so a Nova run within NEAR_MISS hidden tests of a solve - OLYMPUS_NEAR_MISS, default 1 -
#   was a warning for that row.) The run record carries only the pass/fail boolean; the per-test count is in the
#   run's `testLog` artifact ("new_tests_passed=False (49/54)" plus the failing-test lines), fetched
#   once per run and kept in fp/nearmiss.tsv (run passed total missed names). `closest` and
#   `failmap` read the same cache for every codename. Reads only; spends nothing.
#   OLYMPUS_RUNS_FILE=<json> reads a saved runs.json instead of the CLI and fetches nothing
#   (tests, offline): the cache is read as it stands.
_runs_load() {  # <ID> <out.json> - the runs view: the CLI, or a saved runs.json (OLYMPUS_RUNS_FILE)
  if [ -n "${OLYMPUS_RUNS_FILE:-}" ]; then [ "$OLYMPUS_RUNS_FILE" -ef "$2" ] || cp "$OLYMPUS_RUNS_FILE" "$2" 2>/dev/null || die "OLYMPUS_RUNS_FILE: cannot read $OLYMPUS_RUNS_FILE"
  else _cli runs view "$1" --json > "$2" 2>/dev/null || die "runs view failed"; fi
}
_nearmiss_file() {  # [<ID>] - fp/nearmiss.tsv in this problem's workspace; outside one (_ws_not_here) a cache in /tmp, so a read makes no fp/ there
  local id="${1:-${_ID:-}}"
  if [ -n "$(_ws_not_here "$id")" ]; then echo "/tmp/olympus-nearmiss-${id:-none}.tsv"; else echo "${OLYMPUS_WS:-.}/fp/nearmiss.tsv"; fi
}
_nearmiss_live() {  # <runs.json> [all] -> ids of live, unhinted runs that finished without a pass: Nova's, or with `all` every codename's
  jq -r --arg all "${2:-}" '(.runs // [])[] | select((.stale // false)|not) | select((.scratched // false)|not) | select((.hinted // false)|not)
         | select(if $all == "all" then ((.taskAgentCodename // "") | IN("Nova", "Orion", "Vega")) else (.taskAgentCodename // "") == "Nova" end)
         | select(.status == "completed" and .verdict != null and .fault != "pass" and .fault != "infra" and .fault != "cancelled") | .id' "$1" 2>/dev/null
}
cmd__nearone() {  # <ID> <RUN> <OUT> - one testLog fetch -> one row (run passed total missed names)
  local id="$1" run="$2" out="$3" log
  log=$(_cli runs artifact "$id" "$run" --key testLog 2>/dev/null) || log=""
  printf '%s' "$log" | python3 -c '
import sys, re
log = sys.stdin.read(); run = sys.argv[1]
m = re.search(r"new_tests_passed=(True|False) \((\d+)/(\d+)\)", log)
if m:
    p, t = int(m.group(2)), int(m.group(3))
else:
    m2 = re.search(r"(\d+) failed, (\d+) passed", log)
    # never the platform'"'"'s "N tests, P passed, F failed" line: it totals the base and new suites together
    p, t = (int(m2.group(2)), int(m2.group(1)) + int(m2.group(2))) if m2 else (-1, -1)
# a control that must fail (Apicurio #9932: control...MustFail) proves that failures are reported; test.sh drops it
control = lambda x: re.search(r"(?:::|\.)control\w*MustFail$", x) is not None
if t < 0 and "--- New Test Output ---" in log:
    # Maven alone: the last total of the new suite, less the controls
    new = log.rsplit("--- New Test Output ---", 1)[1]
    runs = re.findall(r"^\[(?:ERROR|WARNING|INFO)\] Tests run: (\d+), Failures: (\d+), Errors: (\d+), Skipped: \d+$", new, re.M)
    if runs:
        n, f, e = map(int, runs[-1])
        p, t = n - f - e, n - len(set(re.findall(r"^\[ERROR\] \S+\.(control\w*MustFail) -- ", new, re.M)))
pats = [r"^(?:FAILED|ERROR) +(\S+::.+?)(?: - .*)?$",                # pytest (the whole node id: file::class::test[param]; a setup ERROR fails it too)
        r"^\s*--- FAIL: (\S+)",                                     # go test -v
        r"^\s*FAIL \[[^\]]*\] \(\s*\d+/\d+\) \S+ (\S+)",     # cargo nextest
        r"^\s*test (\S+) \.\.\. FAILED",                           # cargo test
        r"^\(fail\) (.+?)(?: \[[\d.]+ ?m?s\])?$",                 # bun test
        r"^\s*[✕×] (.+)$",                                          # jest / vitest
        r"^\[ERROR\] (\S+) -- Time elapsed: .*<<< (?:FAILURE|ERROR)!"]   # maven surefire 3 (pkg.Class.method)
full, seen = [], set()
for pat in pats:
    for x in re.findall(pat, log, re.M):
        x = re.sub(r"\s+\(?\d+(?:\.\d+)? ?m?s\)?$", "", x.strip())    # jest / vitest print the duration after the name
        if pat.startswith("^\\[ERROR\\]") and "::" not in x:
            head = re.split(r"[(\[]", x, maxsplit=1)[0]                       # surefire pkg.Class.method[(params)] -> pkg.Class::method
            if "." not in head:
                continue
            cls, meth = head.rsplit(".", 1)
            if meth[:1].isupper():                                         # a class-level line (@BeforeAll, startup): no test name
                continue
            x = cls + "::" + meth + x[len(head):]
        if x and x not in seen: seen.add(x); full.append(x)
# a failing go subtest also fails its parent: the parent line is not another test
full = [x for x in full if not any(y.startswith(x + "/") for y in full)]
# test.sh prints Class::method where surefire prints pkg.Class::method: one test, not two
full = [x for x in full if not control(x) and not any(y.endswith("." + x) for y in full)]
clean = lambda x: x.replace(",", ";").replace("\t", " ")
# column 5: the names the grid and the reader see (the last :: segment; two tests that share it keep their whole
# ids). column 6: the whole ids, which never depend on what else failed in the same run - `closest` compares these.
short = [x.rsplit("::", 1)[-1] for x in full]
names = [clean(x if short.count(sh) > 1 else sh)[:160] for x, sh in zip(full, short)][:200]
ids = [clean(x)[:300] for x in full][:200]
missed = (t - p) if t >= 0 else -1
print("%s\t%s\t%s\t%s\t%s\t%s" % (run, p, t, missed, ",".join(names) if names else "-", ",".join(ids) if ids else "-"))
' "$run" > "$out.tmp" 2>/dev/null && mv "$out.tmp" "$out"
}
_nearmiss_scan() {  # <ID> <runs.json> [fresh] [all] - fill fp/nearmiss.tsv for every live non-pass run not yet in it (Nova's; `all` = every codename's: closest, failmap)
  local id="$1" rf="$2" fresh="${3:-0}" which="${4:-}" file tmp run self why
  why=$(_ws_not_here "$id"); [ -z "$why" ] || warn "the testLog cache is kept in $(_nearmiss_file "$id"), not fp/nearmiss.tsv: $why. Set OLYMPUS_WS to the problem's workspace (or run from it) to keep it there."
  file=$(_nearmiss_file "$id"); mkdir -p "$(dirname "$file")" 2>/dev/null || return 0
  [ -f "$file" ] || : > "$file"
  [ -n "${OLYMPUS_RUNS_FILE:-}" ] && return 0     # a saved runs.json: offline - nothing is fetched, the cache is read as it stands
  [ "$fresh" = 1 ] && : > "$file"
  # a row whose total is -1 is a testLog that could not be fetched or read, and a row without its sixth column
  # (the whole test ids) was written before 2026-11-21: both are asked for again
  awk -F'\t' '$3 != "-1" && NF >= 6' "$file" > "$file.keep" 2>/dev/null && mv "$file.keep" "$file"
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/nearmiss.XXXXXX"); : > "$tmp/q"
  while read -r run; do
    [ -n "$run" ] || continue
    grep -q "^$run"$'\t' "$file" || printf '%s %s %s\n' "$id" "$run" "$tmp/$run.row" >> "$tmp/q"
  done < <(_nearmiss_live "$rf" "$which")
  if [ -s "$tmp/q" ]; then
    self="${BASH_SOURCE[0]}"
    xargs -P 4 -n 3 bash "$self" _nearone < "$tmp/q"
    cat "$tmp"/*.row >> "$file" 2>/dev/null || true
  fi
  rm -rf "$tmp"
}
_nearmiss_summary() {  # <runs.json> -> "k|closest|total|list": k runs within NEAR_MISS of a pass among the live set
  local rf="$1" file live; file=$(_nearmiss_file)
  [ -s "$file" ] || { echo "0|-|-|"; return 0; }
  live=$(mktemp "${TMPDIR:-/tmp}/nearlive.XXXXXX"); _nearmiss_live "$rf" | sort -u > "$live"
  awk -F'\t' -v near="$NEAR_MISS" '
    NR == FNR { live[$1] = 1; next }
    ($1 in live) && $4 >= 0 {
      if (c == "" || $4 < c) { c = $4; t = $3 }
      if ($4 <= near) { k++; if (nl < 3) { l = l (l == "" ? "" : "; ") substr($1, 1, 12) " " $2 "/" $3 ($5 == "-" ? "" : " [" $5 "]"); nl++ } }
    }
    END { printf "%d|%s|%s|%s\n", k, (c == "" ? "-" : c), (t == "" ? "-" : t), l }' "$live" "$file"
  rm -f "$live"
}
cmd_nearmiss() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local fresh=0 a rf="/tmp/olympus-runs-$id.json" k c t l file
  for a in "$@"; do [ "$a" = --fresh ] && fresh=1; done
  _runs_load "$id" "$rf"
  _nearmiss_scan "$id" "$rf" "$fresh"
  file=$(_nearmiss_file)
  echo "live unhinted Nova runs that did not solve it (closest first; cache $file; --fresh refetches):"
  printf '  %-14s %7s %6s  %s\n' RUN PASSED TOTAL "MISSED  failing tests"
  _nearmiss_live "$rf" | sort -u | while read -r run; do
    grep -m1 "^$run"$'\t' "$file" 2>/dev/null || printf '%s\t?\t?\t-1\t-\n' "$run"
  done | sort -t "$(printf '\t')" -k4,4n | awk -F'\t' '{ printf "  %-14s %7s %6s  %6s  %s\n", substr($1,1,12), $2, $3, ($4 < 0 ? "?" : $4), $5 }'
  IFS='|' read -r k c t l <<< "$(_nearmiss_summary "$rf")"
  local srv; srv=$(_bar "$rf" | jq -r '.pools.nova.working // 0' 2>/dev/null); [ -n "$srv" ] || srv=0
  [ "${srv:-0}" -gt 0 ] || info "the server's Nova pool reads 0 working on the current line-up (Nova is optional and not judged since 2026-11-21) - informational"
  if [ "${k:-0}" -gt 0 ]; then
    echo "NEAR MISS: $k Nova run(s) within $NEAR_MISS test(s) of a solve: $l"
    echo "  -> information only: Nova is not judged since 2026-11-21 (no row reads its runs), so a Nova near-miss holds nothing. Trial QA still reviews every graded run, Nova's included."
    return 1
  fi
  echo "NEAR MISS: none (closest Nova miss: $c of $t hidden tests; threshold OLYMPUS_NEAR_MISS=$NEAR_MISS)"
}

# closest — THE ZERO-PASS ORDER (2026-10-22, the user's rule), on the closest run of EITHER judged
#   model since the rows of 2026-11-21. At TOO_HARD (Orion at 4 or more and Vega at 4 runs with no
#   solve), use the ranking and hypothetical cut to locate relevant evidence. Audit each failure
#   against the public contract and both official suites, then replay all unchanged graded
#   candidates and controls on an independently justified repair.
#   WHICH RUN: "Solved at least once" is satisfied by a solve on Orion OR Vega. A Vega solve carries no
#   cap and no length bar, so any Vega run can be the pick. An Orion solve counts toward the 25 % cap
#   and must read 256K or more (every solving Orion run is judged, and a short one is permanent on a
#   version), so an Orion run is a pick only when it is LONG. At equal closeness the Vega run is taken.
#   This command does the reading: every live, unhinted, working Orion and Vega run that did not solve
#   it, its testLog fetched once (fp/nearmiss.tsv), ranked by hidden tests missed, then tests passed,
#   then verdict (FAIL_MISSED_REQUIREMENT before FAIL_TEST_MISMATCH), each with its sequence length
#   and PICKABLE / SHORT. For the pick it prints the cut list, checks every other live run against the
#   cut (a run is lifted when every test it failed is in the cut list) and prints PREDICTED AFTER THE
#   CUT with a WARNING for each row the cut would fail (Orion over 25 %; a lifted or solving Orion run
#   under 256K; with no Orion solve, an Orion run under 256K); saves test.patch under fp/precut/;
#   prints the recipe. A run that cannot be lifted by a cut is never a candidate (a cheat, a run that
#   missed no hidden test, a run whose base suite is broken); a prediction that would fail a row, or
#   that cannot be made (an unmeasured Orion run, runs the server does not count), prints NO recipe,
#   and the next pickable run is tried before giving up. Reads only; spends nothing. Exit 0 a pick
#   whose prediction holds the bar, 1 a pick whose prediction does not hold or cannot be made (no
#   recipe), 2 nothing pickable (only SHORT Orion runs: 2ctx before 2hld; or unmeasured ones: wait),
#   3 nothing to rank. OLYMPUS_RUNS_FILE=<json> reads a saved runs.json
#   instead of the CLI and fetches nothing (tests, offline).
cmd_closest() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local fresh=0 anyway=0 a rf="/tmp/olympus-runs-$id.json" tmpo rc run sha pre
  for a in "$@"; do case "$a" in --fresh) fresh=1 ;; --anyway) anyway=1 ;; *) die "closest: unknown option '$a' (options: --fresh, --anyway)" ;; esac; done
  command -v python3 >/dev/null 2>&1 || die "python3 not found"
  _runs_load "$id" "$rf"
  # A cut is the move only where nobody has solved it and the board can carry a plan: TOO_HARD, or an Orion run
  # short of 256K with no Orion solve (one long Orion solve satisfies that row). Anywhere else it would stale
  # every run for nothing - a batch, a wait or a repair is what is due.
  local pstate pbatches ptokens pwhy pkind
  IFS='|' read -r pstate pbatches ptokens pwhy pkind <<< "$(_pool_state "$rf")"
  case "$pstate:$pkind" in
    TOO_HARD:*|CONTEXT_SHORT:run) ;;
    *) if [ "$anyway" = 1 ]; then warn "closest --anyway: the plan reads $pstate${pkind:+ ($pkind)}, where a cut is not the move - the ranking below is information only, and no recipe is printed."
       else
         echo "CLOSEST: not the move on this board - the plan reads $pstate${pkind:+ ($pkind)}: $pwhy"
         echo "  The zero-pass cut is for TOO_HARD (Orion at $MIN_RUNS or more and Vega at $MIN_RUNS runs with no solve), and for an Orion run short of 256K with no Orion solve (CONTEXT_SHORT, run). olympus.sh tick $id names the one next command; closest --anyway prints the ranking for information, with no recipe."
         return 3
       fi ;;
  esac
  _nearmiss_scan "$id" "$rf" "$fresh" all
  tmpo=$(mktemp "${TMPDIR:-/tmp}/closest.XXXXXX") || die "closest: cannot create a temporary file"
  python3 - "$rf" "$(_nearmiss_file)" "$ORION_MIN_PASS_SEQ" "$MAX_PCT" "$anyway" > "$tmpo" <<'PY'
import json, sys
runs_path, cache_path, bar, cap = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
info_only = len(sys.argv) > 5 and sys.argv[5] == "1"
try:
    view = json.load(open(runs_path))
except Exception as e:
    print("CLOSEST: the runs file could not be read: %s" % e); sys.exit(3)
if not isinstance(view, (dict, list)):
    print("CLOSEST: the runs file is not a runs view (an object with runs and criteria)."); sys.exit(3)
runs = (view.get("runs") or []) if isinstance(view, dict) else view
if not isinstance(runs, list):
    print("CLOSEST: the runs file carries no list of runs."); sys.exit(3)
runs = [r for r in runs if isinstance(r, dict)]
cache = {}
try:
    for ln in open(cache_path, encoding="utf-8", errors="replace"):
        p = ln.rstrip("\n").split("\t")
        if len(p) >= 5 and p[0]: cache[p[0]] = p
except OSError:
    pass
def live(r): return not r.get("stale") and not r.get("scratched") and not r.get("hinted")
def working(r): return r.get("status") == "completed" and r.get("verdict") and r.get("fault") not in ("infra", "cancelled")
def cn(r): return r.get("taskAgentCodename") or "-"
def out_of(r): return r.get("output") if isinstance(r.get("output"), dict) else {}
def seq(r):
    v = r.get("sequenceLength", out_of(r).get("sequenceLength"))
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) and v > 0 else None
def fmt(v): return "?" if v is None else ("%.2fM" % (v / 1e6) if v >= 1e6 else "%dK" % int(v // 1e3))   # rounded DOWN: 255,999 is 255K, never "256K"
def rid(r): return str(r.get("id"))
def when(r):
    for k in ("createdAt", "_creationTime", "startedAt", "completedAt"):
        v = r.get(k)
        if isinstance(v, (int, float)) and not isinstance(v, bool): return v
    return 0
def read(r):
    c = cache.get(rid(r))
    if not c: return None
    try: passed, total, missed = int(c[1]), int(c[2]), int(c[3])
    except ValueError: return None
    if missed < 0: return None
    names = [] if c[4] in ("-", "") else [x for x in c[4].split(",") if x]
    # the whole ids (column 6) are what is compared; a row written before that column falls back to its names
    ids = ([] if c[5] in ("-", "") else [x for x in c[5].split(",") if x]) if len(c) > 5 else list(names)
    return dict(passed=passed, total=total, missed=missed, names=names, ids=ids, whole=(missed > 0 and len(ids) == missed))
JUDGED = ("Orion", "Vega")
pool_all = [r for r in runs if live(r) and working(r) and cn(r) in ("Nova", "Orion", "Vega")]
# The server's pools know which runs count under the current agent line-up; the runs file also holds live runs
# of older line-ups. Which ones those are is not in the file, so when the counts differ there are two readings:
# every live run (the recount), and the N newest of each model (N = what the server counts). A cut is recommended
# only when it holds under both.
crit = view.get("criteria") if isinstance(view, dict) and isinstance(view.get("criteria"), dict) else {}
sp = crit.get("olympusV2Pools") if isinstance(crit.get("olympusV2Pools"), dict) else {}
def srv_w(k):
    p = sp.get(k.lower())
    if not isinstance(p, dict) and isinstance(sp.get("strong"), list):
        p = next((x for x in sp["strong"] if isinstance(x, dict) and x.get("codename") == k), None)
    if not isinstance(p, dict): return None
    w = p.get("working")
    return int(w) if isinstance(w, (int, float)) and not isinstance(w, bool) else None
local_w = dict((k, len([r for r in pool_all if cn(r) == k])) for k in JUDGED)
server_w = dict((k, srv_w(k)) for k in JUDGED)
have_server = all(server_w[k] is not None for k in JUDGED)
older = dict((k, local_w[k] - server_w[k]) for k in JUDGED) if have_server else {}
drift_more = [k for k in JUDGED if older.get(k, 0) > 0]      # the file holds runs the server does not count
drift_less = [k for k in JUDGED if older.get(k, 0) < 0]      # the server counts runs the file does not hold: a stale file
def newest(k):
    rs = sorted([r for r in pool_all if cn(r) == k], key=when, reverse=True)
    return rs[:server_w[k]] if (have_server and k in drift_more) else rs
pool_new = [r for k in JUDGED for r in newest(k)] + [r for r in pool_all if cn(r) == "Nova"]
readings = [("every live run in the file", pool_all)]
if drift_more: readings = [("the %s the server counts on the current line-up (taken to be the newest)" % " and ".join("%d newest %s" % (server_w[k], k) for k in drift_more), pool_new), ("every live run in the file, older line-ups included", pool_all)]
base_pool = readings[0][1]      # candidates come from the runs the server is taken to count

def liftable(r, i):
    # what a cut of failed hidden tests can turn into a solve: a real attempt whose only failures are hidden tests
    return r.get("fault") != "cheat" and "CHEAT" not in str(r.get("verdict") or "").upper() and out_of(r).get("baselinePassed") is not False and i["missed"] > 0
def pickable(r):
    # a Vega solve has no cap and no length bar; an Orion solve must read the bar or more
    return cn(r) == "Vega" or (seq(r) is not None and seq(r) >= bar)
cand, unranked, unliftable = [], [], []
for r in base_pool:
    if cn(r) not in JUDGED or r.get("fault") == "pass": continue
    i = read(r)
    if i is None:
        unranked.append(r); continue
    if not liftable(r, i):
        unliftable.append(r); continue
    v = str(r.get("verdict") or "-")
    # closest first; at equal closeness the Vega run (no cap, no length bar), then the verdict
    cand.append((i["missed"], -i["passed"], 0 if cn(r) == "Vega" else 1, 0 if "MISSED_REQUIREMENT" in v else 2 if "TEST_MISMATCH" in v else 1, r, i))
if not have_server:
    print("NO SERVER POOLS in the runs file: which runs count on the current line-up is not known. Everything below is a recount of the file, and no recipe is printed from it.")
if drift_less:
    print("STALE FILE: the server counts more runs than the file holds (%s): read the board again (olympus.sh closest <ID> --fresh). No recipe is printed from a stale file." % ", ".join("%s: %d here, %d on the server" % (k, local_w[k], server_w[k]) for k in drift_less))
if drift_more:
    print("OLDER LINE-UP: the file holds live runs the server does not count (%s). Candidates are taken from the newest runs of each model, and every prediction is made twice: on those, and on all of them." % ", ".join("%s: %d here, %d on the server" % (k, local_w[k], server_w[k]) for k in drift_more))
if unranked:
    print("NOT RANKED: %d live Orion / Vega run(s) have no test-log count (%s): the log could not be fetched or its format is unknown. They are asked for again on every run of this command; a pick below is the closest among the runs that WERE read." % (
        len(unranked), ", ".join("%s %s" % (cn(r), rid(r)[:12]) for r in unranked[:8])))
if unliftable:
    print("NOT CANDIDATES: %d run(s) no cut can lift (%s): a cheat verdict, no hidden test missed, or a broken base suite." % (
        len(unliftable), ", ".join("%s %s %s" % (cn(r), rid(r)[:12], str(r.get("verdict") or "-")[:22]) for r in unliftable[:8])))
if not cand:
    print("CLOSEST: no live, unhinted, working Orion or Vega run that a cut could lift is ranked on these bytes (%d not ranked, %d not candidates; --fresh refetches every log). Nova runs are not ranked: Nova is not judged." % (len(unranked), len(unliftable)))
    sys.exit(3)
cand.sort(key=lambda x: x[:4])
picks = [c for c in cand if pickable(c[4])]
print("every live Orion and Vega run that did not solve it and that a cut could lift, closest first (hidden tests missed; PICKABLE = a Vega run, or an Orion run at %s or more of sequence length; cache %s; --fresh refetches):" % (fmt(bar), cache_path))
print("  %-6s %-7s %-6s %-6s %-14s %-8s %-9s %-24s %s" % ("MISSED", "PASSED", "TOTAL", "MODEL", "RUN", "SEQ", "PICK", "VERDICT", "failing tests (first 8)"))
for missed, _np, _m, _pref, r, i in cand:
    sl = seq(r)
    names = (",".join(i["names"][:8]) + ((" (+%d)" % (len(i["names"]) - 8)) if len(i["names"]) > 8 else "")) if i["names"] else "-"
    print("  %-6d %-7d %-6d %-6s %-14s %-8s %-9s %-24s %s" % (missed, i["passed"], i["total"], cn(r), rid(r)[:12], fmt(sl), "PICKABLE" if pickable(r) else ("SHORT" if sl is not None else "UNMEAS."), str(r.get("verdict") or "-")[:24], names))
print("")
if not picks:
    unmeas = [c for c in cand if seq(c[4]) is None]
    c0 = cand[0]
    if unmeas:
        print("NOT MEASURED YET: %d of the %d ranked run(s) are Orion runs whose sequence length is not in (%s), and no Vega run is ranked. An Orion pick must read %s or more, and that cannot be told yet: wait for the measurement (olympus.sh tick <ID> in a few minutes), then run this again. Nothing is cut on an unmeasured run." % (
            len(unmeas), len(cand), ", ".join(rid(c[4])[:12] for c in unmeas[:6]), fmt(bar)))
        sys.exit(2)
    ms = [seq(c[4]) for c in cand]
    print("NOTHING PICKABLE: the %d ranked run(s) are all Orion runs under %s of sequence length (the longest: %s), and no Vega run is ranked. Lifting a short Orion run lands a short Orion SOLVE, which fails the length row for good on that version. This is 2ctx before it is 2hld, or an Orion solve at 256K or more (rollouts-run --more --only orion --count N, on the user's word). A Vega solve cannot repair the length row while Orion has no solve, so no Vega run is the way out here." % (len(cand), fmt(bar), fmt(max(ms))))
    print("CLOSEST (not a pick - for information): %s run %s - %d of %d hidden tests, %d missed, sequence %s." % (cn(c0[4]), rid(c0[4]), c0[5]["passed"], c0[5]["total"], c0[0], fmt(seq(c0[4]))))
    print("NEXT: 2ctx (SKILL.md 'context short') - a longer horizon first (more files the solver must read and change, end-to-end verification cycles, an invariant to hold), push, the staled checks in step order, a fresh probe. olympus.sh seqsplit <ID> <run> shows where a run's length came from.")
    sys.exit(2)

def predict(pick, pi, pool):
    # every other live run of `pool` against the cut: lifted when every hidden test it failed is in the cut list
    cut = set(pi["ids"]); pid = rid(pick)
    stat = dict((k, dict(w=0, s=0, lifted=[], maybe=[], unread=0)) for k in ("Orion", "Vega", "Nova"))
    for r in pool:
        st = stat[cn(r)]; st["w"] += 1
        if r.get("fault") == "pass":
            st["s"] += 1; continue
        if rid(r) == pid:
            st["s"] += 1; st["lifted"].append(r); continue
        i = read(r)
        if i is None:
            st["unread"] += 1; continue
        if not liftable(r, i): continue
        if i["whole"]:
            if set(i["ids"]) <= cut: st["s"] += 1; st["lifted"].append(r)
        elif i["missed"] <= len(cut) and set(i["ids"]) <= cut:
            st["maybe"].append(r)      # its list was not read whole, and nothing read rules it out: it may be lifted too
    fatal, warn, unsure, notes = [], [], [], []
    s_o, w_o = stat["Orion"]["s"], stat["Orion"]["w"]
    if w_o > 0 and s_o * 100 > cap * w_o:
        extra = [rid(r)[:12] for r in stat["Orion"]["lifted"] if rid(r) != pid]
        warn.append("Orion %d/%d = %d %% after the cut, over the %d %% cap - orionPassRate fails%s." % (s_o, w_o, round(100.0 * s_o / w_o), cap, (": the cut lifts " + ", ".join(extra) + (" too" if cn(pick) == "Orion" else "")) if extra else ""))
    orion_all = [r for r in pool if cn(r) == "Orion"]
    solving = [r for r in orion_all if r.get("fault") == "pass" or r in stat["Orion"]["lifted"]]
    if solving:
        shorts = [r for r in solving if seq(r) is not None and seq(r) < bar]
        unmeas = [r for r in solving if seq(r) is None]
        if shorts:
            fatal.append("after the cut %d Orion SOLVING run(s) read under %s (%s) - passSequenceLength fails, and no further run removes a short Orion solve on that version (every solving run is judged)." % (len(shorts), fmt(bar), ", ".join("%s %s" % (rid(r)[:12], fmt(seq(r))) for r in shorts)))
        if unmeas:
            unsure.append("%d Orion solving run(s) after the cut have no measured sequence length yet (%s): whether the length row holds cannot be told until they are measured (olympus.sh tick <ID> in a few minutes)." % (len(unmeas), ", ".join(rid(r)[:12] for r in unmeas)))
        if not shorts and not unmeas:
            notes.append("predicted shortest Orion solving run: %s over %d - at or above %s" % (fmt(min(seq(r) for r in solving)), len(solving), fmt(bar)))
    elif orion_all:
        ms = [seq(r) for r in orion_all if seq(r) is not None]
        if ms and min(ms) < bar:
            warn.append("no Orion run solves it after the cut, and Orion's shortest run reads %s, under %s - without an Orion solve every Orion run must clear the bar: passSequenceLength fails (2ctx, or an Orion solve at %s or more)." % (fmt(min(ms)), fmt(bar), fmt(bar)))
        if len(ms) < len(orion_all):
            unsure.append("no Orion run solves it after the cut, and %d of Orion's %d run(s) are not measured yet: every one of them must read %s or more, which cannot be told yet (olympus.sh tick <ID> in a few minutes)." % (len(orion_all) - len(ms), len(orion_all), fmt(bar)))
        elif ms and min(ms) >= bar:
            notes.append("no Orion solve after the cut: Orion's shortest run reads %s - at or above %s (0 %% on Orion is fine when Vega solves it)" % (fmt(min(ms)), fmt(bar)))
    maybe = [r for k in JUDGED for r in stat[k]["maybe"]]
    if maybe:
        unsure.append("%d run(s) whose failing tests could not be read whole may be lifted by this cut too (%s): every name that was read is in the cut list. Their logs have to be read by hand (olympus.sh platform runs artifact <ID> <run> --key testLog) before the outcome is known." % (len(maybe), ", ".join("%s %s" % (cn(r), rid(r)[:12]) for r in maybe)))
    nu = sum(stat[k]["unread"] for k in JUDGED)
    if nu: unsure.append("%d other live Orion / Vega run(s) could not be read at all (no test-log count): they may be lifted too - olympus.sh closest <ID> --fresh refetches." % nu)
    return stat, fatal, warn, unsure, notes

def judge(c):
    # one pick under every reading: ok only when it holds under all of them
    if not c[5]["whole"]:
        return dict(status="nolist", per=[])
    per = []
    for label, pool in readings:
        stat, fatal, warn, unsure, notes = predict(c[4], c[5], pool)
        per.append(dict(label=label, stat=stat, fatal=fatal, warn=warn, unsure=unsure, notes=notes, st=("fail" if (fatal or warn) else "unsure" if unsure else "ok")))
    sts = set(x["st"] for x in per)
    status = "ok" if sts == set(["ok"]) else "fail" if sts == set(["fail"]) else "unsure"
    if not have_server or drift_less: status = "fail" if status == "fail" else "unsure"
    return dict(status=status, per=per, split=("fail" in sts and len(sts) > 1))

tried = [(c, judge(c)) for c in picks]
order = dict(ok=0, unsure=1, nolist=2, fail=3)
best = min(range(len(tried)), key=lambda k: (order[tried[k][1]["status"]], k))
c, res = tried[best]
missed, _np, _m, _pref, pick, pi = c
pid = rid(pick)
# why a closer run was passed over, in its own words
for k in range(len(cand)):
    cc = cand[k]
    if cc is c: break
    if not pickable(cc[4]): why = "a SHORT Orion run (lifting it lands an Orion solve under %s)" % fmt(bar) if seq(cc[4]) is not None else "an Orion run that is not measured yet"
    else:
        st = next((t[1]["status"] for t in tried if t[0] is cc), "?")
        why = dict(nolist="its failing-test list could not be read whole", fail="its cut would fail a row", unsure="the outcome of its cut cannot be told yet").get(st, st)
    print("  (closer: %s %s, %d missed - passed over: %s)" % (cn(cc[4]), rid(cc[4])[:12], cc[0], why))
print("CLOSEST: %s run %s - %d of %d hidden tests, %d missed, sequence %s%s, verdict %s" % (cn(pick), pid, pi["passed"], pi["total"], missed, fmt(seq(pick)), " (no length bar on Vega)" if cn(pick) == "Vega" else " (LONG)", pick.get("verdict") or "-"))
if res["status"] == "nolist":
    print("  the cut list could not be read whole from the testLog (%d name(s) read for %d missed test(s): an unknown log format, or failures outside the hidden tests): olympus.sh platform runs artifact <ID> %s --key testLog, and read the failing test names by hand. No prediction is made, and nothing is cut, without the whole list." % (len(pi["ids"]), missed, pid))
    print("@PICK\t%s\tnolist\t%s" % (pid, cn(pick)))
    sys.exit(1)
print("  FAILED CASES (hypothetical cut for the prediction below; inspect the official JUnit and contract):")
for nm, full in zip(pi["names"] + [""] * len(pi["ids"]), pi["ids"]):
    print("    - " + (full if (not nm or nm == full) else "%s   [%s]" % (nm, full)))
for x in res["per"]:
    stat = x["stat"]
    print("PREDICTED AFTER THE CUT%s: " % ((" (" + x["label"] + ")") if len(res["per"]) > 1 else "") + ", ".join("%s %d/%d" % (k, stat[k]["s"], stat[k]["w"]) for k in JUDGED) + (("   [Nova %d/%d, not judged]" % (stat["Nova"]["s"], stat["Nova"]["w"])) if stat["Nova"]["w"] else "") + "   (the cut lifts %d run(s) besides the pick)" % (sum(len(stat[k]["lifted"]) for k in stat) - 1))
    for y in x["fatal"]: print("  WARNING (fatal): " + y)
    for y in x["warn"]: print("  WARNING: " + y)
    for y in x["unsure"]: print("  NOT KNOWN: " + y)
    for y in x["notes"]: print("  " + y)
if res.get("split"):
    print("  NOT KNOWN: the two readings disagree, so the outcome depends on which runs the server counts on the current line-up - and the runs file does not say. Read the server's pools (olympus.sh rollouts <ID>) and decide with the user; nothing is cut on a guess.")
if not have_server:
    print("  NOT KNOWN: with no server pools in the file this is a recount only.")
if res["status"] == "ok" and not info_only:
    print("  the prediction holds the bar%s: a solve on %s, Orion within %d %%, the length row holds under this hypothetical cut. Check any justified repair with full-cohort replay --all --base" % (" under both readings" if len(res["per"]) > 1 else "", cn(pick), cap))
    print("@PICK\t%s\tok\t%s" % (pid, cn(pick)))
    sys.exit(0)
if info_only:
    print("  (information only: the plan does not call for a cut on this board, so no recipe is printed%s)" % ("" if res["status"] != "ok" else "; this prediction would hold"))
    print("@PICK\t%s\tinfo\t%s" % (pid, cn(pick)))
    sys.exit(1)
kinds = [t[1]["status"] for t in tried]
others = "; of the %d pickable run(s) tried: %s" % (len(tried), ", ".join("%d %s" % (kinds.count(k), dict(fail="would fail a row", unsure="cannot be told yet", nolist="could not be read whole", ok="hold").get(k, k)) for k in ("fail", "unsure", "nolist") if kinds.count(k))) if len(tried) > 1 else ""
print("  NO CUT IS RECOMMENDED: %s%s" % ("this cut would fail a row" if res["status"] == "fail" else "the outcome of this cut cannot be told yet", others))
# what can still arrive by waiting: a sequence length the worker has not written yet, a test log not fetched yet
waitable = bool([y for x in res["per"] for y in x["unsure"]]) and all(("measured" in y or "refetches" in y) for x in res["per"] for y in x["unsure"]) and not res.get("split") and have_server and not drift_less
print("@PICK\t%s\t%s\t%s" % (pid, "fail" if res["status"] == "fail" else ("unsure" if waitable else "decide"), cn(pick)))
sys.exit(1)
PY
  rc=$?
  grep -v '^@PICK' "$tmpo" | sed "s/<ID>/$id/g"
  local pstat pmodel
  run=$(awk -F'\t' '$1 == "@PICK" { print $2 }' "$tmpo"); pstat=$(awk -F'\t' '$1 == "@PICK" { print $3 }' "$tmpo"); pmodel=$(awk -F'\t' '$1 == "@PICK" { print $4 }' "$tmpo"); [ -n "$pmodel" ] || pmodel=the; rm -f "$tmpo"
  if [ "$rc" != 0 ] || [ -z "$run" ] || [ "$pstat" != ok ]; then
    # no recipe without a prediction that holds: a cut here is a push that stales every run for a version that cannot pass
    case "$pstat" in
      fail)   echo "NEXT: do NOT cut on this prediction. Inspect the baseline/new JUnit for $pmodel run $run against the contract. Keep fair failures and clarify real ambiguity. For a short Orion solve, examine 2ctx first. Tell the user which row the cut would fail." ;;
      unsure) echo "NEXT: do NOT cut yet. What is missing can still arrive: olympus.sh tick $id in a few minutes (sequence lengths), then olympus.sh closest $id --fresh (test logs)." ;;
      decide) echo "NEXT: do NOT cut on this. The outcome cannot be told from the runs file (the lines above say what is not known), and waiting will not change that: read the server's pools (olympus.sh rollouts $id) and any log named above by hand, and verify the failing behavior against the contract before proposing a change." ;;
      nolist) echo "NEXT: read the failing test names of $pmodel run $run by hand (the command above), then decide with the user; nothing is cut on a partial list." ;;
      info)   echo "NEXT: olympus.sh tick $id      (the plan's own next command on this board)" ;;
    esac
    [ "$rc" != 0 ] && return "$rc"; return 1
  fi
  # the byte-exact restore the hint route depends on: saved before the recipe is printed, or there is no recipe
  local tp="${OLYMPUS_WS:-.}/deliverables/test.patch"
  if [ ! -f "$tp" ]; then
    echo "NO RECIPE: $tp does not exist here, so the pre-cut copy the hint route restores from cannot be saved. Run closest from the workspace (the directory that holds deliverables/), or set OLYMPUS_WS to it."
    return 1
  fi
  sha=$(sha16 "$tp"); pre="${OLYMPUS_WS:-.}/fp/precut/test.patch.$sha"
  mkdir -p "$(dirname "$pre")" && { [ -f "$pre" ] || cp "$tp" "$pre"; } || { echo "NO RECIPE: the pre-cut copy could not be written to $pre."; return 1; }
  echo "  pre-cut test.patch saved: $pre   (the byte-exact restore for the hint route: cp \"$pre\" \"$tp\")"
  cat <<EOF
NEXT: review $pmodel run $run (SKILL.md, "Too hard").
  1. Inspect its original baseline and new JUnit and the submitted production patch against the prompt and upstream contract.
  2. Repair only unfair, redundant or out-of-scope assertions. Keep genuine regressions; clarify the prompt if the required behavior is ambiguous.
  3. Run olympus.sh twobytwo <PIN> and olympus.sh replay $id <PIN> --all --base. Verify both suites for every unchanged graded candidate and the controls.
     Report actual failures, per-model replay predictions and Orion length eligibility. The hypothetical cut above is not an official grade.
  4. For a tests-only repair keep description, Dockerfile and commit byte-identical. After authorized publication, run the stale checks in the standing order.
     At rollout GO, check the re-evaluation offer before starting fresh runs and follow the user's launch instructions.
EOF
}

# failmap — THE UNFAIR-FAIL MAP (2026-11-17), free: the review Trial QA will make, made first. Trial
#   QA rules on every test a graded run failed; a test that demands something the task never asks
#   for is an unfair fail and fails the check. For every live, unhinted, working run of every
#   codename that did not solve it: the hidden tests it failed (the testLog cache `closest` uses)
#   and, per failed test, how many runs of each codename failed it and the sentence(s) of
#   fp/sentences.tsv that fp/grid.tsv grounds it in - or UNGROUNDED. The lookup is fpwall.py failmap.
#   Exit 0 every failed test is grounded (or nothing failed), 1 an UNGROUNDED test, 2 no grid (the
#   table is printed; ground the tests by hand in handoff.md). Reads only; spends nothing.
#   OLYMPUS_RUNS_FILE=<json> reads a saved runs.json and fetches nothing.
cmd_failmap() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local fresh=0 a rf="/tmp/olympus-runs-$id.json" rc ws="${OLYMPUS_WS:-.}"
  for a in "$@"; do [ "$a" = --fresh ] && fresh=1; done
  command -v python3 >/dev/null 2>&1 || die "python3 not found"
  [ -f "$(fpwall_py)" ] || die "fpwall.py not found beside olympus.sh ($(fpwall_py))"
  _runs_load "$id" "$rf"
  _nearmiss_scan "$id" "$rf" "$fresh" all
  python3 "$(fpwall_py)" failmap --runs "$rf" --cache "$(_nearmiss_file)" --grid "$ws/fp/grid.tsv" --sentences "$ws/fp/sentences.tsv" --desc "$ws/deliverables/Description.md"; rc=$?
  case "$rc" in
    1) warn "For each UNGROUNDED test: state the requirement in Description.md (a sentence and its grid cell; every check and run re-runs after a description push) or relax the test so it accepts every behaviour the task allows (a tests-only push keeps the re-eval offer) - before the 30 tokens of Trial QA." ;;
    2) warn "Ground each failed test by hand in handoff.md (test -> the sentence of Description.md that requires it), or build the grid first: olympus.sh sentences, then fp/grid.tsv (olympus.sh gridcheck)." ;;
  esac
  return "$rc"
}

# replay — pull agent patches and run the CURRENT local suite on each one.
#   default   every live solve on the current version (PASS_LEGITIMATE on a fresh run, PASS_UNVERIFIED on a
#             re-eval copy, PASS_VERIFIED after Trial QA): the solves Trial QA will review.
#   --all     every completed run that still has a solutionPatch: the prediction for the next batch
#             or re-eval, read BEFORE a push (a repair test every prior pass fails re-zeroes it).
#   --runs a,b   only these run ids (prefixes accepted).
#   --probes <patch>   applied after test.patch: reserve tests, tests removed by a cut, earlier judge
#             probes. It must add its cases to what `test.sh new` selects.
#   --base    also run `test.sh base` on each tree (a candidate that breaks upstream tests regressed).
#   --image <img>   run inside the built image as uid 1000, --network none, the way the platform
#             does. Without it the host toolchain runs test.sh.
#   CONTROL   the reference (pin + solution.patch) is replayed first and must read 0 failed; a
#             container-shaped test.sh on a bare host writes an all-red report of its own, which
#             would read like a candidate failing everything. --no-control skips it (diagnostics).
# Writes fp/patches/<run>.patch and fp/replay.tsv. Reads only; spends nothing.
cmd_replay() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local pin="" all=0 keep=0 base=0 image="" probes="" only="" nocontrol=0 a prev=""
  for a in "$@"; do
    case "$prev" in
      --image)  image="$a";  prev=""; continue ;;
      --probes) probes="$a"; prev=""; continue ;;
      --runs)   only="$a";   prev=""; continue ;;
    esac
    case "$a" in
      --all) all=1 ;; --keep) keep=1 ;; --base) base=1 ;; --no-control) nocontrol=1 ;;
      --image|--probes|--runs) prev="$a" ;;
      -*) die "replay: unknown flag $a" ;;
      *) [ -z "$pin" ] && pin="$a" ;;
    esac
  done
  [ -n "$pin" ] || die "usage: olympus.sh replay <ID> <pinned-commit> [--all] [--runs a,b] [--probes <patch>] [--base] [--image <img>] [--keep] [--no-control]   (workspace root)"
  [ -f deliverables/test.patch ] || die "needs deliverables/test.patch (run from the workspace root)"
  [ -n "$image" ] || [ -d repo ] || die "needs ./repo (or --image <img>)"
  [ -z "$probes" ] || [ -f "$probes" ] || die "no such probes patch: $probes"
  [ -z "$image" ] || command -v docker >/dev/null 2>&1 || die "docker not found (--image)"
  command -v python3 >/dev/null 2>&1 || die "python3 not found"
  local rf="/tmp/olympus-runs-$id.json" sel
  _cli runs view "$id" --json > "$rf" 2>/dev/null || die "runs view failed"
  _collect ingest runs "$id" "$rf"
  sel=$(jq -r --arg all "$all" --arg only "$only" '
    (.runs // []) | map(select((.scratched // false)|not)) | map(select(.status == "completed"))
    | (if $only != "" then map(select(.id as $i | ($only | split(",")) | any(. as $p | ($i|tostring) | startswith($p))))
       elif $all == "1" then .
       else map(select((.stale // false)|not) | select((.verdict // .output.verdict // "") | test("^PASS_(LEGITIMATE|VERIFIED|UNVERIFIED)$"))) end)
    | sort_by(.createdAt // 0) | .[]
    | [(.id|tostring), (.verdict // .output.verdict // "-"), ((.stale // false)|tostring), (.batchTag // "-")] | @tsv' "$rf")
  [ -n "$sel" ] || { echo "no run selected (no live solve - PASS_LEGITIMATE, PASS_UNVERIFIED or PASS_VERIFIED - on this version; --all replays every completed run)"; return 3; }
  mkdir -p fp/patches
  local tp pp="" out="fp/replay.tsv" run verdict stale tag pf sha seen="" line res total failed names msgs where btotal bfailed bnames n=0 pass=0 harness=0
  tp="$(pwd)/deliverables/test.patch"; [ -n "$probes" ] && pp="$(cd "$(dirname "$probes")" && pwd)/$(basename "$probes")"
  # CONTROL: the reference itself, same trees, same suite, same probes. A harness that cannot run
  # here still writes a well-formed all-red report (its own failing harness cases), which reads
  # exactly like a candidate that fails everything. Nothing below means anything until the
  # reference reads 0 failed of N > 0 in this environment.
  if [ "$nocontrol" != 1 ]; then
    [ -f deliverables/solution.patch ] || die "needs deliverables/solution.patch for the control run (--no-control skips it)"
    line=$(_replay_run "$pin" "$(pwd)/deliverables/solution.patch" "$tp" "$pp" new "$image" "$keep")
    IFS=$'\t' read -r res total failed names msgs where <<< "$line"
    if [ "$res" != ok ] || [ "$failed" != 0 ]; then
      printf 'CONTROL reference  %s  new %s/%s fail: %s\n' "$res" "$failed" "$total" "$(printf '%s' "$names" | cut -c1-300)"
      warn "REPLAY SKIPPED: the REFERENCE does not read green here, so no candidate result would mean anything."
      warn "  every test red / no report -> the harness did not run in this environment: re-run with --image <built image>."
      warn "  only the --probes cases red -> a probe the reference fails is a reference defect or an unfair probe: fix that first."
      [ "$keep" = 1 ] && info "kept: $where"
      return 3
    fi
    printf 'CONTROL reference       new 0/%s fail%s\n' "$total" "${probes:+ (probes included)}"
  fi
  {
    printf '# replay %s  version v%s  test.patch %s  solution %s  probes %s  mode %s  scope %s  control %s\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$(jq -r '.version // "?"' "$rf")" "$(sha16 "$tp")" "$(sha16 deliverables/solution.patch)" "$( [ -n "$probes" ] && sha16 "$pp" || echo - )" "${image:-host}" "$( [ -n "$only" ] && echo runs || { [ "$all" = 1 ] && echo all || echo live; } )" "$( [ "$nocontrol" = 1 ] && echo skipped || echo ok )"
    printf '# run\tpatch_sha16\tplatform_verdict\tstale\tbatch\tapply\tnew_total\tnew_failed\tbase_total\tbase_failed\tfailing\tmessages\n'
  } > "$out"
  while IFS=$'\t' read -r run verdict stale tag; do
    [ -n "$run" ] || continue
    pf="fp/patches/$run.patch"
    _cli runs artifact "$id" "$run" --key solutionPatch > "$pf.tmp" 2>/dev/null
    if [ ! -s "$pf.tmp" ]; then rm -f "$pf.tmp"; printf 'NOPATCH %-14s %s  no solutionPatch artifact\n' "${run:0:12}" "$verdict"; continue; fi
    mv "$pf.tmp" "$pf"; sha=$(sha16 "$pf")
    case " $seen " in *" $sha "*) printf 'same    %-14s %s  patch %s already replayed (a re-grade of the same solver patch)\n' "${run:0:12}" "$verdict" "$sha"
                                   printf '%s\t%s\t%s\t%s\t%s\tsame-patch\t-\t-\t-\t-\t-\t-\n' "$run" "$sha" "$verdict" "$stale" "$tag" >> "$out"; continue ;; esac
    seen="$seen $sha"; n=$((n+1))
    line=$(_replay_run "$pin" "$(pwd)/$pf" "$tp" "$pp" new "$image" "$keep")
    IFS=$'\t' read -r res total failed names msgs where <<< "$line"
    btotal=-; bfailed=-; bnames=-
    if [ "$base" = 1 ] && [ "$res" = ok ]; then
      line=$(_replay_run "$pin" "$(pwd)/$pf" "$tp" "$pp" base "$image" 0)
      IFS=$'\t' read -r _ btotal bfailed bnames _ _ <<< "$line"
    fi
    # 0 test cases with the control green = nothing ran on this tree: the tree does not build, or
    # the harness tripped on it. It is a bin of its own (HARNESS), never a solver failure until the
    # log is read, and it is left out of the projection (a run that ran nothing predicts nothing).
    [ "$res" = no-report ] && res=harness
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$run" "$sha" "$verdict" "$stale" "$tag" "$res" "$total" "$failed" "$btotal" "$bfailed" "$names$([ "$bnames" = - ] || printf ' | base: %s' "$bnames")" "$msgs" >> "$out"
    case "$res" in
      ok) if [ "$failed" = 0 ] && { [ "$bfailed" = - ] || [ "$bfailed" = 0 ]; }; then pass=$((pass+1))
            printf 'PASS    %-14s %-24s new %s/%s fail%s\n' "${run:0:12}" "$verdict" "$failed" "$total" "$([ "$btotal" = - ] || echo "  base $bfailed/$btotal fail")"
          else
            printf 'FAIL    %-14s %-24s new %s/%s fail%s: %s\n' "${run:0:12}" "$verdict" "$failed" "$total" "$([ "$btotal" = - ] || echo "  base $bfailed/$btotal fail")" "$(printf '%s' "$names" | cut -c1-300)$([ "$bnames" = - ] || printf ' | base: %s' "$(printf '%s' "$bnames" | cut -c1-200)")"
            printf '        %-14s why: %s\n' "" "$(printf '%s' "$msgs" | cut -c1-260)"
          fi ;;
      harness) harness=$((harness+1)); printf 'HARNESS %-14s %-24s 0 tests ran: the tree does not build, or the harness tripped - not a solver failure until the log is read%s\n' "${run:0:12}" "$verdict" "$([ "$keep" = 1 ] && echo " - see $where" || echo " (--keep, or --image)")" ;;
      test-patch) printf 'RESET   %-14s %-24s test.patch does not apply on the solver tree: the harness would reset those files (olympus.sh patchscope)\n' "${run:0:12}" "$verdict" ;;
      *) printf 'ERR     %-14s %-24s %s does not apply at the pin\n' "${run:0:12}" "$verdict" "$res" ;;
    esac
  done <<< "$sel"
  [ -n "$image" ] || git -C repo worktree prune 2>/dev/null
  echo
  if [ "$n" -gt 0 ] && [ "$harness" = "$n" ]; then
    warn "REPLAY SKIPPED: no report for ANY patch - test.sh did not run here (a container-shaped harness). This is NOT a"
    warn "verdict. Re-run with --image <built image>, the way the platform runs it."
    return 3
  fi
  echo "replayed $n distinct patch(es) on the current local suite${probes:+ + probes}: $pass pass, $harness harness (0 tests ran; not projected).  Written: $out, fp/patches/"
  [ "$harness" = 0 ] || info "A HARNESS row is a ledger row (source harness, TRIAGE) until it is read: --image replay turns a harness trip into a result; a tree that does not build closes with build:<where>."
  info "Default set = the live solves Trial QA will review. A live solve that FAILS here falls on the re-eval (the closure"
  info "works); one that PASSES still needs the shadow panel (references/fp-panel.md) - passing the suite is what made it a pass."
  info "Before pushing any new test: replay --all, write the predicted count in handoff.md. Zero predicted = align, cut or 2hld;"
  info "never hold the test and fire Trial QA."
}

# ---- the FP firewall, mechanical half: evidence the gate can check (fpwall.py) ------------------
# The first gate trusted two hand-written files. A row that says "panelled, 31 probes, clean" costs
# nothing to write, and four of five passes read clean by eye were upheld as false positives. From
# here on every input of the gate is written by a command from an executed run, or is checked by
# fpwall.py against the bytes on disk: the grid against the description's own sentences, a closure
# against the replay of the patch it names, a panel against the junit reports of three trees.

# An override is the user's word. Typed at a terminal when there is one; otherwise quoted in
# OLYMPUS_USER_WORD='<ID>: <their own sentence>'. Either way it is written to fp/overrides.log.
_user_word() {
  local what="$1" id="$2" ans said=""
  if [ -t 0 ] && [ -t 1 ]; then
    printf 'Type the problem id (%s) to confirm - %s\n> ' "$id" "$what"
    read -r ans
    [ "$ans" = "$id" ] || die "not confirmed"
    said="typed at the terminal"
  else
    case "${OLYMPUS_USER_WORD:-}" in "$id:"*) said="${OLYMPUS_USER_WORD#"$id:"}" ;; esac
    [ "$(printf '%s' "$said" | wc -w | tr -d ' ')" -ge 3 ] || die "$what: that is the user's word, and no flag gives it. There is no terminal here, so quote them: OLYMPUS_USER_WORD='$id: <the user's own sentence, from this session>'. Never set it on your own reading of the gate."
  fi
  mkdir -p fp; printf '%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$id" "$what" "$(printf '%s' "$said" | sed 's/^ *//')" >> fp/overrides.log
  warn "OVERRIDE recorded in fp/overrides.log: $what"
}

_fp_need() {
  command -v python3 >/dev/null 2>&1 || die "python3 not found"
  [ -f "$(fpwall_py)" ] || die "fpwall.py not found beside olympus.sh ($(fpwall_py))"
  [ -d deliverables ] || die "run from the workspace root (needs ./deliverables)"
}

# sentences — every sentence of the description with a stable id and its kind (universal /
# preservation / explicit). The ids are what fp/grid.tsv and the panel's probes.tsv refer to: a
# sentence added later (a hint, a repair) has no cell and no probe, and both gates read NO-GO.
cmd_sentences() {
  _fp_need
  local d="${1:-deliverables/Description.md}"
  [ -f "$d" ] || die "no such file: $d"
  mkdir -p fp
  python3 "$(fpwall_py)" sentences "$d" --out fp/sentences.tsv
}

cmd_gridcheck() {
  _fp_need
  python3 "$(fpwall_py)" gridcheck --desc deliverables/Description.md --grid fp/grid.tsv --tests deliverables/test.patch --repo repo
}

# replay-local <PIN> <dir> [--image <img>] [--probes <patch>] [--jobs N] [--keep]
#   The current local suite on every *.patch in <dir>: fp/solvers (blind local solvers, run before
#   any batch), fp/flagged (every patch a panel ever flagged: each must stay red for good).
#   Same control as `replay`. Writes <dir>/replay.tsv in replay's format. Spends nothing.
cmd__replayone() {  # <jobfile> - one replay, run by the replay-local worker pool (xargs -P); the jobfile holds 7 lines
  local jf="$1" pin f tp pp image keep outf
  { read -r pin; read -r f; read -r tp; read -r pp; read -r image; read -r keep; read -r outf; } < "$jf"
  [ "$pp" = "-" ] && pp=""; [ "$image" = "-" ] && image=""
  _replay_run "$pin" "$f" "$tp" "$pp" new "$image" "$keep" > "$outf.tmp" && mv "$outf.tmp" "$outf"
}
cmd_replay_local() {
  local pin="" dir="" image="" probes="" keep=0 a prev="" jobs="${OLYMPUS_REPLAY_JOBS:-}"
  for a in "$@"; do
    case "$prev" in --image) image="$a"; prev=""; continue ;; --probes) probes="$a"; prev=""; continue ;; --jobs) jobs="$a"; prev=""; continue ;; esac
    case "$a" in
      --keep) keep=1 ;; --image|--probes|--jobs) prev="$a" ;; -*) die "replay-local: unknown flag $a" ;;
      *) if [ -z "$pin" ]; then pin="$a"; elif [ -z "$dir" ]; then dir="$a"; fi ;;
    esac
  done
  [ -n "$pin" ] && [ -n "$dir" ] || die "usage: olympus.sh replay-local <pinned-commit> <dir> [--image <img>] [--probes <patch>] [--jobs N] [--keep]   (workspace root)"
  if [ -z "$jobs" ]; then
    if [ -n "$image" ]; then jobs=1; else jobs=$(( $(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4) / 2 )); [ "$jobs" -lt 1 ] && jobs=1; [ "$jobs" -gt 6 ] && jobs=6; fi
  fi
  [ -d "$dir" ] || die "no such directory: $dir"
  [ -f deliverables/test.patch ] && [ -f deliverables/solution.patch ] || die "needs deliverables/test.patch and deliverables/solution.patch"
  [ -n "$image" ] || [ -d repo ] || die "needs ./repo (or --image <img>)"
  [ -z "$probes" ] || [ -f "$probes" ] || die "no such probes patch: $probes"
  local tp sp pp="" adir out f run sha seen="" line res total failed names msgs where n=0 pass=0 noreport=0
  tp="$(pwd)/deliverables/test.patch"; sp="$(pwd)/deliverables/solution.patch"; adir="$(cd "$dir" && pwd)"; out="$dir/replay.tsv"
  [ -n "$probes" ] && pp="$(cd "$(dirname "$probes")" && pwd)/$(basename "$probes")"
  line=$(_replay_run "$pin" "$sp" "$tp" "$pp" new "$image" "$keep")
  IFS=$'\t' read -r res total failed names msgs where <<< "$line"
  if [ "$res" != ok ] || [ "$failed" != 0 ]; then
    printf 'CONTROL reference  %s  new %s/%s fail: %s\n' "$res" "$failed" "$total" "$(printf '%s' "$names" | cut -c1-300)"
    warn "REPLAY SKIPPED: the REFERENCE does not read green here, so no candidate result would mean anything (--image <built image>)."
    return 3
  fi
  printf 'CONTROL reference       new 0/%s fail\n' "$total"
  {
    printf '# replay %s  test.patch %s  solution %s  probes %s  mode %s  scope local  control ok\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$(sha16 "$tp")" "$(sha16 "$sp")" "$( [ -n "$probes" ] && sha16 "$pp" || echo - )" "${image:-host}"
    printf '# run\tpatch_sha16\tplatform_verdict\tstale\tbatch\tapply\tnew_total\tnew_failed\tbase_total\tbase_failed\tfailing\tmessages\n'
  } > "$out"
  # the patches run in a worker pool (one worktree each, like mutscan): the per-round local sweep was the hour
  # that eleven fairness rounds each waited for (2026-10-12). Results are read back in directory order.
  local tmpd self idx=0 jf; tmpd=$(mktemp -d "${TMPDIR:-/tmp}/replayq.XXXXXX"); self="${BASH_SOURCE[0]}"; : > "$tmpd/order"
  for f in "$adir"/*.patch; do
    [ -s "$f" ] || continue
    run=$(basename "$f" .patch); sha=$(sha16 "$f")
    case " $seen " in *" $sha "*) printf 'same    %-22s patch %s already replayed\n' "$run" "$sha"
                                   printf '%s\t%s\tlocal\tfalse\t-\tsame-patch\t-\t-\t-\t-\t-\t-\n' "$run" "$sha" >> "$out"; continue ;; esac
    seen="$seen $sha"; n=$((n+1)); idx=$((idx+1)); jf="$tmpd/$idx.job"
    printf '%s\n%s\n%s\n%s\n%s\n%s\n%s\n' "$pin" "$f" "$tp" "${pp:--}" "${image:--}" "$keep" "$tmpd/$idx.line" > "$jf"
    printf '%s\t%s\t%s\t%s\n' "$idx" "$run" "$sha" "$f" >> "$tmpd/order"
  done
  if [ "$idx" -gt 0 ]; then
    [ "$jobs" -gt 1 ] && info "replaying $idx patch(es) with $jobs workers (--jobs; OLYMPUS_REPLAY_JOBS)"
    ls "$tmpd"/*.job | xargs -P "$jobs" -n 1 bash "$self" _replayone
  fi
  while IFS=$'\t' read -r idx run sha f; do
    line=$(cat "$tmpd/$idx.line" 2>/dev/null || printf 'no-report\t0\t0\t-\t-\t-\n')
    IFS=$'\t' read -r res total failed names msgs where <<< "$line"
    printf '%s\t%s\tlocal\tfalse\t-\t%s\t%s\t%s\t-\t-\t%s\t%s\n' "$run" "$sha" "$res" "$total" "$failed" "$names" "$msgs" >> "$out"
    case "$res" in
      ok) if [ "$failed" = 0 ]; then pass=$((pass+1)); printf 'PASS    %-22s new 0/%s fail\n' "$run" "$total"
          else printf 'FAIL    %-22s new %s/%s fail: %s\n' "$run" "$failed" "$total" "$(printf '%s' "$names" | cut -c1-300)"
               printf '        %-22s why: %s\n' "" "$(printf '%s' "$msgs" | cut -c1-260)"; fi ;;
      no-report) noreport=$((noreport+1)); printf 'ERR     %-22s no report from test.sh (does not build, or the harness did not run)\n' "$run" ;;
      *) printf 'ERR     %-22s %s does not apply at the pin\n' "$run" "$res" ;;
    esac
  done < "$tmpd/order"
  rm -rf "$tmpd"
  [ -n "$image" ] || git -C repo worktree prune 2>/dev/null
  echo
  echo "replayed $n distinct patch(es) from $dir: $pass pass.  Written: $out"
  case "$dir" in
    *flagged*) [ "$pass" = 0 ] || warn "A FLAGGED PATCH PASSES AGAIN: a hole a panel already found is open on these bytes (a cut test, a weakened assertion). Both gates read NO-GO until it is red." ;;
    *wrong*)   [ "$pass" = 0 ] || warn "A WRONG DESIGN PASSES: the suite accepts a complete implementation of the wrong behaviour. Its ledger row stays OPEN until a test fails it."
               info "Read the why: line of every FAIL. A wrong design killed only by a build error, a panic in a helper or a test about something else is not caught for the right reason - name the bug in the test that fails it." ;;
    *alt*)     [ "$pass" -gt 0 ] || warn "NO CORRECT SECOND DESIGN PASSES: a test pins the reference's design, or the alt is wrong. Per failing test: relax it (relax:<test>) or state the rule in a sentence (sentence:<sid>, then the patch moves to fp/wrong)." ;;
    *) info "Every patch that passes, and every one within 3 tests of passing, goes through probe-run before a batch is fired." ;;
  esac
}

# probe-run <PIN> <candidate.patch> [--image <img>] [--label <name>] [--keep]
#   THE SHADOW PANEL, EXECUTED - free. The judges write their probes as TESTS: a patch on top of
#   test.patch that adds cases to what `test.sh new` selects, which is how the platform's own
#   judges work (their records carry ARTIFACT_PROBE_TESTS_PATCH_WRITTEN). This command runs them
#   on three trees - the pin, the reference, the candidate - and IT writes the results, signed.
#     fp/panel/common/probes.patch + probes.tsv         judges A and C: written once, run on every candidate
#     fp/panel/<patch sha16>/probes.patch + probes.tsv  judge B: sized from this candidate's own code
#   probes.tsv:  probe<TAB>judge<TAB>sid<TAB>axis<TAB>note     probe = the testcase name as the report
#   prints it; `-` = a reasoned "this axis / sentence has no probe", the reason in the note.
#   Writes fp/panel/<sha16>/results.tsv and the row of fp/panel.tsv.
cmd_probe_run() {
  _fp_need
  local pin="" cand="" image="" keep=0 label="" a prev=""
  for a in "$@"; do
    case "$prev" in --image) image="$a"; prev=""; continue ;; --label) label="$a"; prev=""; continue ;; esac
    case "$a" in
      --keep) keep=1 ;; --image|--label) prev="$a" ;; -*) die "probe-run: unknown flag $a" ;;
      *) if [ -z "$pin" ]; then pin="$a"; elif [ -z "$cand" ]; then cand="$a"; fi ;;
    esac
  done
  [ -n "$pin" ] && [ -n "$cand" ] || die "usage: olympus.sh probe-run <pinned-commit> <candidate.patch> [--image <img>] [--label <name>] [--keep]   (workspace root)"
  [ -s "$cand" ] || die "no such patch (or empty): $cand"
  [ -f deliverables/test.patch ] && [ -f deliverables/solution.patch ] || die "needs deliverables/test.patch and deliverables/solution.patch"
  [ -n "$image" ] || [ -d repo ] || die "needs ./repo (or --image <img>)"
  local sha dir common="fp/panel/common" plist="" psha="" tp sp ca maps=() pinarg=() x t line res total failed names where out row
  sha=$(sha16 "$cand"); dir="fp/panel/$sha"; mkdir -p "$dir"
  tp="$(pwd)/deliverables/test.patch"; sp="$(pwd)/deliverables/solution.patch"; ca="$(cd "$(dirname "$cand")" && pwd)/$(basename "$cand")"
  [ -n "$label" ] || label=$(basename "$cand" .patch)
  if [ -f "$common/probes.patch" ]; then plist="$(pwd)/$common/probes.patch"; psha="$(sha16 "$common/probes.patch")"; fi
  if [ -f "$dir/probes.patch" ]; then plist="${plist:+$plist:}$(pwd)/$dir/probes.patch"; psha="$psha$(sha16 "$dir/probes.patch")"; fi
  [ -n "$plist" ] || die "no probes to run: write $common/probes.patch (judges A and C) and $dir/probes.patch (judge B for this candidate), each with its probes.tsv"
  psha=$(printf '%s' "$psha" | { if command -v shasum >/dev/null 2>&1; then shasum -a 256; else sha256sum; fi; } | cut -c1-16)
  [ -f "$common/probes.tsv" ] && maps+=(--probes "$common/probes.tsv")
  [ -f "$dir/probes.tsv" ] && maps+=(--probes "$dir/probes.tsv")
  [ ${#maps[@]} -gt 0 ] || die "no probes.tsv beside the probe patch (probe, judge, sid, axis, note)"
  x="$(pwd)/$dir/xml"; mkdir -p "$x"
  echo "--- probe-run $label  patch $sha  ($(printf '%s\n' "$plist" | tr ':' '\n' | wc -l | tr -d ' ') probe patch(es))"
  for t in reference pin candidate; do
    case "$t" in reference) a="$sp" ;; pin) a="" ;; *) a="$ca" ;; esac
    line=$(_replay_run "$pin" "$a" "$tp" "$plist" new "$image" "$keep" "$x/$t.xml")
    IFS=$'\t' read -r res total failed names msgs where <<< "$line"
    printf '  %-10s %-12s %s/%s fail\n' "$t" "$res" "$failed" "$total"
    if [ "$t" != pin ] && [ "$res" != ok ]; then
      [ "$res" = probes-patch ] && die "probe-run: a probe patch does not apply on the $t tree (judge B's patch is written on top of common's)."
      [ "$t" = reference ] && die "probe-run: no report from the REFERENCE tree ($res) - the harness did not run here: --image <built image>."
      die "probe-run: no report from the candidate tree ($res) - a patch that does not apply or does not build is not a pass; replay it."
    fi
  done
  [ -f "$x/pin.xml" ] && pinarg=(--pin "$x/pin.xml")
  out=$(python3 "$(fpwall_py)" proberesults "${maps[@]}" ${pinarg[@]+"${pinarg[@]}"} --ref "$x/reference.xml" --cand "$x/candidate.xml" \
        --out "$dir/results.tsv" --patch-sha "$sha" --solution-sha "$(sha16 "$sp")" --test-sha "$(sha16 "$tp")" --probes-sha "$psha" --mode "${image:-host}") \
    || { printf '%s\n' "$out"; die "probe-run: no result written"; }
  printf '%s\n' "$out" | grep -v '^PANELROW'
  row=$(printf '%s\n' "$out" | grep '^PANELROW' | cut -f2-)
  [ -f fp/panel.tsv ] || printf '# run_id\tpatch_sha16\tsolution_sha16\tjudges\tprobes_run\taxes_covered\tdate\ttest_sha16\tdivergences\n' > fp/panel.tsv
  awk -F'\t' -v s="$sha" '$0 ~ /^#/ || $2 != s' fp/panel.tsv > fp/panel.tsv.tmp && mv fp/panel.tsv.tmp fp/panel.tsv
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$label" "$sha" "$(sha16 "$sp")" "$(printf '%s' "$row" | cut -f1)" "$(printf '%s' "$row" | cut -f2)" \
    "$(printf '%s' "$row" | cut -f3)" "$(date -u +%Y-%m-%d)" "$(sha16 "$tp")" "$(printf '%s' "$row" | cut -f4)" >> fp/panel.tsv
  [ -n "$image" ] || git -C repo worktree prune 2>/dev/null
  echo "written: $dir/results.tsv, fp/panel.tsv"
  info "Every DIVERGES and every REF-FAIL line is a row of fp/ledger.tsv naming that probe - the gate checks it. A probe the"
  info "reviewers of Trial QA could write and this panel did not is the residue: a second round on the thinnest axes is cheap."
}

# mutscan <PIN> [--max N] [--image <img>]      (--max 0 = every mutant; the gate's floor is 30)
#   Mutants of the REFERENCE, run against the current suite - free. Each one is solution.patch with
#   one hunk left out, or one added line changed (a comparison, a boolean, a constant, a dropped
#   call). A mutant the suite accepts is an implementation that differs from the reference and
#   passes: the wrong pass a Trial QA reviewer looks for, found before any solver writes it. Every survivor is a
#   ledger row carrying `mut:<id>` in its probe column - closed by a test (the next scan kills it),
#   or WATCH / UNFAIR with the measurement when no sentence reaches the difference.
#   Writes fp/mutants/ and fp/mutscan.tsv. Exit 0 none survived, 1 survivors, 3 not run.
# _mutone <mid> - one mutant, run by the mutscan worker pool (`xargs -P`, so bash 3.2 does without
#   `wait -n`). Context comes in the environment: MUT_PIN MUT_TP MUT_IMAGE MUT_BUDGET MUT_T0 MUT_N0 MUT_WS.
#   Writes fp/mutants/results/<mid>.row (the mutscan.tsv row + seconds) and prints one console line.
cmd__mutone() {
  local mid="$1" row kind file ln what line res total failed names msgs where result t1 t2 secs
  cd "$MUT_WS" || exit 1
  row=$(grep -m1 "^$mid"$'	' fp/mutants/index.tsv) || exit 0
  IFS=$'\t' read -r mid kind file ln what <<< "$row"
  t1=$(date +%s)
  line=$(OLYMPUS_RUN_TIMEOUT="$MUT_BUDGET" _replay_run "$MUT_PIN" "$MUT_WS/fp/mutants/$mid.patch" "$MUT_TP" "" new "$MUT_IMAGE" 0)
  t2=$(date +%s); secs=$((t2 - t1)); msgs=-
  IFS=$'\t' read -r res total failed names msgs where <<< "$line"
  case "$res" in
    # A report with fewer cases than the reference's control run, every one of them failed, is a harness's own
    # report of a build that did not compile (a synthetic "CompleteReports"-style case, apicurio-writehold,
    # Dec 2026: 15 of 36 mutants read killed(1/1) that way). A build failure is not a kill. Fewer cases with none
    # failed is a suite that accepted a mutant which lost cases: a survivor. Fewer cases with some passing is a
    # suite that ran and stopped part-way: a kill.
    ok) if [ -n "${MUT_N0:-}" ] && [ "$total" -lt "$MUT_N0" ] 2>/dev/null && [ "$failed" = "$total" ]; then
          result="nobuild($total of $MUT_N0 cases)"; names=-; msgs="the report holds fewer cases than the reference's control run and every one failed: the suite did not run"
        elif [ "$failed" = 0 ]; then
          result=SURVIVED
          if [ -n "${MUT_N0:-}" ] && [ "$total" -lt "$MUT_N0" ] 2>/dev/null; then msgs="the suite ran $total of the control's $MUT_N0 cases and failed none"; fi
        else result="killed($failed/$total)"; fi ;;
    # 0 test cases: the mutant does not compile (or tripped the harness).
    no-report) result="nobuild(no report)"; names=-; msgs=- ;;
    # the suite did not finish inside the budget: a hang (a loop bound flipped) is rejected by the
    # platform's own limit, so it is a kill - by the clock, not by an assertion (the `by` says so).
    timeout) result="killed(timeout)"; names=timeout; msgs="the suite did not finish in ${MUT_BUDGET}s (the reference took ${MUT_T0}s)" ;;
    *) result="invalid($res)"; names=-; msgs=- ;;
  esac
  mkdir -p fp/mutants/results
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$mid" "$kind" "$file" "$ln" "$what" "$result" "$names" "$msgs" "$secs" > "fp/mutants/results/$mid.row.tmp"
  mv "fp/mutants/results/$mid.row.tmp" "fp/mutants/results/$mid.row"
  case "$result" in
    SURVIVED)  printf 'SURVIVED %s  %-5s %s:%s  %s  (%ss)\n' "$mid" "$kind" "$file" "$ln" "$what" "$secs" ;;
    nobuild*)  printf 'nobuild  %s  %-5s %s:%s  %s  (%ss; not a kill; a hand mutant of this shape: mutadd)\n' "$mid" "$kind" "$file" "$ln" "$what" "$secs" ;;
    *)         printf 'killed   %s  %-5s %s:%s  %s  by %s  (%ss)\n' "$mid" "$kind" "$file" "$ln" "$(printf '%s' "$result" | cut -c1-40)" "$(printf '%s' "${msgs:-$names}" | cut -c1-140)" "$secs" ;;
  esac
}

# mutscan speed (2026-10-05): a 40-mutant scan ran the suite 41 times, one after another, with no
# time limit - a mutant that flips a loop bound hangs for as long as the harness lets it. Now: the
# mutants run on a worker pool (--jobs N; default half the cores, at most 6; OLYMPUS_MUTSCAN_JOBS),
# each inside a time budget measured off the control run (4x the reference's time + 30 s, at least
# 90 s; OLYMPUS_MUTSCAN_TIMEOUT overrides; a timeout is `killed(timeout)`), and a result whose inputs
# did not change (the mutant's bytes, test.patch, the pin, the mode, the control's case count) comes from fp/mutants/cache.tsv
# instead of a run - so the re-scan after `mutadd` runs the one new mutant (--fresh ignores it).
cmd_mutscan() {
  _fp_need
  local pin="" image="" max=40 jobs="${OLYMPUS_MUTSCAN_JOBS:-}" fresh=0 early=0 idarg="" a prev=""
  for a in "$@"; do
    case "$prev" in --image) image="$a"; prev=""; continue ;; --max) max="$a"; prev=""; continue ;; --jobs) jobs="$a"; prev=""; continue ;; --id) idarg="$a"; prev=""; continue ;; esac
    case "$a" in --image|--max|--jobs|--id) prev="$a" ;; --fresh) fresh=1 ;; --early) early=1 ;; -*) die "mutscan: unknown flag $a" ;; *) [ -z "$pin" ] && pin="$a" ;; esac
  done
  [ -n "$pin" ] || die "usage: olympus.sh mutscan <pinned-commit> [--max N] [--jobs N] [--fresh] [--image <img>] [--id <ID>] [--early]   (workspace root; needs ./repo)"
  [ -d repo ] && [ -f deliverables/test.patch ] && [ -f deliverables/solution.patch ] || die "needs ./repo, deliverables/test.patch and deliverables/solution.patch"
  # The user's order (2026-10-28), re-aimed 2026-11-17: the long scan runs only once the rollout gate is
  # reached (the checks green - where HUMAN REVIEW stood). The quality loop changes test.patch and
  # solution.patch, and every scan before it was scanned on other bytes. pregate reads the scan as deferred
  # before the gate and requires it from there on.
  if [ "$early" != 1 ] && [ "${OLYMPUS_MUTSCAN_EARLY:-0}" != 1 ]; then
    local wid; wid=$(_ws_id "$idarg")
    [ -n "$wid" ] || die "mutscan runs once the rollout gate is reached (the user's order, 2026-10-28: the checks green), and this workspace names no problem: pass --id <ID> (or set OLYMPUS_ID; push and pregate write fp/problem-id). --early scans before the gate anyway."
    local hrline hrc=0; hrline=$(_hr_reached "$wid") || hrc=$?
    [ "$hrc" != 3 ] || die "mutscan refused: the board of $wid could not be read (the gate stopped before it printed a state), so it is not known whether the rollout gate is reached. olympus.sh gate $wid shows the error; then again. --early scans before the gate anyway."
    if [ "$hrc" != 0 ]; then
      die "mutscan refused: $wid has not reached the rollout gate (${hrline:-no STATE line}). The scan runs once the checks are green, before the first batch (the user's order, 2026-10-28). --early scans before the gate anyway."
    fi
    info "the rollout gate is reached on $wid (${hrline:-}): scanning."
  fi
  if [ -z "$jobs" ]; then
    jobs=$(( $(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4) / 2 )); [ "$jobs" -lt 1 ] && jobs=1; [ "$jobs" -gt 6 ] && jobs=6
  fi
  local tp sp line res total failed names msgs where mid kind file ln what result n=0 surv=0 nobuild=0 timeouts=0 cached=0 out=fp/mutscan.tsv
  local t0 t_start t_end budget key tph cache=fp/mutants/cache.tsv ws; ws="$(pwd)"
  tp="$ws/deliverables/test.patch"; sp="$ws/deliverables/solution.patch"
  t_start=$(date +%s)
  line=$(_replay_run "$pin" "$sp" "$tp" "" new "$image" 0)
  t0=$(( $(date +%s) - t_start )); [ "$t0" -lt 1 ] && t0=1
  IFS=$'\t' read -r res total failed names msgs where <<< "$line"
  if [ "$res" != ok ] || [ "$failed" != 0 ]; then
    printf 'CONTROL reference  %s  new %s/%s fail\n' "$res" "$failed" "$total"
    warn "MUTSCAN SKIPPED: the reference does not read green here (--image <built image>). This is not a verdict."
    return 3
  fi
  local n0="$total"   # the control's case count: a mutant whose report holds fewer ran no suite (nobuild)
  if [ -n "${OLYMPUS_MUTSCAN_TIMEOUT:-}" ]; then budget="$OLYMPUS_MUTSCAN_TIMEOUT"; else budget=$(( 4 * t0 + 30 )); [ "$budget" -lt 90 ] && budget=90; fi
  printf 'CONTROL reference       new 0/%s fail  (%ss; budget per mutant %ss; %s worker(s))\n' "$total" "$t0" "$budget" "$jobs"
  mkdir -p fp/mutants
  python3 "$(fpwall_py)" mutgen --repo repo --pin "$pin" --solution "$sp" --out fp/mutants --max "$max" || die "mutscan: no mutant could be generated"
  rm -rf fp/mutants/results; mkdir -p fp/mutants/results
  tph=$(sha16 "$tp")
  # the cache: key = the mutant's bytes | test.patch | pin | mode | n<the control's case count>. Timeouts and invalid rows are never cached.
  [ -f "$cache" ] || printf '# key\tresult\tfailing\tmessages\tsecs\n' > "$cache"
  local todo=""
  while IFS=$'\t' read -r -u 3 mid kind file ln what; do
    case "$mid" in \#*|"") continue ;; esac
    n=$((n+1))
    key="$(sha16 "fp/mutants/$mid.patch")|$tph|${pin:0:12}|${image:-host}|n$n0"
    if [ "$fresh" = 0 ] && line=$(grep -F -m1 "$key"$'	' "$cache" 2>/dev/null) && [ -n "$line" ]; then
      IFS=$'\t' read -r key result names msgs secs <<< "$line"
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$mid" "$kind" "$file" "$ln" "$what" "$result" "$names" "$msgs" "cache" > "fp/mutants/results/$mid.row"
      printf 'cached   %s  %-5s %s:%s  %s  %s\n' "$mid" "$kind" "$file" "$ln" "$(printf '%s' "$result" | cut -c1-40)" "$(printf '%s' "$what" | cut -c1-60)"
      cached=$((cached+1)); continue
    fi
    todo="$todo$mid
"
  done 3< fp/mutants/index.tsv
  if [ -n "$todo" ]; then
    local self="$0"; [ -f "$self" ] || self="$(_script_dir)/$(basename "$0")"
    printf '%s' "$todo" | MUT_PIN="$pin" MUT_TP="$tp" MUT_IMAGE="$image" MUT_BUDGET="$budget" MUT_T0="$t0" MUT_N0="$n0" MUT_WS="$ws" \
      xargs -P "$jobs" -n 1 bash "$self" _mutone
  fi
  {
    printf '# mutscan %s  solution %s  test.patch %s  mode %s  max %s  control ok  %s  jobs %s  budget %ss  cached %s\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$(sha16 "$sp")" "$tph" "${image:-host}" "$max" "$(grep -m1 '^# possible ' fp/mutants/index.tsv | cut -c3-)" "$jobs" "$budget" "$cached"
    printf '# mid\tkind\tfile\tline\twhat\tresult\tfailing\tmessages\n'
  } > "$out"
  # merge in index order; the rows lose their seconds column, the cache gains the new ones
  while IFS=$'\t' read -r -u 3 mid kind file ln what; do
    case "$mid" in \#*|"") continue ;; esac
    if [ -f "fp/mutants/results/$mid.row" ]; then
      line=$(cat "fp/mutants/results/$mid.row")
      IFS=$'\t' read -r mid kind file ln what result names msgs secs <<< "$line"
    else result="invalid(no result: the worker did not finish)"; names=-; msgs=-; secs=-; fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$mid" "$kind" "$file" "$ln" "$what" "$result" "$names" "$msgs" >> "$out"
    case "$result" in SURVIVED) surv=$((surv+1)) ;; nobuild*) nobuild=$((nobuild+1)) ;; "killed(timeout)") timeouts=$((timeouts+1)) ;; esac
    case "$result" in
      invalid*|"killed(timeout)") ;;
      *) [ "$secs" = cache ] || printf '%s\t%s\t%s\t%s\t%s\n' "$(sha16 "fp/mutants/$mid.patch")|$tph|${pin:0:12}|${image:-host}|n$n0" "$result" "$names" "$msgs" "$secs" >> "$cache" ;;
    esac
  done 3< fp/mutants/index.tsv
  git -C repo worktree prune 2>/dev/null
  t_end=$(date +%s)
  echo
  echo "mutscan: $n mutant(s) in $(( (t_end - t_start) / 60 ))m$(( (t_end - t_start) % 60 ))s on $jobs worker(s) (control ${t0}s, budget ${budget}s): $surv survived, $nobuild did not build (not counted), $timeouts timed out (killed by the clock), $cached from the cache.  Written: $out, fp/mutants/"
  if [ "$surv" -gt 0 ]; then
    warn "Each survivor is an implementation that differs from the reference and passes. For each: does a sentence reach the"
    warn "difference? yes -> a row in an existing test, then re-scan; no -> delete the behaviour from the reference, or WATCH"
    warn "with the measurement. The row carries mut:<id> in its probe column; both gates check it."
    return 1
  fi
}

# mutadd <name> <patch> — a hand-written mutant of the reference: a shape mutgen cannot produce (a
#   design bug, a review finding written as code, a nobuild mutant redone so it compiles). The
#   patch is the WHOLE wrong tree as a diff against the pin, like solution.patch. Kept in
#   fp/mutants/ as m<sha6>.patch with a `hand` row in index.tsv; mutgen keeps hand rows when it
#   regenerates, and mutscan runs them with the rest. Prints the id a ledger row names as mut:<id>.
cmd_mutadd() {
  _fp_need
  local name="${1:-}" patch="${2:-}" mid file idx=fp/mutants/index.tsv
  [ -n "$name" ] && [ -n "$patch" ] || die "usage: olympus.sh mutadd <name> <patch>   (workspace root; the patch is the whole wrong tree against the pin)"
  [ -s "$patch" ] || die "mutadd: no such patch, or empty: $patch"
  grep -q '^+++ b/' "$patch" || die "mutadd: $patch is not a git diff (no '+++ b/' line)"
  mkdir -p fp/mutants
  mid="m$(python3 -c 'import sys, hashlib; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest()[:6])' "$patch")"
  file=$(grep -m1 '^+++ b/' "$patch" | sed 's|^+++ b/||')
  [ -f "$idx" ] || printf '# possible 0\n# mid\tkind\tfile\tline\twhat\n' > "$idx"
  if grep -q "^$mid	" "$idx"; then echo "$mid is already in $idx: $(grep "^$mid	" "$idx" | cut -f5)"; return 0; fi
  cp "$patch" "fp/mutants/$mid.patch"
  printf '%s\thand\t%s\t-\t%s\n' "$mid" "$file" "$(printf '%s' "$name" | tr '\t' ' ')" >> "$idx"
  echo "$mid  hand  $file  $name  -> fp/mutants/$mid.patch, a row of $idx.  Next: olympus.sh mutscan <PIN>"
}

# repeat <PIN> [--n N] [--base] [--image <img>] — determinism and the harness matrix, local, free.
#   The reference with the suite N times (default 5): each run 0 failed of one same total. The pin
#   alone in `new`: every test red (a test green at the pin tests nothing). With --image three more
#   reference runs: starved (--cpus 0.5 --shm-size 1m), uid 4242 and uid 0. With --base, `base`
#   on the pin and on the reference (green both). Also reads both patches for an added EMPTY file
#   (what Docker leaves on the host when a file is mounted inside a mounted directory) and for a
#   test.sh added without its exec bit. Writes fp/repeat.tsv; the pregate requires it on these
#   bytes. Exit 0 every row conforms, 1 otherwise.
cmd_repeat() {
  _fp_need
  local pin="" image="" n=5 base=0 a prev="" tp sp i line res total failed names msgs where out=fp/repeat.tsv bad=0 ref_total="" rows=0 kind pf path imgonly=0
  for a in "$@"; do
    case "$prev" in --image) image="$a"; prev=""; continue ;; --n) n="$a"; prev=""; continue ;; esac
    case "$a" in --image|--n) prev="$a" ;; --base) base=1 ;; -*) die "repeat: unknown flag $a" ;; *) [ -z "$pin" ] && pin="$a" ;; esac
  done
  [ -n "$pin" ] || die "usage: olympus.sh repeat <pinned-commit> [--n N] [--base] [--image <img>]   (workspace root)"
  [ -f deliverables/test.patch ] && [ -f deliverables/solution.patch ] || die "needs deliverables/test.patch and deliverables/solution.patch"
  [ -n "$image" ] || [ -d repo ] || die "needs ./repo (or --image <img>)"
  [ "$n" -ge 1 ] 2>/dev/null || die "repeat: --n wants a number >= 1"
  tp="$(pwd)/deliverables/test.patch"; sp="$(pwd)/deliverables/solution.patch"
  mkdir -p fp
  {
    printf '# repeat %s  test.patch %s  solution %s  mode %s  n %s  base %s\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$(sha16 "$tp")" "$(sha16 "$sp")" "${image:-host}" "$n" "$( [ "$base" = 1 ] && echo yes || echo no )"
    printf '# label\twant\tapply\ttotal\tfailed\tfailing\tmessages\n'
  } > "$out"
  _repeat_row() {  # <label> <want: green|red> <agent patch|""> <mode>
    local label="$1" want="$2" ap="$3" mode="$4" ok=1
    line=$(_replay_run "$pin" "$ap" "$tp" "" "$mode" "$image" 0)
    IFS=$'\t' read -r res total failed names msgs where <<< "$line"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$label" "$want" "$res" "$total" "$failed" "$names" "$msgs" >> "$out"
    rows=$((rows+1))
    if [ "$res" != ok ]; then ok=0
    elif [ "$want" = green ]; then
      [ "$failed" = 0 ] || ok=0
      if [ "$mode" = new ]; then
        if [ -z "$ref_total" ]; then ref_total="$total"; elif [ "$total" != "$ref_total" ]; then ok=0; fi
      fi
    else
      [ "$total" -gt 0 ] 2>/dev/null && [ "$failed" = "$total" ] || ok=0
    fi
    if [ "$ok" = 1 ]; then printf 'ok      %-16s %-5s %s/%s fail\n' "$label" "$mode" "$failed" "$total"
    else bad=$((bad+1)); printf 'BAD     %-16s %-5s %s %s/%s fail, wanted %s: %s\n' "$label" "$mode" "$res" "$failed" "$total" "$want" "$(printf '%s' "${msgs:-$names}" | cut -c1-200)"
      case "$res" in agent-patch|test-patch|probes-patch) if [ -n "$image" ]; then _repeat_apply_note "${OLYMPUS_DOCKER_UID:-1000:1000}"; fi ;; esac; fi
  }
  # A patch that does not apply in --image mode as a uid that cannot write /app (gVisor #13688, 8 Dec 2026: the
  # image's /app was uid 1000 mode 755, so the uid 4242 arm failed at patch apply). The platform applies the
  # patches as a user that can write /app, so that row is the harness, not the tests: it stays BAD here, and
  # the line names the remedy. Only /app's own mode is read: a uid that can write /app but not a subdirectory the
  # patch touches gets no note (rerun that row by hand with OLYMPUS_DOCKER_UID set and read the apply error).
  _repeat_apply_note() {  # <uid:gid>
    local u="${1%%:*}" g="${1#*:}" st o og m w=0 rw
    st=$(docker run --rm --network none -u 0:0 --entrypoint stat "$image" -c '%u %g %a' /app 2>/dev/null </dev/null) || st=""
    read -r o og m <<< "$st"
    case "$o:$og:$m" in :*|*::*|*:|*[!0-9:]*) [ "$label" = uid4242 ] || return 0
      printf '        %s: the patch did not apply and /app could not be read in %s. If uid %s cannot write /app there, this row is the image, not the tests (the platform applies patches as a user that can write /app): rerun on a harness-only image built FROM it with chmod -R a+rwX /app (the Dockerfile stays frozen).\n' "$label" "$image" "$u"; return 0 ;; esac
    m=$(printf '%03d' "$((10#$m % 1000))")
    if [ "$u" = 0 ]; then w=1; elif [ "$u" = "$o" ]; then w=$(( ${m:0:1} & 2 )); elif [ "$g" = "$og" ]; then w=$(( ${m:1:1} & 2 )); else w=$(( ${m:2:1} & 2 )); fi
    [ "$w" = 0 ] || return 0
    imgonly=$((imgonly+1))
    rw="${image%%@*}"; case "${rw##*/}" in *:*) rw="$rw-rw" ;; *) rw="$rw:rw" ;; esac
    printf '        %s: uid %s cannot write /app in %s (owner uid %s, mode %s), so the patch could not be applied: the image, not the tests. The platform applies patches as a user that can write /app. Remedy: a harness-only image built FROM it, the Dockerfile stays frozen:\n' "$label" "$u" "$image" "$o" "$m"
    printf "          printf 'FROM %s\\\\nRUN chmod -R a+rwX /app\\\\n' | docker build -t %s -   then   olympus.sh repeat %s --image %s\n" "$image" "$rw" "$pin" "$rw"
  }
  for i in $(seq 1 "$n"); do _repeat_row "reference-$i" green "$sp" new; done
  _repeat_row pin-new red "" new
  if [ "$base" = 1 ]; then _repeat_row pin-base green "" base; _repeat_row reference-base green "$sp" base; fi
  if [ -n "$image" ]; then
    OLYMPUS_DOCKER_OPTS="--cpus 0.5 --shm-size 1m"; _repeat_row starved green "$sp" new; unset OLYMPUS_DOCKER_OPTS
    OLYMPUS_DOCKER_UID=4242:4242; _repeat_row uid4242 green "$sp" new
    OLYMPUS_DOCKER_UID=0:0;       _repeat_row uid0 green "$sp" new; unset OLYMPUS_DOCKER_UID
  else
    info "host mode: the starved, uid 4242 and uid 0 runs need --image <built image>; the platform runs as a uid with no passwd entry."
  fi
  [ -n "$image" ] || git -C repo worktree prune 2>/dev/null
  # junk and mode bits: an empty added file is what Docker leaves behind when a file is mounted
  # inside a mounted directory; a test.sh added as 100644 cannot be executed by the harness.
  while IFS=$'\t' read -r kind pf path; do
    [ -n "$kind" ] || continue
    case "$kind" in
      JUNK)   warn "$(basename "$pf") adds an EMPTY file: $path (a Docker mount placeholder? delete it and rebuild the patch; an intended empty file is fine)" ;;
      NOEXEC) bad=$((bad+1)); printf 'BAD     %-16s %s adds %s without its exec bit (new file mode 100644)\n' exec-bit "$(basename "$pf")" "$path"
              printf 'exec-bit\tgreen\tmode-100644\t-\t-\t%s\t-\n' "$path" >> "$out" ;;
    esac
  done < <(python3 - "$tp" "$sp" <<'PY'
import sys, re
for p in sys.argv[1:]:
    t = open(p, encoding="utf-8", errors="replace").read()
    for m in re.finditer(r"^diff --git a/(\S+) b/(\S+)\n(.*?)(?=^diff --git |\Z)", t, re.S | re.M):
        path, body = m.group(2), m.group(3)
        if re.search(r"^new file mode", body, re.M) and "@@" not in body:
            print("JUNK\t%s\t%s" % (p, path))
        if re.search(r"^new file mode 100644", body, re.M) and re.search(r"(^|/)test\.sh$", path):
            print("NOEXEC\t%s\t%s" % (p, path))
PY
)
  echo
  echo "repeat: $rows run(s), $bad bad.  Written: $out"
  if [ "$bad" -gt 0 ] && [ "$bad" = "$imgonly" ]; then
    warn "Every BAD row is a uid that cannot write /app in the image (above): the harness, not the tests. Rerun on the"
    warn "harness-only image named above; the pregate reads fp/repeat.tsv from that run."
    return 1
  elif [ "$bad" -gt 0 ]; then
    warn "A reference run that is not green, two runs with different totals, or a pin run with a green test: the suite is"
    warn "not deterministic, or a test does not test. Hammer the flaky test alone (20 runs); fix it before any batch."
    return 1
  fi
}

# fpreport — the report, read from the files the commands wrote and never from memory: every
#   mutant and wrong design with CAUGHT / SURVIVED / EQUIVALENT / NOBUILD and the test that catches
#   it, the correct second design, the replays per run with the projected pass rate (harness rows
#   left out), the repeat and matrix rows, every ledger closure. Markdown on stdout, for
#   handoff.md. What the files do not hold is printed as "not verified", never claimed.
cmd_fpreport() {
  _fp_need
  python3 "$(fpwall_py)" report --ws .
}

# ledger-sync <ID> — what the platform has already said, written into the ledger by a command
# and not from memory - free reads only. Every fairness coverage suggestion and partly covered
# requirement (TRIAGE); and the Trial QA report. Since late Nov 2026 (InvokeAI #10056) that is
# resultSummary.authorReport (blocking: OPEN; not blocking: TRIAGE) plus each run's ruling in the runs
# view (runs[].verdict: FAIL_FALSE_PASS flags the run; a live ruling OPEN, an earlier round's TRIAGE).
# The older object: every wrong pass (a FALSE_POSITIVE trial: OPEN,
# the run flagged), every unfair fail (a FALSE_NEGATIVE trial: OPEN), every finding (blocking:
# OPEN; not blocking: TRIAGE), every unfair test ruling (OPEN). A list-shaped report of the pre-v4
# FP check on an old problem is still read (judges, adjudications). OPEN and TRIAGE block both
# gates until they are closed or measured. The patches of the runs a verdict flagged are kept in
# fp/flagged/ and must stay red on every later suite.
cmd_ledger_sync() {
  need_id "${1:-}"; _fp_need
  local id="$1" f fpj="/tmp/olympus-trialqa-$1.json" rf="/tmp/olympus-runs-$1.json" out run
  f=$(snap "$id") || return 1
  mkdir -p fp
  _cli runs view "$id" --json > "$rf" 2>/dev/null || die "ledger-sync: the runs view (and the Trial QA record in it) could not be read"
  _tq_record "$id" "$rf" > "$fpj"
  jq -e . "$fpj" >/dev/null 2>&1 || die "ledger-sync: the Trial QA record is not JSON ($fpj)"
  out=$(python3 "$(fpwall_py)" ledgersync --ledger fp/ledger.tsv --snapshot "$f" --fp "$fpj" --runs "$rf" \
        --desc deliverables/Description.md --tests deliverables/test.patch --solution deliverables/solution.patch) || die "ledger-sync failed"
  printf '%s\n' "$out" | grep -v '^FLAGGED'
  for run in $(printf '%s\n' "$out" | awk -F'\t' '$1 == "FLAGGED" { print $2 }'); do
    mkdir -p fp/flagged
    [ -s "fp/flagged/$run.patch" ] && continue
    _cli runs artifact "$id" "$run" --key solutionPatch > "fp/flagged/$run.patch.tmp" 2>/dev/null
    if [ -s "fp/flagged/$run.patch.tmp" ]; then mv "fp/flagged/$run.patch.tmp" "fp/flagged/$run.patch"; echo "flagged patch kept: fp/flagged/$run.patch"
    else rm -f "fp/flagged/$run.patch.tmp"; warn "flagged run $run: no solutionPatch artifact - copy it by hand into fp/flagged/"; fi
  done
}

# pregate — THE GATE BEFORE ANY BATCH OR RE-EVAL, free. Trial QA reviews every graded run of a
# batch, so what can be known before the solvers run is known before they run: every sentence has
# its twelve cells, the ledger holds nothing OPEN or untriaged, the reference's mutants are dead or
# explained, every patch ever flagged is still red, at least three candidate patches were seen
# (blind local solvers, or the platform's earlier runs replayed with --all), and every one that
# passes or comes within three tests of passing went through probe-run. Exit 0 GO, 1 NO-GO.
cmd_pregate() {
  need_id "${1:-}"; _fp_need
  local id="$1" co=()
  [ "${2:-}" = --cohort ] && co=(--cohort)
  if ! ( cmd_ledger_sync "$id" ) >/dev/null 2>&1; then
    echo "PREGATE: NO-GO - ledger-sync could not read the platform (the board or the Trial QA record), so what it has already said is not in the ledger. olympus.sh ledger-sync $id prints why."
    return 1
  fi
  _ws_id_record "$id"
  # The mutant scan runs once the rollout gate is reached (the user's order, 2026-10-28, re-aimed 2026-11-17: the
  # checks green, where HUMAN REVIEW used to stand): before it the gate reads the scan as deferred, not as a
  # finding; from there on it is required on these bytes.
  local defer=() hrc=0; _hr_reached "$id" >/dev/null 2>&1 || hrc=$?
  if [ "$hrc" = 3 ]; then
    echo "PREGATE: NO-GO - the board could not be read (the gate stopped before it printed a state), so it is not known whether the checks are green: nothing is waived, and nothing is fired, on a board that was not read. olympus.sh gate $id shows the error; then run this again."
    return 1
  fi
  if [ "$hrc" != 0 ]; then defer=(--mutscan-deferred); info "before the rollout gate: the mutant scan is deferred until the checks are green (fp/mutscan.tsv is judged when it exists)"; fi
  python3 "$(fpwall_py)" gate --mode pre --ws . ${co[@]+"${co[@]}"} ${defer[@]+"${defer[@]}"} && return 0
  warn "Closing order for every finding: the test, folded as a row into an existing one; when the replay predicts zero solves,"
  warn "align the reference, cut the family whole, narrow the sentence, or 2hld. Nothing is fired over a known hole."
  warn "No correct second design -> fp/alt/<name>.patch, then replay-local <PIN> fp/alt. No fp/repeat.tsv on these bytes -> repeat <PIN>."
  warn "A TRIAGE? row names nothing in this task: confirm it (TRIAGE) or close it foreign:<the terms>."
  return 1
}

# trialqa-gate (alias: fpgate) — THE GATE BEFORE THE 30-TOKEN SPEND, free and local. GO only when:
#   the plan is FULL (every row of the bar passes, nothing in flight);
#   the platform's runRuleWaitsOn is null;
#   every live solve went through probe-run on these bytes (three judges, the twelve axes, every
#   sentence, results signed by the run) and every divergence it printed is a ledger row; the
#   ledger holds nothing OPEN or untriaged and every CLOSED row proves itself; the mutants are dead
#   or explained; the grid has no empty cell; every flagged patch is still red (the wrong-pass
#   half: the existing wall, unchanged);
#   failmap shows no UNGROUNDED failed test (the unfair-fail half).
# When Trial QA reads passed_with_warnings the gate is skipped: the re-run is free and reviews only
# what is left. Exit 0 GO, 1 NO-GO.
cmd_trialqa_gate() {
  need_id "${1:-}"
  local id="$1" rf="/tmp/olympus-runs-$1.json" live run subj rc j tqj tq waits p_act pstate pbatches ptokens pwhy pkind
  _cli runs view "$id" --json > "$rf" 2>/dev/null || die "runs view failed"
  j=$(_bar "$rf"); tqj=$(_tq_record "$id" "$rf")
  tq=$(printf '%s' "$tqj" | jq -r '.state // "not_run"' 2>/dev/null || echo not_run)
  if [ "$tq" = passed_with_warnings ]; then
    echo "TRIALQA-GATE: GO - Trial QA reads passed_with_warnings (ONE_MORE_RUN): the gate is skipped. The re-run carries no charge, keeps every review it has and reviews only what is left."
    echo "-> olympus.sh trialqa-run $id   (the user fires it: report it, then wait)"; return 0
  fi
  case "$tq" in
    running|pending|requested)
      echo "TRIALQA-GATE: NO-GO - Trial QA is already running: olympus.sh trialqa-wait $id. A check in flight protects nothing: a push stales it."; return 1 ;;
    passed)
      if [ "$(printf '%s' "$tqj" | jq -r '.runsChangedSinceCheck // false' 2>/dev/null)" != true ]; then
        echo "TRIALQA-GATE: NO-GO - nothing to fire: Trial QA has passed on these runs. olympus.sh submit $id"; return 1
      fi ;;
  esac
  p_act=$(printf '%s' "$j" | jq -r '.inFlight // 0' 2>/dev/null || echo 0)
  [ "${p_act:-0}" -gt 0 ] && { echo "TRIALQA-GATE: NO-GO - $p_act run(s) still in flight: olympus.sh rollouts-wait $id first (new rollouts stale Trial QA)."; return 1; }
  IFS='|' read -r pstate pbatches ptokens pwhy pkind <<< "$(_plan_fields "$j")"
  if [ "$pstate" != FULL ]; then
    echo "TRIALQA-GATE: NO-GO - the bar is not met ($pstate: $pwhy). Trial QA opens once Orion has its four rollouts, one run on Orion or Vega solves it, and every agent row passes: olympus.sh gate $id."
    return 1
  fi
  waits=$(printf '%s' "$tqj" | jq -r '.runRuleWaitsOn // empty' 2>/dev/null)
  [ -n "$waits" ] && { echo "TRIALQA-GATE: NO-GO - the platform still waits on: $waits"; return 1; }
  _fp_need
  live=$(jq -r '(.runs // []) | map(select((.stale // false)|not) | select((.scratched // false)|not)
                 | select((.verdict // .output.verdict // "") | test("^PASS_(LEGITIMATE|VERIFIED|UNVERIFIED)$"))) | .[] | (.id|tostring)' "$rf")
  if ! ( cmd_ledger_sync "$id" ) >/dev/null 2>&1; then
    echo "TRIALQA-GATE: NO-GO - ledger-sync could not read the platform (the board or the Trial QA record), so what it has already said is not in the ledger. olympus.sh ledger-sync $id prints why."
    return 1
  fi
  # the unfair-fail half reads the testLog cache `closest` and `failmap` use: fill it for every live run
  _nearmiss_scan "$id" "$rf" 0 all
  subj=$(mktemp "${TMPDIR:-/tmp}/fpgate.XXXXXX") || die "trialqa-gate: cannot create a temporary file"
  [ -f "$subj" ] || die "trialqa-gate: cannot create a temporary file"
  for run in $live; do printf 'run %s\tfp/patches/%s.patch\n' "${run:0:14}" "$run" >> "$subj"; done
  python3 "$(fpwall_py)" gate --mode fp --ws . --subjects "$subj" --runs "$rf" --cache "$(_nearmiss_file)"; rc=$?
  rm -f "$subj"
  if [ "$rc" != 0 ]; then
    warn "A missing patch file -> olympus.sh replay $id <PIN>. An unpanelled solve -> write its probes, then olympus.sh probe-run."
    warn "Closing a row: the test (red at the pin, red on the flagged patch - the replay shows it -, green on the reference);"
    warn "zero predicted solves -> align the reference, cut the family whole, or 2hld. An UNGROUNDED failed test -> state the"
    warn "requirement or relax the test (olympus.sh failmap $id). A Trial QA already in flight protects nothing: push the closure, the push stales it."
    return 1
  fi
  echo "-> olympus.sh trialqa-run $id   (the user fires it: report it and the price, then wait)"
}

# trialqa-run (alias: fp-run) — the only sanctioned way to fire Trial QA: the gate, then the trigger
# (fpReview.requestFpCheck). --override fires over a NO-GO and is the user's word only, in this
# session, after the OPEN rows and the runs they name were shown.
cmd_trialqa_run() {
  need_id "${1:-}"
  local id="$1"; shift || true
  # The trigger runs trialqa-gate itself (prechecks.mjs), so there is no way to it around the gate.
  # --override asks for the user's word (_user_word's rule, on the node side).
  node "$(prechecks_mjs)" trialqa-run "$id" "$@"
}

# submit — the last command of a drive (2026-11-17): olympus problems submit, behind three guards -
# readiness.canSubmit is true, Trial QA reads passed (not passed_with_warnings), nothing is in
# flight. Submitting locks the submission for editing, and accepts and pays it right away once
# Trial QA has passed: nobody reviews it afterwards. The user's call: once the guards pass it still
# needs the user's own sentence (_user_word below), as it has since the command was added (UPDATE.md
# items 47 and 49). After it nothing fires.
cmd_submit() {
  need_id "${1:-}"
  [ "$#" -le 1 ] || die "submit takes the problem id and nothing else ('$2' was given): nothing was sent. This skill's submit passes no option on to the CLI - a submission with --include-coauthorship or --as is the user's own to make (the page, or \`shipd problems submit\` in their terminal)."
  local id="$1" f rf="/tmp/olympus-runs-$1.json" pj pstatus rstate cansubmit tq keys act
  pj=$(_cli problems view "$id" --json 2>/dev/null) || die "problems view failed (auth? bad ID?)"
  printf '%s' "$pj" | jq -e 'type=="object" and (.status|type)=="string"' >/dev/null 2>&1 || die "submit refused: the problem could not be read, so it is not known whether it is already submitted or being verified. olympus.sh auth, then again."
  pstatus=$(printf '%s' "$pj" | jq -r '.status // "-"' 2>/dev/null || echo -); rstate=$(printf '%s' "$pj" | jq -r '.latestVersion.reviewState // "-"' 2>/dev/null || echo -)
  if _is_done "$pstatus" "$rstate"; then echo "SUBMIT: nothing to do - the problem already reads status=$pstatus state=$rstate (DONE)."; return 0; fi
  # a submission the platform is still verifying is not sent a second time
  local sv svs; sv=$(_submit_verify "$pj" "$id"); svs=$(_sv_summary "$sv"); [ "$svs" = "-" ] && svs=""
  case "$(_sv_kind "$sv")" in
    verifying) echo "SUBMIT: nothing sent - the platform is already verifying a submission of $id (step $(_sv_field "$sv" 2), $(_sv_field "$sv" 4) min so far; it says 10 to 40 minutes and submits by itself when the verification passes). Push nothing, edit nothing, and do not submit again."
               echo "NEXT: olympus.sh gate $id      (in a few minutes: SUBMIT (verifying) until it finishes; then DONE - or the verification's failure, to tell the user)"; return 0 ;;
    unknown)   die "submit refused: the platform's verification of an earlier submission reads '${sv%%|*}', a status this skill does not know. Nothing was sent; tell the user what it reads (olympus.sh gate $id)." ;;
    failed)    warn "the last submission FAILED the platform's verification (${svs:-the reference solution did not pass on the rebuilt delivery environment}) and the draft has not changed since: submitting again verifies the same bytes. Say this to the user before asking for their word." ;;
    errored)   info "the last submission's verification could not complete (${svs:-an infrastructure error}): this submit retries it." ;;
  esac
  f=$(snap "$id") || exit 1
  _cli runs view "$id" --json > "$rf" 2>/dev/null || die "runs view failed"
  cansubmit=$(jq -r '(.checks.readiness // .readiness).canSubmit // false' "$f" 2>/dev/null)
  tq=$(_tq_record "$id" "$rf" | jq -r '.state // "not_run"' 2>/dev/null || echo not_run)
  keys=$(jq -r '[(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select(.value.status=="pending" or .value.status=="queued" or .value.status=="running") | .key] | join(" ")' "$f" 2>/dev/null)
  act=$(jq '[(.runs // [])[] | select((.scratched // false)|not) | select(.status=="pending" or .status=="running" or .status=="queued")] | length' "$rf" 2>/dev/null || echo 0)
  if [ "$tq" = passed_with_warnings ]; then die "submit refused: Trial QA reads passed_with_warnings, which is not a pass for submit. One more run first (no charge; the user fires it): olympus.sh trialqa-run $id"; fi
  [ "$tq" = passed ] || die "submit refused: Trial QA reads '$tq', not 'passed'. You can submit only once Trial QA has passed: olympus.sh trialqa-verdict $id"
  [ "$cansubmit" = true ] || die "submit refused: readiness.canSubmit is not true. olympus.sh readiness $id shows the row that blocks it."
  if [ -n "$keys" ] || [ "${act:-0}" != 0 ]; then die "submit refused: something is in flight (checks: [${keys}]; runs: ${act:-0}). Wait for it: olympus.sh tick $id"; fi
  info "submit: Trial QA passed, canSubmit is true, nothing is in flight. Submitting locks the submission for editing and accepts and pays it right away - nobody reviews it afterwards. It is the user's call in this skill."
  if [ "$(_source)" = web ]; then
    echo "READY TO SUBMIT: Trial QA passed, canSubmit is true, nothing is in flight."
    echo "Submit is the user's own click - this skill never clicks Submit or Lock Version. Tell the user to press Submit on:"
    echo "  $(_web_url "$id")"
    echo "NEXT: after their click, olympus.sh gate $id reads DONE - write the run summary"
    return 0
  fi
  _user_word "submit $id (terminal: it locks the version, accepts and pays)" "$id"
  local sj so home nonce
  home="${OLYMPUS_WEB_HOME:-$HOME/.olympus-web}/$id"; mkdir -p "$home"
  nonce="$(date +%s)-$$-$RANDOM$RANDOM"; ( umask 077; printf '%s\n' "$nonce" > "$home/submit-ok" )
  sj=$(OLYMPUS_SUBMIT_OK="$nonce" _cli problems submit "$id" --json) || { rm -f "$home/submit-ok"; die "problems submit failed or was refused (the platform's reason is above). Whether anything was submitted: olympus.sh gate $id"; }
  rm -f "$home/submit-ok"
  so=$(printf '%s' "$sj" | jq -r '.outcome // "-"' 2>/dev/null || echo -)
  case "$so" in
    submitted)
      _cli problems view "$id" --json 2>/dev/null | jq -r '"submitted: status=\(.status // "-")  state=\(.latestVersion.reviewState // "-")  locked=\(.latestVersion.isLocked // false)"' 2>/dev/null || warn "the status could not be read back: olympus.sh gate $id"
      echo "NEXT: olympus.sh gate $id      (it reads DONE; after submit nothing fires and nothing is pushed - write the run summary)" ;;
    verifying)
      echo "NOT SUBMITTED YET: the platform started its own verification of the submission (it rebuilds and re-checks what was submitted) and submits only when that passes."
      echo "  Push NOTHING and edit nothing meanwhile: editing the draft cancels the pending submission. Do not run submit again."
      echo "NEXT: olympus.sh gate $id      (SUBMIT (verifying) until it finishes; then DONE - or the verification's failure, to tell the user)" ;;
    *)
      printf '%s\n' "$sj" | head -12
      echo "SUBMIT: the CLI's answer above is not one this skill knows (outcome '$so'). Do not run submit again: olympus.sh gate $id says where the problem stands; tell the user." ;;
  esac
}

# reeval-gate — what reeval-run (prechecks.mjs) runs before it fires: a prediction on these bytes
# (replay --all), then the pregate over every predicted pass.
cmd_reeval_gate() {
  need_id "${1:-}"; _fp_need
  local id="$1"
  { grep -q 'scope all' fp/replay.tsv 2>/dev/null && grep -q "test.patch $(sha16 deliverables/test.patch) " fp/replay.tsv; } || {
    echo "REEVAL-GATE: NO-GO - no prediction on these bytes. olympus.sh replay $id <PIN> --all, then probe-run every patch that passes or fails 3 tests or fewer."
    return 1; }
  cmd_pregate "$id"
}

cmd_patchscope() {
  local pin="${1:-}" patch="${2:-deliverables/test.patch}"
  [ -n "$pin" ] || die "usage: olympus.sh patchscope <pinned-commit> [test.patch]"
  [ -f "$patch" ] || die "no such patch: $patch"
  [ -d repo ] || die "run from the workspace root (needs ./repo)"
  local bad=0 f
  while IFS= read -r f; do
    [ "$f" = test.sh ] && continue
    [ "$f" = /dev/null ] && continue
    if git -C repo cat-file -e "$pin:$f" 2>/dev/null; then
      printf 'PRE-EXISTING  %s\n' "$f"; bad=1
    else
      printf 'new           %s\n' "$f"
    fi
  done < <(grep '^+++ b/' "$patch" | sed 's|^+++ b/||')
  echo
  if [ "$bad" = 1 ]; then
    warn "test.patch edits files that exist at the pinned commit."
    warn "That is safe ONLY if the solver provably never edits those same lines."
    warn "If the solver must edit them - a widened return type, a changed signature, a grown interface -"
    warn "the hunk belongs in solution.patch and the description must say the visible declarations are"
    warn "the solver's to adapt. No platform check can tell you which case you are in."
    return 1
  fi
  echo "OK — test.patch touches new paths (plus test.sh) only."
}

# entities — compare the (classname,name) sets across the two proof directions.
# A t.Fatalf in a parent that has subtests kills the children silently on the base commit:
# they never emit testcases and drop out of the captured f2p set with no error anywhere.
cmd_entities() {
  local a="${1:-}" b="${2:-}"
  [ -n "$b" ] || die "usage: olympus.sh entities <base-junit.xml> <solution-junit.xml>"
  python3 - "$a" "$b" <<'PY'
import sys, xml.etree.ElementTree as ET
def ents(p):
    return {(c.get('classname'), c.get('name')) for c in ET.parse(p).getroot().iter('testcase')}
A, B = ents(sys.argv[1]), ents(sys.argv[2])
only_a, only_b = sorted(A - B), sorted(B - A)
print("base entities: %d   solution entities: %d" % (len(A), len(B)))
for t in only_a: print("  ONLY-IN-BASE      %s::%s" % t)
for t in only_b: print("  ONLY-IN-SOLUTION  %s::%s" % t)
if not only_a and not only_b:
    print("OK - symmetric difference is 0.")
else:
    print("\nMISMATCH. A test present in one direction and not the other is silently outside the")
    print("captured f2p set. Most common cause: t.Fatalf in a parent that has subtests - on the")
    print("base commit the parent dies before its t.Run calls and the children never emit.")
    sys.exit(1)
PY
}

# _submit_verify <problem json text> -> "" or "<status>|<step>|<failure summary>": the platform's own verification
#   of a submission (deliveryVerify). A submit can answer "verification started - not submitted yet"; until
#   it reads submitted, the problem is neither a draft to edit nor done.
#   Output: "<status>|<step>|<edited>|<minutes since the click>|<failure summary>"; <edited> is 1 when the draft was
#   edited after the record's last update (the platform's lastDraftEditedAt, or a push stamped from here).
_submit_verify() {  # <problem json text> [<ID>: also reads this session's push stamp]
  local sat=""
  [ -n "${2:-}" ] && sat=$(jq -r '.at // empty' "${OLYMPUS_WEB_HOME:-$HOME/.olympus-web}/$2/roundtrip.json" 2>/dev/null || true)
  printf '%s' "$1" | jq -r --arg sat "$sat" '
    def clean: tostring | gsub("[|\r\n\t]+"; " ") | .[0:600];
    (.lastDraftEditedAt // null) as $ed
    | (try ($sat | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601 * 1000) catch null) as $st
    | (.submitVerification // null)
    | if type != "object" or ((.status // "") | tostring) == "" then empty
      else (.updatedAt // .clickedAt // null) as $u
        | "\(.status | clean)|\((.progressStep // "-") | clean)|\(if ($u | type) == "number" and ((($ed | type) == "number" and $ed > $u) or (($st | type) == "number" and $st > $u)) then 1 else 0 end)|\(if (.clickedAt | type) == "number" then ([0, ((now * 1000 - .clickedAt) / 60000 | floor)] | max) else "-" end)|\((.failureSummary // "-") | clean)"
      end' 2>/dev/null
}
# _sv_kind <the line above> -> none | verifying | submitted | failed | errored | voided | past | unknown
#   The CLI's own list (0.4.0, dist/model.d.ts) is verifying | submitted | failed | voided | errored, and the page
#   says what each means. Only `verifying` is pending ("Usually 10-40 minutes. It submits automatically when it
#   passes. Editing the draft cancels the pending submission."). failed = "Delivery verification failed - not
#   submitted" (its summary says why; fix, re-run the checks, submit again). errored = "Verification could not
#   complete - not submitted" (infrastructure; submitting again retries it). voided = "You edited during
#   verification - not submitted": a draft again. A failed or errored record whose draft was edited afterwards is
#   history (`past`): the board is judged as it stands.
_sv_kind() {
  [ -n "${1:-}" ] || { echo none; return 0; }
  local st="${1%%|*}" ed; ed=$(printf '%s' "$1" | cut -d'|' -f3)
  case "$st" in
    verifying|submitted|voided) echo "$st" ;;
    failed|errored) if [ "$ed" = 1 ]; then echo past; else echo "$st"; fi ;;
    *) echo unknown ;;
  esac
}
_sv_field() { printf '%s' "$1" | cut -d'|' -f"$2"; }
_sv_summary() { printf '%s' "$1" | cut -d'|' -f5-; }
_push_not_while_verifying() {  # <ID> <problem json text> - an edit cancels a pending submission: never by accident
  local sv; sv=$(_submit_verify "$2" "$1"); [ -n "$sv" ] || return 0
  case "$(_sv_kind "$sv")" in verifying|unknown) ;; *) return 0 ;; esac
  _user_word "push while the platform is verifying the submission of $1 (status ${sv%%|*}): an edit cancels the pending submission" "$1"
}
# _platform_edit_guard <ID> <the edit's own options...> - `platform problems edit` is the author's push (the probe's
#   placeholders, the first real push): it has no shape gate and no 2x2 stamp, but it never goes round the
#   guards that protect what is already paid for.
_platform_edit_guard() {
  local id="$1"; shift || true
  need_id "$id"
  local pjs cj a nrun fz
  pjs=$(_cli problems view "$id" --json 2>/dev/null) && printf '%s' "$pjs" | jq -e 'type=="object" and (.latestVersion|type)=="object"' >/dev/null 2>&1 \
    || die "platform problems edit refused: the problem could not be read, so it is not known whether it is locked, submitted or accepted. olympus.sh auth, then again."
  _is_done "$(printf '%s' "$pjs" | jq -r '.status // "-"')" "$(printf '%s' "$pjs" | jq -r '.latestVersion.reviewState // "-"')" && die "platform problems edit refused: the problem is submitted / accepted (DONE): nothing is pushed after submit."
  [ "$(printf '%s' "$pjs" | jq -r '.latestVersion.isLocked // false')" = true ] && die "platform problems edit refused: this version is LOCKED. A new version is created on the page, by the user."
  _push_not_while_verifying "$id" "$pjs"
  nrun=$(_runs_inflight "$id") || exit 1
  [ "${nrun:-0}" -gt 0 ] 2>/dev/null && die "platform problems edit refused: $nrun run(s) in flight - a push would cancel them, and runs are never cancelled. olympus.sh rollouts-wait $id first."
  cj=$(_cli checks view "$id" --json 2>/dev/null) && printf '%s' "$cj" | jq -e '(.checks.readiness // .readiness)' >/dev/null 2>&1 \
    || die "platform problems edit refused: the board could not be read, so it is not known what a push would void. olympus.sh readiness $id, then again."
  fz=$(printf '%s' "$cj" | jq -r '(.checks.readiness // .readiness).trialQa.state // "-"' 2>/dev/null | head -1)
  case "${fz:--}" in passed|passed_with_warnings|running|pending|requested) die "platform problems edit refused: Trial QA reads '$fz' on this version - a push voids it with every check and every rollout. The way to push over it is olympus.sh push $id --unfreeze, on the user's word." ;; esac
  local infl; infl=$(_inflight_summary "$id" "$cj")
  if [ -n "$infl" ] && ! _has_flag --now "$@"; then die "platform problems edit refused: $infl. Wait it out (olympus.sh wait / prechecks-wait / scopegate-wait / build-wait) and send this edit after; --now when the user says so."; fi
  # the Dockerfile is frozen once an image has been built from it: only `olympus.sh push --with-dockerfile` moves it
  if [ "$(printf '%s' "$cj" | jq -r '(.imageStatus.hasImage // false)' 2>/dev/null)" = true ]; then
    for a in "$@"; do case "$a" in --dockerfile|--dockerfile=*) die "platform problems edit refused: an image is already built from this problem's Dockerfile, so the Dockerfile is frozen (a new one rebuilds the image and stales every check). The way to change it is olympus.sh push $id --with-dockerfile, on the user's word. Leave --dockerfile out (give --verify-dockerfile F to have it compared), or use push." ;; esac; done
  fi
}

cmd_push() {
  need_id "${1:-}"
  local id="$1"; shift || true
  local args=() with_docker=0 a locked
  # every option is known, or nothing is pushed: a mistyped --check-only must never push for real
  for a in "$@"; do case "$a" in
    --with-dockerfile|--unfreeze|--now|--no-shape|--no-2x2|--force|--no-leakscan|--no-omitscan|--no-anchor|--allow-crlf|--ignore-fp|--override) ;;
    --*) die "push: unknown option '$a' - nothing was pushed. Options: --with-dockerfile --unfreeze --now --no-shape --no-2x2 (each on the terms olympus.sh help states)." ;;
    *) die "push: unexpected argument '$a' - nothing was pushed (push takes the problem id and options; the files are deliverables/)." ;;
  esac; done

  # A locked version cannot be edited, and `problems edit` returns a bare Server Error that
  # never mentions locking. Check before building a fix you cannot push.
  local pjs
  pjs=$(_cli problems view "$id" --json 2>/dev/null) && printf '%s' "$pjs" | jq -e 'type=="object" and (.latestVersion|type)=="object"' >/dev/null 2>&1 \
    || die "push refused: the problem could not be read, so it is not known whether this version is locked, submitted or accepted - nothing is pushed to a problem that was not read. olympus.sh auth, then push again."
  if _is_done "$(printf '%s' "$pjs" | jq -r '.status // "-"')" "$(printf '%s' "$pjs" | jq -r '.latestVersion.reviewState // "-"')"; then
    die "push refused: the problem is submitted / accepted (DONE): nothing is pushed after submit."
  fi
  _push_not_while_verifying "$id" "$pjs"
  locked=$(printf '%s' "$pjs" | jq -r '.latestVersion.isLocked // false' 2>/dev/null)
  if [ "$locked" = true ]; then
    if _is_done "$(printf '%s' "$pjs" | jq -r '.status // "-"')" "$(printf '%s' "$pjs" | jq -r '.latestVersion.reviewState // "-"')"; then
      die "v$(printf '%s' "$pjs" | jq -r '.latestVersion.version') is LOCKED and the problem is submitted / accepted (DONE): nothing is pushed after submit."
    fi
    die "v$(printf '%s' "$pjs" | jq -r '.latestVersion.version') is LOCKED - a push to it will be refused. The way forward is a new version, and a version is created on the page (the Versions panel): the shipd CLI has no command for it and this skill never clicks it. Tell the user why one is needed; then the same route (push, the staled checks in step order, the re-eval or a fresh cohort, Trial QA)."
  fi
  for a in "$@"; do [ "$a" = --with-dockerfile ] && with_docker=1; done
  # Freeze after Trial QA has passed (2026-09-27, re-aimed 2026-11-17): an edit to the task stales
  # everything - the checks, every rollout, Trial QA - and the whole drive is paid again.
  local unfreeze=0 fz
  for a in "$@"; do [ "$a" = --unfreeze ] && unfreeze=1; done
  local fzj; fzj=$(_cli checks view "$id" --json 2>/dev/null) || fzj=""
  printf '%s' "$fzj" | jq -e '(.checks.readiness // .readiness)' >/dev/null 2>&1 \
    || die "push refused: the board could not be read, so it is not known whether Trial QA has passed on this version. olympus.sh readiness $id, then push again."
  fz=$(printf '%s' "$fzj" | jq -r '(.checks.readiness // .readiness) | (.trialQa.state // ((.criteria // [])[] | select(.id=="agentNoFalsePositives") | (if .status == "pass" then "passed" else "-" end)) // "-")' 2>/dev/null | head -1)
  case "${fz:--}" in passed|passed_with_warnings)
    [ "$unfreeze" = 1 ] || die "push refused: Trial QA reads '$fz' on this version. A push stales it with every check and every rollout, and all of it is paid again. Next is $( [ "$fz" = passed ] && echo "submit: olympus.sh submit $id" || echo "one more Trial QA run, no charge, which the user fires: olympus.sh trialqa-run $id" ). --unfreeze is the user's word."
    _user_word "push over a version whose Trial QA reads $fz (every result is void after it)" "$id" ;;
  esac
  # RUNS ARE NEVER CANCELLED (the user's rule, 2026-10-18): a push scratches every run in flight, so it waits
  # for them whatever the reason - --now does not cover runs.
  local nrun; nrun=$(_runs_inflight "$id") || exit 1
  [ "${nrun:-0}" -gt 0 ] 2>/dev/null && die "push refused: $nrun run(s) in flight - a push would cancel them, and runs are never cancelled. olympus.sh rollouts-wait $id, then push."
  # a push now wastes what else is in flight (2026-10-11): a running quality check or a running
  # Trial QA is staled with its tokens spent; --now (the user's word) covers those two only
  local inflight; inflight=$(_inflight_summary "$id" "$fzj")
  if [ -n "$inflight" ] && ! _has_flag --now "$@"; then
    die "push refused: $inflight. Wait it out (olympus.sh wait / trialqa-wait / rollouts-wait) and batch this change with the next fix; --now when the user says so."
  fi
  # THE SHAPE GATE (the user's rule, 2026-10-12): the description is the prompt a solver is handed - plain prose
  # stating the ask and the behaviour, never a bulleted, numbered or labelled list of requirements. author's
  # descstyle.py shape decides; --no-shape with the reason in handoff.md is the only way round it.
  if [ -f deliverables/Description.md ] && ! _has_flag --no-shape "$@"; then
    local ds; ds=$(_descstyle_py)
    if [ -n "$ds" ]; then
      # THE RECIPE GATE (2026-10-20): every sentence pinned by a hidden test, no implementation imperative naming
      # code, no code span absent from test.patch (author references/description-recipe.md). Same escape.
      if [ -f deliverables/test.patch ] && ! python3 -I "$ds" anchor deliverables/Description.md --tests deliverables/test.patch > "/tmp/olympus-anchor-$id.txt" 2>&1; then
        cat "/tmp/olympus-anchor-$id.txt"
        die "push refused: the description is not RECIPE-SHAPED (descstyle.py anchor): an implementation imperative naming code, or a code span no hidden test names - say what the user sees, pinned by its test (author references/description-recipe.md). --no-shape with the reason in handoff.md is the only way round it."
      fi
      if ! python3 -I "$ds" shape deliverables/Description.md > "/tmp/olympus-shape-$id.txt" 2>&1; then
        cat "/tmp/olympus-shape-$id.txt"
        die "push refused: the description is not ACCEPTED-SHAPED (descstyle.py shape): write it as the prompt the solver is handed - plain prose, the ask first, no bullet list of requirements, no labels, no headings. --no-shape with the reason in handoff.md overrides."
      fi
    else warn "descstyle.py not found beside a author skill: the shape gate did not run - check by hand that the description is a prompt in plain prose with no bullet list of requirements"; fi
  fi
  # the 2x2 stamp: a patch push carries a twobytwo result for these exact bytes (a 74/75 red read as
  # fine became verifySolution's before_f2p_unexpectedly_passing, one round lost)
  if ! _twobytwo_fresh && ! _has_flag --no-2x2 "$@"; then
    die "push refused: no twobytwo stamp for these patch bytes (fp/twobytwo.stamp). Run: olympus.sh twobytwo <PIN>   (a fresh worktree, every case red then green, base green; about a minute) - or --no-2x2 with the reason in handoff.md (a host that cannot run the harness)."
  fi
  local push_ts changed; push_ts=$(( $(date +%s) * 1000 )); changed=$(_push_changed_list)
  [ "$changed" = none ] && warn "nothing differs from the last recorded push ($(_push_log)) - the remote already has these bytes unless it was edited elsewhere"
  _collect start "$id"   # the watcher must be up before the board changes

  [ -f deliverables/Description.md  ] && args+=(--description-file=deliverables/Description.md)
  [ -f deliverables/test.patch      ] && args+=(--test-patch=deliverables/test.patch)
  [ -f deliverables/solution.patch  ] && args+=(--solution-patch=deliverables/solution.patch)

  if [ -f deliverables/Dockerfile ]; then
    if [ "$with_docker" = 1 ]; then
      args+=(--dockerfile=deliverables/Dockerfile)
      warn "Pushing the Dockerfile. This blocks the ENTIRE check board behind a portal Rebuild the user must click."
    else
      warn "Dockerfile NOT pushed. It is frozen by default: every edit blocks the whole board"
      warn "behind a portal Rebuild only the user can click. Ask the user, explain the change and"
      warn "the evidence, and re-run with --with-dockerfile if they approve."
    fi
  fi

  [ ${#args[@]} -gt 0 ] || die "no deliverables/ files found — run from the workspace root"
  info "Reminder: ask first unless NO judgment call went into this change. Description edits, test"
  info "changes, solution changes, declines and choices between repairs all need approval."
  # Either source verifies the push itself - never trust the success message: ALL FOUR fields are read back
  # and compared by sha256 with the local files (an unpushed Dockerfile is compared too). A mismatch stops
  # here and blocks every trigger on this problem until a push verifies (the stamp).
  #   cli: `shipd problems push`, then `shipd problems pull`.
  #   web: the editors set whole through the editor's own API (never paste or typing), saved, the page reloaded.
  [ -f deliverables/Dockerfile ] && [ "$with_docker" != 1 ] && args+=(--verify-dockerfile=deliverables/Dockerfile)
  _has_flag --now "$@" && args+=(--now)
  echo "pushing through $( [ "$(_source)" = web ] && echo "the website editors" || echo "the shipd CLI" ): ${args[*]}"
  _cli problems edit "$id" "${args[@]}" || die "push STOPPED: the round trip did not verify (the table above) or the platform refused the edit. Nothing is fired on $id until a push verifies. Tell the user exactly what the table shows."

  # `edit` is not idempotent-safe: it has printed a stack trace while leaving the remote
  # values untouched. Never trust the success message - verify by hash, every time.
  # The adapter has just read all four fields back and compared them by sha256: the push is verified and is
  # recorded now. The table below is a second, independent download; when that download fails the push is
  # still a verified push (2026-11-21: it used to read as a failed one, and the ledger lost the row).
  _push_record "$push_ts" "$changed"
  _ws_id_record "$id"
  echo "--- round-trip verification (a second download) ---"
  ( cmd_sync "$id" ) || warn "the second download failed, so this extra table is missing; the push itself was verified above (all four fields read back by sha256) and is recorded in the ledger. olympus.sh sync $id prints the table."
  local edit_after; edit_after=$(_cli problems view "$id" --json 2>/dev/null | jq -r '(.lastDraftEditedAt // 0) | floor')
  if [ "${edit_after:-0}" -ge $((push_ts - 10000)) ] 2>/dev/null; then echo "  draft-edit timestamp: moved at once - the board has re-saved, no settle wait: olympus.sh next $id"
  else echo "  draft-edit timestamp: not moved yet - re-read olympus.sh status $id once before trusting the stale flags (immediate on recent boards)"; fi
  echo "  ledger: $(_push_log) <- changed: $changed"

  # `--description` takes literal text; passing a path exits 0 and uploads the path string.
  # push uses --description-file, so this is a belt-and-braces read-back. The failure
  # signature downstream is verifyFairness FAIL with EVERY test ruled unfair.
  if [ -f deliverables/Description.md ]; then
    local dlen
    dlen=$(_cli problems view "$id" --json 2>/dev/null | jq -r '.latestVersion.description | length')
    echo "  remote description length: ${dlen:-?} chars"
    if [ -n "${dlen:-}" ] && [ "$dlen" -lt 200 ]; then
      warn "Description is under 200 chars - you almost certainly uploaded a PATH, not the file."
      warn "Symptom next round: verifyFairness FAIL with every test ruled unfair. Re-push with --description-file."
    fi
  fi
}

# ---- the faster quality loop (2026-10-11, from two engagements' update notes) -------------------
# A push ledger (fp/push-log.tsv) makes three things mechanical that used to cost rounds: whether
# the board has re-saved since the last push (no timed wait), whether a check's inputs changed
# since it ran (same bytes = same answer: FIX, never a re-fire), and failing-first firing (the
# user's rule: the check that FAILED fires alone; passed-but-stale rows join the sweep once no
# row reads FAIL). twobytwo / lintgate / promises / cutcheck catch, before a push, what the
# platform found after one: a case green at the pin, a lint claim, a promised flag without a
# test, a deleted family still named in the docs.
_tsv_table() {  # column -t without `column` (absent on some sandboxes)
  awk -F'\t' '{ if (NF > n) n = NF; for (i = 1; i <= NF; i++) { c[NR, i] = $i; if (length($i) > w[i]) w[i] = length($i) } }
       END { for (r = 1; r <= NR; r++) { line = ""; for (i = 1; i <= n; i++) { cell = c[r, i]; if (i < n) line = line sprintf("%-" w[i] "s  ", cell); else line = line cell } sub(/ +$/, "", line); print line } }'
}
_has_flag() { local want="$1"; shift; local a; for a in "$@"; do [ "$a" = "$want" ] && return 0; done; return 1; }
_push_log() { echo "${OLYMPUS_WS:-.}/fp/push-log.tsv"; }
_push_last_ts() { [ -s "$(_push_log)" ] && tail -1 "$(_push_log)" | cut -f1 || echo 0; }
_push_sha_at() {  # <ts_ms> <desc|test|sol|docker> -> sha16 of that file as of the newest push at or before ts, "-" when none
  local col; case "$2" in desc) col=2 ;; test) col=3 ;; sol) col=4 ;; docker) col=5 ;; *) echo "-"; return ;; esac
  [ -s "$(_push_log)" ] || { echo "-"; return; }
  awk -F'\t' -v t="$1" -v c="$col" '($1 + 0) <= (t + 0) { v = $c } END { print (v == "" ? "-" : v) }' "$(_push_log)"
}
_local_sha() { case "$1" in desc) sha16 deliverables/Description.md ;; test) sha16 deliverables/test.patch ;; sol) sha16 deliverables/solution.patch ;; docker) sha16 deliverables/Dockerfile ;; esac; }
_push_changed_list() {  # what differs from the last ledger row: "first" | "desc,test" | "none"
  [ -s "$(_push_log)" ] || { echo first; return; }
  local last out="" f; last=$(tail -1 "$(_push_log)")
  for f in desc test sol docker; do [ "$(_local_sha "$f")" = "$(_push_sha_at "$(printf '%s' "$last" | cut -f1)" "$f")" ] || out="${out:+$out,}$f"; done
  echo "${out:-none}"
}
_push_record() {  # <ts_ms> <changed-list>
  [ -d deliverables ] || return 0; mkdir -p "$(dirname "$(_push_log)")" 2>/dev/null || return 0
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$(_local_sha desc)" "$(_local_sha test)" "$(_local_sha sol)" "$(_local_sha docker)" "$2" >> "$(_push_log)"
}
_check_inputs() {  # which deliverables a check reads (the fact map, by check; rewardHacking is unmeasured on v4: every input)
  case "$1" in
    verifyTests) echo "test docker" ;; verifySolution|verifyFlakiness) echo "test sol docker" ;; verifyFairness) echo "test desc docker" ;;
    solutionQuality) echo "desc test sol docker" ;; descriptionQuality) echo "desc test" ;; *) echo "desc test sol docker" ;;
  esac
}
_inputs_changed_since() {  # compare uploaded inputs, never unpushed working files
  local f="$1" k="$2" at last old new fld
  at=$(jq -r --arg k "$k" '((.checks.dynamicChecks // .dynamicChecks)[$k].completedAt // 0) | floor' "$f")
  last=$(_push_last_ts)
  [ "${at:-0}" -gt 0 ] && [ "${last:-0}" -gt "$at" ] || { echo unknown; return; }
  for fld in $(_check_inputs "$k"); do
    old=$(_push_sha_at "$at" "$fld"); new=$(_push_sha_at "$last" "$fld")
    [ "$old" != "-" ] && [ "$new" != "-" ] || { echo unknown; return; }
    [ "$old" = "$new" ] || { echo yes; return; }
  done
  echo no
}
_board_fails() {
  _board_tsv "$1" | awk -F'\t' '$7 == "seven" && $8 !~ /OVERRIDDEN/ &&
    ($4 == "FAIL" || $3 ~ /^(failed|error|errored)$/ || $8 ~ /\+ERROR/) { print $1 }' | xargs
}
_loop_converged() {  # <snapshot> -> prints nothing when the quality loop has converged, else the reasons, one per line
  # The user's order (2026-10-28), read for the flow of 2026-11-17: the Scope Gate is RECAPTURED only after
  # every one of the seven quality checks reads a fresh PASS - the gate judges the final bytes, never a
  # draft in the middle of the loop. (Its first pass comes before the checks: it unlocks them.) The
  # coverage slack (the user's rule, 2026-11-04): one or two coverage suggestions left is converged; the
  # two problems that settled it read 8/10 and 12/12 covered. OLYMPUS_COVERAGE_SLACK (default 2) is the
  # most that may remain.
  local f="$1" k st missing=""
  for k in "${QUALITY_KEYS[@]}"; do
    has_key "$f" "$k" || { missing="$missing $k"; continue; }
    st=$(jq -r --arg k "$k" '(.checks.dynamicChecks // .dynamicChecks)[$k] | "\(.status // "missing")/\(.output.verdict // "-")/\(.stale // false)"' "$f")
    fresh_pass "$f" "$k" || echo "$k is $st (needs a fresh pass)"
  done
  [ -n "$missing" ] && echo "never run:$missing"
  local cq sc ns
  # the per-criterion levels are the shape solutionQuality had before 17 Nov 2026: judged when the board carries them
  cq=$(jq -r '(.checks.dynamicChecks // .dynamicChecks).solutionQuality.output.evaluation.code_quality.level // "unknown"' "$f")
  sc=$(jq -r '(.checks.dynamicChecks // .dynamicChecks).solutionQuality.output.evaluation.solution_comprehensiveness.level // "unknown"' "$f")
  if [ "$cq" != unknown ] || [ "$sc" != unknown ]; then
    [ "$cq" = "Fully Met" ] && [ "$sc" = "Fully Met" ] || echo "solutionQuality is not 3/3: code_quality=$cq solution_comprehensiveness=$sc (needs Fully Met x2)"
  fi
  ns=$(jq -r '(.checks.dynamicChecks // .dynamicChecks).verifyFairness.output.coverageSuggestions // [] | length' "$f" 2>/dev/null || echo 0)
  [ "${ns:-0}" -le "${OLYMPUS_COVERAGE_SLACK:-2}" ] 2>/dev/null || echo "verifyFairness (Test Quality) carries $ns coverage suggestions (at most ${OLYMPUS_COVERAGE_SLACK:-2} may remain: olympus.sh fairness lists the partial requirements to close)"
  return 0
}
_ws_id() {  # [--id value from the caller] -> the problem ID this workspace is pushed as: the argument, OLYMPUS_ID, fp/problem-id
  if [ -n "${1:-}" ]; then echo "$1"; return; fi
  if [ -n "${OLYMPUS_ID:-}" ]; then echo "$OLYMPUS_ID"; return; fi
  [ -s "${OLYMPUS_WS:-.}/fp/problem-id" ] && head -1 "${OLYMPUS_WS:-.}/fp/problem-id" | tr -d '[:space:]'
  return 0
}
_ws_id_record() { mkdir -p "${OLYMPUS_WS:-.}/fp" && printf '%s\n' "$1" > "${OLYMPUS_WS:-.}/fp/problem-id"; }
_hr_reached() {  # <ID> -> 0 when the rollout gate is reached (gate GO or HOLD: the checks green, where HUMAN REVIEW stood before 17 Nov 2026), 1 before it; prints the STATE line
  # exit 0 reached, 1 not reached (the gate printed NO-GO), 3 the gate DIED before it printed a state (a read
  # that failed): what is not known is never taken for "before the gate"
  local out rc; out=$(cmd_gate "$1" 2>/dev/null); rc=$?
  printf '%s\n' "$out" | grep -m1 '^STATE:' || printf '%s\n' "$out" | grep -m1 '^ROLLOUTS:' || true
  if ! printf '%s\n' "$out" | grep -q '^STATE:'; then return 3; fi
  [ "$rc" != 1 ]
}
_settled_note() {  # <snapshot> -> has the board re-saved since the last push? (replaces the 2-3 minute wait)
  local last edit; last=$(_push_last_ts)
  if [ "$(jq -r '((.checks.dynamicChecks // .dynamicChecks)._problemLastDraftEditedAt // 0) | floor' "$1" 2>/dev/null)" = 0 ]; then
    # the boards read on 2026-11-17 carry no draft-edit timestamp any more
    echo "this board carries no draft-edit timestamp: the stale flags are the platform's own word, read as they stand (olympus.sh push reads the save back off the problem itself)"; return
  fi
  if [ "${last:-0}" -gt 0 ] 2>/dev/null; then
    edit=$(jq -r '((.checks.dynamicChecks // .dynamicChecks)._problemLastDraftEditedAt // 0) | floor' "$1" 2>/dev/null)
    if [ "${edit:-0}" -ge $((last - 10000)) ]; then echo "draft-edit age $(edit_age "$1")s; the board reflects the last push ($(date -r $((last / 1000)) +%H:%M:%S)): stale/fresh flags are current - no wait"
    else echo "draft-edit age $(edit_age "$1")s; the last push ($(date -r $((last / 1000)) +%H:%M:%S)) is NOT in the draft-edit timestamp yet: re-read once (the save is immediate on recent boards - never a timed wait)"; fi
  else echo "draft-edit age $(edit_age "$1")s (no push recorded in fp/push-log.tsv: pushes from this workspace write it, and with it the stale flags are read against the push, not a clock)"; fi
}
# _ws_not_here [<ID>] - why a read command must not write ${OLYMPUS_WS:-.}/fp here; nothing when it may. With
#   OLYMPUS_WS set it may: OLYMPUS_WS names the workspace. Without it the current directory must be a workspace
#   (deliverables/, handoff.md or fp/) and not another problem's: its fp/problem-id, else its handoff.md, names only
#   other kh7 IDs. 9 Dec 2026 (gVisor #5270): a read run from the repository root, which carries another problem's
#   deliverables/ and handoff.md, wrote fp/dq-rolls.tsv there.
_ws_not_here() {
  [ -z "${OLYMPUS_WS:-}" ] || return 0
  local pid ids
  if ! { [ -d deliverables ] || [ -f handoff.md ] || [ -d fp ]; }; then echo "$(pwd -P) is not a workspace (no deliverables/, handoff.md or fp/)"; return 0; fi
  [ -n "${1:-}" ] || return 0
  pid=$(head -1 fp/problem-id 2>/dev/null | tr -d '[:space:]')
  if [ -n "$pid" ]; then [ "$pid" = "$1" ] || echo "$(pwd -P)/fp/problem-id names $pid, not $1"; return 0; fi
  ids=$(grep -o 'kh7[0-9a-z]\{29\}' handoff.md 2>/dev/null | sort -u)
  [ -z "$ids" ] || grep -qxF -- "$1" <<< "$ids" || echo "$(pwd -P)/handoff.md names another problem, not $1"
  return 0
}
_dq_rolls_file() { echo "${OLYMPUS_WS:-.}/fp/dq-rolls.tsv"; }
_dq_roll_record() {  # <snapshot> [<ID>]: one row per completed descriptionQuality run (completedAt verdict fractionAi aiBlocking rcBlocking words)
  local row at why mark
  row=$(jq -r '(.checks.dynamicChecks // .dynamicChecks).descriptionQuality | select(type=="object") | select(.status=="completed")
        | (.output | if type=="string" then (try fromjson catch {}) else (. // {}) end) as $o | select($o.evaluation != null)
        | [((.completedAt // 0)|floor|tostring), ($o.verdict // "-"), (($o.evaluation.aiDetection.fractionAi // "-")|tostring),
           (($o.evaluation.aiDetection.blocking // false)|tostring), (($o.evaluation.requirementCount.blocking // false)|tostring),
           (($o.evaluation.aiDetection.wordCount // "-")|tostring)] | @tsv' "$1" 2>/dev/null)
  [ -n "$row" ] || return 0; at=${row%%	*}; [ "${at:-0}" != 0 ] || return 0
  why=$(_ws_not_here "${2:-}")
  if [ -n "$why" ]; then   # not this problem's workspace: nothing is written; one line per row and directory, not one per read
    mark="/tmp/olympus-dqnote-${2:-none}"
    [ "$(cat "$mark" 2>/dev/null)" = "$at $why" ] || { warn "fp/dq-rolls.tsv not written: $why. Set OLYMPUS_WS to the problem's workspace (or run from it) to record it."; printf '%s\n' "$at $why" > "$mark" 2>/dev/null; }
    return 0
  fi
  mkdir -p "$(dirname "$(_dq_rolls_file)")" 2>/dev/null || return 0
  grep -q "^$at	" "$(_dq_rolls_file)" 2>/dev/null || printf '%s\n' "$row" >> "$(_dq_rolls_file)"
}
_runs_inflight() {  # <ID> -> the count of unscratched runs still pending / queued / running. A read that fails is
                    #   never "0 in flight": the caller stops (use it as  n=$(_runs_inflight "$id") || exit 1)
  local o
  o=$(_cli runs view "$1" --json 2>/dev/null) && printf '%s' "$o" | jq -e 'type=="object" and (.runs|type)=="array"' >/dev/null 2>&1 \
    || die "refused: the runs could not be read, so it is not known whether a run is in flight - nothing is pushed, fired or versioned on a board that was not read. olympus.sh auth, then run this again."
  printf '%s' "$o" | jq '[.runs[] | select((.scratched // false)|not) | select(.status=="pending" or .status=="running" or .status=="queued")] | length'
}
_inflight_summary() {  # <ID> <checks json text> -> "" or what a push now would waste
  local id="$1" cj="$2" q tqs runs
  q=$(printf '%s' "$cj" | jq -r '(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select(.value.status=="pending" or .value.status=="queued" or .value.status=="running") | .key' 2>/dev/null | tr '\n' ' ')
  tqs=$(printf '%s' "$cj" | jq -r '(.checks.readiness // .readiness).trialQa.state // "-"' 2>/dev/null)
  runs=$(_cli runs view "$id" --json 2>/dev/null | jq '[(.runs // [])[] | select((.scratched // false)|not) | select(.status=="pending" or .status=="running" or .status=="queued")] | length' 2>/dev/null)
  local out="" pcs sgf bld
  pcs=$(printf '%s' "$cj" | jq -r '(.checks.stages // .prechecks // []) as $s | if ($s | type) != "array" or ($s | length) == 0 then "none" else ($s | group_by(.stageId) | map(max_by(._creationTime // 0))) as $l | if any($l[]; .status == "pending" or .status == "queued" or .status == "running") then "running" else "idle" end end' 2>/dev/null)
  sgf=$(printf '%s' "$cj" | jq -r '(.checks.scopeGateState // .scopeGateState // {}).inFlight // false' 2>/dev/null)
  bld=$(printf '%s' "$cj" | jq -r '((.checks.buildJob // .buildJob // {}).status // "-")' 2>/dev/null)
  [ "$pcs" = running ] && out="a precheck run is in flight (a push stales it: its tokens are spent for nothing)"
  [ "$sgf" = true ] && out="${out:+$out; }the Scope Gate is running (a push stales it: 4 tokens spent for nothing)"
  case "$bld" in pending|running|queued|building) out="${out:+$out; }the image build is running (a push to the Dockerfile voids it)" ;; esac
  [ -n "${q// /}" ] && out="${out:+$out; }quality check(s) running: $q(their tokens are spent for nothing if a push stales them)"
  [ "$tqs" = running ] && out="${out:+$out; }Trial QA running (a push stales it: its tokens are spent for nothing)"
  [ "${runs:-0}" -gt 0 ] 2>/dev/null && out="${out:+$out; }$runs run(s) in flight (a push voids the batch)"
  printf '%s' "$out"
}
_descstyle_py() {  # author's descstyle.py: the sibling skill first, then any skills root (symlinks followed)
  _skill_file author scripts/descstyle.py
}
_twobytwo_fresh() {  # the stamp names these exact patch bytes and reads OK
  [ -f fp/twobytwo.stamp ] || return 1
  [ "$(cut -d' ' -f1-3 fp/twobytwo.stamp)" = "$(sha16 deliverables/test.patch) $(sha16 deliverables/solution.patch) OK" ]
}
_wt_env() {  # inside a worktree: source fp/env.sh from the workspace when present (VIRTUAL_ENV, a build step)
  [ -n "${OLYMPUS_WT_ENV:-}" ] && [ -f "$OLYMPUS_WT_ENV" ] && . "$OLYMPUS_WT_ENV"; return 0
}

# twobytwo <PIN> [--keep] [--no-base] — THE RED/GREEN GATE, per case, in a fresh worktree at the pin.
#   test.patch alone: every new case must FAIL (a case green at the pin is verifySolution's
#   before_f2p_unexpectedly_passing - one engagement read 74/75 as fine and lost a round), base green.
#   + solution.patch: every case green, twice (flake), base green. Writes fp/twobytwo.stamp for these
#   exact bytes; `push` requires it for a patch push. fp/env.sh, when present, is sourced inside the
#   worktree first (export VIRTUAL_ENV=...; or `uv sync --frozen --offline` there). No report at all
#   = the harness did not run on this host: SKIPPED (exit 3), never a verdict.
cmd_twobytwo() {
  local pin="" keep=0 nobase=0 a
  for a in "$@"; do case "$a" in --keep) keep=1 ;; --no-base) nobase=1 ;; -*) die "twobytwo: unknown flag $a" ;; *) pin="$a" ;; esac; done
  [ -n "$pin" ] || die "usage: olympus.sh twobytwo <pinned-commit> [--keep] [--no-base]   (workspace root; needs ./repo and a host toolchain or fp/env.sh)"
  [ -d repo ] && [ -f deliverables/test.patch ] && [ -f deliverables/solution.patch ] || die "needs ./repo, deliverables/test.patch and deliverables/solution.patch"
  local tp sp wt rc=0 red rb green green2 gb
  tp="$(pwd)/deliverables/test.patch"; sp="$(pwd)/deliverables/solution.patch"
  # Two gates in one build folder link the test program under each other: 27 of 34 good tests read red (pixi #6940).
  # The programs a gate starts hold the lock too, so one that lost its parent still counts as running.
  if command -v flock >/dev/null 2>&1; then
    exec 9>"${TMPDIR:-/tmp}/olympus-twobytwo-$(pwd -P | cksum | cut -d' ' -f1).lock"
    flock -n 9 || die "twobytwo: another gate is still running in this workspace. Wait for it, or stop it and what it started, then run one."
  fi
  echo "== lint of the hidden tests"
  python3 "$(dirname "$(prechecks_mjs)")/rust-tests-lint.py" "$tp" || { rm -f fp/twobytwo.stamp; die "twobytwo: Verify Solution refuses these tests before it runs one. Fix the FAIL lines first."; }
  [ -f fp/env.sh ] && export OLYMPUS_WT_ENV="$(pwd)/fp/env.sh"
  wt=$(mktemp -d "${TMPDIR:-/tmp}/twobytwo.XXXXXX"); rm -rf "$wt"
  git -C repo worktree add -q --detach "$wt" "$pin" 2>/dev/null || die "cannot create a worktree at $pin (is repo/ at the pin?)"
  _tbt_run() {  # <label> <mode> -> junit path or ""
    local out="$wt/.tbt-$1-$2.xml"; rm -f "$out"
    ( cd "$wt" && _wt_env && chmod +x test.sh 2>/dev/null; ./test.sh --output_path "$out" "$2" ) >"$wt/.tbt-$1-$2.log" 2>&1
    [ -s "$out" ] && echo "$out" || echo ""
  }
  echo "== apply orders (the harness applies the solver's tree first, then test.patch)"
  if ( cd "$wt" && git apply --check "$tp" ) 2>/dev/null; then echo "  base + test: ok"; else echo "  base + test: FAIL"; rc=1; fi
  if ( cd "$wt" && git apply "$sp" && git apply --check "$tp" ) 2>/dev/null; then echo "  base + solution + test: ok"; else echo "  base + solution + test: FAIL"; rc=1; fi
  ( cd "$wt" && git checkout -q -- . && git clean -qfd -e .venv ) 2>/dev/null
  if [ "$rc" = 1 ]; then git -C repo worktree remove --force "$wt" 2>/dev/null; git -C repo worktree prune 2>/dev/null; rm -f fp/twobytwo.stamp; die "twobytwo: a patch does not apply at the pin - nothing else is worth measuring"; fi
  echo "== test.patch alone (every new case must be red)"
  ( cd "$wt" && git apply "$tp" ) || { rm -f fp/twobytwo.stamp; die "test.patch did not apply"; }
  red=$(_tbt_run red new); [ "$nobase" = 1 ] || rb=$(_tbt_run red base)
  echo "== + solution.patch (every case green, twice)"
  ( cd "$wt" && git apply "$sp" ) || { rm -f fp/twobytwo.stamp; die "solution.patch did not apply on top of test.patch"; }
  green=$(_tbt_run green new); green2=$(_tbt_run green2 new); [ "$nobase" = 1 ] || gb=$(_tbt_run green base)
  python3 - "$red" "$rb" "$green" "$green2" "$gb" <<'PY'
import sys, xml.etree.ElementTree as ET
red, rb, green, green2, gb = sys.argv[1:6]
def cases(p):
    if not p: return None
    try: r = ET.parse(p).getroot()
    except Exception: return None
    out = {}
    for c in r.iter('testcase'):
        st = 'pass'
        for ch in c:
            if ch.tag in ('failure', 'error'): st = ch.tag
            elif ch.tag == 'skipped': st = 'skipped'
        out[c.get('classname', '') + '::' + c.get('name', '')] = st
    return out
R, RB, G, G2, GB = (cases(x) for x in (red, rb, green, green2, gb))
bad = 0
if R is None and G is None:
    print("  NO REPORT in either state: the harness did not run on this host (a container-shaped test.sh, a missing toolchain). Write fp/env.sh or run it in the image. SKIPPED, not a verdict."); sys.exit(3)
if R is None: print("  red state: NO REPORT (see the .tbt-red-new.log in the kept worktree)"); bad = 1
else:
    notred = sorted(k for k, v in R.items() if v == 'pass')
    print(f"  red:   {len(R)} cases, {sum(1 for v in R.values() if v != 'pass')} red, {len(notred)} NOT RED")
    for k in notred: print("    NOT RED (green at the pin = verifySolution before_f2p_unexpectedly_passing):", k)
    if notred or not R: bad = 1
if G is None: print("  green state: NO REPORT"); bad = 1
else:
    notgreen = sorted(k for k, v in G.items() if v != 'pass')
    print(f"  green: {len(G)} cases, {len(G) - len(notgreen)} green, {len(notgreen)} NOT GREEN")
    for k in notgreen: print("    NOT GREEN:", k, G[k])
    if notgreen or not G: bad = 1
    if G2 is not None:
        flaky = sorted(k for k in set(G) | set(G2) if G.get(k) != G2.get(k))
        if flaky: bad = 1; print(f"  FLAKY between two green runs: {len(flaky)}"); [print("    FLAKY:", k) for k in flaky]
        else: print("  green run 2: identical")
if R is not None and G is not None:
    if set(R) != set(G):
        bad = 1; print("  IDENTITY: the red and green case sets differ (a renamed/parametrised case = a recapture before anything is judged)")
        for k in sorted(set(R) ^ set(G)): print("    only in", "red" if k in R else "green", ":", k)
    else: print("  identity: same case set in both states")
for label, B in (("base, test.patch alone", RB), ("base, + solution.patch", GB)):
    if B is None: continue
    nb = sorted(k for k, v in B.items() if v in ('failure', 'error'))
    print(f"  {label}: {len(B)} cases, {len(nb)} failing" + (" <- BASE REGRESSION" if nb else ""))
    for k in nb[:20]: print("    BASE RED:", k)
    if nb: bad = 1
sys.exit(1 if bad else 0)
PY
  rc=$?
  if [ "$rc" = 0 ]; then
    mkdir -p fp; printf '%s %s OK %s\n' "$(sha16 "$tp")" "$(sha16 "$sp")" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > fp/twobytwo.stamp
    echo "OK — every new case red at the pin and green with the reference, twice; base green in both states. Stamp: fp/twobytwo.stamp"
  else
    rm -f fp/twobytwo.stamp
    [ "$rc" = 3 ] && warn "TWOBYTWO SKIPPED: no report. push will refuse a patch push without a stamp (--no-2x2 with the reason in handoff.md)." \
                  || warn "TWOBYTWO FAILED: fix the named cases before any push (verifySolution and verifyTests report exactly these, one round later)."
  fi
  if [ "$keep" = 1 ] || { [ "$rc" != 0 ] && [ "$rc" != 3 ]; }; then info "kept worktree: $wt (remove: git -C repo worktree remove --force $wt)"; else git -C repo worktree remove --force "$wt" 2>/dev/null; git -C repo worktree prune 2>/dev/null; fi
  return "$rc"
}

# lintgate <PIN> [--select RULE] [--tests] [--keep] — the repository's own linters on the files the
#   patches touch, in a fresh worktree with both patches applied. solutionQuality runs them and
#   reports every hit as a finding (5 mypy errors on a first push, RUF100 on a stray noqa); it also
#   claims rules that do not fire - `--select RULE` is the one-rule run that is the decline evidence.
#   Python: ruff when the repo configures it, mypy when it does; Go: gofmt + go vet; Rust: cargo fmt.
cmd_lintgate() {
  local pin="" select="" tests=0 keep=0 a prev=""
  for a in "$@"; do
    if [ "$prev" = --select ]; then select="$a"; prev=""; continue; fi
    case "$a" in --select) prev="$a" ;; --tests) tests=1 ;; --keep) keep=1 ;; -*) die "lintgate: unknown flag $a" ;; *) pin="$a" ;; esac
  done
  [ -n "$pin" ] || die "usage: olympus.sh lintgate <pinned-commit> [--select RULE] [--tests] [--keep]   (workspace root; needs ./repo)"
  [ -d repo ] && [ -f deliverables/solution.patch ] || die "needs ./repo and deliverables/solution.patch"
  local tp sp wt files f bad=0 ran=0
  tp="$(pwd)/deliverables/test.patch"; sp="$(pwd)/deliverables/solution.patch"
  [ -f fp/env.sh ] && export OLYMPUS_WT_ENV="$(pwd)/fp/env.sh"
  wt=$(mktemp -d "${TMPDIR:-/tmp}/lintgate.XXXXXX"); rm -rf "$wt"
  git -C repo worktree add -q --detach "$wt" "$pin" 2>/dev/null || die "cannot create a worktree at $pin"
  ( cd "$wt" && git apply "$sp" && { [ "$tests" = 0 ] || [ ! -f "$tp" ] || git apply "$tp"; } ) >/dev/null 2>&1 || { git -C repo worktree remove --force "$wt" 2>/dev/null; die "patches do not apply at $pin"; }
  files=$( { grep '^+++ b/' "$sp"; [ "$tests" = 1 ] && [ -f "$tp" ] && grep '^+++ b/' "$tp"; } | sed 's|^+++ b/||' | grep -v '^/dev/null$' | sort -u)
  local py="" go="" rs="" ts=""
  for f in $files; do [ -f "$wt/$f" ] || continue; case "$f" in *.py) py="$py $f" ;; *.go) go="$go $f" ;; *.rs) rs="$rs $f" ;; *.ts|*.tsx|*.mts|*.cts|*.js|*.jsx|*.mjs|*.cjs) ts="$ts $f" ;; esac; done
  _lint_out() { printf '%s\n' "$1" | sed 's/^/    /'; }
  # the lines the patches ADD, as "file<TAB>line" (the judge blames the reference for its own lines; a hit on a
  # pre-existing line is the repo's and reads as the decline's evidence)
  local addedf; addedf=$(mktemp "${TMPDIR:-/tmp}/lintadded.XXXXXX")
  python3 - "$sp" "$( [ "$tests" = 1 ] && [ -f "$tp" ] && printf '%s' "$tp" )" > "$addedf" <<'PY'
import re, sys
for path in [a for a in sys.argv[1:] if a]:
    cur = None; new = 0
    for l in open(path, encoding="utf-8", errors="replace").read().splitlines():
        if l.startswith("+++ b/"): cur = l[6:]; continue
        if l.startswith("+++ ") or l.startswith("--- "): continue
        m = re.match(r"@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@", l)
        if m: new = int(m.group(1)); continue
        if cur is None: continue
        if l.startswith("+"): print(f"{cur}\t{new}"); new += 1
        elif l.startswith("-"): pass
        elif l.startswith("\\"): pass
        else: new += 1
PY
  _mypy_run() {  # <bin> <files...>: a repo laid out so mypy sees a module twice needs --explicit-package-bases
    local bin="$1"; shift; local o; o=$("$bin" "$@" 2>&1)
    if printf '%s' "$o" | grep -q "found twice under different module names"; then o=$("$bin" --explicit-package-bases "$@" 2>&1); fi
    printf '%s' "$o" | grep -E '^[^ ]+:[0-9]+: (error|warning)|^Success|^Found|^mypy: ' | head -60
  }
  _lint_split() {  # <tool output with file:line: prefixes> -> prints added-line findings; sets LINT_ADDED / LINT_OLD counts
    LINT_ADDED=0; LINT_OLD=0; local l f n
    while IFS= read -r l; do
      f=$(printf '%s' "$l" | sed -nE 's/^([^:[:space:]]+):([0-9]+):.*/\1/p'); n=$(printf '%s' "$l" | sed -nE 's/^([^:[:space:]]+):([0-9]+):.*/\2/p')
      if [ -n "$f" ] && [ -n "$n" ]; then
        if grep -qx "$f	$n" "$addedf"; then LINT_ADDED=$((LINT_ADDED+1)); printf '    %s\n' "$l"; else LINT_OLD=$((LINT_OLD+1)); fi
      fi
    done <<< "$1"
    [ "$LINT_OLD" -gt 0 ] && printf '    (%s finding(s) on pre-existing lines left out: the repo'"'"'s, not the reference'"'"'s - that is the decline evidence)\n' "$LINT_OLD"
    return 0
  }
  if [ -n "$py" ]; then
    local ruffcfg=0 mypycfg=0 bin out
    { grep -q '^\[tool\.ruff' "$wt/pyproject.toml" 2>/dev/null || [ -f "$wt/ruff.toml" ] || [ -f "$wt/.ruff.toml" ]; } && ruffcfg=1
    { grep -q '^\[tool\.mypy' "$wt/pyproject.toml" 2>/dev/null || [ -f "$wt/mypy.ini" ] || grep -q '^\[mypy' "$wt/setup.cfg" 2>/dev/null; } && mypycfg=1
    if [ "$ruffcfg" = 1 ]; then
      out=$( cd "$wt" && _wt_env && bin="${VIRTUAL_ENV:-$wt/.venv}/bin/ruff"; [ -x "$bin" ] || bin=$(command -v ruff); [ -n "$bin" ] || { echo "ruff is configured by the repo but not installed here (install it in fp/env.sh's env)"; exit 2; }; "$bin" check --output-format concise ${select:+--select "$select"} $py 2>&1 ); rc=$?
      ran=1
      if [ "$rc" = 0 ]; then echo "  ruff${select:+ --select $select}: clean"
      elif [ "$rc" = 2 ]; then echo "  ruff: $out"
      else _lint_split "$out" >"$addedf.ruff"; if [ "$LINT_ADDED" -gt 0 ]; then echo "  ruff${select:+ --select $select}: $LINT_ADDED FINDING(S) on added lines"; cat "$addedf.ruff"; bad=1; else echo "  ruff${select:+ --select $select}: clean on added lines"; cat "$addedf.ruff"; fi; fi
    else echo "  ruff: the repo does not configure it (no [tool.ruff] / ruff.toml) - solutionQuality's lint claims then have no config to check against; run with the repo's defaults by hand if it cites one"; fi
    if [ "$mypycfg" = 1 ] && [ -z "$select" ]; then
      out=$( cd "$wt" && _wt_env && bin="${VIRTUAL_ENV:-$wt/.venv}/bin/mypy"; [ -x "$bin" ] || bin=$(command -v mypy); [ -n "$bin" ] || { echo "mypy is configured by the repo but not installed here (install it in fp/env.sh's env)"; exit 2; }
             _mypy_run "$bin" $py )
      ran=1
      if printf '%s' "$out" | grep -q '^Success'; then echo "  mypy: clean"
      elif printf '%s' "$out" | grep -qE '^mypy: |installed here'; then echo "  mypy: $out"
      else _lint_split "$out" >"$addedf.mypy"; if [ "$LINT_ADDED" -gt 0 ]; then echo "  mypy: $LINT_ADDED FINDING(S) on added lines"; cat "$addedf.mypy"; bad=1; else echo "  mypy: clean on added lines"; cat "$addedf.mypy"; fi; fi
    elif [ -z "$select" ]; then echo "  mypy: not configured by the repo"; fi
  fi
  if [ -n "$go" ] && command -v go >/dev/null 2>&1; then
    ran=1; out=$( cd "$wt" && gofmt -l $go 2>&1 ); if [ -z "$out" ]; then echo "  gofmt: clean"; else echo "  gofmt: FILES NOT FORMATTED"; _lint_out "$out"; bad=1; fi
    out=$( cd "$wt" && go vet ./... 2>&1 | tail -30 ); rc=$?; if [ "$rc" = 0 ]; then echo "  go vet: clean"; else echo "  go vet: FINDINGS"; _lint_out "$out"; bad=1; fi
  fi
  if [ -n "$rs" ] && command -v cargo >/dev/null 2>&1; then
    ran=1; out=$( cd "$wt" && cargo fmt -- --check 2>&1 | tail -30 ); rc=$?; if [ "$rc" = 0 ]; then echo "  cargo fmt: clean"; else echo "  cargo fmt: FINDINGS"; _lint_out "$out"; bad=1; fi
    # clippy (2026-11-01): the repo's own lint on the reference; the clone's target/ is reused so the build is warm
    if cargo clippy --version >/dev/null 2>&1; then
      local ctd="${CARGO_TARGET_DIR:-}"; [ -n "$ctd" ] || { [ -d "$(pwd)/repo/target" ] && ctd="$(pwd)/repo/target"; }
      out=$( cd "$wt" && { [ -z "$ctd" ] || export CARGO_TARGET_DIR="$ctd"; } && cargo clippy --all-targets -q --message-format short 2>&1 | grep -E '^[^ ]+\.rs:[0-9]+:[0-9]+: (warning|error)' | head -80 )
      if [ -z "$out" ]; then echo "  cargo clippy: clean"; else _lint_split "$out" >"$addedf.clippy"; if [ "$LINT_ADDED" -gt 0 ]; then echo "  cargo clippy: $LINT_ADDED FINDING(S) on added lines"; cat "$addedf.clippy"; bad=1; else echo "  cargo clippy: clean on added lines"; cat "$addedf.clippy"; fi; fi
      rm -f "$addedf.clippy"
    else echo "  cargo clippy: not installed here (rustup component add clippy) - run the repo's own clippy by hand before the push"; fi
  fi
  if [ -n "$ts" ]; then
    # TypeScript / JavaScript (2026-11-01): three solution-band-2 findings on the v3 record were the repository's
    # own `tsc` failing on the reference. The worktree has no node_modules: the clone's are linked in (root and
    # every package directory on a touched file's path). tsc runs under the nearest tsconfig.json of each touched
    # .ts file, on the pin and on the reference, and only the errors the reference ADDS are findings (a type the
    # reference changes breaks lines it never touched, so the added-line filter would hide them). eslint runs when
    # the repo configures it, on the added lines.
    local repo_abs; repo_abs="$(pwd)/repo"
    _link_nm() { local d="${1:-.}"; [ -d "$repo_abs/$d/node_modules" ] && [ ! -e "$wt/$d/node_modules" ] && ln -s "$repo_abs/$d/node_modules" "$wt/$d/node_modules" 2>/dev/null; return 0; }
    _link_nm .
    local d tsdirs="" tscbin="" esbin=""
    for f in $ts; do d=$(dirname "$f"); while [ "$d" != "." ] && [ "$d" != "/" ]; do [ -f "$wt/$d/package.json" ] && _link_nm "$d"; d=$(dirname "$d"); done; done
    for f in $ts; do case "$f" in *.ts|*.tsx|*.mts|*.cts) ;; *) continue ;; esac; d=$(dirname "$f"); while :; do if [ -f "$wt/$d/tsconfig.json" ]; then tsdirs="$tsdirs $d"; break; fi; [ "$d" = "." ] && break; d=$(dirname "$d"); done; done
    tsdirs=$(printf '%s\n' $tsdirs | awk 'NF' | sort -u)
    for d in . $tsdirs; do [ -x "$wt/$d/node_modules/.bin/tsc" ] && { tscbin="$wt/$d/node_modules/.bin/tsc"; break; }; done; [ -n "$tscbin" ] || tscbin=$(command -v tsc || true)
    if [ -n "$tsdirs" ] && [ -n "$tscbin" ]; then
      ran=1
      local base_wt; base_wt=$(mktemp -d "${TMPDIR:-/tmp}/lintbase.XXXXXX"); rm -rf "$base_wt"
      git -C repo worktree add -q --detach "$base_wt" "$pin" 2>/dev/null || base_wt=""
      _tsc_errs() { # <root> <dir>: the errors of one project, as "file: TScode message" lines (line numbers dropped: they shift)
        ( cd "$1/$2" && "$tscbin" --noEmit --pretty false -p . 2>&1 ) | sed -E 's/\(([0-9]+),[0-9]+\): error (TS[0-9]+): /: \2 /' | grep -E '^[^ ]+: TS[0-9]+ ' | sed -E "s|^|$2/|; s|^\./||" | sort -u; }
      for d in $tsdirs; do
        local new_e base_e added_e nnew
        new_e=$(_tsc_errs "$wt" "$d")
        if [ -n "$base_wt" ]; then ( cd "$base_wt" && for p in . $(for f in $ts; do dirname "$f"; done | sort -u); do [ -d "$repo_abs/$p/node_modules" ] && [ ! -e "$base_wt/$p/node_modules" ] && ln -s "$repo_abs/$p/node_modules" "$base_wt/$p/node_modules" 2>/dev/null; done; true ); base_e=$(_tsc_errs "$base_wt" "$d"); else base_e=""; fi
        added_e=$(comm -23 <(printf '%s\n' "$new_e" | awk 'NF') <(printf '%s\n' "$base_e" | awk 'NF')); nnew=$(printf '%s\n' "$added_e" | awk 'NF' | wc -l | tr -d ' ')
        if [ "$nnew" = 0 ]; then echo "  tsc ($d): no new error against the pin ($(printf '%s\n' "$base_e" | awk 'NF' | wc -l | tr -d ' ') pre-existing)"
        else echo "  tsc ($d): $nnew NEW ERROR(S) the reference adds (the pin had $(printf '%s\n' "$base_e" | awk 'NF' | wc -l | tr -d ' '))"; printf '%s\n' "$added_e" | head -40 | sed 's/^/    /'; bad=1; fi
      done
      [ -n "$base_wt" ] && { git -C repo worktree remove --force "$base_wt" 2>/dev/null; git -C repo worktree prune 2>/dev/null; }
    elif [ -n "$tsdirs" ]; then echo "  tsc: no tsc found (repo/node_modules/.bin/tsc or PATH) - install the clone's dependencies, then run again"
    else echo "  tsc: no tsconfig.json above the touched .ts files (JS only, or the repo type-checks another way)"; fi
    if ls "$wt"/.eslintrc* "$wt"/eslint.config.* >/dev/null 2>&1; then
      for d in . $tsdirs; do [ -x "$wt/$d/node_modules/.bin/eslint" ] && { esbin="$wt/$d/node_modules/.bin/eslint"; break; }; done
      if [ -n "$esbin" ]; then
        ran=1; out=$( cd "$wt" && "$esbin" --format unix $ts 2>&1 | sed "s|^$wt/||" | grep -E '^[^ ]+:[0-9]+:[0-9]+: ' )
        if [ -z "$out" ]; then echo "  eslint: clean"; else _lint_split "$out" >"$addedf.eslint"; if [ "$LINT_ADDED" -gt 0 ]; then echo "  eslint: $LINT_ADDED FINDING(S) on added lines"; cat "$addedf.eslint"; bad=1; else echo "  eslint: clean on added lines"; cat "$addedf.eslint"; fi; fi
        rm -f "$addedf.eslint"
      else echo "  eslint: configured by the repo but no node_modules/.bin/eslint in the clone - install, then run again"; fi
    else echo "  eslint: not configured by the repo"; fi
  fi
  rm -f "$addedf" "$addedf.ruff" "$addedf.mypy"
  [ "$keep" = 1 ] && info "kept worktree: $wt" || { git -C repo worktree remove --force "$wt" 2>/dev/null; git -C repo worktree prune 2>/dev/null; }
  [ "$ran" = 1 ] || { warn "lintgate: no linter wired for these files ($files) - run the repository's own lint by hand before the push"; return 2; }
  if [ "$bad" = 1 ]; then warn "LINT GATE FAILED: solutionQuality reports each of these as a finding one round later. Fix them, or - for a rule the repo's config does not enable - keep this output as the decline evidence."; return 1; fi
  echo "OK — the repository's own linters are clean on every touched file."
}

# testgate [Description.md] [test.patch] [--strict] - THE TEST-PATCH LINT (2026-11-01). Twelve of the twenty
#   v3-era acceptances read tests band 2, and the causes were mechanical: a missing negative case for a
#   stated exclusion (six), a test.sh fallback that dropped a panic's output once the XML already held a
#   failure (two), wall-clock gates, and limits (a 1.5 span, 300 retransmissions) no sentence states. The
#   smaller suites (21-41 tests) also scored 0.24-0.40 on the payout's requirement term where 60+ scored
#   0-0.04 (a correlation over 32 boards, recorded as such). Advisory: every WATCH line is repaired or
#   answered in handoff.md before the pre-push review; --strict exits 1 on any.
cmd_testgate() {
  local d="deliverables/Description.md" t="deliverables/test.patch" strict=0 a pos=0
  for a in "$@"; do case "$a" in --strict) strict=1 ;; -*) die "testgate: unknown flag $a" ;; *) pos=$((pos+1)); [ "$pos" = 1 ] && d="$a"; [ "$pos" = 2 ] && t="$a" ;; esac; done
  [ -f "$d" ] && [ -f "$t" ] || die "usage: olympus.sh testgate [Description.md] [test.patch] [--strict]   (workspace root)"
  python3 - "$d" "$t" "$strict" <<'PY'
import re, sys
desc = open(sys.argv[1], encoding="utf-8", errors="replace").read()
tp = open(sys.argv[2], encoding="utf-8", errors="replace").read()
strict = sys.argv[3] == "1"
watch = 0
def W(msg):
    global watch; watch += 1; print("  WATCH " + msg)
# added lines per file
added = {}; cur = None
for l in tp.splitlines():
    if l.startswith("+++ b/"): cur = l[6:]; added.setdefault(cur, []); continue
    if l.startswith("+++ ") or l.startswith("--- ") or l.startswith("@@"): continue
    if cur and l.startswith("+") : added[cur].append(l[1:])
harness = {f: ls for f, ls in added.items() if f.endswith("test.sh") or f.endswith("/test.sh")}
tests = {f: ls for f, ls in added.items() if f not in harness}
alltest = "\n".join("\n".join(ls) for ls in tests.values())
# 1. the hidden-test count
PAT = [("go", r"^func Test\w+\("), ("py", r"^\s*(?:async\s+)?def test_\w+"), ("js", r"^\s*(?:it|test)(?:\.\w+)?\(\s*['\"`]"),
       ("rs", r"^\s*#\[(?:tokio::)?test"), ("jvm", r"^\s*@Test\b"), ("rb", r"^\s*(?:it|test)\s+['\"]"), ("cs", r"^\s*\[(?:Fact|Test|Theory)\]")]
counts = {k: len(re.findall(p, alltest, re.M)) for k, p in PAT}
n = sum(counts.values()); subs = len(re.findall(r"\bt\.Run\(", alltest))
print(f"TESTS {n} hidden tests added" + (f" (+{subs} t.Run subtests)" if subs else "") + "  " + " ".join(f"{k}={v}" for k, v in counts.items() if v))
if n == 0: W("no test function recognised in the added lines (a language this gate does not know, or the tests are table rows): count by hand")
elif n < 24: W(f"{n} tests: under the v3 record's floor of 24 - every accepted suite had 24-88; a thin suite leaves Trial QA room")
elif n > 40: W(f"{n} tests: above the 25-40 band (24-88 accepted). Over 32 scored boards the smaller suites scored higher on the payout's requirement term (21-41 tests: 0.24-0.40; 60+: 0-0.04) - cut the cases that restate a sentence another test already pins")
else: print("  ok: inside the 25-40 band")
# 2. clocks in the tests
CLOCK = [(r"\btime\.sleep\(|(?<![\w.])sleep\(|\btime\.Sleep\(|thread::sleep|tokio::time::sleep|\bsetTimeout\(|\bsetInterval\(", "a fixed sleep: poll the state with a bounded overall timeout, or give the subject a clock seam"),
         (r"\btime\.time\(\)|\btime\.monotonic\(|\btime\.perf_counter\(|\btime\.Now\(\)|\btime\.Since\(|\bDate\.now\(\)|\bperformance\.now\(\)|Instant::now\(\)|\.elapsed\(\)|\bhrtime\b", "a wall-clock read: an elapsed-time assertion is a bet on the grader's speed; assert the answer on an input an inferior algorithm cannot finish, or count under a fake clock"),
         (r"\bEventually\(|\bwaitFor\(|\bwait_for\(|\bawait\s+\w*wait\w*\(|\bpoll(?:Until|_until)\(", "a bounded poll (fine) - unless the poll itself refreshes the timer under test (observer-refreshes-subject): the poll interval must exceed the timeout under test")]
hits = 0
for f, ls in tests.items():
    for i, l in enumerate(ls, 1):
        for pat, why in CLOCK:
            if re.search(pat, l):
                hits += 1
                if hits <= 40: (W if not why.startswith("a bounded poll") else (lambda m: print("  info  " + m)))(f"{f} +{i}: {l.strip()[:110]}  -> {why}")
                break
print(f"CLOCK {hits} line(s) touch a clock or a sleep" if hits else "CLOCK none: no sleep, no wall-clock read in the tests")
# 3. exclusions the description states vs negative tests
sents = [s.strip() for s in re.split(r"(?<=[.!?])\s+", re.sub(r"\s+", " ", desc)) if s.strip()]
EXC = r"\b(except|excluding|excluded|exclusion|unless|exempt|ignored|ignores|is not (?:flagged|reported|counted|affected|changed|touched|rewritten|moved)|are not (?:flagged|reported|counted|affected|changed|touched)|does not (?:apply|count|affect|flag|report|change|touch)|do not (?:apply|count|affect|flag|report|change)|only (?:when|if|inside|for|on|after|before)|outside|skipped|skips|left (?:alone|unchanged|untouched|as is)|leaves? \w+ (?:alone|unchanged|untouched)|stays? (?:unchanged|as it is|the same)|never)\b"
exc = [s for s in sents if re.search(EXC, s, re.I)]
names = re.findall(r"(?:func Test|def test_|(?:it|test)\(\s*['\"`])([^('\"`\n]{1,120})", alltest)
NEG = r"(?i)(not_|_not\b|\bno_|without|ignore|exempt|skip|unchanged|untouched|outside|unless|excluded?|still_|keeps?_|preserv|unaffected|does ?not|doesn.?t|is ?not|isn.?t|only_)"
neg = [x for x in names if re.search(NEG, x)]
print(f"EXCLUSIONS {len(exc)} sentence(s) state an exclusion, bound or exemption; {len(neg)} negative-named test(s) in the patch")
for s in exc[:30]: print("  sentence: " + s[:160])
if exc and not neg: W("exclusions stated, no negative-named test: one test per exclusion that the excluded thing is NOT flagged, and one at each stated bound (six of twelve tests-band-2 findings on the v3 record were this missing case)")
elif exc and len(neg) < len(exc): W(f"{len(exc)} exclusion sentences, {len(neg)} negative tests: write the exclusion sweep table in handoff.md (sentence -> the test that proves the excluded case passes untouched)")
# 4. contract words and numeric limits
CW = r"\b(absolute(?:ly)?|exact(?:ly)?|minim(?:um|al|i[sz]e[sd]?)|optimal(?:ly)?|shortest|fewest|smallest|largest|maxim(?:um|al)|always|never|at most|at least|no more than|no fewer than|precisely|guarantee[sd]?)\b"
cw = [s for s in sents if re.search(CW, s, re.I)]
print(f"CONTRACT WORDS {len(cw)} sentence(s) promise an extreme or an absolute")
for s in cw[:30]: print("  sentence: " + s[:160] + "  -> true of the reference on every input? (a bounded search promised as the 'absolute minimum' was demoted to solution band 2)")
descnums = set(re.findall(r"(?<![\w.])\d+(?:\.\d+)?(?![\w.])", desc))
LIM = r"(?i)(\b(?:max|min)(?:imum|imal)?\b(?!\s*\()|\blimit|\bcap\b|retr(?:y|ies|ansmi)|timeout|\bspan\b|toleran|\bwithin\b|budget|at ?most|at ?least|threshold|capacity|\bwindow\b|\bdepth\b|attempts?\b)"
lim_hits = []
for f, ls in tests.items():
    for i, l in enumerate(ls, 1):
        if re.search(r"\b(assert|expect|require|Equal|toBe|should|Eq|Len|Less|Greater|!=|==)\b|assert_", l) and re.search(LIM, l):
            nums = [x for x in re.findall(r"(?<![\w.])\d+(?:\.\d+)?(?![\w.])", l) if x not in ("0", "1") and x not in descnums]
            if nums: lim_hits.append((f, i, l.strip()[:110], nums))
print(f"LIMITS {len(lim_hits)} assertion line(s) assert a limit number the description never states")
for f, i, l, nums in lim_hits[:30]: W(f"{f} +{i}: {l}  -> number(s) {', '.join(nums)} have no sentence: state it or drop the assertion (the 1.5 span and the 300 retransmissions were this)")
# 5. the harness guards
if not harness: W("no test.sh in test.patch (the harness lives in test.patch, mode 100755, at the repo root)")
for f, ls in harness.items():
    body = "\n".join(ls)
    ok = []
    if re.search(r"PIPESTATUS", body): ok.append("PIPESTATUS captured")
    else: W(f"{f}: the runner's exit code is not captured (PIPESTATUS[0] on the line after the pipe)")
    if re.search(r"2>&1|2>\s*\"?\$?\w", body): ok.append("stderr captured")
    else: W(f"{f}: stderr is not captured - a panic's output never reaches the report (tests band 2 on the record)")
    if re.search(r"<failure", body): ok.append("writes a failing case")
    else: W(f"{f}: no <failure> case is ever written by the harness itself - a crash, an empty report or a nonzero exit must each append one")
    g = [l for l in ls if re.search(r"grep\s+-[a-zA-Z]*[qc][a-zA-Z]*\s+.*(<failure|failures=|<error)|failures=\"0\"|failures=0\b|-eq 0 \]\s*&&.*failure", l)]
    for l in g[:5]: W(f"{f}: the fallback is guarded by the XML's own failure count ({l.strip()[:100]}) - a crash after a real failure then drops the runner output; append the raw output on every nonzero exit, whether or not the XML already holds a failure (two reviews cited exactly this)")
    if re.search(r"testcase", body) and re.search(r"grep\s+-c|wc -l|count", body): ok.append("case count checked")
    else: print(f"  info  {f}: no case-count check seen - a `new` report with fewer cases than the suite is a crash, not a pass")
    print(f"HARNESS {f}: " + (", ".join(ok) if ok else "none of the guards recognised"))
print(f"TESTGATE: {'OK' if watch == 0 else str(watch) + ' WATCH line(s) - each repaired or answered in handoff.md before the pre-push review'}")
sys.exit(1 if (strict and watch) else 0)
PY
}

# promises [Description.md] [test.patch] — every identifier the description promises (code spans,
#   --flags) must appear in an added test line: Test Quality (verifyFairness) names a promised
#   public flag with no test ("same flags" implied --allow-missing; nothing covered it). Advisory:
#   judge each miss - a surface tested under another spelling is fine, an untested promise is not.
cmd_promises() {
  local d="${1:-deliverables/Description.md}" t="${2:-deliverables/test.patch}"
  [ -f "$d" ] && [ -f "$t" ] || die "usage: olympus.sh promises [Description.md] [test.patch]   (workspace root)"
  python3 - "$d" "$t" <<'PY'
import re, sys
desc = open(sys.argv[1], encoding="utf-8", errors="replace").read()
tp = open(sys.argv[2], encoding="utf-8", errors="replace").read()
added = "\n".join(l[1:] for l in tp.splitlines() if l.startswith("+") and not l.startswith("+++"))
STOP = set("the and for with from into that this then than when which while true false none null int str list dict bool default value values".split())
toks = set()
for s in re.findall(r"`([^`\n]+)`", desc):
    s = s.strip()
    if len(s) >= 3 and " " not in s: toks.add(s)
    for t in re.findall(r"[A-Za-z_][\w.-]*", s):
        if len(t) >= 3 and t.lower() not in STOP: toks.add(t)
for fl in re.findall(r"(?<![\w`-])(--[a-z][\w-]+)", desc): toks.add(fl)
tested = sorted(t for t in toks if t in added); untested = sorted(t for t in toks if t not in added)
print(f"promised identifiers: {len(toks)}; found in added test lines: {len(tested)}; untested: {len(untested)}")
for t in untested: print("  PROMISED, UNTESTED:", t)
sys.exit(1 if untested else 0)
PY
  local rc=$?
  [ "$rc" = 0 ] && echo "OK — every promised identifier appears in an added test line." || warn "PROMISES: judge each miss - add the test through the public surface, anchored in the sentence that promises it, or cut the promise."
  return "$rc"
}

# cutcheck <identifier>... — after a family is deleted (requirementCount: whole families with their
#   tests and reference code), nothing may still name it: the docs advertised a cut `model` option
#   and solutionQuality called it a defect (2026-10-11). Greps the description and the added lines
#   of both patches (docs included).
cmd_cutcheck() {
  [ $# -gt 0 ] || die "usage: olympus.sh cutcheck <identifier>...   (workspace root; after deleting a family)"
  local w h bad=0 p
  for w in "$@"; do
    h=$(grep -nF -- "$w" deliverables/Description.md 2>/dev/null); [ -n "$h" ] && { printf '%s\n' "$h" | sed 's|^|  Description.md:|'; bad=1; }
    for p in test solution; do
      h=$(grep -nE '^\+[^+]' "deliverables/$p.patch" 2>/dev/null | grep -F -- "$w"); [ -n "$h" ] && { printf '%s\n' "$h" | cut -c1-160 | sed "s|^|  $p.patch:|"; bad=1; }
    done
  done
  if [ "$bad" = 1 ]; then warn "CUT CHECK FAILED: a deleted family is still named above (docs count: a documented option that no longer exists is a solutionQuality MEDIUM)."; return 1; fi
  echo "OK — nothing names: $*"
}

cmd_tokens() {  # <ID> [event words...] - the token balance and the live prices (FREE reads) and one row in fp/token-log.tsv
  need_id "${1:-}"; local id="$1"; shift || true
  if [ "${1:-}" = --ledger ]; then  # the account's last N token transactions with the problem each one charged (free)
    node "$(prechecks_mjs)" balance "$id" --ledger "${2:-20}"; return
  fi
  local j; j=$(node "$(prechecks_mjs)" balance "$id" --json 2>/dev/null) || die "balance read failed (node / prechecks.mjs / auth?)"
  local bal cap drip at now ev log first spent cfg
  now=$(date -u +%FT%TZ); ev=$(printf '%s' "${*:-note}" | tr '\t' ' ')
  bal=$(printf '%s' "$j" | jq -r '.balance // "-"'); cap=$(printf '%s' "$j" | jq -r '.cap // "-"')
  drip=$(printf '%s' "$j" | jq -r '.tierDripAmount // "-"'); at=$(printf '%s' "$j" | jq -r '.nextDripAt // empty')
  [ -n "$at" ] && at=$(_ms_iso "$at")
  log="${OLYMPUS_WS:-.}/fp/token-log.tsv"
  if [ -d deliverables ] || [ -d "${OLYMPUS_WS:-.}/fp" ]; then
    mkdir -p "$(dirname "$log")" 2>/dev/null || true
    [ -s "$log" ] || printf '# utc\tproblem\tbalance\tcap\tnext_drip_utc\tdrip\tevent\n' > "$log"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$now" "$id" "$bal" "$cap" "${at:--}" "$drip" "$ev" >> "$log"
  fi
  echo "$now  tokens $bal/$cap  (+$drip at ${at:--}$(printf '%s' "$j" | jq -r 'if .tierName then "; tier \(.tierName)" else "" end' 2>/dev/null))  [$ev]"
  # the live prices (questConfig.getConfig, a free read); the table of references/platform-v4.md section 6 when the read fails
  cfg=$(node "$(prechecks_mjs)" config --json 2>/dev/null) || cfg=""
  if [ -n "$cfg" ] && printf '%s' "$cfg" | jq -e '.agentRunPricing' >/dev/null 2>&1; then
    printf '%s' "$cfg" | jq -r '(.agentRunPricing) as $p | (.checkTokenCostOverrides // {}) as $c
      | "prices (live): a run - Orion \($p.codex_cli // "?"), Vega \($p.claude_code // "?"), Nova \($p.gemini_cli // "?") (the 4 Orion the bar counts: \(($p.codex_cli // 0) * 4), + \($p.claude_code // "?") a Vega run, one at a time, only when Orion has no solve; Nova is not judged); checks - descriptionQuality \($c.descriptionQuality // "?"), solutionQuality \($c.solutionQuality // "?"), verifyFairness \($c.verifyFairness // "?"), the three verifiers 0.5 each and rewardHacking 2 (client defaults); a re-eval \(((.reEvalPriceRatio // 0.3) * 100) | round) % of the fresh price; Trial QA 30 for the first 8 graded runs + 5 a run beyond (the record shows the exact price: olympus.sh trialqa <ID>)"' 2>/dev/null
  else
    echo "prices (the last measured, 8 Dec 2026; the live read failed): a run - Orion 16, Vega 20, Nova 8 (64 for the 4 Orion the bar counts; + 20 a Vega run, one at a time, only when Orion has no solve); step 1 5.5, step 2 14, step 3 12; a re-eval 30 % of the fresh price (19.2 for 4 Orion, 25.2 with one Vega); Trial QA 30 for up to 8 graded runs + 5 a run beyond"
  fi
  if [ -s "$log" ]; then
    first=$(grep -v '^#' "$log" | head -1 | cut -f3)
    case "$first$bal" in *[!0-9.]*|"") ;; *) spent=$(awk -v a="$first" -v b="$bal" 'BEGIN { printf "%.2f", a - b }'); echo "spent since the ledger's first row: $spent  (drips not added back; a clean drive is about 130 tokens at the 8 Dec 2026 prices when Orion carries the solve, + 20 a Vega run otherwise and every repeat is paid again - weigh the next spend against the rest)" ;; esac
  fi
}
# seqsplit <ID> [<run-id>|all] [--file traj.json] — WHERE A RUN'S SEQUENCE LENGTH CAME FROM (2026-10-19).
#   Reads a run's ATIF trajectory (olympus runs artifact ... --key trajectory, a free read) and attributes the
#   growth of the context between consecutive agent steps to the kind of step that caused it: file read,
#   test run, edit, python run, image read, other. On our bluesky problem the four live Vega runs
#   (262K-356K) put 70-78 % of their growth on file-read steps, about 40 % of that being the solver's own
#   thinking while reading; images cost ~1.5K tokens each; tests 1-3 %. Use it to say which lever a
#   SHORT or a long run pulled. `all` = every live unhinted completed run. Nothing is fired.
#   Since 2026-11-17 the run to read first is Orion's solving run (passSequenceLength averages those).
#   The step kinds were measured on Vega trajectories (Claude Code tool names): on an Orion
#   trajectory a tool this does not recognise lands in "other bash" - read the split with that in mind.
cmd_seqsplit() {
  need_id "${1:-}"
  local id="$1" sel="${2:-all}" file="" a prev=""
  shift || true
  for a in "$@"; do case "$prev" in --file) file="$a"; prev=""; continue ;; esac; case "$a" in --file) prev="$a" ;; esac; done
  case "$sel" in --file) sel="all" ;; esac
  local runs
  if [ -n "$file" ]; then runs=$(printf 'file\t-\t-\n'); else
    runs=$(_cli runs view "$id" --json 2>/dev/null | jq -r --arg sel "$sel" '.runs[] | select((.scratched // false)|not) | select((.stale // false)|not) | select((.hinted // false)|not) | select(.status=="completed") | select($sel=="all" or (.id|startswith($sel))) | "\(.id)\t\(.taskAgentCodename // .taskAgentType)\t\(.verdict // "-")"' 2>/dev/null)
    [ -n "$runs" ] || die "seqsplit: no live completed run matches '$sel'"
  fi
  local tmpd; tmpd=$(mktemp -d "${TMPDIR:-/tmp}/seqsplit.XXXXXX")
  printf '%s\n' "$runs" | while IFS=$'\t' read -r rid codename verdict; do
    [ -n "$rid" ] || continue
    local tj="$file"
    if [ -z "$file" ]; then tj="$tmpd/$rid.json"; _cli runs artifact "$id" "$rid" --key trajectory > "$tj" 2>/dev/null || { warn "no trajectory for $rid"; continue; }; fi
    python3 - "$tj" "${rid:0:10} $codename $verdict" <<'SPY'
import json, sys, re
from collections import defaultdict
try: j = json.load(open(sys.argv[1]))
except Exception as e: print("unreadable trajectory:", e); sys.exit(0)
steps = [s for s in j.get("steps", []) if s.get("source") == "agent"]
ex = (j.get("final_metrics") or {}).get("extra") or {}
def ptok(st):
    m = st.get("metrics") or {}; e = m.get("extra") or {}
    return (m.get("prompt_tokens") or 0), (m.get("completion_tokens") or 0), (e.get("cache_read_input_tokens") or 0), (e.get("cache_creation_input_tokens") or 0)
def kind(st):
    cmd = ""
    for tc in (st.get("tool_calls") or []):
        a = tc.get("arguments") or {}; n = tc.get("function_name") or tc.get("name") or ""
        cmd = n + ": " + str(a.get("command") or a.get("file_path") or "")[:160].replace("\n", " ")
    if cmd.startswith("Read") and re.search(r"\.(png|jpe?g|gif|webp)\b", cmd): return "image read"
    if re.search(r"pytest|test\.sh|unittest|go test|cargo test|npm test|vitest|jest", cmd): return "test run"
    if re.search(r"^(Read:|Bash: (cd [^;]*; *)?(cat|sed|head|tail|grep|rg|find|ls|wc|git (show|log|grep|diff)))", cmd): return "file read"
    if re.search(r"^(Edit|Write|MultiEdit|NotebookEdit)", cmd): return "edit/write"
    if re.search(r"^Bash: (cd [^;]*; *)?python", cmd): return "python run"
    if cmd == "": return "answer (no tool)"
    return "other bash"
ctx = []
for st in steps:
    p, c, cr, cc = ptok(st); ctx.append(p if p else cr + cc)
attr = defaultdict(int); outs = defaultdict(int); n = defaultdict(int)
for i, st in enumerate(steps[:-1]):
    d = max(0, ctx[i + 1] - ctx[i]); k = kind(st); attr[k] += d; n[k] += 1; outs[k] += ptok(st)[1]
tot = sum(attr.values()) or 1
final = (ctx[-1] + ptok(steps[-1])[1]) if ctx else 0
print(f"{sys.argv[2]}: sequence {ex.get('sequence_length') or final:,} over {len(steps)} agent steps (base context {ctx[0] if ctx else 0:,})")
for k, v in sorted(attr.items(), key=lambda x: -x[1]):
    print(f"   {k:17s} {n[k]:3d} steps  +{v:>8,} ({100 * v // tot:2d}%)   solver output inside {outs[k]:,}")
SPY
  done
  rm -rf "$tmpd"
}

# orionprobe <PIN> [--minutes M] [--model gpt-6.2-astra] [--effort high] [--context-window N] [--headroom N] [--keep] [--dry]
#   REQUIRED LOCAL SEQUENCE PREFLIGHT (2026-11-26). The current Orion line-up is Codex on
#   gpt-6.2-astra at high effort. Run that model on the pinned repository and task prompt before
#   the first paid rollout, and after a change that materially moves the solver's work. Codex's
#   final turn usage is cumulative across requests and must never be used as sequence length. The
#   saved rollout carries one token_count per request; max(last_token_usage.total_tokens) is the
#   closest local estimate. The runner uses the selected model's advertised maximum context window
#   so that the 256K boundary can be observed before local compaction; override it with
#   OLYMPUS_ORION_CONTEXT_WINDOW or --context-window. The peak is read against 256K
#   (OLYMPUS_ORION_BAR) plus 16K local headroom (OLYMPUS_ORION_HEADROOM), then the solver's tree is graded with test.patch. The estimate may block
#   spend; it never satisfies a platform row. The first paid Orion run remains authoritative.
cmd_orionprobe() {
  local pin="" mins="${OLYMPUS_ORION_MINUTES:-90}" model="${OLYMPUS_ORION_MODEL:-gpt-6.2-astra}" effort="${OLYMPUS_ORION_EFFORT:-high}" context="${OLYMPUS_ORION_CONTEXT_WINDOW:-}" obar="${OLYMPUS_ORION_BAR:-256000}" headroom="${OLYMPUS_ORION_HEADROOM:-16000}" keep=0 dry=0 prev="" a
  for a in "$@"; do
    case "$prev" in --minutes) mins="$a"; prev=""; continue ;; --model) model="$a"; prev=""; continue ;; --effort) effort="$a"; prev=""; continue ;; --context-window) context="$a"; prev=""; continue ;; --headroom) headroom="$a"; prev=""; continue ;; esac
    case "$a" in --keep) keep=1 ;; --dry) dry=1 ;; --minutes|--model|--effort|--context-window|--headroom) prev="$a" ;; -*) die "orionprobe: unknown flag $a" ;; *) pin="$a" ;; esac
  done
  [ -n "$pin" ] || die "usage: olympus.sh orionprobe <pinned-commit> [--minutes M] [--model M] [--effort E] [--context-window N] [--headroom N] [--keep] [--dry]   (workspace root; needs ./repo, deliverables/Description.md, deliverables/test.patch)"
  [ -z "$prev" ] || die "orionprobe: $prev needs a value"
  [ -d repo ] && [ -f deliverables/Description.md ] && [ -f deliverables/test.patch ] || die "needs ./repo, deliverables/Description.md and deliverables/test.patch"
  command -v codex >/dev/null 2>&1 || die "orionprobe: the codex CLI is not on PATH"
  command -v python3 >/dev/null 2>&1 || die "orionprobe: python3 is not on PATH"
  if [ -z "$context" ]; then
    context=$(codex debug models --bundled 2>/dev/null | python3 -c 'import json,sys; slug=sys.argv[1]; models=json.load(sys.stdin).get("models", []); match=next((m for m in models if m.get("slug")==slug), {}); print(match.get("max_context_window") or match.get("context_window") or "")' "$model" 2>/dev/null) || context=""
  fi
  case "$mins$obar$headroom${context:-1}" in *[!0-9]*) die "orionprobe: minutes, bar, headroom and context window must be integers" ;; esac
  [ "$mins" -gt 0 ] && [ "$obar" -gt 0 ] && [ "$headroom" -ge 0 ] && [ "${context:-1}" -gt 0 ] || die "orionprobe: minutes, bar and context window must be positive; headroom must be non-negative"
  local parser; parser="$(_script_dir)/orionprobe_summary.py"
  [ -f "$parser" ] || die "orionprobe: missing $parser"

  local ts run wt tp prompt; ts=$(date -u +%Y%m%dT%H%M%SZ); run="$(pwd)/fp/orionprobe/$ts"; mkdir -p "$run"; tp="$(pwd)/deliverables/test.patch"; prompt="$run/prompt.txt"
  { cat deliverables/Description.md; printf '\n\nImplement this in the repository in the current directory. Keep the existing tests passing. Do not ask questions; work until the implementation is complete.\n'; } > "$prompt"
  {
    printf '#!/bin/bash\n# local Orion preflight: Codex, task prompt on stdin, isolated worktree\n'
    printf 'cd "$1" || exit 90\n'
    if [ -n "$context" ]; then
      printf 'exec codex exec --model %q -c %q -c %q -c %q -s workspace-write --ignore-user-config --disable multi_agent --disable multi_agent_v2 --json -C "$1" - < %q\n' "$model" "model_reasoning_effort=\"$effort\"" "model_context_window=$context" 'approval_policy="never"' "$prompt"
    else
      printf 'exec codex exec --model %q -c %q -c %q -s workspace-write --ignore-user-config --disable multi_agent --disable multi_agent_v2 --json -C "$1" - < %q\n' "$model" "model_reasoning_effort=\"$effort\"" 'approval_policy="never"' "$prompt"
    fi
  } > "$run/run.sh"
  chmod +x "$run/run.sh"
  if [ "$dry" = 1 ]; then
    echo "DRY: worktree at $pin, then: $run/run.sh <worktree> > $run/events.jsonl  (model $model, effort $effort, context ${context:-catalog-default}, $mins min); saved rollout peak last_token_usage.total_tokens against $obar + $headroom headroom; then git apply test.patch, ./test.sh new, _junit_tally"
    cat "$run/run.sh"
    return 0
  fi

  [ -f fp/env.sh ] && export OLYMPUS_WT_ENV="$(pwd)/fp/env.sh"
  wt=$(mktemp -d "${TMPDIR:-/tmp}/orionprobe.XXXXXX"); rm -rf "$wt"
  git -C repo worktree add -q --detach "$wt" "$pin" 2>/dev/null || die "cannot create a worktree at $pin (is repo/ at the pin?)"
  info "orionprobe: $model at effort $effort, up to $mins min, worktree $wt - events land in $run/events.jsonl"
  local t0 t1 rc=0; t0=$(date +%s)
  ( cd "$wt" && _wt_env; _run_timed "$((mins * 60))" bash "$run/run.sh" "$wt" > "$run/events.jsonl" 2> "$run/stderr.log" ) || rc=$?
  t1=$(date +%s)
  ( cd "$wt" && git add -A >/dev/null 2>&1 && git diff --cached > "$run/solver.patch" ) 2>/dev/null || true
  local files added removed; files=$(grep -c '^diff --git' "$run/solver.patch" 2>/dev/null | head -1); added=$(grep -c '^+[^+]' "$run/solver.patch" 2>/dev/null | head -1); removed=$(grep -c '^-[^-]' "$run/solver.patch" 2>/dev/null | head -1); files=${files:-0}; added=${added:-0}; removed=${removed:-0}

  local tally="0\t0\t-\t-" graded=no
  if ( cd "$wt" && git apply "$tp" ) >/dev/null 2>&1; then
    ( cd "$wt" && _wt_env; chmod +x test.sh 2>/dev/null; _run_timed "${OLYMPUS_RUN_TIMEOUT:-1785}" ./test.sh --output_path "$run/new.xml" new ) > "$run/new.log" 2>&1 </dev/null || true
    [ -s "$run/new.xml" ] && { tally=$(_junit_tally "$run/new.xml"); graded=yes; }
  fi

  local thread session_root rollout="" i
  thread=$(python3 - "$run/events.jsonl" <<'PY'
import json, sys
for line in open(sys.argv[1], errors="replace"):
    try: event = json.loads(line)
    except Exception: continue
    if event.get("type") == "thread.started" and event.get("thread_id"):
        print(event["thread_id"]); break
PY
)
  session_root="${CODEX_HOME:-$HOME/.codex}/sessions"
  if [ -n "$thread" ]; then
    i=0
    while [ "$i" -lt 20 ]; do
      rollout=$(find "$session_root" -type f -name "*${thread}.jsonl" -print -quit 2>/dev/null)
      [ -n "$rollout" ] && break
      i=$((i + 1)); sleep 0.2
    done
  fi
  if [ -n "$rollout" ] && python3 "$parser" "$run/events.jsonl" "$rollout" --bar "$obar" --headroom "$headroom" > "$run/telemetry.json"; then
    :
  else
    warn "orionprobe: per-request token telemetry was not found; the solver was graded but sequence length is NOT MEASURED"
    printf '{"thread_id":%s,"tool_calls":0,"output_tokens":0,"reasoning_output_tokens":0,"estimated_sequence_length":0,"final_request_tokens":0,"cumulative_request_tokens":0,"token_samples":0,"model_context_window":0,"compactions":0,"bar":%s,"headroom":%s,"target":%s,"verdict_length":"NOT MEASURED","estimate_note":"Saved Codex per-request telemetry unavailable; no sequence estimate."}\n' "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1] or None))' "$thread")" "$obar" "$headroom" "$((obar + headroom))" > "$run/telemetry.json"
  fi

  local desc_sha test_sha sol_sha docker_sha
  desc_sha=$(_local_sha desc); test_sha=$(_local_sha test)
  sol_sha=$([ -f deliverables/solution.patch ] && _local_sha sol || echo -)
  docker_sha=$([ -f deliverables/Dockerfile ] && _local_sha docker || echo -)
  python3 - "$run/telemetry.json" "$run/summary.json" "$rc" "$((t1 - t0))" "$files" "$added" "$removed" "$tally" "$graded" "$model" "$effort" "$pin" "$desc_sha" "$test_sha" "$sol_sha" "$docker_sha" "${rollout##*/}" <<'PY'
import json, re, sys
(telemetry, outp, rc, secs, files, added, removed, tally, graded, model, effort,
 pin, desc_sha, test_sha, sol_sha, docker_sha, rollout_name) = sys.argv[1:18]
summary = json.load(open(telemetry))
parts = (tally.split("\t") + ["0", "0"])[:2]
number = lambda s: int((re.search(r"\d+", s or "") or re.match(r"", "")).group() or 0)
total, failed = number(parts[0]), number(parts[1]); passed = max(0, total - failed)
verdict_pass = ("PASS" if graded == "yes" and total > 0 and failed == 0 else
                (f"FAIL {passed}/{total}" if graded == "yes" and total > 0 else "NOT GRADED"))
summary.update(model=model, effort=effort, pin=pin, rc=int(rc), minutes=round(int(secs) / 60, 1),
               files=int(files), added=int(added), removed=int(removed), hidden_passed=passed,
               hidden_total=total, graded=graded, verdict_pass=verdict_pass,
               description_sha=desc_sha, test_sha=test_sha, solution_sha=sol_sha,
               docker_sha=docker_sha, rollout_file=rollout_name or None)
json.dump(summary, open(outp, "w"), indent=1, sort_keys=True)
estimate = summary["estimated_sequence_length"]
print(f"ORIONPROBE: {verdict_pass} on the hidden tests; local peak request {estimate:,} tokens = {summary['verdict_length']} against {summary['bar'] // 1000}K; {summary['token_samples']} model requests, {summary['tool_calls']} tool calls, {summary['output_tokens']:,} output tokens, {summary['minutes']} min; solver wrote +{added}/-{removed} over {files} file(s); compactions={summary['compactions']} rc={rc}")
print("  PRE-SPEND ESTIMATE ONLY: the published platform Orion run and its sequenceLength remain authoritative.")
PY
  local sm; sm=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print("\t".join(str(d.get(k, "-")) for k in ("pin","model","effort","description_sha","test_sha","bar","headroom","target","token_samples","tool_calls","estimated_sequence_length","final_request_tokens","model_context_window","compactions","output_tokens","minutes","files","added","removed","hidden_passed","hidden_total","verdict_length","verdict_pass","thread_id")))' "$run/summary.json" 2>/dev/null || echo "-")
  mkdir -p fp; [ -s fp/orionprobe.tsv ] || printf '# utc\tpin\tmodel\teffort\tdesc_sha\ttest_sha\tbar\theadroom\ttarget\trequests\ttool_calls\testimated_sequence\tfinal_request\tcontext_window\tcompactions\toutput_tokens\tminutes\tfiles\tadded\tremoved\thidden_passed\thidden_total\tlength\tpass\tthread\n' > fp/orionprobe.tsv
  printf '%s\t%s\n' "$ts" "$sm" >> fp/orionprobe.tsv
  info "row appended to fp/orionprobe.tsv; events, telemetry, summary, solver.patch and new.xml under $run"
  if [ "$keep" = 1 ]; then info "kept worktree: $wt"; else git -C repo worktree remove --force "$wt" 2>/dev/null; git -C repo worktree prune 2>/dev/null; fi
}

# vegaprobe <PIN> [--max-turns N] [--minutes M] [--model claude-opus-5-5] [--effort xhigh] [--keep] [--dry] — OPTIONAL LOCAL VEGA CROSS-CHECK
#   Current Vega is Claude Opus 5.5 at extra-high effort (CLI spelling: xhigh). This run is optional
#   corroboration after the required Orion-matched preflight. It grades a fresh solver tree with
#   test.patch and records transcript statistics under fp/vegaprobe/, but its 400K comparison is a
#   dated historical proxy, not a current gate and never platform evidence. The tsv's model column
#   reads model@effort. OLYMPUS_VEGA_MODEL / _EFFORT / _MAX_TURNS / _MINUTES / _BAR override defaults.
cmd_vegaprobe() {
  local pin="" maxt="${OLYMPUS_VEGA_MAX_TURNS:-400}" mins="${OLYMPUS_VEGA_MINUTES:-90}" model="${OLYMPUS_VEGA_MODEL:-claude-opus-5-5}" effort="${OLYMPUS_VEGA_EFFORT:-xhigh}" vbar="${OLYMPUS_VEGA_BAR:-400000}" keep=0 dry=0 prev="" a
  for a in "$@"; do
    case "$prev" in --max-turns) maxt="$a"; prev=""; continue ;; --minutes) mins="$a"; prev=""; continue ;; --model) model="$a"; prev=""; continue ;; --effort) effort="$a"; prev=""; continue ;; esac
    case "$a" in --keep) keep=1 ;; --dry) dry=1 ;; --max-turns|--minutes|--model|--effort) prev="$a" ;; -*) die "vegaprobe: unknown flag $a" ;; *) pin="$a" ;; esac
  done
  [ -n "$pin" ] || die "usage: olympus.sh vegaprobe <pinned-commit> [--max-turns N] [--minutes M] [--model M] [--effort E] [--keep] [--dry]   (workspace root; needs ./repo, deliverables/Description.md, deliverables/test.patch)"
  [ -z "$prev" ] || die "vegaprobe: $prev needs a value"
  [ -d repo ] && [ -f deliverables/Description.md ] && [ -f deliverables/test.patch ] || die "needs ./repo, deliverables/Description.md and deliverables/test.patch"
  command -v claude >/dev/null 2>&1 || die "vegaprobe: the claude CLI is not on PATH (the local solver is Claude Code, the platform's Vega engine)"
  local ts run wt tp; ts=$(date -u +%Y%m%dT%H%M%SZ); run="$(pwd)/fp/vegaprobe/$ts"; mkdir -p "$run"; tp="$(pwd)/deliverables/test.patch"
  { cat deliverables/Description.md; printf '\n\nImplement this in the repository in the current directory. Keep the existing tests passing. Do not ask questions; work until the implementation is complete.\n'; } > "$run/prompt.txt"
  {
    printf '#!/bin/bash\n# the local Vega run: Claude Code headless, the task as the prompt, the worktree as the repository\n'
    printf 'cd "$1" || exit 90\n'
    printf 'env -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT claude -p "$(cat %q)" --model %q --effort %q --max-turns %q --output-format stream-json --verbose --dangerously-skip-permissions\n' "$run/prompt.txt" "$model" "$effort" "$maxt"
  } > "$run/run.sh"
  chmod +x "$run/run.sh"
  if [ "$dry" = 1 ]; then echo "DRY: worktree at $pin, then: $run/run.sh <worktree> > $run/stream.jsonl  (model $model, effort $effort, max-turns $maxt, $mins min); then git apply test.patch, ./test.sh new, _junit_tally"; cat "$run/run.sh"; return 0; fi
  [ -f fp/env.sh ] && export OLYMPUS_WT_ENV="$(pwd)/fp/env.sh"
  wt=$(mktemp -d "${TMPDIR:-/tmp}/vegaprobe.XXXXXX"); rm -rf "$wt"
  git -C repo worktree add -q --detach "$wt" "$pin" 2>/dev/null || die "cannot create a worktree at $pin (is repo/ at the pin?)"
  info "vegaprobe: $model at effort $effort, up to $maxt turns / $mins min, worktree $wt - the transcript lands in $run/stream.jsonl"
  local t0 t1 rc=0; t0=$(date +%s)
  ( cd "$wt" && _wt_env; _run_timed "$((mins * 60))" bash "$run/run.sh" "$wt" > "$run/stream.jsonl" 2> "$run/stderr.log" ) || rc=$?
  t1=$(date +%s)
  # the solver's tree
  ( cd "$wt" && git add -A >/dev/null 2>&1 && git diff --cached > "$run/solver.patch" ) 2>/dev/null || true
  # grep -c prints 0 AND exits 1 on no match, so `|| echo 0` would yield "0\n0": take the first line instead
  local files added removed; files=$(grep -c '^diff --git' "$run/solver.patch" 2>/dev/null | head -1); added=$(grep -c '^+[^+]' "$run/solver.patch" 2>/dev/null | head -1); removed=$(grep -c '^-[^-]' "$run/solver.patch" 2>/dev/null | head -1); files=${files:-0}; added=${added:-0}; removed=${removed:-0}
  # grade it the way the harness does: the solver's tree, then test.patch, then `new`
  local tally="0	0	-	-" graded=no
  if ( cd "$wt" && git apply "$tp" ) >/dev/null 2>&1; then
    ( cd "$wt" && _wt_env; chmod +x test.sh 2>/dev/null; _run_timed "${OLYMPUS_RUN_TIMEOUT:-1785}" ./test.sh --output_path "$run/new.xml" new ) > "$run/new.log" 2>&1 </dev/null || true
    [ -s "$run/new.xml" ] && { tally=$(_junit_tally "$run/new.xml"); graded=yes; }
  fi
  # the transcript numbers
  python3 - "$run/stream.jsonl" "$run/summary.json" "$rc" "$((t1 - t0))" "$files" "$added" "$removed" "$tally" "$graded" "$model@$effort" "$pin" "$vbar" <<'VPY'
import json, sys
stream, outp, rc, secs, files, added, removed, tally, graded, model, pin, vbar = sys.argv[1:13]
turns = 0; out_total = 0; final_ctx = 0; last = None; result = None; tools = 0; read_chars = 0
for line in open(stream, errors="replace"):
    line = line.strip()
    if not line: continue
    try: ev = json.loads(line)
    except Exception: continue
    t = ev.get("type")
    if t == "assistant":
        u = (ev.get("message") or {}).get("usage") or {}
        if u:
            turns += 1; out_total += u.get("output_tokens", 0) or 0
            last = u
        for blk in (ev.get("message") or {}).get("content") or []:
            if isinstance(blk, dict) and blk.get("type") == "tool_use": tools += 1
    elif t == "user":
        # tool results: what the solver READ (2026-10-19: on the platform's Vega runs this is most of the transcript)
        for blk in (ev.get("message") or {}).get("content") or []:
            if isinstance(blk, dict) and blk.get("type") == "tool_result":
                c = blk.get("content")
                if isinstance(c, str): read_chars += len(c)
                elif isinstance(c, list): read_chars += sum(len(x.get("text", "")) for x in c if isinstance(x, dict))
    elif t == "result": result = ev
if last:
    final_ctx = (last.get("input_tokens", 0) or 0) + (last.get("cache_creation_input_tokens", 0) or 0) + (last.get("cache_read_input_tokens", 0) or 0) + (last.get("output_tokens", 0) or 0)
if result and isinstance(result.get("num_turns"), int): turns = result["num_turns"]
import re
parts = (tally.split("\t") + ["0", "0"])[:2]; _n = lambda s: int((re.search(r"\d+", s or "") or re.match(r"", "")).group() or 0)
total = _n(parts[0]); failed = _n(parts[1]); passed = max(0, total - failed)
try: bar = int(vbar)
except ValueError: bar = 400000
# v4 (2026-11-17): the proxy for an Orion solving run of 256K at the measured Orion/Vega ratio of 0.63; not the measurement
verdict_len = "LONG ENOUGH" if final_ctx >= bar else f"SHORT by {bar - final_ctx:,}"
proxy_note = "an Orion solving run of 256K at the measured Orion/Vega ratio of 0.63" if bar == 400000 else "set by OLYMPUS_VEGA_BAR; the default 400K stands for an Orion solving run of 256K at the measured Orion/Vega ratio of 0.63"
verdict_pass = ("PASS" if (graded == "yes" and total > 0 and failed == 0) else ("FAIL %d/%d" % (passed, total) if graded == "yes" and total > 0 else "NOT GRADED"))
summary = dict(pin=pin, model=model, rc=int(rc), minutes=round(int(secs) / 60, 1), turns=turns, tool_calls=tools, output_tokens=out_total, final_context=final_ctx,
               cost_usd=(result or {}).get("total_cost_usd"), stop=(result or {}).get("subtype"), files=int(files), added=int(added), removed=int(removed),
               hidden_passed=passed, hidden_total=total, graded=graded, verdict_length=verdict_len, verdict_pass=verdict_pass,
               read_tokens_est=read_chars // 4, read_chars=read_chars)
json.dump(summary, open(outp, "w"), indent=1)
print(f"VEGAPROBE: {verdict_pass} on the hidden tests; transcript {final_ctx:,} tokens of final context = {verdict_len} against the {bar // 1000}K Vega proxy ({proxy_note}; the first paid Orion run recalibrates it); {turns} turns, {tools} tool calls, {out_total:,} output tokens, {summary['minutes']} min; solver wrote +{added}/-{removed} over {files} file(s); stop={summary['stop']} rc={rc}")
print(f"  split: tool results read ~{read_chars // 4:,} tokens ({(100 * (read_chars // 4) // max(1, final_ctx))}% of the final context), output {out_total:,} tokens over {turns} turns")
if final_ctx < bar:
    print("  the transcript must be longer: a Vega or Orion run grew ~3.8K tokens a turn (2.8-5.0K on 16 platform runs before 17 Nov 2026), so a Vega transcript at the proxy is ~105 turns - turns come from the files the solver must read, the end-to-end verification runs the behaviour forces, and an invariant it must reason about; land the mechanism inside the large modules, carry it through real consumers, make correctness observable only end to end; never the text")
    print("  length is turns (r=0.95) and the code the solver writes (0.50) - more files to change, a second subsystem to find, a base suite the natural fix breaks. Nothing in the text moves it. Orion solving runs ran shorter than its failing ones (96K against 124K at the median, before 17 Nov 2026): a margin over the proxy is worth having.")
VPY
  local sm; sm=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print("\t".join(str(d[k]) for k in ("pin","model","turns","final_context","output_tokens","minutes","files","added","removed","hidden_passed","hidden_total","verdict_length","verdict_pass")))' "$run/summary.json" 2>/dev/null || echo "-")
  mkdir -p fp; [ -s fp/vegaprobe.tsv ] || printf '# utc\tpin\tmodel\tturns\tfinal_context\toutput_tokens\tminutes\tfiles\tadded\tremoved\thidden_passed\thidden_total\tlength\tpass\n' > fp/vegaprobe.tsv
  printf '%s\t%s\n' "$ts" "$sm" >> fp/vegaprobe.tsv
  info "row appended to fp/vegaprobe.tsv; transcript, solver.patch, new.xml under $run"
  if [ "$keep" = 1 ]; then info "kept worktree: $wt"; else git -C repo worktree remove --force "$wt" 2>/dev/null; git -C repo worktree prune 2>/dev/null; fi
}

cmd_pushlog() {  # the push ledger: when, what changed, the hashes a check's completedAt is read against
  [ -s "$(_push_log)" ] || { echo "no pushes recorded yet ($(_push_log)): the next olympus.sh push writes the first row"; return 0; }
  { printf 'WHEN\tDESC\tTEST\tSOL\tDOCKER\tCHANGED\n'
    awk -F'\t' '{ cmd = "date -r " int($1 / 1000) " +%m-%d\\ %H:%M:%S"; cmd | getline w; close(cmd); printf "%s\t%s\t%s\t%s\t%s\t%s\n", w, $2, $3, $4, $5, $6 }' "$(_push_log)"
  } | _tsv_table
  echo "now:  desc $(_local_sha desc)  test $(_local_sha test)  sol $(_local_sha sol)  docker $(_local_sha docker)  (unpushed: $(_push_changed_list))"
}

# _upstream_notice — THE SKILLS PROBE (2026-10-22). A session driving a problem from a git checkout of the
# skills (Claude Code on the web: $CLAUDE_PROJECT_DIR/.claude/skills on its own branch) learns that the
# skills moved upstream only while it is working: the drive commands (criteria, gate, tick, next, status)
# fetch origin/<branch> at most once an hour, and when commits touching .claude/skills exist upstream that
# this branch lacks, print ONE grey line naming the latest and the merge command - once per upstream head
# per six hours, nothing otherwise. A skills folder that is not a git checkout: silent there.
# OLYMPUS_SKILLS_BRANCH (default: main-s0eckp when the remote has it, else its default branch), OLYMPUS_NO_UPSTREAM_NOTICE=1 to mute; `olympus.sh upstream`
# runs it now, stamps ignored.
# The branch the skills are distributed on: OLYMPUS_SKILLS_BRANCH when set; else main-s0eckp when the remote has it
# (olympus-cloud); else the remote's default branch (chadgdp, the Codex counterpart, keeps the same tree on main).
_skills_branch() {
  local root="$1" b="${OLYMPUS_SKILLS_BRANCH:-}" to
  [ -n "$b" ] && { printf '%s\n' "$b"; return 0; }
  if git -C "$root" rev-parse -q --verify refs/remotes/origin/main-s0eckp >/dev/null 2>&1; then printf 'main-s0eckp\n'; return 0; fi
  to=$(command -v timeout || command -v gtimeout || true)
  if ${to:+$to 25} git -C "$root" ls-remote --exit-code --heads origin main-s0eckp >/dev/null 2>&1; then printf 'main-s0eckp\n'; return 0; fi
  b=$(git -C "$root" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null); b=${b#origin/}; printf '%s\n' "${b:-main}"
}
_upstream_notice() {
  local force="${1:-}" root branch stamp fetch_stamp new n latest hash to
  [ "${OLYMPUS_NO_UPSTREAM_NOTICE:-0}" = 1 ] && return 0
  root=$(git -C "$(_script_dir)" rev-parse --show-toplevel 2>/dev/null) || return 0
  [ -d "$root/.claude/skills" ] || return 0
  branch=$(_skills_branch "$root")
  stamp="${TMPDIR:-/tmp}/olympus-upstream-$(printf '%s' "$root" | tr -c 'A-Za-z0-9' '_')"; mkdir -p "$stamp" 2>/dev/null || return 0
  fetch_stamp="$stamp/fetch"
  if [ "$force" = --now ] || [ -z "$(find "$fetch_stamp" -mmin -60 2>/dev/null)" ]; then
    to=$(command -v timeout || command -v gtimeout || true)
    ${to:+$to 25} git -C "$root" fetch -q origin "$branch" 2>/dev/null || { touch "$fetch_stamp"; return 0; }
    touch "$fetch_stamp"
  fi
  new=$(git -C "$root" log --format='%h %cs %s' "HEAD..origin/$branch" -- .claude/skills 2>/dev/null) || return 0
  [ -n "$new" ] || { [ "$force" = --now ] && info "skills: this branch carries every upstream commit on origin/$branch touching .claude/skills"; return 0; }
  n=$(printf '%s\n' "$new" | grep -c .); latest=$(printf '%s\n' "$new" | head -1); hash=${latest%% *}
  if [ "$force" != --now ] && [ -n "$(find "$stamp/seen-$hash" -mmin -360 2>/dev/null)" ]; then return 0; fi
  touch "$stamp/seen-$hash"
  info "skills: $n newer commit(s) on origin/$branch touch .claude/skills and are not on this branch (latest: $latest). Run: olympus.sh selfsync   (it applies them to this branch; what changed: .claude/skills/automode/UPDATE.md, last item)"
}

# selfsync — THE SKILLS SELF-UPDATE (2026-10-22, the user's design: the repo is the one original; a session keeps
# itself current). From a git checkout holding .claude/skills: fetch origin/<branch> (_skills_branch: OLYMPUS_SKILLS_BRANCH,
# main-s0eckp), and when newer commits touch .claude/skills that this branch lacks, bring that subtree to the
# upstream state (git restore --source, so files gone upstream go too) and commit it on this branch - the rest of
# the tree, staged or not, is never touched. Standalone only: /olympus and every stage run it as their first
# command, so the script never rewrites its own directory mid-run (the drive commands only PRINT the probe line).
# Guards (print one grey line, change nothing): not a checkout; detached HEAD; this branch IS the skills branch;
# a linked worktree; a merge / rebase / cherry-pick in progress or unmerged paths; the branch has its own commits
# or uncommitted edits under .claude/skills (then the merge is the user's). OLYMPUS_NO_SELFSYNC=1 mutes it.
#   selfsync            fetch at most hourly, apply when newer
#   selfsync --now      fetch now
#   selfsync --check    report only (the old `upstream`)
#   selfsync --dry-run  show the diff stat, apply nothing
cmd_selfsync() {
  local now=0 check=0 dry=0 a root branch stamp new n latest hash cur gitdir common
  for a in "$@"; do case "$a" in --now) now=1 ;; --check) check=1 ;; --dry-run) dry=1 ;; esac; done
  [ "${OLYMPUS_NO_SELFSYNC:-0}" = 1 ] || [ "${OLYMPUS_NO_UPSTREAM_NOTICE:-0}" = 1 ] && { [ "$now" = 1 ] && info "selfsync: muted (OLYMPUS_NO_SELFSYNC)"; return 0; }
  root=$(git -C "$(_script_dir)" rev-parse --show-toplevel 2>/dev/null) || { [ "$now" = 1 ] && info "selfsync: the skills are not in a git checkout here; nothing to sync"; return 0; }
  [ -d "$root/.claude/skills" ] || return 0
  branch=$(_skills_branch "$root")
  stamp="${TMPDIR:-/tmp}/olympus-upstream-$(printf '%s' "$root" | tr -c 'A-Za-z0-9' '_')"; mkdir -p "$stamp" 2>/dev/null || return 0
  if [ "$now" = 1 ] || [ "$check" = 1 ] || [ -z "$(find "$stamp/fetch" -mmin -60 2>/dev/null)" ]; then
    local to; to=$(command -v timeout || command -v gtimeout || true)
    ${to:+$to 25} git -C "$root" fetch -q origin "$branch" 2>/dev/null || { touch "$stamp/fetch"; [ "$now" = 1 ] && warn "selfsync: fetch of origin/$branch failed (offline?)"; return 0; }
    touch "$stamp/fetch"
  fi
  # "newer" is a CONTENT question (the trees differ), never an ancestry one: a sync commit made here is not an
  # ancestor of upstream and must not count as a difference, nor as this branch's own edit.
  if git -C "$root" diff --quiet HEAD "origin/$branch" -- .claude/skills 2>/dev/null; then [ "$now" = 1 ] || [ "$check" = 1 ] && info "skills: current - .claude/skills on this branch matches origin/$branch"; return 0; fi
  new=$(git -C "$root" log --format='%h %s' "HEAD..origin/$branch" -- .claude/skills 2>/dev/null); [ -n "$new" ] || new="$(git -C "$root" rev-parse --short "origin/$branch") (the upstream tree)"
  n=$(printf '%s\n' "$new" | grep -c .); latest=$(printf '%s\n' "$new" | head -1); hash=${latest%% *}
  cur=$(git -C "$root" symbolic-ref -q --short HEAD 2>/dev/null) || { info "skills: $n newer commit(s) on origin/$branch (latest $latest) - HEAD is detached here; check out a branch, then: olympus.sh selfsync"; return 0; }
  _say() { if [ "$now" = 1 ] || [ "$check" = 1 ] || [ -z "$(find "$stamp/seen-$hash" -mmin -360 2>/dev/null)" ]; then touch "$stamp/seen-$hash"; info "$1"; fi; }
  if [ "$check" = 1 ]; then _say "skills: $n newer commit(s) on origin/$branch touch .claude/skills and are not on $cur (latest: $latest). Run: olympus.sh selfsync"; return 0; fi
  if [ "$cur" = "$branch" ]; then _say "skills: $n newer commit(s) on origin/$branch (latest $latest) - this IS the skills branch: git -C $root pull --ff-only origin $branch, on the user's word"; return 0; fi
  gitdir=$(git -C "$root" rev-parse --git-dir 2>/dev/null); common=$(git -C "$root" rev-parse --git-common-dir 2>/dev/null)
  if [ "$gitdir" != "$common" ] || case "$root" in */.claude/worktrees/*) true ;; *) false ;; esac; then _say "skills: $n newer commit(s) on origin/$branch (latest $latest) - this is a linked worktree; merge by hand: git -C $root merge origin/$branch"; return 0; fi
  if [ -e "$gitdir/MERGE_HEAD" ] || [ -d "$gitdir/rebase-merge" ] || [ -d "$gitdir/rebase-apply" ] || [ -e "$gitdir/CHERRY_PICK_HEAD" ] || [ -n "$(git -C "$root" diff --name-only --diff-filter=U 2>/dev/null)" ]; then _say "skills: $n newer commit(s) on origin/$branch - a merge, rebase or cherry-pick is in progress here; finish it, then: olympus.sh selfsync"; return 0; fi
  local own; own=$(git -C "$root" log --format='%h %s' "origin/$branch..HEAD" -- .claude/skills 2>/dev/null | grep -v ' skills: sync .claude/skills to origin/' | head -3)
  if [ -n "$own" ]; then _say "skills: $n newer commit(s) on origin/$branch (latest $latest) - this branch has its own skills commits ($(printf '%s' "$own" | head -1 | cut -c1-60)...); merge by hand: git -C $root merge origin/$branch"; return 0; fi
  if [ -n "$(git -C "$root" status --porcelain -- .claude/skills 2>/dev/null)" ]; then _say "skills: $n newer commit(s) on origin/$branch (latest $latest) - uncommitted edits under .claude/skills here; commit or stash them, then: olympus.sh selfsync"; return 0; fi
  if [ "$dry" = 1 ]; then info "selfsync --dry-run: $n commit(s) would be applied to $cur:"; git -C "$root" --no-pager diff --stat HEAD "origin/$branch" -- .claude/skills 2>/dev/null | tail -15 >&2; return 0; fi
  git -C "$root" restore --source="origin/$branch" --staged --worktree -- .claude/skills 2>/dev/null || { warn "selfsync: git restore failed; merge by hand: git -C $root merge origin/$branch"; return 0; }
  if git -C "$root" diff --cached --quiet -- .claude/skills; then touch "$stamp/applied-$hash"; info "skills: nothing to apply ($cur already matches origin/$branch under .claude/skills)"; return 0; fi
  if git -C "$root" -c user.name="${GIT_AUTHOR_NAME:-olympus selfsync}" -c user.email="${GIT_AUTHOR_EMAIL:-selfsync@olympus.local}" commit -q -m "skills: sync .claude/skills to origin/$branch@$hash ($n commits)" -m "$new" -- .claude/skills 2>/dev/null; then
    touch "$stamp/applied-$hash"
    info "skills: synced to origin/$branch@$hash ($n commit(s); latest: ${latest#* }) as $(git -C "$root" rev-parse --short HEAD) on $cur. The skill texts changed: re-run /olympus (or the stage skill) so the new text is loaded."
  else warn "selfsync: the commit failed; the subtree is staged - commit it by hand: git -C $root commit -m 'skills: sync' -- .claude/skills"; fi
  return 0
}
cmd_upstream() { cmd_selfsync --check --now; }

# report <ID> — THE STATUS BLOCK (2026-10-22): nine fixed lines from free reads only (checks view, runs view, problems
# view, the FP state, the balance, the image state, the push ledger). Never a trigger. Every Platform Checks turn
# ends with it, verbatim; a field that cannot be read prints "-".
# _cost_line <problem json> <runs file> <status> - the COST line of `report` (2026-11-01): what the drive has
#   cost so far and what it pays. Versions and age from the problem board, runs from the runs file
#   (re-evals carry reEvalRound, hints `hinted`), the payout on acceptance (amount/max and the two terms
#   that set it: combined = 0.5 x requirementScore + 0.5 x sequenceScore on every v2/v3 board read; the
#   reviewer bands weigh nothing). The v3 record's five v1 acceptances closed at 18-73 runs and its
#   multi-version ones at 129-236 runs over 26-27 days, so past 3 versions or 80 runs the line says so.
#   Information for the user's decision on the next version; nothing here stops or fires anything.
_cost_line() {
  local pj="$1" rf="$2" pstatus="$3" nver dcre dst nruns nre nh pay req seq budget
  read -r nver dcre dst <<< "$(printf '%s' "$pj" | jq -r --argjson now "$(date +%s)" '
      def days(t): if (t // 0) > 0 then ((($now * 1000 - t) / 86400000) | . * 10 | floor / 10) else "-" end;
      ((.versions // []) | length) as $n |
      [ (if $n == 0 then (.latestVersion.version // "-") else $n end), days(._creationTime), days(.currentStatusEnteredAt) ] | map(tostring) | join(" ")' 2>/dev/null)" || true
  read -r nruns nre nh <<< "$(jq -r '[(.runs // [])[] | select((.scratched // false)|not)] as $r |
      [ ($r | length), ([$r[] | select((.reEvalRound // 0) > 0)] | length), ([$r[] | select(.hinted == true)] | length) ] | map(tostring) | join(" ")' "$rf" 2>/dev/null)" || true
  pay=$(printf '%s' "$pj" | jq -r 'if .payoutBreakdown then "pay=\(.payoutBreakdown.amount // "-")/\(.payoutBreakdown.max // "-") req=\(.payoutBreakdown.requirementScore // "-") seq=\(.payoutBreakdown.sequenceScore // "-")" else "pay=-" end' 2>/dev/null) || pay="pay=-"
  budget=""
  case "${nver:--}${nruns:--}" in *[!0-9]*) ;; *) { [ "$nver" -gt 3 ] || [ "$nruns" -gt 80 ]; } && budget="  ABOVE THE V1 BAND (v1 acceptances closed at 18-73 runs; another version is the user's call)" ;; esac
  printf 'versions=%s runs=%s (reeval %s, hinted %s) days=%s (in %s %s d)  %s%s' "${nver:--}" "${nruns:--}" "${nre:--}" "${nh:--}" "${dcre:--}" "${pstatus:--}" "${dst:--}" "$pay" "$budget"
}

cmd_report() {
  need_id "${1:-}"
  local id="$1" f="/tmp/olympus-checks-$1.json" rf="/tmp/olympus-runs-$1.json" tickout next state pj ver repo pin pstatus rstate bal cj
  rm -f "$f" "$rf"     # only what THIS call reads is reported: a failed read prints '-' and never an older board
  tickout=$(cmd_tick "$id" 2>/dev/null) || true
  next=$(printf '%s\n' "$tickout" | sed -n 's/^NEXT: //p' | head -1); [ -n "$next" ] || next="-"
  pj=$(_cli problems view "$id" --json 2>/dev/null) || pj='{}'
  ver=$(printf '%s' "$pj" | jq -r '.latestVersion.version // "-"' 2>/dev/null || echo -)
  repo=$(printf '%s' "$pj" | jq -r '.repoKey // .repo // "-"' 2>/dev/null || echo -)
  pin=$(printf '%s' "$pj" | jq -r '(.latestVersion.githubCommitHash // .githubCommitHash // .latestVersion.commitHash // .latestVersion.commit // .latestVersion.pinnedCommit // "-") | .[0:7]' 2>/dev/null || echo -)
  pstatus=$(printf '%s' "$pj" | jq -r '.status // "-"' 2>/dev/null || echo -); rstate=$(printf '%s' "$pj" | jq -r '.latestVersion.reviewState // "-"' 2>/dev/null || echo -)
  bal=$(node "$(prechecks_mjs)" balance "$id" --json 2>/dev/null | jq -r '"\(.balance // "-")/\(.cap // "-") (+\(.tierDripAmount // "-") at \((.nextDripAt // 0) / 1000 | if . > 0 then (todate | .[0:16]) else "-" end))"' 2>/dev/null) || bal="-"
  local pre sg image
  pre=$(jq -r '(.checks.readiness // .readiness).criteria[]? | select(.id=="prechecks") | .status // "-"' "$f" 2>/dev/null | head -1); sg=$(jq -r '(.checks.readiness // .readiness).criteria[]? | select(.id=="scopeGate") | .status // "-"' "$f" 2>/dev/null | head -1)
  image=$(node "$(prechecks_mjs)" build "$id" --json 2>/dev/null | jq -r '.action // "-"' 2>/dev/null) || image="-"
  local npass nfail nstale running fails retries board
  npass=$(jq -r '[(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select((.value.status=="completed") and ((.value.output.verdict // .value.verdict // "") | ascii_upcase | test("PASS|APPROVED|FULLY"))) ] | length' "$f" 2>/dev/null || echo -)
  # a verdict FAIL or a failed record is a fail; a +ERROR record (completed, no verdict, an error message) is a retry
  board=$(_board_tsv "$f" 2>/dev/null) || board=""
  fails=$(awk -F'\t' '$7 == "seven" && $8 !~ /OVERRIDDEN/ && $8 !~ /\+ERROR/ && ($4 == "FAIL" || $3 ~ /^(failed|error|errored)$/) { print $1 }' <<< "$board" | paste -sd, -)
  retries=$(awk -F'\t' '$7 == "seven" && $8 !~ /OVERRIDDEN/ && $8 ~ /\+ERROR/ { print $1 }' <<< "$board" | paste -sd, -)
  nfail=$(printf '%s' "$fails" | awk -F, 'NF==0||$0==""{print 0; next}{print NF}')
  nstale=$(jq -r '[(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select(.value.stale==true)] | length' "$f" 2>/dev/null || echo -)
  running=$(jq -r '[(.checks.dynamicChecks // .dynamicChecks) | to_entries[] | select(.value|type=="object") | select(.value.status=="pending" or .value.status=="queued" or .value.status=="running") | .key] | join(",")' "$f" 2>/dev/null || echo -)
  # the three steps, key by key: pass / fail / stale / running / never
  local steps
  steps=$(jq -r "$_JQ_CHECK_ERROR"'def st($k): ((.checks.dynamicChecks // .dynamicChecks)[$k]) as $c
      | if ($c|type) != "object" then "never" elif ($c.status == "pending" or $c.status == "running") then "running"
        elif ($c.stale // false) then "stale"
        elif ($c.status == "completed" and ((($c.output | if type == "string" then (try fromjson catch {}) elif type == "object" then . else {} end).verdict // $c.verdict) == null) and (($c | check_error) != "")) then "error" else (($c.output.verdict // $c.verdict // $c.status // "-") | tostring | ascii_downcase) end;
    "1: verifyTests=\(st("verifyTests")) verifySolution=\(st("verifySolution")) verifyFlakiness=\(st("verifyFlakiness")) descriptionQuality=\(st("descriptionQuality"))  2: solutionQuality=\(st("solutionQuality")) rewardHacking=\(st("rewardHacking"))  3: verifyFairness=\(st("verifyFairness"))"' "$f" 2>/dev/null) || steps="-"
  cj=$(_bar "$rf" 2>/dev/null) || cj='{}'; printf '%s' "$cj" | jq -e . >/dev/null 2>&1 || cj='{}'
  local pool rows wk act infra
  pool=$(printf '%s' "$cj" | jq -r '[.pools.orion, .pools.vega, (.pools.nova | select(. != null and ((.working // 0) + (.running // 0)) > 0))] | map(select(. != null) | "\(.codename) \(.passes)/\(.working)" + (if .codename == "Nova" then " (not judged)" elif .codename != "Orion" then "" elif (.passes // 0) > 0 and .minPassSequenceLength then " (shortest solve \((.minPassSequenceLength/1000)|floor)K)" elif .minSequenceLength then " (shortest run \((.minSequenceLength/1000)|floor)K)" else "" end)) | join("  ")' 2>/dev/null) || pool="-"
  rows=$(printf '%s' "$cj" | jq -r '[.rows[]? | "\(.id)=\(.status)"] | join("  ")' 2>/dev/null) || rows="-"
  state=$(printf '%s' "$cj" | jq -r '.plan.state // "-"' 2>/dev/null) || state="-"
  local cov; cov=$(printf '%s' "$cj" | jq -r '((.rows // [])[] | select(.id == "codenameCoverage") | .detail // empty) as $d | if $d then "\($d) [rule \(.rule // "2026-12-09")]" else empty end' 2>/dev/null | head -1) || cov="-"; [ -n "$cov" ] || cov="-"; infra=$(printf '%s' "$cj" | jq -r '.infra // 0' 2>/dev/null) || infra=0
  act=$(jq '[(.runs // [])[] | select((.scratched // false)|not) | select(.status=="pending" or .status=="running" or .status=="queued")] | length' "$rf" 2>/dev/null || echo -)
  local tqj tqstate tqcost tqrd
  tqj=$(_tq_record "$id" "$rf" 2>/dev/null) || tqj='{}'; printf '%s' "$tqj" | jq -e . >/dev/null 2>&1 || tqj='{}'
  tqstate=$(printf '%s' "$tqj" | jq -r 'if (type == "object" and length > 0) then (.state // "not_run") else "-" end' 2>/dev/null) || tqstate="-"; [ -n "$tqstate" ] || tqstate="-"; tqcost=$(printf '%s' "$tqj" | jq -r '.tokenCost // "-"' 2>/dev/null) || tqcost="-"
  tqrd=$(jq -r '(.checks.readiness // .readiness).criteria[]? | select(.id=="agentNoFalsePositives" or .id=="noFalsePositives") | .status // "-"' "$f" 2>/dev/null | head -1)
  local plog last npush
  plog=$(_push_log); if [ -s "$plog" ]; then npush=$(grep -c . "$plog"); last=$(tail -1 "$plog" | cut -f1,2 | tr '\t' ' ' | cut -c1-60); else npush=0; last="none recorded"; fi
  local fcov; fcov=$(jq -r '(.checks.dynamicChecks // .dynamicChecks).verifyFairness.output // {} | if (.requirements // null) == null then "-" else "\([.requirements[] | select(.covered == "yes")] | length)/\(.requirements | length) sugg=\((.coverageSuggestions // []) | length)" end' "$f" 2>/dev/null || echo -)
  echo "OLYMPUS $id v$ver $repo@$pin  problem=$pstatus/$rstate  tokens $bal"
  echo "INTAKE  prechecks=${pre:--} scopeGate=${sg:--} image=${image:--}"
  echo "CHECKS  pass=${npass:--} fail=${nfail:-0} stale=${nstale:--} running=[${running}] fail=[${fails}] retry=[${retries}]"
  echo "STEPS   ${steps:--}  test-quality covered=${fcov:--}"
  echo "POOL    ${pool:--}  coverage ${cov:--} (the bar since 9 Dec 2026: 4 working Orion runs; Vega only for the solve) in-flight=${act:--} infra=${infra:-0}"
  echo "BAR     ${rows:--}  state=$state"
  echo "TRIALQA state=$tqstate price=$tqcost readiness=${tqrd:--}  (a pass, then submit = accepted and paid)"
  echo "COST    $(_cost_line "$pj" "$rf" "$pstatus")"
  echo "PUSH    last $last  pushes=$npush  local desc $(_local_sha desc 2>/dev/null || echo -) test $(_local_sha test 2>/dev/null || echo -) sol $(_local_sha sol 2>/dev/null || echo -)"
  echo "NEXT    $next"
}

# -------------------------------------------------------------------- entry --

SUB="${1:-help}"; shift || true
if [ "$SUB" = qc-watch ]; then
  exec python3 "$(_script_dir)/qc-watch.py" "$@"
fi
if [ "$SUB" = watch-run ]; then
  exec python3 "$(_script_dir)/watch-run.py" "$@"
fi
_ID="${1:-}"; _ARGS=("$@"); trap '_collect_exit $?' EXIT
# OLYMPUS_READONLY=1 - a dry session: every command that spends tokens or writes to the platform is
# refused before it starts (reads, plans and local proofs still run). prechecks.mjs refuses the same way.
# A switch is ON when it is set and is not 0 / false / no / off, whatever its case or spacing: a value nobody
# expected ("y", "2", " 1") reads as on, so a session meant to be dry never fires over a spelling. The same rule
# in prechecks.mjs, shipd-cli.mjs and shipd-web.mjs.
_on() { case "$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')" in ''|0|false|no|off) return 1 ;; *) return 0 ;; esac; }
if _on "${OLYMPUS_READONLY:-}"; then OLYMPUS_READONLY=1; export OLYMPUS_READONLY; fi
if _on "${OLYMPUS_WEB_DRY:-}"; then [ "$(node "$(web_mjs)" source 2>/dev/null || echo cli)" = web ] || { OLYMPUS_READONLY=1; export OLYMPUS_READONLY; }; fi   # on the CLI a "dry" session is a read-only one: there is no button to find without pressing
if [ "${OLYMPUS_READONLY:-0}" = 1 ]; then
  case "$SUB" in
    dupscan) case " $* " in *" --force "*) die "OLYMPUS_READONLY=1: 'dupscan --force' fires a precheck run - refused. Without --force it only reads." ;; esac ;;
    run-one|run-phase|run-sq|run-prechecks|prechecks-run|scopegate-run|build-run|rollouts-run|reeval-run|fp-run|trialqa-run|newversion|push|submit)
      die "OLYMPUS_READONLY=1: '$SUB' spends tokens or writes to the platform - refused. Unset OLYMPUS_READONLY to run it." ;;
    platform)
      case "${1:-} ${2:-}" in "auth status"|"problems view"|"problems mine"|"problems download"|"checks view"|"checks artifact"|"runs view"|"runs artifact") ;;
        *) die "OLYMPUS_READONLY=1: 'platform $*' writes to the platform - refused. Unset OLYMPUS_READONLY to run it." ;; esac ;;
    web) case "${1:-}" in board|dom|form|check) ;; *) die "OLYMPUS_READONLY=1: 'web $*' is not a read - refused (olympus.sh webdry finds a button without clicking it)." ;; esac ;;
    webdry) case " $* " in *" rollouts "*) die "OLYMPUS_READONLY=1: 'webdry rollouts' opens the Run Rollouts dialog and sets it before cancelling - not in a dry session. The other webdry kinds only look." ;; esac ;;
  esac
fi
# A command that fires has no dry run of its own (2026-11-18): an option that asks for one, spelled any way,
# stops it here instead of being dropped and the click happening for real. prechecks-run --dry-run is the
# one that exists (it prints the payload and fires nothing).
case "$SUB" in
  run-one|run-phase|run-sq|scopegate-run|build-run|rollouts-run|reeval-run|fp-run|trialqa-run|newversion|push|submit|dupscan)
    for _a in "$@"; do case "$_a" in --dry*|--dr-*|-n|--noop|--no-op|--simulate|--preview|--pretend|--whatif|--what-if|--check-only|--check)
      die "'$SUB' has no dry run and '$_a' would have been ignored: nothing was done. What a trigger would fire and cost, without firing it: olympus.sh next <ID> and olympus.sh gate <ID> (free reads). On the browser fallback only: olympus.sh webdry <kind> <ID>." ;; esac; done ;;
  run-prechecks|prechecks-run)
    for _a in "$@"; do case "$_a" in --dry-run) ;; --dry*|--dr-*|-n|--noop|--no-op|--simulate|--preview|--pretend) die "'$_a' is not an option of $SUB (its dry run is spelled --dry-run): nothing was done" ;; esac; done ;;
esac
case "$SUB" in help|-h|--help|"") ;; source) case "${1:-}" in web|cli) ;; *) _SRC=$(_resolve_source) ;; esac ;; *) _SRC=$(_resolve_source) ;; esac   # web, unless the user said the CLI is back AND it answers
case "$SUB" in
  help|-h|--help) cmd_help ;;
  auth)           cmd_auth "$@" ;;
  setup)          cmd_setup "$@" ;;
  source)         cmd_source "$@" ;;
  webcheck)       cmd_webcheck "$@" ;;
  webdry)         cmd_webdry "$@" ;;
  web)            case "${1:-}" in board|dom|form|check) node "$(web_mjs)" web "$@" ;;
                    *) die "usage: olympus.sh web board|dom|form|check <ID>   (a click goes through its own command - run-one, run-phase, prechecks-run, scopegate-run, build-run, rollouts-run, trialqa-run - so the locks and the token rules apply; olympus.sh webdry finds a button without clicking it)" ;; esac ;;
  platform)       cmd_platform "$@" ;;
  confirm)        cmd_confirm "$@" ;;
  sync)           cmd_sync "$@" ;;
  probe)          cmd_probe "$@" ;;
  next)           cmd_next "$@" ;;
  factmap)        cmd_factmap ;;
  probe-one)      cmd_probe_one "$@" ;;
  phases)         cmd_phases ;;
  check-eligible) cmd_check_eligible "$@" ;;
  run-phase)      cmd_run_phase "$@" ;;
  run-one)        cmd_run_one "$@" ;;
  run-sq)         cmd_run_sq "$@" ;;
  run-wave1)      die "run-wave1 is gone. Use the three steps and the FINAL sweep: olympus.sh run-phase <ID> 1|2|3|4 (see 'olympus.sh phases')." ;;
  checklist)      cmd_checklist "$@" ;;
  audit)          cmd_audit "$@" ;;
  run-prechecks|prechecks-run)  cmd_run_prechecks "$@" ;;
  prechecks-wait) cmd_prechecks_wait "$@" ;;
  dupscan)        cmd_dupscan "$@" ;;
  intake)         cmd_intake "$@" ;;
  review)         cmd_review "$@" ;;
  score)          cmd_score "$@" ;;
  criteria)       cmd_criteria "$@" ;;
  liveset)        cmd_liveset "$@" ;;
  rollouts)       cmd_rollouts "$@" ;;
  rollouts-run)   cmd_rollouts_run "$@" ;;
  nearmiss)       cmd_nearmiss "$@" ;;
  closest)        cmd_closest "$@" ;;
  _nearone)       cmd__nearone "$@" ;;
  rollouts-wait)  cmd_rollouts_wait "$@" ;;
  reeval|reeval-wait)
                  need_id "${1:-}"; node "$(prechecks_mjs)" "$SUB" "$@" ;;
  reeval-run)     cmd_reeval_run "$@" ;;
  scopegate|scopegate-run|scopegate-wait|build|build-run|build-wait)
                  need_id "${1:-}"
                  case "$SUB" in scopegate-run|build-run) _has_force "$@" \
                    || die "$SUB spends platform tokens. Ask the user first, then add --force." ;; esac
                  if [ "$SUB" = scopegate-run ] && ! _has_flag --dry-run "$@"; then
                    _sgf=$(snap "$1") || exit 1
                    if jq -e '(.checks.scopeGateState // .scopeGateState).inFlight == true' "$_sgf" >/dev/null; then die "Scope Gate is already in flight."; fi
                    if sg_fresh "$_sgf"; then die "Scope Gate already passes on the live inputs."; fi
                    if jq -e '(.checks.scopeGateState // .scopeGateState) | .fresh == true and .latestVerdict != null and .latestVerdict != "pass"' "$_sgf" >/dev/null; then die "Correct the Scope Gate finding on these inputs before retrying."; fi
                    # Since 2026-11-17 a Scope Gate pass unlocks the quality checks, so the FIRST run is fired at once.
                    # The user's order of 2026-10-28 still binds the RECAPTURE of a pass an edit has staled: it fires
                    # once, on the final bytes, after the quality loop has converged.
                    # --early skips that wait: an early agent run needs a fresh Scope Gate before the last checks are paid.
                    # intakeHold in shipd-web.mjs still refuses while a check is failing or running (the spending rule of 2026-11-24).
                    if sg_unlocked "$_sgf" && ! _has_flag --early "$@"; then
                      _why=$(_loop_converged "$_sgf")
                      [ -z "$_why" ] || die "scopegate-run refused: the Scope Gate has passed on this problem and is only stale, and the quality loop has not converged (the user's order, 2026-10-28: the recapture fires once, on the final bytes - every one of the seven checks a fresh PASS, with at most ${OLYMPUS_COVERAGE_SLACK:-2} coverage suggestions left, the user's rule of 2026-11-04):
$_why
Finish the loop (olympus.sh next $1), then fire it. For an agent run that the user wants before the last checks: add --early (it still waits while a check is failing)."
                    fi
                  fi
                  _sg=(); for _a in "$@"; do [ "$_a" = --force ] || [ "$_a" = --early ] || _sg+=("$_a"); done
                  node "$(prechecks_mjs)" "$SUB" "${_sg[@]}" ;;
  wait)           cmd_wait "$@" ;;
  qwatch)         cmd_qwatch "$@" ;;
  autoreview-wait) die "autoreview-wait is gone: Auto Review was removed from the platform on 2026-11-17 and reviews ended with it - a submission is accepted at submit, once Trial QA has passed (references/platform-v4.md sections 0 and 8). olympus.sh tick <ID> names the next command." ;;
  how)            cmd_how "$@" ;;
  tick)           cmd_tick "$@" ;;
  status)         cmd_status "$@" ;;
  upstream)       cmd_upstream "$@" ;;
  selfsync)       cmd_selfsync "$@" ;;
  report)         cmd_report "$@" ;;
  messages)       cmd_messages "$@" ;;
  prechecks)      cmd_prechecks "$@" ;;
  findings)       cmd_findings "$@" ;;
  fairness)       cmd_fairness "$@" ;;
  scores)         cmd_scores "$@" ;;
  stale)          cmd_stale "$@" ;;
  readiness)      cmd_readiness "$@" ;;
  gate|bands)     cmd_gate "$@" ;;
  trialqa-verdict|fpverdict) cmd_trialqa_verdict "$@" ;;
  replay)         cmd_replay "$@" ;;
  trialqa-gate|fpgate) cmd_trialqa_gate "$@" ;;
  failmap)        cmd_failmap "$@" ;;
  pregate)        cmd_pregate "$@" ;;
  reeval-gate)    cmd_reeval_gate "$@" ;;
  sentences)      cmd_sentences "$@" ;;
  gridcheck)      cmd_gridcheck "$@" ;;
  replay-local)   cmd_replay_local "$@" ;;
  probe-run)      cmd_probe_run "$@" ;;
  mutscan)        cmd_mutscan "$@" ;;
  _mutone)        cmd__mutone "$@" ;;
  _replayone)     cmd__replayone "$@" ;;
  mutadd)         cmd_mutadd "$@" ;;
  repeat)         cmd_repeat "$@" ;;
  fpreport)       cmd_fpreport "$@" ;;
  ledger-sync)    cmd_ledger_sync "$@" ;;
  trialqa-run|fp-run)  cmd_trialqa_run "$@" ;;
  trialqa|trialqa-wait|fp|fp-wait)
                  need_id "${1:-}"; node "$(prechecks_mjs)" "$SUB" "$@" ;;
  fp-contest)     die "fp-contest is gone: authors cannot contest Trial QA (fpCheckContestable false; references/platform-v4.md section 7)" ;;
  submit)         cmd_submit "$@" ;;
  newversion)     cmd_newversion "$@" ;;
  green)          cmd_green "$@" ;;
  evidence)       cmd_evidence "$@" ;;
  artifact)       cmd_artifact "$@" ;;
  snapshot)       cmd_snapshot "$@" ;;
  keys)           cmd_keys "$@" ;;
  patchscope)     cmd_patchscope "$@" ;;
  leakscan)       cmd_leakscan "$@" ;;
  pinprobe)       cmd_pinprobe "$@" ;;
  omitscan)       cmd_omitscan "$@" ;;
  entities)       cmd_entities "$@" ;;
  twobytwo)       cmd_twobytwo "$@" ;;
  lintgate)       cmd_lintgate "$@" ;;
  promises)       cmd_promises "$@" ;;
  testgate)       cmd_testgate "$@" ;;
  cutcheck)       cmd_cutcheck "$@" ;;
  pushlog)        cmd_pushlog "$@" ;;
  tokens)         cmd_tokens "$@" ;;
  orionprobe)     cmd_orionprobe "$@" ;;
  vegaprobe)      cmd_vegaprobe "$@" ;;
  seqsplit)       cmd_seqsplit "$@" ;;
  push)           cmd_push "$@" ;;
  *)              die "unknown command '$SUB'. Run: olympus.sh help" ;;
esac
