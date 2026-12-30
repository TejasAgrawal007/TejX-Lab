#!/usr/bin/env bash
#
# pr-overlap.sh — find PRs, branches and commits that overlap a feature WITHOUT
# being linked to its issue.
#
# claim-map.sh and issue-linkage.sh only see PRs that carry a closing reference
# ("fixes #N"). Both platform rejections on record were PRs with an EMPTY
# closingIssuesReferences list, so neither script could see them:
#
#   jspm/jspm   PR 2648  OPEN, ready, idle 7 months   -> "fails the duplicate hard gate"
#   RLinf/RLinf PR 311   DRAFT, idle 7 months         -> "already implements ... huge overlap"
#
# The jspm reviewer also cited a commit ("jspm checkout workflow") as further
# overlap, so commits and branch names are swept too. This sweep complements the
# linkage scripts; it does not replace them.
#
# Usage:
#   pr-overlap.sh OWNER REPO [-p path-prefix]... [-t term]... [-c closed-pages]
#     -p  landing-zone path prefix, repeatable      e.g. -p pkg/scheduler/ -p internal/cache/
#     -t  feature term, case-insensitive regex, repeatable   e.g. -t rlbench -t 'download ?all'
#     -c  pages (100 each) of most-recently-updated CLOSED PRs to scan (default 2)
#
# Output, TSV:  kind  ref  draft|ready  updated  linked_issues  hit  title
#   kind = OPEN | CLOSED-UNMERGED | BRANCH | COMMIT
#   linked_issues "-" means the PR is unlinked, i.e. invisible to the other scripts.
#
# Give 3+ terms: the feature noun, a synonym, and the most likely new symbol name.
# Verdict rules live in SKILL.md (availability gate, Phase 1b). Needs gh and jq.

set -euo pipefail
[ $# -ge 2 ] || { sed -n '3,28p' "$0"; exit 2; }
OWNER=$1; REPO=$2; shift 2
PATHS=(); TERMS=(); CPAGES=2
while getopts "p:t:c:" o; do
  case $o in p) PATHS+=("$OPTARG");; t) TERMS+=("$OPTARG");; c) CPAGES=$OPTARG;; *) exit 2;; esac
done
[ $(( ${#PATHS[@]} + ${#TERMS[@]} )) -gt 0 ] || { echo "give at least one -p or -t" >&2; exit 2; }

to_json() { if [ $# -eq 0 ]; then echo '[]'; else printf '%s\n' "$@" | jq -R . | jq -cs .; fi; }
PJSON=$(to_json ${PATHS[@]+"${PATHS[@]}"})
TJSON=$(to_json ${TERMS[@]+"${TERMS[@]}"})

FILTER='
  .data.repository.pullRequests.nodes[]
  | select(.merged | not)
  | . as $pr
  | ( [ $pr.files.nodes[]?.path as $f | $paths[] | select(. as $pre | $f | startswith($pre)) ]
      | unique | map("path:" + .) ) as $ph
  | ( ($pr.title + " " + (($pr.bodyText // "")[0:4000])) as $hay
      | [ $terms[] | select(. as $re | $hay | test($re; "i")) ] | map("term:" + .) ) as $th
  | select((($ph | length) + ($th | length)) > 0)
  | [ (if $pr.state == "OPEN" then "OPEN" else "CLOSED-UNMERGED" end),
      "#\($pr.number)",
      (if $pr.isDraft then "draft" else "ready" end),
      $pr.updatedAt[0:10],
      (([$pr.closingIssuesReferences.nodes[].number] + ((($pr.title // "") + "\n" + ($pr.bodyText // "")) | closing)) | unique | map(tostring) | join(",") | if . == "" then "-" else . end),
      (($ph + $th) | join(" ")),
      $pr.title ] | @tsv'

query() { # $1 = OPEN|CLOSED
  cat <<EOF
query(\$owner:String!,\$repo:String!,\$endCursor:String){
  repository(owner:\$owner,name:\$repo){
    pullRequests(states:$1,first:50,after:\$endCursor,orderBy:{field:UPDATED_AT,direction:DESC}){
      pageInfo{hasNextPage endCursor}
      nodes{number title state merged isDraft updatedAt bodyText
        closingIssuesReferences(first:5){nodes{number}}
        files(first:100){nodes{path}}}}}}
EOF
}

HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
# linked_issues = GitHub's own link plus closing keywords and closing lists in the PR text
JQA=(--arg lre "$CLOSING_JQ_LRE" --arg u1 "$(closing_jq_u1 "$OWNER/$REPO")" --arg u2 "$(closing_jq_u2 "$OWNER/$REPO")")
FILTER="$CLOSING_JQ_DEF$FILTER"

if [ "$(repo_mode "$OWNER/$REPO")" = mirror ]; then
  # Mirror mode (Claude Code on the web, repository not attached): PR titles, states and
  # dates from issues.ecosyste.ms (no bodies, no file lists), then git-claims.sh for what
  # git holds - every PR head's commit subjects and bodies by term, files by path, branch
  # names, default-branch commits. The TSV first, then git-claims' own sections. Read every
  # hit's page with WebFetch before judging it.
  . "$HERE/mirror.sh"
  mode_note mirror "pr-overlap: PR titles from the mirror, then git-claims.sh over PR heads, branches and commits"
  R="$OWNER/$REPO"; ECO_MAX_PAGES=4
  if [ ${#TERMS[@]} -gt 0 ]; then
    eco_issues "$R" 'pull_request=true&sort=updated_at&order=desc' | jq -r "${JQA[@]}" --argjson terms "$TJSON" "$CLOSING_JQ_DEF"'
      .[] | select(.pull_request == true) | select(.merged_at == null) | . as $pr
      | ([ $terms[] | select(. as $re | ($pr.title // "") | test($re; "i")) ] | map("term:" + .)) as $th
      | select(($th | length) > 0)
      | [ (if $pr.state == "open" then "OPEN" else "CLOSED-UNMERGED" end), "#\($pr.number)", "?", (($pr.updated_at // "")[0:10]),
          ((($pr.title // "") | closing) | map(tostring) | join(",") | if . == "" then "-" else . end),
          ($th | join(" ")), ($pr.title // "") ] | @tsv' | sort -u || true
  fi
  echo "# git-claims.sh $R (PR heads, branches, default-branch commits; MERGED/UNMERGED as git sees it):"
  args=(); for t in ${TERMS[@]+"${TERMS[@]}"}; do args+=(-t "$t"); done; for p in ${PATHS[@]+"${PATHS[@]}"}; do args+=(-p "$p"); done
  exec "$HERE/git-claims.sh" "$OWNER" "$REPO" "${args[@]}"
fi

if [ "$(gh_mode)" = rest ]; then
  # REST mode (Claude Code on the web). The same FILTER runs over nodes rebuilt from
  # repository-scoped calls: every open PR (files fetched for the first OVERLAP_OPEN_MAX,
  # default 200), the CPAGES x 100 most recently updated closed PRs (unmerged only; files
  # for the first OVERLAP_CLOSED_FILES_MAX, default 60), branch names, and commit messages
  # over the last three pages of the default branch plus each landing path. The two search
  # steps (older closed PRs by term, commits by term) have no REST equivalent.
  gh_mode_note
  R="$OWNER/$REPO"
  NODES=$(mktemp); OMAX="${OVERLAP_OPEN_MAX:-200}"; CMAX="${OVERLAP_CLOSED_FILES_MAX:-60}"
  emit_nodes() { # $1 = pulls JSON array, $2 = how many of them get their file list fetched
    local list="$1" max="$2" i=0 num files
    for num in $(printf '%s' "$list" | jq -r '.[] | select(.merged_at == null) | .number'); do
      files='[]'
      if [ "$i" -lt "$max" ]; then
        files=$(gh api "repos/$R/pulls/$num/files?per_page=100" --paginate --jq '[.[].filename]' 2>/dev/null | jq -cs 'add // []'); i=$((i + 1))
      fi
      printf '%s' "$list" | jq -c "${JQA[@]}" --argjson n "$num" --argjson files "$files" "$CLOSING_JQ_DEF"'
        .[] | select(.number == $n)
        | {number, title, state: (if .state == "open" then "OPEN" else "CLOSED" end), merged: (.merged_at != null),
           isDraft: (.draft // false), updatedAt: .updated_at, bodyText: (.body // ""),
           closingIssuesReferences: {nodes: ((((.title // "") + "\n" + (.body // "")) | closing) | map({number: .}))},
           files: {nodes: ($files | map({path: .}))}}' >> "$NODES"
    done
  }
  OPEN=$(gh api "repos/$R/pulls?state=open&per_page=100" --paginate | jq -s 'add // []')
  emit_nodes "$OPEN" "$OMAX"
  for p in $(seq 1 "$CPAGES"); do
    CL=$(gh api "repos/$R/pulls?state=closed&sort=updated&direction=desc&per_page=100&page=$p") || break
    [ "$(printf '%s' "$CL" | jq 'length')" -gt 0 ] || break
    emit_nodes "$CL" "$CMAX"; CMAX=0
  done
  {
    jq -s '{data:{repository:{pullRequests:{nodes:.}}}}' "$NODES" | jq -r "${JQA[@]}" --argjson paths "$PJSON" --argjson terms "$TJSON" "$FILTER"
    if [ ${#TERMS[@]} -gt 0 ]; then
      TRE=$(IFS='|'; echo "${TERMS[*]}")
      gh api "repos/$R/branches?per_page=100" --paginate --jq '.[].name' 2>/dev/null \
        | grep -iE -- "$TRE" | awk -F'\t' '{print "BRANCH\t" $1 "\t-\t-\t-\tterm\t-"}' || true
      { for p in 1 2 3; do gh api "repos/$R/commits?per_page=100&page=$p" 2>/dev/null; done
        for pth in ${PATHS[@]+"${PATHS[@]}"}; do gh api "repos/$R/commits?path=$pth&per_page=100" 2>/dev/null; done; } \
        | jq -r '.[]? | [.sha[0:9], .commit.author.date[0:10], (.commit.message | split("\n")[0])] | @tsv' \
        | awk -F'\t' -v re="$TRE" 'tolower($3) ~ tolower(re) {print "COMMIT\t" $1 "\t-\t" $2 "\t-\tterm\t" $3}' | sort -u || true
    fi
  } | sort -u
  rm -f "$NODES"
  exit 0
fi

# 1. Every OPEN PR, draft or ready, any age — full pagination.
gh api graphql --paginate -f owner="$OWNER" -f repo="$REPO" -f query="$(query OPEN)" \
  | jq -r "${JQA[@]}" --argjson paths "$PJSON" --argjson terms "$TJSON" "$FILTER"

# 2. Most recently updated CLOSED PRs, unmerged only — manual cursor loop so it stops.
CUR=""
for _ in $(seq 1 $(( CPAGES * 2 ))); do   # 50 per request
  if [ -z "$CUR" ]; then
    PAGE=$(gh api graphql -f owner="$OWNER" -f repo="$REPO" -f query="$(query CLOSED)")
  else
    PAGE=$(gh api graphql -f owner="$OWNER" -f repo="$REPO" -f endCursor="$CUR" -f query="$(query CLOSED)")
  fi
  printf '%s' "$PAGE" | jq -r "${JQA[@]}" --argjson paths "$PJSON" --argjson terms "$TJSON" "$FILTER"
  [ "$(printf '%s' "$PAGE" | jq -r '.data.repository.pullRequests.pageInfo.hasNextPage')" = "true" ] || break
  CUR=$(printf '%s' "$PAGE" | jq -r '.data.repository.pullRequests.pageInfo.endCursor')
done

# 3. Older closed-unmerged PRs by term (Search API: 30 req/min, one call per term).
for t in ${TERMS[@]+"${TERMS[@]}"}; do
  plain=$(printf '%s' "$t" | tr -cd '[:alnum:] _-')
  [ -n "$plain" ] || continue
  gh api -X GET search/issues -f q="repo:$OWNER/$REPO is:pr is:unmerged state:closed $plain" -f per_page=20 \
    --jq '.items[] | ["CLOSED-UNMERGED", "#\(.number)", (if .draft then "draft" else "ready" end), .updated_at[0:10], "?", "search:'"$plain"'", .title] | @tsv' 2>/dev/null || true
done

# 4. Branch names matching a term — work with no PR at all.
if [ ${#TERMS[@]} -gt 0 ]; then
  RE=$(IFS='|'; echo "${TERMS[*]}")
  gh api "repos/$OWNER/$REPO/branches" --paginate --jq '.[].name' 2>/dev/null \
    | grep -iE -- "$RE" | awk -F'\t' '{print "BRANCH\t" $1 "\t-\t-\t-\tterm\t-"}' || true
  # 5. Commits whose message matches a term (default branch; shipped under another name?).
  for t in "${TERMS[@]}"; do
    plain=$(printf '%s' "$t" | tr -cd '[:alnum:] _-')
    [ -n "$plain" ] || continue
    gh api -X GET search/commits -f q="repo:$OWNER/$REPO $plain" -f per_page=10 \
      --jq '.items[] | ["COMMIT", .sha[0:9], "-", .commit.author.date[0:10], "-", "search:'"$plain"'", (.commit.message | split("\n")[0])] | @tsv' 2>/dev/null || true
  done
fi | sort -u
