#!/usr/bin/env bash
#
# research-pass.sh - the Haiku research pass of /author.
#
# A second, wider reading of the target repository by a cheap subagent that owes
# nothing to the author's draft. It researches the clone read-only and returns
# ranked suggestions that make the problem better: more real work for a correct
# solution, fewer shortcuts, fairer tests. The author triages every suggestion
# against the clone; nothing the subagent concludes is evidence.
#
# Run from the challenge workspace root (the directory that holds repo/).
#
#   research-pass.sh brief [--issue URL] [--out FILE]
#       Gather the workspace facts (remote, pin, languages, layout, test entry
#       points, recent history, the draft contract, the reference so far, the
#       last Orion-matched local probe row, research/digest.md when the author wrote one) and
#       write the brief for the subagent to research/brief.md. Prints the path.
#       The brief is the prompt: hand it to the session's Agent tool with
#       subagent_type general-purpose and model haiku, and save the subagent's
#       final message verbatim as research/suggestions.md.
#
#   research-pass.sh run [--model M] [--max-turns N] [--minutes M]
#       The launcher for a session without an Agent tool: claude -p on the brief
#       with a read-only tool allowlist, stdout captured to
#       research/suggestions.md (the JSON result's text), stderr to
#       research/run.log, then `check`. When the turn budget ends before the
#       answer (subtype error_max_turns) the same session is resumed once with
#       an "answer now" prompt and Read as its only tool.
#       Spends the local Claude plan only. OLYMPUS_RESEARCH_MODEL / _MAX_TURNS /
#       _MINUTES override the defaults (claude-haiku-5-5, 150 turns, 40 minutes).
#
#   research-pass.sh check [FILE]
#       Validate research/suggestions.md: every "## S<n>" block carries a Kind
#       from the fixed list and at least one path:line that resolves in repo/
#       (the file exists and the line is inside it). Prints one row per
#       suggestion and a summary; exit 1 when no suggestion is fully verified.
#
# bash 3.2 compatible; no network of its own; never the olympus CLI.

set -euo pipefail

KINDS="second-site base-suite invariant trap hidden-interface mirror-risk prior-art spec-gap test-convention description environment cut"

die() { echo "research-pass: $*" >&2; exit 1; }

need_ws() {
  [ -d repo ] || die "no repo/ here; run from the challenge workspace root"
  git -C repo rev-parse --git-dir >/dev/null 2>&1 || die "repo/ is not a git clone"
  mkdir -p research
}

# ---------------------------------------------------------------- facts ----
first_issue_url() {
  local f
  for f in deliverables/metadata.md handoff.md feasibility-report.md research/digest.md; do
    [ -f "$f" ] || continue
    grep -oE 'https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/(issues|discussions|pull)/[0-9]+' "$f" 2>/dev/null | head -1 && return 0
  done
  echo ""
}

contract_source() {
  local f
  for f in deliverables/Description.md deliverables/probe/Description.md; do
    [ -s "$f" ] && { echo "$f"; return 0; }
  done
  [ -s feasibility-report.md ] && { echo feasibility-report.md; return 0; }
  echo ""
}

languages() {
  git -C repo ls-files | sed -n 's/.*\.\([A-Za-z0-9]\{1,8\}\)$/\1/p' | tr 'A-Z' 'a-z' \
    | grep -vE '^(md|txt|json|yml|yaml|toml|lock|sum|svg|png|jpg|gif|ico|html|css|xml|csv)$' \
    | sort | uniq -c | sort -rn | head -6 | awk '{printf "%s%s (%d)", (NR>1?", ":""), $2, $1} END {print ""}'
}

layout() {
  git -C repo ls-files | awk -F/ 'NF>1 {print $1} NF==1 {print "(root)"}' | sort | uniq -c | sort -rn \
    | head -25 | awk '{printf "  %-28s %s files\n", $2, $1}'
}

test_entry_points() {
  local out=""
  [ -f repo/Makefile ] && out="$out$(grep -E '^[A-Za-z0-9_-]*test[A-Za-z0-9_-]*:' repo/Makefile | cut -d: -f1 | head -8 | sed 's/^/  make /')"$'\n'
  [ -f repo/package.json ] && out="$out$(sed -n '/"scripts"/,/}/p' repo/package.json | grep -E '"[^"]*test[^"]*"[[:space:]]*:' | head -8 | sed 's/^/  npm run /;s/[",]//g')"$'\n'
  [ -f repo/go.mod ] && out="$out  go test ./... (module $(sed -n 's/^module //p' repo/go.mod | head -1))"$'\n'
  [ -f repo/Cargo.toml ] && out="$out  cargo test"$'\n'
  { [ -f repo/pyproject.toml ] || [ -f repo/setup.py ] || [ -f repo/pytest.ini ] || [ -f repo/tox.ini ]; } && out="$out  pytest (python packaging present)"$'\n'
  [ -n "$out" ] && printf '%s' "$out" || echo "  (none detected: read the repository's CI workflow)"
}

test_dirs() {
  git -C repo ls-files | grep -E '(^|/)(tests?|testdata|__tests__|spec|e2e)(/|$)|_test\.go$|(^|/)test_[^/]*\.py$|\.test\.[tj]sx?$|\.spec\.[tj]sx?$' \
    | awk -F/ '{ if (NF>1) print $1"/"$2; else print $1 }' | sort | uniq -c | sort -rn | head -10 | awk '{printf "  %-40s %s files\n", $2, $1}'
}

reference_so_far() {
  if [ -s deliverables/solution.patch ]; then
    echo "solution.patch: $(git -C repo apply --stat ../deliverables/solution.patch 2>/dev/null | tail -1 | sed 's/^ *//')"
    git -C repo apply --stat ../deliverables/solution.patch 2>/dev/null | sed '$d' | awk '{print "  " $1}' | head -40
  else
    echo "not written yet"
  fi
  if [ -s deliverables/test.patch ]; then
    echo "test.patch: $(grep -cE '^\+\s*(func Test|(async\s+)?def test_|#\[(tokio::|rstest|)test|(it|test)\()' deliverables/test.patch || true) test functions, $(grep -c '^+++ ' deliverables/test.patch || true) files"
  fi
}

orion_probe_row() {
  if [ -s fp/orionprobe.tsv ]; then
    local h r
    h=$(head -1 fp/orionprobe.tsv | sed 's/^# //')
    r=$(grep -v '^#' fp/orionprobe.tsv | tail -1)
    [ -n "$r" ] && { echo "$h"; echo "$r"; echo "(Astra 6.2/high extended-context estimate: 256K platform bar plus 16K default local headroom; the platform Orion run remains authoritative. SHORT or BORDERLINE means inspect and grow the legitimate work horizon.)"; return 0; }
  fi
  echo "none yet"
}

cmd_brief() {
  local issue="" out="research/brief.md"
  while [ $# -gt 0 ]; do
    case "$1" in
      --issue) issue="$2"; shift 2 ;;
      --out) out="$2"; shift 2 ;;
      *) die "brief: unknown argument $1" ;;
    esac
  done
  need_ws
  [ -n "$issue" ] || issue=$(first_issue_url)
  local remote pin branch csrc
  remote=$(git -C repo remote get-url origin 2>/dev/null || echo "(no remote)")
  pin=$(git -C repo rev-parse HEAD)
  branch=$(git -C repo symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||' || true)
  csrc=$(contract_source)
  {
    cat <<'EOF'
# Research brief: make this Olympus problem better

You are the research pass of the author skill. The author is building a programming problem from the
repository below: a solver agent gets the repository at the pinned commit and a task description, and
hidden tests decide whether its patch is correct. The author has a draft contract and wants the problem
better before it is built: more real work for a correct solution (more consumers of the mechanism, a
second subsystem the solver only finds by running the suite, upstream tests the natural first fix
breaks), fewer shortcuts (no near-identical feature to mirror, no string-parse hole), and fairer tests
(behaviour reached through existing public surfaces, nothing an honest solver could not know). Research
the repository extensively and return suggestions with evidence. You decide nothing; the author triages
every suggestion against the clone.

## Hard limits

Read-only. You change nothing: no edit under repo/, no git command that changes state (no checkout,
stash, commit, apply, reset, clean, pull), no package install, no build, no Docker, no network, never
the olympus command, never gh with a write verb. Allowed: reading files, git log, git grep, git show,
git blame, git ls-files, git diff with no path writes, ls, wc, grep, find, sed -n, head, tail. Do not
run the test suite; the author has those numbers. Do not write the tests or the solution; propose what
they should cover. Do not propose anything that only grows the description: a description sentence is
never a lever here, the work is. Budget: about 150 tool calls. The answer is the deliverable: when the
agenda is covered, or the budget nears its end, stop researching and write it; an unfinished agenda with
an answer beats a finished agenda without one.

EOF
    echo "## Facts, gathered mechanically"
    echo
    echo "Workspace: $PWD (repo/ is the clone; deliverables/ holds the problem files; research/ is yours to read)"
    echo "Repository: $remote at $pin${branch:+ (default branch $branch)}"
    echo "Issue: ${issue:-not recorded; read feasibility-report.md and handoff.md for the ask}"
    echo "Languages, files by extension: $(languages)"
    echo "Layout, top-level directories:"
    layout
    echo "Test entry points:"
    test_entry_points
    echo "Test directories:"
    test_dirs
    echo "Recent history, last 30 commits:"
    git -C repo log --oneline -30 2>/dev/null | sed 's/^/  /'
    echo "Reference and tests so far: $(reference_so_far | head -1)"
    reference_so_far | tail -n +2 | sed 's/^/  /'
    echo "Last Orion-matched local probe row (fp/orionprobe.tsv):"
    orion_probe_row | sed 's/^/  /'
    echo
    if [ -n "$csrc" ]; then
      echo "## The draft contract ($csrc)"
      echo
      sed -n '1,160p' "$csrc"
      echo
    else
      echo "## The draft contract"
      echo
      echo "No Description.md or feasibility-report.md yet: derive the ask from the issue and handoff.md."
      echo
    fi
    if [ -s research/digest.md ]; then
      echo "## The author's digest (research/digest.md)"
      echo
      sed -n '1,200p' research/digest.md
      echo
    fi
    cat <<'EOF'
## Agenda, research every item, answer with path:line evidence

1. Entry points and consumers. Find every public surface the contract touches and every internal
   consumer of the mechanism behind it (callers, registries, formats, commands, generated outputs). List
   each site with path:line, and the size in KB of every file a solver must read to land the change. The local
   Astra 6.2/high probe measures the finished trajectory directly; its growth comes from the files it must read and
   the end-to-end runs it must make, so a mechanism that lives inside large modules with many real
   consumers is longer than one in a new helper file. Which consumers
   must change for a correct implementation that the draft does not name?
2. Second integration sites. Where does the same mechanism genuinely have to be carried through: a
   second command, format, backend, transport or serializer that would be wrong if left alone? Each one
   is real work for the solver (files, lines) and is the first lever for a long correct solution. Say
   what each adds and what it would cost in reference lines.
3. Upstream tests the natural first fix breaks. Golden files, help-text snapshots, registries or
   lint meta-tests, ordering or count assertions, fixtures that enumerate the thing being extended. A
   base suite that goes red on the obvious implementation forces the solver to find the second subsystem
   and to iterate; name the test and the line that would fail.
4. Invariants and traps. Ordering, precedence between sources, caps with exemptions, normalization
   before limits, incremental recomputation, cancellation, caching, concurrency. Where does the
   plausible-looking approach fail and the correct one differ? Point at the code that embodies the
   invariant today.
5. Hidden-interface floor. Which existing public entry points can tests reach the behaviour through,
   without a new symbol the description would have to name? Which names and signatures does the
   repository's own convention dictate?
6. Mirror risk. Is there a near-identical feature already in the tree the solver could copy line for
   line? Quote it. If the mirror is complete, say what makes the task different from copying it, or
   that nothing does.
7. Prior art. Commits, branches, reverted attempts, TODOs, design docs or vendored sibling
   implementations of this feature or its cousin. Anything a solver could find with git log and reuse.
8. Spec gaps. Documented or declared behaviour (README, docs, schemas, comments, CLI help) that the
   code does not implement, or contradicts. Each is an accepted seed for a harder, fairer ask.
9. Test conventions. Framework, fixture patterns, how a subset of tests is selected, slow or
   network-bound suites to avoid, how golden files are regenerated.
10. The contract as a solver reads it. What is ambiguous or underspecified in the draft text; what the
    solver would ask; which rule a solver could satisfy with a shortcut the tests might not catch.
11. Environment. Code generation, downloads, services, GPUs or platform-specific toolchains a solver
    would need offline; anything that breaks for a non-root user.
12. Cuts. Any part of the draft that is padding (config layers, a second entry point without its own
    logic, serialization plumbing) rather than work; say what to drop and why.

## Output, the exact shape (a script parses it)

Your final message is the complete suggestions file and nothing else: no preamble, no closing. If you
can write files, also save the same text to research/suggestions.md. At most twelve suggestions, ranked
by how much they improve the problem, numbered S1 upward. Each block has exactly these lines:

## S1 A short title
Kind: one of second-site, base-suite, invariant, trap, hidden-interface, mirror-risk, prior-art, spec-gap, test-convention, description, environment, cut
Claim: one sentence stating the finding
Evidence: path:line; path:line (relative to repo/, every one a real line you read)
Why: how it makes the problem better (more real work for a correct solution, a shortcut closed, a fairer test), one or two sentences
Cost: files touched and an estimate of reference lines and tests it adds, or "none" for a cut
Risk: what could go wrong (scope gate, requirement count, padding, flaky test), one sentence

After the last block, one more heading:

## Read-only confirmation
One line naming any command you ran that could have changed state, or "none".
EOF
  } > "$out"
  echo "$out"
  echo "brief: $(wc -w < "$out" | tr -d ' ') words; contract from ${csrc:-nothing yet}; issue ${issue:-unknown}" >&2
}

# ---------------------------------------------------------------- check ----
cmd_check() {
  local f="${1:-research/suggestions.md}"
  [ -s "$f" ] || die "check: $f is missing or empty"
  [ -d repo ] || die "check: no repo/ here"
  local n=0 ok=0 bad=0 line kind ev tok path ln total verified kind_ok rows=""
  local block="" title=""
  flush() {
    [ -n "$title" ] || return 0
    n=$((n + 1))
    kind=$(printf '%s\n' "$block" | sed -n 's/^Kind:[[:space:]]*//p' | head -1 | tr -d ' ')
    kind_ok=no; for k in $KINDS; do [ "$k" = "$kind" ] && kind_ok=yes; done
    ev=$(printf '%s\n' "$block" | sed -n 's/^Evidence:[[:space:]]*//p' | head -1)
    total=0; verified=0
    for tok in $(printf '%s\n' "$ev" | tr ';,' '  '); do
      case "$tok" in *:[0-9]*) ;; *) continue ;; esac
      total=$((total + 1))
      path="${tok%%:*}"; ln="${tok#*:}"; ln="${ln%%[^0-9]*}"
      path="${path#./}"; path="${path#repo/}"
      if [ -f "repo/$path" ] && [ -n "$ln" ] && [ "$ln" -le "$(wc -l < "repo/$path" | tr -d ' ')" ]; then
        verified=$((verified + 1))
      fi
    done
    local verdict
    if [ "$kind_ok" = yes ] && [ "$total" -gt 0 ] && [ "$verified" -eq "$total" ]; then verdict=VERIFIED; ok=$((ok + 1))
    elif [ "$kind_ok" = yes ] && [ "$verified" -gt 0 ]; then verdict=PARTIAL; ok=$((ok + 1))
    else verdict=DROP; bad=$((bad + 1)); fi
    rows="$rows$(printf '%-4s %-16s %-9s %s/%s evidence  %s' "S$n" "${kind:-?}" "$verdict" "$verified" "$total" "$title")"$'\n'
    block=""; title=""
  }
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      "## S"[0-9]*) flush; title="${line#\#\# }"; title="${title#S[0-9]}"; title="${title#[0-9]}"; title="${title# }" ;;
      "## Read-only confirmation"*) flush; title="" ;;
      *) [ -n "$title" ] && block="$block$line"$'\n' ;;
    esac
  done < "$f"
  flush
  printf '%s' "$rows"
  local ro
  ro=$(sed -n '/^## Read-only confirmation/{n;p;}' "$f" | head -1)
  echo "suggestions: $n; verified or partial: $ok; dropped: $bad (wrong kind or no resolving path:line); read-only: ${ro:-not stated}"
  [ "$ok" -gt 0 ] || { echo "research-pass: nothing verified; rerun the pass or triage by hand" >&2; return 1; }
}

# ------------------------------------------------------------------ run ----
_timed() { # _timed SECONDS cmd... ; perl alarm is the portable timeout on macOS
  local secs="$1"; shift
  if command -v perl >/dev/null 2>&1; then perl -e 'alarm shift; exec @ARGV' "$secs" "$@"; else "$@"; fi
}

# _result JSONFILE OUTFILE -> prints "subtype<TAB>session_id<TAB>num_turns"; writes the result text to OUTFILE when present
_result() {
  python3 - "$1" "$2" <<'PY'
import json, sys
raw = open(sys.argv[1]).read().strip()
obj = None
try:
    obj = json.loads(raw)
except Exception:
    for line in raw.splitlines()[::-1]:
        try:
            cand = json.loads(line)
        except Exception:
            continue
        if isinstance(cand, dict) and cand.get("type") == "result":
            obj = cand; break
if not isinstance(obj, dict):
    print("unparsed\t\t0"); sys.exit(0)
text = obj.get("result") or ""
if text.strip():
    open(sys.argv[2], "w").write(text.rstrip("\n") + "\n")
print("%s\t%s\t%s" % (obj.get("subtype", "?"), obj.get("session_id", ""), obj.get("num_turns", 0)))
PY
}

cmd_run() {
  local model="${OLYMPUS_RESEARCH_MODEL:-claude-haiku-5-5}" turns="${OLYMPUS_RESEARCH_MAX_TURNS:-150}" minutes="${OLYMPUS_RESEARCH_MINUTES:-40}"
  while [ $# -gt 0 ]; do
    case "$1" in
      --model) model="$2"; shift 2 ;;
      --max-turns) turns="$2"; shift 2 ;;
      --minutes) minutes="$2"; shift 2 ;;
      *) die "run: unknown argument $1" ;;
    esac
  done
  need_ws
  command -v claude >/dev/null 2>&1 || die "run: no claude CLI on PATH; use the session's Agent tool with the brief instead"
  command -v python3 >/dev/null 2>&1 || die "run: python3 is needed to read the result"
  [ -s research/brief.md ] || cmd_brief >/dev/null
  local allowed="Read,Glob,Grep,Bash(git log:*),Bash(git grep:*),Bash(git show:*),Bash(git blame:*),Bash(git ls-files:*),Bash(git diff:*),Bash(ls:*),Bash(wc:*),Bash(grep:*),Bash(rg:*),Bash(find:*),Bash(sed -n:*),Bash(head:*),Bash(tail:*),Bash(cat:*)"
  local out=research/suggestions.md log=research/run.log raw=research/run.json t0 t1 rc=0 res subtype sid nturns
  : > "$out"
  t0=$(date +%s)
  echo "research-pass: $model, $turns turns, ${minutes} min cap; result -> $out, stderr -> $log" >&2
  _timed "$((minutes * 60))" env -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT claude -p "$(cat research/brief.md)" \
    --model "$model" --max-turns "$turns" --output-format json --allowedTools "$allowed" > "$raw" 2> "$log" || rc=$?
  res=$(_result "$raw" "$out"); subtype="${res%%	*}"; sid=$(printf '%s' "$res" | cut -f2); nturns=$(printf '%s' "$res" | cut -f3)
  t1=$(date +%s)
  echo "research-pass: phase 1 $subtype after $nturns turns, $(( (t1 - t0) / 60 )) min, exit $rc" >&2
  if [ ! -s "$out" ] && [ -n "$sid" ]; then
    # The budget ran out before the answer: resume the same session and ask for the file from what was read.
    echo "research-pass: no answer yet; resuming $sid for the write-up" >&2
    rc=0
    _timed 600 env -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT claude -p --resume "$sid" \
      "The research budget is used up. Write the suggestions now from what you have already read, in the exact output shape the brief gave: at most twelve blocks from S1 upward (Kind, Claim, Evidence as path:line, Why, Cost, Risk), then the Read-only confirmation heading and its one line. Only cite lines you read. Nothing else in the message." \
      --model "$model" --max-turns 8 --output-format json --allowedTools "Read" > research/run2.json 2>> "$log" || rc=$?
    res=$(_result research/run2.json "$out"); subtype="${res%%	*}"; nturns=$(printf '%s' "$res" | cut -f3)
    echo "research-pass: phase 2 $subtype after $nturns turns, exit $rc" >&2
  fi
  [ -s "$out" ] || { echo "research-pass: no suggestions written; tail of $log:" >&2; tail -5 "$log" >&2; return 1; }
  echo "research-pass: $(wc -l < "$out" | tr -d ' ') lines in $out" >&2
  cmd_check "$out"
}

usage() { sed -n '2,/^set -euo/p' "$0" | grep '^#' | sed 's/^# \{0,1\}//'; }

case "${1:-}" in
  brief) shift; cmd_brief "$@" ;;
  run) shift; cmd_run "$@" ;;
  check) shift; cmd_check "$@" ;;
  -h|--help|help|"") usage ;;
  *) die "unknown command ${1}; see --help" ;;
esac
