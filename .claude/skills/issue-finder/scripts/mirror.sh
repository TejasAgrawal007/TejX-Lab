#!/usr/bin/env bash
#
# mirror.sh — sourced by the issue-finder scripts (never run directly).
#
# GitHub data WITHOUT the GitHub API, for Claude Code on the web. The sandbox proxy
# answers 403 to search, GraphQL, api.github.com and github.com for every repository
# that is not attached to the session, and add_repo cannot attach a repository the
# user has no push access to — which is every repository this skill hunts. These
# channels are open from the sandbox and need no token:
#
#   repos.ecosyste.ms    repository metadata: stars, language, licence, pushed date,
#                        open issues (PRs included, as GitHub counts them), archived,
#                        fork, size, default branch, description   (eco_repo, eco_repo_tsv)
#   issues.ecosyste.ms   every issue and PR of a repository: number, title, state,
#                        merged_at, comments, labels, assignees, author — NO bodies —
#                        plus per-repository throughput statistics
#                        (eco_issues, eco_issue, eco_issue_stats)
#   raw.githubusercontent.com   any committed file at HEAD         (raw_get, raw_exists)
#   sourcegraph.com      repository discovery by topic, description or code, with
#                        stars                                      (sg_search)
#   data.gharchive.org   every public event, by the hour; an IssuesEvent 'opened'
#                        carries the issue body                     (gha_opened)
#   git                  anonymous clone / ls-remote of any public repository
#                        (git-claims.sh; nothing here)
#
# What none of them carry: an issue's body after the opening event, the comment
# thread, the "Development" sidebar links, PR bodies and head branch names. Those are
# read from the github.com page with the WebFetch tool, which fetches from outside the
# sandbox (the sandbox's own curl to github.com answers 403).
#
# Rate limits: ecosyste.ms 5,000 requests/hour anonymous (one lookup per repository,
# cached under $ISSUE_FINDER_STATE/mirror); Sourcegraph and GH Archive are unmetered at this
# volume. Mirror lag: the mirrors re-sync a repository every few days to weeks;
# last_synced_at is printed where it matters, and a finalist is always re-read on the
# live page.
#
#   ISSUE_FINDER_STATE    state dir (default ~/.cache/issue-finder); the cache is mirror/ in it
#   MIRROR_TTL      default cache lifetime in seconds (21600 = 6 h)
#   ECO_MAX_PAGES   pages of 500 rows eco_issues reads per call (default 10)

MIRROR_STATE="${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}"
MIRROR_CACHE="$MIRROR_STATE/mirror"
MIRROR_UA="issue-finder/1.0"
MIRROR_STATUS=000

_m_hash() { if command -v sha1sum >/dev/null 2>&1; then sha1sum; else shasum; fi; }
_m_lower() { tr '[:upper:]' '[:lower:]'; }

# mirror_http METHOD URL [JSON]  -> body on stdout; 0 on 2xx (status in MIRROR_STATUS).
# Retries 429 / 5xx / network failures three times (2, 4, 8 s); other 4xx are final.
mirror_http() {
  local m=$1 u=$2 d=${3:-} try=0 out code
  out=$(mktemp "${TMPDIR:-/tmp}/mirror.XXXXXX")
  while :; do
    if [ "$m" = POST ]; then
      code=$(curl -sS -o "$out" -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
        -H "User-Agent: $MIRROR_UA" --max-time 90 --data "$d" "$u" 2>/dev/null) || code=000
    else
      code=$(curl -sSL -o "$out" -w '%{http_code}' -H "User-Agent: $MIRROR_UA" --max-time 90 "$u" 2>/dev/null) || code=000
    fi
    MIRROR_STATUS=$code
    case $code in
      2*) cat "$out"; rm -f "$out"; return 0 ;;
      429|5*|000) try=$((try+1)); if [ $try -ge 3 ]; then rm -f "$out"; return 1; fi; sleep $((2 ** try)) ;;
      *) rm -f "$out"; return 1 ;;
    esac
  done
}

# mirror_get URL [TTL]  -> cached GET. A 404 is cached as an empty marker, so a
# repository the mirror does not know costs one call per TTL, not one per script.
mirror_get() {
  local u=$1 ttl=${2:-${MIRROR_TTL:-21600}} key f now mtime
  mkdir -p "$MIRROR_CACHE"
  key=$(printf '%s' "$u" | _m_hash | cut -c1-40)
  f="$MIRROR_CACHE/$key"
  if [ -e "$f" ]; then
    now=$(date +%s); mtime=$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null || echo 0)
    case $mtime in ''|*[!0-9]*) mtime=0 ;; esac
    if [ $((now - mtime)) -lt "$ttl" ]; then [ -s "$f" ] || return 1; cat "$f"; return 0; fi
  fi
  if mirror_http GET "$u" > "$f.tmp.$$"; then mv -f "$f.tmp.$$" "$f"; cat "$f"; return 0; fi
  rm -f "$f.tmp.$$"
  if [ "$MIRROR_STATUS" = 404 ]; then : > "$f"; return 1; fi   # negative cache
  if [ -s "$f" ]; then cat "$f"; return 0; fi                  # a stale answer beats none
  return 1
}

# ---- repos.ecosyste.ms ---------------------------------------------------------------
eco_repo() { mirror_get "https://repos.ecosyste.ms/api/v1/hosts/GitHub/repositories/$1"; }

# eco_repo_tsv OWNER/REPO -> one TSV line (rc 1 when the mirror does not know the repo):
#   full_name  stars  language  licence  pushed(YYYY-MM-DD)  open_issues(+PRs)  archived
#   fork  has_issues  default_branch  size_kb  synced(YYYY-MM-DD)  description
eco_repo_tsv() {
  local j
  j=$(eco_repo "$1") || return 1
  printf '%s' "$j" | jq -r '[ .full_name, (.stargazers_count//0), (.language//"?"), (.license//"none"),
    ((.pushed_at//"?")[0:10]), (.open_issues_count//0), ((.archived//false)|tostring), ((.fork//false)|tostring),
    ((.has_issues//true)|tostring), (.default_branch//"HEAD"), (.size//0), ((.last_synced_at//"?")[0:10]),
    ((.description//"")|gsub("[\\t\\n\\r]+";" ")|.[0:120]) ] | @tsv'
}

# ---- issues.ecosyste.ms --------------------------------------------------------------
eco_issue_stats() { mirror_get "https://issues.ecosyste.ms/api/v1/hosts/GitHub/repositories/$1"; }
eco_issue() { mirror_get "https://issues.ecosyste.ms/api/v1/hosts/GitHub/repositories/$1/issues/$2" 1800; }

# eco_issues OWNER/REPO [QUERY] -> JSON array of every row the mirror holds, up to
# ECO_MAX_PAGES x 500. QUERY: state=open|closed, pull_request=true|false,
# sort=created_at|updated_at|closed_at (merged_at is NOT honoured), order=asc|desc,
# created_after=ISO, updated_after=ISO, label=NAME.
eco_issues() {
  local r=$1 q=${2:-} p=1 n page all
  all=$(mktemp "${TMPDIR:-/tmp}/eco.XXXXXX")
  while :; do
    page=$(mirror_get "https://issues.ecosyste.ms/api/v1/hosts/GitHub/repositories/$r/issues?per_page=500&page=$p${q:+&$q}" 3600) || break
    n=$(printf '%s' "$page" | jq 'if type=="array" then length else 0 end' 2>/dev/null) || break
    [ "$n" -gt 0 ] || break
    printf '%s' "$page" | jq -c '.[]' >> "$all"
    [ "$n" -lt 500 ] && break
    p=$((p+1)); [ "$p" -gt "${ECO_MAX_PAGES:-10}" ] && break
  done
  jq -s . "$all"; rm -f "$all"
}

# ---- raw.githubusercontent.com -------------------------------------------------------
raw_get() { mirror_get "https://raw.githubusercontent.com/$1/${3:-HEAD}/$2" "${4:-86400}"; }
raw_exists() {   # OWNER/REPO PATH [REF]
  local code
  code=$(curl -sS -o /dev/null -w '%{http_code}' -I -H "User-Agent: $MIRROR_UA" --max-time 30 \
    "https://raw.githubusercontent.com/$1/${3:-HEAD}/$2" 2>/dev/null) || code=000
  [ "$code" = 200 ]
}

# ---- sourcegraph.com -----------------------------------------------------------------
# sg_search 'QUERY' [LIMIT] -> TSV  owner/repo  stars  description.  QUERY must carry
# select:repo; useful filters: repo:has.topic(T), repo:has.description(T), lang:go,
# file:^go\.mod$, fork:no, archived:no, content:"term".
sg_search() {
  local q="$1 count:${2:-200}" body
  body=$(jq -cn --arg q "$q" '{query:"query($q:String!){ search(query:$q, version:V3){ results { matchCount results { __typename ... on Repository { name stars description } } } } }", variables:{q:$q}}')
  mirror_http POST 'https://sourcegraph.com/.api/graphql' "$body" \
    | jq -r '.data.search.results.results[]? | select(.__typename=="Repository") | select(.name|startswith("github.com/"))
             | [(.name|sub("^github\\.com/";"")), (.stars//0), ((.description//"")|gsub("[\\t\\n\\r]+";" ")|.[0:120])] | @tsv' 2>/dev/null
}

# ---- data.gharchive.org --------------------------------------------------------------
# gha_opened YYYY-MM-DD-H -> JSONL, one object per issue OPENED in that UTC hour anywhere
# on GitHub: {repo, number, title, body, words, labels, assigned, created}. The 50-150 MB
# archive is streamed; nothing is written to disk. ~10-20 s per hour, 1,400-3,500 rows.
gha_opened() {
  curl -sS --max-time 600 -H "User-Agent: $MIRROR_UA" "https://data.gharchive.org/$1.json.gz" 2>/dev/null \
    | zcat 2>/dev/null | grep -F '"IssuesEvent"' | grep -F '"action":"opened"' \
    | jq -c 'select(.type=="IssuesEvent" and .payload.action=="opened") | .payload.issue as $i
             | {repo: .repo.name, number: $i.number, title: ($i.title//""), body: ($i.body//""),
                words: (($i.body//"") | [scan("\\S+")] | length),
                labels: ([$i.labels[]?.name] | join(",")), assigned: ($i.assignee != null),
                created: (($i.created_at//"")[0:10])}' 2>/dev/null
  return 0
}
# gha_key DAYS_AGO HOUR -> the archive key for that UTC hour
gha_key() { printf '%s-%s\n' "$(date -u -d "$1 days ago" +%F 2>/dev/null || date -u -v-"$1"d +%F)" "$2"; }
