# Apicurio Registry #9944 — a GitOps sync during dry-run validation

The author reported approval on 22 December 2026. Official Reval graded the same four Orion patches that had been replayed locally. Orion 3 passed. Orions 1, 2 and 4 failed. Final Trial QA verified all four verdicts and reported zero blocking and zero non-blocking findings. [Shipd result](https://shipd.ai/quests/olympus/challenges/kh79kpfr09d8j6z4jcqj15rjk98mhxpr)

## Issue Finder — find a collision a reader can see

At the pin, dry-run validation held the refresh lock while processing a checkout. A refresh that could not take the lock skipped its turn. The task manager already returned a busy validation to the submitted state. That gave Author a precise reproduction and one outcome to ask for. A changed revision should become visible before the dry-run consumes its remaining work, readers should see complete revisions, and the original task should eventually finish. An unchanged revision provides the uninterrupted control. The issue already appeared on the author's shortlist when selected. Its presence there was a reason to recover that handoff and check live duplicates and upstream claims. [Upstream issue](https://github.com/Apicurio/apicurio-registry/issues/9944) · [Polling storage at the pin](https://github.com/Apicurio/apicurio-registry/blob/1b4006d190e65cde805d7ea90b5144a186ff6f60/app/src/main/java/io/apicurio/registry/storage/impl/polling/AbstractPollingRegistryStorage.java)

## Author — choose the last observable unit of work

An early prompt allowed validation to finish the current artifact version. Trial QA marked two failures unfair because the test required a yield between rules on that version. Removing the unsupported assertion gave three local passes in four. The author then specified the deadline explicitly. Even on the last version, a changed revision must publish before the last queued rule finishes. That public change required a fresh cohort. The later patch-only repairs preserved this new cohort for Reval.

Pause a real policy evaluation on the last artifact version with one rule still queued. From that same point, deliver a changed revision and an unchanged one through both manual sync and normal polling. In the changed case, check publication while work remains, inspect what readers can see, find the interrupted task in the logs, and follow its original ID and checkout through completion. Interrupt it twice and compare the number of free validation polls before each retry. The unchanged case should finish all its work. This deadline allowed checkpoints on either side of a rule and different locking strategies. A separate test depended on a branch literally named `null`. Its no-sync control reproduced the same failure, which traced to existing checkout handling. The final suite used an ordinary checkout.

Two gaps surfaced in separate review rounds. Both are now covered in the graded suite.

| Case | How to exercise it | What distinguishes a correct result |
| --- | --- | --- |
| A scheduled poll detects a change during the default three-second quiet period | Hold validation at the same checkpoint. Advance polling time in controlled steps. Pair the changed revision with an unchanged one. | The previous reference finished all three work units before giving way. The repaired reference yielded with work outstanding, then published the complete revision. |
| A worker runs a sync after finishing an uninterrupted validation | Drive both jobs on the same worker. Read the old groups after validation, commit another revision, then poll and read again. | The new groups become visible. The clean pin also passes, so this belongs in the baseline. The observation works with any cancellation mechanism. |

## AutoMode — spend the next check on the demonstrated defect

Trial QA verified the solver grades while finding a defect in the reference. A private diagnostic reproduced it. The next Test Quality review asked for that case in the graded suite. A later review identified the reused-worker control. For a similar repair, exercise the previous reference, the corrected reference and the normal operation that follows cleanup before publishing. Freeze the prompt, Dockerfile and pin when the existing contract covers the repair.

| Final suite | Baseline passed | Feature tests passed |
| --- | ---: | ---: |
| Clean pin | 54/54 | 0/12 |
| Previous reference | 54/54 | 11/12 |
| Repaired reference and Orion 3 | 54/54 | 12/12 |
| Orions 1, 2 and 4, each | 54/54 | 11/12 |

The three failing patches each missed the longer delay after a second interruption. Shipd offered the original four runs for 19 project tokens. Verify Solution unlocked the targeted Test Quality rerun. Test Quality cleared with eight advisories, and six executions of each test configuration agreed. The later Trial QA report had zero findings. The change used 115 production lines and 497 test and runner lines. The 1/4 result and line counts are measurements from this submission.
