"""Every way a run can hold, lose or never take a slot x every change to its deployment x a restart x every way it ends.

Copied into tests/cli/deploy next to slot_project.py by grade.sh. PART=4 keeps a fixed quarter, MOVES="shared-own none-shared" some moves.
"""
import os
import zlib
from itertools import product

import pytest
from slot_project import by_id, project, restart_server, shared, shared_name  # noqa: F401

from prefect.client.schemas.actions import GlobalConcurrencyLimitCreate
from prefect.client.schemas.objects import State
from prefect.states import (
    AwaitingRetry,
    Cancelled,
    Cancelling,
    Completed,
    Failed,
    Paused,
    Pending,
    Running,
    Suspended,
)

pytestmark = pytest.mark.clear_db
PAUSE = Paused(timeout_seconds=86400)
R = [Pending(), Running()]
RETRYING = Running(name="Retrying")
CRASHED = State(type="CRASHED", name="Crashed")
SINGLE_OR_BULK = ["deleted single", "deleted bulk", "flow deleted single", "flow deleted bulk"]

HOLDS = {
    "pending": [Pending()],
    "submitting": [Pending(), Pending(name="Submitting")],
    "infra pending": [Pending(), Pending(name="Submitting"), Pending(name="InfrastructurePending")],
    "running": R,
    "paused": [*R, PAUSE],
    "resumed": [*R, PAUSE, Running()],
    "paused again": [*R, PAUSE, Running(), PAUSE],
    "waiting": [*R, Failed()],
    "retried": [*R, Failed(), RETRYING],
    "paused in retry": [*R, Failed(), RETRYING, PAUSE],
    "cancelling": [*R, Cancelling()],
    "cancelling paused": [*R, PAUSE, Cancelling()],
    "cancelling waiting": [*R, Failed()],
    "never queued": [Running()],
}
LOST = {
    "completed": (R, Completed()), "failed": (R, Failed()), "crashed": (R, CRASHED), "cancelled": (R, Cancelled()),
    "suspended": (R, Suspended()), "rescheduled": (R, AwaitingRetry()),
    "expired pending": ([Pending()], None), "expired running": (R, None), "expired paused": ([*R, PAUSE], None),
    "expired resumed": ([*R, PAUSE, Running()], None), "expired waiting": ([*R, Failed()], None),
    "expired retried": ([*R, Failed(), RETRYING], None), "expired cancelling": ([*R, Cancelling()], None),
}
ENDS = {"completed": Completed(), "failed": Failed(), "crashed": CRASHED, "cancelled": Cancelled(), "suspended": Suspended(),
        "rescheduled": AwaitingRetry()}
MOVES = (os.environ.get("MOVES") or "shared-shared shared-own shared-none shared-gone shared-gonebulk shared-other "
         "none-shared own-shared").split()
PART = int(os.environ.get("PART") or 1)


def chosen(cases):
    ids = [(case, "-".join(map(str, case))) for case in cases]
    return [pytest.param(*case, id=name) for case, name in ids if zlib.crc32(name.encode()) % PART == 0]


def possible(state, move, end, restart):
    if state == "never queued" and not move.startswith("none"):
        return False
    if end == "expired" and move.startswith("none"):
        return False
    return not (restart and (state in ("pending", "submitting", "infra pending") or state.startswith("paused") or end == "expired"))


async def slots(project):
    limits = await project.limits()
    return {"own" if name.startswith("deployment:") else name: limit["active_slots"] for name, limit in limits.items()}


async def attach(project, kind, shared, other):
    fields = {"own": {"concurrency_limit": 5}, "shared": {"global_concurrency_limit_id": str(shared.id)},
              "none": {"global_concurrency_limit_id": None}, "other": {"global_concurrency_limit_id": str(other.id)}}
    await project.apply("b", "PATCH", **fields[kind])


async def finish(project, run, end):
    if end in ENDS:
        return await project.set_state(run, ENDS[end]) == ENDS[end].name
    if end == "expired":
        await project.expire_lease(await project.lease_id(run))
    elif end.startswith("deleted"):
        await (project.delete_run if end.endswith("single") else project.delete_runs)(run)
    else:
        await project.delete_flow(run, end.split()[-1])
    return True


@pytest.mark.parametrize("state, move, end, restart", chosen(
    case for case in product(HOLDS, MOVES, [*ENDS, "expired", *SINGLE_OR_BULK], (False, True)) if possible(*case)))
async def test_a_run_returns_one_slot_to_the_limit_it_came_from(project, by_id, shared, restart_server, state, move, end, restart):
    old, _, new = move.partition("-")
    await project.apply("a", "POST", **by_id)
    await project.apply("b", "POST")
    await project.client.create_global_concurrency_limit(GlobalConcurrencyLimitCreate(name="other", limit=3, active_slots=1))
    other = await project.client.read_global_concurrency_limit_by_name("other")
    if old != "none":
        await attach(project, old, shared, other)
    run = await project.start_run("b", *HOLDS[state], retries=int(any(s.is_failed() for s in HOLDS[state])))
    if state == "cancelling waiting":
        await project.client.update_flow_run(run, infrastructure_pid="process")
        assert await project.set_state(run, Cancelling()) == "Cancelling", "SETUP"
    held = await slots(project)
    assert held["warehouse"] == 1 + (old == "shared") and held.get("own", 0) == (old == "own"), f"SETUP {held}"
    if restart:
        restart_server()
    if new.startswith("gone"):
        await project.delete("b", "bulk" if new == "gonebulk" else "single")
    elif new != old:
        await attach(project, new, shared, other)
    ended = await finish(project, run, end)
    after = await slots(project)
    if not ended:
        assert after["warehouse"] == held["warehouse"], f"FREED {after}"
        pytest.skip("the server refuses this change of state")
    assert after["warehouse"] == after["other"] == 1 and not after.get("own"), f"WRONG {after}"


@pytest.mark.parametrize("how, change, end, restart", chosen(
    product(LOST, ["nothing", "own", "none", "single", "bulk"], ["completed", "cancelled", "via cancelling", *SINGLE_OR_BULK], (False, True))))
async def test_a_run_without_a_slot_frees_nothing(project, by_id, shared, restart_server, how, change, end, restart):
    await project.apply("a", "POST", **by_id)
    await project.apply("b", "POST", **by_id)
    states, last = LOST[how]
    run = await project.start_run("b", *states, retries=int(any(s.is_failed() for s in states)))
    await project.client.update_flow_run(run, infrastructure_pid="process")
    assert (await slots(project))["warehouse"] == 2, "SETUP"
    if last is None:
        await project.expire_lease(await project.lease_id(run))
    else:
        assert await project.set_state(run, last) == last.name, "SETUP"
    assert (await slots(project))["warehouse"] == 1, "SETUP"
    if restart:
        restart_server()
    if change in ("single", "bulk"):
        await project.delete("b", change)
    elif change != "nothing":
        await attach(project, change, shared, shared)
    if end == "via cancelling":
        await project.set_state(run, Cancelling())
    await finish(project, run, "cancelled" if end == "via cancelling" else end)
    after = await slots(project)
    assert after["warehouse"] == 1 and not after.get("own"), f"WRONG {after}"
