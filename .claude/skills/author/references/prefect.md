# Prefect recipe: the harness, the judge without expected values, and the rows to write

Read this before building or repairing a Prefect challenge. Sections 2 to 4 also hold for any server that hands something out and takes it back: slots, leases, locks, sessions, quotas. The history is in the [#18715 case](../../automode/references/approved-prefect-18715.md).

| Problem | Subject | Pools |
| --- | --- | --- |
| [#18715](../../automode/references/approved-prefect-18715.md) | deployments that share a global concurrency limit | Orion 0/5, Vega 1/4 |

## 1. The harness

[prefect-server-harness](prefect-server-harness) holds:

| File | Use |
| --- | --- |
| `Dockerfile` | built and accepted at `07bc6a2475fa`, Python 3.12, offline, any user ID |
| `test.sh` | the accepted runner: `base` and `new`, the pin's own `tests/` in a separate tree, a JUnit report, and a record that catches forged results. Change `revision`, `feature`, the two `minimum` values and the `base` list |
| `slot_project.py` | the class `Project` with its fixtures: deploy through the command line, the runner or the API, start a run in any state, end it, expire its lease, restart the server, delete anything singly or in bulk. Copy what you need into the test file |
| `slot_grid.py` | 2,621 cases: every way a run holds, loses or never takes a slot, against every change, a restart and every ending |
| `grade.sh` | the hidden tests or the grid on any number of solutions, in the image, without a network |

```bash
H=~/.olympus/skills/author/references/prefect-server-harness
export IMAGE=prefect:local
TESTS=deliverables/test.patch $H/grade.sh pin= reference=deliverables/solution.patch vega3=run/solution-patch.patch
GRID=1 PART=32 N=2 $H/grade.sh reference=deliverables/solution.patch      # a fixed 1/32: about 60 cases in 90 seconds
GRID=1 K="never" N=1 $H/grade.sh vega3=run/solution-patch.patch           # one state only
```

It gave the platform's own results on the accepted files: the final Orions fail exactly the eight own-limit cases, and the grid names the known faults of two Vegas. Run several small parts side by side, each with one or two workers. A worker needs about 1 GB, and one was killed when too many ran. A full grid takes about half an hour, so run it once for the reference and once for a second design.

**Why Reward Hacking found no hole in eight runs.** `test.sh` takes `tests/` from the pinned commit into its own folder, a small plugin records what really ran, and the report must match that record. Skipping test bodies from a `conftest.py`, a forged report, a forged exception and a shadow `pytest.py` all stay red.

## 2. The judge is the count

There is no program to compare with, and none is needed. Whatever happens in between, the limit has as many slots in use afterwards as before the run, and no other limit has changed. That judges any random combination, so write the generator before the first upload and run it on the reference and on a second design. Then read the list below for what the generator has to contain.

- **Holding:** pending (three names), running, paused, resumed, paused again, waiting to retry in the same process, retried, paused in the retry, cancelling (from running, paused and waiting), **straight to Running without Pending**.
- **Without a slot:** finished, suspended, rescheduled, lease expired (in each state above), never taken because no limit applied or because the limit was full.
- **Meanwhile:** nothing, own limit, shared limit, another shared limit, none, the deployment deleted (single, bulk).
- **A restart** of the server, which loses every lease in memory.
- **Ending:** completed, failed, crashed, cancelled (also with `force=True`, as the engine does it), suspended, rescheduled, lease expired, the run deleted (single, bulk), its flow deleted (single, bulk).

"Nothing" is the row that is easiest to forget. Trial QA struck a pass on a lease that expired while the deployment stayed where it was.

## 3. Rows to write before the first upload

| Row | Who misses it |
| --- | --- |
| a deployment names its **own** limit by ID | five of five final Orions refuse it, one Vega deletes the limit |
| a run waiting to retry is cancelled, deleted or rescheduled | three of four final Vegas, with the rule in the prompt |
| a lost lease, against an expired one | every Orion until the prompt named the restart |
| a run that starts while no limit applies and never was Pending | every Vega. Test it or rule it out |
| deleting a flow, which also deletes runs, deployments and their own limits | the reference, until the last Trial QA but one |
| a limit that is disabled while a run holds a slot on it | the reference: deleting the run answered 500 |
| an own limit that is no longer attached, because an older server left it | most early Orions, who look only at the attached limit |
| existing positional calls to `create_deployment`, sync and async, with every argument up to the last | one Vega. The new argument goes last |
| a bare redeploy with neither key, from `RunnerDeployment` and from the file | nobody, and Test Quality blocked on its absence |

## 4. Keep `new` under 12 minutes

Verify Solution stops after 25 minutes for both modes together, and the platform is slower than this machine. `base` takes about two minutes there. A case costs 1.5 seconds for its fixtures and one second for each `prefect deploy`.

- Put one run in **every** state on the same deployment, change the deployment once, and end the runs one after the other with the count checked after each.
- Use the command line only in tests about deploying. `RunnerDeployment` ignores the new field at the pin as well, so such a test stays red there.
- Time `./test.sh new` in the image before every upload, with one worker.

## 5. Facts that cost time

- **Existing tests need the old faults.** `test_validate_deployment_concurrency_at_running.py` holds strict xfails for double releases. If the reference repairs such a fault, an xfail passes, and strict makes that a failure. Write "except known xfails" into the prompt, and leave them out of `base`.
- **Move the clock, not the lease.** `time_machine` is in the image through `pendulum[test]`, on Python 3.12 and below. A helper that ages the record in the lease store fails a correct design that keeps its own deadline.
- `Paused(timeout_seconds=600)` in a `parametrize` list starts its clock when the file is collected. Use 86400.
- A waiting run needs an `infrastructure_pid` before it can become Cancelling.
- A changed API means three generated files: `docs/v3/api-ref/rest-api/server/schema.json`, `schemas/prefect.yaml.schema.json` and `ui-v2/src/api/prefect.ts` (openapi-typescript 7.13.0). The first picks up a certificate path from the sandbox, so read its diff.
- On the host, the clone's `.venv/bin` comes first on `PATH`, or the hosted API starts with the system's `uvicorn` and every case errors.
- Prefect gets about twenty new issues and pull requests a day. Fetch `refs/pull/*/head` through git and compare the feature's name with the pin, because the titles do not show it. #24303 and #24589 work on the same slot code.

## 6. Size and length

| | #18715 |
| --- | --- |
| prompt | 393 words |
| reference | 603 changed lines in 18 files, 569 of them under `src` |
| tests | 171 in 1,306 lines, `test.sh` 202 |
| Orion | 396K to 579K in 21 runs |
| Vega | 278K to 596K, the pass 472K |
| the precheck's forecast | no warning |
| tokens, draft to accepted | 1,300, 100 hours |

The length was never a problem. A Prefect issue that touches a run's life is long enough without anything added.
