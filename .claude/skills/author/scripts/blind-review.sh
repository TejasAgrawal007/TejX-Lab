#!/usr/bin/env bash
# A blind reviewer as its own process, before a paid check does the same job. It gets the files and nothing from this session.
#
#   REPO=clone PIN=commit TASK=Description.md SOLUTION=solution.patch ROOT=/opt/review blind-review.sh gap|strict NAME MODEL EFFORT
#
#   gap     plays Test Quality: which wrong solution passes the tests, and which row fails a right one. Needs TESTS=test.patch.
#   strict  plays Solution Quality: every place where the reference changes something the task does not ask for.
#
# BUILDS="old=/path/a new=/path/b" links built programs into the folder, so that the reviewer runs them and does not guess.
# START="Begin with the parser." gives each reviewer another place to start. Use two of each kind, side by side with & and wait.
# Never tell a reviewer that a point is settled. Read every line of the answer, the low probabilities too.
# The answer is ROOT/NAME/review.md. Read the audit it prints.
set -u
: "${REPO:?}" "${PIN:?}" "${TASK:?}" "${SOLUTION:?}" "${ROOT:?}"
mode=$1 name=$2 model=$3 effort=$4; here=$(cd "$(dirname "$0")" && pwd); d=$(realpath -m "$ROOT")/$name
case $mode in gap) : "${TESTS:?}" ;; strict) ;; *) echo "gap or strict" >&2; exit 2 ;; esac
[ -e "$d" ] && { echo "$d exists: choose another name" >&2; exit 2; }
mkdir -p "$d" && cp "$TASK" "$d/TASK.md" && cp "$SOLUTION" "$d/solution.patch" || exit 2
[ "$mode" = strict ] || cp "$TESTS" "$d/tests.patch"
git clone -q --shared --no-checkout "$(realpath "$REPO")" "$d/repo" && git -C "$d/repo" checkout -q "$PIN" || exit 2
[ "$mode" = gap ] || git -C "$d/repo" apply "$d/solution.patch" || exit 2
built=
for pair in ${BUILDS:-}; do
    ln "$(realpath "${pair#*=}")" "$d/${pair%%=*}" 2>/dev/null || cp "${pair#*=}" "$d/${pair%%=*}" || exit 2
    built="$built ${pair%%=*}"
done
common="Everything is in $d: TASK.md is the request, solution.patch the reference solution. ${built:+Built programs:$built. }Do not build anything, do not read outside $d, no network.
${START:-}"
if [ "$mode" = gap ]; then
    prompt="You review the hidden tests of a programming task. $common
tests.patch holds the hidden tests, repo/ the source before the change. A solver sees only TASK.md and repo/.

Report two kinds of problem, and nothing else:
A. A gap: a requirement that TASK.md states, or existing behaviour that it says stays, which no test checks, so that a realistic wrong solution passes every test. Describe that solution concretely, as a competent engineer would write it, give the exact input that shows it is wrong, and show the output.
B. An unfair test: a row that a correct solution could fail, because TASK.md read literally allows another result. Name the row and the other result.

Read TASK.md word by word and list each promise with the rows that check it. For each exception that TASK.md makes, ask for the reverse: is there a row just outside the exception, where today's behaviour must stay? Then think about how different engineers would implement it and where each goes wrong. Run the programs to check every claim. Order by how sure you are that a strict reviewer would block, with a probability for each. Say so if nothing would block."
else
    prompt="You are a strict reviewer of this project. $common
repo/ is the source with the change applied.

You block a change for one thing only: a wrong output that you reproduced. Judge by TASK.md read literally, and where it is silent, by the program before the change: existing behaviour stands, including what it rejects. For every changed line, list the callers and the other features that share that code, then run both programs and compare. Look for:
1. Something the old program rejected and the new one accepts, or the reverse, that TASK.md does not ask for, however far from the request.
2. The new option used correctly, with a result that differs from the same call without it for no stated reason.
3. A call that must be refused and still does its work.
4. A type, an error text or a help text that is now wrong.
5. A crash, an internal error, or a second confusing error after the first.

Report every finding you reproduced, most serious first: the exact input, both outputs, what is right and why, the line of the patch, and the probability that a strict reviewer blocks on it. Do not leave a finding out because it looks minor or out of scope: list it with a low probability. Say which areas you found right."
fi
cd "$d" && env -u CLAUDE_PROJECT_DIR claude -p "$prompt" --model "$model" --effort "$effort" --strict-mcp-config --setting-sources project \
    --disable-slash-commands --permission-mode acceptEdits --allowedTools "Bash Read Write Glob Grep" \
    --disallowedTools "Agent Edit WebFetch WebSearch Workflow" --output-format stream-json --verbose > run.jsonl 2> run.err
echo "$name exit $?"
python3 -I - run.jsonl > review.md <<'PY'
import json, sys
last = ""
for line in open(sys.argv[1]):
    try:
        event = json.loads(line)
    except ValueError:
        continue
    if event.get("type") == "result":
        last = event.get("result") or ""
print(last)
PY
python3 -I "$here/audit-solver.py" run.jsonl "$d" | grep -v '^last message'
cat review.md
