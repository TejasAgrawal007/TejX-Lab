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
unset PIXI_ENVIRONMENT_NAME PIXI_IN_SHELL PIXI_PROJECT_ROOT PIXI_WORKSPACE_ROOT PIXI_HOME SOURCE_DATE_EPOCH
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
if [ -z "${HOME:-}" ] || ! [ -w "${HOME}" ]; then
  mkdir "$work/home"
  export HOME="$work/home"
fi
export TMPDIR="$work"
log="$work/run.log"
: >"$log"
pin=369d88956fac25582b62d0e9d69c62b03e726bfc
export GIT_OPTIONAL_LOCKS=0
changed=""
if git rev-parse -q --verify "$pin^{commit}" >/dev/null 2>&1; then
  changed="$({ git diff --name-only "$pin" -- .cargo rust-toolchain; git ls-files --others -- .cargo; } 2>/dev/null | tr '\n' ' ')"
fi
for f in /opt/cargo/config /opt/cargo/config.toml; do
  [ -e "$f" ] && changed="$changed$f "
done
shared_mod=shared_source_5e8c21fa
new_files="crates/pixi/tests/$shared_mod.rs"
exits="$(grep -rhoE 'process::(exit|abort)|\b_?exit\(|current_exe' crates/*/src --include='*.rs' | wc -l)"
[ "$exits" -le 17 ] || changed="${changed}process exits were added to the sources "
status=0
run() {
  local s suite="$1" left=$((570 - SECONDS))
  shift
  [ "$left" -gt 5 ] || left=5
  timeout -k 5 "$left" cargo test --locked --no-fail-fast "$@" >"$work/$suite.out" 2>"$work/$suite.err"
  s=$?
  cat "$work/$suite.err" "$work/$suite.out" >>"$log"
  [ "$s" -eq 0 ] || status=$s
  awk -v suite="$suite" '
    match($0, /^test .* \.\.\. (ok|FAILED|ignored)/) {
      name = substr($0, 6, RLENGTH - 5)
      res = name
      sub(/.* \.\.\. /, "", res)
      sub(/ \.\.\. (ok|FAILED|ignored)$/, "", name)
      sub(/ - should panic$/, "", name)
      part = suite
      if (suite == "base") part = name ~ /^(source_package|solve_group)_tests::/ ? "install" : "dispatcher"
      print part "\t" name "\t" res
    }
  ' "$work/$suite.out" >>"$work/results"
}
: >"$work/results"
before="$(cat $new_files test.sh 2>/dev/null | cksum)"
if [ -n "$changed" ]; then
  echo "not run, these differ from $pin: $changed" >>"$log"
  status=1
elif [ "$mode" = base ]; then
  run base -p pixi_command_dispatcher -p pixi --lib --test integration_rust -- \
    build:: build_backend_metadata:: cache:: cycle:: dev_source_metadata:: environment:: ephemeral_env:: errors:: file_fingerprint:: \
    input_globs:: input_snapshot:: installed_source_hints:: instantiate_backend_key:: offline:: reporter:: util:: \
    source_package_tests:: solve_group_tests:: --skip keys:: --skip build::dependencies:: \
    --skip install_reuses_git_source_artifact --skip locked_accepts_branch_build_source --skip quick_validate_rebuilds_changed_source --skip abbreviated_git_rev_build_source
else
  run "$shared_mod" -p pixi --test "$shared_mod"
fi
[ "$(cat $new_files test.sh 2>/dev/null | cksum)" = "$before" ] || changed="${changed}test files changed during the run"
xml_escape() {
  tr -d '\000-\010\013\014\016-\037' | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}
excerpt() {
  tail -c 20000 "$log" | xml_escape
}
[ -z "$changed" ] || : >"$work/results"
if [ "$mode" = new ]; then
  for file in $new_files; do
    awk -v suite="$(basename "$file" .rs)" '/^#\[(tokio::)?test\]/ { want = 1; next } want && /^#\[ignore\]/ { want = 0 } want && /^(async )?fn / { sub(/^(async )?fn /, ""); sub(/\(.*/, ""); print suite "\t" $0; want = 0 }' "$file"
  done | sort -u >"$work/want"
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
  while IFS="$(printf '\t')" read -r suite name res; do
    esc="$(printf '%s' "$name" | xml_escape)"
    case "$res" in
      ok)
        cases=$((cases + 1))
        printf '  <testcase classname="%s" name="%s"/>\n' "$suite" "$esc"
        ;;
      ignored) ;;
      *)
        failing "$suite" "$esc" "test failed"
        awk -v n="$name" 'p && (/^---- / || /^failures:$/) { exit } !p && index($0, "---- " n " ") == 1 { p = 1 } p { print }' "$work"/*.out | tail -c 20000 | xml_escape
        printf '</failure></testcase>\n'
        ;;
    esac
  done <"$work/results"
  while IFS="$(printf '\t')" read -r suite name; do
    cut -f1,2 "$work/results" | grep -qxF "$(printf '%s\t%s' "$suite" "$name")" && continue
    failing "$suite" "$name" "not run"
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
echo "test.sh $mode: exit $status, $cases cases, $failed failed, $SECONDS s, report $out"
exit "$status"
}
main "$@"
