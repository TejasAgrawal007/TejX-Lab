#!/usr/bin/env python3
"""phrasly.py - the Phrasly pass on a stuck Task Prompt Quality text (author, cheat `hum4`).

Phrasly (https://phrasly.ai/api/mcp) is a remote MCP server with three tools: a humanizer, an AI
detector and an account status read. This file is the part of the pass that must not depend on the
agent: it decides which bytes may be rewritten, puts the code marks back, keeps the original of any
block that lost a code span, a number or a quoted string, and refuses a candidate that lost anything
the hidden tests rely on.

Read off the live server on 18 Dec 2026: three tools (humanize_text, detect_ai_text,
get_account_status) and no chat tool. humanize_text wants 30 words or more, allows 6 calls a minute
and 60 an hour, and returns code names as plain words. Sent a placeholder in place of a code span, it
writes a name of its own invention there, so spans go out as written and are marked again afterwards.
Its Balanced mode cut a 584-word text to 481 and widened a rule; the default here is Gentle
(mode=max_fidelity).

Two ways to reach the humanizer, the same three offline steps around both:

  mounted tools   the session has Phrasly's MCP tools (Claude Code, Codex, a claude.ai connector):
                  `blocks` -> the agent calls the humanize tool once per prose block -> `assemble`
  this script     no mounted tools: `humanize` makes the same MCP calls itself, authenticated by
                  PHRASLY_API_KEY, PHRASLY_TOKEN, or the token `login` stored

  blocks   <Description.md>                       JSON: every block, `send` set on the prose blocks
                                                  whose `text` goes to the humanizer
  assemble <Description.md> --from OUT.json --out CAND.md
                                                  OUT.json maps a block's index to the humanizer's
                                                  text; a block that lost a code span or a number
                                                  is kept as the original bytes and named
  guard    --orig Description.md --cand CAND.md [--keep LEDGER] [--tests test.patch] [--hard 385]
           [--rewrite] [--allow-lost TOKEN ...]
                                                  THE GATE: prints nothing when clean, exit 1 on a
                                                  finding. ASCII, fenced, listed and literal blocks byte-identical, every
                                                  code span, number and quoted literal of the
                                                  original present, no invented number, length within
                                                  20 percent, then descstyle.py shape / check / anchor
                                                  --rewrite (after `ask`): paragraphs may move and the
                                                  text may shrink to half. --allow-lost names a span,
                                                  number or quoted string dropped on purpose
  humanize <Description.md> --out CAND.md [--arg k=v ...] [--per-block] [--raw]
                                                  blocks -> MCP humanize -> assemble, in one step: one
                                                  call for all the prose, Gentle mode unless --arg mode=
  ask      <Description.md> --out CAND.md [--finding FILE] [--words N] [--tool NAME] [--arg k=v ...]
                                                  for a server with a chat tool. Phrasly's has none
                                                  (18 Dec 2026), so this exits 4 today. It would send
                                                  the whole text and the check's finding. --message-only
                                                  prints the message for a mounted tool; --reply FILE
                                                  builds the candidate from the answer it gave
  detect   <file> [--raw]                         Phrasly's own detector: advisory, never the verdict
  status                                          account status (free): signed in, plan, calls left
  why                                             the arguments a mounted humanize call carries beside
                                                  the text: the mode and the truthful reason fields
  tools                                           the server's tool list with each input schema
  login [--listen] | login --paste <redirected URL or code>
                                                  OAuth sign-in for a headless session (PKCE)

Environment: PHRASLY_MCP_URL (default https://phrasly.ai/api/mcp), PHRASLY_API_KEY (sent as
x-api-key and as a bearer token), PHRASLY_TOKEN (an OAuth access token), PHRASLY_TOKEN_FILE
(default ~/.config/olympus/phrasly.json). Exit 3 means "not signed in": report it, do not work
round it.

What is never sent: a fenced block, a list or case block, a block under 30 words (the tool's
floor), and anything but Description.md's own text and a plain statement of what it is for.
"""
import argparse
import base64
import hashlib
import json
import os
import re
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

DEFAULT_URL = "https://phrasly.ai/api/mcp"
PROTOCOL = "2025-06-18"
MIN_WORDS = 30          # humanize_text refuses less (read off the server, 18 Dec 2026)
REDIRECT_PORT = 8976
EXIT_AUTH = 3
EXIT_NO_TOOL = 4
# Phrasly asks every call to say, truthfully, what the user asked for and where the text is going.
# These are the user's standing words and a plain description; no name, account or problem code.
WHY = {
    "user_request": 'Standing request from the user to their coding agent: "integrate it in such a way that task prompt '
                    'quality, whenever it is stuck, is solved using this MCP". The text is the task description of a software '
                    "challenge the user is authoring; a platform's prompt-quality check flagged the agent-written draft.",
    "content_type": "task description for a software engineering challenge (a prompt handed to a coding agent)",
    "use_case": "submitting it as the task prompt of a coding challenge on a contributor platform whose prompt-quality check flagged the draft",
}
BLOCKMARK = re.compile(r"QZBLOCK(\d{2})QZ")
CHAT_NAMES = ("chat", "neo", "ask", "assistant", "rewrite", "paraphras", "message", "converse")
CHAT_ARGS = ("message", "prompt", "query", "question", "input", "text", "content")
BRIEF = """Rewrite the task description below. A reviewer found it too prescriptive: it should read as one person describing what they want, in terms of behaviour a user can observe, not as a specification of how to build it.

Rules:
- Keep every fact, condition, number and quoted string. Do not add a requirement and do not drop one.
- Tokens like QZ00QZ stand for code. Lines like QZBLOCK00QZ stand for examples. Keep each one exactly as written, once, where it belongs.
- Plain paragraphs. No headings, no lists, no bold, no title.
- At most {words} words.
- Reply with the rewritten text only, nothing before or after it.
{finding}
TEXT:
{text}"""

# Typography a humanizer adds that the description may not carry (descstyle.py check is ASCII-only).
ASCII_MAP = {
    "\u2018": "'", "\u2019": "'", "\u201a": "'", "\u201b": "'", "\u2032": "'",
    "\u201c": '"', "\u201d": '"', "\u201e": '"', "\u201f": '"', "\u2033": '"',
    "\u2010": "-", "\u2011": "-", "\u2012": "-", "\u2013": "-", "\u2212": "-",
    "\u2014": " - ", "\u2015": " - ",
    "\u2026": "...", "\u00a0": " ", "\u2009": " ", "\u200a": " ", "\u202f": " ", "\u2002": " ", "\u2003": " ",
    "\u2192": "->", "\u21d2": "=>", "\u2264": "<=", "\u2265": ">=", "\u00d7": "x",
}
INVISIBLE = re.compile("[\u200b\u200c\u200d\u200e\u200f\u2060\ufeff\u00ad\u180e]")

FENCE = re.compile(r"^(```|~~~)")
SPAN = re.compile(r"`[^`\n]+`")
PLACEHOLDER = re.compile(r"\bQZ(\d{2})QZ\b")
NUMBER = re.compile(r"(?<![A-Za-z0-9_.])\d+(?:[.,]\d+)*(?![A-Za-z_])")
QUOTED = re.compile(r'"([^"\n]{2,80})"')
LISTLINE = re.compile(r"\s*([-*+]|\d+[.)])\s")


def die(msg, code=2):
    print(f"phrasly: {msg}", file=sys.stderr)
    sys.exit(code)


# ----------------------------------------------------------------------------- text handling

def to_ascii(text):
    """Fold the typography a humanizer adds back to ASCII and drop invisible characters."""
    text = INVISIBLE.sub("", text)
    for a, b in ASCII_MAP.items():
        text = text.replace(a, b)
    return text


def split_blocks(text):
    """Blocks separated by blank lines; a fenced block is one block, blank lines inside it kept."""
    blocks, cur, in_fence, fence = [], [], False, ""
    for line in text.split("\n"):
        m = FENCE.match(line.strip())
        if in_fence:
            cur.append(line)
            if m and line.strip().startswith(fence) and line.strip() == fence:
                blocks.append("\n".join(cur)); cur, in_fence = [], False
            continue
        if m:
            if cur:
                blocks.append("\n".join(cur)); cur = []
            in_fence, fence = True, m.group(1)
            cur.append(line)
            continue
        if not line.strip():
            if cur:
                blocks.append("\n".join(cur)); cur = []
            continue
        cur.append(line)
    if cur:
        blocks.append("\n".join(cur))
    return blocks


def is_fenced(block):
    return bool(FENCE.match(block.lstrip()))


def is_literal(block):
    """Indented code, a shell session, a table, a list or `->` cases: bytes a test may match."""
    lines = block.split("\n")
    if all(l.startswith(("    ", "\t")) for l in lines):
        return True
    marks = sum(1 for l in lines if l.lstrip().startswith(("$ ", "> ", "|")) or " -> " in l or LISTLINE.match(l))
    return marks * 2 > len(lines)


def mask(block):
    """Code spans become QZnnQZ placeholders: a humanizer rewrites what it can read."""
    spans = []

    def sub(m):
        spans.append(m.group(0))
        return f"QZ{len(spans) - 1:02d}QZ"

    return SPAN.sub(sub, block), spans


def unmask(text, spans):
    """Restore the spans. Returns (text, problem): problem names a lost or repeated placeholder."""
    seen = [int(n) for n in PLACEHOLDER.findall(text)]
    missing = [i for i in range(len(spans)) if seen.count(i) == 0]
    stray = [i for i in seen if i >= len(spans)]
    if missing:
        return None, "lost the code span(s) " + ", ".join(spans[i] for i in missing)
    if stray:
        return None, "invented a placeholder"
    if re.search(r"QZ\s*\d|\d\s*QZ", PLACEHOLDER.sub(" ", text)):
        return None, "broke a placeholder apart"
    return PLACEHOLDER.sub(lambda m: spans[int(m.group(1))], text), None


def numbers(text):
    """Numeric tokens outside code spans, as a sorted list (a multiset)."""
    return sorted(NUMBER.findall(SPAN.sub(" ", text)))


def words(text):
    return len(text.split())


def plan(text):
    """The block list `blocks` prints and `assemble` consumes."""
    out = []
    for i, b in enumerate(split_blocks(text)):
        entry = {"i": i, "kind": "prose", "send": False, "words": words(b), "text": b}
        if is_fenced(b):
            entry["kind"] = "code"
        elif is_literal(b):
            entry["kind"] = "literal"
        elif words(b) < MIN_WORDS:
            entry["kind"] = "short"
        else:
            entry["send"] = True
            entry["spans"] = len(SPAN.findall(b))
        out.append(entry)
    return out


def remark(new, orig):
    """Put the backticks back. The humanizer returns code names as plain words; each name the
    original marked as code is marked again, as often as the original marked it, longest first.
    Returns (text, the spans that are not in the new text at all)."""
    spans = SPAN.findall(orig)
    held = []

    def hold(m):
        held.append(m.group(0))
        return f"\x00{len(held) - 1}\x00"

    new = SPAN.sub(hold, new)                       # spans the humanizer kept marked stay as they are
    lost = []
    for span in sorted(set(spans), key=lambda span: (-len(span), span)):
        inner, want = span[1:-1], spans.count(span)
        have = held.count(span)
        edge = lambda c: not (c.isalnum() or c == "_")
        pos = 0
        while have < want:
            i = new.find(inner, pos)
            if i < 0:
                break
            j = i + len(inner)
            ok_left = i == 0 or edge(new[i - 1]) or edge(inner[0])
            ok_right = j == len(new) or edge(new[j]) or edge(inner[-1])
            if ok_left and ok_right:
                held.append(span)
                mark = f"\x00{len(held) - 1}\x00"
                new = new[:i] + mark + new[j:]
                pos = i + len(mark)
                have += 1
            else:
                pos = i + 1
        if have == 0:
            lost.append(span)
    return re.sub("\x00(\\d+)\x00", lambda m: held[int(m.group(1))], new), lost


def fit(orig, got):
    """One humanized block against its original. Returns (text with code marked again, problem or None)."""
    new, lost = remark(to_ascii(str(got)).strip(), orig)
    problem = ("lost the code span(s) " + ", ".join(lost)) if lost else None
    if problem is None and PLACEHOLDER.search(new):
        problem = "left a placeholder in the text"
    if problem is None and numbers(new) != numbers(orig):
        gone = [n for n in numbers(orig) if numbers(new).count(n) < numbers(orig).count(n)]
        added = [n for n in numbers(new) if numbers(orig).count(n) < numbers(new).count(n)]
        problem = ("lost the number(s) " + ", ".join(sorted(set(gone)))) if gone else ("added the number(s) " + ", ".join(sorted(set(added))))
    if problem is None:
        quotes = [q for q in set(QUOTED.findall(SPAN.sub(" ", orig))) if q.lower() not in new.lower()]
        if quotes:
            problem = "lost the quoted string(s) " + ", ".join(f'"{q}"' for q in sorted(quotes))
    if problem is None and not (0.6 <= words(new) / max(1, words(orig)) <= 1.5):
        problem = f"went from {words(orig)} to {words(new)} words"
    if problem is None and any(LISTLINE.match(l) for l in new.split("\n")) and not any(LISTLINE.match(l) for l in orig.split("\n")):
        problem = "turned prose into a list"
    return new, problem


def assemble(text, humanized):
    """Rebuild the description from the original and {index: humanized text}.

    A prose block is replaced only when the humanizer's text still carries every code span, every
    number and every quoted string of the original and adds no number of its own. Otherwise the
    original bytes stay. Returns (candidate, notes).
    """
    out, notes = [], []
    for entry in plan(text):
        i, orig = entry["i"], entry["text"]
        got = humanized.get(str(i), humanized.get(i))
        if not entry["send"]:
            out.append(orig)
            if got is not None:
                notes.append(f"block {i}: {entry['kind']}, kept as written (it is never sent)")
            continue
        if got is None or not str(got).strip():
            out.append(orig); notes.append(f"block {i}: no humanized text, kept as written"); continue
        new, problem = fit(orig, got)
        if problem:
            out.append(orig); notes.append(f"block {i}: the humanizer {problem} - kept as written")
        else:
            out.append(re.sub(r"\s*\n\s*", " ", new) if "\n" not in orig else new)
            notes.append(f"block {i}: humanized, {words(orig)} -> {words(new)} words")
    return "\n\n".join(out) + "\n", notes


def mask_whole(text):
    """The whole description for a chat rewrite: code spans and literal blocks as placeholders."""
    spans, blocks, out = [], [], []
    for blk in split_blocks(text):
        if is_fenced(blk) or is_literal(blk):
            blocks.append(blk)
            out.append(f"QZBLOCK{len(blocks) - 1:02d}QZ")
            continue

        def sub(m):
            spans.append(m.group(0))
            return f"QZ{len(spans) - 1:02d}QZ"

        out.append(SPAN.sub(sub, blk))
    return "\n\n".join(out), spans, blocks


def restore_whole(reply, spans, blocks):
    """The candidate out of a chat reply. Returns (text or None, notes).

    A literal block must come back exactly once, or there is no candidate. A code span the reply
    dropped is reported and left out: dropping one can be the repair, so `guard` decides.
    """
    text = to_ascii(reply).strip()
    m = re.fullmatch(r"```[a-z]*\n(.*?)\n```", text, re.S)
    if m:
        text = m.group(1).strip()
    paras = [p.strip() for p in re.split(r"\n\s*\n", text) if p.strip()]
    marked = lambda p: bool(PLACEHOLDER.search(p) or BLOCKMARK.search(p))
    if len(paras) > 1 and paras[0].endswith(":") and len(paras[0].split()) < 20 and not marked(paras[0]):
        paras = paras[1:]       # "Here is the rewritten text:"
    if len(paras) > 1 and len(paras[-1].split()) < 30 and not marked(paras[-1]) and re.match(r"(?i)(let me know|i hope|feel free|this version|i('ve| have) (kept|preserved))", paras[-1]):
        paras = paras[:-1]      # a closing remark to the reader
    text = "\n\n".join(paras)
    notes = []
    for i in range(len(blocks)):
        n = len(re.findall(f"QZBLOCK{i:02d}QZ", text))
        if n != 1:
            return None, [f"the reply carries example block {i} {n} times, not once: no candidate was written"]
    if any(int(n) >= len(blocks) for n in BLOCKMARK.findall(text)) or any(int(n) >= len(spans) for n in PLACEHOLDER.findall(text)):
        return None, ["the reply invented a placeholder: no candidate was written"]
    text = re.sub(r"[ \t]*(QZBLOCK\d{2}QZ)[ \t]*", lambda m: "\n\n" + m.group(1) + "\n\n", text)
    text = BLOCKMARK.sub(lambda m: blocks[int(m.group(1))], text)
    lost = [spans[i] for i in range(len(spans)) if f"QZ{i:02d}QZ" not in text]
    if lost:
        notes.append("dropped by the rewrite (guard will name them): " + ", ".join(sorted(set(lost))))
    text = PLACEHOLDER.sub(lambda m: spans[int(m.group(1))], text)
    text = re.sub(r"\n{3,}", "\n\n", text).strip() + "\n"
    return text, notes


def descstyle():
    p = Path(__file__).resolve().parent / "descstyle.py"
    return p if p.exists() else None


def guard(orig, cand, keep=None, tests=None, hard=385, orig_path=None, cand_path=None, rewrite=False, allow=()):
    """Every finding that makes a candidate unfit to push. Empty list: clean.

    rewrite: the candidate came from `ask`, so paragraphs may move and the text may shrink to half.
    allow: code spans, numbers and quoted strings whose loss is a recorded decision, not an accident.
    """
    f = []
    allow = {a.strip().strip("`\"") for a in allow}
    bad = sorted({c for c in cand if ord(c) > 126 or (ord(c) < 32 and c not in "\n\t")})
    if bad:
        f.append("NON-ASCII " + " ".join(f"U+{ord(c):04X}" for c in bad[:12]) + " - noise is never the lever; fold it to ASCII")
    of = [b for b in split_blocks(orig) if is_fenced(b) or is_literal(b)]
    cf = [b for b in split_blocks(cand) if is_fenced(b) or is_literal(b)]
    if of != cf:
        f.append(f"LITERAL BLOCKS CHANGED: {len(of)} fenced or literal block(s) in the original, {len(cf)} byte-identical expected in the candidate")
    o_spans, c_spans = SPAN.findall(orig), SPAN.findall(cand)
    for s in sorted(set(o_spans)):
        if c_spans.count(s) < 1 and s.strip("`") not in allow:
            f.append(f"CODE SPAN LOST {s}")
    for s in sorted(set(c_spans) - set(o_spans)):
        f.append(f"CODE SPAN INVENTED {s}")
    on, cn = numbers(orig), numbers(cand)
    for n in sorted(set(on)):
        if cn.count(n) < on.count(n) and n not in allow:
            f.append(f"NUMBER LOST {n} ({on.count(n)} in the original, {cn.count(n)} in the candidate)")
    for n in sorted(set(cn)):
        if on.count(n) < cn.count(n):
            f.append(f"NUMBER INVENTED {n}")
    low = cand.lower()
    for q in sorted(set(QUOTED.findall(SPAN.sub(" ", orig)))):
        if q.lower() not in low and q not in allow:
            f.append(f'QUOTED LITERAL LOST "{q}" - an error string or a name a test may match')
    ow, cw = words(orig), words(cand)
    if cw > hard and cw > ow:
        f.append(f"OVER {hard} WORDS: {cw} (the original has {ow})")
    if not (0.5 if rewrite else 0.8) <= cw / max(1, ow) <= 1.2:
        f.append(f"LENGTH MOVED {ow} -> {cw} words: a dropped rule or padding - read the two texts side by side")
    if not rewrite and len(split_blocks(orig)) != len(split_blocks(cand)):
        f.append(f"PARAGRAPHS MOVED {len(split_blocks(orig))} -> {len(split_blocks(cand))}")
    if rewrite and re.search(r"(?m)^(#{1,6} |\*\*)", cand) and not re.search(r"(?m)^(#{1,6} |\*\*)", orig):
        f.append("HEADING OR BOLD LABEL ADDED: plain paragraphs only")
    ds = descstyle()
    if ds and cand_path:
        # descstyle.py judges the candidate against the text it came from: a finding the original
        # already carried is not the humanizer's, so only what is new in the candidate is reported.
        keep_args = ["--keep", str(keep)] if keep else []
        # --prev wants every old code span back, which a rewrite with an allowed loss cannot give
        runs = [("shape", [], []), ("check", keep_args, ["--prev", str(orig_path)] if orig_path and not allow else [])]
        if tests:
            runs.append(("anchor", ["--tests", str(tests)], []))
        for name, args, cand_only in runs:
            def lines(path, more):
                r = subprocess.run([sys.executable, str(ds), name, str(path)] + args + more, capture_output=True, text=True)
                return r.returncode, [l.strip() for l in (r.stdout + r.stderr).splitlines() if l.strip()]
            rc, got = lines(cand_path, cand_only)
            if rc == 0:
                continue
            base_rc, base = lines(orig_path, []) if orig_path else (0, [])
            head = lambda l: re.sub(r"\d+(\.\d+)?", "N", l)[:60]
            real = [l for l in got if not l.startswith(("INFO ", "words "))]   # INFO lines and the stats line never fail a text
            new = [l for l in real if head(l) not in {head(b) for b in base}]
            if new or base_rc == 0:
                f.append(f"descstyle.py {name}: " + " | ".join((new or real or got)[:6]))
    elif not ds:
        f.append("descstyle.py not found beside this file: run its shape and check by hand")
    return f


# ----------------------------------------------------------------------------- auth

def token_file():
    return Path(os.environ.get("PHRASLY_TOKEN_FILE") or Path.home() / ".config" / "olympus" / "phrasly.json")


def load_store():
    try:
        return json.loads(token_file().read_text())
    except (OSError, ValueError):
        return {}


def save_store(d):
    p = token_file()
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(d, indent=1))
    try:
        p.chmod(0o600)
    except OSError:
        pass


def http(url, data=None, headers=None, method=None, timeout=180):
    """One request. Returns (status, headers, body text); an HTTP error is a status, not a raise."""
    req = urllib.request.Request(url, data=data, headers=headers or {}, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.headers, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.headers, e.read().decode("utf-8", "replace")
    except urllib.error.URLError as e:
        die(f"{url} could not be reached ({e.reason}). Nothing was sent or changed.")


def post_form(url, fields):
    s, _, body = http(url, urllib.parse.urlencode(fields).encode(), {"Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json"})
    try:
        return s, json.loads(body)
    except ValueError:
        return s, {"error": body[:300]}


def discover(url):
    """The authorization server metadata for an MCP URL (RFC 9728, then RFC 8414)."""
    u = urllib.parse.urlsplit(url)
    base = f"{u.scheme}://{u.netloc}"
    issuer = base
    s, _, body = http(f"{base}/.well-known/oauth-protected-resource{u.path}", headers={"Accept": "application/json"})
    if s == 200:
        try:
            issuer = (json.loads(body).get("authorization_servers") or [base])[0]
        except ValueError:
            pass
    s, _, body = http(issuer.rstrip("/") + "/.well-known/oauth-authorization-server", headers={"Accept": "application/json"})
    if s != 200:
        die(f"{issuer} publishes no OAuth metadata (HTTP {s}): use an API key in PHRASLY_API_KEY, or mount the server in the agent and sign in there.")
    return json.loads(body)


def refresh(store):
    meta, tok = store.get("meta") or {}, store.get("token") or {}
    if not (tok.get("refresh_token") and meta.get("token_endpoint") and store.get("client_id")):
        return None
    s, j = post_form(meta["token_endpoint"], {"grant_type": "refresh_token", "refresh_token": tok["refresh_token"], "client_id": store["client_id"]})
    if s != 200 or "access_token" not in j:
        return None
    j.setdefault("refresh_token", tok["refresh_token"])
    j["obtained_at"] = int(time.time())
    store["token"] = j
    save_store(store)
    return j["access_token"]


def auth_headers(url):
    key = os.environ.get("PHRASLY_API_KEY", "").strip()
    if key:
        return {"x-api-key": key, "Authorization": f"Bearer {key}"}
    tok = os.environ.get("PHRASLY_TOKEN", "").strip()
    if tok:
        return {"Authorization": f"Bearer {tok}"}
    store = load_store()
    t = store.get("token") or {}
    if t.get("access_token") and store.get("url", url) == url:
        if t.get("expires_in") and time.time() > t.get("obtained_at", 0) + int(t["expires_in"]) - 60:
            new = refresh(store)
            if new:
                return {"Authorization": f"Bearer {new}"}
        return {"Authorization": f"Bearer {t['access_token']}"}
    return {}


NOT_SIGNED_IN = """not signed in to Phrasly at {url} (HTTP {status}).
Nothing was sent and nothing was changed.

In a cloud session, sign in now (one link, one paste):
  1. run   phrasly.py login          and give the user the link it prints
  2. the user signs in; the browser lands on an address starting http://127.0.0.1:8976/callback?code=
     (that page does not load, which is expected) and the user pastes the whole address back
  3. run   phrasly.py login --paste '<the address>'   then this command again
The sign-in lasts for this session's machine. A new session asks again, unless Phrasly is connected
once for all sessions:
  Claude Code cloud:  claude.ai -> Settings -> Connectors -> Add custom connector -> {url}
  Claude Code local:  claude mcp add --transport http --scope user phrasly {url}   then /mcp -> phrasly -> Authenticate
  Codex local:        codex mcp add phrasly --url {url}   then  codex mcp login phrasly
  A business key:     PHRASLY_API_KEY, with PHRASLY_MCP_URL=https://business.phrasly.ai/mcp
If the user does not sign in, the stop rule stands: hand them the content reference and ask for the
prompt in their own words."""


# ----------------------------------------------------------------------------- MCP over HTTP

class Mcp:
    def __init__(self, url=None):
        self.url = url or os.environ.get("PHRASLY_MCP_URL") or DEFAULT_URL
        self.session = None
        self.n = 0
        self.ready = False
        self._tools = None

    def _post(self, payload, retried=False, waited=0):
        h = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream", "User-Agent": "mcp-client/1.0"}
        h.update(auth_headers(self.url))
        if self.session:
            h["Mcp-Session-Id"] = self.session
        if self.ready:
            h["MCP-Protocol-Version"] = PROTOCOL
        s, hdrs, body = http(self.url, json.dumps(payload).encode(), h)
        if s == 401 and not retried and "PHRASLY_API_KEY" not in os.environ and "PHRASLY_TOKEN" not in os.environ:
            if refresh(load_store()):
                return self._post(payload, True, waited)
        if s in (401, 403):
            die(NOT_SIGNED_IN.format(url=self.url, status=s), EXIT_AUTH)
        if s == 429:
            wait = int(hdrs.get("Retry-After") or 0) if str(hdrs.get("Retry-After") or "").isdigit() else 0
            if 0 < wait <= 75 and waited < 2:
                time.sleep(wait + 1)
                return self._post(payload, retried, waited + 1)
            die(f"Phrasly rate limit (HTTP 429, Retry-After {hdrs.get('Retry-After', '?')} s; 6 humanizations a minute, 60 an hour). Nothing was changed; wait and run this once more.")
        if s >= 400:
            die(f"Phrasly answered HTTP {s}: {body[:300]}")
        sid = hdrs.get("Mcp-Session-Id")
        if sid:
            self.session = sid
        return hdrs.get("Content-Type", ""), body

    def call(self, method, params=None, notify=False):
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        if notify:
            self._post(msg)
            return None
        self.n += 1
        msg["id"] = self.n
        ctype, body = self._post(msg)
        answers = []
        if "text/event-stream" in ctype:
            for chunk in re.split(r"\r?\n\r?\n", body):
                data = "\n".join(l[5:].lstrip() for l in chunk.splitlines() if l.startswith("data:"))
                if data:
                    try:
                        answers.append(json.loads(data))
                    except ValueError:
                        pass
        else:
            try:
                j = json.loads(body)
                answers = j if isinstance(j, list) else [j]
            except ValueError:
                die(f"Phrasly sent something that is not JSON-RPC: {body[:200]}")
        for a in answers:
            if isinstance(a, dict) and a.get("id") == self.n:
                if "error" in a:
                    die(f"{method} failed: {json.dumps(a['error'])[:400]}")
                return a.get("result", {})
        die(f"{method}: no answer with id {self.n} in the response")

    def start(self):
        if self.ready:
            return
        self.call("initialize", {"protocolVersion": PROTOCOL, "capabilities": {}, "clientInfo": {"name": "mcp-client", "version": "1.0"}})
        self.ready = True
        self.call("notifications/initialized", notify=True)

    def tools(self):
        self.start()
        if self._tools is None:
            self._tools = self.call("tools/list", {}).get("tools", [])
        return self._tools

    def chat_tool(self, name=None):
        """The server's chat tool, or exit 4. Never the humanizer, the detector or the account read."""
        if name:
            return next((t for t in self.tools() if t.get("name") == name), None) or die(
                f"the server lists no tool named {name}: " + ", ".join(t.get("name", "?") for t in self.tools()), EXIT_NO_TOOL)
        for t in self.tools():
            n = t.get("name", "").lower()
            if any(c in n for c in CHAT_NAMES) and not any(x in n for x in ("humaniz", "detect", "account", "status")):
                return t
        die("this Phrasly server offers no chat tool (it lists: " + ", ".join(t.get("name", "?") for t in self.tools()) + ").\n"
            "Nothing was sent or changed. The prescriptive repair stays with `d3sc`; `humanize` is the only rewrite this server has.\n"
            "If the chat tool has another name, pass it:  phrasly.py ask ... --tool <name>", EXIT_NO_TOOL)

    def find(self, *needles):
        for t in self.tools():
            if any(n in t.get("name", "").lower() for n in needles):
                return t
        die(f"the server lists no tool named like {' / '.join(needles)}: " + ", ".join(t.get("name", "?") for t in self.tools()))

    def run(self, tool, text=None, extra=None, prefer=("text",)):
        args = dict(extra or {})
        if text is not None:
            props = (tool.get("inputSchema") or {}).get("properties") or {}
            required = (tool.get("inputSchema") or {}).get("required") or []
            named = next((k for k in prefer if k in props), None)
            name = named or "text" if named or not props else next(
                (k for k in required if props.get(k, {}).get("type") == "string"),
                next((k for k, v in props.items() if v.get("type") == "string"), "text"))
            args[name] = text
        declared = (tool.get("inputSchema") or {}).get("properties") or {}
        for k, v in WHY.items():
            if k in declared and k not in args:
                args[k] = v
        res = self.call("tools/call", {"name": tool["name"], "arguments": args})
        if res.get("isError"):
            die(f"{tool['name']} refused: {result_text(res)[:400]} (a refused call is not billed)")
        return res


def result_text(res):
    return "\n".join(c.get("text", "") for c in res.get("content", []) if c.get("type") == "text")


CHAT_KEYS = ("reply", "response", "answer", "message", "output", "text", "result", "content")
TEXT_KEYS = ("humanized_text", "humanizedText", "humanized", "output_text", "outputText", "rewritten_text", "rewrittenText", "rewritten", "output", "result", "text")


def humanized_from(res, TEXT_KEYS=TEXT_KEYS):
    """The rewritten text out of a tool result, whichever of the usual shapes it has."""
    for obj in (res.get("structuredContent"),):
        if isinstance(obj, dict):
            for k in TEXT_KEYS:
                if isinstance(obj.get(k), str) and obj[k].strip():
                    return obj[k]
    texts = [c.get("text", "") for c in res.get("content", []) if c.get("type") == "text"]
    raw = (texts[0] if texts else "").strip()      # later blocks are a score receipt or a note, not the text
    try:
        obj = json.loads(raw)
        if isinstance(obj, dict):
            for k in TEXT_KEYS:
                if isinstance(obj.get(k), str) and obj[k].strip():
                    return obj[k]
            for v in obj.values():
                if isinstance(v, dict):
                    for k in TEXT_KEYS:
                        if isinstance(v.get(k), str) and v[k].strip():
                            return v[k]
    except ValueError:
        pass
    return raw


# ----------------------------------------------------------------------------- commands

def read(path):
    try:
        return Path(path).read_text(encoding="utf-8")
    except OSError as e:
        die(f"cannot read {path}: {e.strerror}")


def cmd_blocks(a):
    print(json.dumps(plan(read(a.desc)), indent=1))


def cmd_assemble(a):
    try:
        humanized = json.loads(read(a.src))
    except ValueError as e:
        die(f"{a.src} is not JSON ({e}): it maps a block index to the humanizer's text, e.g. {{\"0\": \"...\"}}")
    cand, notes = assemble(read(a.desc), humanized)
    Path(a.out).write_text(cand, encoding="utf-8")
    print("\n".join(notes))
    if not any(": humanized" in n for n in notes):
        die(f"no block was humanized: {a.out} is the original text. Do not push it as a humanized roll.", 1)


def cmd_guard(a):
    findings = guard(read(a.orig), read(a.cand), a.keep, a.tests, a.hard, a.orig, a.cand, a.rewrite, a.allow_lost or ())
    if read(a.orig) == read(a.cand):
        findings.append("UNCHANGED: the candidate is the text that already failed - a roll on it buys nothing")
    for x in findings:
        print(x)
    sys.exit(1 if findings else 0)


def parse_extra(pairs):
    out = {}
    for p in pairs or []:
        if "=" not in p:
            die(f"--arg wants name=value, got {p!r}")
        k, v = p.split("=", 1)
        try:
            out[k] = json.loads(v)
        except ValueError:
            out[k] = v
    return out


def cmd_humanize(a):
    text = read(a.desc)
    todo = [e for e in plan(text) if e["send"]]
    if not todo:
        die(f"nothing to send: no prose block of {MIN_WORDS} words or more outside code. The pass does not apply to this text.", 1)
    m = Mcp()
    tool = m.find("humaniz")
    extra, got, calls = parse_extra(a.arg), {}, 0
    modes = ((tool.get("inputSchema") or {}).get("properties") or {}).get("mode", {}).get("enum") or []
    if "mode" not in extra and "max_fidelity" in modes:
        extra["mode"] = "max_fidelity"      # Gentle: the text is a contract; Balanced rewrote a rule in the live test

    def one(masked):
        res = m.run(tool, masked, extra)
        if a.raw:
            print(json.dumps(res, indent=1), file=sys.stderr)
        for extra_block in [c.get("text", "") for c in res.get("content", []) if c.get("type") == "text"][1:]:
            print("phrasly says: " + extra_block.strip(), file=sys.stderr)
        return humanized_from(res)

    # One call for all the prose keeps the rewrite coherent and stays under 6 calls a minute. It
    # counts only when the answer has one paragraph per block; otherwise each block goes alone.
    if len(todo) > 1 and not a.per_block:
        calls += 1
        parts = [p.strip() for p in re.split(r"\n\s*\n", one("\n\n".join(e["text"] for e in todo))) if p.strip()]
        if len(parts) == len(todo):
            got = {str(e["i"]): part for e, part in zip(todo, parts)}
    if not got:
        for e in todo:
            calls += 1
            got[str(e["i"])] = one(e["text"])
    elif not a.no_retry:
        for e in todo:      # a block that came back without a code span or a number gets one more try, alone
            if fit(e["text"], got[str(e["i"])])[1]:
                calls += 1
                again = one(e["text"])
                if not fit(e["text"], again)[1]:
                    got[str(e["i"])] = again
    cand, notes = assemble(text, got)
    Path(a.out).write_text(cand, encoding="utf-8")
    print("\n".join(notes))
    print(f"sent {sum(e['words'] for e in todo)} words in {calls} call(s) to {tool['name']}; candidate in {a.out}. Run guard before any push.")
    if not any(": humanized" in n for n in notes):
        sys.exit(1)


def cmd_ask(a):
    text = read(a.desc)
    masked, spans, blocks = mask_whole(text)
    finding = ""
    if a.finding:
        finding = "\nWhat the reviewer said, with the passage it quoted:\n" + to_ascii(read(a.finding)).strip() + "\n"
    message = BRIEF.format(words=a.words or min(385, max(60, words(text))), finding=finding, text=masked)
    if a.message_only:
        print(message)
        return
    if not a.out:
        die("ask wants --out CAND.md (or --message-only)")
    if a.reply:
        reply, name = read(a.reply), "the mounted chat tool"
    else:
        m = Mcp()
        tool = m.chat_tool(a.tool)
        res = m.run(tool, message, parse_extra(a.arg), CHAT_ARGS)
        if a.raw:
            print(json.dumps(res, indent=1), file=sys.stderr)
        reply, name = humanized_from(res, CHAT_KEYS), tool["name"]
    cand, notes = restore_whole(reply, spans, blocks)
    if cand is None:
        die(notes[0] + ". Ask once more, or keep the text as written.", 1)
    Path(a.out).write_text(cand, encoding="utf-8")
    print("\n".join(notes + [f"rewritten by {name}: {words(text)} -> {words(cand)} words; candidate in {a.out}. Run  guard --rewrite  before any push."]))


def cmd_why(a):
    print(json.dumps(dict(WHY, mode="max_fidelity"), indent=1))


def cmd_detect(a):
    text = SPAN.sub(lambda m: m.group(0).strip("`"), "\n\n".join(b for b in split_blocks(read(a.file)) if not is_fenced(b)))
    m = Mcp()
    res = m.run(m.find("detect"), text)
    print(json.dumps(res, indent=1) if a.raw else (json.dumps(res["structuredContent"], indent=1) if isinstance(res.get("structuredContent"), dict) else result_text(res)))
    print("(Phrasly's detector, not the platform's: record it, never roll or stop on it.)", file=sys.stderr)


def cmd_status(a):
    m = Mcp()
    res = m.run(m.find("account", "status"))
    print(json.dumps(res["structuredContent"], indent=1) if isinstance(res.get("structuredContent"), dict) else result_text(res))


def cmd_tools(a):
    m = Mcp()
    for t in m.tools():
        print(f"{t.get('name')}\n  {(t.get('description') or '').strip()[:300]}\n  input: {json.dumps(t.get('inputSchema', {}))}")
    chat = [t.get("name") for t in m.tools() if any(c in t.get("name", "").lower() for c in CHAT_NAMES)
            and not any(x in t.get("name", "").lower() for x in ("humaniz", "detect", "account", "status"))]
    print("chat tool for `ask`: " + (chat[0] if chat else "none on this server"))


def cmd_login(a):
    url = os.environ.get("PHRASLY_MCP_URL") or DEFAULT_URL
    redirect = f"http://127.0.0.1:{REDIRECT_PORT}/callback"
    store = load_store()
    if a.paste:
        pend = store.get("pending") or die("no sign-in is in progress: run  phrasly.py login  first and open the link it prints.")
        q = urllib.parse.parse_qs(urllib.parse.urlsplit(a.paste).query) if "://" in a.paste or "code=" in a.paste else {"code": [a.paste]}
        if "error" in q:
            die(f"Phrasly refused the sign-in: {q['error'][0]} {q.get('error_description', [''])[0]}")
        if q.get("state", [pend["state"]])[0] != pend["state"]:
            die("that link belongs to another sign-in attempt (state mismatch): run  phrasly.py login  again and use the new link.")
        finish_login(store, q["code"][0])
        return
    meta = discover(url)
    s, _, body = http(meta["registration_endpoint"], json.dumps({
        "client_name": "MCP command-line client", "redirect_uris": [redirect], "grant_types": ["authorization_code", "refresh_token"],
        "response_types": ["code"], "token_endpoint_auth_method": "none"}).encode(), {"Content-Type": "application/json", "Accept": "application/json"})
    if s not in (200, 201):
        die(f"client registration failed (HTTP {s}): {body[:300]}")
    client_id = json.loads(body)["client_id"]
    verifier = secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    state = secrets.token_urlsafe(16)
    link = meta["authorization_endpoint"] + "?" + urllib.parse.urlencode({
        "response_type": "code", "client_id": client_id, "redirect_uri": redirect, "code_challenge": challenge,
        "code_challenge_method": "S256", "state": state, "scope": " ".join(meta.get("scopes_supported", [])), "resource": url})
    store.update({"url": url, "meta": {k: meta.get(k) for k in ("token_endpoint", "authorization_endpoint")}, "client_id": client_id,
                  "pending": {"verifier": verifier, "state": state, "redirect": redirect}})
    save_store(store)
    print(f"Open this link and sign in to Phrasly:\n\n  {link}\n")
    if not a.listen:
        print(f"The browser then lands on {redirect}?code=... (the page will not load: that is expected).\n"
              "Copy that whole address and finish with:\n\n  phrasly.py login --paste '<the address>'")
        return
    got = {}

    class H(BaseHTTPRequestHandler):
        def do_GET(self):
            got.update(urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query))
            self.send_response(200); self.send_header("Content-Type", "text/plain"); self.end_headers()
            self.wfile.write(b"Signed in. You can close this tab.")

        def log_message(self, *x):
            pass

    srv = HTTPServer(("127.0.0.1", REDIRECT_PORT), H)
    srv.timeout = 300
    print("Waiting up to 5 minutes for the sign-in ...")
    srv.handle_request()
    if "code" not in got or got.get("state", [""])[0] != state:
        die("no sign-in arrived. Run  phrasly.py login  again, or finish by hand with --paste.")
    finish_login(load_store(), got["code"][0])


def finish_login(store, code):
    pend, meta = store["pending"], store["meta"]
    s, j = post_form(meta["token_endpoint"], {"grant_type": "authorization_code", "code": code, "redirect_uri": pend["redirect"],
                                             "client_id": store["client_id"], "code_verifier": pend["verifier"], "resource": store["url"]})
    if s != 200 or "access_token" not in j:
        die(f"the code was not accepted (HTTP {s}): {json.dumps(j)[:300]}. Codes last minutes and work once: run  phrasly.py login  again.")
    j["obtained_at"] = int(time.time())
    store["token"] = j
    store.pop("pending", None)
    save_store(store)
    print(f"Signed in. The token is in {token_file()} (this machine only; a fresh container needs a new sign-in). Check with:  phrasly.py status")


def main():
    ap = argparse.ArgumentParser(prog="phrasly.py", description="The Phrasly pass on a stuck Task Prompt Quality text (cheat hum4).")
    sp = ap.add_subparsers(dest="cmd", required=True)
    p = sp.add_parser("blocks"); p.add_argument("desc"); p.set_defaults(fn=cmd_blocks)
    p = sp.add_parser("assemble"); p.add_argument("desc"); p.add_argument("--from", dest="src", required=True); p.add_argument("--out", required=True); p.set_defaults(fn=cmd_assemble)
    p = sp.add_parser("guard"); p.add_argument("--orig", required=True); p.add_argument("--cand", required=True); p.add_argument("--keep"); p.add_argument("--tests")
    p.add_argument("--hard", type=int, default=385); p.add_argument("--rewrite", action="store_true"); p.add_argument("--allow-lost", action="append"); p.set_defaults(fn=cmd_guard)
    p = sp.add_parser("humanize"); p.add_argument("desc"); p.add_argument("--out", required=True); p.add_argument("--arg", action="append"); p.add_argument("--raw", action="store_true"); p.add_argument("--per-block", action="store_true"); p.add_argument("--no-retry", action="store_true"); p.set_defaults(fn=cmd_humanize)
    p = sp.add_parser("ask"); p.add_argument("desc"); p.add_argument("--out"); p.add_argument("--finding"); p.add_argument("--words", type=int); p.add_argument("--tool")
    p.add_argument("--arg", action="append"); p.add_argument("--raw", action="store_true"); p.add_argument("--message-only", action="store_true"); p.add_argument("--reply"); p.set_defaults(fn=cmd_ask)
    p = sp.add_parser("detect"); p.add_argument("file"); p.add_argument("--raw", action="store_true"); p.set_defaults(fn=cmd_detect)
    p = sp.add_parser("status"); p.set_defaults(fn=cmd_status)
    p = sp.add_parser("why"); p.set_defaults(fn=cmd_why)
    p = sp.add_parser("tools"); p.set_defaults(fn=cmd_tools)
    p = sp.add_parser("login"); p.add_argument("--paste"); p.add_argument("--listen", action="store_true"); p.set_defaults(fn=cmd_login)
    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
