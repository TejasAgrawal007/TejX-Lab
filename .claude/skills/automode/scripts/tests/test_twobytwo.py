"""Offline tests of rust-tests-lint.py and of twobytwo's lint and lock: python3 -m unittest automode/scripts/tests/test_twobytwo.py"""
import os
import subprocess
import sys
import tempfile
import time
import unittest

SCRIPTS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LINT = os.path.join(SCRIPTS, "rust-tests-lint.py")
SHELL = '#!/usr/bin/env bash\nunset SOURCE_DATE_EPOCH\ncargo test --locked\n'


def patch(**files):
    out = ""
    for name, text in files.items():
        name = {"test_sh": "test.sh", "rust": "crates/a/tests/new_1.rs", "python": "tests/test_new.py"}[name]
        lines = text.splitlines()
        out += f"diff --git a/{name} b/{name}\nnew file mode 100644\n--- /dev/null\n+++ b/{name}\n@@ -0,0 +1,{len(lines)} @@\n"
        out += "".join(f"+{line}\n" for line in lines)
    return out


class Lint(unittest.TestCase):
    def lint(self, **files):
        with tempfile.NamedTemporaryFile("w", suffix=".patch") as file:
            file.write(patch(**files)); file.flush()
            run = subprocess.run([sys.executable, LINT, file.name], capture_output=True, text=True)
        return run.returncode, run.stdout

    def test_a_bare_macro_fails_with_its_line(self):
        code, out = self.lint(rust='fn a() {\n    let x = format!("{}", 1);\n}\n', test_sh=SHELL)
        self.assertEqual(code, 1)
        self.assertIn("crates/a/tests/new_1.rs:2: format! needs its full path, ::std::format!", out)

    def test_full_paths_comments_strings_and_other_macros_pass(self):
        code, out = self.lint(rust='// assert!(x)\nfn a() {\n    ::std::assert_eq!(1, 1);\n    ::insta::assert_snapshot!(1);\n    let a = "vec![1] \\" panic!()";\n'
                                   '    let b = r#"write!(\n    env!("X"))"#;\n    json!({});\n    a.is_vec();\n}\n', test_sh=SHELL)
        self.assertEqual((code, out), (0, ""))

    def test_every_bare_macro_is_counted(self):
        code, out = self.lint(rust="".join(f"fn f{i}() {{ panic!() }}\n" for i in range(25)), test_sh=SHELL)
        self.assertEqual(code, 1)
        self.assertIn("and 5 more", out)

    def test_the_runner(self):
        code, out = self.lint(rust="fn a() {}\n", test_sh="cargo test\n")
        self.assertEqual(code, 0)
        self.assertIn("WARN test.sh: does not unset SOURCE_DATE_EPOCH", out)
        code, out = self.lint(rust="fn a() {}\n", test_sh=SHELL + "echo $CARGO_HOME\n")
        self.assertEqual(code, 1)
        self.assertIn("names CARGO_HOME", out)

    def test_other_languages_are_left_alone(self):
        self.assertEqual(self.lint(python="assert!(1)\n", test_sh="cargo test\n"), (0, ""))


class Gate(unittest.TestCase):
    """twobytwo on a repository whose test.sh needs no compiler."""

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.home = os.path.realpath(self.folder.name)
        self.sh("git init -q repo && cd repo && git config user.email a@b.c && git config user.name n && echo 0 > state && git add -A && git commit -qm pin")
        self.pin = self.sh("git -C repo rev-parse HEAD").strip()
        os.mkdir(os.path.join(self.home, "deliverables"))
        self.write("deliverables/solution.patch", "diff --git a/state b/state\n--- a/state\n+++ b/state\n@@ -1 +1 @@\n-0\n+1\n")
        self.tests()

    def tearDown(self):
        self.folder.cleanup()

    def write(self, name, text):
        with open(os.path.join(self.home, name), "w") as file:
            file.write(text)

    def tests(self, rust="fn a() {}\n", wait="0"):
        self.write("deliverables/test.patch", patch(rust=rust, test_sh=f"""#!/usr/bin/env bash
sleep {wait}
[ "$3" = base ] || grep -q 1 state || fail='<failure/>'
echo "<testsuites><testsuite><testcase classname='c' name='$3'>$fail</testcase></testsuite></testsuites>" > "$2"
"""))

    def env(self):
        return {**os.environ, "TMPDIR": self.home, "HOME": self.home, "OLYMPUS_NO_SELFSYNC": "1", "OLYMPUS_NO_UPSTREAM_NOTICE": "1", "OLYMPUS_COLLECT": "0"}

    def sh(self, command):
        return subprocess.run(command, shell=True, cwd=self.home, check=True, capture_output=True, text=True).stdout

    def gate(self, start=subprocess.run, **more):
        return start(["bash", os.path.join(SCRIPTS, "olympus.sh"), "twobytwo", self.pin], cwd=self.home, env=self.env(),
                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, **more)

    def stamp(self):
        return os.path.exists(os.path.join(self.home, "fp/twobytwo.stamp"))

    def test_a_clean_pair_gets_its_stamp(self):
        run = self.gate()
        self.assertEqual(run.returncode, 0, run.stdout)
        self.assertTrue(self.stamp())

    def test_a_bare_macro_stops_the_gate_and_takes_the_stamp_away(self):
        self.gate()
        self.tests(rust="fn a() { panic!() }\n")
        run = self.gate()
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("panic! needs its full path", run.stdout)
        self.assertFalse(self.stamp())

    def test_a_second_gate_is_refused_while_the_first_one_or_its_children_run(self):
        self.tests(wait="3")
        first = self.gate(subprocess.Popen)
        for line in first.stdout:
            if "test.patch alone" in line:
                break
        time.sleep(.5)
        self.assertIn("another gate is still running", self.gate().stdout)
        first.kill()
        self.assertIn("another gate is still running", self.gate().stdout)
        first.stdout.close(); first.wait()
        time.sleep(3.5)
        self.tests()
        self.assertEqual(self.gate().returncode, 0)


if __name__ == "__main__":
    unittest.main()
