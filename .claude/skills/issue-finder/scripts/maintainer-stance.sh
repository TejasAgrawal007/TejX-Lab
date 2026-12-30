#!/usr/bin/env bash
#
# maintainer-stance.sh - has a maintainer already declined this issue?
#
# Two of the four reasoned platform rejections on record (as of 2026-11-01) were issues the
# repository's own maintainers had already turned down in the thread: one closed
# NOT_PLANNED, one answered "this should be a plugin". The platform's duplicate scan cannot see
# either; the issue page can. This script reads the issue's state, labels, body and every comment
# and prints the lines where a committer declines, redirects or closes the ask.
#
# Usage:
#   maintainer-stance.sh OWNER REPO ISSUE [-a]
#     -a   also print declining sentences by non-committers (default: committers only - the
#          repository's top 12 contributors plus the owner, as gap-comments.sh defines them)
#
# Output:
#   ISSUE     #N  STATE[/REASON]  labels: a,b
#   [LABEL]   <a declining label: wontfix, won't fix, not planned, invalid, out of scope ...>
#   [STANCE]  MAINT|user  login  date  | the declining sentence (200 chars)
#   STANCE: DECLINED(<reason>) | DUPLICATE(#M) | CLEAR (<n> maintainer comments read) | UNKNOWN(mirror)
#
# The last line is the verdict lead-check.sh reads. DECLINED and DUPLICATE are kills for the
# pipeline (a maintainer who will not take the work is the reviewer's "upstream does not want
# this"); CLEAR means nothing was found, not that the maintainers want it. Exit 0 always; the
# verdict is in the text. Needs gh (authenticated) and jq; in mirror mode (Claude Code on the web,
# repository not attached) comment bodies are not readable and the verdict is UNKNOWN with the page
# to read.
set -u
owner="${1:-}"; repo="${2:-}"; num="${3:-}"
[ -n "$owner" ] && [ -n "$repo" ] && [ -n "$num" ] || { sed -n '3,27p' "$0" >&2; exit 2; }
shift 3; anyone=0
while [ $# -gt 0 ]; do case "$1" in -a) anyone=1 ;; esac; shift; done

DECLINE_RE="won'?t (fix|accept|merge|support|implement|take|add|do|be (implemented|accepted|added|merged|supported|fixed))|wontfix|wont-fix|not (going to|planning to|planned|something we|a (goal|priority|direction)|in (the )?scope|interested in|worth)|out of scope|outside (the|our|of) scope|(should|could|would|belongs?|lives?|go|goes) (be |live |belong |go )?(in|as) (a |an |its own |a separate |an external |a third.party )?(plugin|extension|addon|add-on|userscript|package|library|wrapper|separate (tool|project|repo))|as a plugin|closing (this|in favou?r)|close (this )?(as )?(not planned|wontfix|invalid|stale)|by design|working as intended|intended behaviou?r|we (don'?t|do not|won'?t) (want|plan|intend|need)|no plans? (to|for)|not a (bug|goal|priority)|against (the|our) (design|philosophy|goals|direction)|decided (not|against)|(have|has|was|is) (been )?(rejected|declined)|i'?m going to (close|decline)|unlikely to (be )?(accept|merge|implement)"
DUP_RE="duplicate of #[0-9]+|dup(e)? of #[0-9]+|duplicates #[0-9]+|same as #[0-9]+|closing as (a )?duplicate"
LABEL_RE="^(wontfix|won'?t[ -]?fix|not[ -]?planned|invalid|out[ -]of[ -]scope|declined|rejected|status: ?(declined|wontfix|rejected)|resolution: ?(wontfix|invalid|declined)|won'?t do|no-?go)$"

HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
if [ "$(repo_mode "$owner/$repo")" = mirror ]; then
  echo "ISSUE     #$num  (mirror: state and comments not readable here)"
  echo "STANCE: UNKNOWN(mirror) - read https://github.com/$owner/$repo/issues/$num with WebFetch for a maintainer's decline (wontfix, not planned, 'should be a plugin', 'out of scope') before the clone"
  exit 0
fi

issue=$(gh api "repos/$owner/$repo/issues/$num" 2>/dev/null) || { echo "STANCE: UNKNOWN(api) - repos/$owner/$repo/issues/$num did not answer"; exit 0; }
state=$(printf '%s' "$issue" | jq -r '(.state // "?") | ascii_upcase'); reason=$(printf '%s' "$issue" | jq -r '.state_reason // empty | ascii_upcase')
labels=$(printf '%s' "$issue" | jq -r '[.labels[]?.name] | join(",")')
echo "ISSUE     #$num  $state${reason:+/$reason}  labels: ${labels:--}"
verdict=""
printf '%s\n' "$issue" | jq -r '.labels[]?.name' | while IFS= read -r l; do
  printf '%s' "$l" | grep -qiE "$LABEL_RE" && echo "[LABEL]   $l"
done
badlabel=$(printf '%s\n' "$issue" | jq -r '.labels[]?.name' | grep -iE "$LABEL_RE" | head -1)
[ -n "$badlabel" ] && verdict="DECLINED(label $badlabel)"
case "$state${reason:+/$reason}" in CLOSED/NOT_PLANNED) [ -n "$verdict" ] || verdict="DECLINED(closed not planned)" ;; esac

# committers, cached a week per repository (one API call)
cache="${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}/stance"; mkdir -p "$cache" 2>/dev/null
mf="$cache/$(printf '%s_%s' "$owner" "$repo" | tr '/A-Z' '_a-z').maint"
if [ ! -s "$mf" ] || [ -n "$(find "$mf" -mtime +7 2>/dev/null)" ]; then
  gh api "repos/$owner/$repo/contributors?per_page=12" --jq '.[].login' 2>/dev/null > "$mf.tmp" && mv "$mf.tmp" "$mf" || rm -f "$mf.tmp"
fi
maint="$(tr '\n' ' ' < "$mf" 2>/dev/null) $owner"
is_maint() { case " $maint " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

# the body counts as the author's own line, then every comment
{
  printf '%s' "$issue" | jq -r '"\(.user.login)\t\(.created_at[:10])\t\(.body // "" | gsub("\r";" ") | gsub("\n";" "))"'
  gh api "repos/$owner/$repo/issues/$num/comments?per_page=100" --paginate \
    --jq '.[] | "\(.user.login)\t\(.created_at[:10])\t\(.body // "" | gsub("\r";" ") | gsub("\n";" "))"' 2>/dev/null
} > "$mf.$num.rows"
nmaint=0; first=""
while IFS=$'\t' read -r who date body; do
  [ -n "$who" ] || continue
  tag=user; is_maint "$who" && { tag=MAINT; nmaint=$((nmaint+1)); }
  [ -n "$body" ] || continue
  sent=$(printf '%s' "$body" | grep -o -i -E "[^.!?]{0,120}($DECLINE_RE)[^.!?]{0,120}" | head -1)
  dup=$(printf '%s' "$body" | grep -o -i -E "($DUP_RE)" | head -1)
  if [ -n "$sent" ] || [ -n "$dup" ]; then
    if [ "$anyone" = 1 ] || [ "$tag" = MAINT ]; then
      printf '[STANCE]  %-5s %-20s %s  | %s\n' "$tag" "$who" "$date" "$(printf '%s' "${sent:-$dup}" | sed 's/^ *//' | cut -c1-200)"
    fi
    if [ "$tag" = MAINT ] && [ -z "$first" ]; then
      if [ -n "$dup" ] && [ -z "$sent" ]; then first="DUPLICATE($(printf '%s' "$dup" | grep -o -E '#[0-9]+' | head -1))"
      else first="DECLINED(maint $who $date: \"$(printf '%s' "$sent" | sed 's/^ *//' | cut -c1-90)\")"; fi
    fi
  fi
done < "$mf.$num.rows"
rm -f "$mf.$num.rows"
[ -n "$verdict" ] || verdict="$first"
[ -n "$verdict" ] || verdict="CLEAR ($nmaint maintainer comment(s) read; committers: $(echo $maint | wc -w | tr -d ' '))"
echo "STANCE: $verdict"
