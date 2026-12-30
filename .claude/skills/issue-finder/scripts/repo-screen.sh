#!/usr/bin/env bash
#
# repo-screen.sh — cheap sourceability screen for issue-finder candidates: one
# GraphQL call per repo, no clone, no model read. Run it on every repo a draw
# produced (or the user named) BEFORE any issue is looked at, so model reads are spent
# only on repos that can hold a winner.
#
# Usage:
#   repo-screen.sh owner/repo [owner/repo ...]
#   repo-screen.sh -f repos.txt              one owner/repo or URL per line
#   repo-draw.sh ... | repo-screen.sh        stdin: first column of each row
#   -a   print every repo, including SKIPs (default: SKIPs go to stderr as one line each)
#   -j N run N GraphQL calls at a time (default 4, env ISSUE_FINDER_JOBS); one call takes ~4 s,
#        so 20 repos screen in ~20 s instead of ~80
#   -T D reuse a screen younger than D days from the cache (default 7; 0 = never reuse)
#   -F   ignore the cache for this run (fresh calls, cache still refreshed)
#
# Cache: $ISSUE_FINDER_STATE/screen/<owner>__<repo>.tsv (default ~/.cache/issue-finder/screen/),
# the raw numbers of the last call; the flags are recomputed from them every time, so a
# rule change applies to cached rows too. A repo that failed is never cached.
#
# Columns: STARS, C90/C365 (default-branch commits in 90/365 days), MERGED (human
# PRs merged on GitHub in 365 days), CLOSING (of those, linked to an issue),
# LINK% (CLOSING/MERGED), OPENISS (true open issues, not PRs), OPENPR, CODE-KB
# (Go + Python + Rust + TypeScript + JavaScript bytes), CI (default branch status), then the flags.
#
# HARD flags (platform rules and the "nothing to hunt" cases; the repo is SKIPped):
#   ARCHIVED FORK STARS<500 LIC!(not on the platform allowlist) LANG!(not Go/Python/Rust/TypeScript/JavaScript)
#   DEAD-365d(no commit in a year) ISSUES-OFF OPENISS<10
# ADVISORY flags (a hand check, never a kill on their own):
#   SMALL-TRACKER-n  10-24 open issues: a niche library's normal size (python-hyper/h2 had
#                20 when it produced a backup); expect one or two candidates, not a pool
#   LIC?         license unknown to GitHub or not on the allowlist as written (ISC,
#                Unlicense, MIT-0 …): read the LICENSE file and decide
#   DEAD-90d     no commit in 90 days           LOW-ACT   fewer than 20 commits in a year
#   THRU-n       fewer than 20 issue-closing merged PRs in a year
#   BACKLOG-ny   open issues / yearly closing rate (>=10y hard-ish, 4-10y "backlog?")
#   LINK-LOW     under 15% of merged PRs cite an issue (issues are not how work arrives)
#   EXT-REVIEW?  commits land but almost nothing merges through GitHub PRs: the repo
#                reviews elsewhere (Gerrit, mailing list, Phabricator). Availability
#                must then also be checked in that queue; the throughput flags mean
#                nothing here. sqlalchemy/alembic is the canonical case.
#   CROWDED      open PRs >= 100, or more open PRs than open issues: landing zones
#                will be contested (S10); read pr-overlap output with extra care
#   CI-RED       default branch failing (cancelled is not red)   THIN  under 1 MB of the five languages
#
# Calibration: the three repos of the 2026-09-25 niche run that produced a winner and
# two backups (sqlalchemy/alembic, python-hyper/h2, osrg/gobgp) all carry THRU/BACKLOG
# flags — alembic merges on Gerrit, h2 and gobgp merge few issue-linked PRs — which is
# why throughput is advisory here and not a kill.
# Mirror mode (Claude Code on the web, repository not attached): the same row from
# repos.ecosyste.ms (stars, licence, language, archived, fork, issues on, pushed date, size)
# and issues.ecosyste.ms (open issues, open PRs, past-year merged PRs, past-year activity).
# Not mirrored, printed as ?: C90/C365, CLOSING, LINK%, CI. MERGED is the past year's merged
# PRs; THRU~ and BACKLOG~ are computed from it, THIN~ from the whole-repo size, LOW-ACT~
# from past-year PRs, DEAD-* from the pushed date. The row ends with the mirror sync dates.
set -uo pipefail
HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
. "$HERE/mirror.sh"

STATE="${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}"; CACHE="$STATE/screen"
D90=$(date -u -v-90d +%Y-%m-%dT00:00:00Z 2>/dev/null || date -u -d "90 days ago" +%Y-%m-%dT00:00:00Z)
D365=$(date -u -v-365d +%Y-%m-%dT00:00:00Z 2>/dev/null || date -u -d "365 days ago" +%Y-%m-%dT00:00:00Z)
S365=$(date -u -v-365d +%Y-%m-%d 2>/dev/null || date -u -d "365 days ago" +%Y-%m-%d)
S90=$(date -u -v-90d +%Y-%m-%d 2>/dev/null || date -u -d "90 days ago" +%Y-%m-%d)
# GitHub license keys on the platform allowlist (MIT, BSD variants, Apache-2.0, BSL-1.0, CC-BY).
ALLOW=" mit apache-2.0 bsd-3-clause bsd-2-clause bsd-3-clause-clear 0bsd bsl-1.0 cc-by-4.0 cc-by-3.0 "
BOTS="-author:app/dependabot -author:app/github-actions -author:app/renovate -author:app/mergify -author:app/pre-commit-ci -author:app/allcontributors -author:app/copilot-swe-agent"

MIRROR_NOTED=0
mirror_screen() {
  local r=$1 line canon stars lang lic pushed oi arch fork hasiss db kb sync desc st oiss opr mg pyprs pyiss bots synced2 lic_l hard="" adv="" v
  [ "$MIRROR_NOTED" = 1 ] || { mode_note mirror "repo-screen: C90/C365, CLOSING, LINK% and CI are not mirrored and print as ?; MERGED is the past year's merged PRs; ~ marks an approximation"; MIRROR_NOTED=1; }
  if ! line=$(eco_repo_tsv "$r" 2>/dev/null); then printf "%-38s %s\n" "$r" "QUERY FAILED (not on repos.ecosyste.ms: read https://github.com/$r with WebFetch)"; return; fi
  IFS=$'\t' read -r canon stars lang lic pushed oi arch fork hasiss db kb sync desc <<<"$line"
  st=$(eco_issue_stats "$canon" 2>/dev/null) || st=""
  if [ -n "$st" ]; then
    IFS=$'\t' read -r oiss opr mg pyprs pyiss bots synced2 <<<"$(printf '%s' "$st" | jq -r '[((.issues_count//0)-(.issues_closed_count//0)), ((.pull_requests_count//0)-(.pull_requests_closed_count//0)), (.past_year_merged_pull_requests_count//0), (.past_year_pull_requests_count//0), (.past_year_issues_count//0), (.past_year_bot_pull_requests_count//0), ((.last_synced_at//"?")[0:10])] | @tsv')"
  else oiss=$oi; opr="?"; mg="?"; pyprs="?"; pyiss="?"; bots=0; synced2="-"; fi
  lic_l=$(printf '%s' "$lic" | tr '[:upper:]' '[:lower:]')
  addh() { hard="${hard:+$hard,}$1"; }; adda() { adv="${adv:+$adv,}$1"; }
  [ "$arch" = true ] && addh ARCHIVED
  [ "$fork" = true ] && addh FORK
  [ "$stars" -lt 500 ] && addh "STARS<500"
  case " $ALLOW " in *" $lic_l "*) ;; *) case "$lic_l" in none|null|other|isc|unlicense|mit-0|wtfpl|zlib|cc0-1.0) adda "LIC?-$lic_l" ;; *) addh "LIC!-$lic_l" ;; esac ;; esac
  case "$lang" in Go|Python|Rust|TypeScript|JavaScript) ;; *) addh "LANG!-$lang" ;; esac
  [ "$hasiss" = true ] || addh ISSUES-OFF
  [[ "$pushed" < "$S365" ]] && addh DEAD-365d
  # issues.ecosyste.ms can hold a handful of issues for a renamed or freshly synced repo while
  # repos.ecosyste.ms counts a full tracker (issues+PRs): then it is an advisory, read the page
  if [ "$oiss" != "?" ] && [ "$oiss" -lt 10 ]; then
    case "$oi" in ''|*[!0-9]*) oi=0 ;; esac
    if [ "$oi" -ge 25 ]; then adda "OPENISS?~mirror($oiss-vs-$oi)"; else addh "OPENISS<10"; fi
  fi
  [ "$oiss" != "?" ] && [ "$oiss" -ge 10 ] && [ "$oiss" -lt 25 ] && adda "SMALL-TRACKER-$oiss"
  [[ "$pushed" < "$S90" ]] && ! [[ "$pushed" < "$S365" ]] && adda DEAD-90d
  if [ "$mg" != "?" ]; then
    [ "$pyprs" -lt 10 ] && adda "LOW-ACT~"
    [ "$mg" -le 3 ] && ! [[ "$pushed" < "$S90" ]] && adda "EXT-REVIEW?"
    [ "$mg" -lt 20 ] && adda "THRU~$mg"
    bk=999; [ "$mg" -gt 0 ] && bk=$(( oiss * 10 / mg ))
    [ "$mg" -gt 0 ] && [ "$bk" -ge 100 ] && adda "BACKLOG~$((bk/10))y"
    [ "$bk" -ge 40 ] && [ "$bk" -lt 100 ] && adda "backlog?~$((bk/10)).$((bk%10))y"
    { [ "$opr" -ge 100 ] || { [ "$oiss" -gt 0 ] && [ "$opr" -gt "$oiss" ]; }; } && adda "CROWDED-$opr"
  else adda "NO-ISSUE-STATS"; fi
  [ "$kb" -lt 1000 ] && adda "THIN~${kb}KB"
  if [ -n "$hard" ]; then v="SKIP: $hard${adv:+ ($adv)}"; elif [ -z "$adv" ]; then v="HUNT"; else v="HUNT? $adv"; fi
  if [ -n "$hard" ] && [ "$ALL" = 0 ]; then echo "# skip $canon: $hard" >&2; return; fi
  printf "%-38s %6s %4s %5s %6s %7s %4s%% %7s %6s %7s %-7s %s\n" "$canon" "$stars" "?" "?" "$mg" "?" "?" "$oiss" "$opr" "$kb" "?" "$v  (mirror synced $sync/$synced2)"
}

# ---- worker: one GraphQL call for one repo, raw numbers as one TSV line into $3 ----
if [ "${1:-}" = "--one" ]; then
  r=$2; out=$3; o="${r%%/*}"; n="${r##*/}"
  j=$(gh api graphql \
    -f query='
query($o:String!,$n:String!,$s90:GitTimestamp!,$s365:GitTimestamp!,$qm:String!,$ql:String!){
  repository(owner:$o,name:$n){
    nameWithOwner stargazerCount isArchived isFork hasIssuesEnabled pushedAt
    primaryLanguage{name} licenseInfo{key}
    languages(first:10,orderBy:{field:SIZE,direction:DESC}){edges{size node{name}}}
    issues(states:OPEN){totalCount} pullRequests(states:OPEN){totalCount}
    defaultBranchRef{ name target{ ... on Commit {
      committedDate statusCheckRollup{state}
      c90:history(since:$s90){totalCount} c365:history(since:$s365){totalCount} }}}
  }
  merged:search(query:$qm,type:ISSUE){issueCount}
  linked:search(query:$ql,type:ISSUE){issueCount}
}' \
    -f o="$o" -f n="$n" -f s90="$D90" -f s365="$D365" \
    -f qm="repo:$r is:pr is:merged merged:>=$S365 $BOTS" \
    -f ql="repo:$r is:pr is:merged merged:>=$S365 linked:issue $BOTS" 2>/dev/null)
  if [ -z "$j" ] || [ "$(printf '%s' "$j" | jq -r '.data.repository // empty | length')" = "" ]; then
    echo FAILED > "$out"; exit 0
  fi
  printf '%s' "$j" | jq -r '
    [ .data.repository.nameWithOwner,
      (.data.repository.stargazerCount//0), (.data.repository.isArchived), (.data.repository.isFork), (.data.repository.hasIssuesEnabled),
      (.data.repository.primaryLanguage.name//"?"), (.data.repository.licenseInfo.key//"NULL"),
      (.data.repository.defaultBranchRef.target.committedDate//"?"|.[0:10]),
      (.data.repository.defaultBranchRef.target.statusCheckRollup.state//"NONE"),
      (.data.repository.defaultBranchRef.target.c90.totalCount//0), (.data.repository.defaultBranchRef.target.c365.totalCount//0),
      (.data.merged.issueCount//0), (.data.linked.issueCount//0),
      (.data.repository.issues.totalCount//0), (.data.repository.pullRequests.totalCount//0),
      (([.data.repository.languages.edges[]|select(.node.name|IN("Go","Python","Rust","TypeScript","JavaScript"))|.size]|add//0)/1024|floor)
    ]|@tsv' > "$out"
  exit 0
fi

norm() { local a="${1%/}"; a="${a##*github.com/}"; a="${a%.git}"; printf '%s' "$a"; }
ALL=0; JOBS="${ISSUE_FINDER_JOBS:-4}"; TTL=7; FORCE=0
repos=()
while [ $# -gt 0 ]; do
  case "$1" in
    -a) ALL=1; shift ;;
    -j) JOBS=$2; shift 2 ;;
    -T) TTL=$2; shift 2 ;;
    -F) FORCE=1; shift ;;
    -f) while read -r l; do l=$(norm "$l"); case "$l" in ''|\#*) continue ;; esac; repos+=("${l%%[[:space:]]*}"); done < "$2"; shift 2 ;;
    *) repos+=("$(norm "$1")"); shift ;;
  esac
done
if [ ${#repos[@]} -eq 0 ] && [ ! -t 0 ]; then
  while IFS=$'\t' read -r first _rest; do case "$first" in ''|\#*|REPO|HANDOFF*) continue ;; esac; repos+=("$(norm "$first")"); done
fi
[ ${#repos[@]} -gt 0 ] || { sed -n '3,16p' "$0" >&2; exit 2; }
case "$JOBS" in ''|*[!0-9]*|0) JOBS=4 ;; esac

mkdir -p "$CACHE"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/repo-screen.XXXXXX"); trap 'rm -rf "$TMP"' EXIT
: > "$TMP/queue"; i=0; from_cache=0
for r in "${repos[@]}"; do
  i=$((i+1))
  case "$r" in */*) ;; *) echo FAILED > "$TMP/row.$i"; continue ;; esac
  if [ "$(repo_mode "$r")" != graphql ]; then { printf 'MIRROR\n'; mirror_screen "$r"; } > "$TMP/row.$i"; continue; fi
  cf="$CACHE/$(printf '%s' "$r" | tr '/' '_' | tr -c 'A-Za-z0-9._-\n' '_').tsv"
  if [ "$FORCE" = 0 ] && [ "$TTL" -gt 0 ] && [ -s "$cf" ] && [ -n "$(find "$cf" -mmin -$(( TTL * 1440 )) 2>/dev/null)" ]; then
    cp "$cf" "$TMP/row.$i"; from_cache=$((from_cache+1))
  else
    printf '%s %s\n' "$r" "$TMP/row.$i" >> "$TMP/queue"
  fi
done
if [ -s "$TMP/queue" ]; then xargs -P "$JOBS" -n 2 "$0" --one < "$TMP/queue"; fi

printf "%-38s %6s %4s %5s %6s %7s %5s %7s %6s %7s %-7s %s\n" REPO STARS C90 C365 MERGED CLOSING LINK% OPENISS OPENPR CODE-KB CI FLAGS
i=0
for r in "${repos[@]}"; do
  i=$((i+1)); row="$TMP/row.$i"
  case "$r" in */*) ;; *) echo "repo-screen: cannot parse '$r'" >&2; continue ;; esac
  if [ "$(head -c 6 "$row" 2>/dev/null)" = "MIRROR" ]; then tail -n +2 "$row"; continue; fi
  if [ ! -s "$row" ] || [ "$(head -c 6 "$row")" = "FAILED" ]; then
    printf "%-38s %s\n" "$r" "QUERY FAILED (not found, not attached, or GraphQL unreachable)"; continue
  fi
  cf="$CACHE/$(printf '%s' "$r" | tr '/' '_' | tr -c 'A-Za-z0-9._-\n' '_').tsv"
  grep -qF -- "$(head -c 200 "$row")" "$cf" 2>/dev/null || cp "$row" "$cf"
  IFS=$'\t' read -r canon stars arch fork hasiss lang lic head ci c90 c365 mg lk oi opr kb < "$row"
  pct=0; [ "$mg" -gt 0 ] && pct=$(( lk * 100 / mg ))
  hard=""; adv=""
  addh() { hard="${hard:+$hard,}$1"; }; adda() { adv="${adv:+$adv,}$1"; }
  [ "$arch" = "true" ] && addh ARCHIVED
  [ "$fork" = "true" ] && addh FORK
  [ "$stars" -lt 500 ] && addh "STARS<500"
  case " $ALLOW " in *" $lic "*) ;; *) case "$lic" in NULL|other|isc|unlicense|mit-0|wtfpl|zlib|cc0-1.0) adda "LIC?-$lic" ;; *) addh "LIC!-$lic" ;; esac ;; esac
  case "$lang" in Go|Python|Rust|TypeScript|JavaScript) ;; *) addh "LANG!-$lang" ;; esac
  [ "$hasiss" = "true" ] || addh ISSUES-OFF
  [ "$c365" -eq 0 ] && addh DEAD-365d
  [ "$oi" -lt 10 ] && addh "OPENISS<10"
  [ "$oi" -ge 10 ] && [ "$oi" -lt 25 ] && adda "SMALL-TRACKER-$oi"
  [ "$c90" -eq 0 ] && [ "$c365" -gt 0 ] && adda DEAD-90d
  [ "$c365" -gt 0 ] && [ "$c365" -lt 20 ] && adda LOW-ACT
  if [ "$mg" -le 3 ] && [ "$c365" -ge 60 ]; then adda "EXT-REVIEW?"; fi
  [ "$lk" -lt 20 ] && adda "THRU-$lk"
  bk=999; [ "$lk" -gt 0 ] && bk=$(( oi * 10 / lk ))
  [ "$lk" -gt 0 ] && [ "$bk" -ge 100 ] && adda "BACKLOG-$((bk/10))y"
  [ "$bk" -ge 40 ] && [ "$bk" -lt 100 ] && adda "backlog?-$((bk/10)).$((bk%10))y"
  [ "$mg" -gt 10 ] && [ "$lk" -ge 20 ] && [ "$pct" -lt 15 ] && adda LINK-LOW
  { [ "$opr" -ge 100 ] || { [ "$oi" -gt 0 ] && [ "$opr" -gt "$oi" ]; }; } && adda "CROWDED-$opr"
  [ "$ci" = "FAILURE" ] && adda CI-RED
  [ "$kb" -lt 1000 ] && adda "THIN-${kb}KB"
  if [ -n "$hard" ]; then v="SKIP: $hard${adv:+ ($adv)}"
  elif [ -z "$adv" ]; then v="HUNT"
  else v="HUNT? $adv"; fi
  if [ -n "$hard" ] && [ "$ALL" = 0 ]; then echo "# skip $canon: $hard" >&2; continue; fi
  printf "%-38s %6s %4s %5s %6s %7s %4s%% %7s %6s %7s %-7s %s\n" "$canon" "$stars" "$c90" "$c365" "$mg" "$lk" "$pct" "$oi" "$opr" "$kb" "$ci" "$v"
done
[ "$from_cache" -gt 0 ] && echo "# repo-screen: $from_cache of ${#repos[@]} rows from the cache (younger than $TTL days; -F refreshes)" >&2
exit 0
