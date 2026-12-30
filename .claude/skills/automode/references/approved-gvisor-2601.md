# gVisor #2601 — per-call append and nowait flags

Shipd accepted version 1 as final on 23 December 2026, 19 hours after the draft was created. The re-evaluation graded the four archived Orions at 1/4. Orion #4 was the only solve, with a 4.00M sequence length. Trial QA verified all four outcomes with no findings of any kind. [Accepted submission](https://shipd.ai/quests/olympus/challenges/kh7c6fsjgfamkrr7qmq6bz2pz98mkqtb) · [Handoff](https://github.com/nabeel-source/Olympus-subs/blob/bf67ae3ce66a9887cfd930bf44f626640dbf7c24/gvisor-2601/handoff.md) · [Final board and run reviews](https://github.com/nabeel-source/Olympus-subs/blob/bf67ae3ce66a9887cfd930bf44f626640dbf7c24/gvisor-2601/verification/final-24449aa1.json)

## Do this next time

1. **Start from the harness.** The tests are C++ syscall tests in the repository's own style, and they run in a real sandbox. The runner began in the #1967 draft; this drive added a machine-readable report, a host directory and host files. The image, runner and `test.sh` are in [gvisor-syscall-harness](../../author/references/gvisor-syscall-harness), with the boot fix below built in.
2. **Undo each changed file before the first Test Quality run.** The rule was already mandatory in Author and was skipped here. Two Test Quality rounds failed, and it was 3 hours 14 minutes from the first fail to the pass. The sweep would have found one of the gaps in each round, netlink sockets and then FUSE files.
3. **Compare the reference with native Linux before the first push.** Random operations showed in minutes that ordinary writes on host files were wrong in the reference and at the pin. No written test had noticed.
4. **Over the Orion cap, read what each solver admits before hunting for a separator.** All three failing Orions had written down their own gap.
5. **Keep a new test inside the new feature.** A test of an ordinary call that the pin already gets wrong is rejected, however deterministic it is.

## The route

| When (UTC) | Step | Result |
| --- | --- | --- |
| 22 Dec 10:41 | Draft, prechecks, Scope Gate, image | first precheck failed on a predictable test file name; the rest passed |
| to 16:33 | Quality checks | 7/7 after one Phrasly pass, one Solution Quality fail and two Test Quality fails |
| 17:11 to 20:08 | Four Orions, Trial QA 1 | Orion 2/4, over the cap; all four grades verified, no findings |
| 20:32 | Push of the first separator | Solution Quality failed a reference repair, then Test Quality rejected the test |
| 22:05 | Push of the second separator | Test Quality passed; Verify Flakiness failed on a hung kernel |
| 23 Dec 00:39 | `test.sh` boot fix | 7/7 |
| 02:04 to 02:26 | Re-evaluation (19 tokens), Trial QA 2 (20) | 1/4, passed |
| 05:31 | Submitted | accepted at 05:38 |

Verdicts: Task Prompt Quality 8 (1 FAIL), Solution Quality 6 (2 FAIL), Test Quality 6 (3 FAIL), Verify Flakiness 3 (1 FAIL), Reward Hacking 2. The accepted size was 227 production lines in 15 files, plus 525 lines of tests and runner. The prompt is 220 words by the platform's count. The draft was created as `feature_request` and accepted as `bugfix`.

## From 2/4 to 1/4 without touching the prompt

Reading the two passing patches found no difference. One program that ran the same 18,000 random calls on native Linux and under each build found one in minutes: ordinary writes on host files. Orion #4 matched Linux on every call, #1 did not, and neither did the reference. [Comparison tools](https://github.com/nabeel-source/Olympus-subs/tree/bf67ae3ce66a9887cfd930bf44f626640dbf7c24/gvisor-2601/tools)

| Candidate | Fails #1 because | Verdict |
| --- | --- | --- |
| An ordinary write after `RWF_NOAPPEND` | a host `pwrite` ignores an `O_APPEND` that the sandbox set | Test Quality blocked it: the pin does the same without the flag, so the solver had kept today's behaviour |
| Two writers appending with `RWF_APPEND` at offset -1 | the position is computed from a file size read before the write, so it can end after the other writer's byte | passed Test Quality twice; Trial QA reproduced the failure 3 of 3 times and ruled it fair |

The second one had been set aside in favour of the first, because it depends on timing and the prompt never mentions two writers. That cost about 90 minutes. What made it fair is that the prompt's sentence has no exception ("either flag should leave the position immediately after the `X`") and that the failure is in code the flag introduced. #1's own comment there says the position "can be stale".

Three blind reviewers called it fair but put the chance of a block at 0.40 to 0.45. That is not the six-judge P(unfair) scale behind the 0.35 line, and this is one case. With the prompt frozen, a failed attempt cost only the stale checks, so it was worth trying.

The detection rate was measured: 2,000 appends per writer failed #1 in all five runs before the push, and the reference later passed 100 of 100.

## The surface that failed two of the four

Orion #2 and #3 implemented the flags for tmpfs, gofer and FUSE files and left `fsimpl/host/host.go` alone. Files that the host hands to the sandbox as open descriptors, such as standard error, still returned `EOPNOTSUPP`. Both solvers said so in their final messages. Trial QA ruled the tests fair, because those are files that the prompt asks to support.

The tests exist only because each production file was undone in turn and `host.go` turned out to be uncovered. `test.sh` wraps `runsc` so that the tests' standard error is a file on the machine. The Dockerfile did not change.

## Reference defects the checks found

- **A host kernel older than the flag.** `RWF_NOAPPEND` needs Linux 6.9, and the test machine runs 6.1. The first reference passed the flag straight through and got `EOPNOTSUPP`. It is now dropped when the descriptor already behaves that way.
- **An ordinary call that gained a requirement.** The repair for the first separator made plain appends depend on the host's `RWF_APPEND` (Linux 4.16). A call that worked before must not start to need a newer host. Simulating an old host, by refusing both flags, reproduced the finding.
- **The same race as #1.** The reference holds an inode-level lock around host writes now, as tmpfs and gofer files already did.

## A whole run that dies is not a flaky test

Verify Flakiness named all 21 existing tests, only with the solution applied. When a whole mode fails together, look for a run that ended without a report. Building once and starting the test machine 111 times, more machines than cores, reproduced one death. Its console showed the emulated Linux kernel hanging in its crypto self-test at boot, before gVisor started.

At that rate a correct solution fails about one grading in 55, because each grading boots twice. The re-evaluation had one expected solve to lose. So the cause was fixed, although one re-run on the same bytes was allowed and would probably have passed.

## Sourcing

The ask is three flags on two system calls. The pin already defined them and refused them with `EOPNOTSUPP`, or ignored them, in every file type. That gave a 220-word prompt, an exact oracle on native Linux, and Orion runs of 2.59M to 4.00M. The size estimate was 300 to 500 lines and the result 752, with the tests and runner as two thirds of it. Estimate the harness separately from the feature.

One blind Sonnet run passed the 15 tests of the time in ten minutes, and the drive recorded that as a warning of an easy task. Orion went 2/4, then 1/4.
