#!/usr/bin/env bash
#
# lead-check.sh — qualify the issues of a draw BEFORE any hunt agent is spawned. A hunt
# agent costs minutes per repo (clone, backlog read, claim map, prototype); a lead that is
# already claimed should die here, in seconds, instead of there.
#
# For every issue it runs the same availability checks the skill's Phase 0/1 run,
# concurrently: issue-linkage.sh (GitHub's own linked PRs, closing lists in PR text, linked
# branches, assignees, cross-references), claim-map.sh in `open` mode once per repo
# (every OPEN PR's closing references) and, since 2026-11-01, maintainer-stance.sh (a
# declining label, a NOT_PLANNED close, a committer's "won't fix" / "out of scope" /
# "should be a plugin" in the thread: two of the four reasoned platform rejections on record
# were issues the maintainers had already turned down). It never decides density or scope; it
# only says whether the issue is still free to take and still wanted upstream.
#
# Usage:
#   lead-check.sh [-j N] [-v] < idraw.tsv            rows of issue-draw.sh (REPO ... ISSUE ... URL)
#   lead-check.sh [-j N] [-v] owner/repo#N [...]     or issue URLs
#   -j N   checks at a time (default 6, env ISSUE_FINDER_JOBS)
#   -v     also print the full issue-linkage.sh report of every CLAIMED issue on stderr
#
# Output, TSV, FREE rows first:
#   VERDICT  owner/repo#N  DETAIL  XREFS  URL
#   FREE                 no closing PR of any state, no linked branch, no assignee, not in the
#                        open claim map; XREFS counts same-repo mentions to read in Phase 1
#   CLAIMED(<reason>)    closing-pr #N STATE | branch | assignee login | claim-map pr #N
#   DECLINED(<reason>)   a maintainer turned the ask down: label wontfix / not planned, a NOT_PLANNED
#                        close, a committer's declining sentence, or a duplicate-of pointer (the
#                        other thread is the lead, if any); a kill like CLAIMED
#   FAILED               the linkage query did not answer (rate limit, renamed repo, private)
# Then one '# funnel' line. FREE is a lead, not a pick: the hunt agent still runs Phase 1b
# (pr-overlap.sh), Phase 2 (the clone) and Phase 3 (every comment) on it.
set -uo pipefail
HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
JOBS="${ISSUE_FINDER_JOBS:-6}"; VERB=0
items=()
while [ $# -gt 0 ]; do
  case "$1" in
    -j) JOBS=$2; shift 2 ;; -v) VERB=1; shift ;;
    *) items+=("$1"); shift ;;
  esac
done
case "$JOBS" in ''|*[!0-9]*|0) JOBS=6 ;; esac
TMP=$(mktemp -d "${TMPDIR:-/tmp}/lead-check.XXXXXX"); trap 'rm -rf "$TMP"' EXIT
: > "$TMP/list"   # owner/repo<TAB>N<TAB>url
add() { # owner/repo N url
  printf '%s\t%s\t%s\n' "$1" "$2" "${3:-https://github.com/$1/issues/$2}" >> "$TMP/list"
}
for it in ${items[@]+"${items[@]}"}; do
  case "$it" in
    *github.com/*/issues/*) r=${it#*github.com/}; n=${r##*/issues/}; n=${n%%[^0-9]*}; r=${r%%/issues/*}; add "$r" "$n" "$it" ;;
    */*#*) add "${it%%#*}" "${it##*#}" ;;
    *) echo "lead-check: cannot parse '$it' (want owner/repo#N or an issue URL)" >&2 ;;
  esac
done
if [ ${#items[@]} -eq 0 ] && [ ! -t 0 ]; then
  while IFS=$'\t' read -r repo _stars _lang _lic num _cm _age _words _labels _title url _rest; do
    case "$repo" in ''|\#*|REPO) continue ;; esac
    case "$num" in ''|*[!0-9]*) continue ;; esac
    add "$repo" "$num" "$url"
  done
fi
[ -s "$TMP/list" ] || { sed -n '3,25p' "$0" >&2; exit 2; }

# 1. claim maps, one per repo, open PRs only (~1-2 s each), concurrently
cut -f1 "$TMP/list" | sort -u > "$TMP/repos"
claim_one() { local r=$1; "$HERE/claim-map.sh" "${r%%/*}" "${r##*/}" open > "$TMP/claims.$(printf '%s' "$r" | tr '/' '_')" 2>/dev/null || true; }
export -f claim_one 2>/dev/null; export HERE TMP
xargs -P "$JOBS" -I{} bash -c 'claim_one "$@"' _ {} < "$TMP/repos"

# 2. linkage audit per issue, concurrently
link_one() { local r=$1 n=$2; "$HERE/issue-linkage.sh" "${r%%/*}" "${r##*/}" "$n" > "$TMP/link.$(printf '%s' "$r" | tr '/' '_').$n" 2>"$TMP/linkerr.$(printf '%s' "$r" | tr '/' '_').$n" || echo FAILED >> "$TMP/link.$(printf '%s' "$r" | tr '/' '_').$n"; }
export -f link_one 2>/dev/null
cut -f1,2 "$TMP/list" | xargs -P "$JOBS" -n 2 bash -c 'link_one "$@"' _

# 2b. maintainer stance per issue, concurrently (one issue read + one comments page each; the
#     committer list is cached a week per repository). Mirror mode answers UNKNOWN and the hunt
#     agent reads the page.
stance_one() { local r=$1 n=$2; "$HERE/maintainer-stance.sh" "${r%%/*}" "${r##*/}" "$n" > "$TMP/stance.$(printf '%s' "$r" | tr '/' '_').$n" 2>/dev/null || true; }
export -f stance_one 2>/dev/null
cut -f1,2 "$TMP/list" | xargs -P "$JOBS" -n 2 bash -c 'stance_one "$@"' _

# 3. verdicts
n_free=0; n_claimed=0; n_failed=0; n_declined=0
while IFS=$'\t' read -r r n url; do
  k=$(printf '%s' "$r" | tr '/' '_'); f="$TMP/link.$k.$n"; cm="$TMP/claims.$k"
  if [ ! -s "$f" ] || grep -q '^FAILED' "$f" || ! grep -q '^ISSUE ' "$f"; then
    printf 'FAILED\t%s#%s\t%s\t-\t%s\n' "$r" "$n" "$(head -c 100 "$TMP/linkerr.$k.$n" 2>/dev/null | tr '\n' ' ')" "$url"; n_failed=$((n_failed+1)); continue
  fi
  reason=""
  state=$(sed -n 's/^ISSUE  #[0-9]*  \([A-Z/_]*\).*/\1/p' "$f" | head -1)
  case "$state" in OPEN*) ;; *) reason="issue $state" ;; esac
  pr=$(grep -E '^\[CLOSING PR\]  #' "$f" | head -1 | sed -E 's/^\[CLOSING PR\]  (#[0-9]+) ([A-Z/]+).*/closing-pr \1 \2/')
  [ -z "$reason" ] && [ -n "$pr" ] && reason="$pr"
  [ -z "$reason" ] && grep -q '^\[BRANCH\]' "$f" && reason="branch $(grep '^\[BRANCH\]' "$f" | head -1 | awk '{print $2}')"
  [ -z "$reason" ] && grep -q '^\[ASSIGNEE\]' "$f" && reason="assignee $(grep '^\[ASSIGNEE\]' "$f" | head -1 | awk '{print $2}')"
  if [ -z "$reason" ] && [ -s "$cm" ]; then
    hit=$(awk -F'\t' -v n="$n" '$1 == n {print $2 " " $3; exit}' "$cm")
    [ -n "$hit" ] && reason="claim-map pr #$hit"
  fi
  xrefs=$(grep -c '^\[XREF\]' "$f")
  if [ -z "$reason" ]; then
    st=$(sed -n 's/^STANCE: //p' "$TMP/stance.$k.$n" 2>/dev/null | head -1)
    case "$st" in
      DECLINED*|DUPLICATE*) printf 'DECLINED(%s)\t%s#%s\t%s\t%s\t%s\n' "$(printf '%s' "$st" | cut -c1-110)" "$r" "$n" "$(sed -n 's/^ISSUE  #[0-9]*  [A-Z/_]*  //p' "$f" | head -1 | cut -c1-70)" "$xrefs" "$url"; n_declined=$((n_declined+1))
        [ "$VERB" = 1 ] && { echo "--- $r#$n" >&2; cat "$TMP/stance.$k.$n" >&2; }; continue ;;
    esac
  fi
  if [ -n "$reason" ]; then
    printf 'CLAIMED(%s)\t%s#%s\t%s\t%s\t%s\n' "$reason" "$r" "$n" "$(sed -n 's/^ISSUE  #[0-9]*  [A-Z/_]*  //p' "$f" | head -1 | cut -c1-70)" "$xrefs" "$url"; n_claimed=$((n_claimed+1))
    [ "$VERB" = 1 ] && { echo "--- $r#$n" >&2; cat "$f" >&2; }
  else
    printf 'FREE\t%s#%s\t%s\t%s\t%s\n' "$r" "$n" "$(sed -n 's/^ISSUE  #[0-9]*  [A-Z/_]*  //p' "$f" | head -1 | cut -c1-70)" "$xrefs" "$url"; n_free=$((n_free+1))
  fi
done < "$TMP/list" | sort -t "$(printf '\t')" -k1,1r -s
echo "# funnel: $(wc -l < "$TMP/list" | tr -d ' ') issues in $(wc -l < "$TMP/repos" | tr -d ' ') repos; FREE rows above are leads for hunt agents, CLAIMED and DECLINED rows go to burned.txt, FAILED rows are re-run by hand; a FREE lead still gets the prior-art read in Phase 2 (git-claims.sh -t over the whole history, pr-overlap.sh -t)"
