#!/usr/bin/env bash
#
# gh-mode.sh — sourced by the availability scripts (never run directly).
#
# Decides once per hour whether this session can reach GitHub's GraphQL and search
# endpoints (a local, authenticated gh) or only repository-scoped REST paths.
# Claude Code on the web routes GitHub through a proxy that allows
# `repos/{owner}/{repo}/...` for repositories attached to the session (add_repo)
# and nothing else: no `search/`, no `graphql`. Every script that sources this file
# carries a REST branch for that case; the local GraphQL branch is untouched.
#
#   ISSUE_FINDER_GH_MODE=graphql|rest|mirror   override the probe (tests, or a proxy that lies);
#                                        mirror forces the no-API branches everywhere
#
# Three modes, decided per repository by repo_mode (gh_mode is the session-wide half):
#   graphql  a local, authenticated gh: every script runs its GraphQL / search branch
#   rest     the web proxy, repository ATTACHED to the session: repository-scoped REST
#   mirror   the web proxy, repository NOT attached (gh api repos/O/R answers 403): the
#            scripts read the ecosyste.ms mirrors, raw.githubusercontent.com, Sourcegraph,
#            GH Archive and anonymous git instead (scripts/mirror.sh). On Claude Code on
#            the web this is the normal case: add_repo can attach only repositories the
#            user can push to, which no hunted repository is.
#
gh_mode() {
  case "${ISSUE_FINDER_GH_MODE:-}" in graphql|rest) printf '%s\n' "$ISSUE_FINDER_GH_MODE"; return ;; mirror) echo rest; return ;; esac
  local f="${TMPDIR:-/tmp}/issue-finder-gh-mode" now mtime login
  if [ -s "$f" ]; then
    # GNU form first: GNU `stat -f` means --file-system and prints "File: ..." text, not the mtime
    now=$(date +%s); mtime=$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null || echo 0)
    case $mtime in ''|*[!0-9]*) mtime=0 ;; esac
    if [ $((now - mtime)) -lt 3600 ]; then cat "$f"; return; fi
  fi
  # exit 0 AND a login: the web proxy can answer 200 with a {"message": ...} body
  if command -v gh >/dev/null 2>&1 \
     && login=$(gh api graphql -f query='{viewer{login}}' --jq '.data.viewer.login // empty' 2>/dev/null) && [ -n "$login" ]; then
    echo graphql > "$f"
  else
    echo rest > "$f"
  fi
  cat "$f"
}

# repo_mode OWNER/REPO -> graphql | rest | mirror  (cached per repository for the session)
repo_mode() {
  case "${ISSUE_FINDER_GH_MODE:-}" in mirror) echo mirror; return ;; esac
  if [ "$(gh_mode)" = graphql ]; then echo graphql; return; fi
  local f="${TMPDIR:-/tmp}/issue-finder-attached-$(printf '%s' "$1" | tr '/A-Z' '_a-z')"
  if [ -s "$f" ]; then cat "$f"; return; fi
  # exit 0 AND a bare name: on a 403 the proxy's {"message": ...} body reaches STDOUT even with --jq
  local name=""
  if command -v gh >/dev/null 2>&1 && name=$(gh api "repos/$1" --jq '.full_name // empty' 2>/dev/null) \
     && [ -n "$name" ] && [ "${name#\{}" = "$name" ]; then
    echo rest > "$f"
  else
    echo mirror > "$f"
  fi
  cat "$f"
}

# Print a one-line notice on stderr when running in REST mode.
gh_mode_note() {
  [ "$(gh_mode)" = rest ] || return 0
  echo "# gh mode: rest - search and GraphQL unreachable; repository-scoped REST only (on Claude Code on the web every repo must be attached with add_repo first)" >&2
}

# mode_note MODE [what this script rebuilt] — one stderr line naming the branch taken.
mode_note() {
  case "$1" in
    rest) echo "# mode: rest - repository attached; repository-scoped REST${2:+ ($2)}" >&2 ;;
    mirror) echo "# mode: mirror - repository not attached, no GitHub API for it; ecosyste.ms mirrors, raw.githubusercontent.com, Sourcegraph, GH Archive and anonymous git instead${2:+ ($2)}. Bodies, the thread and the Development sidebar: read the github.com page with WebFetch" >&2 ;;
  esac
}

# closing_refs OWNER/REPO  (text on stdin) -> issue numbers the text closes, one per line.
# The closing keywords GitHub parses for its "Linked pull requests" sidebar, PLUS the list
# forms GitHub itself does not link: in "Fixes #12, #13 and #14" GitHub links only #12, so
# every number that follows a closing keyword through commas / "and" / "&" is taken here.
# The repository's own URL and owner/repo# forms are folded to # first; case-insensitive.
closing_refs() {
  local esc; esc=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[.]/\\./g')
  tr -d '\r' | tr '[:upper:]' '[:lower:]' \
    | sed -E "s#https?://github\.com/$esc/issues/#\##g; s#$esc\##\##g" \
    | grep -oE "(close[sd]?|fix(e[sd])?|resolve[sd]?)[[:space:]]*:?[[:space:]]*#[0-9]+([[:space:]]*(,|and|&)?[[:space:]]*#[0-9]+)*" \
    | grep -oE '#[0-9]+' | tr -d '#' | sort -un
}

# The jq equivalent. A caller passes the three --arg values and prepends the def:
#   jq -r --arg lre "$CLOSING_JQ_LRE" --arg u1 "$(closing_jq_u1 O/R)" --arg u2 "$(closing_jq_u2 O/R)" \
#      "$CLOSING_JQ_DEF"' ... (TEXT | closing) ...'      # -> sorted unique issue numbers (numbers)
CLOSING_JQ_LRE='(close[sd]?|fix(e[sd])?|resolve[sd]?)[[:space:]]*:?[[:space:]]*#[0-9]+([[:space:]]*(,|and|&)?[[:space:]]*#[0-9]+)*'
CLOSING_JQ_DEF='def closing: ascii_downcase | gsub($u1; "#") | gsub($u2; "#") | [match($lre; "g").string | scan("#([0-9]+)") | .[0] | tonumber] | unique;'
closing_jq_u1() { printf 'https?://github\\.com/%s/issues/' "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[.]/\\./g')"; }
closing_jq_u2() { printf '%s#' "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[.]/\\./g')"; }
