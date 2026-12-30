# What Shipd approved for Apicurio #10059 (Maven `transitive` / `dereference`)

Trial QA passed draft `kh74pdv6yada4crxtn4zm9v79d8k5h5n` with **0 blocking and 0 non-blocking findings** on the second re-evaluation of the last cohort (revision `df758456`, 6 Dec). The graded pools were **Orion 0/4 and Vega 1/4**. Every Orion run measured 683K-970K, so the length row passed with only Vega solving. That submission then failed Shipd's image-rebuild verification. The draft was approved on 7 Dec on revision `408eb4cf` (see [the last section](#approval-after-the-vanished-image-block-7-dec-2026)). The approved bytes were:

- prompt v28, 109 words;
- tests v32, with 63 base and 54 new cases;
- solution v5: the reference with an own-chain loop check, minus a lexical `normalize()` on the configured path;
- the Dockerfile that builds the Registry from the pinned checkout.

From cohort `5d861036` (4 Dec) on, the route took six cohorts, three re-evaluations and four Trial QA rounds. Earlier prompt versions had added their own cohorts, a re-evaluation and two more Trial QA rounds. Most of that spend is avoidable with the lessons below. [Notebook](https://github.com/nabeel-source/Olympus-subs/blob/cae6988ba575f50be5488f126c0637e08254488e/apicurio-10059/handoff.md) · [Final Trial QA](https://github.com/nabeel-source/Olympus-subs/blob/cae6988ba575f50be5488f126c0637e08254488e/apicurio-10059/verification/trialqa-reeval-798c566a.json)

## The route, cohort by cohort

| Batch | Prompt change | Graded | What decided it |
|---|---|---|---|
| `5d861036` | 72 words (`5019ba6f`) | 0/8 | three Orions failed two layout tests graders called unfair; Vegas put the options per artifact. Re-evaluation `3ccbc364` on tests v9 passed Orion #1; Trial QA overturned it on a Thrift sibling include |
| `d3bea1bc` | 82 words | 0/8 | Orions failed the Thrift sibling include (Orion #1 also an OpenRPC fixture bug); Vega #5 and #8 refused finite loops, #6 and #7 failed broadly |
| `bb39b0cd` | "may stop with an error" on loops | 0/8 | Vegas failed absolute-URI and DEFAULT-group tests |
| `ca187225` | "Our imports are relative paths" (URIs out) | 3 Vega passes | Trial QA overturned all three (see below) |
| `040463df` | "inside the project directory" and "wherever the plugin takes those settings" added; escaped-spaces clause removed | 0/8 | every run failed the same 14 escape tests |
| `035b85c1` | clause restored; dereference limitation stated | Orion 2, Vega 1 | Orion over the cap and one fairness flag; fixed by two re-evaluations |

The `ca187225` overturn had three causes:
- all three Vegas confined downloads to `${project.basedir}`, which the prompt did not allow;
- the reference's `dereference` hit Registry's HTTP 500 on an escaped `$ref`;
- the option placement was ambiguous.

The two re-evaluations of `035b85c1` used tests-only edits:
1. **Tests v31:** a strict Avro test plus a DEFAULT-alias loop. Orion #1 now failed; the re-evaluation gave Orion #2 and Vega #5 as passes.
2. **Trial QA flagged Orion #2's pass.** It refuses any symlink, even inside the project, and no test checked that.
3. **Tests v32:** the symlink test. On re-evaluation Vega #5 was the only pass, and Trial QA then passed.

## Lessons

**1. Freeze the prompt early. After that, re-evaluate with tests-only edits, predicted by replay.** All three re-evaluation predictions were exact, run for run. The tool was a local replay of every preserved patch against the candidate tests, the same `replay` that `olympus.sh` offers. Typical changes: relaxing a test a grader called undocumented, or adding a fair test that one passing Orion misses. A prompt edit invalidates every preserved patch, so it costs a fresh cohort, plus every quality check again and Trial QA again. [v30 replay](https://github.com/nabeel-source/Olympus-subs/blob/cae6988ba575f50be5488f126c0637e08254488e/apicurio-10059/verification/proof-v30/) · [v32 replay](https://github.com/nabeel-source/Olympus-subs/blob/cae6988ba575f50be5488f126c0637e08254488e/apicurio-10059/verification/proof-v32/)

**2. A prompt clause can be load-bearing for every agent's design. Never delete one to quiet a check.**
- Test Quality had linked "our JSON Schemas have escaped spaces in their references" to `dereference`.
- Dropping that clause took the next cohort from 3 of 4 Vegas passing every test to **0/8**. All eight failed the same 14 escape tests: they saved `%20` JSON/XSD/WSDL references under literal names, generalising the `order%20types.graphql` example.
- Six of the eight also mis-rooted Protobuf imports.
- The removal had been rated minor, and replays of patches written under the old prompt still passed the escape tests, because a replay cannot see a prompt change. A forecast for a changed prompt rests on judgment; say so.
- Keep the clause and answer the check another way (lesson 4).

[Cohort 040463df evals](https://github.com/nabeel-source/Olympus-subs/blob/cae6988ba575f50be5488f126c0637e08254488e/apicurio-10059/verification/cohort-040463df/)

**3. Wording that legitimises the design agents naturally build turns false passes into verified ones, and can also lift Orion.**
- These three clauses made the Vega designs correct. The Trial QA rehearsal on prompt v23 rated Vega #5 and #8 legitimate at about 85% (up from 30% and 25%). That version had the first clause below plus a placement sentence later flagged (lesson 9). The loop clause dated from v15, and the second clause replaced the placement sentence in v25:
  - "Our imports are relative paths inside the project directory", for project-folder containment;
  - "wherever the plugin takes those settings", so options may sit at goal level or per artifact;
  - "Maven can either lay that out or stop with an error", for loops back under another filename.
- The same "inside the project directory" moved Orions from output-folder containment, which failed the sibling tests, to project-folder containment. Once the escape clause was restored, the final cohort's (`035b85c1`) Orions went 2/4.
- Before freezing such wording, look at how the last batch's Orions bounded their output.

[Calibration](https://github.com/nabeel-source/Olympus-subs/blob/cae6988ba575f50be5488f126c0637e08254488e/apicurio-10059/verification/calibration-v23/)

**4. Never put a fix in the reference that agents cannot make. State the limitation in the prompt instead.**
- Escaped `$ref` dereferencing fails in Registry's server-side `JsonSchemaDereferencer`, which looks references up by decoded name.
- The test image runs a prebuilt Registry, so no agent and no test can reach that code.
- Fixing it in the reference was proven locally. The Trial QA rehearsal predicted it would turn every Vega pass false, since reference and agent now differ on a behaviour the prompt requires.
- What worked: "`dereference` for Registry's single-file version, which can't inline escaped references yet". Test Quality stopped asking for it.

**5. When Test Quality and a grader disagree on a requirement, keep Test Quality's test.**
- Vega #8's grader tagged the Avro type-name test `FAIL_UNDOCUMENTED_REQUIREMENT` ("imports are relative paths").
- Relaxing it to accept a clean refusal failed Test Quality, and Test Quality gates the re-evaluation.
- With the strict test restored, the re-graded Vega #8 came back fault `agent`, and Trial QA verified it.

**6. Bring Orion under the cap with a fair separator found in the passing patches.**
- A gap hunt reads each passing patch strictly, as Trial QA does, under the frozen prompt.
- It found that Orion #1 compares `DEFAULT` and `default` literally. On a loop back to the root under its own filename, the prompt allows no error there, and Orion #1 reported a version "conflict" with itself.
- Earlier graders had called group-alias handling a reasonable requirement.
- Trial QA then found the next separator itself: Orion #2's blanket symlink refusal.
- Reject candidates the prompt does not ground. Leftover files after an allowed error are one; Trial QA had struck that kind of all-or-nothing rule before.
- Orion 0/4 is accepted when every Orion run reaches 256K.

**7. Test Quality walks the gaps one format at a time. Prove the next likely tests while Verify Solution runs.**
- From 4 Dec evening the blocking findings came in this order:
  - a cycle that never closes;
  - `%XX` other than `%20` in JSON;
  - the same in XSD/WSDL;
  - nested `<artifactReferences>` overwrite;
  - dereference of an escaped `$ref`, and an omitted `<version>`;
  - nested WSDL and GraphQL imports;
  - nested OpenAPI/AsyncAPI/OpenRPC imports;
  - Avro references, and dereference with overwrite.
- A pre-mortem run during Verify Solution predicted the XML follow-up. Drafting that fix and proving it on every preserved patch let it go out minutes after the verdict.
- Bundle into the next push the candidates that cost no pass.

**8. Rehearse Trial QA on the actual passing patches under the proposed wording before spending.** One reviewer per passing patch, plus a skeptic per finding, caught three things before any spend:
- the reference-versus-agent gap (lesson 4);
- placement wording that read as a user requirement;
- "inside the project" being loose for multi-module builds.

**9. Task Prompt Quality judges by bytes, and placement detail trips it.** The same whole-prompt bytes got the same verdict (`5019ba6f` passed twice), but a sentence's verdict depends on the rest of the prompt: "beside `<artifacts>` or on each artifact, whichever the plugin supports" passed in v23 and was flagged `too_prescriptive` in v24. "wherever the plugin takes those settings" passed. Wordings of 93-110 words passed when they added one clause to a passing base, but that is no guarantee. An earlier 85-word edit that added 13 already-passing words to the passing `5019ba6f` failed, and two sentences that passed on `fc651ef9` were flagged on `0701d7fa`.

## Infrastructure and process notes

- **Test Quality sometimes ends with `completed: false`, "Check could not complete. Please retry."** That is infrastructure, not a verdict. Before the single retry, check that the tests are the ones you want graded. Here a local check found the newest cycle test unfair to a valid rewrite design, and it was relaxed first.
- **On this draft the owner fired prechecks, Scope Gate, cohorts, re-evaluations and Trial QA** (the standing rule since 5 Dec covers rollouts, re-evaluations and Trial QA; prechecks and Scope Gate followed this draft's handoff).
  - The `qc-watch` worker adopts jobs the owner has already started, so tell the owner which check is next.
  - `run-one ... rewardHacking --final` refuses when one is already running.
- **The local harness:**
  - an image built from `Dockerfile.local`, which adds the proxy CA, run with `--network none`;
  - a `-k` runner for single tests, plus one variant that runs `TestExisting` (base) cases in new mode;
  - restart a dead `dockerd` detached with `setsid nohup dockerd ... & disown`;
  - run at most two or three containers in parallel.

## Approval after the vanished-image block (7 Dec 2026)

After Trial QA passed on `df758456` (6 Dec), the submission did not go through. The submit verification rebuilds the image from the committed source, and the Dockerfile's `COPY --from=quay.io/apicurio/apicurio-registry@sha256:1034d32d…` named an upstream snapshot digest that had vanished from the public registry; a Shipd reviewer relayed the block. Shipd would not carry the graded runs over, so the fix needed every check, a fresh cohort (Shipd granted the tokens) and Trial QA again. It was approved on 7 Dec at **Orion 0/4, Vega 1/4**, Trial QA clean: one Dockerfile push and one solution push, one cohort, one Trial QA. [Notebook](https://github.com/nabeel-source/Olympus-subs/blob/problem/apicurio-10059/apicurio-10059/handoff.md)

| Step | Result |
|---|---|
| Dockerfile: build the Registry from the pinned checkout | replay of all 8 archived graded patches on the rebuilt image identical to their graded verdicts; image BUILT on Shipd |
| Solution Quality on the unchanged reference | FAIL: one real wrong output (below) |
| Solution v5 (one line) | Solution Quality PASS on its first rerun; every other check, prechecks and Scope Gate green |
| Fresh cohort `972f5092` | Vega #6 `PASS_LEGITIMATE`; Orion 0/4 at 825K-949K; two fails flagged `FAIL_UNDOCUMENTED_REQUIREMENT` |
| The user contests both flags; Trial QA | PASSED: Vega #6 `PASS_VERIFIED`, all seven fails `FAIL_VERIFIED`, `fair` cleared, canSubmit true |

**10. A pinned upstream snapshot digest is a time bomb: the submit verification rebuilds the image.**
- Build the component from the pinned checkout instead. Here: `mvn -B -ntp -T 2 -Dlocal -Pprod -pl app -am -DskipTests package`, then copy `app/target/quarkus-app/`.
- `-Pprod` matters for Quarkus. Without it the default `quarkus.profile` is `dev` and the jar never prints "Listening on".
- Prove the swap before pushing: rebuild locally and replay every archived graded patch. All eight matched their graded verdicts, which is the evidence that agents see the same environment. Here six matched before the push and Vega #7 and #8 a few minutes after it; finish all of them first.
- A Dockerfile change breaks re-evaluation (description, Dockerfile and commit must match a batch). Expect a fresh cohort, and ask Shipd for tokens when the block is theirs to lift.

**11. Solution Quality is a fresh sample on every run, even of an unchanged reference that passed before.**
- Here it found a real regression. The plain download called `Path.normalize()` on the configured file, which collapses `..` lexically. With `proj` a symlink, `ws/proj/../shared/root.json` was written to `ws/shared/` instead of where the OS resolves it.
- Fix only the finding. Prove it with a probe of the reviewer's exact input (old fails, new passes, the pin matches the new) plus the full replay.
- While Verify Solution runs on the fix, a read-only screen (four lenses, three skeptics per candidate) can surface the next latent findings. Here it found two more symlink and XSD edge cases that v4 had always had. Prove their fix as a **held fallback** rather than pushing it over the running Verify Solution. Solution Quality passed on the minimal fix, and the fallback was never needed.

**12. Set `ACTIVE_FAILING_TARGET` before the push, not after.** The worker stopped with "repair marker differs from the registered plan". `qc-watch resume` now re-reads the marker (`prepare_resume`), so set it and resume. Before that fix the no-job ledger had to be moved aside.

**13. A grader's `FAIL_UNDOCUMENTED_REQUIREMENT` on a test Trial QA already ruled on is contested, not repaired.**
- Two runs (symlink only, strict Avro only) came back fault `problem` with a verifier blocker. That fails `fair` and `noEnvBlocker`, and the gate held.
- Changing the tests would have reopened the wrong passes Trial QA struck before; changing the prompt would void the cohort.
- The user contested both blockers from the run pages (`canContestBlocker: true`; the note is stored in `blockerContest.note`), citing the grounding prompt sentence and the earlier Trial QA rulings.
- Filing the contests flipped `noEnvBlocker` to pass at once ("2 contested run(s): Trial QA rules on them"). `fair` stayed failed, so the plan held (`BOARD_HOLD`, `trialqa-gate` NO-GO). The user fired Trial QA from the page; on the CLI that is `trialqa-run <ID> --override` on the user's word.
- Trial QA re-ruled both as `FAIL_VERIFIED`, `fair` cleared and `canSubmit` read true. A read-only rehearsal launched alongside (three skeptics per flagged fail) returned while Trial QA ran and agreed that both fails were fair.

**14. On unchanged agent-facing inputs, the last cohort forecasts the next.** Prompt, tests and the Registry commit were unchanged, and the replay showed the rebuilt image equivalent, so the last cohort (Vega 1/4) was the evidence: about 70 % for at least one pass, about one Vega. It came in at Vega 1/4, Orion 0/4.

- **Push gate.** `push` refuses without a `twobytwo` stamp. On a host without the offline Maven and Registry harness, push with `--no-2x2` and record the reason and the image-replay proof in `handoff.md`.
