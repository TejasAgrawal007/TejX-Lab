"""Checks one blind solver's log: which model ran, what it loaded, and every path it touched outside its own folder.

    audit-solver.py run.jsonl FOLDER [--leak REGEX]

Give --leak the words that only the author's notes have, such as the issue number, the draft code or a planned test name.
A word that the repository or the task text also has proves nothing.
"""
import argparse
import json
import re

ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ask.add_argument("log"); ask.add_argument("folder"); ask.add_argument("--leak", default=r"olympus|shipd|handoff\.md")
args = ask.parse_args(); leak = re.compile(args.leak, re.I)
calls, peak, models, outside, leaks, last = 0, 0, set(), set(), [], ""
with open(args.log) as lines:
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        message = event.get("message") or {}
        if event.get("subtype") == "init":
            print("loaded: MCP servers", len(event.get("mcp_servers") or []), "| skills", len(event.get("skills") or []), "| memory", event.get("memory_paths"))
            leaks += [("at the start", w) for w in leak.findall(line)[:3]]
        if event.get("type") == "assistant":
            models.add(message.get("model")); used = message.get("usage") or {}
            peak = max(peak, sum(used.get(k) or 0 for k in ("input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens", "output_tokens")))
            for part in message.get("content") or []:
                if part.get("type") == "tool_use":
                    calls += 1; text = json.dumps(part.get("input"))
                    leaks += [(f"call {calls}", w) for w in leak.findall(text)[:1]]
                    outside |= {p[:90] for p in re.findall(r"(?<![\w.])/(?:home|opt|root|tmp|etc|var|mnt|app)\b[\w./*-]*", text) if not p.startswith(args.folder)}
        if event.get("type") == "result":
            last = event.get("result") or ""
print("models", sorted(filter(None, models)), "| tool calls", calls, "| longest request", peak, "tokens")
print("words from the notes:", leaks[:5] or "none")
print("paths outside its folder:", sorted(outside)[:25] or "none")
print("last message:", last[:400])
