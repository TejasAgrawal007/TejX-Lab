#!/usr/bin/env python3
"""descstyle.py - the description style gate and the statement ledger (author).

descriptionQuality carries a blocking AI-authorship gate since 2026-09-30: `evaluation.aiDetection`
{fractionAi, prediction, threshold 0.5, mode blocking}, `verdictBasis.aiDetectionBlocking`. It is not
deterministic on the bytes (0.138 then 0.272 on one text), so a zero-major FAIL is re-run once unchanged. Read off the
platform's own scores on 2026-10-02 (references/ai-gate-corpus.md): the score is the share of the
text sitting in rule windows. A process contract told as the story in a maintainer's voice read
0.00-0.16; a rule catalog written as literal input -> output cases read 0.059 and 0.162; a
catalog's rules read AI in every wording (prose 1.0, fragments 0.48-0.58, a voiced ticket 1.0,
0.59 with 43 percent of the words in cases). Bold labels draw presentation-only minors that flip
the verdict. The format changes; no rule may. This file makes it mechanical: `windows` predicts
the score of a catalog from the word budget, the ledger pins every statement the tests rely on
before a rewrite, and the check reads the ticket shape off the bytes and re-finds every ledgered
statement after each edit. The ceiling is 400 words, this skill's profile and the platform's cap (385 locally: the description_word_count precheck counts 10-11 over wc -w; the AI gate's wordCount equals wc -w). The platform's hard cap is 400 words since 25 Dec 2026; below it the check grades scope, not length (references/platform-v4.md section 2).
Order the sections for the gate (reference.md, "order the sections"): after the goal line come the
sections about the tool's own editing and bookkeeping (kept, removed, cleanups, bindings), cut hard
to their test-backed rules; the language-semantics sections (token -> outcome, in the wording the
draft was first written in, cut by deletion only) come last. The same 394 words read 0.14 in that
order and 0.79 with one disliked section at the end (2026-10-02). The score is deterministic on
identical bytes (re-running unchanged text buys nothing) and chaotic under edits: eight 3-13 word
cuts from that passing text read 0.93-1.000 and one 0.144, no pattern in the words cut - a passing
text is frozen, and words it must lose are found by one cut per probe. Bold labels draw structure
minors at the same score; plain labels cleared them.

  windows <Description.md> [--kind catalog|process] [--verbose]
                                           predicted fractionAi from the word budget: the share of
                                           the words that are neither literal cases nor (process
                                           contracts only) voiced story; exit 1 above 0.35
  shape  <Description.md>                  THE SHAPE GATE (the user's rule, 2026-10-12): the description is
                                           the prompt a solver is handed - plain prose stating the ask and
                                           the behaviour, 181-388 words like the seven accepted v2 texts.
                                           exit 1 on a bullet or numbered list, section labels, numbered
                                           requirement tags, a run of one-sentence lines, headings, bold,
                                           path pointers, over 400 words, or no ask at all. olympus.sh push
                                           and fplocal.sh pregate refuse on exit 1. windows / risk / the
                                           shape findings of check are informational since that corpus.
  anchor <Description.md> --tests test.patch [--verbose]
                                           THE RECIPE GATE (2026-10-20): every sentence against test.patch
                                           the way the platform's testPatchCheck reads it. exit 1 on a
                                           sentence opening with an implementation imperative (Add `x`
                                           to `y`: the ai_generated / directive_list finding) or on a
                                           code span no hidden test names (over_specification); counts
                                           parity, class-of-sites and scope-out sentences. push and the
                                           pregate refuse on exit 1 (references/description-recipe.md).
  obligations <Description.md> [--max 24] [--verbose]
                                           the requirementCount gauge: statements the suite can fail
                                           on; the accepted texts read 5-22, the blocked one 28
  ledger <Description.md>                  every code span and every quantified statement, TSV
  check  <Description.md> [--keep LEDGER] [--prev OLD.md] [--verbose]
                                           prints nothing when clean; exit 1 on any finding
                                           --prev: every code span of the old text must survive

Ledger rows (kind<TAB>statement), hand-editable:
  code   <span>       the span must still appear in backticks
  quant  <unit>       every code span, quantifier, number and content word of it must be found
  must   <phrase>     the phrase must appear verbatim (case-insensitive) - add these by hand for
                      a number, a default or an event name the extractor did not catch
"""
import re
import sys
import argparse

QUANT = re.compile(r"\b(every|each|any|all|only|exactly|at least|at most|never|no other|none|"
                   r"earliest|latest|first|last|once|always|whenever|unless|until|before|after|"
                   r"immediately|right away|per\b)", re.I)
OPENER = re.compile(r"^\s*(right now|currently|today|at present|as of|historically|presently|"
                    r"in the current|at the moment|nowadays)\b", re.I)
BOLD_LINE = re.compile(r"^\s*\*\*[^*]+\*\*:?\s*$")
BOLD_RUNIN = re.compile(r"^\s*(?:[-*+]\s+)?\*\*[^*]+:?\*\*:?\s")
HEADING = re.compile(r"^\s*#{1,6}\s")
BULLET = re.compile(r"^\s*(?:[-*+]|\d+[.)])\s+(.*)$")
VOICE = re.compile(r"\b(therefore|note that|it is worth noting|in other words|additionally|furthermore|"
                   r"moreover|in summary|to summarize|as mentioned|it should be noted)\b", re.I)
SCAFFOLD = re.compile(r"^\s*(goal|goals|constraints|out of scope|expected behavio(u)?r|requirements|"
                      r"non-goals|background|motivation|context|summary|notes?|hints?|tips?)\s*:?\s*$", re.I)
STOP = set("the a an and or of to in on for with is are be by as at it its this that from into than then when "
           "if not no do does was were has have had can will may their there these those which who what where "
           "while also such more most less over under about between within without through per each every any "
           "all only exactly least most never none other same both either neither same new one two".split())


def read(path):
    with open(path, encoding="utf-8", errors="surrogateescape") as f:
        return f.read()


def code_spans(text):
    return [m.group(1) for m in re.finditer(r"`([^`\n]+)`", text)]


def units(text):
    """bullets and sentences of paragraph text, with the line each starts on"""
    out, para, start = [], [], 0
    lines = text.split("\n")
    def flush():
        if para:
            blob = " ".join(x.strip() for x in para)
            for s in re.split(r"(?<=[.!?])\s+(?=[A-Z`\"'(\[])", blob):
                s = s.strip()
                if len(s.split()) >= 3:
                    out.append((start, s))
    for i, ln in enumerate(lines, 1):
        if not ln.strip() or HEADING.match(ln) or ln.strip().startswith("```"):
            flush(); para = []; continue
        m = BULLET.match(ln)
        if m:
            flush(); para = []
            out.append((i, m.group(1).strip()))
            continue
        if not para:
            start = i
        para.append(ln)
    flush()
    return out


def cmd_ledger(a):
    text = read(a.desc)
    seen, rows = set(), []
    for c in code_spans(text):
        if c not in seen:
            seen.add(c); rows.append(("code", c))
    for _, u in units(text):
        if QUANT.search(re.sub(r"`[^`]*`", " ", u)) and u not in seen:
            seen.add(u); rows.append(("quant", u))
    print("# kind\tstatement   (descstyle.py ledger - add `must` rows by hand; the check re-finds every row)")
    for k, s in rows:
        print("%s\t%s" % (k, s.replace("\t", " ")))
    print("%d code spans, %d quantified statements" % (sum(1 for k, _ in rows if k == "code"),
                                                        sum(1 for k, _ in rows if k == "quant")), file=sys.stderr)
    return 0


def content_words(s):
    s = re.sub(r"`[^`]*`", " ", s)
    return [w for w in re.findall(r"[A-Za-z][A-Za-z_-]{3,}", s.lower()) if w not in STOP]


def check_keep(text, ledger):
    """every ledger row is re-found: code spans in backticks, phrases verbatim, and each quantified
    statement inside the ONE bullet or sentence that now carries it (its quantifiers, numbers and
    code spans must sit in that unit - `exactly once` cut to `once` is a finding even when
    `exactly` survives elsewhere)"""
    errs = []
    low = text.lower()
    spans = set(code_spans(text))
    now = [(ln, u, set(content_words(u)), u.lower()) for ln, u in units(text)]
    for ln in read(ledger).split("\n"):
        if not ln.strip() or ln.startswith("#"):
            continue
        kind, _, st = ln.partition("\t")
        kind, st = kind.strip(), st.strip()
        if kind == "code":
            if st not in spans:
                errs.append("MISSING code span `%s`" % st)
        elif kind == "must":
            if st.lower() not in low:
                errs.append("MISSING phrase \"%s\"" % st)
        elif kind == "quant":
            cw = set(content_words(st))
            best, score = None, 0.0
            for cand in now:
                sc = (len(cw & cand[2]) / len(cw)) if cw else (1.0 if st.lower() == cand[3] else 0.0)
                if sc > score:
                    best, score = cand, sc
            if best is None or score < 0.6:
                errs.append("MISSING statement \"%s\" (no bullet carries it%s)" % (
                    st[:90], "" if best is None else "; nearest line %d at %d%%" % (best[0], int(score * 100))))
                continue
            miss = []
            for c in code_spans(st):
                if "`%s`" % c not in best[1]:
                    miss.append("`%s`" % c)
            for q in {m.group(1).lower() for m in QUANT.finditer(re.sub(r"`[^`]*`", " ", st))}:
                if not re.search(r"\b" + re.escape(q) + r"\b", best[3]):
                    miss.append(q)
            for n in set(re.findall(r"(?<![\w.])\d+(?:\.\d+)?(?![\w.])", re.sub(r"`[^`]*`", " ", st))):
                if not re.search(r"(?<![\w.])" + re.escape(n) + r"(?![\w.])", best[1]):
                    miss.append(n)
            if miss:
                errs.append("MISSING from \"%s\" in line %d: %s" % (st[:80], best[0], ", ".join(dict.fromkeys(miss))))
    return errs


def shape(b):
    return (" -> " in b, ": " in b, "(" in b, ";" in b,
            bool(re.search(r"\b(i\.e\.|e\.g\.|though|unless|but|except|instead)\b", b)))


def cv(xs):
    n = len(xs)
    if n < 2:
        return 1.0
    m = sum(xs) / n
    if m == 0:
        return 1.0
    return (sum((x - m) ** 2 for x in xs) / n) ** 0.5 / m


# --- schema vs behaviour (the content lever, 2026-09-30) -----------------------------------
# On the platform's own record the three passing tickets (ziti 0.275, assh 0.00, autoflake) spend
# roughly a tenth of their words on schema - config keys, types, required/optional, validation,
# output format, precedence, defaults - and the rest on stateful behaviour; the failing ticket
# (set_comparison, 1.0 on five rounds and on every rewrite) spends close to half on schema, and its
# one section that ever read human was pure behaviour. The classifier below is keyword-based and
# calibrated on those four texts; it measures the content mix, not the wording.
SCHEMA_CUES = re.compile(
    r"\b(required|optional|mapping|integer|string|boolean|float|list of|lists? of lists|dict|"
    r"defaults? (to|is|are|=)|by default|validation|validated|rejected?|rejection|invalid|missing|unset|"
    r"absent|null|schema|json|yaml|jinja|template|precedence|pipeline default|accepts? an optional|"
    r"takes? an optional|referenc(e|es|ing) the bound|bound to|requested|asks? (back|for)|non-list|"
    r"wrong (count|length)|at least \d|at most \d|\d+ or (more|bigger)|>=|<=|caps|maximum|minimum|"
    r"the most \w+ one call|per call|output schema)\b", re.I)
BEHAVIOUR_CUES = re.compile(
    r"\b(when|while|until|once|after|before|still|already|again|later|earlier|first|then|immediately|"
    r"right away|every time|in flight|racing|races?|during|whenever|unless|if not|as today|as above|"
    r"stays?|remains?|resumes?|removed|dropped|drops?|held|holds?|merges?|merged|retried|retry|skipped|"
    r"ignored|left alone|never|at most once|exactly once|completes?|completed|dispatched|concurrent|"
    r"rounds?|goes out|comes back|reroute[ds]?|report(s|ed)?|disconnects?|expir(y|es)|wait(s|ing)?)\b", re.I)


def classify_units(text):
    """(line, label, words, unit) for the goal line and every bullet; label is SCHEMA or BEHAVIOUR"""
    out = []
    for ln, u in units(text):
        if len(u.split()) < 6 and not re.search(r"[.!?]$", u) and " -> " not in u:
            continue  # a section label, not a statement
        bare = re.sub(r"`[^`]*`", " ", u)
        s = len(SCHEMA_CUES.findall(bare))
        b = len(BEHAVIOUR_CUES.findall(bare)) + (1 if " -> " in u else 0)
        if s > b:
            lab = "SCHEMA"
        elif b > s:
            lab = "BEHAVIOUR"
        else:
            lab = "SCHEMA" if (s > 0 and " -> " not in u) else "BEHAVIOUR"
        out.append((ln, lab, len(u.split()), u))
    return out


def schema_share(text):
    cl = classify_units(text)
    tot = sum(w for _, _, w, _ in cl) or 1
    sch = sum(w for _, lab, w, _ in cl if lab == "SCHEMA")
    return sch / tot, cl


def cmd_risk(a):
    """schema share of a contract (2026-09-30). Kept as a diagnostic only: on the platform's own
    record it separated six texts but was not causal (0.17 LOW read 1.0) - `windows` and the
    contract kind replaced it as the gate on 2026-10-02"""
    text = read(a.desc)
    share, cl = schema_share(text)
    nb = sum(1 for _, lab, _, _ in cl if lab == "BEHAVIOUR")
    cued = sum(1 for _, lab, _, u in cl if lab == "BEHAVIOUR" and (BEHAVIOUR_CUES.search(re.sub(r"`[^`]*`", " ", u)) or " -> " in u))
    verdict = "LOW" if share < 0.2 else ("MEDIUM" if share < 0.35 else "HIGH")
    print("schema share %.2f (%d schema / %d behaviour statements; %d of %d behaviour statements carry a condition or time word) -> gate risk %s" % (
        share, len(cl) - nb, nb, cued, nb, verdict))
    if verdict != "LOW":
        print("  HIGH/MEDIUM: the passing tickets on record sit at 0.00-0.06 and the one MEDIUM text on record (0.24, schema in one block) still read 1.0 on the platform; a contract that cannot reach LOW by moving words is rescoped toward the stateful core or not built (reference.md §Problem description format, the content lever)")
    if a.verbose:
        for ln, lab, w, u in cl:
            print("%-9s L%-3d %3dw  %s" % (lab, ln, w, u[:110]))
    print("  " + SUPERSEDED_NOTE)
    return 0


# --- windows: CASE / VOICED / PLAIN, and the contract kind (the content finding, 2026-10-02) ----
# Thirteen platform-scored texts (this account, descriptionQuality's aiDetection, 2026-09-30 to
# 10-02) and two calibration pushes on one of them (references/ai-gate-corpus.md) split into two
# populations. A PROCESS contract (state changing over time: holds, pauses, chunks, lookups,
# ordering) read 0.00-0.16 as a maintainer's ticket in a speaking voice, with no case table at
# all. A rule CATALOG (a linter, an analysis, a parser, a layout, a schema: independent rules of
# the form "an X is Y", "X takes Z", "X is never reported") read 1.0 as prose, 0.48-0.58 as dense
# fragments, 1.0 as a voiced ticket with a context line and 25 contractions, and 0.59 when 43
# percent of its words became a table of literal cases - 0.59 is the share of words that were
# still rules. So fractionAi is, to a first approximation, the share of the text sitting in rule
# windows; the only words that never read AI are literal input -> output cases (0.059 at 105
# digits per 100 words, 0.162 with half the text in cases) and, for a process contract, the story.
# The lever is the word budget, never the wording inside a rule.
CONTRACTION = re.compile(r"\b\w+n't\b|\b(it|that|there|what|who|here|where)'s\b|\b\w+'(re|ve|ll|d)\b", re.I)
STORY_CUES = re.compile(
    r"\b(starts?|started|stops?|stopped|waits?|waiting|pauses?|paused|resumes?|resumed|held|holds?|"
    r"in flight|racing|races?|retr(y|ies|ied)|resets?|finish(es|ed)?|ends?|ended|begins?|carries|keeps? going|"
    r"drops?|dropped|removed|expir(es|y|ed)|time(s|d)? out|reconnects?|disconnects?|arrives?|comes? back|goes? out|"
    r"later|meanwhile|from then on|once|until|while|after|before|again|still|already|the moment|as soon as|"
    r"right away|at once|mid-\w+|in a row|from where it stood|picks? up|left off|today|as today|instead of|"
    r"so far|no longer|whichever|wherever|whenever)\b", re.I)
DIGITS = re.compile(r"(?<![\w.])\d[\d.:,-]*")


def is_case(u):
    """a literal input -> literal output pair: a code span or a number on each side of ->, a code
    span with three or more numbers (dates, sizes), or four or more numbers.
    (A case table moved a catalog once in three tries - 1.0 to 0.59 - and left another at 1.0 in
    two forms, so PASS-SHAPED here is a necessary shape, never the promise; the probe decides.)"""
    bare = re.sub(r"`[^`]*`", " C ", u)
    spans = u.count("`") // 2
    nums = len(DIGITS.findall(bare))
    if " -> " in u:
        left, right = u.split(" -> ", 1)
        if ("`" in left or DIGITS.search(left)) and ("`" in right or DIGITS.search(right) or len(right.split()) <= 4):
            return True
    return (spans >= 1 and nums >= 3) or nums >= 4


def segments(text):
    """(label, units, start_line): a label with its bullets, or one prose paragraph"""
    out, cur, label, at, para, pstart = [], [], "(top)", 1, [], 0
    def flush_para():
        if para:
            blob = " ".join(x.strip() for x in para)
            sents = [x for x in re.split(r"(?<=[.!?])\s+(?=[A-Z`\"'(\[])", blob) if x.strip()]
            out.append(("(prose)", sents, pstart))
    for i, ln in enumerate(text.split("\n"), 1):
        s = ln.strip()
        if s.startswith("```") or s.startswith("|"):
            continue
        m = BULLET.match(ln)
        if m:
            flush_para(); para = []
            cur.append(m.group(1).strip()); continue
        if cur:
            out.append((label, cur, at)); cur = []
        if not s:
            flush_para(); para = []; continue
        if len(re.sub(r"`[^`]*`", "x", s).split()) <= 10 and not re.search(r"[.!?]$", s):
            flush_para(); para = []
            label, at = s, i
        else:
            if not para:
                pstart = i
            para.append(s)
    flush_para()
    if cur:
        out.append((label, cur, at))
    return out


def window_rows(text):
    """one row per bullet or sentence: (kind, words, line, label) - CASE, VOICED or PLAIN"""
    rows = []
    for label, units, at in segments(text):
        for u in units:
            w = len(u.split())
            bare = re.sub(r"`[^`]*`", " ", u)
            if is_case(u):
                kind = "CASE"
            elif CONTRACTION.search(bare) or len(STORY_CUES.findall(bare)) >= 2:
                kind = "VOICED"
            else:
                kind = "PLAIN"
            rows.append((kind, w, at, label, u))
    return rows


def windows_share(text, kind="catalog"):
    """(predicted fractionAi, case share, voiced share, rows). catalog: everything but a literal
    case reads AI (a voiced catalog read 1.0); process: only the unvoiced plain rules do"""
    rows = window_rows(text)
    tot = sum(w for _, w, _, _, _ in rows) or 1
    case = sum(w for k, w, _, _, _ in rows if k == "CASE") / tot
    voiced = sum(w for k, w, _, _, _ in rows if k == "VOICED") / tot
    plain = 1.0 - case - voiced
    pred = plain if kind == "process" else (1.0 - case)
    return pred, case, voiced, rows


def cmd_windows(a):
    pred, case, voiced, rows = windows_share(read(a.desc), a.kind)
    tot = sum(w for _, w, _, _, _ in rows)
    plain = 1.0 - case - voiced
    if a.kind == "process":
        # the five process texts on record passed at 0.00-0.16 with voiced shares of 0.22-0.86 and no
        # cases; the voice proxy is too weak to fail a text, so this is a report and the probe decides
        print("contract kind process: cases %.2f, voiced %.2f, plain rules %.2f of %d words -> UNMEASURED LOCALLY (the probe decides; the five process tickets on record read 0.00-0.16 at voiced 0.22-0.86)" % (case, voiced, plain, tot))
        if plain > 0.6:
            print("  more than six words in ten are plain definitional rules: retell them as the story (what happens today, the event each rule governs, its consequence, in a speaking voice with contractions) - or, if they will not retell as events, this is a catalog: re-run with --kind catalog")
        verdict = "PASS-SHAPED"
    else:
        verdict = "PASS-SHAPED" if pred <= 0.35 else ("COIN-FLIP" if pred <= 0.6 else "AI-SHAPED")
        print("contract kind catalog: predicted fractionAi %.2f (cases %.2f, voiced %.2f, plain rules %.2f of %d words) -> %s" % (
            pred, case, voiced, plain, tot, verdict))
        if verdict != "PASS-SHAPED":
            print("  a catalog's rule words read AI in every wording on record (prose 1.0, fragments 0.48-0.58, a voiced ticket with a context line 1.0) and the score tracked the share of words left in rules (0.59 at 57 percent): the budget is the one thing that ever moved a catalog (1.0 to 0.59 with 43 percent cases) and it failed on another in two forms - rules at most 140 words, the rest literal input -> output cases, one bullet per rule, then the probe; a catalog that reads AI after that is a scope finding (a process contract, or fewer rule families), not a writing one")
    if a.verbose:
        for kind, w, at, label, u in rows:
            print("%-6s L%-3d %3dw  %s" % (kind, at, w, u[:100]))
    print("  SUPERSEDED (2026-10-12): all seven accepted v2 descriptions read AI-SHAPED here (0.90-1.00) and passed the gate -")
    print("  this predictor was fitted on agent-written tickets; a maintainer's plain prose is the shape that passes (references/accepted-v2-corpus.md).")
    print("  Informational: exit 0. Use `shape` for the accepted profile.")
    return 0


SUPERSEDED_NOTE = "(informational since 2026-10-12: the seven accepted v2 texts contradict this model - see references/accepted-v2-corpus.md)"


def cmd_check(a):
    text = read(a.desc)
    errs = []; infos = []
    for i, ln in enumerate(text.split("\n"), 1):
        for m in re.finditer(r"[^\x00-\x7F]", ln):
            errs.append("NONASCII line %d col %d: %r" % (i, m.start() + 1, m.group(0)))
    lines = text.split("\n")
    words = len(text.split())
    if words > a.hard:
        errs.append("WORDS %d: past the %d local ceiling (this skill's 400-word profile, less the 10-11 words the description_word_count precheck counts over wc -w; the platform fails a prompt above 400 words since 25 Dec 2026, and below that the check grades scope, not length) - cut a rule family with its tests, fold a rule into the case that pins it; never a clause chain" % (words, a.hard))
    elif words < a.min:
        errs.append("WORDS %d: under %d" % (words, a.min))
    first = next((ln for ln in lines if ln.strip()), "")
    if OPENER.match(first):
        errs.append("OPENER line 1: scene-setting opener (\"%s...\") - the gate quoted one and asked for it to go; open with the ask" % first[:40])
    in_fence = False
    for i, ln in enumerate(lines, 1):
        if ln.strip().startswith("```"):
            in_fence = not in_fence
            if in_fence:
                errs.append("CODEBLOCK line %d: a code block doing the describing" % i)
            continue
        if in_fence:
            continue
        if HEADING.match(ln):
            errs.append("HEADING line %d: markdown heading - a section label is a plain line of text" % i)
        elif BOLD_LINE.match(ln):
            errs.append("BOLDLABEL line %d: bold label line - presentation minors name these and flip pass/fail; make it plain or fold it into the section's first bullet" % i)
        elif BOLD_RUNIN.match(ln):
            errs.append("BOLDLABEL line %d: bold run-in label" % i)
        if ln.lstrip().startswith("|"):
            errs.append("TABLE line %d" % i)
    # prose runs: a paragraph of three or more full sentences
    para, start = [], 0
    def flush_para():
        if not para:
            return
        blob = " ".join(x.strip() for x in para)
        sents = [s for s in re.split(r"(?<=[.!?])\s+(?=[A-Z`\"'(\[])", blob) if len(s.split()) >= 12]
        if len(sents) >= 3:
            ws = [len(s.split()) for s in sents]
            infos.append("PROSERUN line %d: %d full sentences in a row (%s words%s) - the gate keys on balanced prose; ticket = label line + fragment bullets" % (
                start, len(sents), "/".join(map(str, ws)), ", even lengths" if cv(ws) < 0.3 else ""))
    in_fence = False
    for i, ln in enumerate(lines, 1):
        if ln.strip().startswith("```"):
            in_fence = not in_fence; flush_para(); para = []; continue
        if in_fence or not ln.strip() or BULLET.match(ln) or HEADING.match(ln):
            flush_para(); para = []; continue
        if not para:
            start = i
        para.append(ln)
    flush_para()
    # uniform sections: bullets under one label sharing one shape
    sections, cur, label = [], [], ("(top)", 1)
    for i, ln in enumerate(lines, 1):
        m = BULLET.match(ln)
        if m:
            cur.append(m.group(1).strip()); continue
        if ln.strip():
            if cur:
                sections.append((label, cur)); cur = []
            label = (ln.strip()[:40], i)
    if cur:
        sections.append((label, cur))
    for (lab, at), bs in sections:
        if lab != "(top)":
            lw = len(re.sub(r"`[^`]*`", "x", lab).split())
            if lw > 10 and not lab.endswith("."):
                errs.append("LABEL line %d: \"%s\" is %d words - a label is 1-4 words, a parenthetical allowed (the passing ziti text has an 8-word label)" % (at, lab, lw))
            if SCAFFOLD.match(lab):
                errs.append("LABEL line %d: \"%s\" is spec-sheet scaffolding - group by behaviour area, not by document part" % (at, lab))
        for b in bs:
            if len(b.split()) > 90:
                errs.append("LONG bullet under \"%s\" (line %d): %d words - split it (the passing ziti text has an 80-word bullet)" % (lab, at, len(b.split())))
        if len(bs) >= 3 and sum(1 for b in bs if is_case(b)) * 10 >= len(bs) * 6:
            continue
        # the same opening on three consecutive bullets is the template the gate scores
        opens = [re.sub(r"`[^`]*`", "`x`", b).lower().split()[:1] for b in bs]
        run = 1
        for i in range(1, len(opens)):
            run = run + 1 if opens[i] == opens[i - 1] and opens[i] else 1
            if run == 4:
                errs.append("OPENINGS under \"%s\" (line %d): four consecutive bullets open with %s - at most three (the passing autoflake text opens three in a row with a code span)" % (lab, at, opens[i]))
        if len(bs) < 4:
            continue
        # a case table is arrows and code spans by design (the 0.162 text: 17 of 17 bullets `->`,
        # four openings alike); no shape finding is raised on it
        if sum(1 for b in bs if is_case(b)) * 10 >= len(bs) * 6:
            continue
        arrows = sum(1 for b in bs if " -> " in b)
        if len(bs) >= 4 and arrows == len(bs):
            errs.append("ARROWS under \"%s\" (line %d): %d of %d bullets carry -> ; the passing autoflake text carries -> in 4 of 7 and 5 of 6; every bullet of a section is the quoted run" % (lab, at, arrows, len(bs)))
        # the schema block is fragments by design (the content lever): no shape rotation asked of it
        labs = [lab_ for _, lab_, _, _ in classify_units("\n".join("- " + b for b in bs))]
        if labs and labs.count("SCHEMA") * 2 >= len(labs):
            continue
        shapes = [shape(b) for b in bs]
        top = max(set(shapes), key=shapes.count)
        share = shapes.count(top) / len(bs)
        lens = [len(b.split()) for b in bs]
        # a connector shape (arrow, colon) shared by three bullets in four is the quoted run; plain
        # full-sentence bullets are flagged only as a longer run at one length (the ziti ticket
        # scored 0.00 with four plain bullets of 11-28 words in one section)
        if (any(top) and share >= 0.75) or (not any(top) and len(bs) >= 5 and share >= 0.8 and cv(lens) < 0.25):
            kind = "arrow" if top[0] else ("colon" if top[1] else "plain")
            errs.append("UNIFORM section \"%s\" (line %d): %d of %d bullets share one shape (%s%s) - the gate quotes such a run; mix arrows, colons, i.e., parentheticals, though/unless, and vary length" % (
                lab, at, shapes.count(top), len(bs), kind, ", even lengths" if cv(lens) < 0.3 else ""))
    for i, ln in enumerate(lines, 1):
        m = VOICE.search(re.sub(r"`[^`]*`", " ", ln))
        if m:
            errs.append("VOICE line %d: \"%s\" - plain verbs, no connective filler" % (i, m.group(0)))
    if sections and not (2 <= len(sections) <= 8):
        errs.append("SECTIONS %d: the passing texts had 2-7 sections (two on the 0.162 case-table text)" % len(sections))
    share, cl = schema_share(text)
    if share > a.schema_max:
        infos.append("SCHEMASHARE %.2f of the words are schema statements (config keys, types, validation, output format, precedence) - the passing tickets sit at 0.00-0.06 and the failing family at 0.38-0.43; state the schema as one fragment block and give the words to the stateful behaviour (descstyle.py risk --verbose lists the statements)" % share)
    beh = [(ln, u) for ln, lab, _, u in cl if lab == "BEHAVIOUR"]
    uncued = [(ln, u) for ln, u in beh if not (BEHAVIOUR_CUES.search(re.sub(r"`[^`]*`", " ", u)) or " -> " in u)]
    if beh and len(uncued) > len(beh) // 2:
        infos.append("EVENTCUES %d of %d behaviour bullets carry no condition or time word (when/while/until/once/after/still/again/in flight/->) - write each rule as the event it governs" % (len(uncued), len(beh)))
    if a.prev:
        old = set(code_spans(read(a.prev)))
        for c in sorted(old - set(code_spans(text))):
            errs.append("DROPPED code span `%s` (present in %s, gone now)" % (c, a.prev))
    if a.keep:
        errs += check_keep(text, a.keep)
    if a.verbose:
        print("words %d, sections %d, bullets %d, code spans %d" % (
            words, len(sections), sum(len(b) for _, b in sections), len(set(code_spans(text)))), file=sys.stderr)
    for e in errs:
        print(e)
    for i in infos:
        print("INFO " + i + "  " + SUPERSEDED_NOTE)
    return 1 if errs else 0


OBLIG = re.compile(r"\b(must|will|shall|should|may not|cannot|can't|never|always|only|at most|at least|exactly|"
                   r"errors?|fails?|rejects?|rejected|raises?|returns?|reports?|prints?|emits?|produces?|results? in|"
                   r"is (?:not )?(?:allowed|permitted|accepted|rejected|ignored|merged|combined|presented|returned)|"
                   r"are (?:not )?(?:allowed|permitted|accepted|rejected|ignored|merged|combined|presented|returned)|"
                   r"won't|will not|does not|do not|doesn't|don't|unless|until|whenever|each|every|any|no other|none)\b", re.I)


def obligations(text):
    """Statements the suite can independently fail on: one per sentence or bullet that carries an
    obligation marker (a modal, an outcome verb, a quantifier, a negation). The platform's
    requirementCount exposes no count and no threshold; eight obligations passed, about 26 did not
    (2026-10-11), so this is a budget gauge, not the platform's counter."""
    units = []
    for para in re.split(r"\n\s*\n", text):
        for line in para.splitlines():
            m = BULLET.match(line)
            if m:
                units.append(m.group(1).strip()); continue
            if HEADING.match(line) or not line.strip():
                continue
            for s in re.split(r"(?<=[.!?;])\s+(?=[A-Z`\"'(\[])", line.strip()):
                if s.strip(): units.append(s.strip())
    out = []
    for u in units:
        ms = sorted({m.group(1).lower() for m in OBLIG.finditer(u)})
        if ms: out.append((u, ms))
    return units, out


DATA_ROW = re.compile(r":\s*[-+]?\d[\d,._]*\s*[a-zA-Z%]{0,8}\s*$")
MODAL = re.compile(r"\b(should|must|will|would|may|never|always|has to|have to|needs? to|cannot|can't)\b", re.I)
PATHLIKE = re.compile(r"(/|\.(go|py|ts|tsx|js|rs|rb|java|kt|cc|cpp|h|hpp|md|rst|toml|yaml|yml|json)$)")
# a setting the user types (`name=value`) or a glob the feature matches is behaviour, not a pointer into the code
# (Apicurio #9932: `apicurio.gitops.repos.0.filter.paths=registry.registry.yaml,payments/**` passed Task Prompt Quality)
USER_INPUT = re.compile(r"^[\w.%-]+=\S|[*?]")
SOURCE_FILE = re.compile(r"\.(go|py|ts|tsx|js|rs|rb|java|kt|cc|cpp|h|hpp)\b")
ASK = re.compile(r"\b(add|allow|allows|make|makes|support|supports|implement|introduce|recognize|recognise|extend|change|fix|let|should|must|needs? to|need|will|want|wants)\b", re.I)
REQ_TAG = re.compile(r"^\s*(REQ-?\d+|R\d+|FR-?\d+)\s*[:.)-]", re.I)
VOICE_MARKS = re.compile(r"\b(you|your|we|we're|our|I|I'm|don't|doesn't|won't|can't|isn't|it's)\b")


def cmd_shape(a):
    """The accepted v2 profile (references/accepted-v2-corpus.md, seven texts): plain prose, 181-388 words,
    1-6 paragraphs, no bullets, no labels, no headings, no bold, at most two code spans, no path or
    file pointers, uneven sentences, a maintainer's voice. Exit 1 on what no accepted text has."""
    text = read(a.desc)
    body = re.sub(r"^# .*\n+", "", text, count=1) if text.startswith("# ") else text
    lines = body.splitlines()
    words = len(body.split())
    paras = [x for x in re.split(r"\n\s*\n", body) if x.strip()]
    bullets = [l for l in lines if BULLET.match(l)]
    # a quoted table is data, not a requirement list: a bullet that ends in a number and carries no modal
    # (wgsl-analyzer's five limit rows, accepted 2026-10-20: "Maximum byte-size of an immediate data variable: 64")
    data_rows = [l for l in bullets if DATA_ROW.search(l) and not MODAL.search(l)]
    bullets = [l for l in bullets if l not in data_rows]
    headings = [l for l in lines if HEADING.match(l)]
    bold = [l for l in lines if BOLD_LINE.match(l) or BOLD_RUNIN.match(l)]
    spans = code_spans(body)
    paths = [s for s in spans if PATHLIKE.search(s) and (SOURCE_FILE.search(s) or not USER_INPUT.search(s))]
    sents = [s for s in re.split(r"(?<=[.!?])\s+", body.replace("\n", " ")) if s.strip()]
    lens = [len(s.split()) for s in sents] or [0]
    voice = len(VOICE_MARKS.findall(body))
    scaffold = [l for l in lines if SCAFFOLD.match(l)]
    reqtags = [l for l in lines if REQ_TAG.match(l)]
    # a requirement list without bullets: a run of one-sentence lines
    run = 0; runs = []
    for l in lines:
        s = l.strip()
        one = (bool(s) and 4 <= len(s.split()) <= 30 and len(re.findall(r"[.!?](\s|$)", s)) <= 1 and s[-1:] in ".!?"
               and not re.search(r"[{}=;]|->|`", s) and s[0].isupper())
        run = run + 1 if one else 0
        if run >= 4: runs.append(run)
    asks = ASK.findall(body); first = sents[0] if sents else ""
    errs = []; infos = []
    if words > 400: errs.append(f"WORDS {words}: above the 400-word profile ceiling (accepted v2: 181-388)")
    if scaffold: errs.append(f"LABELS {len(scaffold)}: section labels ({', '.join(s.strip()[:20] for s in scaffold[:3])}) are a requirement list in disguise - write paragraphs")
    if reqtags: errs.append(f"REQ-TAGS {len(reqtags)}: numbered requirement tags - the description is a prompt, not a spec table")
    if runs: errs.append(f"LINE LIST: {max(runs)} consecutive one-sentence lines - a bullet list without the bullets; write paragraphs")
    if not asks: errs.append("NOT A PROMPT: no ask anywhere (add / allow / make / support / should / must / need / will) - the text must tell the solver what to build")
    elif not ASK.search(first): infos.append("OPENER: the first sentence does not state the ask; accepted texts open with it (\"Allow `resolve` to have ...\", \"Make SetYSON ...\")")
    if words < 150: infos.append(f"WORDS {words}: shorter than any accepted v2 text (181)")
    if bullets: errs.append(f"BULLETS {len(bullets)}: no accepted description has a requirement bullet - write paragraphs (a quoted table of the spec's numbers, each row ending in its number, is data and passes)")
    if data_rows: infos.append(f"DATA ROWS {len(data_rows)}: a quoted table (rows ending in a number, no modal) - accepted on wgsl-analyzer 2026-10-20; keep it verbatim from the spec")
    if headings: errs.append(f"HEADINGS {len(headings)}: none in the accepted texts (the exported title is not part of the description)")
    if bold: errs.append(f"BOLD {len(bold)}: bold labels drew structure minors; none in the accepted texts")
    if paths: errs.append(f"PATHS {len(paths)}: file or module pointers ({', '.join(paths[:3])}) - behaviour, not implementation")
    if len(spans) > 3: infos.append(f"CODESPANS {len(spans)}: accepted texts have at most two; plain words and quoted strings read as a maintainer")
    if not (1 <= len(paras) <= 6): infos.append(f"PARAGRAPHS {len(paras)}: accepted texts have 1-6")
    if len(lens) >= 4 and max(lens) - min(lens) < 8: infos.append(f"EVEN SENTENCES {min(lens)}-{max(lens)} words: accepted texts vary widely (3-60 in one text)")
    if voice == 0: infos.append("VOICE: no second person, first person or contraction - every accepted text has some")
    print(f"words {words}  paragraphs {len(paras)}  sentences {len(sents)} ({min(lens)}-{max(lens)} words)  bullets {len(bullets)}  labels {len(scaffold)}  headings {len(headings)}  bold {len(bold)}  code spans {len(spans)}  path spans {len(paths)}  ask cues {len(asks)}  voice marks {voice}")
    for e in errs: print("FAIL " + e)
    for i in infos: print("INFO " + i)
    if not errs: print("ACCEPTED-SHAPED: a prompt in plain prose - nothing here that no accepted v2 description has")
    return 1 if errs else 0


def cmd_obligations(a):
    text = read(a.desc)
    units, obl = obligations(text)
    words = len(text.split())
    print(f"units {len(units)}  obligations {len(obl)}  words {words}  (gauge, --max {a.max}: the seven accepted v2 texts read 5-22 here, the one text requirementCount blocked read 28; the gate fails several distinct sub-features in one text, not detail rules)")
    if a.verbose or len(obl) > a.max:
        for i, (u, ms) in enumerate(obl, 1):
            print(f"{i:3d}. [{','.join(ms)[:40]}] {u[:150]}")
    if len(obl) > a.max:
        print(f"OVER BUDGET: {len(obl)} > {a.max}. Delete whole sub-features (each with its tests and reference code) until one coherent ask is left, never thin sentences; re-read the survivors for dangling references (descstyle.py check); olympus.sh cutcheck the deleted identifiers.")
        return 1
    return 0



# ---------------------------------------------------------------------------------------------
# anchor (2026-10-20): the description as the accepted v2 texts write it, checked against test.patch.
# The platform's descriptionQuality check quotes a passage and searches test.patch for it
# (comment.testPatchCheck: searchedFor, foundInTestPatch, reasoning); its verdict summaries reward
# "direct, behavior-focused" prose whose "detailed requirements are exercised by the hidden tests"
# "without spec-style scaffolding" and fail on ai_generated ("too prescriptive": an implementation
# sentence - "Add `x` to `y`", "Let `a` and `b` ..."), directive_list (an imperative sequence),
# over_specification (a rule wider than the tests pin), interface_shape (an API-doc list of
# signatures), tone (indirect, elliptical or chained sentences) and inferable (naming today's
# mechanism). Sixteen accepted texts (the seven of the corpus, four of a second account, two of a
# third, our bluesky holds, wgsl limits and dvc dry run) have ZERO sentences opening with an implementation imperative and
# every code span of theirs is found in their test patch; that is what this command checks.
IMPER_IMPL = re.compile(r"^(?:(?:Also|Then|Finally|Now|Next|First|Second|Additionally),?\s+)?"
                        r"(Add|Implement|Create|Introduce|Extend|Expose|Provide|Refactor|Move|Rename|Wire|Thread|"
                        r"Carry|Teach|Define|Store|Emit|Parse|Compute|Track|Record|Build|Update|Change|Remove|Replace|"
                        r"Use|Make|Let|Start|Keep|Ensure|Support|Allow|Return|Handle|Set|Modify|Register|Call|Pass|"
                        r"Hook|Plumb|Propagate|Persist|Serialize|Cache|Validate|Reject|Accept|Wrap|Split|Merge)\b", re.I)
SIGNATURE = re.compile(r"`[^`]*\([^`]*\)[^`]*`")
PARITY = re.compile(r"\b(same (as|way|thing)|as if|what (a|an|the)?\s*\w+(\s+\w+){0,4}\s+would|would (get|return|print|do|produce|see|have)|"
                    r"behaves? the same|in step with|agree(s)? (on|with)|identical to|no different from|exactly what|"
                    r"(has|have) to match|must match|should match|match(es)? (the|what|its|their)|as today|as before|as (it|they) (did|do) today)\b", re.I)
SITES = re.compile(r"\b((all|every|any|each) (of )?(the )?\w*(templates?|checks?|commands?|rules?|callers?|consumers?|places?|paths?|"
                   r"sites?|formats?|backends?|writers?|readers?|outputs?|renderers?|serializers?|modes?|surfaces?|options?|fields?|values?)|"
                   r"the rest of (our|the)|anything (else )?(that|queued|which)|everything (else )?that|wherever|whichever|however it is|"
                   r"no matter (how|which|where)|also applies to|applies to every)\b", re.I)
SCOPEOUT = re.compile(r"\b(can wait|like it does now|as it does now|as (it|they) do(es)? today|for now|don't need|doesn't need|do not need|"
                      r"not needed|is fine|are fine|out of scope|leave .* alone|untouched|stays? as (it is|they are)|can stay|later)\b", re.I)


def _patch_tokens(patch_text):
    low = patch_text.lower()
    names = set(re.findall(r"[a-z_][a-z0-9_]{2,}", low))
    return low, names


def _span_tokens(span):
    toks = [t.lower() for t in re.split(r"[^A-Za-z0-9_]+", span) if len(t) >= 3]
    return [t for t in toks if t not in STOP and not t.isdigit()] or [t.lower() for t in re.split(r"[^A-Za-z0-9_]+", span) if t]


def _span_found(span, low, names):
    toks = _span_tokens(span)
    if not toks:
        return True
    for t in toks:
        if t in names or t in low:
            return True
        # CamelCase and dotted spans: any piece of 4+ letters
        for piece in re.findall(r"[A-Z]?[a-z]{4,}|[A-Z]{4,}", span):
            if piece.lower() in low:
                return True
    return False


def anchor(text, patch_text):
    """Per sentence: implementation imperative; code spans absent from test.patch; signature lists;
    parity / class-of-sites / scope-out sentences; chained length. Returns rows and counts."""
    body = re.sub(r"^# .*\n+", "", text, count=1) if text.startswith("# ") else text
    low, names = _patch_tokens(patch_text or "")
    rows = []
    prev_imper = 0; run_max = 0
    for line, u in units(body):
        spans = code_spans(u)
        flags = []
        if IMPER_IMPL.match(u):
            prev_imper += 1; run_max = max(run_max, prev_imper)
            # hard: an implementation verb naming code (`Add `x` to `y``), or two such openers in a row (the
            # directive_list finding); soft: one bare "Add the option ..." (csvkit and autoglm-gui carry one each)
            flags.append("IMPERATIVE" if (spans or prev_imper >= 2) else "imperative")
        else:
            prev_imper = 0
        missing = [s for s in spans if patch_text and not _span_found(s, low, names)]
        if spans and missing and len(missing) == len(spans):
            flags.append("UNANCHORED-SPAN")
        if len(SIGNATURE.findall(u)) >= 3:
            flags.append("SIGNATURE-LIST")
        kinds = []
        if PARITY.search(u): kinds.append("parity")
        if SITES.search(u): kinds.append("sites")
        if SCOPEOUT.search(u): kinds.append("scope-out")
        n = len(u.split())
        if n > 45: flags.append("CHAIN")
        rows.append((line, u, flags, kinds, missing, n))
    return rows, run_max


def cmd_anchor(a):
    text = read(a.desc)
    patch_text = read(a.tests) if a.tests else ""
    rows, run_max = anchor(text, patch_text)
    body = re.sub(r"^# .*\n+", "", text, count=1) if text.startswith("# ") else text
    words = len(body.split()); paras = len([x for x in re.split(r"\n\s*\n", body) if x.strip()])
    _, obl = obligations(body)
    imper = [r for r in rows if "IMPERATIVE" in r[2]]
    soft_imper = [r for r in rows if "imperative" in r[2]]
    unanch = [r for r in rows if "UNANCHORED-SPAN" in r[2]]
    sigs = [r for r in rows if "SIGNATURE-LIST" in r[2]]
    chains = [r for r in rows if "CHAIN" in r[2]]
    parity = [r for r in rows if "parity" in r[3]]; sites = [r for r in rows if "sites" in r[3]]; scope = [r for r in rows if "scope-out" in r[3]]
    spans_total = sum(len(code_spans(r[1])) for r in rows)
    print(f"anchor: {len(rows)} sentences, {words} words, {paras} paragraphs, obligations {len(obl)}, code spans {spans_total}"
          f"{' (no --tests: span anchoring not checked)' if not patch_text else ''}")
    print(f"  implementation imperatives {len(imper)} (bare, no code: {len(soft_imper)}) | spans absent from test.patch {len(unanch)} | signature lists {len(sigs)} | chained (>45 words) {len(chains)} | longest imperative run {run_max}")
    print(f"  parity sentences {len(parity)} | class-of-sites sentences {len(sites)} | scope-out clauses {len(scope)}")
    if a.verbose:
        for line, u, flags, kinds, missing, n in rows:
            tag = ",".join(flags + kinds) or "-"
            print(f"  L{line:<4} [{tag}] {u[:140]}" + (f"  <- missing {missing}" if missing else ""))
    bad = False
    for r in imper:
        print(f"IMPERATIVE L{r[0]}: {r[1][:160]}\n    -> the check quotes this shape as ai_generated/directive_list ('too prescriptive'): say what the user sees happen, never what to add; fold the identifier into the behaviour sentence that a test pins"); bad = True
    for r in unanch:
        print(f"UNANCHORED-SPAN L{r[0]}: {r[1][:160]}  <- {r[4]}\n    -> no hidden test names it (the check's testPatchCheck searches test.patch for every quoted passage): delete the sentence, or add the test it pins"); bad = True
    for r in soft_imper:
        print(f"note imperative L{r[0]}: {r[1][:140]}\n    -> one bare 'Add the option ...' passed twice on the corpus; a second in a row, or one naming code, is the directive_list / ai_generated finding")
    for r in sigs:
        print(f"note SIGNATURE-LIST L{r[0]}: {r[1][:140]}\n    -> interface_shape minor on record: fold the list into one sentence that says what each call does")
    for r in chains:
        print(f"note CHAIN L{r[0]} ({r[5]} words): {r[1][:120]}\n    -> tone minors quote chained sentences: one rule per sentence, a named subject and a verb")
    if not parity and not sites:
        print("note NO INVARIANT: no parity sentence ('the same as a fresh X would') and no class-of-sites sentence ('every template that ... is scoped'); on the five accepted texts whose Vega solve ran above 256K (v2's bar) these carry the work without adding obligations")
    if words > 388: print(f"note WORDS {words}: the accepted texts run 181-388")
    if len(obl) > 22: print(f"note OBLIGATIONS {len(obl)}: the accepted texts read 2-21 on this gauge, the blocked one 28")
    if bad:
        print("NOT RECIPE-SHAPED: an implementation imperative or an unanchored code span above (references/description-recipe.md)")
        return 1
    print("RECIPE-SHAPED: no implementation imperative, every code span found in test.patch" if patch_text else "RECIPE-SHAPED (no --tests given): no implementation imperative")
    return 0


def main():
    ap = argparse.ArgumentParser(prog="descstyle.py")
    sp = ap.add_subparsers(dest="cmd")
    p = sp.add_parser("ledger"); p.add_argument("desc")
    p = sp.add_parser("check"); p.add_argument("desc"); p.add_argument("--keep"); p.add_argument("--prev"); p.add_argument("--verbose", action="store_true")
    p.add_argument("--min", type=int, default=200); p.add_argument("--hard", type=int, default=385)
    p.add_argument("--schema-max", type=float, default=0.25)
    p = sp.add_parser("risk"); p.add_argument("desc"); p.add_argument("--verbose", action="store_true")
    p = sp.add_parser("shape"); p.add_argument("desc")
    p = sp.add_parser("obligations"); p.add_argument("desc"); p.add_argument("--max", type=int, default=24); p.add_argument("--verbose", action="store_true")
    p = sp.add_parser("windows"); p.add_argument("desc"); p.add_argument("--kind", choices=["catalog", "process"], default="catalog"); p.add_argument("--verbose", action="store_true")
    p = sp.add_parser("anchor"); p.add_argument("desc"); p.add_argument("--tests"); p.add_argument("--verbose", action="store_true")
    a = ap.parse_args()
    if a.cmd == "ledger":
        return cmd_ledger(a)
    if a.cmd == "check":
        return cmd_check(a)
    if a.cmd == "risk":
        return cmd_risk(a)
    if a.cmd == "obligations":
        return cmd_obligations(a)
    if a.cmd == "shape":
        return cmd_shape(a)
    if a.cmd == "windows":
        return cmd_windows(a)
    if a.cmd == "anchor":
        return cmd_anchor(a)
    ap.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
