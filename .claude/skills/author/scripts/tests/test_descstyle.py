import contextlib
import io
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import descstyle  # noqa: E402

ASK = "I need the registry to load only some files. " + "It should keep working as it does today. " * 25


def shape(span):
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder, "Description.md")
        path.write_text(f"{ASK}\n\nFor example, `{span}` should work.\n", encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()) as out:
            code = descstyle.cmd_shape(types.SimpleNamespace(desc=str(path)))
    return code, out.getvalue()


class ShapePathsTest(unittest.TestCase):
    def test_settings_and_globs_are_what_the_user_types(self):
        for span in ("apicurio.gitops.repos.0.filter.paths=registry.registry.yaml,payments/**", "**/card.registry.yaml", "payments/ca?d"):
            with self.subTest(span):
                self.assertEqual(shape(span)[0], 0, shape(span)[1])

    def test_pointers_into_the_code_are_refused(self):
        for span in ("app/src/main/GitRepo.java", "pkg/**/*.go", "source=pkg/fs.go", "docs/setup.md", "config/app.yaml"):
            with self.subTest(span):
                code, out = shape(span)
                self.assertEqual(code, 1)
                self.assertIn("FAIL PATHS 1", out)


if __name__ == "__main__":
    unittest.main()
