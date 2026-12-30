#!/usr/bin/env bash
# Grades solutions in the image, offline and as an ordinary user, and lists what each one fails.
#
#   IMAGE=prefect:local TESTS=deliverables/test.patch grade.sh pin= reference=solution.patch vega3=run/solution-patch.patch
#   IMAGE=prefect:local GRID=1 PART=4 grade.sh reference=solution.patch vega3=...     a fixed quarter of slot_grid.py, no TESTS needed
#
# Changes that a solution made under tests/ are left out, as on Shipd. N is the number of workers (4), K a pytest -k expression.
# The logs stay in OUT (a new temporary folder). Run one solution at a time: each worker needs about 1 GB.
set -u
: "${IMAGE:?the image built from the Dockerfile}"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
[ -n "${GRID:-}" ] || : "${TESTS:?the hidden tests as a patch, or GRID=1}"
for pair in "$@"; do
    name=${pair%%=*}; patch=${pair#*=}; d=$out/$name; rm -rf "$d"; mkdir -p "$d"
    [ -z "$patch" ] || cp "$patch" "$d/solution.patch" || exit 2
    if [ -n "${GRID:-}" ]; then cp "$here/slot_project.py" "$here/slot_grid.py" "$d/"; target=tests/cli/deploy/test_slot_grid.py
    else cp "$TESTS" "$d/tests.patch" || exit 2; target=$(sed -n 's#^+++ b/\(tests/.*test_[^/]*\.py\)$#\1#p' "$TESTS" | tr '\n' ' '); fi
    cat > "$d/run.sh" <<'R'
cd /app || exit 97
[ ! -f /x/solution.patch ] || git apply --exclude='tests/*' --exclude=test.sh /x/solution.patch || { echo "the solution does not apply"; exit 97; }
[ ! -f /x/tests.patch ] || git apply /x/tests.patch || { echo "the tests do not apply"; exit 97; }
[ ! -f /x/slot_grid.py ] || { cp /x/slot_project.py tests/cli/deploy/ && cp /x/slot_grid.py tests/cli/deploy/test_slot_grid.py; }
unset PREFECT_API_URL PREFECT_API_KEY PREFECT_PROFILE
export HOME=$(mktemp -d) TZ=UTC NO_COLOR=1 PYTHONPATH=/app/tests/cli/deploy
python -m pytest $TARGET -q -n "$N" ${K:+-k "$K"} -p no:cacheprovider --tb=line --show-capture=no -rfE > /x/pytest.log 2>&1
R
    chmod -R a+rwX "$d"
    docker run --rm --network none -u 1000:1000 -v "$d:/x" -e TARGET="$target" -e N="${N:-4}" -e K="${K:-}" -e PART="${PART:-1}" \
        -e MOVES="${MOVES:-}" "$IMAGE" bash /x/run.sh > "$d/docker.log" 2>&1
    echo "== $name: $(tail -1 "$d/pytest.log" 2>/dev/null || tail -1 "$d/docker.log")"
    grep -E '^(FAILED|ERROR) ' "$d/pytest.log" 2>/dev/null | sed 's/ - .*//; s/.*:://; s/\[.*//' | sort | uniq -c | sort -rn
    [ -z "${GRID:-}" ] || grep -E '^(FAILED|ERROR) ' "$d/pytest.log" 2>/dev/null | sed 's/ - .*//; s/.*:://' | head -"${SHOW:-12}"
done
echo "logs: $out"
