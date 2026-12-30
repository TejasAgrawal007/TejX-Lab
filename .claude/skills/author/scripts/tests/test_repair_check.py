"""Offline tests of repair-check.sh on a small repository of its own: python3 -m unittest author/scripts/tests/test_repair_check.py"""
import os
import subprocess
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "repair-check.sh")
RUNNER = '#!/usr/bin/env bash\nok=0\n%s\nexit $ok\n'
WITHOUT_ROW = RUNNER % '[ "$(sh app.sh good)" = fine ] || { echo "accepts_good ... FAILED"; ok=1; }'
WITH_ROW = RUNNER % ('[ "$(sh app.sh good)" = fine ] || { echo "accepts_good ... FAILED"; ok=1; }\n'
                     'sh app.sh wrong >/dev/null && { echo "refuses_wrong ... FAILED"; ok=1; }')


class RepairCheck(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.tree = os.path.join(self.folder.name, "tree")
        os.mkdir(self.tree)
        self.git("init", "-q")
        self.write("app.sh", "echo old\n")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "pin")
        self.pin = self.git("rev-parse", "HEAD").strip()
        self.before = self.patch("before.patch", "app.sh", "echo fine\n")      # says yes to a wrong word as well

    def git(self, *words):
        return subprocess.run(["git", "-C", self.tree, *words], check=True, capture_output=True, text=True).stdout

    def write(self, name, text):
        with open(os.path.join(self.tree, name), "w") as file:
            file.write(text)

    def patch(self, name, changed, text):
        self.write(changed, text)
        if changed == "test.sh":
            os.chmod(os.path.join(self.tree, changed), 0o755)
        self.git("add", "-A")
        path = os.path.join(self.folder.name, name)
        with open(path, "w") as file:
            file.write(self.git("diff", "--cached"))
        self.git("reset", "-q", "--hard")
        return path

    def check(self, tests):
        done = subprocess.run(["bash", SCRIPT, self.tree, self.pin, self.before, tests], capture_output=True, text=True)
        return done.returncode, done.stdout + done.stderr

    def test_a_repair_without_a_row_is_missing(self):
        code, said = self.check(self.patch("tests.patch", "test.sh", WITHOUT_ROW))
        self.assertEqual(code, 1, said)
        self.assertIn("MISSING", said)

    def test_a_repair_with_a_row_names_it(self):
        code, said = self.check(self.patch("tests.patch", "test.sh", WITH_ROW))
        self.assertEqual(code, 0, said)
        self.assertIn("refuses_wrong", said)
        self.assertNotIn("accepts_good", said)

    def test_a_patch_that_does_not_apply_is_no_answer(self):
        broken = os.path.join(self.folder.name, "broken.patch")
        with open(broken, "w") as file:
            file.write("--- a/nothing\n+++ b/nothing\n@@ -1 +1 @@\n-a\n+b\n")
        code, said = self.check(broken)
        self.assertEqual(code, 2, said)


if __name__ == "__main__":
    unittest.main()
