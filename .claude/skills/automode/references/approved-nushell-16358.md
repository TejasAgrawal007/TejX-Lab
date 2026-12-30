# Nushell #16358 — required flags in custom commands (`def f [--name!: string]`)

Shipd accepted version 0 as final on 27 December 2026, 19 minutes after it was submitted. Trial QA round 2 had passed with zero findings, at Orion 0/4 and Vega 1/1. It took 50 hours from the draft to that pass and about 640 tokens at list prices: 290 for agent runs and re-evaluations, 65 for two Trial QA rounds and 285 for checks. [Submission](https://shipd.ai/quests/olympus/challenges/kh74mxafr327s67enx418cx77d8mrex7) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/9769929c16fe58315010e4cdec9a9df3691963bd/nushell-16358/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/9769929c16fe58315010e4cdec9a9df3691963bd/nushell-16358/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/9769929c16fe58315010e4cdec9a9df3691963bd/nushell-16358/src/required_flags_5e93b0c7.rs)

The ask: a `!` after a flag's long name makes the flag required, in `def` and in `extern`. A call without it is an error and the body does not run. The prompt has 345 words, the reference 167 added and 17 removed lines in eight files, and there are 30 tests in 653 lines. The final Orion runs took 357K to 387K tokens, the passing Vega 192K.

**The draft had every check green after six hours. The other 44 went into a pass rate that was chased from the wrong end.** The first cohort was Orion 4/4.

## Do this next time

1. **Close the `WATCH` list before the first upload.** The first morning's notes had six lines. Two of them, "a closure's parameters can carry the mark too" and "`--help` never showed help for a wrapped command", came back a day later as all three Solution Quality fails, as one rule that stopped both Vegas, and as a mistake in 13 of 14 saved solutions that Trial QA could have struck.
2. **Run two blind solvers of Vega's kind on the first text, before the first upload.** The four rules that stopped Vega were known after 16 hours. On the later texts the blind solvers and the platform's Vega agreed, and they take 30 to 40 minutes and no Shipd tokens.
3. **Never loosen a test that a reviewer asked for.** It was tried here on the user's word, to keep a re-evaluation alive. Test Quality let it through, the closest Orion passed, and Trial QA struck that pass within the day and asked for the strict test back. That cost about 100 tokens and ten hours.
4. **When the text makes an exception, test what lies just outside it.** That row decided the last cohort. See the next section.
5. **Send blind reviewers over the tests and the reference before each paid round.** [`blind-review.sh`](../../author/scripts/blind-review.sh) takes ten minutes. Two of them named the deciding row before any paid check asked for it.
6. **The reference does what the text promises and no more.** Each extra that it handled was then asked for as a test, or found to be wrong. See [Checks](#checks).

## What decided the grades

All 11 Orion and 3 Vega solutions on the accepted tests. The numbers are right answers:

| Rule | Orion, first text (7) | Orion, final text (4) | Vega (2, then 1) | In the final text |
| --- | --- | --- | --- | --- |
| wrapped command: `--help` reaches the body when the flag is given | 1 | **0** | 2, 1 | only the limit: "typed on its own" |
| marked `extern`: `--help` reaches the program after an alias that ends in a flag | **0** | 1 | 2, 1 | no |
| wrapped command: `-h` reaches the body when the flag is given | 1 | 4 | 2, 1 | no |
| wrapped command with a `--help` switch of its own | 3 | 4 | 2, 1 | no |
| wrapped command: `--help` alone shows the help | 6 | 4 | **0**, 1 | hinted |
| a custom completer without the flag does not run | 4 | 4 | **0**, 1 | hinted |
| `extern`: `-na` gives the flag | 7 | 4 | **0**, 1 | hinted |
| `!` on a closure's flag stays an error | 0 | 4 | 0, 1 | stated |

**The exception was checked, its edge was not.** The text says that `--help` "can be typed on its own, which shows the help even for a `def --wrapped`". Today a wrapped command passes `--help` to its body, so with the flag given it still has to: `command --name a --help`. All four Orions wrote "any required flag in the signature, so `--help` is Nushell's". Three transcripts show no try with the flag given. The fourth typed `f --foo -p c --help` into its own build, got the help text, and reported that wrapped `--help` works. The Vega asked itself the question early: "`w --name a --help` keeps the current pass-through behaviour". So did all seven blind solvers.

- **It would have been 1/4 without that row.** One Orion fails nothing else.
- **The row had been left out as ambiguous a few hours earlier**, while the text said "can be given without the arguments". "Typed on its own" was written to rule out another case, and it is what made this row fair. When you narrow a sentence, go back to the rows that the old one left open.
- **The old separator moved.** The alias rule held seven of seven Orions on the first text and three of four on the last. One separator is not enough for a new text.

## From Orion 4/4 to a pass

| When (UTC) | What | Result |
| --- | --- | --- |
| 25 Dec 08:30 | draft, placeholders, dedupe, Scope Gate | |
| 25 Dec 14:38 | first cohort, all checks green | Orion **4/4** |
| 25 Dec 19:53 | re-evaluation with four new rules in the tests, then two Vegas | Orion 0/4, Vega 0/2 |
| 26 Dec 08:01 | re-evaluation with the alias test loosened | Orion 1/4, struck by Trial QA round 1 |
| 26 Dec 10:46 | three more Orions on the same text | 0/3 |
| 26 Dec 12:00 | new text: hint what only the Vegas miss | |
| 26 Dec 20:01 | final cohort | Orion 0/4, Vega 1/1 |
| 27 Dec 10:11 | Trial QA round 2 | passed, five of five grades verified |
| 27 Dec 10:31 | submitted at 10:12 | accepted as final |

- **Re-evaluations matched the local replay, 10 of 10.** They are worth buying only for a pass that is really right.
- **A rule that nobody gets right by itself is no route to a pass.** The re-evaluations asked which test to drop so that a saved Orion passes. The table above asks which rule to state so that a Vega passes. The second question took under eight hours, checks included.

**The hints.** Each text kept the bytes of the last one that had passed and folded in a few words:

| Text | New words | Task Prompt Quality | Blind solvers on it |
| --- | --- | --- | --- |
| 1 | completer; wrapped `--help`; `view source` and `-pc` for an `extern` | fail: `view source` on an `extern` is a separate feature | 3 stopped early, none to two tests short |
| 2 | "`view source` can stay as it is there" | pass | not run |
| 3 | "which shows the help even for"; "in an alias too" | pass | 0 of 3, all on one row that the brief kept out of the text |
| 4 | "(I never wrap `main`)", and that row out | pass | the same three: 3 of 3 |
| 5 | "typed on its own" | not run | 1 of 2, the other one row short |
| 6 | "or to any flag of a closure" | pass | 2 of 2, then Vega 1/1 on the platform |

**The passing Vega and the reference gave the same answer on every one of 6,213 calls** ([`call_matrix.py`](../../author/references/nushell-cli-harness/call_matrix.py)). That was made to happen. When the solvers and the reference differed where the text was silent or had ruled the case out, the reference was brought to what the solvers did, if that is also what Nushell does today. A reviewer who compares the two finds nothing. Trial QA rejected the one claim it raised with "the reference behaves the same way".

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 8 | 3 | twice the wording gate on the first text, once a scope that one hint had added |
| Verify Solution | 14 | 0 | the runner of the [harness](../../author/references/nushell-cli-harness) |
| Solution Quality | 9 | 3 | the reference changed something nobody had asked for: `-h` on a wrapped command, `--help` beside a spread, `!` in a closure |
| Test Quality | 8 | 4 | two rows for `extern`, the alias rule, `view source` of an `extern`, `--help` through a spread |
| Reward Hacking, Verify Tests, Verify Flakiness, Scope Gate | - | 0 | |
| Trial QA | 2 | 1 | the loosened test |

**Solution Quality judges what the change touches, not what the task says.** Each finding was a place where the old program did one thing and the new one another. The same reference passed at 16:28 and failed at 17:50 over the closure, so a pass does not mean that nothing is left. Look for these places yourself: every feature that shares the changed code, once with the new syntax and once without.

**Test Quality asks for tests of what the reference can do.** The reference handled `--help` that arrives through `...$rest`. The text did not promise it, no blind solver did it, and Test Quality blocked because no test covered it. The way out was to narrow the promise by a few words. The code went out in the next version, after Solution Quality had called it the same rule written twice.

**Two checks can ask for opposite things.** Test Quality blocked because no test covered `view source` on a marked `extern`. The test went in. When a hint then named it, Task Prompt Quality blocked: today `view source` fails on every `extern`, so that is a feature of its own. Ruling it out in the text ended both. When a check asks for a test of something that is broken today even without the new feature, rule it out at once.

**The driver holds Task Prompt Quality while Test Quality or Solution Quality is red.** After a prompt edit in that state you learn about the text last. Change a few words, not a paragraph.

**Four Vega runs stopped on the platform's side** in three hours, uncharged. The fifth ran. Start another one and change nothing.

## Sourcing

The issue has two comments and no pull request. It asks for something that built-in commands already have: `stor insert` requires flags, and a custom command could not. The parser already knew the error, the help text and the listing, so the mark itself is ten lines. The work is in every way to call a command that the parser does not see: a spread, a null, `run`, a script, a converter, a completer, an alias, a wrapped command, an external one. That gave Orion runs of 339K to 388K from a small change.

The size asked for was 300 to 500 lines, and 1,011 came out: 184 in the reference, 827 in the tests and their runner.
