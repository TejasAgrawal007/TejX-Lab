#!/usr/bin/env bash
#
# cloud-check.sh — which sourcing channels does this sandbox have? One line per channel,
# then the mode the issue-finder scripts will take. Run it once per session, before a
# draw; paste its verdict into the report's context block.
#
# Usage:  cloud-check.sh [owner/repo ...]     (each named repo is also tested for API attachment)
#
# Channels, in the order the skill needs them:
#   gh graphql / gh search      local sessions only; 403 on Claude Code on the web
#   gh api repos/O/R            only for repositories attached to the session (add_repo
#                               access:"push" - refused for any repo the user cannot push to)
#   repos.ecosyste.ms           repository metadata (the draw's qualifier, the screen)
#   issues.ecosyste.ms          issue and PR lists (claim map, owner check, backlog sweep)
#   raw.githubusercontent.com   committed files at HEAD (awesome lists, agent files, LICENSE)
#   sourcegraph.com             repository discovery by topic / description
#   data.gharchive.org          the issue-first draw (opened issues with bodies, by the hour)
#   git ls-remote               anonymous git (git-claims.sh, clones)
#
# Exit 0 when the mirror path is whole (git + both ecosyste.ms mirrors + raw), 1 otherwise.
set -u
HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
. "$HERE/mirror.sh"

ok=0; bad=0
line() { printf '  %-28s %-8s %s\n' "$1" "$2" "$3"; }
good() { line "$1" OK "$2"; ok=$((ok+1)); }
down() { line "$1" "$2" "$3"; }

echo "issue-finder cloud-check $(date -u +%FT%TZ)"
echo
echo "GitHub API (the local path)"
if command -v gh >/dev/null 2>&1; then
  if login=$(gh api graphql -f query='{viewer{login}}' --jq '.data.viewer.login // empty' 2>/dev/null) && [ -n "$login" ]; then
    good "gh api graphql" "as $login: GraphQL scripts run unchanged"
  else down "gh api graphql" BLOCKED "proxy refuses GraphQL (expected on the web)"; fi
  if gh api 'search/repositories?q=stars:>100000&per_page=1' --jq .total_count >/dev/null 2>&1; then
    good "gh search" "search API reachable"
  else down "gh search" BLOCKED "search API refused (expected on the web)"; fi
  u=$(gh api user --jq .login 2>/dev/null || true)
  if [ -n "$u" ]; then good "gh api user" "token works for attached repos ($u)"; else down "gh api user" FAIL "no GitHub token through the proxy"; fi
  for r in "$@"; do
    r=${r#https://github.com/}; r=${r%/}
    if gh api "repos/$r" --jq .full_name >/dev/null 2>&1; then good "attached $r" "REST branch available for it"
    else down "attached $r" NO "not attached: mirror branch for it"; fi
  done
else
  down "gh" MISSING "gh not installed: REST branches unavailable, mirror branches unaffected"
fi

echo
echo "Mirror channels (the web path; no token)"
m_ok=0
if j=$(eco_repo osrg/gobgp) && [ -n "$j" ]; then
  good "repos.ecosyste.ms" "gobgp: $(printf '%s' "$j" | jq -r '"\(.stargazers_count) stars, synced \(.last_synced_at[0:10])"')"; m_ok=$((m_ok+1))
else down "repos.ecosyste.ms" FAIL "unreachable (HTTP $MIRROR_STATUS): the draw and the screen have no qualifier"; fi
if j=$(eco_issue_stats osrg/gobgp) && [ -n "$j" ]; then
  good "issues.ecosyste.ms" "gobgp: $(printf '%s' "$j" | jq -r '"\(.issues_count) issues, \(.pull_requests_count) PRs, synced \(.last_synced_at[0:10])"')"; m_ok=$((m_ok+1))
else down "issues.ecosyste.ms" FAIL "unreachable (HTTP $MIRROR_STATUS): no claim map, owner check or backlog sweep"; fi
if raw_exists osrg/gobgp README.md; then good "raw.githubusercontent.com" "committed files readable"; m_ok=$((m_ok+1))
else down "raw.githubusercontent.com" FAIL "unreachable: no awesome-list draw, no agent-file check"; fi
n=$(sg_search 'repo:has.topic(bgp) file:^go\.mod$ select:repo fork:no archived:no' 20 | wc -l | tr -d ' ')
if [ "${n:-0}" -gt 0 ]; then good "sourcegraph.com" "$n repos for topic bgp: topic draws available"
else down "sourcegraph.com" FAIL "no answer (HTTP $MIRROR_STATUS): the draw falls back to awesome lists and veins"; fi
k=$(gha_key 400 12)
code=$(curl -sS -o /dev/null -w '%{http_code}' -I --max-time 30 "https://data.gharchive.org/$k.json.gz" 2>/dev/null || echo 000)
if [ "$code" = 200 ]; then good "data.gharchive.org" "archive $k readable: issue-first draw available"
else down "data.gharchive.org" FAIL "HTTP $code: issue-draw.sh must use -S backlog"; fi
if git ls-remote --heads https://github.com/osrg/gobgp master >/dev/null 2>&1; then good "git ls-remote" "anonymous git reads work (git-claims.sh, clones)"; m_ok=$((m_ok+1))
else down "git ls-remote" FAIL "anonymous git blocked: no git-claims.sh, no clones"; fi
echo
echo "Page channel: the WebFetch tool reads github.com issue and PR pages (body, comments,"
echo "  labels, assignees, the Development sidebar) from outside the sandbox. Not testable"
echo "  from a script; the sandbox's own curl to github.com answers 403 and says nothing."
echo
mode=$(gh_mode)
if [ "$mode" = graphql ]; then verdict="graphql — every script takes its GraphQL branch"
elif [ "$m_ok" -ge 4 ]; then verdict="mirror — the scripts take their mirror branches for every repository that is not attached (rest for the attached ones)"
else verdict="DEGRADED — the mirror path is missing a channel above; sourcing is unreliable in this sandbox"; fi
echo "MODE: $verdict"
[ "$mode" = graphql ] || [ "$m_ok" -ge 4 ]
