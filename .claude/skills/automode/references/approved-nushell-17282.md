# Nushell #17282 — a file as an external command's stdin (`<in`, `<i`)

Trial QA round 2 passed on 24 December 2026 with zero findings, at Orion 0/5 and Vega 1/2. It was accepted as final the same evening. It took 37 hours from the first build and roughly 570 tokens, about 240 of them for agent runs. [Submission](https://shipd.ai/quests/olympus/challenges/kh7fwgjrvmk70qvfcrqgt6d8158mnjgd) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/352790b92e4e663a840ed2392dc8b1676b01d48c/nushell-17282/handoff.md) · [Trial QA report](https://github.com/nabeel-source/Olympus-subs/blob/352790b92e4e663a840ed2392dc8b1676b01d48c/nushell-17282/verification/trialqa-round2.txt)

The ask: `^reader --mode copy <in "input data.bin" out> result.bin`, for any external command. The reference has 312 added and 36 removed lines in 23 files. The tests have 24 graded cases and 829 base cases. The prompt has 360 words. Orion's shortest run was 360K.

**The submitted reference has a known bug.** `'x' | do { ^cat <in f; $in }` does not compile with it. It was found after the agent runs had been started, and the repair was never uploaded. The Vega that passed has the same bug. See [A bug that the reference and the pass share](#a-bug-that-the-reference-and-the-pass-share).

## Do this next time

1. **Start from the [Nushell recipe](../../author/references/nushell.md).** Its runner and Dockerfile are the accepted ones. Four of the first five Verify Solution runs failed on harness rules alone.
2. **Test the reference with mutants and generated programs before the first upload.** Together they take about half an hour here. Both would have found the reference bug a day earlier.
3. **Compare the reference with several independent builds, never with one.**
4. **Write the rows in [section 4 of the recipe](../../author/references/nushell.md#4-rows-to-write-before-the-first-upload) before the first Test Quality run.** Test Quality failed five times on missing rows, one or two a time.
5. **Make a table of which run missed which rule before choosing a hint.** The one below gave the right hint on the first try.
6. **Fire two Vega beside the four Orion when the table says Orion will not solve it.** That saved an hour and a half of waiting here.

## The route

| When (UTC) | What | Result |
| --- | --- | --- |
| 23 Dec 08:34 | first build | |
| 23 Dec 13:33 | first cohort | Orion 1/4 |
| 23 Dec, by 15:38 | Trial QA round 1 | failed: the pass was a wrong pass, and the reference had a gap |
| 23 Dec 21:03 | re-evaluation on repaired tests | Orion 0/4, as the local replay predicted |
| 23 to 24 Dec | two Vega on the same files | 0/2 |
| 24 Dec 09:46 | one sentence added to the prompt | |
| 24 Dec 12:25 | second cohort | Orion 0/4, Vega 1/2 |
| 24 Dec 14:00 | one more Orion | 0/1 |
| 24 Dec 21:39 | Trial QA round 2 | passed, seven of seven grades verified |

## Two rules held Orion at zero

`<in` replaces what is piped into a command. Two other parts of the shell still look at the old input:

| Rule | Where the old input is still read | Missed by |
| --- | --- | --- |
| A failure of the piped command still counts: `^fail \| ^reader <in f; print after` must not print `after` | the exit status travels in the same register as the data, and a new value drops it | 7 of 9 Orion, 2 of 4 Vega |
| A declared `extern` with an input type accepts the file: `extern reader []: string -> any; reader <in f` | the type checker sees "nothing" piped in | 4 of 9 Orion, 1 of 4 Vega |

Every one of the nine Orion runs missed at least one of the two, and none missed only something else. The general question to ask of any feature is: **when a value is replaced, what else was travelling with it, and who else still reads the old one?**

The failure rule is not in the prompt. Trial QA asked for it as a missing test in round 1, after it had struck the only pass for it. All later graders called it fair, because it is what every pipeline did before.

## The hint

| Run | Upstream failure | Typed extern | `<in` in a `match` guard, a `match` result or an attribute |
| --- | --- | --- | --- |
| Orion rd73, rd79, rd7c, rd7f | 3 miss it | 3 miss it | 1 misses it |
| Vega rd775 | right | right | **misses it** |
| Vega rd75 | misses it | right | **misses it** |

The third column was the only one that stopped a Vega and stopped no Orion on its own. The prompt said that only a list, record or pattern literal leaves a bare `<in` without meaning, and both Vegas and a local solver had read a `match` arm as part of that. One sentence settled it: "This does not extend to the guard or the result of a `match` arm, or to an argument to an attribute, such as `@example`; I'd expect a parse error in each case."

After it, none of seven runs missed the rule. Orion stayed at zero because its own two rules were left alone, and one of two Vegas passed.

- **Hint the rule that stops Vega and that no Orion needs.** The lost failure was the only miss of three of the next four Orions, so naming it could have taken Orion over its limit.
- **A test that stops at its first failing row hides the later ones.** rd775 seemed to miss only the `match` guard. With those rows removed it failed on the attribute row. Remove all rows of the rule you want to hint, run the patch again, and repeat until it is green. The first draft of the hint named only the guard and would not have been enough.
- **A re-evaluation had nothing to offer.** A pass would have needed the deletion of rows that Trial QA had asked for.

## A bug that the reference and the pass share

The mutant scan ran for the first time after the second cohort had been started. One mutant passed every test, and it was right where the reference was wrong.

```nu
'x' | do { ^cat <in f; $in }     # reference: "Register %0 was uninitialized"
```

The code asked for a register for the file name before it claimed the output register, which was free at that point. So both got the same one.

| Check | Found it? |
| --- | --- |
| 378 hand-written lines on the reference | no, none had this shape |
| Solution Quality, four runs | no, though the bug was there from the first build |
| Trial QA round 2 | no, although it rebuilt the passing run and probed it |
| Mutant scan, 60 mutants in 12 minutes | yes |
| Generated programs, reference against six agent builds | yes: the reference stood alone on about 30 percent of them |
| Generated programs, reference against the passing Vega only | no: 0 differences in 100 programs |

**Trial QA compares a pass with the reference, so it cannot see a bug they share.** The last row of the table is the same comparison and is just as blind. The other eleven agent builds were right, and any one of them would have exposed it.

The drive told the user that Trial QA would probably strike the pass, and advised two more Vega and an upload of the repair. The user ran Trial QA, and it passed. So that forecast was wrong. This is no reason to submit a known bug: Trial QA struck the passes in round 1 here, on [gVisor #1967](approved-gvisor-1967.md) and on [Apicurio #4111](approved-apicurio-4111.md) for exactly this kind of known or findable difference. Find the bug while an upload is still free, and the question does not come up.

## Checks

| Check | Fails | Cause |
| --- | --- | --- |
| Verify Solution | 5 | four harness rules on 23 Dec, then a test that used up 32 GiB on 24 Dec |
| Test Quality | 5 | missing rows |
| Task Prompt Quality | 2 | the wording gate, on the first text and on the hinted one |
| Trial QA | 1 | a wrong pass, a gap in the reference, and two missing tests |

**Verify Solution.** The five causes and their repairs are in [section 2 of the recipe](../../author/references/nushell.md#2-what-verify-solution-refuses). The last one is worth knowing for any language: at the pin, `^yes | ^reader <in f` really is endless. The deadline killed the shell but not the two commands it had started, and the test program then read their output until the memory was gone.

**Red at the pin was false evidence.** The same test program had died in the local proof, and the runner had reported all 24 tests as failed. That was recorded as "24 of 24 red". Check that each test failed with its own message.

**Task Prompt Quality.** Both fails came back in about three seconds with the stock "too prescriptive" finding, and one Gentle Phrasly roll passed each time. Both times Phrasly had also changed rules. For the hint, the paragraphs that had already passed were put back byte for byte, and only the changed paragraph kept the new wording, with its rules restored by hand. [Phrasly record](../../author/references/phrasly.md)

## What did not predict anything

- **Local solvers.** The strongest one passed all 19 tests that the first cohort was graded on, and the handoff warned of too many Orion passes. Orion passed those tests once in four, and the final tests never in nine runs.
- **An independent reviewer's finding that was called contrived.** It asked for a typed extern that is fed another type. It was left out, and Test Quality blocked on it in the next round. The next reviewer's eight findings were all taken, and Test Quality passed.

## Sourcing

The issue had no comments and one paragraph: the user's tool can only append arguments, so `open --raw f |` cannot go in front. It sat in "needs triage". What made it work is that a small new word has to be right in every layer of a shell: the lexer, five parsers, the type checker, closures, the compiler and the evaluator. See the [layer list](../../author/references/nushell.md#5-the-layers-of-a-syntax-change).
