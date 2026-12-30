import ast
import os
import subprocess
import sys
import tempfile

import pytest

pytestmark = pytest.mark.skipif(sys.platform == "win32", reason="Unix commands")

WITHOUT_THREADS = "$THREAD_SUBPROCS = False\n"
WITH_FAILING_ALIASES = "aliases['false'] = aliases['ls'] = lambda: 1\n"
NO_LOST_EXIT_STATUS = (WITHOUT_THREADS, WITH_FAILING_ALIASES)
CATCH = """
import subprocess
try:
    {}
except subprocess.CalledProcessError:
    seen.append('raised')
"""
REPEATED = """
import subprocess
def outcome(run):
    try:
        return run()
    except subprocess.CalledProcessError:
        return 'raised'
for _ in range(30):
    seen.append(outcome(lambda: $(false || echo b)))
    seen.append(outcome(lambda: $(false && echo b)))
    seen.append(outcome(lambda: $(ls /nono; echo b)))
"""


@pytest.fixture
def run_xonsh(tmp_path):
    def run(script):
        env = {k: v for k, v in os.environ.items() if not k.startswith("XONSH")}
        setup = "seen = []\naliases['show'] = lambda args: seen.append(args)\n"
        result = subprocess.run(
            [sys.executable, "-m", "xonsh", "--no-rc", "-c"]
            + [setup + script + "\nprint('<seen>', seen)"],
            cwd=tempfile.mkdtemp(dir=tmp_path),
            env=env | {"HOME": str(tmp_path), "TERM": "dumb"},
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=100,
        )
        printed, mark, values = result.stdout.rpartition("<seen>")
        assert mark, result.stderr
        return printed, ast.literal_eval(values.strip())

    return run


@pytest.fixture
def recorded(run_xonsh):
    return lambda script: run_xonsh(script)[1]


@pytest.fixture
def check(recorded):
    def run(cases, setups=("",)):
        for setup in setups:
            script = setup + "\n" + "\n".join(f"seen.append({c})" for c in cases)
            assert dict(zip(cases, recorded(script), strict=True)) == cases

    return run


def test_semicolon_returns_the_output_of_every_command(check):
    check({"$(echo a; echo b)": "a\nb\n", "$(echo a;echo b ; echo c)": "a\nb\nc\n"})


def test_semicolon_at_the_end_is_fine(check):
    check(
        {
            "$(echo a; echo b;)": "a\nb\n",
            "$(echo a;)": "a",
            "$(echo a && echo b ; )": "a\nb\n",
        }
    )


def test_double_ampersand_returns_the_output_of_every_command(check):
    check({"$(echo a && echo b)": "a\nb\n", "$(echo a&&echo b && echo c)": "a\nb\nc\n"})


def test_and_word_returns_the_output_of_every_command(check):
    check({"$(echo a and echo b)": "a\nb\n", "$(echo a and true and echo b)": "a\nb\n"})


def test_double_bar_runs_the_next_command_only_after_a_failure(check):
    cases = {
        "$(false || echo b)": "b",
        "$(true || echo b)": "",
        "$(ls /no || echo b)": "b",
    }
    check(cases, setups=NO_LOST_EXIT_STATUS)


def test_or_word_runs_the_next_command_only_after_a_failure(check):
    cases = {"$(false or false or echo c)": "c", "$(echo a or echo b or echo c)": "a"}
    check(cases, setups=NO_LOST_EXIT_STATUS)


def test_output_that_ends_up_on_one_line_reads_as_one_line(check):
    check({"$(printf a; printf b)": "ab", "$(printf a; echo b)": "ab"})
    check({"$(printf a && echo b)": "ab", "$(printf 'a\\n\\n'; printf b)": "a\n\nb"})


def test_list_lines_format_splits_the_whole_output(check):
    cases = {
        "$(printf a; printf b)": ["ab"],
        "$(printf a; echo b)": ["ab"],
        "$(echo a && echo b)": ["a", "b"],
        "$(true || echo b)": [],
    }
    check(cases, setups=["$XONSH_SUBPROC_OUTPUT_FORMAT = 'list_lines'"])


def test_lines_end_between_commands_as_they_do_within_one(check):
    form_feed, vertical_tab = "$(printf 'a\\f'; echo b)", "$(printf 'a\\v' && echo b)"
    check({form_feed: "a\x0cb\n", vertical_tab: "a\x0bb\n"})
    check(
        {form_feed: ["a\x0c", "b"], vertical_tab: ["a\x0b", "b"]},
        setups=["$XONSH_SUBPROC_OUTPUT_FORMAT = 'list_lines'"],
    )


def test_semicolon_separates_groups_of_and_or_or(check):
    cases = {
        "$(echo a && echo b; echo c)": "a\nb\nc\n",
        "$(true || echo a; echo b)": "b",
        "$(echo a; false || echo b; echo c)": "a\nb\nc\n",
        "$(false || echo b; echo c)": "b\nc\n",
    }
    check(cases, setups=NO_LOST_EXIT_STATUS)


def test_outer_echo_prints_every_captured_line(run_xonsh):
    for line in ("echo $(echo a and echo b)", "echo $(echo a; echo b)"):
        printed, _ = run_xonsh(line)
        assert printed.rstrip("\n") == "a\nb"


def test_brackets_are_one_argument_among_others(recorded):
    script = "show x $(echo a; echo b) y\nshow pre-$(printf b && printf c)-post"
    assert recorded(script) == [["x", "a\nb\n", "y"], ["pre-bc-post"]]


def test_line_goes_on_after_the_brackets(recorded):
    script = """
show $(echo a; echo b); show c
show $(echo a and echo b) and show d
show $(false || echo e) && show $(printf f; printf g) ; show h
"""
    first, second = [["a\nb\n"], ["c"]], [["a\nb\n"], ["d"]]
    for mode in NO_LOST_EXIT_STATUS:
        assert recorded(mode + script) == first + second + [["e"], ["fg"], ["h"]]


def test_brackets_nest(check):
    check({"$(echo $(printf a; printf b) && echo c)": "ab\nc\n"})
    check({"$(echo x; echo $(false || echo y))": "x\ny\n"}, setups=NO_LOST_EXIT_STATUS)


def test_and_stops_at_a_failure_and_raises(recorded):
    script = CATCH.format("x = $(false && touch ran)") + "seen.append(p'ran'.exists())"
    for mode in NO_LOST_EXIT_STATUS:
        assert recorded(mode + script) == ["raised", False]


def test_semicolon_stops_at_a_failure_and_raises(recorded):
    end = "seen.extend([p'first'.exists(), p'ran'.exists()])"
    for failing in ("ls /nono", "false", "false && echo a", "false || false"):
        script = CATCH.format(f"x = $(touch first; {failing}; touch ran)")
        for mode in NO_LOST_EXIT_STATUS:
            assert recorded(mode + script + end) == ["raised", True, False]


def test_failure_of_the_last_command_raises(recorded):
    commands = ["touch ran; false", "touch ran && false", "false || false", "false"]
    commands.append("@error_raise false || echo b")
    script = "".join(CATCH.format(f"x = $({c})") for c in commands)
    for mode in NO_LOST_EXIT_STATUS:
        seen = recorded(mode + script + "seen.append(p'ran'.exists())")
        assert seen == ["raised"] * len(commands) + [True]


def test_failures_are_noticed_every_time(recorded):
    for mode in NO_LOST_EXIT_STATUS:
        assert recorded(mode + REPEATED) == ["b", "raised", "raised"] * 30


def test_real_commands_are_seen_to_fail_with_default_settings(recorded):
    seen = recorded(REPEATED)
    assert "b" in seen[::3]
    assert "raised" in seen[1::3]
    assert "raised" in seen[2::3]


def test_failure_inside_an_argument_stops_the_outer_command(recorded):
    script = CATCH.format("show $(echo a; false; echo b)") + "show $(echo a; echo b)"
    for mode in NO_LOST_EXIT_STATUS:
        assert recorded(mode + script) == ["raised", ["a\nb\n"]]


def test_failure_inside_can_be_rescued_outside(recorded):
    script = "$(false && echo a) || show b\nshow $(echo c; echo d)"
    for mode in NO_LOST_EXIT_STATUS:
        assert recorded(mode + script) == [["b"], ["c\nd\n"]]


def test_failure_without_raising_lets_the_semicolon_go_on(check):
    cases = {
        "$(false; echo b)": "b",
        "$(echo a; false)": "a",
        "$(echo a && false && echo c)": "a",
        "$(false && echo a; echo b)": "b",
    }
    check(
        cases,
        setups=[m + "$XONSH_SUBPROC_RAISE_ERROR = False" for m in NO_LOST_EXIT_STATUS],
    )


def test_error_ignore_lets_the_semicolon_go_on(check):
    cases = {
        "$(@error_ignore false; echo b)": "b",
        "$(echo a; @error_ignore false)": "a",
    }
    check(cases, setups=NO_LOST_EXIT_STATUS)


def test_session_aliases_work_inside(check):
    setup = "aliases['hi'] = lambda: print('hello')\naliases['yo'] = 'echo yo'"
    cases = {"$(hi; echo b)": "hello\nb\n", "$(yo && hi)": "yo\nhello\n"}
    check(cases, setups=[setup])


def test_only_the_result_of_the_alias_itself_counts(check):
    setup = """
def finds_nothing():
    found = bool(!(false))
    print('p')
def fails():
    worked = bool(!(true))
    return 1
aliases['finds_nothing'] = finds_nothing
aliases['fails'] = fails
"""
    cases = {
        "$(finds_nothing && echo b)": "p\nb\n",
        "$(finds_nothing; echo b)": "p\nb\n",
        "$(fails || echo b)": "b",
    }
    check(cases, setups=[setup])


def test_pipes_work_inside(check):
    check(
        {"$(echo a | cat; echo b)": "a\nb\n", "$(echo a && echo b | tr b c)": "a\nc\n"}
    )


def test_cd_counts_for_the_next_command(check):
    setup = "mkdir -p sub\ntouch sub/one.txt"
    check({"$(cd sub; echo $PWD).split('/')[-1]": "sub"}, setups=[setup])
    check({"$(cd sub && echo *.txt)": "one.txt"}, setups=[setup])


def test_arguments_are_evaluated_when_their_command_runs(recorded):
    script = """
def arg(name):
    seen.append(name)
    return name
show $(echo @(arg('a')) || echo @(arg('b')))
show $(touch made.zzz; echo *.zzz)
"""
    assert recorded(script) == ["a", ["a"], ["made.zzz"]]


def test_names_of_the_surrounding_scope_are_visible(recorded):
    script = """
class Box:
    name = 'n'
    out = $(echo @(name); echo @(name * 2))
def f(arg):
    return $(echo @(arg) && echo @(arg * 2))
seen += [Box.out, f('m')]
"""
    assert recorded(script) == ["n\nnn\n", "m\nmm\n"]


def test_brackets_work_anywhere_in_an_expression(check):
    check({"[s * 2 for s in $(echo a && echo b).split()]": ["aa", "bb"]})
    check({"len($(echo a; echo b))": 4, "f'<{$(printf a; printf b)}>'": "<ab>"})
    check({"!(echo $(printf a; printf b)).out": "ab"})


def test_variable_prefix_applies_to_its_own_command(check):
    check({"$($CHVAR=1 printenv CHVAR; $CHVAR=2 printenv CHVAR)": "1\n2\n"})
    check({"$($CHVAR=3 printenv CHVAR; echo @(${...}.get('CHVAR')))": "3\nNone\n"})


def test_quoted_separators_are_text(check):
    check({"$(echo 'a; b'; echo \"c && d\")": "a; b\nc && d\n"})
    check({"$(echo 'x or y' and echo z)": "x or y\nz\n"})


def test_raw_form_keeps_everything_after_the_mark(check):
    check({"$(echo! a && b; c)": "a && b; c"})
    check({"$(echo x; echo! a && b; c)": "x\na && b; c\n"})
    check({"$(echo x; echo!)": "x\n\n", "$(echo x && echo!)": "x\n\n"})


def test_subshell_still_works_alone_and_in_a_sequence(check):
    check(
        {"$((echo a; echo b))": "a\nb\n", "$((echo a; echo b) && echo c)": "a\nb\nc\n"}
    )


def test_other_brackets_still_take_one_command(recorded):
    script = """
![show a; b]
$[show a; b]
![show @$(echo a; b)]
seen += [!(echo a; b).out, $(echo a; echo b)]
for line in ['!(echo a && echo b)', '![echo a || echo b]', '$[echo a and echo b]',
             '![echo @$(echo a or echo b)]', '$(echo a and echo b)']:
    try:
        compilex(line)
        seen.append('fine')
    except SyntaxError:
        seen.append('syntax error')
"""
    expected = [["a;", "b"]] * 3 + ["a; b", "a\nb\n"] + ["syntax error"] * 4 + ["fine"]
    assert recorded(script) == expected
