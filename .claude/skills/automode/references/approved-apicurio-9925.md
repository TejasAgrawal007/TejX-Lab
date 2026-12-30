# Apicurio Registry #9925 — Git history dates for GitOps metadata

On 22 December 2026, Trial QA verified one Orion pass and three failures and reported zero blocking and zero non-blocking findings. Reval graded the original four patches. Orion 1 remained the only solve, with a sequence length reported as 805K. The test and reference repairs below preserved the public prompt, upstream commit and Dockerfile. [Shipd result](https://shipd.ai/quests/olympus/challenges/kh75nadmpqwgg07gvmne0ckams8mg2fp)

## Issue Finder — trace a date to its source

An unrelated README commit made old schema metadata look new after sync. At the pin, the pull sidecar already supported full history via `APICURIO_GITOPS_PULL_DEPTH=0`. The useful scoping question was which file supplied each date. A version could refer to its own `contentMetadata` file or live entirely in the artifact file. Tracing `GitRepo.collectFiles` through the polling loader to the registry client's response exposed both cases and kept sidecar work out of the ask. The original ledger entry was the author's shortlist. Check live Shipd duplicates and upstream claims independently when resuming such a candidate. [Upstream issue](https://github.com/Apicurio/apicurio-registry/issues/9925) · [Pinned GitOps source](https://github.com/Apicurio/apicurio-registry/tree/1b4006d190e65cde805d7ea90b5144a186ff6f60/app/src/main/java/io/apicurio/registry/storage/impl/gitops)

For a comparable estimate, count the tests and runner as well as production changes. The 300–500-line target finished at 566 changed lines after review, with 198 in production Java, 293 in test Java, 57 in the runner and 18 in documentation.

## Author — distinguish a merge that inherits a file from one that edits it

Use a real Git repository with fixed commit dates. Publish a snapshot, wait until the status API identifies that commit, then read the dates through the registry API. In the four-day fixture the artifact was added on day 1, external version metadata on day 2, the artifact alone changed on day 3 and a README on day 4. The enabled result was days 1/3 for the artifact and 2/2 for the version. Exercise each YAML field override independently. Run the identical history with the option absent and explicitly false to establish the pin's behavior.

| History | Expected client result | What exposed the defect |
| --- | --- | --- |
| A topic branch adds the file on day 5 and edits it on day 6. The receiving branch edits a README on day 7 and merges cleanly on day 8. | Created on day 5, modified on day 6. | A first-parent comparison reported day 8 for modification. It passed the other eight feature tests. |
| Two branches independently add the path on days 6 and 7. The day 8 merge writes content different from both parents. | Created on day 6, modified on day 8, in either parent order. | The first reference reported day 7 for creation when the later addition was on the first parent. |

Give the fixture its own Quarkus test profile so another suite's repository state cannot affect the result. The default-mode class passed alongside all 17 upstream smoke tests. One nested versionless artifact sufficed in ordinary runs. A separate instrumented sync loaded 1,036 files in 7.733 seconds and observed the exact loaded commit. That timing is a measurement from one machine.

## AutoMode — replay the verifier's compilation environment

The first Trial QA verified the four solver verdicts but found the conflict-resolution bug in the reference and a gap in the tests. The next Test Quality review identified the missing clean merge. Check both merge shapes against the reference before paying for review. The final baseline passed 45/45 on the pin and the reference. Feature tests passed 0/9 on the pin and 9/9 on the reference.

For each saved patch, restore pre-existing upstream test files as the verifier does, retain solver-added test classes and include them in compilation even when the runner selects other classes for execution. Orion 1 passed both suites. The other three failed before assertions because their added tests called helper methods absent from the restored pin. Omitting those classes would give a misleading replay. Inspect the compiler diagnostic before attributing a failure to feature behavior.

Here, only Verify Solution had to run again to unlock the corrected Test Quality check. Test Quality then passed with zero blockers. Shipd offered the same four runs for 19 tokens while some checks were stale. Read both the offer and the launch gate before handing Reval to the author. Official Reval matched the local prediction on all four runs.
