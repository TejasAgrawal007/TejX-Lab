#!/usr/bin/env bash
#
# git-claims.sh — availability evidence through git alone: no GitHub API, no token.
#
# For Claude Code on the web when a repository is not attached with add_repo (every
# `gh api` call answers 403) and for any session without an authenticated gh:
# anonymous git reads of a public repository always work. One blobless clone
# (all history and trees, no file contents: 4-8 MB for a 1,000-PR repository) plus
# every PR head, cached under ~/.cache/issue-finder/claims, then:
#
#   ISSUE #N section (one per -i):
#     [BRANCH]      a branch whose name carries the issue number, e.g. 954-asyncapi-bundle
#                   (the shape `gh issue develop` creates)                       ~ issue-linkage
#     [CLOSING PR]  a PR whose own commits say closes/fixes/resolves #N            ~ claim-map / linkage
#     [SHIPPED]     a default-branch commit that closes #N: the work landed
#                   (a squash-merged PR shows here as "... (#M)")                 ~ Phase 2
#     [MENTIONED]   a default-branch commit that names #N without a closing keyword
#   TERM section (-t, any state):
#     [TERM]        a PR whose commit subjects match the term - every PR head - or whose
#                   commit bodies do (marked "(body)", newest -n heads only)     ~ pr-overlap
#     [BRANCH]      a branch whose name matches the term
#     [COMMIT]      a default-branch commit matching the term, over the WHOLE history (a hit older
#                   than the newest 500 is marked "(history)"): a commit titled with the feature is
#                   PRIOR ART and a kill, whatever its age - a historical implementation cost a
#                   rejection the platform's own duplicate scan could not see (2026-11-01)
#   PATH section (-p):
#     [PATH]        an UNMERGED PR touching the path (files listed)               ~ pr-overlap -p
#     [COMMIT]      the last 20 default-branch commits under the path
#
# PR state as git can see it:
#     MERGED     the head is an ancestor of the default branch, or the default branch
#                carries "Merge pull request #N" or a squash subject ending in "(#N)"
#     MERGED?    rebase-merged, probably: every subject of the PR's own commits reappears
#                on the default branch (a rewritten commit leaves no other trace)
#     UNMERGED   open OR closed-without-merge: git cannot tell them apart. The skill
#                disqualifies on a PR of any state or age that implements the core, so
#                treat UNMERGED as a claim and confirm on https://github.com/O/R/pull/N
#     ?          older than the -n window: subject matched, state not computed
#
# Not in git at all: PR titles and descriptions (closing keywords typed in the PR
# body, hand-drawn sidebar links), assignees, labels, comments. Read those pages with
# the WebFetch tool - it reaches github.com even when the sandbox's own curl gets 403.
#
# Usage:
#   git-claims.sh OWNER REPO [-i ISSUE]... [-t term]... [-p path/]... [-n MAX_PRS]
#   GIT_CLAIMS_CACHE  clone cache (default: $ISSUE_FINDER_STATE or ~/.cache/issue-finder, under claims/)
#   -n MAX_PRS        newest PR heads that get the deep pass - commit bodies, merge state,
#                     files (default 1500, ~10s per 400); every head gets subject matching
#   Needs only git (2.20+). Everything goes to stdout, so it can be pasted as evidence.

set -euo pipefail

USAGE='usage: git-claims.sh OWNER REPO [-i ISSUE]... [-t term]... [-p path/]... [-n MAX_PRS]'
OWNER="${1:?$USAGE}"
REPO="${2:?$USAGE}"
shift 2
ISSUES=(); TERMS=(); PATHS=(); MAX=1500
while [ $# -gt 0 ]; do
  case "$1" in
    -i) ISSUES+=("$2"); shift 2 ;;
    -t) TERMS+=("$2"); shift 2 ;;
    -p) PATHS+=("${2%/}"); shift 2 ;;   # a directory or a file; matched as "p/..." or exactly "p"
    -n) MAX="$2"; shift 2 ;;
    *) echo "git-claims.sh: unknown argument: $1" >&2; echo "$USAGE" >&2; exit 2 ;;
  esac
done

HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
. "$HERE/gh-mode.sh"   # for closing_refs only; gh itself is never called here

R="$OWNER/$REPO"
CACHE="${GIT_CLAIMS_CACHE:-${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}/claims}"
D="$CACHE/${OWNER}__${REPO}"
mkdir -p "$CACHE"

# ---- clone or refresh (blobless: history and trees only; a file's contents are fetched on demand)
if [ -d "$D/.git" ]; then
  git -C "$D" fetch -q --filter=blob:none --prune origin \
    '+refs/heads/*:refs/remotes/origin/*' '+refs/pull/*/head:refs/remotes/pr/*' 2>/dev/null \
    || { echo "git-claims.sh: fetch of $R failed; recloning" >&2; rm -rf "$D"; }
fi
if [ ! -d "$D/.git" ]; then
  rm -rf "$D"
  git clone -q --filter=blob:none --no-checkout "https://github.com/$R" "$D"
  git -C "$D" fetch -q --filter=blob:none origin '+refs/pull/*/head:refs/remotes/pr/*'
fi
git -C "$D" remote set-head origin -a >/dev/null 2>&1 || true
DEF=$(git -C "$D" symbolic-ref -q --short refs/remotes/origin/HEAD || echo origin/HEAD)

g() { git -C "$D" "$@"; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/git-claims.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

# ---- repository facts
g for-each-ref --format='%(refname:short)' refs/remotes/origin | sed 's|^origin/||' | grep -vx HEAD > "$TMP/branches" || true
# every PR head: number, head date, head subject - one call, newest first
g for-each-ref --format='%(refname:short)%09%(committerdate:short)%09%(subject)' refs/remotes/pr \
  | sed 's|^pr/||' | sort -t "$(printf '\t')" -k1,1nr > "$TMP/pr-all" || true
NBR=$(wc -l < "$TMP/branches" | tr -d ' ')
NPR=$(wc -l < "$TMP/pr-all" | tr -d ' ')
MAXPR=$(head -1 "$TMP/pr-all" 2>/dev/null | cut -f1)
LAST=$(g log -1 --format=%ci "$DEF" | cut -c1-10)
g log --format='%h%x09%ci%x09%s' "$DEF" | awk -F'\t' '{printf "%s %s %s\n", $1, substr($2,1,10), $3}' > "$TMP/default-log"   # hash date subject
cut -d' ' -f3- "$TMP/default-log" > "$TMP/default-subjects"
LIC=none
for f in LICENSE LICENSE.md LICENSE.txt COPYING LICENSE-MIT; do
  if t=$(g show "$DEF:$f" 2>/dev/null | head -c 1200); then
    case "$t" in
      *"Permission is hereby granted, free of charge"*|*"MIT License"*) LIC=MIT ;;
      *"Apache License"*"2.0"*) LIC=Apache-2.0 ;;
      *"Boost Software License"*) LIC=BSL-1.0 ;;
      *"Redistribution and use in source and binary forms"*) case "$t" in *"Neither the name"*) LIC=BSD-3-Clause ;; *) LIC=BSD-2-Clause ;; esac ;;
      *"Mozilla Public License"*) LIC=MPL-2.0 ;;
      *"GNU AFFERO"*) LIC=AGPL ;; *"GNU LESSER"*|*"GNU LIBRARY"*) LIC=LGPL ;; *"GNU GENERAL PUBLIC"*) LIC=GPL ;;
      *"ISC License"*) LIC=ISC ;;
      *) LIC="unrecognised:$f" ;;
    esac
    break
  fi
done
DEEP=$(( NPR < MAX ? NPR : MAX ))
echo "# git-claims $R  default=${DEF#origin/}  last-commit=$LAST  license=$LIC  branches=$NBR  pr-heads=$NPR (newest #${MAXPR:-0}; deep pass on the newest $DEEP)"
echo "# state: MERGED = ancestor of ${DEF#origin/} or a 'Merge pull request #N' / '(#N)' commit there; MERGED? = every commit subject reappears there (rebase-merge); UNMERGED = open or closed-unmerged, git cannot tell: confirm on https://github.com/$R/pull/N"

# ---- deep pass over the newest MAX heads: state, commit messages, and (with -p) files
: > "$TMP/pr-index"   # number  state  date  subject
head -n "$MAX" "$TMP/pr-all" | while IFS=$'\t' read -r m date subj; do
  [ -n "$m" ] || continue
  st=UNMERGED
  if g merge-base --is-ancestor "pr/$m" "$DEF" 2>/dev/null; then st=MERGED
  elif grep -qE "^[0-9a-f]+ [0-9-]+ (Merge pull request #$m |.*\(#$m\)$)" "$TMP/default-log"; then st=MERGED
  else
    g log --format=%s -n 50 "$DEF..pr/$m" 2>/dev/null > "$TMP/subj-$m" || : > "$TMP/subj-$m"
    if [ -s "$TMP/subj-$m" ]; then
      n=$(wc -l < "$TMP/subj-$m" | tr -d ' '); k=$(grep -cFxf "$TMP/default-subjects" "$TMP/subj-$m" || true)
      if [ "$k" = "$n" ] && { [ "$n" -ge 2 ] || [ "$(head -1 "$TMP/subj-$m" | wc -c | tr -d ' ')" -ge 20 ]; }; then st='MERGED?'; fi
    fi
  fi
  msg=$(g log --format='%s%n%b' -n 50 "$DEF..pr/$m" 2>/dev/null || true)
  [ -n "$msg" ] || msg=$(g log -1 --format='%s%n%b' "pr/$m" 2>/dev/null || true)
  printf '%s\n' "$msg" > "$TMP/msg-$m"
  printf '%s\t%s\t%s\t%s\n' "$m" "$st" "$date" "$subj" >> "$TMP/pr-index"
  if [ ${#PATHS[@]} -gt 0 ] && [ "$st" = UNMERGED ]; then
    base=$(g merge-base "$DEF" "pr/$m" 2>/dev/null || true)
    { [ -n "$base" ] && g diff --name-only "$base" "pr/$m" 2>/dev/null; } > "$TMP/files-$m" || : > "$TMP/files-$m"
  fi
done

pr_line() {  # NUMBER -> "#N STATE date — subject" (state ? beyond the deep pass)
  awk -F'\t' -v n="$1" '$1==n {printf "#%s %s %s — %s\n", $1, $2, $3, $4; found=1} END {exit !found}' "$TMP/pr-index" \
    || awk -F'\t' -v n="$1" '$1==n {printf "#%s ? %s — %s\n", $1, $2, $3}' "$TMP/pr-all"
}

# ---- per-issue claims
for n in "${ISSUES[@]+"${ISSUES[@]}"}"; do
  echo
  echo "ISSUE  #$n  https://github.com/$R/issues/$n   (labels, assignee, comments, sidebar links: read the page)"
  found=0
  while read -r b; do
    [ -n "$b" ] || continue
    if printf '%s' "$b" | grep -qE "(^|[^0-9])$n([^0-9]|$)"; then echo "[BRANCH]      $b"; found=1; fi
  done < "$TMP/branches"
  while IFS=$'\t' read -r m st date subj; do
    if closing_refs "$R" < "$TMP/msg-$m" | grep -qx "$n"; then echo "[CLOSING PR]  $(pr_line "$m")"; found=1; fi
  done < "$TMP/pr-index"
  # the work landed on the default branch (a squash-merged PR carries its number as "(#M)")
  while read -r line; do
    [ -n "$line" ] || continue
    if printf '%s\n' "${line#* * }" | closing_refs "$R" | grep -qx "$n"; then echo "[SHIPPED]     $line"; found=1
    else echo "[MENTIONED]   $line"; found=1; fi
  done < <(grep -E "(^|[^0-9])#$n([^0-9]|$)" "$TMP/default-log" | head -20)
  [ "$found" = 1 ] || echo "[CLOSING PR]  none in $NPR PR heads / $NBR branches / default-branch history (PR descriptions and sidebar links are not in git: read the page)"
done

# ---- term overlap (any state): subjects of every PR head, bodies of the deep pass, branch names, recent default-branch commits
if [ ${#TERMS[@]} -gt 0 ]; then
  echo
  echo "TERMS  $(printf "'%s' " "${TERMS[@]}") over the commit subjects of all $NPR PR heads (bodies: newest $DEEP), branch names, and every default-branch commit ($(wc -l < "$TMP/default-log" | tr -d ' '); a hit past the newest 500 reads '(history)' - prior art of any age is a kill)"
  hits=0
  while IFS=$'\t' read -r m date subj; do
    [ -n "$m" ] || continue
    matched=""
    for t in "${TERMS[@]}"; do
      if printf '%s' "$subj" | grep -qiE -- "$t"; then matched="$matched${matched:+,}$t"
      elif [ -f "$TMP/msg-$m" ] && grep -qiE -- "$t" "$TMP/msg-$m"; then matched="$matched${matched:+,}$t(body)"; fi
    done
    if [ -n "$matched" ]; then echo "[TERM]        $(pr_line "$m")   term:$matched"; hits=$((hits+1)); fi
  done < "$TMP/pr-all"
  while read -r b; do
    for t in "${TERMS[@]}"; do
      if printf '%s' "$b" | grep -qiE -- "$t"; then echo "[BRANCH]      $b   term:$t"; hits=$((hits+1)); break; fi
    done
  done < "$TMP/branches"
  ci=0
  while read -r line; do
    ci=$((ci+1)); hist=""; [ "$ci" -gt 500 ] && hist=" (history)"
    for t in "${TERMS[@]}"; do
      if printf '%s' "${line#* * }" | grep -qiE -- "$t"; then echo "[COMMIT]      $line   term:$t$hist"; hits=$((hits+1)); break; fi
    done
  done < "$TMP/default-log"
  [ "$hits" -gt 0 ] || echo "[TERM]        none"
fi

# ---- path overlap: unmerged PRs of the deep pass touching the landing zone, then recent default-branch commits there
if [ ${#PATHS[@]} -gt 0 ]; then
  echo
  echo "PATHS  $(printf "'%s' " "${PATHS[@]}") unmerged PRs (newest $DEEP heads) touching them, then the last 20 default-branch commits under each"
  hits=0
  while IFS=$'\t' read -r m st date subj; do
    [ "$st" = UNMERGED ] && [ -s "$TMP/files-$m" ] || continue
    touched=""
    for p in "${PATHS[@]}"; do
      k=$(grep -c -E -- "^$(printf '%s' "$p" | sed 's/[][\.*^$+?(){}|]/\\&/g')(/|$)" "$TMP/files-$m" || true)
      [ "$k" -gt 0 ] && touched="$touched${touched:+,}$p($k)"
    done
    if [ -n "$touched" ]; then echo "[PATH]        $(pr_line "$m")   files=$(wc -l < "$TMP/files-$m" | tr -d ' ') touches:$touched"; hits=$((hits+1)); fi
  done < "$TMP/pr-index"
  for p in "${PATHS[@]}"; do
    g log -n 20 --format="[COMMIT]      %h %cs %s   path:$p" "$DEF" -- "$p" 2>/dev/null || true
  done
  [ "$hits" -gt 0 ] || echo "[PATH]        no unmerged PR touches these paths"
fi
