#!/usr/bin/env bash
# repeatone.sh - cmd_repeat's BAD line for an arm whose patch did not apply in --image mode (_repeat_apply_note in
# olympus.sh), with _replay_run and docker stubbed. Usage: repeatone.sh [<olympus.sh>]. Exit 1 on any mismatch.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); OS="${1:-$HERE/../olympus.sh}"; fail=0; n=0
ws=$(mktemp -d "${TMPDIR:-/tmp}/repeatone.XXXXXX"); mkdir -p "$ws/deliverables" "$ws/bin"
printf 'diff --git a/t_test.go b/t_test.go\n--- a/t_test.go\n+++ b/t_test.go\n@@ -1 +1 @@\n-a\n+b\n' > "$ws/deliverables/test.patch"
printf 'diff --git a/t.go b/t.go\n--- a/t.go\n+++ b/t.go\n@@ -1 +1 @@\n-a\n+b\n' > "$ws/deliverables/solution.patch"
fn=$(awk '/^cmd_repeat\(\) \{/{f=1} f{print} f && /^\}/{exit}' "$OS")
[ -n "$fn" ] || { echo "FAIL cmd_repeat not found"; exit 1; }
eval "$fn"
_fp_need() { :; }; info() { echo "INFO $*"; }; warn() { echo "WARN $*"; }; die() { echo "DIE $*"; exit 2; }
sha16() { sha256sum "$1" | cut -c1-16; }
# the uid4242 arm fails at test-patch apply; every other arm conforms (the pin all red)
_replay_run() {
  if [ "${OLYMPUS_DOCKER_UID:-}" = 4242:4242 ]; then printf 'test-patch\t0\t0\t-\t-\t-\n'
  elif [ -z "$2" ]; then printf 'ok\t3\t3\ta,b,c\t-\t-\n'; else printf 'ok\t3\t0\t-\t-\t-\n'; fi
}
docker() { echo "docker $*" >> "$ws/docker.calls"; [ -n "${STAT:-}" ] && { echo "$STAT"; return 0; }; return 1; }
check() {  # <label> <STAT or ""> <wanted substring | !substring>...
  local label="$1"; STAT="$2"; shift 2; n=$((n+1)); rm -f "$ws/docker.calls"
  local out; out=$(cd "$ws" && cmd_repeat abc123 --image local/x:pin 2>&1)
  for w in "$@"; do
    case "$w" in
      !*) case "$out" in *"${w#!}"*) echo "FAIL $label: not wanted [${w#!}]"; printf '%s\n' "$out" | sed 's/^/      /'; fail=1; return ;; esac ;;
      *)  case "$out" in *"$w"*) ;; *) echo "FAIL $label: wanted [$w]"; printf '%s\n' "$out" | sed 's/^/      /'; fail=1; return ;; esac ;;
    esac
  done
  echo "ok   $label"
}
check "uid 4242 cannot write /app (1000, 755): the BAD line names the cause and the remedy" "1000 1000 755" \
  "BAD     uid4242" "uid 4242 cannot write /app in local/x:pin (owner uid 1000, mode 755)" "the image, not the tests" \
  "printf 'FROM local/x:pin\nRUN chmod -R a+rwX /app\n' | docker build -t local/x:pin-rw -" "olympus.sh repeat abc123 --image local/x:pin-rw" "repeat: 9 run(s), 1 bad" "Every BAD row is a uid that cannot write /app" "!not deterministic"
check "a writable /app (a+rwX, 777): no note, the patch really does not apply" "1000 1000 777" "BAD     uid4242" "!cannot write /app" "!chmod -R a+rwX" "not deterministic, or a test does not test"
check "uid 4242 owns /app: no note" "4242 4242 755" "BAD     uid4242" "!cannot write /app"
check "/app not readable: the uid4242 row still names the likely cause, conditionally" "" "BAD     uid4242" "could not be read in local/x:pin" "chmod -R a+rwX /app"
check "stat output with a field missing: no crash, the conditional note" "1000 1000" "BAD     uid4242" "could not be read in local/x:pin" "repeat: 9 run(s), 1 bad"
check "the conforming rows print ok and no note" "1000 1000 755" "ok      reference-1" "ok      uid0" "!reference-1: uid"
rm -rf "$ws"
echo "repeatone: $n case(s), $([ $fail = 0 ] && echo ok || echo FAILED)"; exit $fail
