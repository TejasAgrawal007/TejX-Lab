# Apicurio #5297 · Branch-scoped compatibility levels

Shipd accepted this submission as final on 16 December 2026 UTC (`kh7ay304edtsdztcsvqqqpne1d8m3kt2`, pin
`9338ef9b7c9c6adf7ded430f71e26077082e0695`). A re-evaluation of the four saved Orion solutions of the second
cohort graded one verified pass and three verified fails, exactly as the local probes predicted run by run. Trial QA
round 3 (03:44Z, price 20, 4 graded runs) reported zero blocking and zero non-blocking findings. The passing run's
sequence length was 1.11M. [Upstream issue](https://github.com/Apicurio/apicurio-registry/issues/5297) · notebook
`apicurio-5297/handoff.md` on `problem/apicurio-5297`.

## The task

Six new compatibility levels: BACKWARD, FORWARD and FULL, each as `_BRANCH` (compare with every version on the
branches the new version is being added to) and `_BRANCH_TIPS` (compare with the tip, the first version a branch
query returns, of every user-defined branch). Only user-defined branches count, disabled versions are skipped (a
disabled tip falls through to the next version), and versions outside the artifact's compatibility group are
skipped. The branch set comes from the v3 create call that adds the version: create artifact with its first
version, create version, or create with `ifExists=CREATE_VERSION`, with dry run giving the same answer. The
Confluent-compatible API refuses to set or read a branch level, while its compatibility checks behave as the plain
level of the same direction and deleting a level still works.

The reference changed 9 production files, +390/-27; most of it is one new class that resolves branches through
storage, pages each branch, and filters state, system branches and group labels before loading content. The
accepted test.patch has 96 new cases in 6 classes (plus the harness's result-reporting canary) and 47 base cases.

## The route

| Stage | Prompt | Runs | Result | Trial QA |
| --- | --- | --- | --- | --- |
| Candidate 10 | no hint | 4 Orion, 2 Vega | Orion 4/4 graded passes, Vega 1/2 | Round 1 FAILED: all four Orion passes FAIL_FALSE_PASS |
| Candidate 13 | one hint clause added, Confluent sentence clarified | 4 Orion (fresh) | 3 graded passes: 2 verified, 1 false | Round 2 FAILED: one blocking finding |
| Candidates 14-17 | unchanged; tests only | re-eval of the 4 | Orion 1/4 | Round 3 PASSED, 0 and 0 |

Fourteen graded runs in all. Task Prompt Quality failed once, `too_prescriptive`, before the user supplied the
prose; it passed on every run after that.

## 1. Identifiers the store matches: test a case-insensitive store

Trial QA round 1 (HIGH severity, HIGH confidence) struck every Orion pass of the first cohort. Each matched
requested branch ids to stored ones with Java string equality, but MySQL stores branch ids under the
case-insensitive `ascii_general_ci` collation. A request naming `RELEASE` is added to the existing `release` branch
there, and the solutions compared it with nothing. The fix was a test class on an H2 profile that ignores case,
next to the tests that keep two branches apart on the case-sensitive default store. Replayed on the first cohort,
all six runs (4 Orion, 2 Vega) failed those tests. A second, LOW-severity round-1 finding was a prompt gap: what
Confluent checks and DELETEs do when a branch level is configured. A one-sentence clarification closed it.

## 2. One clause is a switch, not a dial

With the case tests in, the first cohort read 0/6 on case. One appended clause, "meaning whichever existing
branches the database would actually add it to", made the next cohort's case handling 4/4: every Orion resolved
branch ids through storage. The rate then came from the remaining traps: SUNSET versions, which stay compared
because only disabled versions are excluded. Orion #2 skipped SUNSET tips (it used `SKIP_DISABLED_LATEST`, which
omits SUNSET), and Orion #1 dropped SUNSET versions from the plain-level path in a compatibility group. Result:
2 verified passes and 1 false pass. Measure a hint clause on a cohort; there is no half-strength version of it.

## 3. Separating a verified pass needs a real behaviour change, and the place to look is existing code

After round 2, Orions #3 and #4 were both PASS_VERIFIED, and the bar needed one of them to fail. Reading their
feature code against every sentence of the prompt found nothing. The separator was in an *existing* handler the
feature had rewritten. With a branch level as the configured default rule and no level of the subject's own,
Confluent `DELETE /ccompat/v7/config/{subject}` answers, on the pin, the reference, #1, #2 and #3:

```
404 {"message":"Subject does not have subject-level compatibility configured.","error_code":40408}
```

Orion #4 answered `200 {"compatibilityLevel":"BACKWARD"}`: a level read off the configured default branch level,
although a Confluent read of that same level is refused (an existing test, which #4 passed). The test asserts both
answers a correct solution may give, an error or `200` with `NONE`, and then the pair: after `PUT FORWARD` the
DELETE returns `FORWARD` and the rule is gone. Grounding: "attempts to set or read them through it should be
rejected ... and so would deleting a level". Test Quality raised nothing on it, and Trial QA verified #4's fail.

Not every difference is a separator. #4 also stamped the compatibility group on a first version created together
with its artifact, which the pin does not. The repository's own docs say "Each new version records the artifact's
group in the same label on the version", so #4 was right and the pin inconsistent; a test pinning the pin's
behaviour would have asserted a bug, and none was written. Read each pass's diff for edits to existing handlers,
check every candidate against the repository's documented contract, and use only a difference the prompt or that
contract decides.

## 4. Regression guards go into existing base classes

Trial QA round 2's blocking finding asked for a test of unchanged behaviour: under a plain BACKWARD rule in a
compatibility group, a SUNSET version is still compared, "as the unchanged code does". Such a test is green at the
pin, so it cannot be a `new` case. It went into the pin's own `CompatibilityGroupRuleTest`, a class already in the
`base` list, with the `test.sh` base count raised. Test Quality's next three runs asked for five more guards of the
same kind, placed the same way in `CompatibilityGroupRuleTest` and `ConfluentCompatibilityConfigTest`. Base grew from 41
to 47 cases. The prechecks answered with a `test_patch_format` WARNING (`base_new_mode_support`: base mode runs the
whole extended classes), not a FAIL. The re-eval graded #1 FAIL_VERIFIED on two of those base cases.

## 5. Test Quality names one gap of a family per run: enumerate the family

The tests-only repair took four Test Quality runs (48 tokens), each blocking on the next unchanged behaviour of a
method the feature rewrote:

1. plain levels compare DEPRECATED and SUNSET versions on an ungrouped artifact; disabled versions in a group are
   ignored;
2. disabled versions on an ungrouped artifact are ignored; `DELETE /ccompat/v7/config` returns the deleted level;
3. `PUT /ccompat/v7/config` and `/config/{subject}` refuse an unknown level with 422 and `error_code` 42203 and
   store nothing;
4. PASS, 0 blocking.

The round that closed it covered whole grids rather than the named item: BACKWARD, FORWARD and FULL x grouped and
ungrouped x DEPRECATED, SUNSET and DISABLED for the comparison set; and every Confluent config endpoint, valid,
unknown and absent, with its body, on v7 and on v8 (which delegates to v7). When a feature rewrites an existing
method, write that grid before the first test push.

## 6. Predict the re-eval on the real classes, then let the user fire it

Before each push the changed tests ran on the pin, the reference and every saved patch: first as small probe
panels, then as the real base classes from the candidate `test.patch` (`-Dtest=CompatibilityGroupRuleTest,
ConfluentCompatibilityConfigTest`), plus the 2x2 for the `test.sh` counts. The prediction, #1 FAIL (two base
cases), #2 FAIL, #3 PASS (47 base, 96 new), #4 FAIL (the DELETE case), held for all four runs. The CLI's re-eval
query answered `no_runs` while the board listed the stale runs; the user fired the re-eval from the Rollouts panel,
as on gVisor #3404.

## 7. Platform and harness notes

- **The image at pins after Apicurio #11701** needs the Quarkus plugin warmed in the Dockerfile
  (`quarkus-maven-plugin:3.40.2:go-offline`): the plugin moved out of `app`, and an offline test run cannot fetch it.
- **A chain must not read an empty board as a verdict.** One check chain stopped on a `STEPS` line with no
  `<key>=` field, a failed read; retry such reads.
- **A gate that reads the push table keys on the line "all 4 fields byte-identical".** A column regex misread a
  verified push here and stopped a chain that should have run.
- The balance is the account's: other sessions spent from it between this drive's triggers, so a moved balance is
  not a price.
