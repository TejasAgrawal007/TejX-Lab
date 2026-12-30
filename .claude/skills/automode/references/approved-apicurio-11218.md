# What Shipd approved for Apicurio #11218

Shipd accepted the challenge after Trial QA passed. The fresh cohort graded **Orion 0/4 and Vega 1/4**; the shortest Orion run was 969K tokens. The accepted bytes are the scoped-down prompt v6, test patch tp12 and the rewritten reference sp3; the Dockerfile and upstream pin never changed. [Notebook and handoff](https://github.com/nabeel-source/Olympus-subs/blob/90a93f464ad1/apicurio-11218/handoff.md) · [Approved challenge](https://shipd.ai/quests/olympus/challenges/kh72apezpjfk3wqzasp18q63gs8jsd2h)

The task asks for count limits (`max-artifacts`, `max-total-schemas`, `max-versions-per-artifact`) that hold when several registries share one SQL database. It took three Trial QA rounds, one re-evaluation and one fresh cohort.

## Round 1: honest tests, and why the re-evaluation could not help

Trial QA v1 reported four false Orion passes and one unfair Vega failure. Every Orion run let a write wait on another write's uncommitted content row, which the prompt's no-wait rule forbids. The repairs were a set of identical-content no-wait tests, a direct-SQL "other registry" test, and a MySQL 5.7 statement lint.

**The masking mistake.** One test first failed the only good Vega run (rd7bh) because rd7bh created a new group inside its transaction and made a second create wait. A line that pre-created the group "to isolate the content case" hid that wait. Trial QA v2 found it and ruled the run a false pass. A test may isolate a variable only after you have checked what the excluded state does to each run.

**Replay before a re-evaluation.** Once the masking line came out, no preserved run passed the honest suite. A re-evaluation would only have confirmed 0 passes. Replay every preserved run on the repaired tests first. If none passes, skip the re-evaluation and go straight to a fresh cohort. Vega has no pass cap and cost 10 tokens a run then (20 since 8 Dec 2026).

## Getting passes: scope down where Vega trips, keep Orion's trap

Every Vega failure was group handling, caught between two rules that pull against each other: line 4's "nothing written, not even its group" and line 10's "no waiting for what no set limit counts".

**The requirement-count ceiling.** Adding clarifying clauses failed Task Prompt Quality with `FAIL+RC` ("too many requirements") twice, once with only a five-word parenthetical. The prompt was already at the limit. The accepted v6 made room by deleting two whole families, each removed together with its tests: line 8 (a versionless create still fits when the total is full) and line 7's in-flight clash half. It then added two allowances: a race loser's new group may stay, and a shared new group may be waited on.

**Orion's trap.** Line 4's "nothing written" stayed. It is what leads Orion to insert content inside the limited transaction, which the identical-content and at-limit no-wait tests then catch. The fresh cohort's four Orion runs failed only that.

**Catch the next false pass before the cohort does.** A review found a Vega design (rd7c4) that inserts content inside the transaction once an unlocked estimate says "full", so a same-content version create waits at the limit. The added test, `versionsWithTheSameContentDoNotWaitForAnArtifactCreateRefusedAtTheLimit`, uses a hold helper that also accepts an early refusal: an implementation that refuses before inserting never reaches the hold point and must not be failed for that.

## Test Quality and Solution Quality rounds

- **Test Quality samples one gap of a family per run.** Fixing one race pairing per round costs 12 tokens a round. Covering every pairing at once (artifact, version and if-latest, with the first write uncommitted, under each limit) closed the family in one push.
- **An uncommitted-first race inside the test's own transaction must write into an existing named group.** In `default`, the repository's group path hits a primary-key clash, which marks the shared transaction rollback-only. Trial QA ruled that unfair.
- **A repository contract can anchor a test the prompt does not state.** Test Quality required the dry-run test back because the OpenAPI spec defines dryRun as "whether the operation would have succeeded".
- **"Nothing written" covers content for Solution Quality.** It failed the reference because a refused create left its content row behind (readable at `/ids/contentHashes`). Deleting the row after the refusal raced with other writers: on H2 that gave foreign-key 500s and versions pointing at deleted content.
- **The reference that passed** checks the committed counts without a lock first. If they already rule the write out, it runs the exact normal transaction with its content stored provisionally under a draft-style random hash, so nobody can share it or wait on it. The refusal then rolls it back. If the counts under the lock let it in after all, it rolls back and redoes the write the usual way. A race loser's content is left to the existing orphan cleanup.
- **Trial QA judged the solver differently.** It accepted the one Vega pass even though that run leaves an orphan content row on a refusal, as it had in its first audit. Hold the reference to Solution Quality's reading and forecast passes with Trial QA's.

## Harness and operations

- **Repair coupled tests at run time.** Trial QA flagged two pre-existing tests that solvers edit (LimitsTest and RegistryStorageLimitsEnforcerTest). They were not edited in the patch. Instead `test.sh` restores LimitsTest from the pin, applies an embedded `git apply` heredoc, and removes the enforcer test before Maven compiles. The harness resets solver edits outside the patch first, so the result is the same under either grader.
- **Author-written classes in base mode** draw a `test_patch_format` warning. Three were accepted with a warning only.
- **The platform runs one check at a time.** `shipd checks run-check` queues a job ("pending") behind a running one.
- **Solution Quality can fail without judging anything.** It ended three times in a row after about 30 s with "Check could not complete. Please retry." It then passed after another check had run; the bytes were not the cause.
- **A VM reboot stops dockerd** in cloud sessions. Restart it with `rm -f /var/run/docker.pid; nohup dockerd &`; the images survive.
- **Two Maven runs at once OOM the 15 GB box.** Serialize local replays through two `flock` lanes.
