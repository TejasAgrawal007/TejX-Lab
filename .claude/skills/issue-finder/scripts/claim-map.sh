#!/usr/bin/env bash
#
# claim-map.sh — build the set of issues in a repo that are ALREADY CLAIMED by a
# pull request, in a single paginated GraphQL call.
#
# This is the bulk pre-filter for issue-finder. Run it ONCE per repo, before you
# score any candidate, and subtract its issue numbers from the candidate pool.
# Keyword-based PR searching (`gh search prs --repo R "<keywords>"`) misses these
# routinely; `closingIssuesReferences` is the same link GitHub itself renders in
# the "Linked pull requests" sidebar, so it does not depend on guessing words.
#
# Usage:
#   ./claim-map.sh OWNER REPO [open|all]
#     open  (default) — only OPEN PRs. ~1-2s. Answers "is someone working on it now?"
#     all             — OPEN + MERGED PRs. ~30s on a large repo. Also answers
#                       "was this already shipped?"
#
# Output (TSV, one line per issue<-PR link):
#   issue_number <TAB> pr_number <TAB> pr_state <TAB> draft|ready <TAB> pr_updated
#
# Two sources per PR, unioned: GitHub's own closingIssuesReferences link, and the closing
# keywords in the PR's title and text. The second matters because GitHub links only the
# FIRST item of "Fixes #12, #13 and #14" - #13 and #14 are claimed just the same.
#
# Example:
#   ./claim-map.sh OWNER REPO all > claims.tsv
#   grep -E "^972	" claims.tsv    # -> 972  13946  OPEN  ready  2026-07-23   (issue 972 is claimed by PR 13946)
#
# Cost: GraphQL quota is 5000 points/hr and a full run of a large repo used ~128.
# This is far cheaper than the Search API (30 requests/MINUTE), which is what the
# keyword approach burns.

set -euo pipefail

OWNER="${1:?usage: claim-map.sh OWNER REPO [open|all]}"
REPO="${2:?usage: claim-map.sh OWNER REPO [open|all]}"
MODE="${3:-open}"

case "$MODE" in
  open) STATES='[OPEN]' ;;
  all)  STATES='[OPEN,MERGED]' ;;
  *)    echo "mode must be 'open' or 'all', got '$MODE'" >&2; exit 2 ;;
esac

HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
JQA=(--arg lre "$CLOSING_JQ_LRE" --arg u1 "$(closing_jq_u1 "$OWNER/$REPO")" --arg u2 "$(closing_jq_u2 "$OWNER/$REPO")")

if [ "$(repo_mode "$OWNER/$REPO")" = mirror ]; then
  # Mirror mode (Claude Code on the web, repository not attached): issues.ecosyste.ms holds
  # every PR's title, state and merged_at but not its body, so the map is rebuilt from closing
  # keywords in PR TITLES ("fix #12", "closes #12, #13") over the 2,000 most recently updated
  # PRs. Most claims live in bodies: pair this with git-claims.sh (closing keywords in PR
  # commits, issue-numbered branches) and, per shortlisted issue, the WebFetch read of
  # https://github.com/O/R/issues?q=is%3Aissue+is%3Aopen+linked%3Apr (the sidebar links).
  . "$HERE/mirror.sh"
  mode_note mirror "claim-map: PR titles only, bodies are not mirrored; draft column prints ?"
  ECO_MAX_PAGES=4
  eco_issues "$OWNER/$REPO" 'pull_request=true&sort=updated_at&order=desc' | jq -r "${JQA[@]}" --arg mode "$MODE" "$CLOSING_JQ_DEF"'
    .[] | select(.pull_request == true) | select(.state == "open" or (.merged_at != null and $mode == "all")) | . as $pr
    | ((.title // "") | closing) | .[] | select(. != $pr.number)
    | "\(.)\t\($pr.number)\t\(if $pr.state == "open" then "OPEN" else "MERGED" end)\t?\t\(($pr.updated_at // "")[:10])"'
  exit 0
fi

if [ "$(gh_mode)" = rest ]; then
  # REST mode (Claude Code on the web): closingIssuesReferences is GraphQL-only, so the
  # links are rebuilt from the closing keywords (and closing lists) in each PR's title and
  # body - the same text GitHub parses to create the sidebar link - over the most recently
  # updated PRs (CLAIM_MAP_PAGES x 100, default 2,000). Output is identical.
  gh_mode_note
  STATE=open; [ "$MODE" = all ] && STATE=all
  PAGES="${CLAIM_MAP_PAGES:-20}"
  for p in $(seq 1 "$PAGES"); do
    page=$(gh api "repos/$OWNER/$REPO/pulls?state=$STATE&sort=updated&direction=desc&per_page=100&page=$p") || break
    n=$(printf '%s' "$page" | jq 'length')
    [ "$n" -gt 0 ] || break
    printf '%s' "$page" | jq -r "${JQA[@]}" "$CLOSING_JQ_DEF"'
      .[] | select(.state == "open" or .merged_at != null) | . as $pr
      | (((.title // "") + "\n" + (.body // "")) | closing) | .[] | select(. != $pr.number)
      | "\(.)\t\($pr.number)\t\(if $pr.state == "open" then "OPEN" else "MERGED" end)\t\(if $pr.draft then "draft" else "ready" end)\t\($pr.updated_at[:10])"'
    [ "$n" -lt 100 ] && break
  done
  exit 0
fi

# NOTE: do NOT pass a cursor variable yourself. `gh api graphql -f cursor=null`
# sends the literal STRING "null", which GitHub rejects with
# INVALID_CURSOR_ARGUMENTS and silently yields zero rows. `--paginate` drives the
# variable that must literally be named $endCursor, alongside a pageInfo block.
gh api graphql --paginate \
  -f owner="$OWNER" -f repo="$REPO" \
  -f query='
    query($owner:String!,$repo:String!,$endCursor:String){
      repository(owner:$owner,name:$repo){
        pullRequests(first:100, states:'"$STATES"',
                     orderBy:{field:UPDATED_AT,direction:DESC}, after:$endCursor){
          pageInfo{ hasNextPage endCursor }
          nodes{
            number title state isDraft updatedAt bodyText
            closingIssuesReferences(first:10){ nodes{ number } }
          }
        }
      }
    }' \
  | jq -r "${JQA[@]}" "$CLOSING_JQ_DEF"'
        .data.repository.pullRequests.nodes[]
        | . as $pr
        | ([.closingIssuesReferences.nodes[].number] + (((.title // "") + "\n" + (.bodyText // "")) | closing)) | unique | .[]
        | select(. != $pr.number)
        | "\(.)\t\($pr.number)\t\($pr.state)\t\(if $pr.isDraft then "draft" else "ready" end)\t\($pr.updatedAt[:10])"'
