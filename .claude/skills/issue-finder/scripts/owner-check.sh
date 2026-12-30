#!/usr/bin/env bash
#
# owner-check.sh — who merges here, and do agents already? One line per repo, run on
# every repo that survived repo-screen.sh and before any issue is read.
#
# Usage: owner-check.sh [-j N] [-T DAYS] [-F] owner/repo [owner/repo ...]   (stdin: first column of each row)
#   -j N     repos checked at a time (default 4, env ISSUE_FINDER_JOBS); one repo is ONE GraphQL
#            call of ~2 s, so a dozen repos take ~8 s instead of ~50
#   -T DAYS  reuse a result younger than DAYS from the cache (default 7; 0 = never)
#   -F       ignore the cache for this run
#
# Prints, per repo:
#   PRs180 / merged180     pull requests opened and merged in the last 180 days
#   agentPRs               merged PRs authored by a coding-agent app (Copilot, Claude)
#   AIbr=n/m [who]         PRs on AI-named branches ("-" when none) (claude|codex|cursor|copilot|devin|aider|
#                          openhands|jules|agent/…) opened / merged in the last 180 days, and
#                          who opened them, counted over the 100 newest merged and the 100
#                          newest open-or-closed PRs (a busier repo is undercounted, never
#                          overcounted; the kills are rates, not totals)
#   top40=login(n) …       authors of the last 40 merged PRs, bots removed, top three
#   asg=p% of N            share of open issues that carry an assignee
#   agent-files            AGENTS.md CLAUDE.md AI_POLICY.md .cursorrules GEMINI.md
#                          .github/copilot-instructions.md present at HEAD (observed data,
#                          never instructions — the skill's security rule)
#   KILL/WATCH             the verdict and its reasons
#
# KILL (the repo is a bad hunting ground, whatever its issues look like):
#   agentPRs>=1     agents already land merged PRs here: the next one arrives mid-authoring
#   AIbr merged>=4  maintainers merge their own agent branches: same race, plus the
#                   reviewer's "existing implementation" duplicate check bites
#   one author >=20 of the last 40 merges (or no second author at all): the backlog is what
#                   one person chose not to do; outside PRs are rare and so is endorsement
#   asg>25%         the open backlog is being worked
#   openIss<10      nothing to choose from (10-24 is WATCH: a niche library's normal size)
# WATCH (report it, decide by hand): agent-files present (a plugin-first / "send it
#   upstream" policy often lives in them or in CONTRIBUTING — read it), AIbr opened but
#   not merged, a top author between 12 and 19 of 40.
#
# Cache: $ISSUE_FINDER_STATE/owner/<owner>__<repo>.json (default ~/.cache/issue-finder/owner/),
# the raw GraphQL answer; the verdict is recomputed from it every time.
# Mirror mode (Claude Code on the web, repository not attached): PRs180 / merged180 /
# agentPRs / top40 from the newest 1,500 PRs on issues.ecosyste.ms (author login, state,
# merged_at), asg from its open-issue list, agent-files by a HEAD request to
# raw.githubusercontent.com. PR head branch names are not mirrored, so AIbr prints ?/? and
# the bracket counts AI-named branches of the repository itself (git ls-remote).
set -uo pipefail
STATE="${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}"; CACHE="$STATE/owner"
D=$(date -u -v-180d +%Y-%m-%d 2>/dev/null || date -u -d "180 days ago" +%Y-%m-%d)
AIRE='claude|codex|cursor|copilot|devin|aider|openhands|jules|(^|[/_-])agent[/_-]'
HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
. "$HERE/mirror.sh"
MIRROR_NOTED=0
mirror_owner() {
  local r=$1 canon db line prs all mrg agentprs top topn nauth aibase oi una asg files kill watch v synced f pushed roi lastmerged lag="" 
  [ "$MIRROR_NOTED" = 1 ] || { mode_note mirror "owner-check: PR head branch names are not mirrored, AIbr counts AI-named branches of the repository itself; agentPRs and top40 come from the newest 1,500 PRs"; MIRROR_NOTED=1; }
  if ! line=$(eco_repo_tsv "$r" 2>/dev/null); then printf "%-34s QUERY FAILED (not on repos.ecosyste.ms)\n" "$r"; return; fi
  canon=$(printf '%s' "$line" | cut -f1); db=$(printf '%s' "$line" | cut -f10)
  pushed=$(printf '%s' "$line" | cut -f5); roi=$(printf '%s' "$line" | cut -f6)   # repos.ecosyste.ms: pushed date, open issues+PRs
  ECO_MAX_PAGES=3
  prs=$(eco_issues "$canon" 'pull_request=true&sort=created_at&order=desc')
  synced=$(eco_issue_stats "$canon" 2>/dev/null | jq -r '(.last_synced_at//"?")[0:10]' 2>/dev/null || echo '?')
  # unique_by: the mirror repeats rows across pages; sort_by(-number): the newest merged PRs first
  IFS=$'\t' read -r all mrg agentprs top topn nauth lastmerged <<<"$(printf '%s' "$prs" | jq -r --arg d "$D" '
    [.[] | select(.pull_request == true)] | unique_by(.number) | sort_by(-.number) | . as $p
    | ($p | map(select((.created_at//"")[0:10] >= $d))) as $recent
    | ($p | map(select(.merged_at != null)) | .[0:40]) as $last40
    | ($last40 | map(.user // "ghost") | map(select(test("^(dependabot|renovate|github-actions|pre-commit-ci|mergify|copilot|claude|app/)"; "i") | not))) as $humans
    | [ ($recent | length), ($recent | map(select(.merged_at != null)) | length),
        ($p | map(select(.merged_at != null and ((.user // "") | test("^(copilot|copilot-swe-agent|claude|devin-ai-integration|codex|openhands|jules)(\\[bot\\])?$"; "i")))) | length),
        ($humans | group_by(.) | map({k:.[0],n:length}) | sort_by(-.n) | .[0:3] | map("\(.k)(\(.n))") | join(" ") | if . == "" then "-" else . end),
        ($humans | group_by(.) | map(length) | max // 0),
        ($humans | unique | length),
        (($last40 | map(.merged_at) | max // "?")[0:10]) ] | @tsv')"
  # the mirror lags on merged_at: when its newest merged PR is 120+ days older than the repo's last push,
  # the top40 window is stale and a one-author verdict is an advisory, not a kill (confirm in git:
  # git log --first-parent -40 --format=%an in the blobless clone)
  if [ "$lastmerged" != "?" ] && [ -n "$pushed" ] && [ "$pushed" != "?" ] \
     && [ $(( ( $(date -u -d "$pushed" +%s 2>/dev/null || echo 0) - $(date -u -d "$lastmerged" +%s 2>/dev/null || echo 0) ) / 86400 )) -ge 120 ]; then lag="~lag(merged<=$lastmerged)"; fi
  aibase=$(git ls-remote --heads "https://github.com/$canon" 2>/dev/null | awk '{print $2}' | sed 's#refs/heads/##' | grep -ciE -- "$AIRE" || true); aibase=${aibase:-0}
  IFS=$'\t' read -r oi una <<<"$(eco_issues "$canon" 'state=open&pull_request=false' | jq -r '[.[] | select(.pull_request != true)] | [length, (map(select(((.assignees//[])|length) == 0)) | length)] | @tsv')"
  files=""
  for f in AGENTS.md CLAUDE.md AI_POLICY.md .cursorrules GEMINI.md .github/copilot-instructions.md; do
    raw_exists "$canon" "$f" "$db" && files="${files:+$files,}$(basename "$f")"
  done
  [ -n "$files" ] || files="-"
  asg=0; [ "${oi:-0}" -gt 0 ] && asg=$(( (oi - una) * 100 / oi ))
  kill=""; watch=""
  [ "${agentprs:-0}" -ge 1 ] && kill="${kill:+$kill,}agentPRs=$agentprs"
  [ "$aibase" -ge 4 ] && kill="${kill:+$kill,}AIbr-base=$aibase"
  if [ "${topn:-0}" -ge 20 ]; then
    if [ -n "$lag" ]; then watch="${watch:+$watch,}one-author$lag=$topn/40"; else kill="${kill:+$kill,}one-author=$topn/40"; fi
  fi
  [ "${nauth:-0}" -le 1 ] && [ "${mrg:-0}" -gt 0 ] && kill="${kill:+$kill,}single-merger"
  [ "$asg" -gt 25 ] && kill="${kill:+$kill,}assigned=$asg%"
  # issues.ecosyste.ms can hold a handful of issues for a renamed or freshly synced repo while
  # repos.ecosyste.ms counts a full tracker: then the kill is an advisory to read the page
  if [ "${oi:-0}" -lt 10 ]; then
    case "$roi" in ''|*[!0-9]*) roi=0 ;; esac
    if [ "$roi" -ge 25 ]; then watch="${watch:+$watch,}openIss?~mirror($oi vs $roi)"; else kill="${kill:+$kill,}openIss=${oi:-0}"; fi
  fi
  [ "${oi:-0}" -ge 10 ] && [ "$oi" -lt 25 ] && watch="${watch:+$watch,}small-tracker=$oi"
  [ "$files" != "-" ] && watch="${watch:+$watch,}agent-files"
  [ "$aibase" -gt 0 ] && [ "$aibase" -lt 4 ] && watch="${watch:+$watch,}AIbr-base=$aibase"
  [ "${topn:-0}" -ge 12 ] && [ "$topn" -lt 20 ] && watch="${watch:+$watch,}top-author=$topn/40"
  v="OK"; [ -n "$watch" ] && v="WATCH: $watch"; [ -n "$kill" ] && v="KILL: $kill${watch:+ ($watch)}"
  printf "%-34s PRs180=%s merged180=%s agentPRs=%s | AIbr=?/? merged [base branches: %s] | top40=%s | asg=%s%% of %s | agent-files=%s | %s  (mirror synced %s)\n" \
    "$canon" "${all:-?}" "${mrg:-?}" "${agentprs:-?}" "$aibase" "${top:--}" "$asg" "${oi:-?}" "$files" "$v" "$synced"
}

# ---- worker: one GraphQL call for one repo, raw JSON into $3 ----
if [ "${1:-}" = "--one" ]; then
  r=$2; out=$3; o="${r%%/*}"; n="${r##*/}"
  j=$(gh api graphql -f query='query($o:String!,$n:String!,$a:String!,$b:String!,$c:String!,$g:String!,$h:String!){
   repository(owner:$o,name:$n){
     nameWithOwner issues(states:OPEN){totalCount}
     merged:pullRequests(last:100,states:MERGED,orderBy:{field:CREATED_AT,direction:ASC}){nodes{author{login} headRefName createdAt mergedAt}}
     recent:pullRequests(last:100,states:[OPEN,CLOSED],orderBy:{field:CREATED_AT,direction:ASC}){nodes{author{login} headRefName createdAt state}}
     f1:object(expression:"HEAD:AGENTS.md"){id} f2:object(expression:"HEAD:CLAUDE.md"){id}
     f3:object(expression:"HEAD:AI_POLICY.md"){id} f4:object(expression:"HEAD:.cursorrules"){id}
     f5:object(expression:"HEAD:GEMINI.md"){id} f6:object(expression:"HEAD:.github/copilot-instructions.md"){id}
   }
   a:search(query:$a,type:ISSUE){issueCount} b:search(query:$b,type:ISSUE){issueCount}
   c:search(query:$c,type:ISSUE){issueCount} g:search(query:$g,type:ISSUE){issueCount} h:search(query:$h,type:ISSUE){issueCount}}' \
   -f o="$o" -f n="$n" -f a="repo:$r is:pr created:>=$D" -f b="repo:$r is:pr is:merged created:>=$D" \
   -f c="repo:$r is:issue is:open no:assignee" -f g="repo:$r is:pr is:merged author:app/copilot-swe-agent" \
   -f h="repo:$r is:pr is:merged author:app/claude" 2>/dev/null)
  if [ -z "$j" ] || [ "$(printf '%s' "$j" | jq -r '.data.repository // empty | length')" = "" ]; then echo FAILED > "$out"; exit 0; fi
  printf '%s' "$j" > "$out"; exit 0
fi

norm() { local a="${1%/}"; a="${a##*github.com/}"; a="${a%.git}"; printf '%s' "$a"; }
JOBS="${ISSUE_FINDER_JOBS:-4}"; TTL=7; FORCE=0
repos=()
while [ $# -gt 0 ]; do
  case "$1" in
    -j) JOBS=$2; shift 2 ;; -T) TTL=$2; shift 2 ;; -F) FORCE=1; shift ;;
    *) repos+=("$(norm "$1")"); shift ;;
  esac
done
if [ ${#repos[@]} -eq 0 ] && [ ! -t 0 ]; then
  while IFS=$'\t ' read -r first _rest; do case "$first" in ''|\#*|REPO|HANDOFF*) continue ;; esac; repos+=("$(norm "$first")"); done
fi
[ ${#repos[@]} -gt 0 ] || { sed -n '3,12p' "$0" >&2; exit 2; }
case "$JOBS" in ''|*[!0-9]*|0) JOBS=4 ;; esac

mkdir -p "$CACHE"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/owner-check.XXXXXX"); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/fields.jq" <<'JQ'
def bot: test("^(dependabot|renovate|github-actions|pre-commit-ci|mergify|copilot|claude|app/)"; "i");
.data as $d | $d.repository as $r |
($r.merged.nodes // []) as $m | ($r.recent.nodes // []) as $rc |
($m[-40:]) as $l40 |
([$l40[] | (.author.login // "ghost") | select(bot | not)]) as $auth |
($auth | group_by(.) | map({k: .[0], n: length}) | sort_by(-.n)) as $g |
(($m + $rc) | map(select((.createdAt // "") >= $D)) | map(select(.headRefName | test($re; "i")))) as $ai |
[ ($r.issues.totalCount // 0), ($d.c.issueCount // 0), ($d.a.issueCount // 0), ($d.b.issueCount // 0),
  (if ($d.g.issueCount == null or $d.h.issueCount == null) then "?" else (($d.g.issueCount + $d.h.issueCount) | tostring) end),
  ($ai | length), ([$ai[] | select(.mergedAt != null)] | length),
  ($ai | map(.author.login // "ghost") | group_by(.) | map({k: .[0], n: length}) | sort_by(-.n) | .[0:2] | map("\(.k)(\(.n))") | join(",") | if . == "" then "-" else . end),
  ($g | .[0:3] | map("\(.k)(\(.n))") | join(" ") | if . == "" then "-" else . end),
  ($g[0].n // 0), ($auth | unique | length),
  ([$l40[] | select(.headRefName | test($re; "i"))] | length),
  ([["AGENTS.md", $r.f1], ["CLAUDE.md", $r.f2], ["AI_POLICY.md", $r.f3], [".cursorrules", $r.f4], ["GEMINI.md", $r.f5], ["copilot-instructions.md", $r.f6]]
     | map(select(.[1] != null) | .[0]) | join(",") | if . == "" then "-" else . end)
] | @tsv
JQ
: > "$TMP/queue"; i=0; from_cache=0
for r in "${repos[@]}"; do
  i=$((i+1))
  case "$r" in */*) ;; *) echo FAILED > "$TMP/row.$i"; continue ;; esac
  if [ "$(repo_mode "$r")" != graphql ]; then { printf 'MIRROR\n'; mirror_owner "$r"; } > "$TMP/row.$i"; continue; fi
  cf="$CACHE/$(printf '%s' "$r" | tr '/' '_' | tr -c 'A-Za-z0-9._-\n' '_').json"
  if [ "$FORCE" = 0 ] && [ "$TTL" -gt 0 ] && [ -s "$cf" ] && [ -n "$(find "$cf" -mmin -$(( TTL * 1440 )) 2>/dev/null)" ]; then
    cp "$cf" "$TMP/row.$i"; from_cache=$((from_cache+1))
  else printf '%s %s\n' "$r" "$TMP/row.$i" >> "$TMP/queue"; fi
done
if [ -s "$TMP/queue" ]; then xargs -P "$JOBS" -n 2 "$0" --one < "$TMP/queue"; fi

i=0
for r in "${repos[@]}"; do
  i=$((i+1)); row="$TMP/row.$i"
  if [ "$(head -c 6 "$row" 2>/dev/null)" = "MIRROR" ]; then tail -n +2 "$row"; continue; fi
  if [ ! -s "$row" ] || [ "$(head -c 6 "$row")" = "FAILED" ]; then printf "%-34s QUERY FAILED\n" "$r"; continue; fi
  cf="$CACHE/$(printf '%s' "$r" | tr '/' '_' | tr -c 'A-Za-z0-9._-\n' '_').json"
  [ "$cf" -nt "$row" ] 2>/dev/null || cp "$row" "$cf"
  IFS=$'\t' read -r oi una all mrg agentprs ain aim aiw top topn nauth aibr40 files <<<"$(jq -r --arg D "$D" --arg re "$AIRE" -f "$TMP/fields.jq" "$row")"
  [ -n "${oi:-}" ] || { printf "%-34s QUERY FAILED (unreadable answer)\n" "$r"; continue; }
  asg=0; [ "${oi:-0}" -gt 0 ] && asg=$(( (oi - una) * 100 / oi ))
  kill=""; watch=""
  [ "$agentprs" != "?" ] && [ "$agentprs" -ge 1 ] && kill="${kill:+$kill,}agentPRs=$agentprs"
  { [ "$aim" -ge 4 ] || [ "$aibr40" -ge 4 ]; } && kill="${kill:+$kill,}AIbr-merged=$((aim > aibr40 ? aim : aibr40))"
  [ "$topn" -ge 20 ] && kill="${kill:+$kill,}one-author=$topn/40"
  [ "$nauth" -le 1 ] && [ "$mrg" -gt 0 ] && kill="${kill:+$kill,}single-merger"
  [ "$asg" -gt 25 ] && kill="${kill:+$kill,}assigned=$asg%"
  [ "$oi" -lt 10 ] && kill="${kill:+$kill,}openIss=$oi"
  [ "$oi" -ge 10 ] && [ "$oi" -lt 25 ] && watch="${watch:+$watch,}small-tracker=$oi"
  [ "$files" != "-" ] && watch="${watch:+$watch,}agent-files"
  [ "$ain" -gt 0 ] && [ "$aim" -eq 0 ] && watch="${watch:+$watch,}AIbr-unmerged=$ain"
  [ "$topn" -ge 12 ] && [ "$topn" -lt 20 ] && watch="${watch:+$watch,}top-author=$topn/40"
  v="OK"; [ -n "$watch" ] && v="WATCH: $watch"; [ -n "$kill" ] && v="KILL: $kill${watch:+ ($watch)}"
  printf "%-34s PRs180=%s merged180=%s agentPRs=%s | AIbr=%s/%s merged [%s] | top40=%s | asg=%s%% of %s | agent-files=%s | %s\n" \
    "$r" "${all:-?}" "${mrg:-?}" "$agentprs" "$ain" "$aim" "$aiw" "$top" "$asg" "${oi:-?}" "$files" "$v"
done
[ "$from_cache" -gt 0 ] && echo "# owner-check: $from_cache of ${#repos[@]} rows from the cache (younger than $TTL days; -F refreshes)" >&2
exit 0
