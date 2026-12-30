#!/usr/bin/env bash
#
# gap-comments.sh - the maintainer-admitted gap: open issues whose thread says the
# mechanism does not exist yet.
#
# The strongest seeds on record were not the issues the draw ranks first; they were quiet
# tracker threads where a maintainer wrote "the simple solution is to rebuild the xref
# from the file data, but it is not implemented yet" (pdf-rs #101, 2026-10-18) - a
# mechanism named by its owner, with sibling symptom issues around it. GitHub's search
# cannot see comment text, so this script reads the threads: every open issue of a
# repository (newest-updated first, up to -n), every comment, and prints the lines
# where a committer admits a gap or invites the work.
#
# Usage:
#   gap-comments.sh OWNER REPO [-n 80] [-a]
#     -n   how many open issues to read (default 80; one API call per issue)
#     -a   print matches by anyone (default: committers only - the repository's top 12
#          contributors plus the owner, which is what "maintainer direction" means here)
#
# Output, one line per hit, tab-separated:
#   NUMBER  DATE  AUTHOR(MAINT|user)  COMMENTS  TITLE  |  the matching sentence
# then a funnel line. A hit is a lead for Phase 1b-3 and the clone probe, never a pick.
# Needs gh (authenticated) and jq. REST only, so it runs on the web for an attached repo; for any
# other repo on the web it lists the threads to read from the mirror (bodies are not mirrored).

set -u
owner="${1:-}"; repo="${2:-}"; shift 2 2>/dev/null || { echo "usage: gap-comments.sh OWNER REPO [-n N] [-a]" >&2; exit 2; }
n=80; anyone=0
while [ $# -gt 0 ]; do case "$1" in -n) n="$2"; shift 2 ;; -a) anyone=1; shift ;; *) shift ;; esac; done

GAP_RE='not (yet )?(implemented|supported|handled|done|there|available)|isn.t implemented|is(n.t| not) (currently )?supported|no(t)? support(ed)? (for|yet)|would (need|require|be nice|be great|welcome|accept)|needs? (a|to be) (fallback|implement|rewrit|rework|redesign)|the (simple|proper|right|correct) (solution|fix|approach|way)|happy to (accept|review|merge)|PRs? (are )?welcome|open to (a )?(PR|pull request|contribution)|not planned|on the (todo|to-do|roadmap)|some ?day|eventually'

HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"
if [ "$(repo_mode "$owner/$repo")" = mirror ]; then
  # Claude Code on the web, repository not attached: comment bodies are not mirrored. List the
  # open threads from issues.ecosyste.ms instead (newest updated first, -n of them), title hits
  # on the gap regex first, each with the page to read: the WebFetch tool returns every comment.
  . "$HERE/mirror.sh"
  mode_note mirror "gap-comments: comment bodies are not mirrored; listing the open threads to read with WebFetch (title hits first)"
  ECO_MAX_PAGES=2
  eco_issues "$owner/$repo" 'state=open&pull_request=false&sort=updated_at&order=desc' \
    | jq -r --arg re "$GAP_RE" --argjson n "$n" --arg r "$owner/$repo" '
        [.[] | select(.pull_request != true and .state == "open")] | unique_by(.number) | sort_by(.updated_at // "") | reverse | .[0:$n]
        | map(. + {hit: ((.title // "") | test($re; "i"))})
        | sort_by([(if .hit then 0 else 1 end), -(.comments_count // 0)]) | .[]
        | [ .number, ((.updated_at // "")[0:10]), ((.user // "?") + "(?)"), "c\(.comments_count // 0)", ((.title // "") | gsub("[\\t\\n\\r]+"; " ") | .[0:70]),
            (if .hit then "| title: " + ((.title // "") | [match($re; "i").string][0]) else "| thread not mirrored" end),
            "https://github.com/\($r)/issues/\(.number)" ] | @tsv'
  echo "# funnel: up to $n open threads of $owner/$repo listed from the mirror (bodies are not mirrored; MAINT/user is unknown there): read each page with WebFetch for a committer's own admission; title hits come first" >&2
  exit 0
fi
maint=$(gh api "repos/$owner/$repo/contributors?per_page=12" --jq '.[].login' 2>/dev/null | tr '\n' ' ')
maint="$maint $owner"
is_maint() { case " $maint " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

issues=$(gh api "repos/$owner/$repo/issues?state=open&sort=updated&direction=desc&per_page=100" --paginate \
  --jq '.[] | select(.pull_request == null) | "\(.number)\t\(.comments)\t\(.title)"' 2>/dev/null | head -n "$n")
[ -n "$issues" ] || { echo "gap-comments.sh: no open issues read (not attached, or no API)" >&2; exit 1; }
read_n=$(printf '%s\n' "$issues" | sed '/^$/d' | wc -l | tr -d ' ')
while IFS=$'\t' read -r num comments title; do
  [ -n "$num" ] || continue
  # the body counts as the author's own line; comments as theirs
  gh api "repos/$owner/$repo/issues/$num/comments?per_page=100" --paginate \
    --jq '.[] | "\(.user.login)\t\(.created_at[:10])\t\(.body | gsub("\r";" ") | gsub("\n";" "))"' 2>/dev/null \
  | while IFS=$'\t' read -r who date body; do
      [ -n "$body" ] || continue
      sent=$(printf '%s' "$body" | grep -o -i -E "[^.!?]{0,120}($GAP_RE)[^.!?]{0,120}" | head -1)
      [ -n "$sent" ] || continue
      tag=user; is_maint "$who" && tag=MAINT
      if [ "$anyone" = 1 ] || [ "$tag" = MAINT ]; then
        printf '%s\t%s\t%s(%s)\tc%s\t%s\t| %s\n' "$num" "$date" "$who" "$tag" "$comments" "${title:0:70}" "$(printf '%s' "$sent" | sed 's/^ *//' | cut -c1-200)"
      fi
    done
done <<< "$issues" | sort -t$'\t' -k1,1n -k2,2
echo "# funnel: read $read_n open issues of $owner/$repo; committers: $(echo $maint | wc -w | tr -d ' ') ($(echo $maint | cut -c1-80)); -a prints every author" >&2
