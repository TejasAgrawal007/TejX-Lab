#!/usr/bin/env bash
# The hidden tests on any number of saved patches, on the host, two at a time. About ten seconds for each.
#   REPO=clone PIN=commit TESTS=test.patch ./grade.sh NAME=solution.patch...        (NAME= alone grades the pin)
#   MLR=folder also leaves each built program there as mlr-NAME, for judge.py and bench.py
set -euo pipefail
: "${REPO:?}" "${PIN:?}" "${TESTS:?}"
export REPO PIN MLR="${MLR:-}" TESTS="$(realpath "$TESTS")" WORK="${WORK:-$(mktemp -d)}"
[ -z "$MLR" ] || { mkdir -p "$MLR"; MLR="$(realpath "$MLR")"; }
grade() {
  local name="${1%%=*}" patch="${1#*=}" tree log dir
  tree="$WORK/$name"
  log="$WORK/$name.log"
  git clone -q --shared --no-checkout "$REPO" "$tree"
  git -C "$tree" checkout -q "$PIN"
  if [ -n "$patch" ]; then git -C "$tree" apply --whitespace=nowarn "$(realpath "$patch")" || { echo "$name: the patch does not apply"; return 0; }; fi
  dir=$(sed -n 's#^+++ b/\(test/[^/]*\)/[^/]*_test.go$#\1#p' "$TESTS" | head -1)
  rm -rf "${tree:?}/$dir"
  git -C "$tree" apply --exclude=test.sh "$TESTS"
  [ -z "$MLR" ] || (cd "$tree" && go build -o "$MLR/mlr-$name" ./cmd/mlr) || true
  (cd "$tree" && go test -count=1 -v "./$dir") > "$log" 2>&1 || true
  echo "$name: $(grep -c '^--- PASS' "$log" || true) of $(grep -cE '^--- (PASS|FAIL)' "$log" || true) pass  $(sed -nE 's/^--- FAIL: Test([^ ]*).*/\1/p' "$log" | tr '\n' ' ')"
}
export -f grade
printf '%s\0' "$@" | xargs -0 -P 2 -I{} bash -c 'grade "$1"' _ {}
echo "trees and logs: $WORK"
