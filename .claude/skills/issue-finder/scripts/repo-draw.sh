#!/usr/bin/env bash
#
# repo-draw.sh — draw a random slice of GitHub to hunt in: a few `gh search repos` calls,
# each over a RANDOM STAR WINDOW inside a range, a random language (Go, Python, Rust, TypeScript or JavaScript), a random
# sort, the whole permissive-license allowlist at once, optionally a random topic, plus a
# seeded sample of the curated veins (veins.txt). Nothing is cloned and no issue is read;
# the output is the candidate list for repo-screen.sh and owner-check.sh.
#
# Why random windows: two runs with the same query see the same top rows, so every author
# mines the same famous repos. A different window, sort and language each run surfaces a
# different slice, and the 2026-09-25 niche run showed the winners live in the small bands
# (500-4,000 stars) and in the curated veins, not at the top of any list.
#
# Usage:
#   repo-draw.sh [-s SEED] [-l go|python|rust|typescript|javascript|any] [-r LO..HI] [-n DRAWS] [-L LIMIT]
#                [-t TOPIC | -T] [-c N] [-f FILE] [-i MIN_ISSUES] [-d DATE] [-m] [-k] [-v]
#   -s SEED     RNG seed (printed; reuse it to reproduce the draw)        default: random
#   -l LANG     go | python | rust | typescript | javascript | any (each draw picks one)   default: any
#   -r LO..HI   star range the windows are drawn from                      default: 500..20000
#   -n DRAWS    search calls (one per window; 2.2 s apart, 30/min limit)   default: 3
#   -L LIMIT    rows per call (up to 1000; each 100 is one API page)       default: 100
#   -t TOPIC    pin one GitHub topic for every draw     -T  a random vein topic per draw
#   -c N        add N repos sampled from veins.txt (seeded)               default: 12
#   -f FILE     add candidates from FILE (owner/repo or URL per line; - = stdin)
#   -i N        drop rows under N open issues (search count, PRs included) default: 25
#   -d DATE     pushed:>DATE                                                default: 12 months ago
#   -m          mark: append every printed repo to the seen list
#   -k          keep: do not subtract the seen lists (hunted-repos.txt, seen.txt)
#   -v          print each dropped repo and why on stderr
#   -M MODE     search | mirror (default auto: search when `gh search` is reachable, else mirror)
#
# Mirror mode (Claude Code on the web, where `gh search repos` answers 403): each draw takes a
# seeded slice of a LIST instead of a search page - an awesome-go category read from
# raw.githubusercontent.com, a Sourcegraph topic search (repo:has.topic, then
# has.description), or a random page of the language's package registry (Go proxy, PyPI, crates.io, npm) on packages.ecosyste.ms
# (ranks ~200-6,000 by dependent repositories, repository metadata inline) - and qualifies up
# to -L repos per draw on repos.ecosyste.ms metadata with the same qualifiers the search
# carried: the star window, the language, the licence allowlist, pushed>DATE, not archived,
# not a fork. Curated and -f rows are looked up too, so every column is real (a vein the
# mirror does not know keeps its ? row). The funnel gains not-on-mirror and qualifiers.
# Nothing here needs a token.
#
# Subtracted before printing: disallowed-repos.txt (literal match here; check-disallowed.sh
# resolves renames and fork parents for finalists), hunted-repos.txt (the shipped list of
# 2,323 repos already hunted), $ISSUE_FINDER_STATE/seen.txt (default ~/.cache/issue-finder/seen.txt,
# grows with -m), repos whose name or description reads awesome/tutorial/boilerplate/…,
# repos with issues disabled or under -i open issues.
#
# Output: '#' header lines (seed, every query, the funnel), then TSV
#   REPO  STARS  LANG  LICENSE  PUSHED  OPENISS  SOURCE  DESCRIPTION   (curated/list rows carry ?)
# then one line:  next: <this draw> | repo-screen.sh        Needs gh (authenticated) and jq.
set -uo pipefail

HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
SKILL_DIR=$(cd "$HERE/.." && pwd)
STATE="${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}"
SEEN="$STATE/seen.txt"

SEED=$(( RANDOM % 99999 + 1 )); LANGSEL=any; RANGE=500..20000; DRAWS=3; LIMIT=100; TOPIC=""; RANDTOPIC=0
CURATED=12; FROM=""; MINISS=25; PUSHED=""; MARK=0; KEEP=0; VERBOSE=0; DRAWMODE=auto
while getopts "s:l:r:n:L:t:Tc:f:i:d:mkvhM:" o; do
  case $o in
    s) SEED=$OPTARG ;; l) LANGSEL=$OPTARG ;; r) RANGE=$OPTARG ;; n) DRAWS=$OPTARG ;; L) LIMIT=$OPTARG ;;
    t) TOPIC=$OPTARG ;; T) RANDTOPIC=1 ;; c) CURATED=$OPTARG ;; f) FROM=$OPTARG ;; i) MINISS=$OPTARG ;;
    d) PUSHED=$OPTARG ;; m) MARK=1 ;; k) KEEP=1 ;; v) VERBOSE=1 ;; M) DRAWMODE=$OPTARG ;;
    h) sed -n '3,50p' "$0"; exit 0 ;; *) exit 2 ;;
  esac
done
case "$LANGSEL" in go|python|rust|typescript|javascript|any) ;; *) echo "repo-draw: -l must be go, python, rust, typescript, javascript or any" >&2; exit 2 ;; esac
. "$HERE/gh-mode.sh"
case "$DRAWMODE" in
  auto) if [ "$(gh_mode)" = graphql ]; then DRAWMODE=search; else DRAWMODE=mirror; fi ;;
  search|mirror) ;; *) echo "repo-draw: -M must be search or mirror" >&2; exit 2 ;;
esac
[ "$DRAWMODE" = mirror ] && . "$HERE/mirror.sh"
RLO=${RANGE%..*}; RHI=${RANGE#*..}
case "$RLO$RHI" in *[!0-9]*|'') echo "repo-draw: -r wants LO..HI" >&2; exit 2 ;; esac
[ "$RLO" -ge 500 ] || RLO=500     # platform floor: below 500 stars the repo is disqualified anyway
[ -n "$PUSHED" ] || PUSHED=$(date -v-12m +%Y-%m-%d 2>/dev/null || date -d '12 months ago' +%Y-%m-%d)
RANDOM=$SEED

# geometric strata: uniform in log(stars), so small bands are drawn as often as big ones
EDGES=(500 800 1200 1800 2700 4000 6000 9000 13500 20000 30000 45000 70000 100000)
LICENSES="mit,apache-2.0,bsd-3-clause,bsd-2-clause,bsd-3-clause-clear,0bsd,bsl-1.0"   # the platform allowlist as GitHub keys; OR'ed in one query
SORTS=(best-match stars stars updated updated forks help-wanted-issues)
VEIN_TOPICS=(parser parsing compiler interpreter lexer grammar query-engine sql database scheduler scheduling orchestration
  protocol networking bgp dns http2 quic websocket grpc rpc serialization yaml toml json-schema regex regular-expression
  template-engine linter static-analysis type-checker dependency-resolver package-manager build-system migrations diff
  merge crdt raft consensus cache rate-limiting load-balancer proxy state-machine workflow-engine cron geospatial
  numerical-methods optimization solver constraint-solver fonts pdf markdown css html-parser formatter minifier
  compression bitmap indexing full-text-search tokenizer unification planner reconciliation)
JUNK='awesome|tutorial|курс|course|\bbook\b|cheat.?sheet|interview|roadmap|learn(ing)?[- ]|examples?$|samples?$|boilerplate|starter|template|dotfiles|\bblog\b|study|notes$|100.?days|leetcode|\balgorithms\b|\bdemo\b|workshop|\bguide\b|curated list|collection of'

norm() { local a; a=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]'); a="${a%/}"; a="${a##*github.com/}"; a="${a%.git}"; a="${a%%#*}"; printf '%s' "$a"; }
TMP=$(mktemp -d "${TMPDIR:-/tmp}/repo-draw.XXXXXX"); trap 'rm -rf "$TMP"' EXIT
{ grep -v '^#' "$SKILL_DIR/disallowed-repos.txt" 2>/dev/null || true; } | tr '[:upper:]' '[:lower:]' | sort -u > "$TMP/disallowed"
: > "$TMP/seen"
if [ "$KEEP" = 0 ]; then
  { grep -v '^#' "$SKILL_DIR/hunted-repos.txt" 2>/dev/null; grep -v '^#' "$SEEN" 2>/dev/null; } | tr '[:upper:]' '[:lower:]' | sort -u > "$TMP/seen" || true
fi
[ -s "$SKILL_DIR/disallowed-repos.txt" ] || echo "# WARNING: disallowed-repos.txt not found beside scripts/ — disallowed gate NOT applied" >&2

: > "$TMP/rows"; : > "$TMP/drops"
n_dis=0; n_seen=0; n_junk=0; n_iss=0; n_noiss=0; n_dup=0
consider() {  # repo stars lang license pushed openiss source description
  local repo=$1 stars=$2 lang=$3 lic=$4 pushed=$5 oi=$6 src=$7 desc=${8:-}
  desc=$(printf '%s' "$desc" | cut -c1-90)
  local key; key=$(norm "$repo")
  [ -n "$key" ] || return
  if grep -qxF -- "$key" "$TMP/disallowed"; then n_dis=$((n_dis+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: disallowed" >&2; return; fi
  if grep -qxF -- "$key" "$TMP/seen"; then n_seen=$((n_seen+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: seen" >&2; return; fi
  if printf '%s %s' "$key" "$desc" | grep -qiE -- "$JUNK"; then n_junk=$((n_junk+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: junk name/description" >&2; return; fi
  if [ "$oi" != "?" ]; then
    if [ "$oi" = "off" ]; then n_noiss=$((n_noiss+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: issues disabled" >&2; return; fi
    # curated / -f rows are exempt from the minimum (a niche library's tracker is small; the screen decides)
    if [ "${EXEMPT_MINISS:-0}" = 0 ] && [ "$oi" -lt "$MINISS" ]; then n_iss=$((n_iss+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: $oi open issues (min $MINISS)" >&2; return; fi
  fi
  if cut -f1 "$TMP/rows" | grep -qxF -- "$key"; then n_dup=$((n_dup+1)); return; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$key" "$stars" "$lang" "$lic" "$pushed" "$oi" "$src" "$desc" >> "$TMP/rows"
}

echo "# repo-draw seed=$SEED lang=$LANGSEL range=$RLO..$RHI draws=$DRAWS limit=$LIMIT curated=$CURATED pushed>$PUSHED min-issues=$MINISS mode=$DRAWMODE$([ "$KEEP" = 1 ] && printf ' (seen lists NOT subtracted)')"
starts=()
i=0; while [ $i -lt $(( ${#EDGES[@]} - 1 )) ]; do
  e=${EDGES[$i]}; [ "$e" -ge "$RLO" ] && [ "$e" -lt "$RHI" ] && starts+=("$i"); i=$((i+1)); done
failed=0; n_nomirror=0; n_qual=0
LANGS=(go python rust typescript javascript); li=$(( RANDOM % ${#LANGS[@]} )); lang=${LANGS[$li]}   # 'any' cycles the five from a seeded start

# ---- mirror draws (Claude Code on the web: `gh search repos` answers 403) ----------------
# one awesome list, one registry and one marker file per language (TypeScript and JavaScript have no awesome list
# that links GitHub repositories reliably: their awesome draws fall back to the npm registry)
awesome_list() { case "$1" in go) echo avelino/awesome-go/main/README.md ;; python) echo vinta/awesome-python/master/README.md ;; rust) echo rust-unofficial/awesome-rust/main/README.md ;; esac; }
registry_of() { case "$1" in go) echo proxy.golang.org ;; python) echo pypi.org ;; rust) echo crates.io ;; typescript|javascript) echo npmjs.org ;; esac; }
langfile_of() { case "$1" in go) echo '^go\.mod$' ;; python) echo '^(pyproject\.toml|setup\.py)$' ;; rust) echo '^Cargo\.toml$' ;; typescript) echo '^tsconfig\.json$' ;; javascript) echo '^package\.json$' ;; esac; }
ALLOWKEYS=" mit apache-2.0 bsd-3-clause bsd-2-clause bsd-3-clause-clear 0bsd bsl-1.0 "
shuffle() { while IFS= read -r l; do printf '%05d\t%s\n' "$RANDOM" "$l"; done | sort | cut -f2-; }
# precheck KEY -> 0 when the lists, the junk filter and the duplicate check let it through (no network)
precheck() {
  local key=$1
  [ -n "$key" ] || return 1
  if grep -qxF -- "$key" "$TMP/disallowed"; then n_dis=$((n_dis+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: disallowed" >&2; return 1; fi
  if grep -qxF -- "$key" "$TMP/seen"; then n_seen=$((n_seen+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: seen" >&2; return 1; fi
  if cut -f1 "$TMP/rows" | grep -qxF -- "$key"; then n_dup=$((n_dup+1)); return 1; fi
  if printf '%s' "$key" | grep -qiE -- "$JUNK"; then n_junk=$((n_junk+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: junk name" >&2; return 1; fi
  return 0
}
# qualify_meta KEY CANON STARS LANG LIC PUSHED OI ARCH FORK HASISS DESC LO HI WANT SOURCE
#   the search's own qualifiers applied by hand; WANT = go | python | any | list (list: a curated / -f row,
#   only archived and fork apply). -> 0 kept, 1 dropped
qualify_meta() {
  local key=$1 canon=$2 stars=$3 lang=$4 lic=$5 pushed=$6 oi=$7 arch=$8 fork=$9 hasiss=${10} desc=${11} lo=${12} hi=${13} want=${14} src=${15} why="" l
  l=$(printf '%s' "$lic" | tr '[:upper:]' '[:lower:]')
  case "$stars" in ''|*[!0-9]*) stars=0 ;; esac
  if [ "$arch" = true ]; then why=archived
  elif [ "$fork" = true ]; then why=fork
  elif [ "$want" = list ]; then :
  elif [ "$stars" -lt "$lo" ] || [ "$stars" -gt "$hi" ]; then why="stars=$stars"
  elif [ "$want" != any ] && [ "$(printf '%s' "$lang" | tr '[:upper:]' '[:lower:]')" != "$want" ]; then why="lang=$lang"
  elif ! [[ "$ALLOWKEYS" == *" $l "* ]]; then why="lic=$lic"
  elif [[ "$pushed" < "$PUSHED" ]]; then why="pushed=$pushed"
  fi
  if [ -n "$why" ]; then n_qual=$((n_qual+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: $why" >&2; return 1; fi
  [ "$hasiss" = true ] || oi=off
  if [ "$want" = list ]; then EXEMPT_MINISS=1 consider "$canon" "$stars" "$lang" "$lic" "$pushed" "$oi" "$src" "$desc"
  else consider "$canon" "$stars" "$lang" "$lic" "$pushed" "$oi" "$src" "$desc"; fi
  return 0
}
# qualify REPO LO HI WANT SOURCE -> 0 kept, 1 dropped after a lookup, 2 not on the mirror, 3 dropped before any lookup
qualify() {
  local key line canon stars lang lic pushed oi arch fork hasiss db kb sync desc
  key=$(norm "$1"); precheck "$key" || return 3
  if ! line=$(eco_repo_tsv "$key" 2>/dev/null); then n_nomirror=$((n_nomirror+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: not on repos.ecosyste.ms" >&2; return 2; fi
  IFS=$'\t' read -r canon stars lang lic pushed oi arch fork hasiss db kb sync desc <<<"$line"
  qualify_meta "$key" "$canon" "$stars" "$lang" "$lic" "$pushed" "$oi" "$arch" "$fork" "$hasiss" "$desc" "$2" "$3" "$4" "$5"
}
# registry_page LANG -> TSV rows (key canon stars lang lic pushed oi arch fork hasiss desc) of one random page of the
# language's package registry (Go proxy, PyPI, crates.io, npm) on packages.ecosyste.ms, sorted by dependent repositories: ranks ~200-6,000, the long
# tail of libraries other code depends on, with the repository metadata inline (no per-repo lookup).
registry_page() {
  local reg page
  reg=$(registry_of "$1")
  page=$(( 3 + RANDOM % 58 )); REG_Q="packages.ecosyste.ms $reg page $page by dependents"
  mirror_get "https://packages.ecosyste.ms/api/v1/registries/$reg/packages?page=$page&per_page=100&sort=dependent_repos_count&order=desc" 86400 \
    | jq -r '.[] | select((.repository_url // "") | test("^https://github\\.com/[^/]+/[^/]+/?$")) | .repo_metadata as $m
             | [ (.repository_url | sub("^https://github\\.com/";"") | sub("/$";"") | ascii_downcase), (.repository_url | sub("^https://github\\.com/";"") | sub("/$";"")),
                 ($m.stargazers_count//0), ($m.language//"?"), ($m.license//"none"), (($m.pushed_at//"?")[0:10]), ($m.open_issues_count//0),
                 (($m.archived//false)|tostring), (($m.fork//false)|tostring), (($m.has_issues//true)|tostring),
                 (($m.description//"")|gsub("[\\t\\n\\r]+";" ")|.[0:120]) ] | @tsv' 2>/dev/null | sort -u -t "$(printf '\t')" -k1,1
}
mirror_draws() {
  echo "# draw mode: mirror - gh search unreachable: awesome-go / awesome-python / awesome-rust category slices, Sourcegraph topic searches and random pages of the Go / PyPI / crates.io / npm registries (packages.ecosyste.ms), each repo qualified on repos.ecosyste.ms metadata (stars, language, licence allowlist, pushed>$PUSHED, archived, fork); up to $LIMIT lookups per draw"
  local d=1 src list md cat lf topic rows looked rc before after q n
  local -a cats
  while [ $d -le "$DRAWS" ]; do
    if [ ${#starts[@]} -gt 0 ]; then
      si=${starts[$(( RANDOM % ${#starts[@]} ))]}
      w=1; [ $(( RANDOM % 3 )) -eq 0 ] && w=2
      lo=${EDGES[$si]}; hi_i=$(( si + w )); [ $hi_i -ge ${#EDGES[@]} ] && hi_i=$(( ${#EDGES[@]} - 1 )); hi=${EDGES[$hi_i]}
      [ "$lo" -lt "$RLO" ] && lo=$RLO; [ "$hi" -gt "$RHI" ] && hi=$RHI
    else lo=$RLO; hi=$RHI; fi
    case "$LANGSEL" in any) [ $d -gt 1 ] && { li=$((li+1)); lang=${LANGS[$(( li % ${#LANGS[@]} ))]}; } ;; *) lang=$LANGSEL ;; esac
    # three list sources, drawn at random: an awesome-list category (Go only: awesome-python links few GitHub
    # repos), a Sourcegraph topic search, a page of the language's package registry
    case $(( RANDOM % 3 )) in 0) src=awesome ;; 1) src=sourcegraph ;; *) src=registry ;; esac
    { [ "$lang" = python ] || [ -z "$(awesome_list "$lang")" ]; } && [ "$src" = awesome ] && src=registry
    { [ -n "$TOPIC" ] || [ "$RANDTOPIC" = 1 ]; } && src=sourcegraph
    before=$(wc -l < "$TMP/rows" | tr -d ' '); looked=0; : > "$TMP/cands"
    if [ "$src" = registry ]; then
      # the page is already a random slice of the registry, so the whole -r range applies: a
      # per-draw window on top of it would keep one row in a hundred (measured: 0-1 per page)
      registry_page "$lang" > "$TMP/regrows"; q="$REG_Q (stars $RLO..$RHI)"
      if [ ! -s "$TMP/regrows" ]; then echo "# draw $d FAILED (packages.ecosyste.ms unreachable or empty page)"; failed=$((failed+1)); d=$((d+1)); continue; fi
      while IFS=$'\t' read -r key canon stars rl lic pushed oi arch fork hasiss desc; do
        precheck "$key" || continue
        looked=$((looked+1))
        qualify_meta "$key" "$canon" "$stars" "$rl" "$lic" "$pushed" "$oi" "$arch" "$fork" "$hasiss" "$desc" "$RLO" "$RHI" "$lang" "draw$d" || true
      done < <(shuffle < "$TMP/regrows")
      after=$(wc -l < "$TMP/rows" | tr -d ' ')
      echo "# draw $d: $q  -> $(wc -l < "$TMP/regrows" | tr -d ' ') candidates (metadata inline), $looked qualified, kept $(( after - before ))"
      d=$((d+1)); continue
    elif [ "$src" = awesome ]; then
      list=$(awesome_list "$lang")
      if ! md=$(mirror_get "https://raw.githubusercontent.com/$list" 86400); then
        echo "# draw $d FAILED (raw.githubusercontent.com unreachable for $list)"; failed=$((failed+1)); d=$((d+1)); continue; fi
      printf '%s\n' "$md" | awk '/^##+ /{sec=$0; sub(/^#+ */,"",sec); sub(/ *#*$/,"",sec)} /^[-*] +\[/{ if (match($0, /https:\/\/github\.com\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+/)) print sec "\t" substr($0,RSTART+19,RLENGTH-19) }' > "$TMP/awesome"
      mapfile -t cats < <(cut -f1 "$TMP/awesome" | grep -viE '^(contents|categories|projects|sponsors?|resources|contributing|license|\*.*)$' | sort | uniq -c | awk '$1 >= 8 {sub(/^ *[0-9]+ /,""); print}')
      if [ ${#cats[@]} -eq 0 ]; then echo "# draw $d FAILED ($list has no categories)"; failed=$((failed+1)); d=$((d+1)); continue; fi
      cat=${cats[$(( RANDOM % ${#cats[@]} ))]}
      q="awesome-$lang category '$cat' (stars $lo..$hi)"
      awk -F'\t' -v c="$cat" '$1==c{print $2}' "$TMP/awesome" | shuffle > "$TMP/cands"
    else
      topic=$TOPIC; [ -n "$topic" ] || topic=${VEIN_TOPICS[$(( RANDOM % ${#VEIN_TOPICS[@]} ))]}
      lf=$(langfile_of "$lang")
      q="sourcegraph repo:has.topic($topic) file:$lf (stars $lo..$hi)"
      rows=$(sg_search "repo:has.topic($topic) file:$lf select:repo fork:no archived:no" 500) || rows=""
      n=$(printf '%s\n' "$rows" | grep -c . || true)
      if [ "${n:-0}" -lt 8 ]; then
        rows="$rows"$'\n'"$(sg_search "repo:has.description($topic) file:$lf select:repo fork:no archived:no" 500 || true)"; q="$q + has.description"; fi
      printf '%s\n' "$rows" | awk -F'\t' -v lo="$lo" -v hi="$hi" 'NF>=2 && $2+0>=lo && $2+0<=hi {print $1}' | sort -u | shuffle > "$TMP/cands"
    fi
    while read -r repo; do
      [ -n "$repo" ] || continue
      [ "$looked" -ge "$LIMIT" ] && break
      qualify "$repo" "$lo" "$hi" "$lang" "draw$d"; rc=$?
      [ "$rc" -ne 3 ] && looked=$((looked+1))
    done < "$TMP/cands"
    after=$(wc -l < "$TMP/rows" | tr -d ' ')
    echo "# draw $d: $q  -> $(wc -l < "$TMP/cands" | tr -d ' ') candidates, $looked looked up, kept $(( after - before ))"
    d=$((d+1))
  done
}
[ "$DRAWMODE" = mirror ] && mirror_draws

d=1; while [ "$DRAWMODE" = search ] && [ $d -le "$DRAWS" ]; do
  if [ ${#starts[@]} -gt 0 ]; then
    si=${starts[$(( RANDOM % ${#starts[@]} ))]}
    w=1; [ $(( RANDOM % 3 )) -eq 0 ] && w=2
    lo=${EDGES[$si]}; hi_i=$(( si + w )); [ $hi_i -ge ${#EDGES[@]} ] && hi_i=$(( ${#EDGES[@]} - 1 )); hi=${EDGES[$hi_i]}
    [ "$lo" -lt "$RLO" ] && lo=$RLO; [ "$hi" -gt "$RHI" ] && hi=$RHI
  else lo=$RLO; hi=$RHI; fi
  case "$LANGSEL" in any) [ $d -gt 1 ] && { li=$((li+1)); lang=${LANGS[$(( li % ${#LANGS[@]} ))]}; } ;; *) lang=$LANGSEL ;; esac
  sort=${SORTS[$(( RANDOM % ${#SORTS[@]} ))]}; order=desc; [ $(( RANDOM % 2 )) -eq 0 ] && order=asc
  topic=$TOPIC; [ "$RANDTOPIC" = 1 ] && [ -z "$topic" ] && topic=${VEIN_TOPICS[$(( RANDOM % ${#VEIN_TOPICS[@]} ))]}
  args=(--language "$lang" --license "$LICENSES" --stars "$lo..$hi" --archived=false --include-forks=false --limit "$LIMIT")
  [ -n "$topic" ] && args+=(--topic "$topic")
  [ "$sort" != best-match ] && args+=(--sort "$sort" --order "$order")
  q="gh search repos ${args[*]} 'pushed:>$PUSHED'"
  [ $d -gt 1 ] && sleep 2.2
  if ! raw=$(gh search repos "${args[@]}" "pushed:>$PUSHED" --json fullName,stargazersCount,openIssuesCount,language,license,pushedAt,description,hasIssues 2>"$TMP/err"); then
    echo "# draw $d FAILED (API error, not an empty slice): $(tr '\n' ' ' < "$TMP/err" | cut -c1-200)" ; failed=$((failed+1))
    grep -qiE 'rate limit|abuse|secondary' "$TMP/err" && { echo "#   search limit is 30/min: waiting 62 s" >&2; sleep 62; }
    d=$((d+1)); continue
  fi
  got=$(printf '%s' "$raw" | jq 'length'); before=$(wc -l < "$TMP/rows" | tr -d ' ')
  while IFS=$'\t' read -r f s oi l lic p hi_ desc; do
    [ -n "$f" ] || continue
    [ "$hi_" = "true" ] || oi=off
    consider "$f" "$s" "${l:-?}" "${lic:-none}" "${p:0:10}" "$oi" "draw$d" "$desc"
  done < <(printf '%s' "$raw" | jq -r '.[] | [.fullName, .stargazersCount, .openIssuesCount, (.language // "?"), (.license.key // "none"), .pushedAt, (.hasIssues|tostring), ((.description // "") | gsub("[\\t\\n\\r]"; " "))] | @tsv')
  after=$(wc -l < "$TMP/rows" | tr -d ' ')
  echo "# draw $d: $q  -> $got rows, kept $(( after - before ))"
  d=$((d+1))
done

# curated veins: a seeded sample of veins.txt, lists subtracted
if [ "$CURATED" -gt 0 ] && [ -s "$SKILL_DIR/veins.txt" ]; then
  grep -v '^#' "$SKILL_DIR/veins.txt" | grep -v '^[[:space:]]*$' | while read -r v; do printf '%05d\t%s\n' "$RANDOM" "$(norm "$v")"; done | sort | cut -f2 > "$TMP/veins"
  before=$(wc -l < "$TMP/rows" | tr -d ' '); k=0
  while read -r v; do
    [ $k -ge "$CURATED" ] && break
    n0=$(wc -l < "$TMP/rows" | tr -d ' ')
    # mirror mode looks a vein up for its columns; a vein the mirror does not know keeps its ? row
    if [ "$DRAWMODE" = mirror ]; then qualify "$v" 0 999999999 list curated; [ $? -eq 2 ] && consider "$v" '?' '?' '?' '?' '?' curated; else consider "$v" '?' '?' '?' '?' '?' curated; fi
    [ "$(wc -l < "$TMP/rows" | tr -d ' ')" -gt "$n0" ] && k=$((k+1))
  done < "$TMP/veins"
  echo "# curated: $k of $CURATED asked, from $(wc -l < "$TMP/veins" | tr -d ' ') veins"
fi
if [ -n "$FROM" ]; then
  if [ "$FROM" = - ]; then cat; else cat "$FROM"; fi | while read -r l; do
    case "$l" in ''|\#*|REPO*) continue ;; esac
    if [ "$DRAWMODE" = mirror ]; then qualify "${l%%[[:space:]]*}" 0 999999999 list list; [ $? -eq 2 ] && consider "${l%%[[:space:]]*}" '?' '?' '?' '?' '?' list; else consider "${l%%[[:space:]]*}" '?' '?' '?' '?' '?' list; fi
  done
fi

kept=$(wc -l < "$TMP/rows" | tr -d ' ')
echo "# funnel: kept $kept; dropped disallowed=$n_dis seen=$n_seen junk=$n_junk issues<$MINISS=$n_iss issues-off=$n_noiss duplicate=$n_dup$([ "$DRAWMODE" = mirror ] && printf ' not-on-mirror=%d qualifiers=%d' "$n_nomirror" "$n_qual")$([ $failed -gt 0 ] && printf '; %d draw(s) FAILED' "$failed")"
printf 'REPO\tSTARS\tLANG\tLICENSE\tPUSHED\tOPENISS\tSOURCE\tDESCRIPTION\n'
sort -t "$(printf '\t')" -k7,7 -k2,2n "$TMP/rows"
if [ "$MARK" = 1 ]; then mkdir -p "$STATE"; cut -f1 "$TMP/rows" >> "$SEEN"; sort -u -o "$SEEN" "$SEEN"; echo "# marked $kept repos in $SEEN ($(grep -vc '^#' "$SEEN") total)"; fi
echo "# next: $HERE/repo-draw.sh -s $SEED ... | $HERE/repo-screen.sh      (same seed = same draw; new seed = new slice)"
[ "$kept" -gt 0 ] || exit 1
