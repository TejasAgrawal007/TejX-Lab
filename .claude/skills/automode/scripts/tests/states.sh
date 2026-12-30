#!/usr/bin/env bash
# states.sh - the plan engine against synthetic boards (criteria v4 as revised on 2026-11-21: Orion and
# Vega are judged, 4 runs each; Orion at most 25 % (0 is fine when Vega solves it); a solve on either;
# 256K on every Orion solve, or on every Orion run when Orion never solves it; Nova is not judged and
# never planned; the probe is one Orion run). Every board carries `_expect`, the plan state criteria.mjs
# must print for it; most carry `_expectPlan`, the batches it must name ("1 Orion", "4 Vega", "" for
# none) and some `_expectKind`. Boards 37 on carry the server's own rows: a failed fair / noCheating /
# noEnvBlocker row, rows that differ from this port, an unknown or missing row, or no server pools
# all read BOARD_HOLD with no batch. Then the variants on the user's word (--more, --probe-floor).
# Boards 73 on carry the rows of 2026-12-09 ("Rollouts on Orion": Vega is not counted; one long Orion solve
# in four needs no Vega run; with no Orion solve the plan is ONE Vega at a time to its first solve, at most
# 4). The older boards carry the 2026-11-21 coverage row and are planned under that rule, as the platform
# showed them. Exit 1 on any mismatch.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); C="$HERE/../criteria.mjs"; fail=0; n=0
plan_of() { printf '%s' "$1" | jq -r '[.plan.batches[]? | "\(.count) \(.codename)"] | join(" + ")' 2>/dev/null; }
for b in "$HERE"/boards/*.json; do
  n=$((n+1)); exp=$(jq -r '._expect' "$b"); j=$(node "$C" --file "$b" --json 2>/dev/null)
  got=$(printf '%s' "$j" | jq -r '.plan.state // "ERROR"' 2>/dev/null || echo ERROR)
  line="ok  "; note="$got"
  if [ "$got" != "$exp" ]; then line="FAIL"; note="expected $exp got $got"; fail=1; fi
  if jq -e 'has("_expectPlan")' "$b" >/dev/null 2>&1; then
    ep=$(jq -r '._expectPlan' "$b"); gp=$(plan_of "$j")
    if [ "$gp" != "$ep" ]; then line="FAIL"; note="$note; plan expected [$ep] got [$gp]"; fail=1; else note="$note${ep:+ [$ep]}"; fi
  fi
  if jq -e 'has("_expectKind")' "$b" >/dev/null 2>&1; then
    ek=$(jq -r '._expectKind' "$b"); gk=$(printf '%s' "$j" | jq -r '.plan.kind // ""' 2>/dev/null)
    if [ "$gk" != "$ek" ]; then line="FAIL"; note="$note; kind expected [$ek] got [$gk]"; fail=1; else note="$note ($ek)"; fi
  fi
  # Nova is not judged: no plan may name it, whatever the board
  if printf '%s' "$j" | jq -e '[.plan.batches[]? | select(.codename == "Nova")] | length > 0' >/dev/null 2>&1; then line="FAIL"; note="$note; the plan names Nova"; fail=1; fi
  # a text render must work on every board too
  node "$C" --file "$b" >/dev/null 2>&1 || { line="FAIL"; note="$note; the text render failed"; fail=1; }
  printf '%s %-45s %s\n' "$line" "$(basename "$b" .json)" "$note"
done
# the variants: <board glob> <expected state> <expected plan> <flags...>
variant() {
  local glob="$1" es="$2" ep="$3"; shift 3
  local b; b=$(ls "$HERE"/boards/$glob 2>/dev/null | head -1); n=$((n+1))
  [ -n "$b" ] || { echo "FAIL variant $glob: no such board"; fail=1; return; }
  local j gs gp; j=$(node "$C" --file "$b" --json "$@" 2>/dev/null); gs=$(printf '%s' "$j" | jq -r '.plan.state // "ERROR"' 2>/dev/null || echo ERROR); gp=$(plan_of "$j")
  if [ "$gs" = "$es" ] && [ "$gp" = "$ep" ]; then printf 'ok   %-45s %s%s\n' "$(basename "$b" .json) $*" "$gs" "${gp:+ [$gp]}"
  else printf 'FAIL %-45s expected %s [%s] got %s [%s]\n' "$(basename "$b" .json) $*" "$es" "$ep" "$gs" "$gp"; fail=1; fi
}
variant '*-probe-fail-under-bar-240k.json'  ORION          "3 Orion" --more
variant '*-probe-fail-short-120k.json'      ORION          "3 Orion" --probe-floor 0.4
variant '*-probe-fail-short-120k.json'      CONTEXT_SHORT  ""        --probe-floor 0.5
variant '*-orion-2-of-4.json'               COHORT         "4 Orion" --more
variant '*-orion-3-of-8.json'               COHORT         "4 Orion" --more
variant '*-orion-1-of-5-second-solve-short.json' CONTEXT_SHORT "" --more
variant '*-orion-0-of-4-one-short-130k.json' CONTEXT_SHORT "" --more
variant '*-orion-1-of-4-short-solve-200k.json' CONTEXT_SHORT "" --more
variant '*-first-nothing.json'              FIRST          "4 Orion + 4 Vega" --first all
variant '*-first-nothing.json'              FIRST          "4 Vega"  --first vega
variant '*-first-nothing.json'              FIRST          "1 Orion" --first nova
variant '*-first-nothing.json'              FIRST          "2 Orion" --probe-runs 2
variant '*-too-hard-0-of-8.json'            TOO_HARD       ""        --more
variant '*-dilution-solve-unmeasured.json'  MEASURING      ""        --more
variant '*-orion-4-of-4.json'               TOO_EASY_ORION ""        --more
variant '*-dilution-in-flight.json'         WAIT           ""        --more
variant '*-over-cap-nova-in-flight.json'    WAIT           ""        --more
variant '*-too-easy-and-short-solve.json'   TOO_EASY_ORION ""        --more
variant '*-fair-failed-at-full.json'        BOARD_HOLD     ""        --more
variant '*-dec9-first-nothing.json'         FIRST          "4 Orion + 1 Vega" --first all
variant '*-dec9-first-nothing.json'         FIRST          "1 Vega"  --first vega
variant '*-dec9-orion-0-of-4-vega-0-of-4.json' TOO_HARD    ""        --more
# the rule each board is planned under, and the Trial QA cohort it reports
rulecheck() {
  local glob="$1" want="$2"; shift 2; local b j; b=$(ls "$HERE"/boards/$glob 2>/dev/null | head -1); n=$((n+1))
  j=$(node "$C" --file "$b" --json 2>/dev/null)
  if printf '%s' "$j" | jq -e "$want" >/dev/null 2>&1; then printf 'ok   %-45s %s\n' "$(basename "$b" .json) rule" "$want"
  else printf 'FAIL %-45s wanted %s, got %s\n' "$(basename "$b" .json) rule" "$want" "$(printf '%s' "$j" | jq -c '{rule, tq: .plan.trialQa}')"; fail=1; fi
}
rulecheck '11-orion-0-of-4-long.json'            '.rule == "2026-11-21" and .plan.trialQa.minWorkingRuns == 8 and .plan.trialQa.includedRuns == 12'
rulecheck '50-live-shape-no-nova-pool.json'      '.rule == "2026-11-21"'
rulecheck '*-dec9-orion-1-of-4-long-no-vega.json' '.rule == "2026-12-09" and .plan.trialQa.minWorkingRuns == 4 and .plan.trialQa.cohortOk == true and .plan.trialQa.expectedCost == 30'
rulecheck '*-dec9-live-invokeai-7518.json'       '.rule == "2026-12-09" and .plan.trialQa.includedRuns == 8 and .banner.id == "ready"'
rulecheck '*-dec9-orion-0-of-4-long-no-vega.json' '.banner.id == "need_a_solve" and (.plan.tokens == 20)'
rulecheck '*-dec9-orion-0-of-4-long-no-vega.json' '.plan.fpCohort.working == 4 and .plan.fpCohort.min == 4'
rulecheck '11-orion-0-of-4-long.json'            '.plan.fpCohort.working == 4 and .plan.fpCohort.min == 8 and .plan.fpCohort.ok == false'
# the text render: the rule it planned under, and a folded solvable row is not called a disagreement
n=$((n+1)); t=$(node "$C" --file "$HERE"/boards/78-dec9-solvable-fail-no-vega.json 2>/dev/null)
if printf '%s' "$t" | grep -q 'planned under the 2026-12-09 rule' && printf '%s' "$t" | grep -q 'read as "no solve yet"' && ! printf '%s' "$t" | grep -q 'trust it'; then echo "ok   78-dec9-solvable-fail-no-vega text          rule named, folded row explained"; else echo "FAIL 78-dec9-solvable-fail-no-vega text: $t" | head -3; fail=1; fi
n=$((n+1)); node "$C" --file "$HERE"/boards/01-first-nothing.json --rule 2026-13-01 >/dev/null 2>&1 && { echo "FAIL --rule accepted an unknown rule"; fail=1; } || echo "ok   --rule refuses an unknown rule"
variant '*-no-pools-criteria-null.json'     FIRST          "1 Orion" --local
variant '*-first-nothing.json'              FIRST          "2 Orion" --probe-runs 2.7
# the cheat rate is a rate: held by default, and --more (the user's word, asked for by olympus.sh) plans on
variant '*-cheat-probe.json'                ORION          "3 Orion" --more
variant '*-cheating-failed.json'            COHORT         "4 Vega"  --more
variant '*-fair-and-cheat-failed.json'      BOARD_HOLD     ""        --more
# pools without rows, and pools that cannot be read, carry no plan - whatever is asked
variant '*-pools-without-rows.json'         BOARD_HOLD     ""        --more
variant '*-pools-without-rows.json'         ORION          "3 Orion" --local
variant '*-pools-unreadable-empty-objects.json' BOARD_HOLD ""        --more
variant '*-hinted-row-pending.json'         ORION          "3 Orion" --more
# what is not a board at all stops with exit 2 and no plan
for junk in 'null' '"a string"' '[null]' '{"runs": 5, "criteria": {"olympusV2Pools": {"orion": null}}}'; do
  n=$((n+1)); t=$(mktemp); printf '%s' "$junk" > "$t"; out=$(node "$C" --file "$t" --json 2>/dev/null); rc=$?; rm -f "$t"
  st=$(printf '%s' "$out" | jq -r '.plan.state // "NONE"' 2>/dev/null || echo NONE); [ -n "$st" ] || st=NONE; bt=$(printf '%s' "$out" | jq -r '[.plan.batches[]?] | length' 2>/dev/null || echo 0)
  if { [ "$rc" = 2 ] && [ "$st" = NONE ]; } || { [ "$st" = BOARD_HOLD ] && [ "${bt:-0}" = 0 ]; }; then printf 'ok   %-45s %s\n' "not a board: $junk" "exit $rc, ${st}"
  else printf 'FAIL %-45s exit %s state %s batches %s (wanted exit 2 and no plan, or BOARD_HOLD with no batch)\n' "not a board: $junk" "$rc" "$st" "$bt"; fail=1; fi
done
n=$((n+1)); if node "$C" --file "$HERE/boards/01-first-nothing.json" --pricing 'not json' >/dev/null 2>&1; then echo "FAIL --pricing with bad JSON must stop"; fail=1; else echo "ok   --pricing with bad JSON stops"; fi
# a price is a number of 0 or more, from the option or from the environment, or nothing is planned (exit 2)
for bad in '{"codex_cli":"abc"}' '{"codex_cli":null}' '{"codex_cli":-5}' '[16]' '"16"'; do
  n=$((n+1)); node "$C" --file "$HERE/boards/01-first-nothing.json" --pricing "$bad" >/dev/null 2>&1; rc=$?
  if [ "$rc" = 2 ]; then printf 'ok   %-45s exit 2\n' "--pricing $bad"; else printf 'FAIL %-45s exit %s (wanted 2)\n' "--pricing $bad" "$rc"; fail=1; fi
  n=$((n+1)); OLYMPUS_PRICING="$bad" node "$C" --file "$HERE/boards/01-first-nothing.json" >/dev/null 2>&1; rc=$?
  if [ "$rc" = 2 ]; then printf 'ok   %-45s exit 2\n' "OLYMPUS_PRICING=$bad"; else printf 'FAIL %-45s exit %s (wanted 2)\n' "OLYMPUS_PRICING=$bad" "$rc"; fail=1; fi
done
n=$((n+1)); OLYMPUS_PRICING='{not json' node "$C" --file "$HERE/boards/01-first-nothing.json" >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then echo "ok   OLYMPUS_PRICING that is not JSON stops"; else echo "FAIL OLYMPUS_PRICING that is not JSON: exit $rc (wanted 2)"; fail=1; fi
n=$((n+1)); t=$(node "$C" --file "$HERE/boards/01-first-nothing.json" --json --pricing '{"codex_cli":20}' 2>/dev/null | jq -r '.plan.tokens'); if [ "$t" = 20 ]; then echo "ok   a valid price override is used (1 Orion = 20)"; else echo "FAIL a valid price override: tokens $t (wanted 20)"; fail=1; fi
# the plan's own estimate uses the live run prices of 8 Dec 2026: 4 Vega = 80 (20 a run; it was 10)
n=$((n+1)); t=$(node "$C" --file "$HERE/boards/11-orion-0-of-4-long.json" --json 2>/dev/null | jq -r '.plan.tokens'); if [ "$t" = 80 ]; then echo "ok   4 Vega are planned at 80 tokens (Vega 20 a run)"; else echo "FAIL 4 Vega planned at $t tokens (wanted 80: Vega 20 a run since 8 Dec 2026)"; fail=1; fi
# the hinted row is named for what it is, never as "the rule changed"; the cheat hold says its numbers and its way on
n=$((n+1)); o=$(node "$C" --file "$(ls "$HERE"/boards/*-hinted-row-pending.json)" 2>/dev/null); if printf '%s' "$o" | grep -q 'hinted runs on this version' && ! printf '%s' "$o" | grep -q 'does not know'; then echo "ok   the hinted row is explained and is not an unknown row"; else echo "FAIL the hinted row is not explained, or is called unknown"; fail=1; fi
n=$((n+1)); o=$(node "$C" --file "$(ls "$HERE"/boards/*-cheat-probe.json)" --json 2>/dev/null | jq -r '.plan.why'); if printf '%s' "$o" | grep -q 'passes again at 6 graded runs (1 now)' && printf '%s' "$o" | grep -q 'rollouts-run <ID> --more' && printf '%s' "$o" | grep -q 'ORION: 3 Orion, 48 tokens'; then echo "ok   the cheat hold names the rate, the run count that clears it and the plan under it"; else echo "FAIL the cheat hold text: $o"; fail=1; fi
# the fair row failed by Trial QA's wrong-pass rulings (gVisor #5270, 9 Dec 2026): with live FAIL_FALSE_PASS runs the hold
# names the tests-only push and the re-eval after the contest route; with none (board 38), or with them stale, it does not
FFP="For a FAIL_FALSE_PASS ruling, reproduce the contract violation and add a test that exposes it. Keep conforming runs green. Change a PASS_VERIFIED run's expected grade only with independent evidence of a separate contract violation. Replay every graded patch before the tests-only push. When the user's re-evaluation finishes, check the grades and the fairness row."
fb=$(mktemp "${TMPDIR:-/tmp}/states-ffp.XXXXXX")
jq '.runs = [{"id":"rd7ffp1vega01","label":"Vega #1","taskAgentCodename":"Vega","status":"completed","verdict":"FAIL_FALSE_PASS","fault":"pass"},
             {"id":"rd7ffp2vega02","label":"Vega #2","taskAgentCodename":"Vega","status":"completed","verdict":"FAIL_FALSE_PASS","fault":"pass"},
             {"id":"rd7ffp3vega03","label":"Vega #3","taskAgentCodename":"Vega","status":"completed","verdict":"PASS_VERIFIED","fault":"pass"}]
    | (.criteria.criteria[] | select(.id == "fair")) |= (.detail = "2 runs flagged")' "$HERE/boards/38-fair-failed-at-full.json" > "$fb"
n=$((n+1)); o=$(node "$C" --file "$fb" --json 2>/dev/null | jq -r '"\(.plan.state) \(.plan.kind) | \(.plan.why)"')
if printf '%s' "$o" | grep -q '^BOARD_HOLD row-failed' && printf '%s' "$o" | grep -qF "$FFP" && printf '%s' "$o" | grep -qF '2 live run(s) read FAIL_FALSE_PASS: Vega #1 rd7ffp1vega0, Vega #2 rd7ffp2vega0.' && printf '%s' "$o" | grep -qF 'contests the blocker'; then echo "ok   a fair row failed by FAIL_FALSE_PASS names the tests-only push and the re-eval, the contest route kept"; else echo "FAIL the fair hold over FAIL_FALSE_PASS runs: $o" | cut -c1-600; fail=1; fi
jq '.runs |= map(.stale = true)' "$fb" > "$fb.stale"
for b in "$fb.stale:the flagged runs stale" "$HERE/boards/38-fair-failed-at-full.json:board 38, no run"; do
  n=$((n+1)); o=$(node "$C" --file "${b%%:*}" --json 2>/dev/null | jq -r '.plan.why')
  if printf '%s' "$o" | grep -qF 'contests the blocker' && ! printf '%s' "$o" | grep -qF "FAIL_FALSE_PASS"; then echo "ok   a fair row with no live FAIL_FALSE_PASS run keeps the contest route alone (${b#*:})"; else echo "FAIL the fair hold with no live FAIL_FALSE_PASS run (${b#*:}): $o" | cut -c1-600; fail=1; fi
done
rm -f "$fb" "$fb.stale"
echo "$n checks, $([ "$fail" = 0 ] && echo all as expected || echo MISMATCHES)"; exit $fail
