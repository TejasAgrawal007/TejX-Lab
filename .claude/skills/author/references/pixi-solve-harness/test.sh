#!/usr/bin/env bash
main() {
set -uo pipefail
mode=new
out=""
while [ $# -gt 0 ]; do
  case "$1" in
    --output_path) out="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    --output_path=*) out="${1#--output_path=}"; shift ;;
    base|new) mode="$1"; shift ;;
    *) shift ;;
  esac
done
cd "$(dirname "$0")" || exit 2
out="$(realpath -m "${out:-test-results-$mode.xml}")"
mkdir -p "$(dirname "$out")"
rm -f "$out"
export CARGO_TERM_COLOR=never CARGO_NET_OFFLINE=true RUST_BACKTRACE=0 TZ=UTC LC_ALL=C.UTF-8 NO_COLOR=1 GIT_OPTIONAL_LOCKS=0
unset PIXI_ENVIRONMENT_NAME PIXI_IN_SHELL PIXI_PROJECT_ROOT PIXI_WORKSPACE_ROOT PIXI_HOME PIXI_CACHE_DIR
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export HOME="$work" TMPDIR="$work"
log="$work/log"
: >"$work/results"
pin=369d88956fac25582b62d0e9d69c62b03e726bfc
changed="$({ git diff --name-only "$pin" -- .cargo rust-toolchain; git ls-files --others -- .cargo; ls /opt/cargo/config /opt/cargo/config.toml; } 2>/dev/null | tr '\n' ' ')"
[ "$(grep -rhoE 'process::(exit|abort)|\b_?exit\(|current_exe' crates/*/src --include='*.rs' | wc -l)" -le 17 ] || changed="${changed}process exits in the sources "
name=exclude_dependencies_5e1c7a94
tests="crates/pixi/tests/$name.rs"
before="$(cat "$tests" test.sh | cksum)"
status=0
run() {
  local suite="$1" left=$((570 - SECONDS)) code
  shift
  [ "$left" -gt 5 ] || left=5
  timeout -k 5 "$left" cargo test --locked --no-fail-fast "$@" >"$work/$suite.out" 2>"$work/$suite.err"
  code=$?
  [ "$code" -eq 0 ] || status=$code
  cat "$work/$suite.err" "$work/$suite.out" >>"$log"
  sed -nE "s/^test (.*) \.\.\. (ok|FAILED)( .*)?$/$suite\t\1\t\2/p" "$work/$suite.out" | sed 's/ - should panic\t/\t/' >>"$work/results"
}
if [ -n "$changed" ]; then
  echo "not run, these differ from $pin: $changed" >"$log"
  status=1
elif [ "$mode" = base ]; then
  run pixi_manifest -p pixi_manifest --lib -- --skip manifests:: --skip feature --skip toml::manifest:: --skip toml::environment::
  run integration_rust -p pixi --test integration_rust -- solve_group_tests:: install_filter_tests:: lock_tests:: update_tests:: \
    upgrade_tests:: pypi_constraint_tests:: develop_dependencies_tests:: pypi_tests::test_exclude_newer_dependency_override
else
  run "$name" -p pixi --test "$name"
fi
[ "$(cat "$tests" test.sh | cksum)" = "$before" ] || { : >"$work/results"; echo "the tests changed during the run" >>"$log"; status=1; }
escape() {
  tr -d '\000-\010\013\014\016-\037' | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}
cases=0
failed=0
failing() {
  cases=$((cases + 1))
  failed=$((failed + 1))
  echo "FAILED $1::$2 - $3" >>"$work/summary"
  printf '<testcase classname="%s" name="%s"><failure message="%s">' "$1" "$2" "$3"
  tail -c 20000 "$4" | escape
  printf '</failure></testcase>\n'
}
: >"$work/summary"
{
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<testsuites>\n<testsuite name="%s">\n' "$mode"
  while IFS="$(printf '\t')" read -r suite test result; do
    if [ "$result" = ok ]; then
      cases=$((cases + 1))
      printf '<testcase classname="%s" name="%s"/>\n' "$suite" "$(printf '%s' "$test" | escape)"
    else
      awk -v n="$test" 'p && (/^---- / || /^failures:$/) { exit } index($0, "---- " n " ") == 1 { p = 1 } p' "$work/$suite.out" >"$work/case"
      failing "$suite" "$(printf '%s' "$test" | escape)" "test failed" "$work/case"
    fi
  done <"$work/results"
  if [ "$mode" = new ]; then
    for test in $(awk '/^#\[test\]/ { t = 1; next } t && /^fn / { sub(/^fn /, ""); sub(/\(.*/, ""); print; t = 0 }' "$tests"); do
      cut -f2 "$work/results" | grep -qxF "$test" || failing "$name" "$test" "not run" "$log"
    done
  fi
  if { [ "$status" -ne 0 ] && [ "$failed" -eq 0 ]; } || [ "$cases" -eq 0 ]; then
    failing harness "runner_exit" "the runner failed with $status" "$log"
  fi
  printf '</testsuite>\n</testsuites>\n'
} >"$out"
[ "$failed" -eq 0 ] || [ "$status" -ne 0 ] || status=1
[ -s "$out" ] || exit 3
[ "$status" -eq 0 ] || grep -vE '^test .* \.\.\. ok$|^ +(Compiling|Fresh) ' "$log" | tail -n 200
cat "$work/summary"
echo "test.sh $mode: exit $status, $cases cases, $failed failed, report $out"
exit "$status"
}
main "$@"
