#!/usr/bin/env bash
# no_task.sh NAME=PROGRAM ...   a wrong value of a new option of `pixi run`, in every way that the command can end without a task
# All five Claude solvers of the first cohorts checked the name only where a task runs. For another option change FLAG, GOOD and BAD.
FLAG=${FLAG:---var}; GOOD=${GOOD:-profile=a}; BAD=${BAD:-profil=a}
HEAD='[workspace]
name = "a"
channels = []
platforms = ["linux-64"]'
for one in "$@"; do
    d=$(mktemp -d); p=${one#*=}; mkdir -p "$d/home" "$d/two" "$d/none" "$d/empty"; echo "== ${one%%=*}"
    r() { printf '%-46s' "$*"; HOME=$d/home NO_COLOR=1 PIXI_HOME=$d/home/p timeout 20 "$p" run "$@" >"$d/out" 2>"$d/err" </dev/null; echo "exit $? | $(head -c 60 "$d/out" | tr '\n' '|') | $(grep -oE '×.*' "$d/err" | head -1 | cut -c1-80)"; }
    cd "$d/two" || exit 2     # two environments have the task, so a name has to be chosen
    printf '%s\n' "$HEAD" '[vars]' 'profile = "x"' '[tasks]' 'show = "echo {{ profile }}"' '[feature.f.tasks]' 'show = "echo f {{ profile }}"' '[environments]' 'f1 = ["f"]' 'f2 = ["f"]' > pixi.toml
    r; r $FLAG $GOOD; r $FLAG $BAD; r -e f1 $FLAG $BAD; r --list $FLAG $BAD; r --dry-run $FLAG $BAD show; r $FLAG $BAD no-such-task
    r $FLAG $BAD show; r $FLAG $BAD --skip-deps show; r $FLAG $BAD --templated echo x; r $FLAG $BAD -x echo x; r $FLAG $GOOD $FLAG $BAD
    cd "$d/none" || exit 2; printf '%s\n' "$HEAD" '[tasks]' 'show = "echo hi"' > pixi.toml; r $FLAG $BAD; r $FLAG $BAD show      # no table
    cd "$d/empty" || exit 2; printf '%s\n' "$HEAD" '[vars]' 'profile = "x"' > pixi.toml; r; r $FLAG $BAD; r $FLAG $GOOD               # no task
    cd /; rm -rf "$d"
done
