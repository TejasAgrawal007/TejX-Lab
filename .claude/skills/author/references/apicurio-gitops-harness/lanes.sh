#!/bin/bash
# Local lanes for an Apicurio Registry challenge: grade any solver patch the way the platform does.
#
#   lanes.sh warm                        build the pin once and keep its target folders (about 5 minutes)
#   lanes.sh tree NAME [SOLVER.patch]    a tree at the pin with the solver's patch, graded test files on top
#   lanes.sh run NAME PORT [new|base..]  run test.sh in that tree and print the red tests
#   lanes.sh round MODES NAME...         the same for many trees, two at a time, e.g. round "new base" ref v1 v2
#
# Set REPO (a clone that has the pin), PIN, TESTS (test.patch) and LANES (a scratch folder) first.
# Needs JDK 17 or later, Maven 3.9 and root (for a private /tmp/validate).
set -eu
: "${REPO:?}" "${PIN:?}" "${LANES:?}"
LANES=$(realpath -m "$LANES") REPO=$(realpath "$REPO")
mkdir -p "$LANES/out" "$LANES/home"

setup_home() {  # JGit reads the user's git config and fails on ssh commit signing, so the tests get a clean home
    ln -sfn "$HOME/.m2" "$LANES/home/.m2"
    printf '[user]\n\tname = dev\n\temail = dev@localhost\n' > "$LANES/home/.gitconfig"
}

warm() {
    mkdir -p ~/.m2
    [ -f ~/.m2/settings.xml ] || echo '<settings><mirrors><mirror><id>eclipse-to-central</id><mirrorOf>jgit-repository</mirrorOf><url>https://repo.maven.apache.org/maven2</url></mirror></mirrors></settings>' > ~/.m2/settings.xml
    [ -d "$LANES/warm" ] || git -C "$REPO" worktree add -q --detach "$LANES/warm" "$PIN"
    cd "$LANES/warm"
    mvn -B -ntp -Pexternal-repos -Dlocal -pl app -am install -DskipTests > "$LANES/out/warm.log" 2>&1
    quarkus=$(grep -oPm1 '(?<=<quarkus.version>)[^<]+' pom.xml)
    mvn -B -ntp -Dlocal -pl app "io.quarkus:quarkus-maven-plugin:$quarkus:go-offline" >> "$LANES/out/warm.log" 2>&1
    find ~/.m2 -name _remote.repositories -delete
    echo "warm: $(git status --short --ignored | grep -c 'target/$') target folders"
}

tree() {
    name=$1 patch=${2:--} dir=$LANES/$1
    [ "$patch" = - ] || patch=$(realpath "$patch")
    tests=$(realpath "${TESTS:?}")
    [ ! -d "$dir" ] || git -C "$REPO" worktree remove --force "$dir"
    git -C "$REPO" worktree add -q --detach "$dir" "$PIN"
    (cd "$LANES/warm" && git status --short --ignored | awk '/^!!.*target\/$/{print $2}') | while read -r m; do
        mkdir -p "$dir/$(dirname "$m")"; cp -r "$LANES/warm/$m" "$dir/$m"
    done
    rm -rf "$dir/app/target/quarkus" "$dir/app/target/surefire-reports"
    cd "$dir"
    [ "$patch" = - ] || git apply "$patch"
    # The grader restores every test file that exists at the pin and keeps the ones the solver added.
    git ls-tree -r --name-only "$PIN" | grep '/src/test/' | tr '\n' '\0' | xargs -0 git checkout -q "$PIN" --
    git apply "$tests"
    echo "$name: $(git status --short | grep -c 'src/main/') production files changed"
}

run() {
    name=$1 port=$2; shift 2
    setup_home; mkdir -p "$LANES/validate-$name" /tmp/validate
    export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Duser.home=$LANES/home" TZ=UTC
    export MAVEN_ARGS=-Dsurefire.maxHeap=2g QUARKUS_HTTP_TEST_PORT=$port
    for mode in "${@:-new}"; do
        out=$LANES/out/$name-$mode; rm -f "$out.xml"
        # Dry runs share /tmp/validate, and two JVMs adopt each other's requests there: give each lane its own.
        unshare -m bash -c 'mount --bind "$1" /tmp/validate && cd "$2" && ./test.sh --output_path "$3" "$4"' - \
            "$LANES/validate-$name" "$LANES/$name" "$out.xml" "$mode" > "$out.log" 2>&1 || true
        python3 - "$name" "$mode" "$out.xml" <<'PY'
import os, sys, xml.etree.ElementTree as ET
name, mode, path = sys.argv[1:]
if not os.path.exists(path):
    sys.exit(f"{name} {mode}: NO REPORT, read {path[:-4]}.log")
cases = ET.parse(path).getroot().findall(".//testcase")
red = [case for case in cases if case.find("failure") is not None or case.find("error") is not None]
print(f"{name} {mode}: {len(cases) - len(red)}/{len(cases)} green")
for case in red:
    problem = case.find("failure") if case.find("failure") is not None else case.find("error")
    print("   RED", case.get("name"), "|", " ".join((problem.get("message") or "").split())[-160:])
PY
    done
}

round() {  # never more than two at once: three cold builds on four cores pass the runner's own time limit
    modes=$1; shift
    while [ $# -gt 0 ]; do
        "$0" run "$1" 8181 $modes & 
        [ $# -lt 2 ] || "$0" run "$2" 8281 $modes &
        wait; shift $(( $# < 2 ? 1 : 2 ))
    done
}

cmd=${1:?warm, tree, run or round}; shift
case "$cmd" in warm|tree|run|round) "$cmd" "$@" ;; *) exit 2 ;; esac
