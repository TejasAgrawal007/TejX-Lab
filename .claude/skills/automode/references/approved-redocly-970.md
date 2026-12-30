# Redocly CLI #970 — a list of settings for one decorator (`filter-out: [{…}, {…}]`)

Shipd accepted version 0 on 27 December 2026, three minutes after it was submitted. Trial QA round 6 had passed two minutes before the submission, with all eight grades verified, no blocking finding and one Low note, at Orion 0/4 and Vega 2/4. That was 75 hours after the draft was created. [Submission](https://shipd.ai/quests/olympus/challenges/kh72zht4jdpfkd5yhmdsk096h58mq6y7) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/28acfecf4aa2ddba8fd99ac8a0261a6e7e157a58/redocly-970/handoff.md) · [Prompt](https://github.com/nabeel-source/Olympus-subs/blob/28acfecf4aa2ddba8fd99ac8a0261a6e7e157a58/redocly-970/deliverables/Description.md) · [Tests](https://github.com/nabeel-source/Olympus-subs/blob/28acfecf4aa2ddba8fd99ac8a0261a6e7e157a58/redocly-970/deliverables/test.patch) · [Recipe](../../author/references/redocly.md)

The ask: every built-in decorator in `redocly.yaml` takes a list of settings as well as one object, and the bundle then equals one bundle for each entry in turn. The prompt has 400 words, the reference 360 changed lines in 10 files, and there are 38 tests in 531 lines. The final Orion runs took 319K to 339K tokens, the passing Vegas 266K and 277K.

**It cost at least 1,800 tokens at list prices, about twice the 940 of Nushell #13632: 968 for 55 runs, 56 for two re-evaluations, 180 for six Trial QA rounds and more than 600 for checks.** What holds Orion was known after 23 hours. The other 52 went into five failed Trial QA rounds, four of them over something that nobody had compared.

## Do this next time

1. **"The result is the same as doing X" promises all of X. Write what is out of scope before the first upload.** The sentence "identical to bundling once for each entry in turn" is short, it has a perfect judge, and it brings in every corner of the bundler. Rounds 1 to 4 each found another one. The accepted text ends with a paragraph of exclusions that grew by one strike at a time ([below](#the-paragraph-that-ended-it)). List the commands, the options and the odd inputs on the first day, run each on the pin, and rule out what you do not want to test.
2. **Send hostile reviewers before the first cohort, with three different jobs.** One attacks two solved copies, one attacks the reference and the tests, one builds wrong solutions and looks for those that pass. Reviewers had looked at one pass at a time before. All three jobs ran for the first time after the fifth failed round. Together they took an hour, and they found a fault that 45 of 47 solutions share, a bug in the reference and six gaps in the tests. The next Trial QA round passed.
3. **When nearly every solution is wrong in the same place, the reference included, rule the place out.** One word did it here: descriptions that cannot be "*fully* bundled". Do not repair the reference in silence. After round 4 it got a few lines that sort the keys, and Test Quality then asked for the test, which none of the three Vegas passed.
4. **Never take out a test that Trial QA has called fair, not even to keep a pass.** To win a re-evaluation, three such tests were dropped. Test Quality let it by, Orion #1 passed, and Trial QA struck it and asked for exactly those three. That was 64 tokens. Nushell #16358 had taught the same.
5. **Prove that a comparison can fail.** The tool for random descriptions had a switch for `$anchor` that did nothing, and the notes said "500 with anchors". With the switch repaired it shows the fault that cost round 4 in 4 of 100 cases. Run each comparison once on a solution that is known to be wrong. Zero differences mean nothing before that.
6. **Forecast from all saved solutions, not from the last ones.** "7 of 7 recent Vegas pass" was true, and the next four gave 2 of 4. The rule that failed the other two stood at 12 of 18 over all cohorts.
7. **A note that says "the reference does the same, not tested" is unfinished work.** That very rule was in the notes 31 hours before a reviewer found it again. It then failed all four Orions and two Vegas. It belongs in the [WATCH table](../../author/SKILL.md#the-watch-table) with the judge's answer.

## What decided the grades

Right answers of all 22 Vega solutions and of 25 of the 33 Orions, those that were rebuilt here, with the pin as the judge ([`rules.py`](../../author/references/redocly-cli-harness/rules.py)):

| Rule | Orion | Vega | In the final text |
| --- | --- | --- | --- |
| a bare `warn` or `error` over a list, from an API or an extending file, keeps the list | **0 of 25** | **22 of 22** | not named: "the setting that wins is the one that would win today with single objects" |
| `on` in a version section wins over a list beside it | 4 of 25 | 22 of 22 | the same sentence |
| a list for a decorator that Swagger 2.0 lacks still bundles once for each entry | 2 of 25 | 14 of 22 | "the other built-in decorators in the config run in every one of them" |
| `generate-client` checks the finished bundle (the last two cohorts that had it in scope) | 8 of 8 | 1 of 7 | ruled out |
| two schemas with one `$anchor`, paths before components | 1 of 25 | 2 of 22 | ruled out |
| a relative `$ref` that the first bundle leaves in an extension | 0 of 25 | 2 of 22 | ruled out |

**The first line is the cleanest separator in any case so far.** Today a string over an object only changes how loud the setting is, because the merge keeps the other keys. A list is not an object, so the same code replaces it, and the operations that should stay hidden are published without a warning. Every Orion handled `on` and `off`, which the prompt names, and stopped there. Every Vega asked what else can stand in that place.

- Nobody has to be told. Trial QA held the two tests to be fair in every round that had them, although blind readers of the prompt gave them only 0.6 to 0.9.
- It was found on the day when a new sentence took Orion from 0 of 4 to **4 of 4**. All four passes had the fault. The answer to that cohort was a comparison with today's program, as on pixi #5406.
- **Look for it wherever a value gets a second shape.** List what may be laid over the old shape without replacing it: a severity, a flag, one key, `null`, an empty value. Put each of them over the new shape.

**The passes that were verified still have the faults that struck the earlier ones.** Both sort the keys wrongly and check the client in memory. The text rules both out, and Trial QA said "No false pass found; correct". The exclusions did that, not better solvers.

## The paragraph that ended it

> Only the built-in decorators change. Preprocessors and decorators from plugins stay as they are. A config that uses one object, on or off also stays as it is, extra keys included. This is for `redocly bundle`, `build-docs` and `generate-client` (not its `struct` check), not `diff`, nor arrays for two decorators at once, nor loading whole ones via `$ref`, nor combining one with overlays, plugins, preprocessors, `$anchor`s, `--keep-url-references` or `--dereferenced`. Problems raised by a decorator are out of scope, as are descriptions which cannot be fully bundled.

| Round (UTC) | Struck | Where the promise broke | Answer |
| --- | --- | --- | --- |
| 1, 25 Dec 18:14 | 2 Vegas | the severity of problems, the same message twice, circular descriptions | problems and broken descriptions are out |
| 2, 26 Dec 00:39 | 2 Vegas | `diff`, preprocessors, a single object with a key named `entries` | the first two are out, the third is tested |
| 3, 26 Dec 18:15 | 2 Vegas | `generate-client` checks in memory. The reference did so too | a hint, later out |
| 4, 27 Dec 12:08 | 1 Vega | key order with a shared `$anchor`. The reference too | out |
| 5, 27 Dec 14:39 | 1 Orion | the three tests that had been taken out | back in |
| 6, 27 Dec 19:11 | none | | accepted |

- **A hint that local solvers obey can still fail.** "(checking the final bundle)" worked for three of three local copies and for one of three Vegas. Their notes show why: one read it as an order to the test writer. Four clearer wordings still lost half of the weak readers. Taking the check out of scope worked at once. When a hint helps fewer than half, cut.
- **A cut can cost the length.** With everything but `bundle` out of scope, two Orions fell to 240K. Length here is about 0.32K tokens for each 1,000 characters that a run reads and writes, so 256K needs some 770,000. Count what each saved Orion read of a command before you cut it ([`trj.py`](https://github.com/nabeel-source/Olympus-subs/blob/28acfecf4aa2ddba8fd99ac8a0261a6e7e157a58/redocly-970/fp/trj.py)). With `generate-client` and `build-docs` back in scope, the shortest run was 319K or more in every later cohort.

## Checks

| Check | Runs | Fails | Cause |
| --- | --- | --- | --- |
| Task Prompt Quality | 27 | 10 | the wording gate, in 3 to 7 seconds, for sentences that were rebuilt. The slow fails were about content: a sentence that left the outcome to the solver, a fact that gave a trap away, a rule for `diff` that its documentation contradicts |
| Verify Solution | 29 | 0 | |
| Solution Quality | 18 | 5 | twice the reference changed what a plugin's or a misspelt name does. Count only the names that the feature is for |
| Test Quality | 20 | 10 | one missing row at a time, nearly always the neighbour of a row that had just been added. After a finding, write out the whole family and check it on every saved solution |
| Reward Hacking, Verify Tests, Verify Flakiness, Scope Gate | - | 0 | |
| Trial QA | 6 | 5 | see above |

- **Going back to judged bytes brings the verdicts back.** Test Quality, Verify Tests and Verify Flakiness read fresh again the moment the earlier test file was uploaded. The same holds for runs: with the old prompt restored, the re-evaluation offer was open again. A check that has judged other bytes since then has to run once more.
- **Do not upload over a green board without asking.** Three more tests went up while the user waited for the last check, and everything read stale. They had been worth having, and they were not worth that. Going back took ten minutes and one token. A tests-only gap can be closed after the runs, because the re-evaluation stays open.

## Sourcing

The issue is one sentence and an example. It had been open for four years to the day, without a single comment. It looks like a loop. The reference stayed small, and the work was in what the loop meets: settings from five places, a file that is read again, neighbours that run each time. It suits Olympus because the untouched program judges every case. It was expensive for the same reason. Offer such an issue together with the list of what stays out.
