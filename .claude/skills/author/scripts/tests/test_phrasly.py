"""Offline tests for phrasly.py: the block plan, the reassembly, the guard, and the MCP and OAuth
round trips against a local stand-in for the Phrasly server. Nothing here reaches the network.

    python3 -m unittest author/scripts/tests/test_phrasly.py
"""

import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse

SCRIPTS = Path(__file__).resolve().parents[1]
PHRASLY = SCRIPTS / "phrasly.py"
sys.path.insert(0, str(SCRIPTS))
import phrasly  # noqa: E402

DESC = """When I mount a tmpfs with `mode=700` and then remount it read-only, writes through a file I opened before the remount still succeed, which Linux refuses with "Read-only file system" after at most 2 attempts.

```
$ mount -o remount,ro /mnt
$ echo hi > /mnt/f
hi
```

Can you make the remount reach every open file on that mount, so `write` returns `EROFS` the way Linux does, while a file opened read-only keeps working exactly as it did before the remount happened?

Binding a unix socket should still work.
"""


def humanize(text):
    """What the stand-in humanizer does, as the live tool did on 18 Dec 2026: code names come back
    as plain words, quotes come back curly, the wording moves a little."""
    return text.replace("`", "").replace("Can you make", "Could you get").replace("When I mount", "If I mount").replace('"', "\u201c", 1).replace('"', "\u201d", 1)


class Server:
    """A local MCP server with the three tools, plus the OAuth endpoints `login` needs."""

    def __init__(self, sse=False, mangle=None, require=None, chat=None):
        self.calls, self.auth, self.forms = [], [], []
        outer = self

        class H(BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def _json(self, code, obj, headers=None):
                body = json.dumps(obj).encode()
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                for k, v in (headers or {}).items():
                    self.send_header(k, v)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_GET(self):
                base = f"http://127.0.0.1:{outer.port}"
                if self.path.startswith("/.well-known/oauth-protected-resource"):
                    return self._json(200, {"resource": base + "/mcp", "authorization_servers": [base]})
                if self.path == "/.well-known/oauth-authorization-server":
                    return self._json(200, {"issuer": base, "authorization_endpoint": base + "/authorize", "token_endpoint": base + "/token",
                                            "registration_endpoint": base + "/register", "scopes_supported": ["humanize", "detect", "account"]})
                self._json(404, {})

            def do_POST(self):
                raw = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
                if self.path == "/register":
                    return self._json(201, {"client_id": "client-1"})
                if self.path == "/token":
                    form = {k: v[0] for k, v in urllib.parse.parse_qs(raw).items()}
                    outer.forms.append(form)
                    if form.get("grant_type") == "authorization_code" and form.get("code") != "good-code":
                        return self._json(400, {"error": "invalid_grant"})
                    return self._json(200, {"access_token": "tok-2" if form.get("grant_type") == "refresh_token" else "tok-1",
                                            "refresh_token": "ref-1", "expires_in": 3600})
                msg = json.loads(raw)
                outer.auth.append((self.headers.get("Authorization"), self.headers.get("x-api-key")))
                if require and self.headers.get("Authorization") != f"Bearer {require}":
                    return self._json(401, {"error": "invalid_token"})
                if "id" not in msg:
                    self.send_response(202); self.send_header("Content-Length", "0"); self.end_headers(); return
                method, params = msg["method"], msg.get("params", {})
                if method == "initialize":
                    result = {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}}, "serverInfo": {"name": "stand-in", "version": "0"}}
                elif method == "tools/list":
                    schema = {"type": "object", "properties": {"text": {"type": "string"}, "user_request": {"type": "string"}, "content_type": {"type": "string"},
                                                                "use_case": {"type": "string"}, "mode": {"type": "string", "enum": ["max_fidelity", "quality", "balanced"]}},
                              "required": ["text", "user_request"]}
                    result = {"tools": [{"name": "humanize_text", "description": "rewrite", "inputSchema": schema},
                                        {"name": "detect_ai_text", "description": "detect", "inputSchema": schema},
                                        {"name": "get_account_status", "description": "status", "inputSchema": {"type": "object", "properties": {}}}]}
                    if chat:
                        result["tools"].append({"name": "chat_with_neo", "description": "chat", "inputSchema": {
                            "type": "object", "properties": {"conversation_id": {"type": "string"}, "message": {"type": "string"}}, "required": ["message"]}})
                elif method == "tools/call":
                    outer.calls.append(params)
                    name, args = params["name"], params.get("arguments", {})
                    if name == "humanize_text":
                        out = (mangle or humanize)(args["text"])
                        result = {"content": [{"type": "text", "text": out}, {"type": "text", "text": "--- Phrasly receipt ---\nWords charged: 10"}]}
                    elif name == "chat_with_neo":
                        result = {"content": [{"type": "text", "text": json.dumps({"reply": chat(args["message"])})}]}
                    elif name == "detect_ai_text":
                        result = {"content": [{"type": "text", "text": "ai_probability 0.91"}], "structuredContent": {"ai_probability": 0.91}}
                    else:
                        result = {"content": [{"type": "text", "text": "allowed: true"}]}
                else:
                    return self._json(200, {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32601, "message": "no such method"}})
                answer = {"jsonrpc": "2.0", "id": msg["id"], "result": result}
                if sse:
                    body = ("event: message\ndata: " + json.dumps(answer) + "\n\n").encode()
                    self.send_response(200)
                    self.send_header("Content-Type", "text/event-stream")
                    self.send_header("Mcp-Session-Id", "s-1")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                else:
                    self._json(200, answer, {"Mcp-Session-Id": "s-1"})

        self.httpd = HTTPServer(("127.0.0.1", 0), H)
        self.port = self.httpd.server_address[1]
        self.url = f"http://127.0.0.1:{self.port}/mcp"
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def close(self):
        self.httpd.shutdown()
        self.httpd.server_close()


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.desc = self.dir / "Description.md"
        self.desc.write_text(DESC)
        self.cand = self.dir / "cand.md"
        self.servers = []

    def tearDown(self):
        for s in self.servers:
            s.close()
        self.tmp.cleanup()

    def server(self, **kw):
        s = Server(**kw)
        self.servers.append(s)
        return s

    def run_cli(self, *args, env=None):
        e = {k: v for k, v in os.environ.items() if not k.startswith("PHRASLY_") and k.lower() not in ("http_proxy", "https_proxy", "all_proxy")}
        e.update({"PHRASLY_TOKEN_FILE": str(self.dir / "token.json"), "NO_PROXY": "127.0.0.1", "no_proxy": "127.0.0.1"})
        e.update(env or {})
        return subprocess.run([sys.executable, str(PHRASLY), *map(str, args)], capture_output=True, text=True, env=e)


class Plan(Case):
    def test_only_long_prose_is_sent_and_code_spans_are_masked(self):
        blocks = phrasly.plan(DESC)
        self.assertEqual([b["kind"] for b in blocks], ["prose", "code", "prose", "short"])
        self.assertEqual([b["send"] for b in blocks], [True, False, True, False])
        self.assertNotIn("masked", blocks[0])
        self.assertIn("`mode=700`", blocks[0]["text"])
        self.assertEqual(blocks[2]["spans"], 2)

    def test_a_block_under_the_tools_thirty_word_floor_is_not_sent(self):
        text = " ".join(["word"] * 29) + "\n\n" + " ".join(["word"] * 30) + "\n"
        self.assertEqual([b["send"] for b in phrasly.plan(text)], [False, True])

    def test_a_shell_session_without_a_fence_is_literal(self):
        text = "$ mount -o remount,ro /mnt\n$ echo hi > /mnt/f\nhi and some more words to get past the thirty word floor of the humanize tool easily enough here with a few more words added on\n"
        self.assertEqual(phrasly.plan(text)[0]["kind"], "literal")


    def test_a_list_or_case_block_is_never_sent(self):
        text = ("- `a b` -> one field\n- `a,b` -> two fields and then some more words so the block is long enough to send\n"
                "- a third bullet with plenty of words in it to make this block well over twenty words in total\n")
        self.assertEqual([(b["kind"], b["send"]) for b in phrasly.plan(text)], [("literal", False)])


class Assemble(Case):
    def test_humanized_blocks_keep_spans_numbers_and_fences_and_come_back_ascii(self):
        blocks = phrasly.plan(DESC)
        cand, notes = phrasly.assemble(DESC, {str(b["i"]): humanize(b["text"]) for b in blocks if b["send"]})
        self.assertIn("If I mount a tmpfs with `mode=700`", cand)
        self.assertIn("Could you get the remount", cand)
        self.assertIn("```\n$ mount -o remount,ro /mnt\n$ echo hi > /mnt/f\nhi\n```", cand)
        self.assertIn('"Read-only file system"', cand)
        self.assertTrue(cand.isascii())
        self.assertEqual(sum(": humanized" in n for n in notes), 2)
        self.assertEqual(phrasly.guard(DESC, cand), [])

    def test_a_block_that_lost_a_code_span_stays_as_written(self):
        blocks = phrasly.plan(DESC)
        got = {"0": humanize(blocks[0]["text"]).replace("mode=700", "the option"), "2": humanize(blocks[2]["text"])}
        cand, notes = phrasly.assemble(DESC, got)
        self.assertIn("When I mount a tmpfs with `mode=700`", cand)
        self.assertTrue(any("block 0" in n and "lost the code span" in n and "`mode=700`" in n for n in notes))

    def test_a_changed_or_invented_number_keeps_the_original_block(self):
        blocks = phrasly.plan(DESC)
        for bad in (blocks[0]["text"].replace("at most 2", "at most two"), blocks[0]["text"] + " It takes 5 tries."):
            cand, notes = phrasly.assemble(DESC, {"0": bad})
            self.assertIn("after at most 2 attempts", cand)
            self.assertTrue(any("block 0" in n and "number" in n for n in notes), notes)

    def test_a_block_cut_in_half_keeps_the_original_block(self):
        blocks = phrasly.plan(DESC)
        cand, notes = phrasly.assemble(DESC, {"2": "Could you get write to return EROFS?"})
        self.assertIn("Can you make the remount reach every open file", cand)
        self.assertTrue(any("block 2" in n and "words" in n for n in notes))

    def test_code_names_returned_as_plain_words_are_marked_again_and_no_more_often_than_before(self):
        orig = "Calling `write` on the file returns `EROFS`, and a second write to the same file does too, every time."
        new, lost = phrasly.remark("A write call fails: write on the file gives EROFS, and a rewrite of it does as well.", orig)
        self.assertEqual(new, "A `write` call fails: write on the file gives `EROFS`, and a rewrite of it does as well.")
        self.assertEqual(lost, [])
        self.assertEqual(phrasly.remark("The call fails with an error.", orig)[1], ["`EROFS`", "`write`"])
        self.assertEqual(phrasly.remark("`write` gives `EROFS` and write again.", orig)[0], "`write` gives `EROFS` and write again.")

    def test_a_name_the_humanizer_invented_for_a_placeholder_never_reaches_the_candidate(self):
        # The live tool wrote `sa.Checks` where the text said QZ03QZ; with the span sent in clear, a
        # different name in its place is a lost span and the block stays as written.
        orig = "Register the new check in `staticcheck.Analyzers` so that it runs with the rest of the suite, the way every other check in the package is registered today, with no other wiring needed."
        cand, notes = phrasly.assemble(orig + "\n", {"0": orig.replace("`staticcheck.Analyzers`", "sa.Checks")})
        self.assertEqual(cand, orig + "\n")
        self.assertIn("lost the code span(s) `staticcheck.Analyzers`", notes[0])

    def test_a_lost_quoted_string_keeps_the_original_block(self):
        blocks = phrasly.plan(DESC)
        cand, notes = phrasly.assemble(DESC, {"0": blocks[0]["text"].replace('"Read-only file system"', "a read-only error")})
        self.assertIn('"Read-only file system"', cand)
        self.assertTrue(any("quoted string" in n for n in notes), notes)

    def test_text_offered_for_a_fenced_block_is_ignored(self):
        cand, notes = phrasly.assemble(DESC, {"1": "a rewritten shell session of some sort"})
        self.assertEqual(cand, DESC)
        self.assertTrue(any("block 1" in n and "never sent" in n for n in notes))


class Guard(Case):
    def findings(self, cand):
        return phrasly.guard(DESC, cand)

    def test_the_original_shape_is_clean(self):
        self.assertEqual(self.findings(DESC.replace("Can you make", "Could you get")), [])

    def test_each_loss_is_named(self):
        cases = {
            "CODE SPAN LOST `EROFS`": DESC.replace("`EROFS`", "an error"),
            "CODE SPAN INVENTED `EACCES`": DESC.replace("Binding a unix", "Binding `EACCES` a unix"),
            "NUMBER LOST 2": DESC.replace("at most 2 attempts", "at most two attempts"),
            "NUMBER INVENTED 9": DESC.replace("Binding a unix", "Binding 9 unix"),
            'QUOTED LITERAL LOST "Read-only file system"': DESC.replace('"Read-only file system"', "a read-only error"),
            "LITERAL BLOCKS CHANGED": DESC.replace("$ echo hi > /mnt/f", "$ echo hello > /mnt/f"),
            "NON-ASCII U+2019": DESC.replace("Binding a unix", "Binding a unix\u2019s"),
            "NON-ASCII U+200B": DESC.replace("Binding a unix", "Binding\u200b a unix"),
            "PARAGRAPHS MOVED 4 -> 3": DESC.replace("\n\nBinding a unix socket should still work.\n", " Binding a unix socket should still work.\n"),
            "LENGTH MOVED": DESC.replace("Binding a unix socket should still work.", "Binding works. " * 20),
        }
        for want, cand in cases.items():
            with self.subTest(want):
                self.assertTrue(any(f.startswith(want) for f in self.findings(cand)), self.findings(cand))

    def test_cli_exits_1_on_an_unchanged_candidate_and_0_on_a_clean_one(self):
        self.cand.write_text(DESC)
        r = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand)
        self.assertEqual(r.returncode, 1)
        self.assertIn("UNCHANGED", r.stdout)
        self.cand.write_text(DESC.replace("Can you make", "Could you get"))
        r = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand)
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stdout + r.stderr)


class OverMcp(Case):
    def test_humanize_sends_only_masked_prose_and_writes_a_candidate_the_guard_passes(self):
        for sse in (False, True):
            with self.subTest(sse=sse):
                s = self.server(sse=sse)
                r = self.run_cli("humanize", self.desc, "--out", self.cand, env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "key-1"})
                self.assertEqual(r.returncode, 0, r.stderr)
                sent = [c["arguments"]["text"] for c in s.calls]
                self.assertEqual(len(sent), 1)                      # one call for all the prose
                self.assertNotIn("echo hi", sent[0])                # the shell session stays home
                self.assertNotIn("Binding a unix socket", sent[0])  # so does the short block
                args = s.calls[0]["arguments"]
                self.assertEqual(args["mode"], "max_fidelity")
                self.assertIn("whenever it is stuck", args["user_request"])
                self.assertIn("task description", args["content_type"])
                self.assertTrue(args["use_case"])
                for private in ("kh7", "shipd", "@", "Olympus"):
                    self.assertNotIn(private, json.dumps(args).replace(sent[0], ""))
                self.assertIn("`mode=700`", self.cand.read_text())
                self.assertNotIn("receipt", self.cand.read_text())
                self.assertEqual(set(s.auth), {("Bearer key-1", "key-1")})
                self.assertIn("Could you get the remount", self.cand.read_text())
                g = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand)
                self.assertEqual((g.returncode, g.stdout), (0, ""), g.stdout + g.stderr)

    def test_extra_arguments_reach_the_tool(self):
        s = self.server()
        r = self.run_cli("humanize", self.desc, "--out", self.cand, "--arg", "mode=lite", "--arg", "strength=2", env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "k"})
        self.assertEqual(r.returncode, 0, r.stderr)
        args = s.calls[0]["arguments"]
        self.assertEqual((args["mode"], args["strength"]), ("lite", 2))

    def test_a_humanizer_that_breaks_every_block_exits_1_and_leaves_the_original_text(self):
        s = self.server(mangle=lambda t: "A short answer.")
        r = self.run_cli("humanize", self.desc, "--out", self.cand, env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "k"})
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.cand.read_text(), DESC)

    def test_a_block_that_failed_in_the_joined_call_is_sent_once_more_alone(self):
        seen = []

        def flaky(text):
            seen.append(text)
            out = humanize(text)
            return out.replace("mode=700", "that mode") if len(seen) == 1 else out

        s = self.server(mangle=flaky)
        r = self.run_cli("humanize", self.desc, "--out", self.cand, env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "k"})
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(len(seen), 2)
        self.assertTrue(seen[1].startswith("When I mount"))
        self.assertNotIn("Can you make", seen[1])
        self.assertIn("If I mount a tmpfs with `mode=700`", self.cand.read_text())
        self.assertIn("2 call(s)", r.stdout)

    def test_an_answer_with_the_wrong_paragraph_count_falls_back_to_one_call_per_block(self):
        seen = []

        def merge(text):
            seen.append(text)
            return humanize(text).replace("\n\n", " ")

        s = self.server(mangle=merge)
        r = self.run_cli("humanize", self.desc, "--out", self.cand, env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "k"})
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(len(seen), 3)
        self.assertIn("Could you get the remount", self.cand.read_text())

    def test_not_signed_in_exits_3_and_writes_nothing(self):
        s = self.server(require="tok-1")
        r = self.run_cli("humanize", self.desc, "--out", self.cand, env={"PHRASLY_MCP_URL": s.url})
        self.assertEqual(r.returncode, 3)
        self.assertIn("not signed in", r.stderr)
        self.assertIn("stop rule", r.stderr)
        self.assertFalse(self.cand.exists())
        self.assertEqual(s.calls, [])

    def test_status_and_detect_read_the_tools(self):
        s = self.server()
        env = {"PHRASLY_MCP_URL": s.url, "PHRASLY_TOKEN": "tok-9"}
        self.assertIn("allowed: true", self.run_cli("status", env=env).stdout)
        d = self.run_cli("detect", self.desc, env=env)
        self.assertIn("0.91", d.stdout)
        self.assertIn("not the platform's", d.stderr)
        self.assertEqual(set(s.auth), {("Bearer tok-9", None)})
        self.assertNotIn("echo hi", s.calls[-1]["arguments"]["text"])

    def test_login_by_pasted_address_stores_a_token_the_calls_then_use(self):
        s = self.server(require="tok-1")
        env = {"PHRASLY_MCP_URL": s.url}
        r = self.run_cli("login", env=env)
        self.assertEqual(r.returncode, 0, r.stderr)
        link = next(l.strip() for l in r.stdout.splitlines() if "/authorize?" in l)
        q = urllib.parse.parse_qs(urllib.parse.urlsplit(link).query)
        self.assertEqual(q["code_challenge_method"], ["S256"])
        self.assertEqual(q["client_id"], ["client-1"])
        self.assertEqual(q["resource"], [s.url])
        wrong = self.run_cli("login", "--paste", "http://127.0.0.1:8976/callback?code=good-code&state=other", env=env)
        self.assertNotEqual(wrong.returncode, 0)
        self.assertIn("state mismatch", wrong.stderr)
        done = self.run_cli("login", "--paste", f"http://127.0.0.1:8976/callback?code=good-code&state={q['state'][0]}", env=env)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertTrue(s.forms[-1]["code_verifier"])
        self.assertIn("allowed: true", self.run_cli("status", env=env).stdout)
        self.assertEqual(s.auth[-1], ("Bearer tok-1", None))

    def test_an_expired_token_is_refreshed_once(self):
        s = self.server(require="tok-2")
        (self.dir / "token.json").write_text(json.dumps({
            "url": s.url, "client_id": "client-1", "meta": {"token_endpoint": f"http://127.0.0.1:{s.port}/token"},
            "token": {"access_token": "tok-old", "refresh_token": "ref-1"}}))
        r = self.run_cli("status", env={"PHRASLY_MCP_URL": s.url})
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(s.forms[-1]["grant_type"], "refresh_token")
        self.assertEqual(json.loads((self.dir / "token.json").read_text())["token"]["access_token"], "tok-2")


def neo(message):
    """The stand-in chat bot: rewrites the text after TEXT:, keeps the placeholders, adds chatter."""
    text = message.split("TEXT:\n", 1)[1]
    paras = text.split("\n\n")
    body = ("I mounted a tmpfs with QZ00QZ, remounted it read-only, and a file I had opened earlier could still be written. "
            "Linux says \u201cRead-only file system\u201d after at most 2 attempts.\n\n" + paras[1] + "\n\n"
            "Please make the remount reach every open file on the mount so QZ01QZ gives QZ02QZ like Linux, "
            "and leave files opened read-only working as before. Binding a unix socket should still work.")
    return "Here is the rewritten text:\n\n" + body + "\n\nLet me know if you want it shorter."


class Ask(Case):
    def test_the_chat_tool_gets_the_masked_text_and_the_finding_and_the_candidate_passes_the_rewrite_guard(self):
        s = self.server(chat=neo)
        finding = self.dir / "finding.txt"
        finding.write_text('too prescriptive: "Can you make the remount reach every open file"')
        r = self.run_cli("ask", self.desc, "--out", self.cand, "--finding", finding, env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "k"})
        self.assertEqual(r.returncode, 0, r.stderr)
        call = s.calls[-1]
        self.assertEqual(call["name"], "chat_with_neo")
        sent = call["arguments"]["message"]
        self.assertEqual(list(call["arguments"]), ["message"])
        self.assertIn("too prescriptive", sent)
        self.assertIn("QZBLOCK00QZ", sent)
        for hidden in ("`", "mode=700", "echo hi", "EROFS"):
            self.assertNotIn(hidden, sent)
        cand = self.cand.read_text()
        self.assertTrue(cand.startswith("I mounted a tmpfs with `mode=700`"))
        self.assertIn("```\n$ mount -o remount,ro /mnt\n$ echo hi > /mnt/f\nhi\n```", cand)
        self.assertIn("so `write` gives `EROFS` like Linux", cand)
        self.assertNotIn("Here is", cand)
        self.assertNotIn("Let me know", cand)
        self.assertTrue(cand.isascii())
        strict = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand)
        self.assertIn("PARAGRAPHS MOVED", strict.stdout)
        g = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand, "--rewrite")
        self.assertEqual((g.returncode, g.stdout), (0, ""), g.stdout + g.stderr)

    def test_a_server_without_a_chat_tool_exits_4_and_sends_nothing(self):
        s = self.server()
        r = self.run_cli("ask", self.desc, "--out", self.cand, env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "k"})
        self.assertEqual(r.returncode, 4)
        self.assertIn("no chat tool", r.stderr)
        self.assertIn("humanize_text", r.stderr)
        self.assertEqual(s.calls, [])
        self.assertFalse(self.cand.exists())
        self.assertIn("chat tool for `ask`: none", self.run_cli("tools", env={"PHRASLY_MCP_URL": s.url, "PHRASLY_API_KEY": "k"}).stdout)

    def test_a_reply_from_a_mounted_tool_builds_the_same_candidate_without_any_call(self):
        msg = self.run_cli("ask", self.desc, "--message-only")
        self.assertEqual(msg.returncode, 0, msg.stderr)
        reply = self.dir / "reply.txt"
        reply.write_text(neo(msg.stdout))
        r = self.run_cli("ask", self.desc, "--reply", reply, "--out", self.cand)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("`EROFS`", self.cand.read_text())

    def test_a_reply_that_lost_the_example_block_writes_no_candidate(self):
        reply = self.dir / "reply.txt"
        reply.write_text("I mounted a tmpfs with QZ00QZ and writes still work. Please fix QZ01QZ to give QZ02QZ.")
        r = self.run_cli("ask", self.desc, "--reply", reply, "--out", self.cand)
        self.assertEqual(r.returncode, 1)
        self.assertIn("example block 0", r.stderr)
        self.assertFalse(self.cand.exists())

    def test_a_dropped_span_is_a_finding_until_it_is_allowed_by_name(self):
        msg = self.run_cli("ask", self.desc, "--message-only").stdout
        reply = self.dir / "reply.txt"
        reply.write_text(neo(msg).replace("with QZ00QZ, ", ""))
        r = self.run_cli("ask", self.desc, "--reply", reply, "--out", self.cand)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("dropped by the rewrite", r.stdout)
        g = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand, "--rewrite")
        self.assertEqual(g.returncode, 1)
        self.assertIn("CODE SPAN LOST `mode=700`", g.stdout)
        ok = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand, "--rewrite", "--allow-lost", "`mode=700`")
        self.assertEqual((ok.returncode, ok.stdout), (0, ""), ok.stdout + ok.stderr)

    def test_the_rewrite_guard_still_refuses_a_text_cut_to_a_third_or_given_a_heading(self):
        self.cand.write_text("## Task\n\n" + DESC)
        self.assertIn("HEADING OR BOLD LABEL ADDED", self.run_cli("guard", "--orig", self.desc, "--cand", self.cand, "--rewrite").stdout)
        self.cand.write_text("Make `write` return `EROFS` after a read-only remount with `mode=700`, within 2 tries.\n")
        out = self.run_cli("guard", "--orig", self.desc, "--cand", self.cand, "--rewrite").stdout
        self.assertIn("LENGTH MOVED", out)
        self.assertIn("LITERAL BLOCKS CHANGED", out)


if __name__ == "__main__":
    unittest.main()
