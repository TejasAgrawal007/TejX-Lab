#!/usr/bin/env bash
#
# dup-check.sh - check one issue (or a spec-gap repository) against the dedup lists before it is scored.
#
# Usage:
#   dup-check.sh <owner/repo#N | issue URL | owner/repo> [--title "issue title"]
#     owner/repo#N   the issue key; https://github.com/o/r/issues/N and .../pull/N are accepted too
#     owner/repo     a spec-gap seed (no issue): only the repository and the concepts are checked
#     --title T      the issue title (or the contract's goal line); compared with every concept: line
#
# Lists read (every line shape of sourced.txt: owner/repo#N, owner/repo, concept: ...):
#   <skill>/sourced.txt  <skill>/platform-sourced.txt  $ISSUE_FINDER_STATE/burned.txt
#   (ISSUE_FINDER_STATE defaults to ~/.cache/issue-finder; a missing burned.txt is skipped)
#
# Verdicts, every section printed, the strongest one decides the exit code:
#   DUP      the issue key is listed, or the repository is listed bare (a refused repository): never propose
#   SIMILAR  a concept: line shares at least half of the title's words (Jaccard of the lowercase words
#            of 3+ letters, stop words removed, >= 0.5): judge it - the dense core must differ
#   REPO     the lists record problems in this repository: note their titles; the dense core must sit
#            in another subsystem
#   CLEAR    nothing listed. The lists are a snapshot plus your own file, not the platform's verdict:
#            the platform's own duplicate check is run later, on the page, in the author skill.
#
# Exit: 0 CLEAR or REPO . 1 DUP . 2 SIMILAR (and no DUP) . 3 usage error
# Needs only bash and awk.
set -uo pipefail

usage() { sed -n '5,9p' "$0" >&2; exit 3; }

key="" title=""
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '3,26p' "$0"; exit 0 ;;
    --title) [ $# -ge 2 ] || usage; title="$2"; shift 2 ;;
    --title=*) title="${1#--title=}"; shift ;;
    -*) echo "dup-check: unknown option $1" >&2; usage ;;
    *) [ -z "$key" ] || usage; key="$1"; shift ;;
  esac
done
[ -n "$key" ] || usage

# normalise: lowercase, strip the URL, keep owner/repo and the number
k=$(printf '%s' "$key" | tr '[:upper:]' '[:lower:]')
k=${k#http://}; k=${k#https://}; k=${k#www.}; k=${k#github.com/}; k=${k%/}; k=${k%.git}
k=$(printf '%s' "$k" | awk -F/ '
  NF >= 4 && ($3 == "issues" || $3 == "pull" || $3 == "pulls") && $4 ~ /^[0-9]+/ { n = $4; sub(/[^0-9].*/, "", n); print $1 "/" $2 "#" n; exit }
  NF >= 2 { print $1 "/" $2; exit }')
repo=${k%%#*}
case "$repo" in */*) ;; *) echo "dup-check: cannot read owner/repo from '$key'" >&2; exit 3 ;; esac
num=""; case "$k" in *#*) num=${k#*#} ;; esac
case "$num" in ""|*[!0-9]*) num="" ;; esac

HERE="$(cd "$(dirname "$0")/.." && pwd)"
STATE="${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}"
files=()
for f in "$HERE/sourced.txt" "$HERE/platform-sourced.txt" "$STATE/burned.txt"; do
  if [ -r "$f" ]; then files+=("$f"); else echo "# not there yet, skipped: $f" >&2; fi
done
[ "${#files[@]}" -gt 0 ] || { echo "dup-check: no list found next to $0" >&2; exit 3; }

if [ -n "$num" ]; then what="$repo#$num"; else what="$repo (no issue number: repository and concepts only)"; fi
echo "# dup-check $what${title:+ | title: $title}"
[ -n "$title" ] || echo "# no --title given: concept: lines are matched only by repository, not by words"

awk -v repo="$repo" -v num="$num" -v title="$title" '
  function words(s, set,    n, i, a, w, c) {
    s = tolower(s); gsub(/\[[^]]*\]/, " ", s); gsub(/[^a-z]+/, " ", s)
    n = split(s, a, " "); c = 0
    for (i = 1; i <= n; i++) { w = a[i]; if (length(w) >= 3 && !(w in STOP) && !(w in set)) { set[w] = 1; c++ } }
    return c
  }
  BEGIN {
    split("the and for with from that this these those into onto when then than its are was were not but all any can " \
          "has have had per via use used using add adds added support supports supported allow allows make makes " \
          "fix fixes implement handle option options feature should would could does doesn don isn wasn after before " \
          "while which what where who how why being been your our you they them their there here out over under " \
          "also only more most each every one two new way like just still yet get set let via without within about " \
          "instead other some such same", sw, " ")
    for (i in sw) STOP[sw[i]] = 1
    nt = (title != "") ? words(title, T) : 0
    worst = 0; key = (num != "") ? repo "#" num : ""
  }
  FNR == 1 { name = FILENAME; sub(/.*\//, "", name) }
  /^[[:space:]]*(#|$)/ { next }
  {
    line = $0; first = tolower($1)
    if (first == "concept:") {
      lr = tolower(line)
      if (index(lr, ": " repo "]")) { rep[++nr] = name ": " line }
      if (nt > 0) {
        delete C; nc = words(substr(line, 9), C); inter = 0
        if (nc > 0) {
          for (w in T) if (w in C) inter++
          j = inter / (nt + nc - inter)
          if (j >= 0.5) { sim[++ns] = sprintf("%s: %s   (jaccard %.2f)", name, line, j) }
        }
      }
      next
    }
    split(first, kk, "#")
    if (key != "" && first == key)            { dup[++nd] = name ": " line; next }
    if (first == repo && kk[2] == "")         { dup[++nd] = name ": " line "   (repository listed bare: refused)"; next }
    if (kk[1] == repo)                        { rep[++nr] = name ": " line }
  }
  END {
    for (i = 1; i <= nd; i++) print "DUP      " dup[i]
    for (i = 1; i <= ns; i++) print "SIMILAR  " sim[i]
    for (i = 1; i <= nr; i++) print "REPO     " rep[i]
    if (nd)      { print "VERDICT: DUP - never propose"; exit 1 }
    if (ns)      { print "VERDICT: SIMILAR - judge it: the dense core must differ, and the Dedup: line says why"; exit 2 }
    if (nr)      { print "VERDICT: REPO - " nr " line(s) on record in " repo ": the dense core must sit in another subsystem"; exit 0 }
    print "VERDICT: CLEAR - nothing listed (the lists are not the platform: its own duplicate check runs in the author skill)"
    exit 0
  }
' "${files[@]}"
