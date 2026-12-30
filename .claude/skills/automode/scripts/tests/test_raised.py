import importlib.util
from pathlib import Path
import re
import unittest

spec = importlib.util.spec_from_file_location("raised", Path(__file__).parents[1] / "raised.py")
raised = importlib.util.module_from_spec(spec)
spec.loader.exec_module(raised)


class RaisedTest(unittest.TestCase):
    def test_counts_own_words_of_the_run_and_its_helpers_once(self):
        trajectory = {
            "steps": [
                {"source": "system", "message": "setns clears dumpability."},
                {"source": "user", "message": "setns clears dumpability."},
                {"source": "agent", "reasoning_content": "First. Does setns clear dumpability?", "observation": "setns dumpability"},
                {"source": "agent", "message": [{"type": "text", "text": "Does setns clear dumpability?"}]},
            ],
            "subagent_trajectories": [
                {"steps": [{"source": "agent", "message": "On Linux setns\nlowers dumpability. SETNS then DUMPABILITY matter."}]},
                "a reference to another file",
            ],
        }
        found, words = raised.mentions(trajectory, re.compile("setns.*dumpability", re.I))
        self.assertEqual(found, [("main", 2, "Does setns clear dumpability?"),
                                 ("helper 1", 0, "SETNS then DUMPABILITY matter.")])
        self.assertEqual(words, 18)


if __name__ == "__main__":
    unittest.main()
