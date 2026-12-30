#!/usr/bin/env python3
"""Resume read-only monitoring of exact Shipd run and check job IDs from a handoff."""

import argparse
import contextlib
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time


START = "<!-- shipd-watch-run:start -->"
END = "<!-- shipd-watch-run:end -->"
LIMIT = 64
TERMINAL = {"completed", "failed", "cancelled", "canceled", "aborted", "timed_out"}
BLOCKED = {"missing", "replaced", "invalid_response", "error", "unknown"}
QUALITY = ("verifyTests", "verifySolution", "verifyFlakiness", "descriptionQuality",
           "solutionQuality", "rewardHacking", "verifyFairness")
READS = {"checks": ("checks", "view"), "runs": ("runs", "list"),
         "image": ("image", "status"), "revision": ("problems", "view")}


def identifier(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,127}", value):
        raise argparse.ArgumentTypeError("expected a Shipd ID or check key")
    return value


def interval(value):
    seconds = float(value)
    if not math.isfinite(seconds) or seconds <= 0:
        raise argparse.ArgumentTypeError("expected a positive interval in seconds")
    return seconds


def identity(row):
    return row["draft"], row.get("run"), row.get("check"), row.get("job"), row.get("condition")


@contextlib.contextmanager
def lock(path, purpose, nonblocking=False):
    # A common OS lock follows the handoff's canonical path across process restarts.
    digest = hashlib.sha256(os.fsencode(path)).hexdigest()
    directory = Path(tempfile.gettempdir()) / f"shipd-watch-{os.getuid()}"
    directory.mkdir(mode=0o700, exist_ok=True)
    with (directory / (digest + "." + purpose)).open("a") as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | (fcntl.LOCK_NB if nonblocking else 0))
        except BlockingIOError:
            yield False
            return
        yield True


def read_block(source, start, end):
    if source.count(start) != source.count(end) or source.count(start) > 1:
        raise ValueError("damaged watcher block in handoff")
    if start not in source:
        return []
    lines = source.split(start, 1)[1].split(end, 1)[0].strip().splitlines()
    if lines[:1] != ["```json"] or lines[-1:] != ["```"]:
        raise ValueError("invalid watcher block in handoff")
    rows = json.loads("\n".join(lines[1:-1]))
    if not isinstance(rows, list) or any(not isinstance(row, dict) for row in rows):
        raise ValueError("invalid watcher subscriptions")
    return rows


def write_block(source, start, end, rows):
    block = start + "\n```json\n" + json.dumps(rows, indent=2) + "\n```\n" + end
    if start in source:
        prefix, rest = source.split(start, 1)
        return prefix + block + rest.split(end, 1)[1]
    separator = ("\n" if source.endswith("\n") else "\n\n") if source else ""
    return source + separator + block + "\n"


@contextlib.contextmanager
def subscriptions(path):
    with lock(path, "state"):
        raw = path.read_bytes() if path.exists() else b""
        source = raw.decode("utf-8")
        # Older exact-job clients preserve the separate condition section verbatim.
        sections = [(START, END), ("<!-- shipd-watch-condition:start -->", "<!-- shipd-watch-condition:end -->")]
        groups = [read_block(source, start, end) for start, end in sections]
        before = [json.dumps(group) for group in groups]
        rows = groups[0] + groups[1]
        if len(rows) > LIMIT:
            raise ValueError("invalid watcher subscriptions")
        yield rows
        for index, (start, end) in enumerate(sections):
            group = [row for row in rows if bool(row.get("condition")) == bool(index)]
            if json.dumps(group) != before[index]:
                source = write_block(source, start, end, group)
        if source.encode("utf-8") == raw:
            return
        # Refuse to replace an edit made by another, non-watcher handoff writer.
        handle = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
        temp = Path(handle.name)
        try:
            with handle:
                handle.write(source.encode("utf-8"))
                handle.flush()
                os.fsync(handle.fileno())
            if path.exists():
                if path.read_bytes() != raw:
                    raise ValueError("handoff changed concurrently; resume again")
                temp.chmod(path.stat().st_mode & 0o777)
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def register(args):
    if bool(args.check) != bool(args.job):
        raise ValueError("--check and --job must be supplied together")
    row = {"draft": args.draft}
    if args.condition:
        row["condition"] = args.condition
    elif args.run:
        row["run"] = args.run
    else:
        row.update(check=args.check, job=args.job)
    with subscriptions(args.handoff) as rows:
        if any(identity(item) == identity(row) for item in rows):
            return
        if len(rows) >= LIMIT:
            raise ValueError("watch list is full; acknowledge reported results")
        rows.append(row)


def read_board(draft, resource):
    cli = os.environ.get("SHIPD_CLI") or "shipd"
    env = os.environ.copy()
    env.setdefault("NODE_USE_ENV_PROXY", "1")
    command = [cli]
    command.extend(READS[resource])
    try:
        result = subprocess.run(command + [draft, "--json"], env=env, capture_output=True,
                                timeout=25, check=True)
        board = json.loads(result.stdout)
    except (subprocess.SubprocessError, OSError, ValueError):
        return None
    return board if isinstance(board, list if resource == "runs" else dict) else None


def gates_pass(board, condition):
    rows = board.get("dynamicChecks") or {}
    criteria = {r.get("id"): r for r in (board.get("readiness") or {}).get("criteria", [])
                if isinstance(r, dict)}
    def accepted(key):
        criterion = criteria.get(key, {})
        return criterion.get("status") == "pass" and not criterion.get("stale")
    if not accepted("dynamicChecks"):
        return False
    for key in QUALITY:
        row = rows.get(key) or {}
        if not isinstance(row, dict):
            return False
        output = row.get("output")
        if isinstance(output, str):
            try:
                output = json.loads(output)
            except ValueError:
                output = None
        fresh_pass = (row.get("status") == "completed" and row.get("stale") is False
                      and isinstance(output, dict) and output.get("verdict") == "PASS")
        if not fresh_pass and not (condition == "ready" and rows.get("_" + key + "Overridden")):
            return False
    if condition == "quality":
        return True
    gate = board.get("scopeGate") or {}
    return (accepted("prechecks") and accepted("scopeGate")
            and gate.get("freshPass") is True and not gate.get("inFlight"))


def revision(problem, draft):
    version = problem.get("latestVersion") or {}
    if problem.get("_id") != draft or not version.get("_id") or not version.get("specHash"):
        return None
    return (version.get("version"), version["_id"], version["specHash"], problem.get("lastDraftEditedAt"))


def observe_condition(row, board):
    draft, condition = row["draft"], row["condition"]
    pending = dict(status="pending", terminal=False, revision=None, version=None, displayed=False)
    if board is None:
        return dict(pending, status="read_error")
    if not gates_pass(board, condition):
        return pending
    # The CLI exposes gates and content in separate reads. Bracket just the positive
    # path with the draft identity so two revisions cannot produce a ready signal.
    first = read_board(draft, "revision")
    current = read_board(draft, "checks")
    if first is None or current is None:
        return dict(pending, status="read_error")
    rev = revision(first, draft)
    if not rev or current.get("version") != rev[0] or not gates_pass(current, condition):
        return pending
    if condition == "ready":
        image = read_board(draft, "image")
        if image is None:
            return dict(pending, status="read_error")
        artifact = image.get("image") or {}
        if (image.get("version") != rev[0] or (image.get("gate") or {}).get("ready") is not True
                or artifact.get("hasImage") is not True or not artifact.get("imageId")
                or artifact.get("stale") is not False or artifact.get("lastBuildFailedForCurrentInputs")
                or ((first.get("rolloutCriteria") or {}).get("viewer") or {}).get("olympusLocked")):
            return pending
    last = read_board(draft, "revision")
    if last is None:
        return dict(pending, status="read_error")
    final_checks = last.get("checks") or {}
    if revision(last, draft) != rev or not gates_pass({**current, **final_checks}, condition):
        return pending
    return dict(status="completed", terminal=True, revision=rev[2], version=rev[0],
                link="https://shipd.ai/quests/olympus/challenges/" + draft)


def observe(row, board):
    status = "read_error"
    entry = None
    if board is not None and "run" in row:
        matches = [r for r in board if isinstance(r, dict) and r.get("id") == row["run"]]
        entry = matches[0] if len(matches) == 1 else None
        status = "invalid_response" if len(matches) > 1 else "missing"
    elif board is not None:
        checks = board.get("dynamicChecks")
        key = row["check"]
        if key == "scopeGate":
            gate = board.get(key) or {}
            candidates = [gate.get("current"), gate.get("verdictRun")] if isinstance(gate, dict) else []
        elif key == "trialQa":
            candidates = [board.get(key)]
        else:
            candidates = [checks.get(key)] if isinstance(checks, dict) else []
        entries = [r for r in candidates if isinstance(r, dict) and r.get("jobId")]
        entry = next((r for r in entries if r["jobId"] == row["job"]), None)
        status = "replaced" if entries else "missing"
    if entry is None:
        return dict(status=status, verdict=row.get("verdict"), sequenceLength=row.get("sequenceLength"),
                    stale=row.get("stale"), terminal=False)
    raw_status = entry.get("status") or entry.get("state")
    status = raw_status if isinstance(raw_status, str) and len(raw_status) <= 64 else "invalid_response"
    output = entry.get("output")
    output = output if isinstance(output, dict) else {}
    verdict = entry.get("verdict") or output.get("verdict")
    verdict = verdict.strip() if isinstance(verdict, str) and len(verdict) <= 120 else None
    has_verdict = bool(verdict) and verdict.lower() not in {"pending", "running", "unknown", "not_run"}
    # A run that solved the task and then lost its evaluation stays "completed" without a verdict, and is refunded.
    lost = "run" in row and not has_verdict and entry.get("tokensAutoRefunded") is True and bool(output.get("error"))
    if lost and status.lower() == "completed":
        verdict = "NO_VERDICT_REFUNDED"
    terminal = status.lower() in TERMINAL and (status.lower() != "completed" or has_verdict or lost)
    length = output.get("sequenceLength", entry.get("sequenceLength"))
    stale = entry.get("stale")
    return dict(status=status, verdict=verdict,
                sequenceLength=length if type(length) is int and length >= 0 else None,
                stale=stale if isinstance(stale, bool) else None,
                terminal=terminal)


def monitor(args):
    seen = {}
    retry_delay = min(args.interval, 60)
    while True:
        with subscriptions(args.handoff) as rows:
            snapshot = [row.copy() for row in rows]
        boards = {}
        updates = {}
        for row in snapshot:
            if row.get("reported") or (row.get("terminal") and not row.get("condition")):
                continue
            key = (row["draft"], "runs" if "run" in row else "checks")
            if key not in boards:
                boards[key] = read_board(*key)
            updates[identity(row)] = (observe_condition(row, boards[key]) if row.get("condition")
                                      else observe(row, boards[key]))
        blocked = False
        pending = False
        retrying = False
        with subscriptions(args.handoff) as rows:
            for row in rows:
                if row.get("reported"):
                    continue
                key = identity(row)
                if key in updates:
                    row.update(updates[key])
                if "status" not in row:  # Registered while a board was being read.
                    pending = True
                    continue
                report = {k: v for k, v in row.items() if k != "displayed"}
                if seen.get(key) != report and (not row.get("condition") or row.get("terminal")):
                    print(json.dumps(report), flush=True)
                    seen[key] = report
                    if row.get("terminal"):
                        row["displayed"] = True
                status = row["status"].lower()
                if status in BLOCKED:
                    blocked = True
                elif status == "read_error":
                    retrying = True
                elif not row["terminal"]:
                    pending = True
        if not args.wait or not (pending or retrying):
            return int(blocked or retrying)
        if retrying and not pending:
            time.sleep(retry_delay)
            retry_delay = min(60, retry_delay * 2)
        else:
            time.sleep(args.interval)
            retry_delay = min(args.interval, 60)


def acknowledge(args):
    with subscriptions(args.handoff) as rows:
        matching = [r for r in rows if (not args.run or r.get("run") == args.run)
                    and (not args.job or r.get("job") == args.job) and r.get("terminal") and r.get("displayed")
                    and not r.get("reported") and r.get("condition") == args.condition
                    and (not args.condition or (args.revision and r.get("revision") == args.revision))]
        if not matching:
            raise ValueError("no displayed terminal subscription matches")
        if len(matching) != 1:
            raise ValueError("select the reported result with --run or --job")
        if args.condition:
            matching[0]["reported"] = True
        else:
            rows.remove(matching[0])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--handoff", required=True, type=Path)
    actions = parser.add_subparsers(dest="action", required=True)
    add = actions.add_parser("register", help="remember an exact run or check job")
    add.add_argument("draft", type=identifier)
    kind = add.add_mutually_exclusive_group(required=True)
    kind.add_argument("--run", type=identifier)
    kind.add_argument("--check", type=identifier)
    kind.add_argument("--condition", choices=("ready", "quality"))
    add.add_argument("--job", type=identifier)
    watch = actions.add_parser("resume", help="report saved results and refresh active subscriptions")
    watch.add_argument("--wait", action="store_true", help="keep polling until completion or a blocked read")
    watch.add_argument("--interval", type=interval, default=30, metavar="SECONDS")
    ack = actions.add_parser("acknowledge", help="clear a displayed terminal result after reporting it")
    which = ack.add_mutually_exclusive_group()
    which.add_argument("--run", type=identifier)
    which.add_argument("--job", type=identifier)
    which.add_argument("--condition", choices=("ready", "quality"))
    ack.add_argument("--revision", help="exact spec hash reported for a condition")
    args = parser.parse_args()
    args.handoff = args.handoff.resolve()
    try:
        if args.action == "register":
            register(args)
        elif args.action == "acknowledge":
            acknowledge(args)
        else:
            with lock(args.handoff, "poll", nonblocking=True) as owned:
                if owned:
                    return monitor(args)
                print("This handoff already has an active watcher.", file=sys.stderr)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(f"Watcher: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
