"""Offline tests of graded-tree.sh: python3 -m unittest author/scripts/tests/test_graded_tree.py"""
import os
import subprocess
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "graded-tree.sh")


class GradedTree(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.tree = os.path.join(self.folder.name, "tree")
        os.mkdir(self.tree)
        self.sh("git init -q . && git config user.email a@b.c && git config user.name n")
        self.write("src/names.rs", "fn old() {}\n")
        self.write("src/tests.rs", "use names::old;\n")
        self.write("tests/run/main.rs", "mod a;\n")
        self.write("src/latest.rs", "fn latest() {}\n")
        self.sh("git add -A && git commit -qm pin")
        self.pin = self.sh("git rev-parse HEAD").strip()

    def tearDown(self):
        self.folder.cleanup()

    def sh(self, command):
        return subprocess.run(command, shell=True, cwd=self.tree, check=True, capture_output=True, text=True).stdout

    def write(self, name, text):
        path = os.path.join(self.tree, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as file:
            file.write(text)

    def read(self, name):
        path = os.path.join(self.tree, name)
        if not os.path.exists(path):
            return None
        with open(path) as file:
            return file.read()

    def patch(self, name, files):
        for file, text in files.items():
            self.write(file, text)
        self.sh("git add -A")
        path = os.path.join(self.folder.name, name)
        with open(path, "w") as file:
            file.write(self.sh("git diff --cached"))
        self.sh("git reset -q --hard && git clean -fdq")
        return path

    def run_script(self, *arguments):
        return subprocess.run([SCRIPT, *arguments], cwd=self.tree, check=True, capture_output=True, text=True).stdout

    def solver(self):
        return self.patch("solver.patch", {
            "src/names.rs": "fn new() {}\n", "src/tests.rs": "use names::new;\n", "src/latest.rs": "fn latest() { new() }\n",
            "tests/run/main.rs": "mod a;\nmod b;\n", "tests/run/b.rs": "// added\n", "tests/hidden.rs": "// the solver's own\n"})

    def test_names_the_files_that_go_back(self):
        listed = self.run_script("--list", self.pin, self.solver()).split()
        self.assertEqual(listed, ["src/tests.rs", "tests/run/main.rs"])

    def test_lays_out_the_tree_as_it_is_graded(self):
        solver = self.solver()
        tests = self.patch("test.patch", {"tests/hidden.rs": "// ours\n"})
        out = self.run_script(self.tree, self.pin, solver, tests)
        self.assertIn("src/tests.rs", out)
        self.assertEqual(self.read("src/names.rs"), "fn new() {}\n")
        self.assertEqual(self.read("src/tests.rs"), "use names::old;\n")
        self.assertEqual(self.read("tests/run/main.rs"), "mod a;\n")
        self.assertEqual(self.read("tests/run/b.rs"), "// added\n")
        self.assertEqual(self.read("tests/hidden.rs"), "// ours\n")
        self.assertEqual(self.read("src/latest.rs"), "fn latest() { new() }\n")

    def test_starts_from_the_pin_each_time(self):
        solver = self.solver()
        other = self.patch("other.patch", {"src/latest.rs": "fn latest() { 1 }\n"})
        self.run_script(self.tree, self.pin, solver)
        self.sh("git add -A")
        out = self.run_script(self.tree, self.pin, other)
        self.assertIn("nothing", out)
        self.assertEqual(self.read("src/names.rs"), "fn old() {}\n")
        self.assertIsNone(self.read("tests/run/b.rs"))


if __name__ == "__main__":
    unittest.main()
