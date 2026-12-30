#!/usr/bin/env bash
#
# check-disallowed.sh — screen repos against the skill's disallowed-repo list.
#
# issue-finder must never pick an issue from a disallowed repo. Run this FIRST
# on every input repo (before the hard gates or any claim map), and again on the
# winner's and both backups' repos before reporting.
#
# Usage:
#   ./check-disallowed.sh [--offline] REPO [REPO ...]
#     REPO     owner/repo or any GitHub URL (https://github.com/o/r, .git, trailing /)
#     --offline  skip the gh lookup; check only the literal name
#
# Online (default) it also resolves, via gh, the repo's CANONICAL name (renames
# and transfers redirect, so an old name can dodge a literal match) and its FORK
# PARENT (a fork of a disallowed repo is the same codebase). Any of the three
# matching the list disallows the repo. Matching is case-insensitive.
#
# Output, one line per input:
#   DISALLOWED  owner/repo  (matched owner/x via canonical|parent|literal)
#   ok          owner/repo
#
# Exit: 0 all allowed · 1 at least one disallowed · 2 usage error / list missing
set -uo pipefail

LIST="$(cd "$(dirname "$(readlink -f "$0" 2>/dev/null || echo "$0")")/.." && pwd)/disallowed-repos.txt"
[[ -r "$LIST" ]] || { echo "check-disallowed: list not found at $LIST" >&2; exit 2; }

offline=0
if [[ "${1:-}" == "--offline" ]]; then offline=1; shift; fi
[[ $# -ge 1 ]] || { sed -n '9,12p' "$0" >&2; exit 2; }

norm() {
  local r
  r=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  r=${r#http://}; r=${r#https://}; r=${r#www.}; r=${r#github.com/}
  r=${r%/}; r=${r%.git}
  printf '%s' "$r" | awk -F/ 'NF>=2{print $1"/"$2}'
}

listed() { grep -v '^#' "$LIST" | grep -qxF -- "$1"; }

rc=0
for arg in "$@"; do
  repo=$(norm "$arg")
  if [[ -z "$repo" ]]; then echo "check-disallowed: cannot parse '$arg'" >&2; rc=2; continue; fi

  hit=""
  listed "$repo" && hit="$repo via literal"

  if [[ -z "$hit" && $offline -eq 0 ]]; then
    # REST, not `gh repo view` (GraphQL): the same call works locally and through the
    # Claude Code web proxy, which allows only repository-scoped REST paths.
    meta=$(gh api "repos/$repo" \
             -q '[.full_name, (if .parent then .parent.full_name else "" end), ""] | @tsv' 2>/dev/null)
    if [[ -z "$meta" ]]; then
      # not attached (Claude Code on the web) or no gh: repos.ecosyste.ms knows the canonical
      # name, the fork source and the previous names of any public repository
      meta=$(curl -sSL --max-time 60 "https://repos.ecosyste.ms/api/v1/hosts/GitHub/repositories/$repo" 2>/dev/null \
               | jq -r 'select(.full_name != null) | [.full_name, (.source_name // ""), ((.previous_names // []) | join(" "))] | @tsv' 2>/dev/null || true)
    fi
    if [[ -z "$meta" ]]; then
      echo "check-disallowed: gh and mirror lookups failed for $repo — literal check only" >&2
    else
      canon=$(printf '%s' "$meta" | cut -f1 | tr '[:upper:]' '[:lower:]')
      parent=$(printf '%s' "$meta" | cut -f2 | tr '[:upper:]' '[:lower:]')
      prev=$(printf '%s' "$meta" | cut -f3 | tr '[:upper:]' '[:lower:]')
      if [[ -n "$canon" ]] && listed "$canon"; then hit="$canon via canonical"
      elif [[ -n "$parent" ]] && listed "$parent"; then hit="$parent via parent"
      else
        for p in $prev; do if listed "$p"; then hit="$p via previous name"; break; fi; done
      fi
    fi
  fi

  if [[ -n "$hit" ]]; then
    printf 'DISALLOWED  %s  (matched %s)\n' "$repo" "$hit"
    [[ $rc -eq 0 ]] && rc=1
  else
    printf 'ok          %s\n' "$repo"
  fi
done
exit $rc
