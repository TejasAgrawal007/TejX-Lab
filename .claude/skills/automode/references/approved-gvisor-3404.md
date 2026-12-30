# gVisor #3404 · FUSE READDIRPLUS

Shipd accepted this submission as final on 12 December 2026 UTC. Re-evaluation of four saved Orion solutions produced one verified pass and three verified failures, exactly as the local replay predicted. The passing run used 1,681,566 tokens. Final Trial QA reviewed all four and reported zero blocking and zero non-blocking findings. [Upstream issue](https://github.com/google/gvisor/issues/3404)

## The issue and the two test gaps

The client already supported plain directory reads. The issue added an opt-in directory reply that also carries each child's attributes. On a negotiated mount, listing a directory and then statting its children can use those attributes while their lifetimes are valid. A daemon that declines the feature keeps the existing plain-read and lookup behavior. A scripted daemon exposed both the stat result and the actual requests. The reference changed eight production files, adding 241 lines and removing 56. The source estimate helped scope this issue. The rate and sequence length came from the runs.

All four saved solutions passed the original 33 feature tests. Initial Trial QA found one false pass, Orion #2. It discarded still-valid entries once its cache reached 1,000 children. For the repair, the daemon served **1,536 children over multiple complete replies** under a fixed clock. The caller accepted every entry. The test counted daemon requests starting *after* enumeration. During subsequent stats, #2 made 536 LOOKUPs. The pin made 1,536 and the reference made zero. This measures the advertised benefit at the point the caller uses it.

A separate check exercised a daemon that declined READDIRPLUS. Each of three children kept a valid name and received a positive attribute lifetime. After the daemon changed their sizes, the test statted a different child one nanosecond before, exactly at, and one nanosecond after its attribute deadline. At equality, the pin and reference still returned the cached size of 141 without a GETATTR. Orions #2, #3 and #4 sent GETATTR and returned 1,141. The behavior before and after equality agreed. Preserving that exact boundary mattered here because the prompt explicitly kept the ordinary path compatible with the pin.

## What re-evaluation confirmed

| Saved Orion | First Trial QA | Local repaired feature suite | Final Trial QA |
| --- | --- | ---: | --- |
| #1 | Verified pass | 34/34 | Verified pass |
| #2 | False pass | 32/34 | Verified fail |
| #3 | Verified pass | 33/34 | Verified fail |
| #4 | Verified pass | 33/34 | Verified fail |

All four passed all 21 baseline tests. The pin failed all 34 feature tests. The reference and an independent implementation passed all 34. The reference repeated that result five times. The large-directory defect explains #2's original ruling. The separately reproduced ordinary-read regression explains why #3 and #4 also changed grade.

The author published one tests-only repair. The prompt, Dockerfile, upstream pin and reference stayed byte-identical. The CLI reported `no_runs` while the board listed four stale graded runs. The four original patches subsequently appeared as re-evaluation round 1. Check the signed-in **Re-eval N** preview before starting a fresh batch in this situation. The accepted v1 record has the same specification hash as the repaired v0, `8afaf2110af218a567e0605a4ca2a0e3d709e03b5b04f41d32d3e837d906b824`.

For the next case, identify the clause and the observable failure for each proposed grade change. Test conforming implementations and replay every saved patch on the same bytes before spending on re-evaluation. A desired pass rate supplies no evidence of a defect.
