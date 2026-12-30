#!/usr/bin/env bash
main() {
set -uo pipefail
mode=
out=
while (( $# )); do
  case "$1" in
    --output_path) out=${2:-}; shift ;;
    --output_path=*) out=${1#*=} ;;
    base|new) mode=$1 ;;
  esac
  shift
done
[[ -n $mode ]] || { echo "usage: test.sh base|new --output_path FILE"; exit 2; }
cd -- "$(dirname -- "${BASH_SOURCE[0]}")" || exit 2
out=${out:-test-results-$mode.xml}
[[ $out = /* ]] || out=$PWD/$out
mkdir -p -- "$(dirname -- "$out")"
rm -f -- "$out"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin" "$work/tmp"
go=/usr/local/go/bin/go
export GOMODCACHE=$("$go" env GOMODCACHE) GOCACHE=$work/cache GOENV=off GOWORK=off GOFLAGS=-buildvcs=false GOTOOLCHAIN=local GOPROXY=off CGO_ENABLED=0
export PATH=$work/bin:/usr/local/go/bin:/usr/bin:/bin HOME=$work TMPDIR=$work/tmp TZ=UTC LC_ALL=C.UTF-8
unset GOROOT MLRRC MLR_ALWAYS_COLOR
new=test/input_by_name_7b3e19c4
status=0
run() {
  timeout -k 5 $((SECONDS < 550 ? 560 - SECONDS : 10)) "$@" </dev/null >>"$work/log" 2>&1 || status=$?
}
if [[ $mode = new ]]; then
  sed -n "s#^func \(Test[A-Za-z]*\)(t \*testing.T).*#$new \1#p" "$new"/*_7b3e19c4_test.go >"$work/names"
  run "$go" test -count=1 -v -timeout 5m "./$new"
else
  units=(cli climain input output lib transformers transformers/utils terminals/help)
  cases=(cli-mlrrc-profiles dsl-{flatten-unflatten,redirects} globbing verb-{flatten-unflatten,head-early-out,join,join-mixed-format,skip-trivial-records,split,tee})
  cases+=(io-{barred-pprint,dkvpx,format-conversion-keystroke-savers,gen,het-csv-input,implicit-header-csv-input,in-place-processing,ixs-regex,json-io})
  cases+=(io-{jsonl-io,lf-crlf-and-autodetect,markdown,multi,multi-character-ixs,pprint,rfc-csv,separator-aliases,spec-tsv,utf8-bom,yaml-io})
  printf 'cases %s\n' "${cases[@]}" >"$work/names"
  grep -oE '^func Test\w+' $(printf 'pkg/%s/*_test.go ' "${units[@]}") | sed -E 's#^(.*)/[^/]*:func #\1 #' | sort -u >>"$work/names"
  run "$go" build -o "$work/bin/mlr" ./cmd/mlr
  run "$go" test -count=1 -v -timeout 5m "${units[@]/#/./pkg/}"
  run mlr regtest "${cases[@]/#/test/cases/}"
fi
sed -nE -e 's#^--- (PASS|FAIL|SKIP): (Test[^ ]*) .*#\1 \2#p' -e 's#^(ok|FAIL)[ \t]+github.com/johnkerl/miller/v6/([^ \t]+).*#END \2#p' -e 's#^(PASS|FAIL) test/cases/([^/ ]+)$#\1 cases \2#p' "$work/log" |
  awk '$1 == "END" { for (name in result) print $2, name, result[name]; split("", result); next } NF == 3 { print $2, $3, $1; next } { result[$2] = $1 }' >"$work/results"
tail -n 200 "$work/log" | tail -c 20000 | tr -d '\000-\010\013\014\016-\037' | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' >"$work/tail"
awk -v mode="$mode" -v status="$status" -v tail="$work/tail" -v summary="$work/summary" '
  function fail(suite, name, why) {
    printf "<testcase classname=\"%s\" name=\"%s\"><failure message=\"%s\">", suite, name, why
    while ((getline line < tail) > 0) print line
    close(tail)
    print "</failure></testcase>"
    print "FAILED " suite "::" name " - " why > summary
    failed++
  }
  BEGIN { print "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<testsuites><testsuite name=\"" mode "\">" }
  FNR == NR { result[$1 " " $2] = $3; next }
  result[$0] == "PASS" { print "<testcase classname=\"" $1 "\" name=\"" $2 "\"/>"; next }
  { fail($1, $2, result[$0] == "" ? "did not run" : "failed") }
  END { if (status != 0 && !failed) fail("harness", "run", "exit " status); print "</testsuite></testsuites>" }
' "$work/results" "$work/names" >"$out"
[[ -s $out ]] || { echo "no report at $out"; exit 3; }
if [[ -s $work/summary ]]; then
  (( status )) || status=1
  tail -n 150 "$work/log"
  cat "$work/summary"
fi
echo "test.sh $mode: $(wc -l <"$work/names") cases, exit $status"
exit "$status"
}
main "$@"
