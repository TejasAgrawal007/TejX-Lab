"""Offline tests for local Orion probe sequence telemetry."""

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "orionprobe_summary.py"
SPEC = importlib.util.spec_from_file_location("orionprobe_summary", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)


def token_event(last, cumulative, window=475000):
    return {
        "type": "event_msg",
        "payload": {
            "type": "token_count",
            "info": {
                "last_token_usage": {"total_tokens": last},
                "total_token_usage": {"total_tokens": cumulative},
                "model_context_window": window,
            },
        },
    }


class OrionProbeSummaryTests(unittest.TestCase):
    def write_jsonl(self, rows):
        temp = tempfile.NamedTemporaryFile("w", encoding="utf-8", delete=False)
        self.addCleanup(Path(temp.name).unlink, missing_ok=True)
        with temp:
            for row in rows:
                temp.write(json.dumps(row) + "\n")
        return Path(temp.name)

    def test_peak_request_is_used_instead_of_cumulative_usage(self):
        events = self.write_jsonl([
            {"type": "thread.started", "thread_id": "thread-1"},
            {"type": "item.completed", "item": {"type": "command_execution"}},
            {"type": "turn.completed", "usage": {"output_tokens": 9000}},
        ])
        rollout = self.write_jsonl([
            token_event(100000, 100000),
            token_event(300000, 600000),
            token_event(250000, 1100000),
        ])
        result = MODULE.summarize(events, rollout, 256000)
        self.assertEqual(result["estimated_sequence_length"], 300000)
        self.assertEqual(result["cumulative_request_tokens"], 1100000)
        self.assertEqual(
            result["verdict_length"], "ESTIMATED LONG ENOUGH (+44,000 over bar)"
        )
        self.assertEqual((result["thread_id"], result["tool_calls"]), ("thread-1", 1))

    def test_uncompacted_short_probe_reports_margin(self):
        events = self.write_jsonl([{"type": "thread.started", "thread_id": "thread-2"}])
        rollout = self.write_jsonl([token_event(211000, 480000)])
        result = MODULE.summarize(events, rollout, 256000)
        self.assertEqual(result["verdict_length"], "ESTIMATED SHORT by 45,000")

    def test_exact_bar_is_borderline_until_headroom_is_met(self):
        events = self.write_jsonl([{"type": "thread.started", "thread_id": "thread-border"}])
        rollout = self.write_jsonl([token_event(256000, 256000)])
        result = MODULE.summarize(events, rollout, 256000)
        self.assertEqual(result["target"], 272000)
        self.assertEqual(
            result["verdict_length"],
            "ESTIMATED BORDERLINE (+0 over bar; needs 16,000 more for local headroom)",
        )

    def test_compacted_short_peak_is_inconclusive(self):
        events = self.write_jsonl([{"type": "thread.started", "thread_id": "thread-3"}])
        rollout = self.write_jsonl([
            token_event(180000, 400000),
            {"type": "compacted", "payload": {"window_number": 1}},
            token_event(140000, 700000),
        ])
        result = MODULE.summarize(events, rollout, 256000)
        self.assertEqual(result["compactions"], 1)
        self.assertEqual(result["verdict_length"], "INCONCLUSIVE AFTER COMPACTION")


if __name__ == "__main__":
    unittest.main()
