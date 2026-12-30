#!/usr/bin/env bash
#
# issue-linkage.sh — full "is this issue actually available?" audit for ONE issue.
#
# Run this on every finalist before you name it. It surfaces, in one call, every
# way GitHub records that somebody has already taken the work:
#
#   [CLOSING PR]  a PR whose body says "fixes #N" — GitHub's own linked-PR link — or a PR
#                 that names #N inside a closing LIST ("Fixes #12, #13 and #14": GitHub
#                 links only #12; the others are claimed just the same, marked "(list)").
#                 An OPEN one disqualifies the issue just as a MERGED one does.
#   [BRANCH]      a branch created from the issue (`gh issue develop`). Work has
#                 begun and no PR exists yet — invisible to every PR search.
#   [XREF]        same-repo PRs/issues that merely MENTION this issue. Not an
#                 automatic disqualifier, but this is where you find "superseded
#                 by #X", partial implementations, and tracking issues.
#   [ASSIGNEE]    somebody is assigned; usually means claimed.
#
# Usage:  ./issue-linkage.sh OWNER REPO ISSUE_NUMBER
# Example: ./issue-linkage.sh osrg gobgp 1675
#
# Two gotchas this script exists to avoid:
#  1. `gh issue view N --json closedByPullRequestsReferences` looks like it does
#     this job. It does not: its JSON carries no state/title/isDraft, and it
#     silently omits closed PRs. You cannot tell an open PR from a merged one.
#     This script sets includeClosedPrs:true and asks for state explicitly.
#  2. Cross-referenced events are FLOODED with noise from unrelated forks —
#     random PRs numbered #1, #3, #12 in somebody's fork. Filtering on
#     isCrossRepository==false is what makes the XREF section readable.

set -euo pipefail

OWNER="${1:?usage: issue-linkage.sh OWNER REPO ISSUE_NUMBER}"
REPO="${2:?usage: issue-linkage.sh OWNER REPO ISSUE_NUMBER}"
NUM="${3:?usage: issue-linkage.sh OWNER REPO ISSUE_NUMBER}"

HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
JQA=(--arg lre "$CLOSING_JQ_LRE" --arg u1 "$(closing_jq_u1 "$OWNER/$REPO")" --arg u2 "$(closing_jq_u2 "$OWNER/$REPO")" --argjson num "$NUM")

if [ "$(repo_mode "$OWNER/$REPO")" = mirror ]; then
  # Mirror mode (Claude Code on the web, repository not attached): the issue's state,
  # assignees, labels and comment count from issues.ecosyste.ms; [CLOSING PR] / [XREF] from
  # PR TITLES on the mirror (bodies are not mirrored); then git-claims.sh for branches,
  # closing keywords in PR commits and the shipped trace. What this cannot see - closing
  # keywords in PR bodies, the Development sidebar, the thread - is on the issue page: the
  # audit is not complete until the two URLs printed at the end were read with WebFetch.
  . "$HERE/mirror.sh"
  mode_note mirror "issue-linkage: mirror + git; the sidebar and the thread come from the page"
  R="$OWNER/$REPO"
  if I=$(eco_issue "$R" "$NUM") && [ -n "$I" ]; then
    printf '%s' "$I" | jq -r '
      "ISSUE  #\(.number)  \((.state//"?")|ascii_upcase)\(if .state_reason then "/\(.state_reason|ascii_upcase)" else "" end)  \(.title//"")",
      "       updated \((.updated_at//"?")[:10])   created \((.created_at//"?")[:10])   comments \(.comments_count//0)   labels \(((.labels//[])|join(",")) | if . == "" then "-" else . end)   (mirror, may lag)",
      (if ((.assignees//[])|length) > 0 then "[ASSIGNEE]    \((.assignees//[])|join(", "))  <- likely claimed" else empty end)'
  else
    echo "ISSUE  #$NUM  not on issues.ecosyste.ms (mirror lag or unknown repo): read https://github.com/$R/issues/$NUM with WebFetch"
  fi
  ECO_MAX_PAGES=4
  PRS=$(eco_issues "$R" 'pull_request=true&sort=updated_at&order=desc')
  closing=$(printf '%s' "$PRS" | jq -r "${JQA[@]}" "$CLOSING_JQ_DEF"'
    .[] | select(.pull_request == true) | . as $pr | select((($pr.title // "") | closing) | index($num))
    | "[CLOSING PR]  #\($pr.number) \(if $pr.merged_at then "MERGED" elif $pr.state == "open" then "OPEN" else "CLOSED" end) (title) — \($pr.title // "")"' || true)
  if [ -n "$closing" ]; then printf '%s\n' "$closing"; else echo "[CLOSING PR]  none in PR titles (bodies and sidebar links: read the page)"; fi
  printf '%s' "$PRS" | jq -r --arg n "$NUM" '
    .[] | select(.pull_request == true) | select((.title // "") | test("(^|[^0-9])#" + $n + "([^0-9]|$)"))
    | "[XREF]        mentions PR #\(.number) \(if .merged_at then "MERGED" elif .state == "open" then "OPEN" else "CLOSED" end) — \((.title // "")[:62])"' || true
  echo "# git-claims.sh $R -i $NUM (branches, closing keywords in PR commits, the shipped trace):"
  "$HERE/git-claims.sh" "$OWNER" "$REPO" -i "$NUM" || true
  echo "# READ WITH WebFetch before naming this issue:"
  echo "#   https://github.com/$R/issues/$NUM        body, every comment, labels, assignees, the Development sidebar (linked PRs / branches)"
  echo "#   https://github.com/$R/issues?q=is%3Aissue+is%3Aopen+linked%3Apr   the repo's sidebar-linked issues; #$NUM listed there = claimed"
  exit 0
fi

if [ "$(gh_mode)" = rest ]; then
  # REST mode (Claude Code on the web). Same report from repository-scoped calls:
  #   [CLOSING PR]  same-repo PRs that cross-reference the issue in its timeline AND whose
  #                 title/body carries a closing keyword for it (each PR is fetched once)
  #   [BRANCH]      branches named <issue>-<slug>, the shape `gh issue develop` creates
  #   [XREF]        every same-repo PR or issue in the timeline's cross-referenced events
  #   [DUPLICATE]   a marked_as_duplicate event (REST carries no canonical number)
  gh_mode_note
  R="$OWNER/$REPO"
  I=$(gh api "repos/$R/issues/$NUM")
  printf '%s' "$I" | jq -r '
    "ISSUE  #\(.number)  \(.state|ascii_upcase)\(if .state_reason then "/\(.state_reason|ascii_upcase)" else "" end)  \(.title)",
    "       updated \(.updated_at[:10])   created \(.created_at[:10])",
    (if (.assignees|length) > 0 then "[ASSIGNEE]    \([.assignees[].login]|join(", "))  <- likely claimed" else empty end)'
  TL=$(gh api "repos/$R/issues/$NUM/timeline?per_page=100" --paginate | jq -s 'add // []')
  closing=0
  for pnum in $(printf '%s' "$TL" | jq -r --arg r "$R" '[.[] | select(.event=="cross-referenced") | .source.issue | select(.repository.full_name==$r and .pull_request != null) | .number] | unique | .[]'); do
    PR=$(gh api "repos/$R/pulls/$pnum" 2>/dev/null) || continue
    if printf '%s' "$PR" | jq -r '(.title // "") + "\n" + (.body // "")' | closing_refs "$R" | grep -qx "$NUM"; then
      printf '%s' "$PR" | jq -r --arg r "$R" '"[CLOSING PR]  #\(.number) \(if .merged_at then "MERGED" elif .state=="open" then "OPEN" else "CLOSED" end)\(if .draft then "/DRAFT" else "" end) (\($r)) — \(.title)"'
      closing=1
    fi
  done
  [ "$closing" = 1 ] || echo "[CLOSING PR]  none"
  gh api "repos/$R/branches?per_page=100" --paginate --jq '.[].name' 2>/dev/null | grep -E "^$NUM-" \
    | sed "s#^#[BRANCH]      $R:#; s#\$#  <- work started, no PR yet (branch named for this issue)#" || true
  printf '%s' "$TL" | jq -r '[.[] | select(.event=="marked_as_duplicate")] | if length > 0 then "[DUPLICATE]   marked as a duplicate - read the thread for the canonical issue" else empty end'
  printf '%s' "$TL" | jq -r --arg r "$R" '
    [.[] | select(.event=="cross-referenced") | .source.issue | select(.repository.full_name==$r)
     | {pr: (.pull_request != null), n: .number, s: (if .pull_request.merged_at then "MERGED" else (.state|ascii_upcase) end), d: (.draft // false), t: (.title // "")}]
    | unique | .[]
    | "[XREF]        mentions \(if .pr then "PR" else "is" end) #\(.n) \(.s)\(if .d then "/DRAFT" else "" end) — \(.t[:62])"'
  exit 0
fi

gh api graphql -F owner="$OWNER" -F repo="$REPO" -F num="$NUM" -f query='
query($owner:String!,$repo:String!,$num:Int!){
  repository(owner:$owner,name:$repo){
    issue(number:$num){
      number title state stateReason createdAt updatedAt
      assignees(first:10){ nodes{ login } }
      closedByPullRequestsReferences(first:20, includeClosedPrs:true, userLinkedOnly:false){
        nodes{ number title state isDraft url repository{ nameWithOwner } }
      }
      linkedBranches(first:10){ nodes{ ref{ name repository{ nameWithOwner } } } }
      timelineItems(first:100, itemTypes:[CROSS_REFERENCED_EVENT,MARKED_AS_DUPLICATE_EVENT]){
        nodes{
          __typename
          ... on CrossReferencedEvent{
            willCloseTarget isCrossRepository
            source{
              __typename
              ... on PullRequest{ number title state isDraft bodyText }
              ... on Issue{ number title state }
            }
          }
          ... on MarkedAsDuplicateEvent{
            canonical{ ... on Issue{ number } ... on PullRequest{ number } }
          }
        }
      }
    }
  }
}' | jq -r "${JQA[@]}" "$CLOSING_JQ_DEF"'
.data.repository.issue as $i |
[$i.closedByPullRequestsReferences.nodes[].number] as $linked |
"ISSUE  #\($i.number)  \($i.state)\(if $i.stateReason != "" and $i.stateReason != null then "/\($i.stateReason)" else "" end)  \($i.title)",
"       updated \($i.updatedAt[:10])   created \($i.createdAt[:10])",
(if ($i.assignees.nodes|length) > 0
 then "[ASSIGNEE]    \([$i.assignees.nodes[].login]|join(", "))  <- likely claimed"
 else empty end),
(if ($i.closedByPullRequestsReferences.nodes|length) > 0
 then ($i.closedByPullRequestsReferences.nodes[]
       | "[CLOSING PR]  #\(.number) \(.state)\(if .isDraft then "/DRAFT" else "" end) (\(.repository.nameWithOwner)) — \(.title)")
 else "[CLOSING PR]  none" end),
([$i.timelineItems.nodes[]
  | select(.__typename=="CrossReferencedEvent" and .isCrossRepository==false and .source.__typename=="PullRequest")
  | select((((.source.title // "") + "\n" + (.source.bodyText // "")) | closing | index($num)) != null)
  | .source.number as $pn | select(($linked | index($pn)) == null)
  | "[CLOSING PR]  #\(.source.number) \(.source.state)\(if .source.isDraft then "/DRAFT" else "" end) (list) — \(.source.title)  <- named in a closing list in the PR text; GitHub linked only the first item"]
 | unique | .[]),
(if ($i.linkedBranches.nodes|length) > 0
 then ($i.linkedBranches.nodes[] | "[BRANCH]      \(.ref.repository.nameWithOwner):\(.ref.name)  <- work started, no PR yet")
 else empty end),
([$i.timelineItems.nodes[]
  | select(.__typename=="MarkedAsDuplicateEvent") | .canonical.number
  | "[DUPLICATE]   canonical is #\(.)"] | unique | .[]),
([$i.timelineItems.nodes[]
  | select(.__typename=="CrossReferencedEvent" and .isCrossRepository==false)
  | select(.source.number != null)
  | {kind:.source.__typename, n:.source.number, s:.source.state,
     d:(.source.isDraft // false), w:.willCloseTarget, t:.source.title}]
 | unique | .[]
 | "[XREF]        \(if .w then "CLOSES " else "mentions" end) \(if .kind=="PullRequest" then "PR" else "is" end) #\(.n) \(.s)\(if .d then "/DRAFT" else "" end) — \(.t[:62])")
'
