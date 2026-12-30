#!/usr/bin/env bash
# One blind solver as its own process: it gets the prompt and the repository at the pin, and nothing from this session.
#
#   REPO=clone PIN=commit TASK=Description.md ROOT=/opt/solve [BUILD=build.txt] [WARM=target folder] blind-solver.sh NAME MODEL EFFORT
#
# Never use a subagent of the running session for this: on Nushell #13632 three of them had the author's brief in their
# context, with the shared function and the planned tests, and all three results were void.
#
# BUILD is a text file with the offline build and test commands for this repository. WARM is a built target folder, which
# is copied to ROOT/NAME/target; name that path in BUILD. The work ends in ROOT/NAME/result.patch and ROOT/NAME/run.jsonl.
# Read the audit it prints. A solver that read the task folder, the notes or another solver does not count.
# Run several at once with & and wait, as far as the memory and the disk go.
set -u
: "${REPO:?}" "${PIN:?}" "${TASK:?}" "${ROOT:?}"
name=$1 model=$2 effort=$3; here=$(cd "$(dirname "$0")" && pwd); d=$(realpath -m "$ROOT")/$name
[ -e "$d" ] && { echo "$d exists: choose another name or remove it" >&2; exit 2; }
build=$( [ -n "${BUILD:-}" ] && cat "$BUILD" )
mkdir -p "$d" && cp "$TASK" "$d/TASK.md" && git init -q "$d/repo" || exit 2
git -C "$d/repo" fetch -q --depth 1 "file://$(realpath "$REPO")" "$PIN" 2>/dev/null || {
    git clone -q --no-hardlinks "$REPO" "$d/clone" && git -C "$d/clone" checkout -q "$PIN" && git -C "$d/clone" checkout -q --orphan only &&
    git -C "$d/clone" -c user.name=pin -c user.email=pin@example.com commit -q -m pin && git -C "$d/repo" fetch -q --depth 1 "$d/clone" only && rm -rf "$d/clone"; } || exit 2
git -C "$d/repo" checkout -q FETCH_HEAD || exit 2
[ -z "${WARM:-}" ] || cp -a "$WARM" "$d/target"
prompt="Implement a feature in the repository $d/repo, a git checkout at a fixed commit. The task text is $d/TASK.md. Implement the request completely in the production code, as you would for a pull request to that project, and verify it yourself.

Rules:
- Work only inside $d. Do not read, list or search any path outside it, except installed toolchains and package caches. Do not use the network, start other agents or commit.
- Leave the finished work uncommitted in the tree.
$build

At the end, reply with a short summary: what you changed, how you verified it, and anything in the task text that you found ambiguous (quote it)."
cd "$d" && env -u CLAUDE_PROJECT_DIR claude -p "$prompt" --model "$model" --effort "$effort" --strict-mcp-config --setting-sources project \
    --disable-slash-commands --permission-mode acceptEdits --allowedTools "Bash Read Edit Write Glob Grep" \
    --disallowedTools "Agent WebFetch WebSearch Workflow" --output-format stream-json --verbose > run.jsonl 2> run.err
echo "$name exit $?"
git -C "$d/repo" add -N . && git -C "$d/repo" diff --binary > "$d/result.patch"
python3 -I "$here/audit-solver.py" "$d/run.jsonl" "$d"
