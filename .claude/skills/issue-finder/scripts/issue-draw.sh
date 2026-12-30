#!/usr/bin/env bash
#
# issue-draw.sh — issue-first draw for issue-finder: search GitHub ISSUES (not repos) over
# random slices, and return short, quiet, unassigned asks whose words name a mechanism,
# together with their repository's stars, language and licence from the same GraphQL call.
#
# Why: the repo-first funnel (repo-draw -> repo-screen -> owner-check -> one hunt agent per
# repo reading a whole backlog) burned 2,300+ repos for a few dozen picks: most repos die
# before an issue is read, and the shape the pipeline wants (a ~200-word ask that is really
# a state machine, a scheduler, a reconciler) is rare per repo but common across GitHub.
# This draw starts from the issue shape and qualifies the repo afterwards. Each call picks a
# random vocabulary cluster (five terms at most: GitHub allows five AND/OR/NOT operators), a
# random language (go, python, rust, typescript, javascript since 2026-10-14: a third of the
# accepted problems on record are Rust or TypeScript), a random age cut and a random sort, so
# two seeds see two slices. The `gap` cluster draws the asks that read "X is not supported":
# the spec-gap seeds that 55 percent of accepted problems were built from without an issue.
#
# Speed (2026-10-11): the draws run concurrently (-j), one search page of 50 rows takes ~8 s
# on GitHub's side whatever the client does, and the row filter is one jq pass plus one awk
# pass instead of seven processes per row. Four draws of three pages: ~70 s, was 269 s.
# The sort created-desc is gone: 16 of its 50 rows sat in repos over 500 stars against 32-48
# for the other sorts, so it fed the stars drop and nothing else.
#
# Usage:
#   issue-draw.sh [-s SEED] [-l go|python|rust|typescript|javascript|any] [-n DRAWS] [-j JOBS] [-P PAGES] [-r LO..HI] [-c LO..HI]
#                 [-a MONTHS] [-w LO..HI] [-d MONTHS] [-t CLUSTER] [-q 'qualifiers'] [-p] [-m] [-u] [-k] [-V]
#                 [-S graphql|gha|backlog] [-H HOURS] [-f FILE]
#   -s SEED     RNG seed (printed; reuse it to reproduce)                default: random
#   -l LANG     go | python | rust | typescript | javascript | any (each draw picks one; 'any' cycles
#               the five from a seeded start - accepted problems since 2026-09: Go 26, Rust 11, Python 9,
#               TypeScript 5, JavaScript 2 of 53 in one measured set; four acceptances of October 2026 were go/js/rust/ts)  default: any
#   -n DRAWS    searches, one random cluster each                         default: 4
#   -j JOBS     draws run at a time (GraphQL points, not the 30/min search limit)  default: 4
#   -P PAGES    pages of 50 rows read per search (a 100-row page trips GraphQL's limits) default: 3
#   -r LO..HI   repository stars kept                                     default: 500..20000
#   -c LO..HI   comments on the issue (search qualifier)                  default: 1..7
#   -a MONTHS   issue created at least MONTHS months ago; each draw takes a random 24-month
#               window ending there or up to three years earlier (created-asc over the whole
#               past pulled GitHub's oldest issues, 40 percent of them in dead repos)   default: 4
#   -w LO..HI   body words kept - the short ask a 200-word contract grows from   default: 15..150
#   -d MONTHS   repository pushed within MONTHS months (old issues sit in dead repos) default: 12
#   -t CLUSTER  pin one vocabulary cluster by name (see CLUSTERS below)   default: random per draw
#   -q QUAL     extra qualifiers appended to every query, e.g. 'label:enhancement' or '-label:bug'
#   -p          keep poor-vein repos (default: drop repos whose topics or description read
#               machine-learning / deep-learning / pytorch / llm / diffusion / yolo / dataset / openapi / formatter / awesome ...;
#               generic words such as 'stuck' pulled ML training complaints on 2026-10-04, so clusters hold mechanism nouns only)
#   -m          mark: append every printed issue to $ISSUE_FINDER_STATE/issues-seen.txt (the DEFAULT since
#               2026-10-30: a printed issue is a seen issue, so the next seed draws past it; -u leaves
#               the list alone, e.g. for a dry look at a slice)
#   -u          unmarked: do not append the printed issues to issues-seen.txt
#   -k          keep: do not subtract the repo lists (hunted-repos.txt, seen.txt, disallowed)
#               or the issue lists (sourced.txt, platform-sourced.txt, burned.txt, issues-seen.txt)
#   -V          print every dropped row and why on stderr
#   -S SOURCE   graphql | gha | backlog   (default auto: graphql when GitHub search is reachable,
#               else gha; a -f list means backlog)
#   -H HOURS    gha: archive hours read per draw (default 4; ~5-15 s each; about one in three hours
#               yields a qualified lead, so 4 draws x 4 hours is the size of one GraphQL draw)
#   -f FILE     backlog: repos to sweep, one owner/repo or a repo-draw table per line (- = stdin)
#
# Output: '#' lines (seed, every query, the funnel), a header, then TSV rows sorted by stars:
#   REPO  STARS  LANG  LICENSE  ISSUE  COMMENTS  AGE-DAYS  WORDS  LABELS  TITLE  URL  REPO-DESCRIPTION  USED
# USED = how many problems the shipped list platform-sourced.txt records in that repository (its concept
# lines, counted per repository; '?' when the file is absent). 0 is a virgin repository; a repository
# with several problems on the platform is where the plagiarism check and the concept dedup bite.
#
# Slices (2026-10-30): besides the cluster, the language, the 24-month window and the sort, each draw
# takes a random comment sub-range of -c (1..3, 2..5, 3..7 or the whole range) - GitHub's sort order is
# deterministic, so two draws with the same cluster, language, window and sort returned the same rows;
# the sub-range is a fifth coordinate that changes the result set on GitHub's side. The lists
# subtract sourced.txt, platform-sourced.txt (issues already used on the platform, as shipped),
# burned.txt and issues-seen.txt (every issue a draw printed).
# Next: cut -f1 | sort -u | repo-screen.sh ; owner-check.sh on the HUNT rows; lead-check.sh on the
# issues of the surviving repos (claim map + linkage, before any agent is spawned); a surviving
# issue enters Phase 0/1 of the skill directly, and the hunt agent for that repo starts from it
# instead of reading the whole backlog.
#
# On Claude Code on the web GitHub search answers 403, so two no-API sources replace it:
#   gha      -H random UTC hours of the GH Archive inside each draw's creation window: every
#            issue OPENED in those hours anywhere on GitHub, body included, is matched against
#            the cluster regex and the word window; its repository is qualified on
#            repos.ecosyste.ms (stars, Go/Python, licence, pushed, archived, fork) and the
#            issue re-read on issues.ecosyste.ms (still open, unassigned, comments in range, no
#            excluded label). The same funnel as the GraphQL draw, from a random slice of
#            the whole of GitHub.
#   backlog  the open issues of the repos in -f / stdin (a repo-draw table works), titles
#            matched against the clusters, comments / assignee / age / labels from the mirror
#            (WORDS prints ? - bodies are not mirrored).
# Needs jq; gh only for the graphql source.

set -u
HERE=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")")" && pwd)
SKILL_DIR=$(cd "$HERE/.." && pwd)
STATE="${ISSUE_FINDER_STATE:-$HOME/.cache/issue-finder}"; mkdir -p "$STATE"
SEED=$(( RANDOM % 99999 + 1 )); LANGSEL=any; DRAWS=4; RANGE=500..20000; CRANGE=1..7; MONTHS=4; WRANGE=15..150; PUSHM=12; PAGES=3
JOBS="${ISSUE_FINDER_JOBS:-4}"; PIN=""; EXTRA=""; MARK=1; KEEP=0; CSET=0; VERBOSE=0; POORKEEP=0; SRC=auto; HOURS=4; FROM=""
while getopts "s:l:n:j:P:r:c:a:w:d:t:q:pmukVS:H:f:" o; do case $o in
  s) SEED=$OPTARG ;; l) LANGSEL=$OPTARG ;; n) DRAWS=$OPTARG ;; j) JOBS=$OPTARG ;; P) PAGES=$OPTARG ;; r) RANGE=$OPTARG ;; c) CRANGE=$OPTARG; CSET=1 ;;
  a) MONTHS=$OPTARG ;; w) WRANGE=$OPTARG ;; d) PUSHM=$OPTARG ;; t) PIN=$OPTARG ;; q) EXTRA=$OPTARG ;; p) POORKEEP=1 ;; m) MARK=1 ;; u) MARK=0 ;; k) KEEP=1 ;; V) VERBOSE=1 ;;
  S) SRC=$OPTARG ;; H) HOURS=$OPTARG ;; f) FROM=$OPTARG ;;
  *) sed -n '2,75p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;; esac; done
RLO=${RANGE%..*}; RHI=${RANGE#*..}; WLO=${WRANGE%..*}; WHI=${WRANGE#*..}
case "$JOBS" in ''|*[!0-9]*|0) JOBS=4 ;; esac
command -v jq >/dev/null || { echo "issue-draw.sh: needs jq" >&2; exit 1; }
. "$HERE/gh-mode.sh"
case "$SRC" in
  auto) if [ -n "$FROM" ]; then SRC=backlog; elif [ "$(gh_mode)" = graphql ]; then SRC=graphql; else SRC=gha; fi ;;
  graphql|gha|backlog) ;; *) echo "issue-draw.sh: -S must be graphql, gha or backlog" >&2; exit 2 ;;
esac
[ "$SRC" = graphql ] && ! command -v gh >/dev/null && { echo "issue-draw.sh: the graphql source needs gh" >&2; exit 1; }
[ "$SRC" = backlog ] && [ -z "$FROM" ] && { [ -t 0 ] && { echo "issue-draw.sh: -S backlog needs -f FILE or a repo list on stdin" >&2; exit 2; }; FROM=-; }
[ "$SRC" = graphql ] || . "$HERE/mirror.sh"
RANDOM=$SEED

# vocabulary clusters: name|terms (at most five terms; phrases quoted)
CLUSTERS=(
  'retry|retry OR backoff OR deadline OR timeout OR "in flight"'
  'order|reconcile OR "state machine" OR ordering OR "out of order" OR resume'
  'cache|eviction OR "rate limit" OR dedupe OR coalesce OR drain'
  'sched|scheduler OR "tie-break" OR precedence OR idempotent OR monotonic'
  'stale|stale OR starves OR wedged OR "left behind" OR "gives up"'
  'canon|canonical OR normalize OR "stable sort" OR deterministic OR overflow'
  'incr|incremental OR invalidation OR topological OR cycle OR "partial result"'
  'spec|negotiation OR RFC OR PEP OR "per the spec" OR boundary'
  'leak|leak OR race OR deadlock OR "does nothing" OR miscount'
  'algo|algorithm OR resolver OR planner OR heuristic OR inference'
  'gap|unsupported OR "not supported" OR "not implemented" OR "only supports" OR "partial support"'
  'merge|merge OR conflict OR "three-way" OR rebase OR "lowest common"'
  'parse|parser OR tokenizer OR grammar OR "escape sequence" OR "round trip"'
  'quota|quota OR budget OR "fair share" OR throttle OR accounting'
  'route|routing OR "longest prefix" OR matcher OR wildcard OR precedence'
  'diff|diff OR patch OR "structural diff" OR "edit distance" OR reconstruct'
)
# comment sub-ranges a draw may take inside -c (the whole range stays one of the four); -c pins it
CSUBS=(1..3 2..5 3..7)
# seven slots since 2026-10-30 (created-asc inside the bounded window is new; seeds before that date
# replay a different slice); slot 0 was created-desc once and fed only the stars drop
SORTS=(comments-desc comments-asc updated-desc reactions-desc interactions-desc created-asc comments-desc)
OFFSETS=(0 0 6 12 24 36)
ALLOW=" mit apache-2.0 bsd-3-clause bsd-2-clause bsd-3-clause-clear 0bsd bsl-1.0 cc-by-4.0 cc-by-3.0 "
MAYBE=" null other isc unlicense mit-0 wtfpl zlib cc0-1.0 "
POOR='machine.?learning|deep.?learning|pytorch|tensorflow|computer.?vision|\bnlp\b|\bllm|transformers|dataset|jupyter|notebook|openapi|swagger|prettier|formatter|linter.?plugin|awesome|tutorial|\bbot\b|scraper|crawler|yolo|diffusion|comfyui|gaussian|clustering|neural|detect(or|ion)|langchain|ollama|\blora\b|\bgpu\b|cuda|gui agent'
JUNK='awesome|tutorial|course|\bbook\b|cheat.?sheet|interview|roadmap|learn(ing)?[- ]|examples?$|samples?$|boilerplate|starter|template|dotfiles|homework|assignment|playground|demo'
ago() { date -u -v-"$1"m +%F 2>/dev/null || date -u -d "$1 months ago" +%F; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
: > "$TMP/seenrepo"; : > "$TMP/seeniss"
if [ "$KEEP" = 0 ]; then
  { grep -hv '^#' "$SKILL_DIR/hunted-repos.txt" "$STATE/seen.txt" 2>/dev/null; grep -hv '^#' "$SKILL_DIR/disallowed-repos.txt" 2>/dev/null | awk '{print $1}'; } \
    | tr '[:upper:]' '[:lower:]' | sed 's#^https://github.com/##; s#/$##' | awk 'NF' | sort -u > "$TMP/seenrepo"
  { grep -hv '^#' "$SKILL_DIR/sourced.txt" "$SKILL_DIR/platform-sourced.txt" "$STATE/burned.txt" "$STATE/issues-seen.txt" 2>/dev/null; } \
    | tr '[:upper:]' '[:lower:]' | awk '{print $1}' | grep '#' | sort -u > "$TMP/seeniss"
fi
PUSHED_AFTER=$(ago "$PUSHM")
T0=$(date +%s)
echo "# issue-draw seed=$SEED source=$SRC lang=$LANGSEL draws=$DRAWS jobs=$JOBS pages=$PAGES stars=$RLO..$RHI comments=$CRANGE age>=${MONTHS}m words=$WLO..$WHI pushed>$PUSHED_AFTER$([ -n "$PIN" ] && echo " cluster=$PIN")$([ -n "$EXTRA" ] && echo " extra='$EXTRA'")"

gql() { # q n after errfile
  gh api graphql -f q="$1" -F n="$2" -f after="$3" -f query='query($q:String!,$n:Int!,$after:String){ search(query:$q, type:ISSUE, first:$n, after:$after){ issueCount pageInfo{hasNextPage endCursor} nodes{ ... on Issue { number title createdAt url bodyText comments{totalCount} labels(first:6){nodes{name}} repository{ nameWithOwner stargazerCount isArchived isFork hasIssuesEnabled pushedAt primaryLanguage{name} licenseInfo{spdxId} description } } } } }' 2>"$4"
}
run_draw() { # d lang cname terms sort wstart wend crange  -> $TMP/nodes.$d $TMP/log.$d $TMP/stat.$d
  local d=$1 lang=$2 cname=$3 terms=$4 sort=$5 wstart=$6 wend=$7 crange=${8:-$CRANGE} q cursor="" total=0 got=0 pg raw n fail=0
  q="is:issue is:open no:assignee archived:false language:$lang comments:$crange created:$wstart..$wend -label:duplicate -label:wontfix -label:question -label:invalid sort:$sort $EXTRA $terms"
  { echo "# draw $d: cluster=$cname lang=$lang sort=$sort comments=$crange created=$wstart..$wend"; echo "#   q: $q"; } > "$TMP/log.$d"
  : > "$TMP/nodes.$d"
  for ((pg=1; pg<=PAGES; pg++)); do
    raw=$(gql "$q" 50 "$cursor" "$TMP/err.$d") || { sleep 3; raw=$(gql "$q" 25 "$cursor" "$TMP/err.$d") || { echo "#   page $pg failed twice: $(grep -o '"message":"[^"]*"' "$TMP/err.$d" | head -1 | cut -c1-120)" >> "$TMP/log.$d"; fail=1; break; }; }
    total=$(printf '%s' "$raw" | jq -r '.data.search.issueCount // 0'); n=$(printf '%s' "$raw" | jq -r '.data.search.nodes | length'); got=$((got+n))
    printf '%s' "$raw" | jq -c '.data.search.nodes[]' >> "$TMP/nodes.$d"
    [ "$(printf '%s' "$raw" | jq -r '.data.search.pageInfo.hasNextPage')" = true ] || break
    cursor=$(printf '%s' "$raw" | jq -r '.data.search.pageInfo.endCursor')
  done
  echo "#   matched $total issues on GitHub, read $got" >> "$TMP/log.$d"
  echo "$got $fail" > "$TMP/stat.$d"
}

# ---- mirror sources (Claude Code on the web: GitHub search answers 403) ------------------
n_seen=0; n_burn=0; n_stars=0; n_lic=0; n_lang=0; n_arch=0; n_words=0; n_junk=0; n_poor=0; n_dead=0; n_dup=0
n_nomirror=0; n_closed=0; n_asg=0; n_cm=0; n_label=0; n_verif=0
CLO=${CRANGE%..*}; CHI=${CRANGE#*..}
EXCL='^(duplicate|wontfix|question|invalid)$'
terms_alt() { printf '%s' "$1" | sed -E 's/ OR /\n/g' | tr -d '"' | sed -E 's/^ +| +$//g' | grep . | paste -sd'|' -; }
terms_re() { printf '\\b(%s)\\b' "$(terms_alt "$1")"; }
lower() { tr '[:upper:]' '[:lower:]'; }
# qualify_repo REPO go|python|any -> prints "key canon stars lang lic desc" (TSV) when the repo passes; counts the drop otherwise
qualify_repo() {
  local key line canon stars rlang lic pushed oi arch fork hasiss db kb sync desc l
  key=$(printf '%s' "$1" | lower)
  if grep -qxF -- "$key" "$TMP/seenrepo"; then n_seen=$((n_seen+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: seen-repo" >&2; return 1; fi
  if printf '%s' "$key" | grep -qiE -- "$JUNK"; then n_junk=$((n_junk+1)); return 1; fi
  if ! line=$(eco_repo_tsv "$key" 2>/dev/null); then n_nomirror=$((n_nomirror+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: not on repos.ecosyste.ms" >&2; return 1; fi
  IFS=$'\t' read -r canon stars rlang lic pushed oi arch fork hasiss db kb sync desc <<<"$line"
  if [ "$arch" = true ] || [ "$fork" = true ] || [ "$hasiss" = false ]; then n_arch=$((n_arch+1)); return 1; fi
  if [[ "$pushed" < "$PUSHED_AFTER" ]]; then n_dead=$((n_dead+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: pushed=$pushed" >&2; return 1; fi
  if [ "$stars" -lt "$RLO" ] || [ "$stars" -gt "$RHI" ]; then n_stars=$((n_stars+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: stars=$stars" >&2; return 1; fi
  l=$(printf '%s' "$rlang" | lower)
  case "$2" in any) case "$l" in go|python|rust|typescript|javascript) ;; *) n_lang=$((n_lang+1)); return 1 ;; esac ;; *) [ "$l" = "$2" ] || { n_lang=$((n_lang+1)); return 1; } ;; esac
  l=$(printf '%s' "$lic" | lower); [ "$l" = none ] && l=null
  case " $ALLOW$MAYBE" in *" $l "*) ;; *) n_lic=$((n_lic+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: lic=$lic" >&2; return 1 ;; esac
  if [ "$POORKEEP" = 0 ] && printf '%s %s' "$key" "$desc" | grep -qiE -- "$POOR"; then n_poor=$((n_poor+1)); [ "$VERBOSE" = 1 ] && echo "# drop $key: poor-vein" >&2; return 1; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$key" "$canon" "$stars" "$rlang" "$lic" "${desc:--}"
}
# emit_issue KEY CANON STARS LANG LIC DESC NUM TITLE WORDS LABELS CREATED VERIFY CM -> a row in $TMP/rows, or a counted drop
emit_issue() {
  local key=$1 canon=$2 stars=$3 rlang=$4 lic=$5 desc=$6 num=$7 title=$8 words=$9 labels=${10} created=${11} verify=${12} cm=${13} ik j st asg created2 agedays
  ik="$key#$num"
  if grep -qxF -- "$ik" "$TMP/seeniss"; then n_burn=$((n_burn+1)); return; fi
  if grep -qxF -- "$ik" "$TMP/keys"; then n_dup=$((n_dup+1)); return; fi
  if [ "$verify" = 1 ] && j=$(eco_issue "$canon" "$num" 2>/dev/null) && [ -n "$j" ]; then
    n_verif=$((n_verif+1))
    # every field non-empty: `read` with a tab IFS collapses an empty field and shifts the rest
    IFS=$'\t' read -r st asg cm labels created2 <<<"$(printf '%s' "$j" | jq -r '[(.state//"?"), ((.assignees//[])|length), (.comments_count//0), (((.labels//[])|join(",")) | if . == "" then "-" else . end), ((.created_at//"")[0:10] | if . == "" then "-" else . end)] | @tsv')"
    [ "$created2" = "-" ] && created2=""
    [ -n "$created2" ] && created=$created2
    if [ "$st" != open ]; then n_closed=$((n_closed+1)); [ "$VERBOSE" = 1 ] && echo "# drop $ik: $st" >&2; return; fi
    if [ "${asg:-0}" -gt 0 ]; then n_asg=$((n_asg+1)); [ "$VERBOSE" = 1 ] && echo "# drop $ik: assigned" >&2; return; fi
    if [ "$cm" -lt "$CLO" ] || [ "$cm" -gt "$CHI" ]; then n_cm=$((n_cm+1)); [ "$VERBOSE" = 1 ] && echo "# drop $ik: comments=$cm" >&2; return; fi
  fi
  if printf '%s' "$labels" | tr ',' '\n' | grep -qiE -- "$EXCL"; then n_label=$((n_label+1)); return; fi
  [ "$created" = "-" ] && created=""
  agedays="?"; [ -n "$created" ] && agedays=$(( ( $(date -u +%s) - $(date -u -d "$created" +%s 2>/dev/null || date -u -j -f %Y-%m-%d "$created" +%s 2>/dev/null || date -u +%s) ) / 86400 ))
  title=$(printf '%s' "$title" | tr '\t\n\r' '   ' | cut -c1-110)
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$key" "$stars" "$rlang" "$lic" "$num" "$cm" "$agedays" "$words" "${labels:--}" "${title:--}" "https://github.com/$canon/issues/$num" "${desc:--}" >> "$TMP/rows"
  printf '%s\n' "$ik" >> "$TMP/keys"
}
mirror_gha_draws() {
  local d h days hour key re cname terms c off wstart wend lo_days hi_days n_hits got repo num title words labels assigned created row canon stars rlang lic desc
  for ((d=1; d<=DRAWS; d++)); do
    case "$LANGSEL" in go|python|rust|typescript|javascript) lang=$LANGSEL ;; *) lang=${LANGS[$(( li % ${#LANGS[@]} ))]}; li=$((li+1)) ;; esac
    if [ -n "$PIN" ]; then c=""; for e in "${CLUSTERS[@]}"; do [ "${e%%|*}" = "$PIN" ] && c=$e; done; [ -z "$c" ] && { echo "issue-draw.sh: no cluster named $PIN" >&2; exit 2; }
    else c=${CLUSTERS[$(( RANDOM % ${#CLUSTERS[@]} ))]}; fi
    cname=${c%%|*}; terms=${c#*|}; re=$(terms_re "$terms"); off=${OFFSETS[$(( RANDOM % ${#OFFSETS[@]} ))]}
    lo_days=$(( (MONTHS + off) * 30 )); hi_days=$(( (MONTHS + off + 24) * 30 ))
    wend=$(ago $(( MONTHS + off ))); wstart=$(ago $(( MONTHS + off + 24 )))
    echo "# draw $d: cluster=$cname lang=$lang source=gharchive hours=$HOURS created=$wstart..$wend"; echo "#   regex: $re"
    : > "$TMP/hits"
    plain=$(printf '%s' "$re" | sed 's/\\b//g')   # the alternation without word boundaries: a cheap grep before jq
    for ((h=1; h<=HOURS; h++)); do
      days=$(( lo_days + RANDOM % (hi_days - lo_days + 1) )); hour=$(( RANDOM % 24 )); key=$(gha_key "$days" "$hour")
      n_hits=$(gha_opened "$key" | grep -iE -- "$plain" | jq -c --argjson lo "$WLO" --argjson hi "$WHI" --arg re "$re" \
        'select(.words >= $lo and .words <= $hi) | select(((.title + " " + .body) | test($re; "i")))' 2>/dev/null | tee -a "$TMP/hits" | wc -l | tr -d ' ')
      echo "#   archive $key: $n_hits asks match"
    done
    got=$(wc -l < "$TMP/hits" | tr -d ' '); got_total=$((got_total+got))
    : > "$TMP/okrepos"
    while read -r repo; do qualify_repo "$repo" "$lang" >> "$TMP/okrepos" || true; done < <(jq -r '.repo' "$TMP/hits" | sort -u)
    while IFS=$'\t' read -r repo num title words labels assigned created; do
      key=$(printf '%s' "$repo" | lower)
      row=$(awk -F'\t' -v k="$key" '$1==k' "$TMP/okrepos" | head -1); [ -n "$row" ] || continue
      IFS=$'\t' read -r _k canon stars rlang lic desc <<<"$row"
      if [ "$assigned" = true ]; then n_asg=$((n_asg+1)); continue; fi
      emit_issue "$key" "$canon" "$stars" "$rlang" "$lic" "$desc" "$num" "$title" "$words" "$labels" "$created" 1 "?"
    done < <(jq -r '[.repo, .number, ((.title|gsub("[\\t\\n\\r]+";" ")) | if . == "" then "-" else . end), .words, (.labels | if . == "" then "-" else . end), (.assigned|tostring), (.created | if . == "" then "-" else . end)] | @tsv' "$TMP/hits")
    echo "#   repos qualified: $(wc -l < "$TMP/okrepos" | tr -d ' ') of $(jq -r '.repo' "$TMP/hits" | sort -u | wc -l | tr -d ' ')"
  done
}
mirror_backlog_draws() {
  local re c cname repo row key canon stars rlang lic desc cutoff n num title cm labels created
  if [ -n "$PIN" ]; then c=""; for e in "${CLUSTERS[@]}"; do [ "${e%%|*}" = "$PIN" ] && c=$e; done; [ -z "$c" ] && { echo "issue-draw.sh: no cluster named $PIN" >&2; exit 2; }; re=$(terms_re "${c#*|}"); cname=$PIN
  else re="\\b($(for e in "${CLUSTERS[@]}"; do terms_alt "${e#*|}"; echo; done | grep . | paste -sd'|' -))\\b"; cname=all; fi
  cutoff=$(ago "$MONTHS")
  { if [ "$FROM" = - ]; then cat; else cat "$FROM"; fi; } | while IFS=$'\t ' read -r first _rest; do case "$first" in ''|\#*|REPO|HANDOFF*) continue ;; esac; first=${first%/}; first=${first##*github.com/}; printf '%s\n' "${first%.git}"; done | sort -u > "$TMP/repos"
  echo "# draw: source=backlog cluster=$cname repos=$(wc -l < "$TMP/repos" | tr -d ' ') created<=$cutoff comments=$CRANGE unassigned"; echo "#   regex: $re"
  while read -r repo; do
    row=$(qualify_repo "$repo" "$LANGSEL") || continue
    IFS=$'\t' read -r key canon stars rlang lic desc <<<"$row"
    n=0
    while IFS=$'\t' read -r num title cm labels created; do
      n=$((n+1)); emit_issue "$key" "$canon" "$stars" "$rlang" "$lic" "$desc" "$num" "$title" "?" "$labels" "$created" 0 "$cm"
    done < <(eco_issues "$canon" 'state=open&pull_request=false' | jq -r --arg re "$re" --arg cut "$cutoff" --argjson lo "$CLO" --argjson hi "$CHI" \
      '.[] | select(.pull_request != true) | select(.state == "open") | select(((.assignees//[])|length) == 0) | select((.comments_count//0) >= $lo and (.comments_count//0) <= $hi)
        | select((.created_at//"")[0:10] <= $cut) | select((.title//"") | test($re; "i"))
        | [.number, (((.title//"")|gsub("[\\t\\n\\r]+";" ")) | if . == "" then "-" else . end), (.comments_count//0), (((.labels//[])|join(",")) | if . == "" then "-" else . end), ((.created_at//"")[0:10] | if . == "" then "-" else . end)] | @tsv' 2>/dev/null)
    got_total=$((got_total+n)); echo "#   $canon: $n title matches"
  done < "$TMP/repos"
}
if [ "$SRC" != graphql ]; then
  : > "$TMP/rows"; : > "$TMP/keys"; got_total=0; fail=0
  LANGS=(go python rust typescript javascript); li=$(( RANDOM % ${#LANGS[@]} ))
  case "$SRC" in gha) mirror_gha_draws ;; backlog) mirror_backlog_draws ;; esac
  printf 'seen-repo=%d burned-issue=%d archived/fork=%d dead-repo=%d stars=%d lang=%d licence=%d words=%d junk=%d poor-vein=%d duplicate=%d not-on-mirror=%d closed=%d assigned=%d comments=%d label=%d (re-read on issues.ecosyste.ms: %d)\n' \
    "$n_seen" "$n_burn" "$n_arch" "$n_dead" "$n_stars" "$n_lang" "$n_lic" "$n_words" "$n_junk" "$n_poor" "$n_dup" "$n_nomirror" "$n_closed" "$n_asg" "$n_cm" "$n_label" "$n_verif" > "$TMP/funnel"
else
# pick every draw's slice first (same RNG order as before: cluster, sort, offset), then run them JOBS at a time
LANGS=(go python rust typescript javascript); li=$(( RANDOM % ${#LANGS[@]} ))   # drawn in the parent: a subshell's RANDOM is reseeded, so the old form was not reproducible
running=0
for ((d=1; d<=DRAWS; d++)); do
  case "$LANGSEL" in go|python|rust|typescript|javascript) lang=$LANGSEL ;; *) lang=${LANGS[$(( li % ${#LANGS[@]} ))]}; li=$((li+1)) ;; esac
  if [ -n "$PIN" ]; then c=""; for e in "${CLUSTERS[@]}"; do [ "${e%%|*}" = "$PIN" ] && c=$e; done; [ -z "$c" ] && { echo "issue-draw.sh: no cluster named $PIN" >&2; exit 2; }
  else c=${CLUSTERS[$(( RANDOM % ${#CLUSTERS[@]} ))]}; fi
  cname=${c%%|*}; terms=${c#*|}; sort=${SORTS[$(( RANDOM % ${#SORTS[@]} ))]}; off=${OFFSETS[$(( RANDOM % ${#OFFSETS[@]} ))]}
  wend=$(ago $(( MONTHS + off ))); wstart=$(ago $(( MONTHS + off + 24 )))
  if [ "$CSET" = 1 ]; then crange=$CRANGE; else k=$(( RANDOM % 4 )); crange=$CRANGE; [ "$k" -lt 3 ] && crange=${CSUBS[$k]}; fi
  run_draw "$d" "$lang" "$cname" "$terms" "$sort" "$wstart" "$wend" "$crange" &
  running=$((running+1))
  if [ "$running" -ge "$JOBS" ]; then wait; running=0; fi
done
wait
got_total=0; fail=0
for ((d=1; d<=DRAWS; d++)); do
  cat "$TMP/log.$d" 2>/dev/null
  read -r g f < "$TMP/stat.$d" 2>/dev/null || { g=0; f=1; }
  got_total=$((got_total+g)); fail=$((fail+f))
  cat "$TMP/nodes.$d" 2>/dev/null
done > "$TMP/all"
grep '^#' "$TMP/all"; grep -v '^#' "$TMP/all" > "$TMP/nodes"

# one jq pass: the row fields plus age in days and the junk / poor-vein flags (Oniguruma knows \b, awk does not)
jq -r --arg junk "$JUNK" --arg poor "$POOR" 'select(.repository != null) |
  [ .repository.nameWithOwner, .repository.stargazerCount, .repository.isArchived, .repository.isFork, .repository.hasIssuesEnabled,
    (.repository.pushedAt // "0000"), (.repository.primaryLanguage.name // "?"), (.repository.licenseInfo.spdxId // "null"),
    .number, .comments.totalCount, .createdAt, ([.bodyText | scan("\\S+")] | length),
    ([.labels.nodes[].name] | join(",") | if . == "" then "-" else . end),
    (.title | gsub("[\\t\\n\\r]+"; " ") | .[0:110] | if . == "" then "-" else . end), .url,
    ((.repository.description // "") | gsub("[\\t\\n\\r]+"; " ") | .[0:90] | if . == "" then "-" else . end),
    (((now - (.createdAt | fromdateiso8601)) / 86400) | floor),
    (((.repository.nameWithOwner | ascii_downcase) + " " + (.repository.description // "")) | test($junk; "i") | tostring),
    (((.repository.nameWithOwner | ascii_downcase) + " " + (.repository.description // "")) | test($poor; "i") | tostring)
  ] | @tsv' "$TMP/nodes" > "$TMP/tsv" 2>"$TMP/jqerr" || { echo "# jq failed: $(head -c 200 "$TMP/jqerr")"; }

# one awk pass: lists as hashes, every drop counted, kept rows in the output shape
{ sed 's/^/R\t/' "$TMP/seenrepo"; sed 's/^/I\t/' "$TMP/seeniss"; sed 's/^/X\t/' "$TMP/tsv"; } | awk -F'\t' -v OFS='\t' \
  -v rlo="$RLO" -v rhi="$RHI" -v wlo="$WLO" -v whi="$WHI" -v pushed="$PUSHED_AFTER" -v allow="$ALLOW$MAYBE" -v poorkeep="$POORKEEP" -v verbose="$VERBOSE" \
  -v rows="$TMP/rows" -v keys="$TMP/keys" -v funnel="$TMP/funnel" '
  $1 == "R" { seen[$2] = 1; next }
  $1 == "I" { burn[$2] = 1; next }
  {
    repo=$2; stars=$3+0; arch=$4; fork=$5; hasiss=$6; pu=substr($7,1,10); rlang=tolower($8); lic=tolower($9); num=$10; cm=$11; words=$13+0
    labels=$14; title=$15; url=$16; desc=$17; age=$18; junk=$19; poor=$20
    key=tolower(repo); ik=key "#" num; why=""
    if (key in seen) { n_seen++; why="seen-repo" }
    else if (ik in burn) { n_burn++; why="burned-issue" }
    else if (arch=="true" || fork=="true" || hasiss=="false") { n_arch++; why="archived/fork/issues-off" }
    else if (pu < pushed) { n_dead++; why="pushed=" pu }
    else if (stars < rlo || stars > rhi) { n_stars++; why="stars=" stars }
    else if (rlang !~ /^(go|python|rust|typescript|javascript)$/) { n_lang++; why="lang=" $8 }
    else if (index(allow, " " lic " ") == 0) { n_lic++; why="lic=" $9 }
    else if (words < wlo || words > whi) { n_words++; why="words=" words }
    else if (junk == "true") { n_junk++; why="junk-name" }
    else if (poorkeep == 0 && poor == "true") { n_poor++; why="poor-vein" }
    else if (ik in dup) { n_dup++; why="" }
    if (why != "") { if (verbose == 1) print "# drop " ik ": " why > "/dev/stderr"; next }
    if (ik in dup) next
    dup[ik] = 1
    print key, stars, $8, $9, num, cm, age, words, labels, title, url, desc > rows
    print ik > keys
  }
  END {
    printf "seen-repo=%d burned-issue=%d archived/fork=%d dead-repo=%d stars=%d lang=%d licence=%d words=%d junk=%d poor-vein=%d duplicate=%d\n",
      n_seen+0, n_burn+0, n_arch+0, n_dead+0, n_stars+0, n_lang+0, n_lic+0, n_words+0, n_junk+0, n_poor+0, n_dup+0 > funnel
  }'
fi
touch "$TMP/rows" "$TMP/keys"
kept=$(wc -l < "$TMP/rows" | tr -d ' ')
echo "# funnel: read $got_total; kept $kept; dropped $(cat "$TMP/funnel" 2>/dev/null)$([ "$fail" -gt 0 ] && echo " searches-failed=$fail"); wall $(( $(date +%s) - T0 ))s"
printf 'REPO\tSTARS\tLANG\tLICENSE\tISSUE\tCOMMENTS\tAGE-DAYS\tWORDS\tLABELS\tTITLE\tURL\tREPO-DESCRIPTION\tUSED\n'
# USED: the problems platform-sourced.txt records in that repository - its `concept: <title> [<state>: owner/repo]`
# lines counted per repository - '?' without the file
if [ -s "$SKILL_DIR/platform-sourced.txt" ]; then
  { sed -n 's/^concept: .*\[[A-Za-z_]*: \([^] ]*\/[^] ]*\)\]$/\1/p' "$SKILL_DIR/platform-sourced.txt" | tr '[:upper:]' '[:lower:]' | awk '{ print "U\t" $0 }'
    sort -t "$(printf '\t')" -k2,2n "$TMP/rows" | awk '{ print "X\t" $0 }'; } \
    | awk -F'\t' -v OFS='\t' '$1 == "U" { n[$2]++; next } { k = $2; sub(/^X\t/, ""); print $0, ((k in n) ? n[k] : 0) }'
else
  sort -t "$(printf '\t')" -k2,2n "$TMP/rows" | awk -F'\t' -v OFS='\t' '{ print $0, "?" }'
fi
[ "$MARK" = 1 ] && cat "$TMP/keys" >> "$STATE/issues-seen.txt"
echo "# next: cut -f1 | sort -u | $SKILL_DIR/scripts/repo-screen.sh ; owner-check.sh on HUNT rows; lead-check.sh < this file; reproduce with -s $SEED"
