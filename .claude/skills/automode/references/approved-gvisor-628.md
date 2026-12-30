# gVisor #628 — per-namespace ICMP statistics

Shipd accepted version 1 on 22 December 2026. The second Reval graded the four archived Orions. Orion #3 was the only solve, with a 1.41M sequence length. Trial QA verified all four outcomes and reported zero blocking findings and one non-blocking finding. [Accepted submission](https://shipd.ai/quests/olympus/challenges/kh7d9sv8ntw85v1g4hvpxwdeex8m3ghx)

## What made the issue worth sourcing

The symptom was two empty `IcmpMsg:` rows after a loopback ping. Formatting the rows alone would leave the counts wrong. The receive and send paths, including socket writes and stack-generated replies, produce the events. Each network namespace owns the counters its task reads through `/proc/net/snmp`. Existing sandbox-wide metrics also observe traffic, including traffic from other namespaces. Following one ping from its producers to both readers made the scope concrete enough for an issue handoff. [Upstream issue](https://github.com/gvisor/gvisor/issues/628) · [Pinned proc reader](https://github.com/gvisor/gvisor/blob/9c37afb1a0f61a12c8a564d293f3265701c47344/pkg/sentry/fsimpl/proc/task_net.go) · [Pinned statistics exporter](https://github.com/gvisor/gvisor/blob/9c37afb1a0f61a12c8a564d293f3265701c47344/pkg/sentry/socket/netstack/stack.go)

One compatibility test kept an IPv4 option fixed and varied whether the ICMP reply was valid, short or had a bad checksum. At the pin, the exported option counter moved only for the valid reply. Three archived Orions also moved it on rejected replies. Reading the public metric gave the test an expected result independent of which implementation passed.

## What the namespace test needed to distinguish

A task created in a fresh namespace saw zero counters even with the faulty reference. Its proc entry had first been looked up in that namespace. The same task crossing the boundary exposed the bug. The final graded test used this sequence:

1. Ping loopback twice and read `/proc/self/status` to ensure the task already has a proc entry.
2. Switch that task to a fresh network namespace and bring up loopback. Reopen both `/proc/net/snmp` and `/proc/self/net/snmp`. All ICMP counters should be zero and the `IcmpMsg` section should be absent.
3. Ping once in the new namespace. Both paths should show two messages received and two sent, one request and one reply in each direction. The two earlier pings must contribute nothing.

The reference now takes a reference to the target task’s current namespace when the SNMP file opens and releases it on close. Opens share the inode’s locks. A local check verified lock contention. The final Trial QA note identified the lack of a graded lock-contention test as non-blocking.

## Repair and Reval

The preceding Trial QA had already verified all four solver grades. Its blocker concerned the reference. Fixing the reference and checking the transition privately established correctness, but Test Quality still found the graded suite could accept the old behavior. Extending the existing fresh-namespace test closed that gap without increasing the test count. For a similar repair, run the actual proposed graded test against both reference versions before publishing. If it exposes a coverage gap, the test and reference fixes can go in the same upload.

| Implementation | Final local task tests passed | Official second Reval |
| --- | ---: | --- |
| Repaired reference | 52/52 twice | — |
| Previous reference | 51/52 (missed the same-task transition) | — |
| Unmodified pin | 0/52 | — |
| Orion #1, #2 and #4 | 51/52 each | Three verified failures |
| Orion #3 | 52/52 twice | Verified pass |
| Two archived Vegas | 50/52 each | Outside the offered cohort |

The reference and pin each passed all ten baseline tests. The four offered patches came from the December 15 cohort, whose original prompt, repository pin and image matched the final task. When reviewing an older cohort, compare the archived inputs and the actual offer before spending tokens on another run. Across the six archived solver patches the local rate was 1/6. The official denominator was four. On revision `1797951670167`, `olympus.sh reeval <draft> --json` listed the four original Orion run IDs and quoted 19 tokens. Match those IDs to the local patches before quoting a rate. Read `olympus.sh gate <draft>` separately for launch readiness. The offer was already visible while checks were stale.

Only Verify Solution needed to clear again to unlock the corrected Test Quality check. Solution Quality’s pass carried over. Once Test Quality passed, the remaining stale checks were refreshed. Shipd reported 5/5 prechecks, 7/7 quality checks and a fresh Scope Gate pass before launch. The SHA-256 prefixes of the accepted patches were `c0870eafa65a` for the tests and `f04cc96e7a04` for the reference. [Official grades and Trial QA](https://shipd.ai/quests/olympus/challenges/kh7d9sv8ntw85v1g4hvpxwdeex8m3ghx)
