import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest

PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "compare_builds.py")
spec = importlib.util.spec_from_file_location("compare_builds", PATH)
compare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compare)


def out(*records):
    return "\x1e".join("\x1f".join(record) for record in records) + "\x1e"


class CompareBuilds(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        for name, text in {
            "ref": out(("a", "OK", "x = [1]\n", "one"), ("b", "OK", "y\n", "two"), ("c", "BROKEN", "z", "")),
            "same": out(("a", "OK", "x = [ 1]\n\n", "one"), ("b", "OK", "y # note\n", "two"), ("c", "BROKEN", "other", "")),
            "bad": out(("a", "BROKEN", "", ""), ("b", "OK", "y\n", "three")),
        }.items():
            with open(os.path.join(self.folder.name, name), "w", encoding="utf-8") as file:
                file.write(text)
        self.builds = {name: compare.read(os.path.join(self.folder.name, name)) for name in ("ref", "same", "bad")}

    def test_signs(self):
        ref = self.builds["ref"]
        self.assertEqual([compare.against(ref[case], self.builds["same"][case]) for case in "abc"], ["=", "text", "text"])
        self.assertEqual([compare.against(ref[case], self.builds["bad"].get(case)) for case in "abc"], ["BROKEN", "state", "missing"])

    def test_groups_put_equal_differences_together(self):
        lines = compare.groups(self.builds, ["ref", "same"])
        self.assertEqual(lines, ["2  same:text", "      b c", "1  same:=", "      a"])
        self.assertEqual(compare.groups(self.builds, ["ref", "bad"], match="a"), ["1  bad:BROKEN", "      a"])

    def test_rules(self):
        table = {"loads": [["a", "ok"]], "note": [["b", "has", "note"]], "none": [["b", "lacks", "note"]], "broken": [["c", "is", "BROKEN"]]}
        rows = [line.split() for line in compare.rules(self.builds, ["ref", "same", "bad"], table)[1:]]
        self.assertEqual(rows, [["loads", "+", "+", "-"], ["note", "-", "+", "-"], ["none", "+", "-", "+"], ["broken", "+", "+", "-"]])

    def test_show_runs(self):
        cases = os.path.join(self.folder.name, "cases")
        with open(cases, "w", encoding="utf-8") as file:
            file.write("a\x1ffile\x1ftext")
        run = subprocess.run([sys.executable, "-I", PATH, "show", self.folder.name, cases, "ref,bad", "a"], capture_output=True, text=True, check=True)
        self.assertIn("---- ref: OK", run.stdout)
        self.assertIn("---- bad: BROKEN", run.stdout)


if __name__ == "__main__":
    unittest.main()
