#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

MODE=""
OUTPUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --output_path) OUTPUT="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    --output_path=*) OUTPUT="${1#*=}"; shift ;;
    base|new) MODE="$1"; shift ;;
    *) shift ;;
  esac
done
[ -n "$MODE" ] || { echo "usage: ./test.sh --output_path <file> base|new" >&2; exit 2; }
OUTPUT="${OUTPUT:-$ROOT/test-results-$MODE.xml}"
case "$OUTPUT" in /*) ;; *) OUTPUT="$ROOT/$OUTPUT" ;; esac
mkdir -p "$(dirname "$OUTPUT")"
rm -f "$OUTPUT"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
LOG="$WORK/run.log"
unset NO_COLOR FORCE_COLOR NODE_OPTIONS NODE_PATH VITEST
export CI=1 TZ=UTC LC_ALL=C.UTF-8 NODE_ENV=development REDOCLY_TELEMETRY=off HOME="$WORK"

NEW_FILE=tests/e2e/decorator-settings-7c1e4b9a/decorator-settings-7c1e4b9a.test.ts
MINIMUM=1
EXCLUDED=""
if [ "$MODE" = new ]; then
  INCLUDE="'$NEW_FILE'"
  MINIMUM="$(grep -c "^  it('" "$NEW_FILE")"
else
  INCLUDE="'packages/core/src/{config,bundle,decorators,diff,utils}/**/*.test.ts',
    'packages/core/src/__tests__/bundle*.test.ts',
    'tests/e2e/{bundle,check-config,lint-config,miscellaneous}/*.test.ts',
    'tests/e2e/generate-client/redocly-config.test.ts'"
  EXCLUDED="testNamePattern: /^(?!(\
resolveConfig should resolve extends with url file config which contains path to nested config|\
bundle bundle-external-value|\
generate-client redocly.yaml config stops on an error of the description that the ignore file lists|\
miscellaneous apply a decorator to a specific api \(without specifying the api\)|\
miscellaneous lint a specific api \(when the api is specified as an alias and it points to an external URL\))$)/,"
fi

cat >"$WORK/setup.mjs" <<'EOF'
function silenceOutput() {
  vi.spyOn(process.stdout, 'write').mockImplementation(() => true);
  vi.spyOn(process.stderr, 'write').mockImplementation(() => true);
}
beforeAll(silenceOutput);
beforeEach(silenceOutput);
EOF
cat >"$WORK/vitest.config.mjs" <<EOF
export default {
  root: '$ROOT',
  cacheDir: '$WORK/cache',
  server: { fs: { strict: false } },
  test: {
    globals: true,
    restoreMocks: true,
    mockReset: true,
    environment: 'node',
    setupFiles: ['$WORK/setup.mjs'],
    env: { FORCE_COLOR: '1', REDOCLY_TELEMETRY: 'off' },
    testTimeout: 60000,
    include: [$INCLUDE],
    $EXCLUDED
    reporters: ['default', ['junit', { outputFile: '$OUTPUT' }]],
  },
};
EOF

{
  node node_modules/typescript/bin/tsc -b tsconfig.build.json --force
  node packages/cli/scripts/build.mjs
  node node_modules/vitest/vitest.mjs run --configLoader=native --config "$WORK/vitest.config.mjs"
} >"$LOG" 2>&1
RC=$?
cat "$LOG"

CASES=0
FAILED=0
if [ -s "$OUTPUT" ]; then
  CASES="$(grep -c '<testcase ' "$OUTPUT")"
  FAILED="$(grep -c '<failure\|<error' "$OUTPUT")"
fi
if [ "$CASES" -lt "$MINIMUM" ] || { [ "$RC" -ne 0 ] && [ "$FAILED" -eq 0 ]; }; then
  [ "$RC" -ne 0 ] || RC=1
  BODY="$(tail -c 20000 "$LOG" | tr -cd '\11\12\15\40-\176' | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')"
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
    '<testsuites><testsuite name="harness" tests="1" failures="1"><testcase classname="harness" name="run">' \
    "<failure message=\"exit $RC after $CASES cases\">$BODY</failure>" \
    '</testcase></testsuite></testsuites>' >"$OUTPUT"
fi
echo "mode=$MODE exit=$RC cases=$CASES failed=$FAILED report=$OUTPUT"
exit "$RC"
