#!/usr/bin/env bash
main() {
set -uo pipefail
mode=""
out=""
while [ $# -gt 0 ]; do
  case "$1" in
    --output_path)
      out="${2:-}"
      shift
      [ $# -gt 0 ] && shift
      ;;
    --output_path=*)
      out="${1#--output_path=}"
      shift
      ;;
    base|new)
      mode="$1"
      shift
      ;;
    *)
      shift
      ;;
  esac
done
[ -n "$mode" ] || mode=new
cd "$(dirname "$0")" || exit 2
root="$(pwd -P)"
[ -n "$out" ] || out="$root/test-results-$mode.xml"
case "$out" in
  /*) ;;
  *) out="$root/$out" ;;
esac
mkdir -p "$(dirname "$out")"
rm -f "$out"
export CARGO_TERM_COLOR=never CARGO_NET_OFFLINE=true RUST_BACKTRACE=0 TZ=UTC LC_ALL=C.UTF-8 NO_COLOR=1
unset NU_LIB_DIRS NU_LOG_LEVEL
if [ -z "${HOME:-}" ] || ! [ -w "${HOME}" ]; then
  HOME="$(mktemp -d)"
  export HOME
fi
work="$(mktemp -d)"
export TMPDIR="$work"
log="$work/run.log"
: >"$log"
pin=2fe61c80188a55176b69e4661e8cc1f8624fcca1
export GIT_OPTIONAL_LOCKS=0
changed=""
if git rev-parse -q --verify "$pin^{commit}" >/dev/null 2>&1; then
  changed="$({ git diff --name-only "$pin" -- .cargo rust-toolchain.toml; git ls-files --others -- .cargo; } 2>/dev/null | tr '\n' ' ')"
fi
for f in /opt/cargo/config /opt/cargo/config.toml; do
  [ -e "$f" ] && changed="$changed$f "
done
new_mod=stdin_from_file_7c41e9d2
new_file="crates/testbins/tests/$new_mod.rs"
new_files="$new_file crates/testbins/src/bin/reader_7c41e9d2.rs"
status=0
run() {
  local s left=$((570 - SECONDS))
  [ "$left" -gt 5 ] || left=5
  timeout -k 5 "$left" "$@" >>"$log" 2>&1
  s=$?
  [ "$s" -eq 0 ] || status=$s
}
before="$(cat $new_files test.sh 2>/dev/null | cksum)"
if [ -n "$changed" ]; then
  echo "the build settings differ from $pin: $changed" >>"$log"
  status=1
elif [ "$mode" = base ]; then
  run cargo test --locked --no-fail-fast -p nu-parser --test test_lex --test test_parser
  run cargo test --locked -p nu-command --test tests -- commands::redirection commands::run_external commands::where_ --skip commands::run_external::non_executable_shebang_interpreter_error
else
  run cargo build --locked -p nu --bin nu
  [ "$status" -ne 0 ] || run cargo test --locked --no-run -p testbins --test "$new_mod"
  binary="$(sed -n "s#^ *Executable tests/$new_mod.rs (\(.*\))\$#\1#p" "$log" | tail -n 1)"
  cp "$log" "$work/build.log"
  if [ "$status" -eq 0 ]; then
    echo "     Running tests/$new_mod.rs ($binary)" >"$log"
    run timeout 100 "$binary"
  fi
fi
[ "$(cat $new_files test.sh 2>/dev/null | cksum)" = "$before" ] || changed="${changed}test files changed during the run"
xml_escape() {
  tr -d '\000-\010\013\014\016-\037' | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}
excerpt() {
  tail -c 20000 "$log" | xml_escape
}
awk '
  /^ *Running / {
    suite = $2
    if (suite == "unittests") {
      suite = $NF
      sub(/.*\//, "", suite)
      sub(/-[0-9a-f]+\)?$/, "", suite)
      suite = suite "::lib"
    } else {
      sub(/^tests\//, "", suite)
      sub(/\.rs$/, "", suite)
    }
    next
  }
  /^test .* \.\.\. (ok|FAILED|ignored)/ {
    name = $0
    sub(/^test /, "", name)
    res = name
    sub(/.* \.\.\. /, "", res)
    sub(/ \.\.\. (ok|FAILED|ignored).*$/, "", name)
    sub(/ - should panic$/, "", name)
    sub(/[ ,].*$/, "", res)
    key = suite "\t" name
    if (!(key in seen)) order[++n] = key
    if (!(key in seen) || res == "FAILED") seen[key] = res "\t" NR
  }
  END { for (i = 1; i <= n; i++) print order[i] "\t" seen[order[i]] }
' "$log" >"$work/results"
[ -z "$changed" ] || : >"$work/results"
if [ "$mode" = new ]; then
  awk '/^#\[test\]/ { want = 1; next } want && /^fn / { sub(/^fn /, ""); sub(/\(.*/, ""); print; want = 0 }' "$new_file" | sort -u >"$work/want"
else
  : >"$work/want"
fi
cases=0
failed=0
failing() {
  cases=$((cases + 1))
  failed=$((failed + 1))
  printf '  <testcase classname="%s" name="%s"><failure message="%s">' "$1" "$2" "$3"
  printf 'FAILED %s::%s - %s\n' "$1" "$2" "$3" >>"$work/summary"
}
: >"$work/summary"
{
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<testsuites>\n<testsuite name="%s">\n' "$mode"
  while IFS="$(printf '\t')" read -r suite name res at; do
    esc="$(printf '%s' "$name" | xml_escape)"
    case "$res" in
      ok)
        cases=$((cases + 1))
        printf '  <testcase classname="%s" name="%s"/>\n' "$suite" "$esc"
        ;;
      ignored) ;;
      *)
        failing "$suite" "$esc" "test failed"
        awk -v n="$name" -v from="$at" 'NR <= from { next } p && (/^---- / || /^failures:$/) { exit } !p && index($0, "---- " n " ") == 1 { p = 1 } p { print }' "$log" | tail -c 20000 | xml_escape
        printf '</failure></testcase>\n'
        ;;
    esac
  done <"$work/results"
  while read -r name; do
    cut -f2 "$work/results" | grep -qxF "$name" && continue
    failing "$new_mod" "$name" "not run"
    excerpt
    printf '</failure></testcase>\n'
  done <"$work/want"
  if [ -n "$changed" ]; then
    failing harness files_changed "$changed"
    printf '</failure></testcase>\n'
  fi
  if { [ "$status" -ne 0 ] && [ "$failed" -eq 0 ]; } || [ "$cases" -eq 0 ]; then
    failing harness "runner_exit_$status" "runner failed"
    excerpt
    printf '</failure></testcase>\n'
  fi
  printf '</testsuite>\n</testsuites>\n'
} >"$out"
[ "$failed" -eq 0 ] || [ "$status" -ne 0 ] || status=1
[ -s "$out" ] || exit 3
[ "$status" -eq 0 ] || grep -vE '^test .* \.\.\. ok$|^ +(Compiling|Downloaded|Downloading|Fresh) ' "$log" | tail -n 200
cat "$work/summary"
echo "test.sh $mode: exit $status, $cases cases, $failed failed, report $out"
exit "$status"
}
main "$@"
