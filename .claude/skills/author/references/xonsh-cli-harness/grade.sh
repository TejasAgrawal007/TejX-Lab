#!/usr/bin/env bash
# The hidden tests on any number of saved patches, on the host, three at a time. About a minute for three.
#   REPO=clone PIN=commit TESTS=test.patch PYTHON=venv/bin/python ./grade.sh NAME=solution.patch... (NAME= alone grades the pin)
set -euo pipefail
: "${REPO:?}" "${PIN:?}" "${TESTS:?}" "${PYTHON:?}"
case "$PYTHON" in /*) ;; *) PYTHON="$PWD/$PYTHON" ;; esac
export REPO PIN PYTHON TESTS="$(realpath "$TESTS")" WORK="${WORK:-$(mktemp -d)}"
grade() {
  local name="${1%%=*}" patch="${1#*=}" tree
  tree="$WORK/$name"
  rm -rf "$tree" "$WORK/$name.xml"
  git clone -q --shared --no-checkout "$REPO" "$tree"
  git -C "$tree" checkout -q "$PIN"
  if [ -n "$patch" ]; then git -C "$tree" apply "$(realpath "$patch")" || { echo "$name: the patch does not apply"; return 0; }; fi
  git -C "$tree" apply "$TESTS"
  (cd "$tree" && TEST_PYTHON="$PYTHON" PYTHONPATH="$tree" ./test.sh new --output_path "$WORK/$name.xml") > "$WORK/$name.log" 2>&1 || true
  "$PYTHON" - "$name" "$WORK/$name.xml" <<'P'
import sys, xml.etree.ElementTree as tree
cases = list(tree.parse(sys.argv[2]).iter("testcase"))
bad = [c.get("name") for c in cases if c.find("failure") is not None or c.find("error") is not None]
print(f"{sys.argv[1]}: {len(cases) - len(bad)} of {len(cases)} pass", *(bad if len(bad) < 8 else [f"{len(bad)} fail"]), sep="  ")
P
}
export -f grade
printf '%s\0' "$@" | xargs -0 -P 3 -I{} bash -c 'grade "$1"' _ {}
echo "trees, logs and reports: $WORK"
