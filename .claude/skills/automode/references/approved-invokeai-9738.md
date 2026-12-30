# What Shipd approved for InvokeAI #9738 (standalone ERNIE-Image prompt enhancer)

Shipd accepted problem `kh7dgjnm7h2d237hbg6bhyd2g98jzjsw` as final on 7 Dec 2026 at 18:08 UTC. The official pools were **Orion 0/4 and Vega 4/4**. Trial QA passed at 17:39 UTC (30 tokens for 8 working runs) with 0 blocking findings: all four Vega passes `PASS_VERIFIED` and all four Orion fails `FAIL_VERIFIED`. Every Orion run measured 1.82M-2.83M against the 256K floor. The accepted bytes are Description.md `5361b1d6` (273 words), test.patch `56bf24d0` (47 new tests: 29 Python, 18 web), solution.patch `daf957ed` and Dockerfile `b625dff1`. [Notebook](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md) · [Accepted deliverables](https://github.com/nabeel-source/Olympus-subs/tree/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/deliverables) · [Issue](https://github.com/invoke-ai/InvokeAI/issues/9738)

The task: the model manager identifies the released standalone enhancer file (`ernie-image-prompt-enhancer.safetensors`, under that name or any other) as an ERNIE-Image `prompt_enhancer`, while the Ministral 3B file keeps installing as the encoder. Every ERNIE-Image loader variant gets an optional `prompt_enhancer_model`, which takes the place of a pipeline's bundled enhancer. The picked enhancer must rewrite a prompt exactly as the bundled one does, which takes a tied output head, the Tekken tokenizer embedded in the file and the released chat template. Generate offers the picker, encodes the rewrite, and records it in `enhanced_prompt` beside the typed `positive_prompt`, with `CORE_METADATA_VERSION` at 1.4.0.

## Vega 4/4 was accepted: never make correct Vega passes fail

The board banner read: "ready (success) - Orion solved this 0 of 4 times, Vega solved this 4 of 4 times, Orion's shortest run 1.82M. This problem is ready to submit."

While Trial QA was running, the user's own plan for the next round was to add tests, edge cases and test pairs that would make every Vega pass but one fail, keeping one Vega alive. The advice was not to. The four passes were correct, so a test that failed them would fail a correct solution: an unfair fail (`FAIL_UNFAIR_TEST`), and Trial QA fails the problem for it. Trial QA marked all four Vega passes `PASS_VERIFIED`, with 0 wrong passes and 0 unfair fails, and the problem went to submit at Vega 4/4. The user submitted the same day (clicked 18:02 UTC). The submit verification rebuilt and graded the delivery bundle, and at 18:08 UTC the record read problem status `accepted`, latest version reviewState `accepted_as_final`, submitVerification status `submitted`, with no failure. The user confirmed the same day, on another of their submissions, that a 4/4 Vega pass is accepted. [Trial QA passed](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L601-L611) · [Accepted](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L613-L618)

What the rows judge since 21 Nov 2026:
- `solvable` needs one solve on Orion or Vega. Here Vega gave four.
- Only Orion is capped: at most 25 % of its runs (0 or 1 of 4).
- Only Orion's runs carry the 256K sequence-length bar: every Orion solve, or every Orion run when Orion never solves. Orion never solved here, so all four runs counted; the shortest was 1.82M.
- Vega's pass rate and sequence length are not judged. The Vega passes ran 675K-1.24M.

What follows:
- Make a problem harder only for Orion over its cap or for a pass that is wrong, never for Vega's count. The construction plan for this draft was passes first, then harder with tests-only edits; under today's rows that hardening applies to Orion and to wrong passes only.
- Tests aimed at correct Vega passes would also have staled the checks and Trial QA, and Trial QA would have read the new failures as unfair.
- The first Trial QA round of this draft shows the legitimate case: two Vega passes that were demonstrably wrong ([lesson 1](#1-trial-qa-finds-any-divergence-demonstrable-on-a-covered-input-a-round-was-lost-to-control-token-spellings)). Tests for that defect alone are fair.
- Older lines in these skills capped Vega or treated a Vega pass as a risk. The [standing rule](../SKILL.md#vega-passes-are-always-fine-any-number-4-of-4-included-standing-rule-7-dec-2026) wins over them.

| Run | Trial QA | Sequence | Graded result |
| --- | --- | --- | --- |
| Orion #1 `rd74rm4r` | `FAIL_VERIFIED` | 2364K | 47/47 new; 8 base: changed the signature of `_pipeline_has_prompt_enhancer`, and its single-file path newly reads `context.config` |
| Orion #2 `rd75cb7n` | `FAIL_VERIFIED` | 2028K | 47/47 new; base collection error after renaming a helper an existing test imports (1301 base tests missing) |
| Orion #3 `rd7ch8sc` | `FAIL_VERIFIED` | 2833K | 47/47 new; 8 base, the same changed helper interface as Orion #1 |
| Orion #4 `rd72vs2q` | `FAIL_VERIFIED` | 1819K | 47/47 new; 8 base: moved `_pipeline_has_prompt_enhancer` out of the class into a module function with a different signature |
| Vega #5 `rd79f4rd` | `PASS_VERIFIED` | 1242K | 47/47 new, 0 base |
| Vega #6 `rd79svjb` | `PASS_VERIFIED` | 968K | 47/47 new, 0 base |
| Vega #7 `rd78mbsa` | `PASS_VERIFIED` | 675K | 47/47 new, 0 base |
| Vega #8 `rd78djbv` | `PASS_VERIFIED` | 768K | 47/47 new, 0 base |

Trial QA left one non-blocking LOW finding on the tests: no test compiles a Canvas graph with a processing size different from the widget size and asserts that the enhancer gets the processing width and height. It was not acted on. After Trial QA passed nothing was pushed or fired, because any push or batch stales Trial QA and an edit cancels a pending submission.

## The route

| Step | Inputs | Graded | What decided it |
| --- | --- | --- | --- |
| First cohort, 6 Dec: an Orion probe, then 3 Orion + 4 Vega | the user's prompt with its system prompt restored, `c82b1bee`, tests v1 | no verified solve | Orion's private-helper regressions; two `fault=problem` runs from fixture geometry; Vega #5 `PASS_CHEATED` for a regenerated snapshot |
| Re-evaluation 1, 6 Dec | tests v7: release-geometry fixtures, metadata version 1.4.0 | 0/8 | Vega #5 failed only the version test Test Quality had required |
| 4 fresh Vega, 6 Dec | v7 | 0/4 | parity and the version bump; one `FAIL_TEST_BROKEN` (`fault=problem`) from a fake context without `context.util.signal_progress` |
| Re-evaluation 2 of 12 runs, 6-7 Dec | tests v9c: the repository's `MagicMock` context, the toy model's control-token rows zeroed | two Vega passes (#3, #6), Orion 0/4 | as the local replays predicted, run for run |
| Trial QA round 1, 7 Dec | v9c | FAILED | both passes `FAIL_FALSE_PASS` on the control-token gap (lesson 1) |
| Fresh 4 + 4, 7 Dec | prompt v10 `5361b1d6`, tests v10d `56bf24d0` | Orion 0/4, Vega 4/4 | every agent row green |
| Trial QA round 2, 7 Dec | v10d | PASSED | 8/8 graded correctly; accepted at 18:08 UTC |

[Re-evaluation 1](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L385-L407) · [Re-evaluation 2](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L458-L468) · [Fresh cohort](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L559-L599)

## Lessons

### 1. Trial QA finds any divergence demonstrable on a covered input. A round was lost to control-token spellings.

- Round 1 ruled both Vega passes (#3 `rd7b1sm2`, #6 `rd7cxxh6`) `FAIL_FALSE_PASS`. The one blocking finding: the rewrite-parity tests used only prompts without tokenizer control-token text. A standalone enhancer that encodes `[INST]`, `</s>`, `<s>` or `[SYSTEM_PROMPT]` typed in a prompt as plain text, where the bundled `pe_tokenizer` reads them as control tokens, passed every hidden test while its rewrites differ from the built-in enhancer's.
- The local pre-mortem had found this gap and a second one, control tokens the model emits mid-text, which MistralCommonBackend decodes differently from the ByteLevel decoder. It rated each 3-11 %. That calibration was wrong: Trial QA constructs the inputs on which a pass differs from the task, so a demonstrable gap is a blocking gap.
- The v9 scope-down hid the second gap. Zeroing the toy model's control-token rows stopped the two decoders disagreeing in the tests, and with it two solutions passed that the reference and the built-in enhancer disagree with.
- Probes showed the reference matching the built-in on both cases, and Vega #3 and #6 on neither. Those passes were wrong, so targeting them was right. v10 added the spelling and mid-text decode tests, and a five-lens gap hunt with 19 mutants closed the neighbouring gaps before the push. This is the one legitimate reason to target a Vega pass.

[Trial QA failed](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L470-L493) · [Report](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/fp/trialqa-v9c-report.json) · [Gap hunt](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L495-L528)

### 2. The description edit ended the re-evaluation offer and forced a fresh cohort.

- Both re-evaluations landed as the local replays predicted, run for run. A re-evaluation needs the description, Dockerfile and commit byte-identical to the graded batch; the CLI offer read `no_runs` throughout, and the user started each one from the page.
- After round 1, the route analysis showed that tests-only plus a re-evaluation yields no solve on honest tests: at v7, with live control tokens, parity passed only for runs that failed another requirement. A fresh Vega run on the unchanged prompt was estimated at about 8 %; with the control-token rule and the 1.4.0 stamp stated, about 35-40 %.
- The user chose the description plus tests route. The v10 prompt (273 words) adds "under that name or any other", the control-token sentence, "CORE_METADATA_VERSION would take the next minor version, 1.4.0", and "apart from that version stamp" on the metadata clause. The gate then read no re-eval offer, so the cohort was fresh, and every check ran again first.
- Make that trade only when replays show the re-evaluation cannot reach the target. Here it could not. The fresh cohort came in at Vega 4/4 against a forecast of about 25 % per Vega run.
- A new sentence also opens new ground for Test Quality (lesson 4).

[Route analysis](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L488-L497) · [No re-eval offer](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L543-L557)

### 3. Private-helper regressions of pre-existing tests were ruled fair twice.

- Round 1: Vega #7 `rd7dc9rp` had 0 new failures, but it renamed the private helper `_build_ministral3_config` and edited the existing test that imports it. Grading restores that test, the import fails and pytest aborts. Trial QA ruled it `FAIL_VERIFIED`.
- Round 2: all four Orion runs passed all 47 new tests and failed only pre-existing loader tests, after changing, moving or renaming helpers those tests call or import. Trial QA ruled all four `FAIL_VERIFIED`.
- Before firing Trial QA, ground every failed test by hand. Here each was a p2p test with `fault=agent`. The basis: the existing suite is the repository's contract, and the prompt says "If none is chosen or use_prompt_enhancer=False, everything would be unchanged from current behavior."
- Do not loosen the base suite to turn such a run into a pass. Dropping `test_ministral3_encoder_loader.py` from base to rescue Vega #7 was rejected as a post-hoc removal of a regression check every grader called legitimate. [gVisor #3525](approved-gvisor-3525.md) went the same way.
- Every Orion run here passed every new test, so Orion's 0/4 rested on these regressions alone.

[Round 1 rulings](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L472-L474) · [Grounding before round 2](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L593-L597) · [Rejected cut](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L380-L382)

### 4. Test Quality's finding on other text-only language models, and why the new test asserts the positive case too.

- "Under that name or any other" made content detection the requirement. Test Quality then found that no test kept a text-only language model that is not Ministral 3B (another hidden size or layer count) out of the new `prompt_enhancer` type. An identifier keyed only on Mistral-style keys and no vision tower would offer any text-only Llama or Mistral checkpoint as the enhancer.
- v10d (tests only) added `test_the_prompt_enhancer_type_takes_the_ministral_3b_enhancer_but_no_other_text_only_language_model`, parametrized over a 64-wide, 4-layer Llama-layout toy and a 4096-wide, 32-layer Mistral 7B header.
- The test also asserts that the real enhancer installs as the prompt enhancer. A pure negative would be green at the pin and trip Verify Solution. With the positive half it is red at the pin and green on the reference, a geometry-blind identifier mutant fails it, and every archived run passed both new cases.

[Finding and repair](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/handoff.md?plain=1#L533-L540) · [Test Quality report](https://github.com/nabeel-source/Olympus-subs/blob/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/fp/checks-v10/verifyFairness-v10c.json)

### 5. Review every graded run locally before Trial QA.

- Each finished run was downloaded and replayed locally against the live tests. All eight matched the platform.
- Three of the four Vega passes (#6, #7, #8) had a Trial QA-style review with three lenses (spec; tokenizer and output; install, web and metadata). All three were ruled TRUE_POSITIVE. On Vega #7 the tokenizer lens found 0 encode differences in 1,458 cases and 0 decode differences in 3,400 against the bundled `pe_tokenizer`, and 64/64 equal rewrites end to end across the bundled, single-file, GGUF and picked paths, 46 of them with mid-text control ids. Vega #5 finished as the user fired Trial QA and had the replay only.
- Non-blocking notes were recorded, not fixed: openapi.json not regenerated, docs not updated. On Vega #8 the skeptics rated each about 5 % to be called a wrong pass. Trial QA flagged neither.
- A residue the reference shares (the core_metadata node version bump leaves 16 bundled workflows failing a test outside the graded base suite) was held for Trial QA to name. It did not.
- `trialqa-gate` read NO-GO on bookkeeping files only. The substance was in the review journals and the per-run vet records.
- This review is also how you know a Vega pass is correct. A pass reviewed as correct is kept, whatever the count.

[Reviews](https://github.com/nabeel-source/Olympus-subs/tree/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/fp/v10d-review) · [Per-run vetting](https://github.com/nabeel-source/Olympus-subs/tree/74854bf61a175826b40972df8ad955e44d8343ed/invokeai-9738/fp/cohort-v10d)

## Platform mechanics observed

- **Submit:** the verification rebuilt and graded the delivery bundle ("Building + grading the delivery bundle") and finished six minutes after the click. Do not push or submit again while it runs.
- **Trial QA price:** 30 tokens for up to 12 graded runs, then 5 a run. The passing round cost 30 for 8 working runs.
- **Re-evaluation offer:** the CLI read `no_runs` while the board listed stale graded runs. The user started both re-evaluations from the signed-in Rollouts panel.
