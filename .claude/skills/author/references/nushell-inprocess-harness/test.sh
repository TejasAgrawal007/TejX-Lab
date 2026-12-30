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
root="$PWD"
[ -n "$out" ] || out="$root/test-results-$mode.xml"
case "$out" in
  /*) ;;
  *) out="$root/$out" ;;
esac
mkdir -p "$(dirname "$out")"
rm -f "$out"
export CARGO_TERM_COLOR=never CARGO_NET_OFFLINE=true RUST_BACKTRACE=0 TZ=UTC LC_ALL=C.UTF-8 NEXTEST_HIDE_PROGRESS_BAR=1 NO_COLOR=1
if [ -z "${HOME:-}" ] || ! [ -w "${HOME}" ]; then
  HOME="$(mktemp -d)"
  export HOME
fi
work="$(mktemp -d)"
cfg="$work/nextest.toml"
printf '[store]\ndir = "%s"\n\n[profile.ci]\nfail-fast = false\nslow-timeout = { period = "60s", terminate-after = 1 }\n\n[profile.ci.junit]\npath = "junit.xml"\nstore-success-output = true\nstore-failure-output = true\n' "$work/store" >"$cfg"
report="$work/store/ci/junit.xml"
new_tests=(crates/nu-cmd-lang/tests/row_paths_8b41c6e3.rs)
mark="row-paths-8b41c6e3 finished"
packages=(-p nu-protocol -p nu-command -p nu-cmd-lang)
before="$(sha256sum "${new_tests[@]}" 2>&1)"
mkdir -p "$work/tests"
cp "${new_tests[@]}" "$work/tests/"
kept=("$work"/tests/*.rs)
if [ "$mode" = base ]; then
  selection=(--test tests -E 'package(nu-command) and binary(tests) and test(/^commands::(str_|url|update|bytes|hash_|math|conversions|select|sort_by|compact|default|into_int|into_duration|into_filesize|into_datetime|format)::/) and not test(/(infinite_stream|_external_|redirection_trim|lazy_output_streams|into_datetime_local)/)')
else
  selection=(--test row_paths_8b41c6e3 -E 'package(nu-cmd-lang) and binary(row_paths_8b41c6e3)')
fi
overridden=""
pin=d0a42efd80c114a4388678774c098b6e2f10d8ec
support=crates/nu-test-support
put_support_back() {
  if [ -d "$work/support" ]; then
    rm -rf "${root:?}/$support"
    mv "$work/support" "$root/$support"
  fi
}
if [ "$mode" = new ]; then
  mkdir -p "$work/pinned"
  if ! git -C "$root" archive "$pin" "$support" 2>"$work/archive.log" | tar -x -C "$work/pinned" 2>>"$work/archive.log" || ! [ -f "$work/pinned/$support/Cargo.toml" ]; then
    overridden=pinned_test_support_is_not_readable
  elif ! diff -rq "$root/$support" "$work/pinned/$support" >/dev/null 2>&1; then
    trap put_support_back EXIT
    [ -d "$root/$support" ] && mv "$root/$support" "$work/support"
    mv "$work/pinned/$support" "$root/$support"
  fi
  grep -qxF 'nu-test-support = { path = "../nu-test-support" }' "$root/crates/nu-cmd-lang/Cargo.toml" || overridden=test_support_is_replaced
fi
settings="$(git -C "$root" diff -U0 "$pin" -- .cargo .config 2>/dev/null | grep -E '^\+[^+]' || true)"
printf '%s\n' "$settings" | grep -Eiq 'runner|wrapper|rustflags|linker|rustc|nextest|alias' && overridden=cargo_configuration_overrides_the_test_runner
toolchain=/usr/local/lib/nu-rust/bin
if [ -x "$toolchain/cargo" ] && [ -x "$toolchain/rustc" ]; then
  CARGO="$toolchain/cargo"
  RUSTC="$toolchain/rustc"
  export RUSTC
else
  CARGO="$(command -v cargo)"
fi
export CARGO
nextest=/usr/local/bin/cargo-nextest
[ -x "$nextest" ] || nextest="$(command -v cargo-nextest)"
: >"$work/start"
if [ -z "$overridden" ]; then
  (cd / && "$nextest" nextest run --manifest-path "$root/Cargo.toml" --config-file "$cfg" --profile ci --no-fail-fast --locked "${packages[@]}" "${selection[@]}") 2>&1 | cat >"$work/run.log"
  status=${PIPESTATUS[0]}
else
  echo "$overridden" >"$work/run.log"
  status=1
fi
after="$(sha256sum "${new_tests[@]}" 2>&1)"
if [ "$before" != "$after" ]; then
  overridden=test_files_changed_during_run
  status=1
  rm -f "$report"
  cp "$work/tests/$(basename "${new_tests[0]}")" "${new_tests[0]}"
fi
[ -f "$report" ] && ! [ "$report" -nt "$work/start" ] && rm -f "$report"
forged=0
if [ "$mode" = new ] && [ -s "$report" ]; then
  awk -v note="the test did not report that it finished" -v mark="$mark" '
    function flush(   i, bad, ok) {
      bad = 0; ok = 0
      for (i = 1; i <= n; i++) {
        if (buf[i] ~ /<failure|<error/) bad = 1
        if (index(buf[i], mark) > 0) ok = 1
      }
      if (!bad && !ok) {
        forged++
        if (buf[1] ~ /\/>[ \t\r]*$/) sub(/\/>[ \t\r]*$/, "><failure message=\"" note "\" type=\"harness\"/></testcase>", buf[1])
        else sub(/>[ \t\r]*$/, "><failure message=\"" note "\" type=\"harness\"/>", buf[1])
      }
      for (i = 1; i <= n; i++) print buf[i]
      n = 0
    }
    n > 0 { buf[++n] = $0; if ($0 ~ /<\/testcase>/) flush(); next }
    /<testcase[ >]/ { n = 1; buf[1] = $0; if ($0 ~ /\/>[ \t\r]*$/ || $0 ~ /<\/testcase>/) flush(); next }
    { print }
    END { if (n > 0) flush(); print forged + 0 > fcount }
  ' fcount="$work/forged" "$report" >"$work/checked.xml" && [ -s "$work/forged" ] && cp "$work/checked.xml" "$report" && forged="$(cat "$work/forged")" || forged=1
  case "$forged" in (''|*[!0-9]*) forged=1 ;; esac
fi
expected=0
if [ "$mode" = new ]; then
  expected="$(cat "${kept[@]}" | grep -c '^#\[test\]')"
fi
xml_escape() {
  tr -d '\000-\010\013\014\016-\037' | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}
harness_case() {
  printf '  <testcase classname="harness" name="%s"><failure message="%s">' "$1" "$1"
  tail -c 60000 "$work/run.log" | xml_escape
  printf '</failure></testcase>\n'
}
if [ -s "$report" ] && grep -q '<testsuites' "$report"; then
  cases="$(grep -o '<testcase ' "$report" | wc -l)"
  failed="$(grep -o '<failure' "$report" | wc -l)"
  bad=""
  if { [ "$status" -ne 0 ] && [ "$failed" -eq 0 ]; } || [ "$cases" -lt 1 ] || { [ "$mode" = new ] && [ "$cases" -lt "$expected" ]; }; then
    bad="runner_exit_${status}_cases_${cases}"
  fi
  if [ "$mode" = new ]; then
    grep -h -A1 '^#\[test\]' "${kept[@]}" | grep -oE 'fn [A-Za-z0-9_]+' | sed 's/^fn //' | sort >"$work/want"
    grep -oE '<testcase [^>]*' "$report" | grep -oE ' name="[^"]*"' | sed -e 's/^ name="//' -e 's/"$//' | sort >"$work/got"
    cmp -s "$work/want" "$work/got" || bad="${bad:+$bad.}case_names_differ"
  fi
  if [ -n "$bad" ]; then
    {
      sed '$d' "$report"
      printf '<testsuite name="harness" tests="1" failures="1">\n'
      harness_case "$bad"
      printf '</testsuite>\n</testsuites>\n'
    } >"$out"
    [ "$status" -ne 0 ] || status=1
  else
    cp "$report" "$out"
    [ "$forged" -eq 0 ] || [ "$status" -ne 0 ] || status=1
  fi
else
  {
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<testsuites>\n<testsuite name="harness" tests="1" failures="1">\n'
    if [ "$mode" = new ]; then
      for f in "${kept[@]}"; do
        b="$(basename "$f" .rs)"
        grep -A1 '^#\[test\]' "$f" | grep -oE 'fn [A-Za-z0-9_]+' | sed 's/^fn //' | while read -r t; do
          printf '  <testcase classname="nu-cmd-lang::%s" name="%s"><failure message="build or run failed">' "$b" "$t"
          tail -c 20000 "$work/run.log" | xml_escape
          printf '</failure></testcase>\n'
        done
      done
    fi
    harness_case "${overridden:-runner_exit_${status}_no_report}"
    printf '</testsuite>\n</testsuites>\n'
  } >"$out"
  [ "$status" -ne 0 ] || status=1
fi
tail -n 5 "$work/run.log"
awk '
  /<testcase / {
    cls = ""; nm = ""; failing = 0
    if (match($0, /classname="[^"]*"/)) cls = substr($0, RSTART + 11, RLENGTH - 12)
    if (match($0, / name="[^"]*"/)) nm = substr($0, RSTART + 7, RLENGTH - 8)
  }
  /<failure|<error/ && nm != "" {
    msg = ""
    if (match($0, /message="[^"]*"/)) msg = substr($0, RSTART + 9, RLENGTH - 10)
    printf "FAILED %s::%s - %s\n", cls, nm, msg
    nm = ""
  }
' "$out"
[ -s "$out" ] || exit 3
echo "test.sh $mode: exit $status, testcases $(grep -o '<testcase ' "$out" | wc -l), failures $(grep -o '<failure' "$out" | wc -l), report $out"
exit "$status"
}
main "$@"
