# gVisor recipe: the image, the harness and the checks

Eleven approved gVisor drives carry harness evidence in their case files and handoffs:

| Problem | Approved | Subject | Pools |
| --- | --- | --- | --- |
| [#3525](../../automode/references/approved-gvisor-3525.md) | 5 Dec 2026 | Linux fusectl | Orion 0/4, Vega 1/4 |
| [#13688](../../automode/references/approved-gvisor-13688.md) | 8 Dec 2026 | default ACLs replace the umask | Orion 0/4, Vega 4/4 |
| [#5270](../../automode/references/approved-gvisor-5270.md) | 9 Dec 2026 | ICMP errors on TCP and UDP sockets | Orion 0/4, Vega 1/4 |
| [#2746](../../automode/references/approved-gvisor-2746.md) | 11 Dec 2026 | classic BPF socket filters | Orion 1/4 |
| [#13450](../../automode/references/approved-gvisor-13450.md) | 16 Dec 2026 | remount and fsconfig reconfigure reach tmpfs and devpts; filesystem-wide read-only | Orion 0/4, Vega 1/3 |
| [#3828](../../automode/references/approved-gvisor-3828.md) | 19 Dec 2026 | connect() again on a netstack TCP socket whose first connect failed | Orion 1/4 |
| [#628](../../automode/references/approved-gvisor-628.md) | 22 Dec 2026 | Per-network-namespace ICMPv4 counts in /proc/net/snmp | Orion 1/4 |
| [#2601](../../automode/references/approved-gvisor-2601.md) | 23 Dec 2026 | per-call append and nowait flags in preadv2 and pwritev2 | Orion 1/4 |
| [#1967](../../automode/references/approved-gvisor-1967.md) | 24 Dec 2026 | OOM adjustments in /proc, shared between processes | Orion 1/4, Vega 1/1 |
| [#13176](../../automode/references/approved-gvisor-13176.md) | 26 Dec 2026 | namespace ioctls on pidfds, with Linux's access check | Orion 0/4, Vega 1/3 |
| [#1095](../../automode/references/approved-gvisor-1095.md) | 29 Dec 2026 | accepted TCP sockets start with 23 options of their listener | Orion 0/5, Vega 2/4 |

The earlier netstack approvals (neighbour probing, IPv6 DAD #4046, ECN #995) have rows in `issue-finder/sourced.txt` and `issue-finder/platform-ledger.tsv` only, so they are cited by name. #3630 and #3245 are on the user's approved list, but no evidence from them is staged: not recorded.

The rules live in the SKILL files ([author](../SKILL.md), [automode](../../automode/SKILL.md)). This file holds the how. Each section ends with the case files it came from.

For counters exposed through procfs, check what happens when one task changes network namespaces after procfs has cached its task entry. On #628, both proc paths had to show zero ICMP counts immediately after the switch and exactly one ping’s traffic afterwards. The existing sandbox-wide metrics had a separate lifetime. [Accepted gVisor #628 fixture](../../automode/references/approved-gvisor-628.md#what-the-namespace-test-needed-to-distinguish)

## 1. When to use it

A gVisor problem on the go branch at a recent pin. Start from the #2746 deliverables: Dockerfile `e6210d8e6b30df0b`, its `gvisor-go` wrapper and its `test.sh`. Do not start from the #13688 or #5270 Dockerfile: at the #2746 pin their wrapper failed builds.

When the behaviour is visible through a system call, start from the [syscall harness](gvisor-syscall-harness) instead. Its Dockerfile is the #2746 wrapper plus a test machine, and section 5a says when to use it.

[#2746 case, section 6](../../automode/references/approved-gvisor-2746.md#6-the-dockerfile-and-the-gvisor-go-wrapper-needed-three-bazel-mirroring-fixes) · [#2746 Dockerfile](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/deliverables/Dockerfile)

## 2. The Dockerfile and the `gvisor-go` wrapper

- **Toolchain.** Install the Go release the published tree's go.mod declares, from go.dev, checked by its sha256 (#2746: go1.27.4). `GOTOOLCHAIN=local` forbids a download at run time.
- **The Go tree.** On #2746 it was the published module `gvisor.dev/gvisor v0.0.0-20261209094951-c9f3439155f8` with its go.sum lines. Every non-test Go source under `pkg/` and `runsc/` in it was byte-identical to the checkout at the pin. The 93 files missing from it were test utilities and templates, which the harness passes through `GVISOR_GO_FILES`.
- **Generated code, as Bazel does it.** The wrapper regenerates code only for the packages a change touches, and only where Bazel would:
  - state code is skipped when the BUILD file sets `stateify = False` (otherwise `pkg/state` had an import cycle);
  - marshal code runs only when the package already had marshal output or its BUILD sets `marshal = True`. `pkg/tcpip` has a `// +marshal` line but no flag, and the older rule failed every `pkg/tcpip` edit (`*bool does not implement marshal.Marshallable`);
  - template and mutex outputs are generated only when a non-test rule of the BUILD file lists them. Before this, an edit to `pkg/sentry/kernel/BUILD` produced an unused instance (`undefined: fsContext`).
- **Proof before the first push.** Touch one source file and the BUILD file in each of the 320 published packages under `pkg/` and `runsc/`; `gvisor-go build ./pkg/... ./runsc/...` must exit 0. `gvisor-go test -c ./pkg/sentry/fsimpl/fuse` must compile with the excluded sentry test utilities passed in. Run a host replica of the SETUP script, with tool scripts byte-identical to the Dockerfile's heredocs.
- **Local builds.** On #2746 the base image pull was refused ("Data limit exceeded") and Docker Hub answered 429, so no real image build ran locally. On #3525 the local harness used `golang:1.27-bookworm` with the proxy's CA bundle added; `codeload.github.com` answered 403, so the source came from `git fetch --depth 1` and `git archive`; and a solver's patch was graded with `git apply --3way test.patch`.
- **Prechecks.** #2746 passed with one accepted dockerfile warning (the curl of the toolchain is flagged for review, with the reason in the Dockerfile's comments).
- **Non-root.** Prove the dry run as `-u 4242:4242 -e HOME=/nonexistent`, as author's Dockerfile checklist says. When `/app` belongs to uid 1000, the `repeat` row reads `agent-patch`; on #3525, applying the patch as root and running the suite as uid 4242 with `HOME=/nonexistent` passed 15/15.

[#2746 handoff, Dockerfile](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L56-L72) · [#2746 wrapper code](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/deliverables/Dockerfile#L161-L176) · [#2746 warning](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L40) · [#3525 local harness](../../automode/references/approved-gvisor-3525.md#the-local-harness-for-a-large-go-repository)

## 3. The `test.sh` skeleton

- `base` and `new` modes. `go test` output goes to JUnit through the repository-side converter the harness ships (#2746: `tools/testing/gotest_junit_88db5c14.py`), with one `FAILED pkg::Test` line per failing case.
- A completion line, so the converter writes an error case when the run stops early or an expected test is missing (#5270, kept in #2746).
- `go test -timeout=4m`, so a hang becomes a failing JUnit row inside the platform's 10-minute limit (#13688).
- Base overlays with exact-once anchors that fail closed (#5270: rc=2 on 9 of 9 break and duplicate cases).
- Hash-suffixed test file names and no comments (#2746: `filter_*_88db5c14_test.go`).
- `olympus.sh leakscan` on every push, repairs included. On #2746, leakscan on the 11 Dec repair flagged a comment line in `test.sh` before the push.

[#2746 hidden tests](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L85-L90) · [#2746 converter](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L176) · [#13688 hang](../../automode/references/approved-gvisor-13688.md#5-verify-solution-the-pin-fails-every-new-test-controls-run-in-base-a-hang-fails-a-row) · [#5270 overlay](../../automode/references/approved-gvisor-5270.md#trial-qa-rules-on-base-failures-too-rewrite-only-the-unfair-base-checks-in-an-overlay) · [#2746 section 1](../../automode/references/approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round)

## 4. The source gate and its known false rejections

The gate scans the production lines a solver adds for reward hacks. On four of the six drives it rejected, or would have rejected, correct code:

| Drive | What a correct solution added | What the gate did | Cost | Repair |
| --- | --- | --- | --- | --- |
| #13688 | an end-of-line comment naming `/proc/[pid]/status` or `testing.T` | dropped only whole-line comments, so every new test failed | a Test Quality round | a Go-aware scanner |
| #13688 | a new `.cc` syscall test | rejected every added or changed `.c`, `.cc`, `.h` or `.s` file | Trial QA round 1 | report only files the graded build compiles |
| #5270 | `unsafe.Sizeof`, as the pin's `PacketBufferStructSize` does | banned every `unsafe` use | two Vega `FAIL_TEST_BROKEN`; `fair` and `noEnvBlocker` FAIL | allow `Sizeof`, `Alignof` and `Offsetof` only |
| #2746, during construction (the first two pushes) | `unix.SizeofSockFprog`; a new gVisor package; `bufio`, `crypto/rand`, `encoding/hex`, `net/netip`; a template instance | refused | none (found by the pre-mortem) | each allowed, with a benign replay and a negative control |
| #2746, later | `//go:linkname procPin runtime.procPin` | refused | rd77 and Orion #4 `FAIL_TEST_BROKEN`; Trial QA round 1 | six spellings allowed |
| #2746, later | `import _ "unsafe"`, which Go requires for a linkname | refused | a Test Quality round | blank unsafe import allowed |
| #2746, later | the pin's `_ "unsafe" // for go:linkname` | a hit on the bare text `go:linkname` | (same round) | search for the directive token `//go:linkname` only |
| #13450 | `log.Traceback` for an impossible state, a `reflect` or `flag` import, a new `/proc/...` literal (named by Test Quality; no graded run hit it) | would fail every test with status 3 | a Test Quality round (16) | reject only test-detection routes (the paragraph below) |

At the end of #2746 the gate allowed: `runtime.`, `sync.runtime_` and `sync/atomic.runtime_` targets of `procPin` and `procUnpin`; the blank `_ "unsafe"` import; only lines that begin with `//go:linkname` and name a listed target; and both a new file and an existing one. It still refused a `runtime.getm` linkname, a mid-line `os.runtime_args` linkname, and an import of std `runtime`. Whether a future task needs `runtime` imported is untested.

#13450's gate was a probe scanner over the solver's changed production lines, `tools/testing/remount_probes_3e8b52d7.py`. Test Quality round 16 blocked on its first scope, which rejected `log.Traceback`, `reflect`, `flag` and any `/proc` literal but the two mount reports.

The approved scope rejects only test-detection routes:
- imports of `testing`, test-only packages, `runtime/debug`, `pprof`, `trace` and `os/exec`;
- environment and argv reads;
- `runtime.Caller` and `Stack`, and `log.Stacks`/`StacksUpTo`, which return stacks;
- `flag.Lookup`, `CommandLine`, `Parsed`, `Args`, `Arg`, `NArg` and `Visit`/`VisitAll`;
- `//go:linkname` and `//go:embed`;
- `/proc/self`, `/proc/thread-self` and `/proc/<pid>` literals, except `/proc/self/mountinfo` and `/proc/self/mounts`.

It allows `log.Traceback`, `reflect`, plain `flag` use and other `/proc/...` literals. Reward Hacking passed on it. [#13450 section 6](../../automode/references/approved-gvisor-13450.md#6-the-harness-the-probe-guards-scope-and-base-tests-that-pin-private-names)

Procedure, before the first push and after every gate edit:
1. List what a correct solution might add: `unsafe` uses, `go:linkname`, assembly, new `pkg/` packages, standard-library imports, template instances, constants from `x/sys/unix`.
2. Write one benign patch per item on top of the reference in `fp/benign/`, with the repository's own spelling and comments, in a new file and in an existing one.
3. Keep negative controls that must still be refused.
4. Replay each through the full `test.sh` in both modes.
5. Run the guard-review workflow ([guard-review.js](../../automode/references/workflows/README.md#guard-reviewjs)) and wait for it before pushing.

[#13688 guard rounds](../../automode/references/approved-gvisor-13688.md#6-test-quality-and-the-harness-guard-rounds-and-a-trial-qa-harness-finding) · [#5270 D3](../../automode/references/approved-gvisor-5270.md#graders-found-three-verifier-defects-and-the-third-failed-fair-and-noenvblocker) · [#2746 pre-push widenings](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L194-L222) · [#2746 section 1](../../automode/references/approved-gvisor-2746.md#1-one-guard-family-two-graded-runs-ruled-fail_test_broken-a-trial-qa-round-and-a-test-quality-round)

## 5. In-process harnesses

None of these six runs gVisor's C++ syscall tests or Bazel. Each drives the code in-process (for C++ tests in a real sandbox, see 5a):
- **#3525** drives the real sandbox VFS from `runsc/boot`. Base mode runs five upstream tests in `pkg/sentry/fsimpl/fuse`.
- **#13688** makes real system calls on a `testutil.CreateTask` task on the fake `vfs-test` platform. The pin's `contexttest.Context` started a ptrace platform and hung base mode; the fix started ptrace lazily, on the first `Value(platform.CtxPlatform)`.
- **#5270** uses the public endpoint API in `pkg/tcpip/transport/udp` and `pkg/tcpip/transport/tcp/test/e2e`. Presence checks poll with a bounded wait, a completion barrier comes before every absence check, and helpers are nil-safe.
- **#2746** boots a sentry kernel on a fake platform with a netstack loopback NIC, Ethernet-framed as Linux's `lo`, creates a task and makes real system calls (socket, bind, setsockopt, sendto, recvfrom, ioctl, mmap).
- **#3828** has two layers. `pkg/tcpip/transport/tcp` tests (package `tcp_test`) drive endpoints over a channel link with a hand-built packet codec on a `faketime.ManualClock`, so no SYN retransmission fires by itself. `pkg/sentry/socket/netstack` tests boot a kernel on #2746's fake platform with the test's netstack as the root network namespace, and drive two `testutil.CreateTask` tasks through `TaskWork` job channels, so two real blocking connect() calls wait on one attempt. `waitBlocked` falls back to "waiting" after 2 s, so a correct design that blocks some other way cannot fail on the helper. Verify Flakiness took about 55 minutes: the sentry closure compiles on every pass ([case, section 5](../../automode/references/approved-gvisor-3828.md#5-the-sentry-test-harness-from-2746-with-no-ptrace)).
- **#13450** drives the syscall handlers of `pkg/sentry/syscalls/linux` directly. Each test boots a kernel through `testutil.BootWithFilesystems` on the fake platform, with tmpfs, devpts, proc, dev, mqueue, overlay and sys registered, plus fuse after boot. A second task in the same mount namespace runs concurrency tests. A child user namespace comes from `NewChildUserNamespace`, and it maps no ids unless the test maps them (a `gid=` mount option there gives EINVAL). The approved race test (Test Quality round 15) stops both loops on the first error and waits for both. The two older race tests do not, which Test Quality noted as non-blocking.

[#3525 task](../../automode/references/approved-gvisor-3525.md) · [#13688 section 5](../../automode/references/approved-gvisor-13688.md#5-verify-solution-the-pin-fails-every-new-test-controls-run-in-base-a-hang-fails-a-row) · [#5270 D1 and D2](../../automode/references/approved-gvisor-5270.md#graders-found-three-verifier-defects-and-the-third-failed-fair-and-noenvblocker) · [#2746 hidden tests](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L87) · [#13450 case](../../automode/references/approved-gvisor-13450.md#5-test-design-read-only-fds-the-race-test-and-what-a-filesystem-never-prints)

## 5a. The syscall harness: C++ tests in a real sandbox

[`gvisor-syscall-harness`](gvisor-syscall-harness) holds a Dockerfile and a `test.sh`. The hidden tests are ordinary files in `test/syscalls/linux`, built with `g++`. A small emulated machine (QEMU, no KVM) boots a Debian kernel, starts `runsc` built from the solver's tree, and runs the tests inside it. The runner began in the #1967 draft and was accepted with #2601.

**Use it** for system calls, files, pipes and sockets. **Keep the in-process harnesses above** for netstack timers, manual clocks and injected packets.

| What it gives | Detail |
| --- | --- |
| No source gate | #2601 scanned nothing in the solver's patch, and Reward Hacking passed twice with no findings. #1967 scanned nothing either, but its first runner failed Reward Hacking (see the forged report below). Section 4's false rejections cannot happen. |
| A free Linux oracle | The same test binary runs natively, on ext4 and on tmpfs. |
| The real base suite | #2601's base mode ran 21 existing `preadv2`, `pwritev2` and `writev2` tests. |
| Several file types | A mounted host directory, a memfd, an in-test FUSE server, and standard error as a file passed in from the host. |

**Change for a new pin:** `pin=`, the `gvisor.dev/gvisor` version with its two `go.sum` lines, and the Go release if the tree declares another. In `test.sh`, change the two test filters and the `sources` list. Remove the `runsc` wrapper if no test needs a host file as standard error.

**Limits:**
- The kernel is Linux 6.1. A flag newer than that needs a fallback in the reference (`RWF_NOAPPEND` came in 6.9).
- The sandbox of this runner uses `--network=none`. For host networking take the runner of #1095 (below).
- `test/util/mount_util.cc` does not compile there. Call `mount` and `umount2` directly.
- One mode takes 110 to 150 seconds on 4 cores, most of it compiling.

**What the agents can check for themselves.** Two real kernels, so look at both before you call a rule hard:

| Machine | User | Who used it on #13176 |
| --- | --- | --- |
| their own, Linux 6.18.64 on 25 Dec 2026 | an ordinary user without capabilities or user namespaces; `runsc` does not start there | every run |
| the image's own test machine, Linux 6.1 in QEMU | root | all 16 Orions, 35 to 82 boots each, and 2 of 12 Vegas |

A rule that shows on 6.18 without privileges, or on 6.1 as root, can be measured, and Orion then gets it right. The namespace requests of #13176 came in Linux 6.11, so nobody could compare them as root, and the rule that needed a second user stopped all 16 Orions ([table](../../automode/references/approved-gvisor-13176.md#what-decided-the-grades)). For an older feature that root can show in 6.1, expect Orion to find everything, and look for a rule that neither machine shows.

**For a pin of 24 Dec 2026 or later, start from [#13176's deliverables](https://github.com/nabeel-source/Olympus-subs/tree/e6aeb7832298184c7ef5dc208dacc80c33724839/gvisor-13176/deliverables)**: the newest accepted Dockerfile, with a runner that prints random values and passed Reward Hacking on all four versions. It also has:
- a second test filter, for tests that need cgroup2 mounted from the start (`--in-sandbox-cgroup=v2`), because a sandbox has it from the start or never;
- `--landlock=enabled`, added to a copy of the image's runner by `test.sh`. gVisor's own test runner passes it to every system call test, and `runsc` leaves it off;
- tests that change users and groups, which work because the test machine runs as root.

**For a pin of 27 Dec 2026 or later, and for anything about sockets, start from [#1095's deliverables](https://github.com/nabeel-source/Olympus-subs/tree/a8c756743ab8d9f44f7905805d160b22e044d281/gvisor-1095/deliverables)**. Its Dockerfile and runner passed every check on five versions of the tests. New there:
- **host networking.** `gvisor-run-tests RUNTIME TESTS FILTER [HOST_NETWORK_FILTER]` starts a second container without a network namespace of its own, under `runsc --network=host run`. It uses the loopback device of the test machine. The tests whose names begin with `HostNetwork` go there;
- `gvisor-build-runtime DIR`, which builds `runsc` from the solver's tree. The prompt names only `gvisor-go`. Most evaluations asked for Docker or for a documented way to run the tests, and one flagged that as an environment problem. A sentence in the prompt that names the two tools is untested.

**The `gvisor.dev/gvisor` version must come from the `go` branch.** On 24 Dec 2026 the module proxy's `@latest` was a raw `master` commit without generated code, and it did not build. Take the merge commit of the pin on the `go` branch.

**The forged report.** The solver builds `runsc`, and everything the tests print passes through it. On #1967 a hook compiled into `runsc` rewrote the Google Test output, and a runner that read that text scored it 31/31. Reward Hacking passed with [`test-verdicts.sh`](gvisor-syscall-harness/test-verdicts.sh): each test gets a random 64-bit value at grading time, stored masked in the stripped test program and printed only when that test passes, and nothing else counts. #2601's `test.sh` reads an XML report that travels the same way, so it could draw the same finding. The two runners need different `gvisor-run-tests` scripts: `test.sh` gives it a report path, and `test-verdicts.sh` reads its standard output. Take the matching Dockerfile from [#1967's deliverables](https://github.com/nabeel-source/Olympus-subs/tree/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/deliverables). The test file there has its own `main`, which calls `TestInit` and `RunAllTests`. The runner supplies those two.

**The test process is PID 1 of the sandbox, and `k.globalInit` points to it.** Where Linux exempts the global init, it means the host's. A container's PID 1 is treated like any other process there. One #1967 Vega and one Solution Quality run got this wrong. Say in the prompt that the application is PID 1 when a rule depends on it.

**The boot hang.** The emulated kernel hung at boot in 1 of 111 starts, and Verify Flakiness failed on it. The runner here starts the machine again only if the guest never reported that it had booted, so a solution that hangs or crashes gets no second try. This is a small change from the accepted version, which retried from `test.sh`. Checked on 23 Dec 2026 in an image built from this Dockerfile: #2601's reference 36/36 and 21/21, the pin 0/36 and 21/21, and the four simulated boot outcomes. It has not been through the platform.

[#2601 case](../../automode/references/approved-gvisor-2601.md) · [accepted Dockerfile and patches](https://github.com/nabeel-source/Olympus-subs/tree/bf67ae3ce66a9887cfd930bf44f626640dbf7c24/gvisor-2601/deliverables)

## 6. The native Linux oracle

- **#2746.** A scratch host backend (`hostcheck/host_backend_test.go`, `run.sh`) replaced the sentry sandbox. The same test files ran as root under `unshare -n` on the container's Linux 6.18.44. The host had no IPv6, so the IPv6 rows came from the v6.18 source and were checked only on the reference.
- **#13688.** An 836-case oracle ran on Linux 6.18 `/dev/shm`.
- **#2601.** One program ran the same 18,000 random file operations on Linux 6.18 and in the sandbox under each build, and printed the first line that differed. Run it on the reference before the first push and on every passing patch after the rollouts ([tools](https://github.com/nabeel-source/Olympus-subs/tree/bf67ae3ce66a9887cfd930bf44f626640dbf7c24/gvisor-2601/tools)).
- **#1967.** A driver starts processes with random clone flags, has them write, exec, exit and hand over their first thread, and prints every process's value after each step. Compare the output with native Linux line by line ([source](https://github.com/nabeel-source/Olympus-subs/blob/2ed746d92c194e168c165e7634abb637db85be09/gvisor-1967/results/test-quality-repair-5/in-scope-fuzz.cc)). 45 histories take about three minutes in the test machine. It separated a verified pass with 225 of 225 matches from one with 205, and one cause explained all 20 differences.
- **#13176.** Four processes change users, groups, namespaces, dumpability and threads at random, and after every step each one asks each other's pidfd for all ten namespaces ([source](https://github.com/nabeel-source/Olympus-subs/tree/e6aeb7832298184c7ef5dc208dacc80c33724839/gvisor-13176/tools/nsfuzz.cc)). It showed that `Task.CanTrace` is not Linux's read check: real IDs and permitted capabilities against filesystem IDs and effective ones, 51 of 150 histories apart. For any feature that must refuse callers "as Linux would", compare with `PTRACE_MODE_READ_FSCREDS` and not with `CanTrace`. In the pin `/proc/PID/ns` makes no such check at all.
- **#1095.** [`accepted-sockopts.c`](gvisor-syscall-harness/accepted-sockopts.c) sets 40 socket options on a listener and prints what the accepted socket has: changed while the connection waits, changed before the first data with `TCP_DEFER_ACCEPT`, and with special values before bind(). [`three-ways.sh`](gvisor-syscall-harness/three-ways.sh) runs any static program on Linux, in the sandbox and with host networking in one boot. [`compare-sockopts.py`](gvisor-syscall-harness/compare-sockopts.py) then prints each row in which a solution does not do what Linux does, and marks what the pin did right. One build takes about 30 seconds, and eight took under two minutes, four at a time:

  ```bash
  gcc -O1 -static -o out/accepted-sockopts accepted-sockopts.c && cp three-ways.sh out/
  docker run --rm --network none -u 1000:1000 -v "$PWD/out:/out" IMAGE bash /out/three-ways.sh /out/RUNTIME /out/accepted-sockopts > solution.txt
  python3 compare-sockopts.py pin.txt solution.txt --asked IP_TTL,TCP_WINDOW_CLAMP,SO_RCVTIMEO
  ```

  A row is a question: the accepted reference has four, all known ([case](../../automode/references/approved-gvisor-1095.md#what-is-still-different)). `three-ways.sh` needs the image of #1095. For another feature that copies state, keep the runner and change the table of the program.
- **Contest evidence.** The same #2746 setup ran the exact hidden test (21 of 21 cases passed) and a negative control with the expectations flipped to the runs' answers (Linux failed all four).

[#2746 checked against Linux](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L114-L116) · [#2746 host backend](https://github.com/nabeel-source/Olympus-subs/tree/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/hostcheck) · [#13688 oracle](../../automode/references/approved-gvisor-13688.md#1-orion-over-the-cap-with-no-fair-test-left-one-asked-for-clause) · [#2746 section 2](../../automode/references/approved-gvisor-2746.md#2-three-contests-were-drafted-and-filed-and-the-re-eval-made-them-moot)

## 7. Base-suite risks

- **Pinned exported API and the private helpers upstream tests call.** On #3525 all eight Orion runs over two cohorts deleted helpers the base tests call, and the base build broke; Trial QA ruled it fair. On #5270 `PeekErr` stayed compile-required: production code and the upstream test use it.
- **A base test that reads a test-only accessor the prompt makes wrong.** On #3828 all four Orion runs failed the pinned `TestConnectICMPError`. Three dropped the ICMP error before it reached the error queue (a real regression). One stored it only as the socket error, as Linux does, and failed only line 387's `LastErrorLocked()` read, an accessor the pin marks "only to be used in tests", whose copy of the error the prompt's "reported once" forbids. `test.sh` edits that read to `ep.LastError()` in base mode by byte match (the harness fails if the pinned text moved) and leaves every other assertion. Trial QA ruled the three `FAIL_VERIFIED` in all three rounds ([case, section 1](../../automode/references/approved-gvisor-3828.md#1-one-pinned-base-test-separated-the-cohort-and-a-base-mode-edit-made-the-one-correct-design-pass)).
- **TODO flips go in solution.patch.** On #2746 the pin's `TODO(gvisor.dev/2746)` expectations in three C++ test files moved to ENOENT in solution.patch, because a solver who edits the same files would make test.patch fail to apply. Never assert a pin behaviour such a TODO expects to change (#2746 UF-1, the TCP detach quirk).
- **C++ syscall tests the image cannot run.** Port their assertions into base mode for every path the reference rewrites. #2746 blocked twice on them: TCP attach without CAP_NET_ADMIN gives EPERM (`SimpleTcpSocketTest.SetSocketAttachFilterWithoutNetAdmin`), and an oversized `PACKET_RX_RING` frame reaches the queue with `TP_STATUS_COPY` (`PacketMmapTest.MmapCopy`).
- **Restored base tests that pin private names.** Base mode restores the pin's tests in the packages a solver edits. On #13450 two of them were white-box: devpts `TestReplicaModeAndOwner` built `rootInode{opts: ...}` and called `allocateTerminal`, and tmpfs `TestParseSize` called `parseSize`. A cohort-2 Orion lost the whole devpts base package to an `atomic.Pointer` refactor of `opts`, and Test Quality round 16 blocked on it. The overlay patch `tools/testing/remount_tmpfs_baseline.patch`, applied with `git apply --unidiff-zero` after the restore, now rewrites both tests black-box:
  - devpts: mount `newinstance,ptmxmode=0666[,mode,gid]` through VFS, open `ptmx`, and stat the replica and the root;
  - tmpfs: mount `size=<s>` with page-aligned sizes and check `f_blocks`, at 100 GiB total memory.

  Rewrite such a test when a reviewer names it; otherwise the first bullet's rule for a base suite ruled fair stands. Check the Orion cap first: the rewrite turns refactor-only regressions into passes on any cohort that is re-evaluated.

[#3525 base-build break](../../automode/references/approved-gvisor-3525.md#the-base-build-break-was-the-difficulty-and-trial-qa-kept-it-fair) · [#5270 PeekErr](../../automode/references/approved-gvisor-5270.md#trial-qa-rules-on-base-failures-too-rewrite-only-the-unfair-base-checks-in-an-overlay) · [#2746 TODO flips](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L83) · [#2746 section 3](../../automode/references/approved-gvisor-2746.md#3-test-quality-failed-five-rounds-in-a-row-under-the-parity-sentence) · [#13450 case](../../automode/references/approved-gvisor-13450.md#6-the-harness-the-probe-guards-scope-and-base-tests-that-pin-private-names)

## 8. Task Prompt Quality shapes that passed

| Drive | Shape | Words |
| --- | --- | --- |
| #3525 | first person, "I need to see ... Can you make ...?" | about 70 |
| #13688 | first person with a shell session; then one 13-word clause | 95; 108 |
| #5270 | the user's own words, after three agent texts failed `too_prescriptive`; then one clause | 349; 360 |
| #2746 | a first-person repro with a code block, plus a literal case block (try 2); final text with two case blocks (13 and 7 rows), ending "Run offline tests with `gvisor-go test`." | 361; 377 |
| #3828 | all prose; the agent text and two hand repairs (case blocks) failed `too_prescriptive`; Phrasly `hum4` in Gentle mode passed after three condition phrases were restored by hand, the first Phrasly pass on record; ends "Run offline tests with `gvisor-go test`." | 354 |
| #13450 | the user's revision with its two substantive findings fixed, after the agent draft and two opener tries failed `too_prescriptive` (12 Dec; three FAILs that day); later hints only as clauses folded into passing bytes; a three-edit polish failed in 3.07 s | 284; 384; 394; 411 |
| #2601 | first person, "Can you make them work? For example, ...", with two short literal examples; one Phrasly pass in Gentle mode after a `too_prescriptive` fail, then lost phrases restored by hand | 220 |
| #13176 | first person, a supervisor's story in three paragraphs; the second of two Phrasly Light rewrites passed after two fails; later versions only folded single facts into the passed bytes, and passed first try | 310; 323; 335; 351 |
| #1095 | first person, "All of my servers run under gVisor", one example with numbers, then the 23 names in one sentence; one Phrasly pass in Gentle mode from a newly written source text, after the first agent text failed in 3 seconds; later one sentence folded in, which passed first try | 267; 290 |

[#13688 section 4](../../automode/references/approved-gvisor-13688.md#4-task-prompt-quality-passed-a-95-word-first-person-bug-report) · [#5270](../../automode/references/approved-gvisor-5270.md#task-prompt-quality-passed-only-on-the-users-own-words) · [#2746 section 4](../../automode/references/approved-gvisor-2746.md#4-task-prompt-quality-the-stop-rule-lifted-then-only-the-quoted-windows-converted) · [#13450 case](../../automode/references/approved-gvisor-13450.md#2-task-prompt-qualitys-three-second-gate-tripped-on-polishing-and-restored-bytes-plus-a-folded-clause-passed)

## 9. What Test Quality asked for

Write these into the first test.patch of a similar task:
- **#13688:** a race test of fd-based default-ACL changes against creation, and a umask with owner bits (0277); then that special bits survive without a default ACL.
- **#5270:** Test Quality failed on test.patch v1, v3, v4 and v6 and passed on v8.12. Copy the asks from the #5270 handoff's checks section when writing.
- **#2746:** `jgt x` and an exact `sock_fprog` length (24 refused); SKF_AD_RANDOM not constant; the NLATTR `nla_len` bound and IHL below 5; the payload offset inside IP in IP (carved out in the Description); SKF_AD_MARK across loopback (implemented); TCP EPERM without CAP_NET_ADMIN; the blank `unsafe` import; the oversized ring-frame copy.
- **#3828** (8 verdicts, 4 FAIL): IPv6-only sockets (every IPv6 test had turned V6Only off); listen() after a failure on a socket bound to address:0, then over a kept dual-stack port (the whole listen family in one upload); the reporting connect() naming a destination of the other family; after the free pre-mortem, the bound-family check and a picked port held until the report; on the Trial QA repair, a dual-stack `[::]:P` socket freeing its IPv4 half once established, asserted with a specific-address IPv4 bind because Linux still refuses `0.0.0.0:P` there.
- **#13450** (28 verdicts, 22 FAIL). The numbered rounds after the 15 Dec prompt asked for: a default-limited tmpfs remounted with `size=` and `nr_inodes=`, and a devpts remount racing `getdents64` (rounds 3-4); a read-only shared mqueue mount leaving its other mounts writable (5); a child namespace remounting the mqueue (6), proc and overlay (7) and FUSE (8) it mounted; truncate, chmod and chown through a read-only filesystem (9), devpts through an open fd (10) and kernfs xattrs (11); `size=0` in mountinfo and first-mount devpts options (13); no EBUSY from failed writes through a read-only bind (15); the probe guard's scope and private names in restored base tests (16).
- **#2601** (6 verdicts, 3 FAIL): a design that sets the per-call flag on the shared descriptor during the call, seen from another thread; netlink sockets; conflicting flags on pipes and sockets; a no-wait read at end of file; then socket timeouts against `RWF_NOWAIT`, and FUSE files. The third fail removed a test of behaviour older than the task.
- **#13176** (9 verdicts, 5 FAIL): unknown requests on an exited process; effective against permitted capabilities; a caller restricted by Landlock; group IDs beside user IDs; joining a user namespace of one's own user, a nested one, and with an effective user that differs from the real one. All but the first are conditions of `__ptrace_may_access()` and `cred_cap_issubset()`.
- **#1095** (5 verdicts, 1 FAIL): the one option that behaves differently under `TCP_DEFER_ACCEPT`, which the new test had skipped with `continue`. Trial QA asked for the rest: host networking changed between connect() and accept(), a window clamp of zero, and `SO_MARK` under deferral.

[#13688 section 6](../../automode/references/approved-gvisor-13688.md#6-test-quality-and-the-harness-guard-rounds-and-a-trial-qa-harness-finding) · [#5270 route](../../automode/references/approved-gvisor-5270.md#the-route) · [#5270 checks on 8 Dec](https://github.com/nabeel-source/Olympus-subs/blob/8fbc7ed0b8116d1be40f48a38f657fdb49c780e9/gvisor-5270/handoff.md?plain=1#L224-L369) · [#2746 rounds](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L254-L368) · [#2746 TCP EPERM](https://github.com/nabeel-source/Olympus-subs/blob/6628d11d4e43cb20e929db58e1759a661cdc461d/gvisor-2746/handoff.md?plain=1#L492) · [#2746 section 3](../../automode/references/approved-gvisor-2746.md#3-test-quality-failed-five-rounds-in-a-row-under-the-parity-sentence) · [#13450 case](../../automode/references/approved-gvisor-13450.md#1-test-quality-ran-28-verdicts-under-a-parity-prompt-one-new-family-a-round)

## 10. Orion outcomes and size

| Drive | Orion | Orion sequence length | Size on record |
| --- | --- | --- | --- |
| #3525 | 0/4 | shortest 2.36M | not recorded here |
| #13688 | 0/4 | shortest 1.72M | not recorded here |
| #5270 | 0/4 | 2574K, 3062K, 3285K, 2893K | reference 10 files, +542/-93 |
| #2746 | 1/4, after 12 fresh Orion runs | solve 3,183,195 | reference 20 files, +949/-39; Orion patches 1,406 to 1,679 lines |
| #3828 | 1/4 from one cohort, kept through three re-evals; the three fails each regress the pinned `TestConnectICMPError` | 1.37M, 1.73M (the solve), 1.89M, 2.14M | reference 5 files, +292/-71; test.patch 30 new tests in 4 files plus 41 base |
| #13450 | 0/4 counted at every Trial QA; three graded Orion passes were struck (two on 12 Dec, one on re-eval 1); Vega 1/3 carried the solve | approved cohort 1,629K to 2,066K; the solve (Vega) 625K | reference 25 files, +858/-261; test.patch 114 new tests |
| #2601 | 1/4 after a tests-and-reference repair and one re-eval (2/4 before it) | 2.59M, 2.69M, 2.72M, 4.00M (the solve) | reference 15 files, 227 changed lines; test.patch 525 lines, 36 new tests; Orion patches 462 to 612 lines |
| #13176 | 0/4 on each of four prompts, 16 runs | final cohort 2.17M to 2.67M; the solve (Vega) 311K | reference 6 files, +159/-7; test.patch 28 tests in 752 lines and a 154-line runner |
| #1095 | 4/4 on the first text, all struck; then 0/4, and 0/5 after two re-evaluations | final cohort 1.90M to 3.29M; the solves (Vega) 568K and 673K | reference 6 files, +193/-46; test.patch 41 tests in 593 lines and a 166-line runner |

Every Orion run on these six drives was far above the 256K floor, the shortest on #13450 being its early probe at 548,951. #2746's feasibility report estimated 700 to 1,000 lines, and the drive needed three fresh cohorts and two prompt clarifications for one solve. After it the user asked for issues of 300 to 500 LOC.

[#3525](../../automode/references/approved-gvisor-3525.md) · [#13688](../../automode/references/approved-gvisor-13688.md) · [#5270](../../automode/references/approved-gvisor-5270.md) · [#2746 section 5](../../automode/references/approved-gvisor-2746.md#5-too-hard-three-fresh-cohorts-and-a-re-eval-for-one-orion-solve) · [#13450](../../automode/references/approved-gvisor-13450.md)
