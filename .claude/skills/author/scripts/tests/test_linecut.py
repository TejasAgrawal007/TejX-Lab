"""Offline tests of linecut.py: python3 -m unittest author/scripts/tests/test_linecut.py"""
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "linecut.py")
spec = importlib.util.spec_from_file_location("linecut", SCRIPT)
linecut = importlib.util.module_from_spec(spec)
spec.loader.exec_module(linecut)

REFERENCE = """def price(items, vip=False):
    total = sum(items)
    if vip:
        total -= 1
    total = max(total, 0)
    return total
"""
CHECK = "import shop\nassert shop.price([2, 3]) == 5\nassert shop.price([2, 3], vip=True) == 4\n"


class Linecut(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.tree = os.path.join(self.folder.name, "tree")
        os.mkdir(self.tree)
        self.write("shop.py", "def price(items):\n    return sum(items)\n")
        self.sh("git init -q . && git config user.email a@b.c && git config user.name n && git add -A && git commit -qm pin")
        self.write("shop.py", REFERENCE)
        self.write("tests/check.py", CHECK)
        self.write("extra.py", "LIMIT = 3\n")

    def tearDown(self):
        self.folder.cleanup()

    def sh(self, command):
        return subprocess.run(command, shell=True, cwd=self.tree, check=True, capture_output=True, text=True).stdout

    def write(self, name, text):
        path = os.path.join(self.tree, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as file:
            file.write(text)

    def run_it(self, *more, test="PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=. python3 tests/check.py"):
        return subprocess.run([sys.executable, SCRIPT, self.tree, "--test", test, *more], capture_output=True, text=True)

    def test_reports_only_what_the_tests_miss_and_leaves_the_tree_alone(self):
        before = self.sh("git status --porcelain")
        result = self.run_it("--build", "python3 -m py_compile shop.py extra.py")
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(lines[:-1], ["extra.py:1  LIMIT = 3", "shop.py:5  total = max(total, 0)"])
        self.assertIn("2 SURVIVED", lines[-1])
        self.assertIn("1 does not build", lines[-1])  # an `if` without its body
        self.assertEqual(self.sh("git status --porcelain"), before)
        with open(os.path.join(self.tree, "shop.py")) as file:
            self.assertEqual(file.read(), REFERENCE)

    def test_only_part_and_test_files(self):
        self.assertIn("LIMIT", self.run_it("--only", "extra").stdout)
        self.assertNotIn("max(total", self.run_it("--only", "extra").stdout)
        both = self.run_it("--part", "0/2").stdout + self.run_it("--part", "1/2").stdout
        self.assertIn("LIMIT", both)
        self.assertIn("max(total", both)
        self.assertNotIn("tests/check.py", both)

    def test_a_tree_that_fails_untouched_is_refused(self):
        result = self.run_it(test="false")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("nothing measured", result.stderr)

    def test_a_hang_counts_as_caught(self):
        self.write("shop.py", "def price(items, vip=False):\n    n = len(items)\n    while n:\n        n -= 1\n    return sum(items) - bool(vip)\n")
        result = self.run_it("--only", "shop", "--timeout", "3")
        self.assertNotIn("n -= 1", result.stdout)

    def test_conditions_in_four_languages(self):
        for path, line, want in (
            ("a.go", "\tif err := f(); err != nil {", "\tif err := f(); !(err != nil) {"),
            ("a.go", "\t} else if a || b {", "\t} else if !(a || b) {"),
            ("a.ts", "  if (a && b) {", "  if (!(a && b)) {"),
            ("a.rs", "    if x.is_empty() {", "    if !(x.is_empty()) {"),
            ("a.py", "    elif a or b:", "    elif not (a or b):"),
        ):
            self.assertEqual(linecut.change(path, line), (want, True))

    def test_lines_that_teach_nothing(self):
        for path, line in (("a.go", "// note"), ("a.go", "}"), ("a.go", "\t} else {"), ("a.go", "func f() {"), ("a.rs", "if let Some(x) = y {"), ("a.py", "    # note"), ("a.go", "import ("), ("a.ts", "export function f() {"), ("a.go", "")):
            self.assertIsNone(linecut.change(path, line), line)
        self.assertEqual(linecut.change("a.go", "\ttotal++"), ("", False))


if __name__ == "__main__":
    unittest.main()
