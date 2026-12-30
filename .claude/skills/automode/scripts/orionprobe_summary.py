#!/usr/bin/env python3
"""Summarize the token telemetry from a local Codex Orion probe.

Codex's final ``turn.completed`` usage is cumulative across model requests.  It
is therefore not comparable to Olympus sequence length.  The saved rollout has
one ``token_count`` event per request; the closest local estimate is the peak
``last_token_usage.total_tokens`` value.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any, Iterable


def _json_lines(path: Path) -> Iterable[dict[str, Any]]:
    with path.open(encoding="utf-8", errors="replace") as stream:
        for raw in stream:
            try:
                value = json.loads(raw)
            except (TypeError, ValueError):
                continue
            if isinstance(value, dict):
                yield value


def _usage_total(usage: Any) -> int:
    if not isinstance(usage, dict):
        return 0
    value = usage.get("total_tokens")
    if isinstance(value, (int, float)) and value >= 0:
        return int(value)
    return sum(
        int(usage.get(key) or 0)
        for key in ("input_tokens", "output_tokens")
        if isinstance(usage.get(key), (int, float))
    )


def parse_rollout(path: Path) -> dict[str, Any]:
    peak = 0
    final = 0
    cumulative = 0
    samples = 0
    context_window = 0
    explicit_compactions = 0
    max_window_number = 0

    for event in _json_lines(path):
        payload = event.get("payload")
        payload = payload if isinstance(payload, dict) else {}
        event_kind = str(event.get("type") or "").lower()
        payload_kind = str(payload.get("type") or "").lower()

        if "compact" in event_kind or "compact" in payload_kind:
            explicit_compactions += 1

        window_number = payload.get("window_number")
        if isinstance(window_number, (int, float)) and window_number >= 0:
            max_window_number = max(max_window_number, int(window_number))

        if event_kind != "event_msg" or payload_kind != "token_count":
            continue
        info = payload.get("info")
        if not isinstance(info, dict):
            continue
        last = _usage_total(info.get("last_token_usage"))
        if last <= 0:
            continue
        samples += 1
        final = last
        peak = max(peak, last)
        cumulative = max(cumulative, _usage_total(info.get("total_token_usage")))
        value = info.get("model_context_window")
        if isinstance(value, (int, float)) and value > 0:
            context_window = max(context_window, int(value))

    return {
        "estimated_sequence_length": peak,
        "final_request_tokens": final,
        "cumulative_request_tokens": cumulative,
        "token_samples": samples,
        "model_context_window": context_window,
        "compactions": max(explicit_compactions, max_window_number),
    }


def parse_events(path: Path) -> dict[str, Any]:
    thread_id = None
    tool_calls = 0
    output_tokens = 0
    reasoning_output_tokens = 0
    for event in _json_lines(path):
        kind = event.get("type")
        if kind == "thread.started" and isinstance(event.get("thread_id"), str):
            thread_id = event["thread_id"]
        elif kind == "item.completed":
            item = event.get("item")
            if isinstance(item, dict) and item.get("type") in {
                "command_execution", "mcp_tool_call", "file_change", "web_search"
            }:
                tool_calls += 1
        elif kind == "turn.completed":
            usage = event.get("usage")
            if isinstance(usage, dict):
                output_tokens = int(usage.get("output_tokens") or 0)
                reasoning_output_tokens = int(usage.get("reasoning_output_tokens") or 0)
    return {
        "thread_id": thread_id,
        "tool_calls": tool_calls,
        "output_tokens": output_tokens,
        "reasoning_output_tokens": reasoning_output_tokens,
    }


def summarize(events: Path, rollout: Path, bar: int, headroom: int = 16000) -> dict[str, Any]:
    target = bar + headroom
    result = {
        **parse_events(events),
        **parse_rollout(rollout),
        "bar": bar,
        "headroom": headroom,
        "target": target,
    }
    estimate = result["estimated_sequence_length"]
    compactions = result["compactions"]
    if estimate >= target:
        verdict = f"ESTIMATED LONG ENOUGH (+{estimate - bar:,} over bar)"
        if compactions:
            verdict += " (compacted lower bound)"
    elif estimate >= bar:
        verdict = (
            f"ESTIMATED BORDERLINE (+{estimate - bar:,} over bar; "
            f"needs {target - estimate:,} more for local headroom)"
        )
    elif compactions:
        verdict = "INCONCLUSIVE AFTER COMPACTION"
    else:
        verdict = f"ESTIMATED SHORT by {bar - estimate:,}"
    result["verdict_length"] = verdict
    result["estimate_note"] = (
        "Local peak per-request Codex context only; the published platform run and its "
        "sequenceLength remain authoritative."
    )
    return result


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("events", type=Path, help="codex exec --json output")
    parser.add_argument("rollout", type=Path, help="saved Codex rollout JSONL")
    parser.add_argument("--bar", type=int, default=256000)
    parser.add_argument("--headroom", type=int, default=16000)
    args = parser.parse_args()
    if args.bar <= 0 or args.headroom < 0:
        raise SystemExit("orionprobe: bar must be positive and headroom must be non-negative")
    result = summarize(args.events, args.rollout, args.bar, args.headroom)
    if result["token_samples"] == 0:
        raise SystemExit("orionprobe: no per-request token_count telemetry in saved rollout")
    print(json.dumps(result, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
