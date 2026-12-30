"""The helpers and fixtures of the accepted Prefect #18715 tests: deploy, attach, start, end, expire, restart, delete."""

from collections.abc import Callable
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Optional
from uuid import UUID

import pytest
import sqlalchemy as sa
import time_machine
import yaml

from prefect.client.orchestration import PrefectClient
from prefect.client.schemas.actions import (
    GlobalConcurrencyLimitCreate,
    WorkPoolCreate,
)
from prefect.client.schemas.objects import State
from prefect.client.schemas.responses import GlobalConcurrencyLimitResponse
from prefect.deployments.runner import DeploymentApplyError, RunnerDeployment
from prefect.exceptions import ObjectNotFound, PrefectHTTPStatusError
from prefect.server.concurrency.lease_storage import (
    get_concurrency_lease_storage,
    memory,
)
from prefect.server.database import provide_database_interface
from prefect.server.services.repossessor import revoke_expired_lease
from prefect.states import (
    Cancelled,
    Cancelling,
    Completed,
    Running,
)
from prefect.testing.cli import invoke_and_assert
from prefect.utilities.asyncutils import run_sync_in_worker_thread
from prefect.utilities.filesystem import tmpchdir


class Project:
    def __init__(self, client: PrefectClient, path: Path):
        self.client = client
        self.path = path

    async def deploy(self, expected_code: Optional[int] = 0, **deployments: Any) -> Any:
        contents = {
            "deployments": [
                {
                    "name": name,
                    "entrypoint": "flows.py:etl",
                    "work_pool": {"name": "pool"},
                    **fields,
                }
                for name, fields in deployments.items()
            ]
        }
        (self.path / "prefect.yaml").write_text(yaml.safe_dump(contents))
        with tmpchdir(str(self.path)):
            return await run_sync_in_worker_thread(
                invoke_and_assert, command="deploy --all", expected_code=expected_code
            )

    async def deploy_error(self, **deployments: Any) -> str:
        try:
            result = await self.deploy(expected_code=None, **deployments)
        except (ValueError, DeploymentApplyError, PrefectHTTPStatusError) as exc:
            return str(exc)
        assert result.exit_code != 0
        return " ".join(result.output.split())

    async def deployment_id(self, name: str) -> UUID:
        return (await self.client.read_deployment_by_name(f"etl/{name}")).id

    async def limit(self, name: str) -> Optional[tuple[str, int]]:
        deployment = await self.client.read_deployment_by_name(f"etl/{name}")
        limit = deployment.global_concurrency_limit
        return (limit.name, limit.limit) if limit else None

    async def own_limit(self, name: str, limit: int) -> tuple[str, int]:
        return f"deployment:{await self.deployment_id(name)}", limit

    async def limits(self) -> dict[str, dict[str, Any]]:
        limits = await self.client.read_global_concurrency_limits(limit=50)
        return {
            limit.name: limit.model_dump(exclude={"created", "updated"})
            for limit in limits
        }

    async def slots(self, name: str) -> int:
        return (await self.limits())[name]["active_slots"]

    async def fill(self, name: str) -> None:
        limit = (await self.limits())[name]["limit"]
        await self.client.request(
            "PATCH", f"/v2/concurrency_limits/{name}", json={"active_slots": limit}
        )

    async def assert_slots_returned(self, before: dict[str, dict[str, Any]]) -> None:
        after = await self.limits()
        assert {name: after.pop(name) for name in before} == before
        assert not any(limit["active_slots"] for limit in after.values())

    async def set_state(
        self, run_id: UUID, state: State[Any], force: bool = False
    ) -> str:
        fields = {"type", "name"}
        if state.is_paused():
            fields.add("state_details")
        response = await self.client.request(
            "POST",
            f"/flow_runs/{run_id}/set_state",
            json={
                "state": state.model_dump(mode="json", include=fields),
                "force": force,
            },
        )
        return response.json()["state"]["name"]

    async def start_run(self, name: str, *states: State[Any], retries: int = 0) -> UUID:
        run = await self.client.create_flow_run_from_deployment(
            await self.deployment_id(name)
        )
        await self.client.request(
            "PATCH",
            f"/flow_runs/{run.id}",
            json={"empirical_policy": {"retries": retries, "retry_delay": 0}},
        )
        for state in states:
            await self.set_state(run.id, state)
        expected = states[-1].name
        if expected == "Failed" and retries:
            expected = "AwaitingRetry"
        started = (await self.client.read_flow_run(run.id)).state
        assert started is not None and started.name == expected
        return run.id

    async def apply(self, name: str, route: str, **fields: Any) -> None:
        if route == "deploy":
            await self.deploy(**{name: fields})
        elif route == "runner":
            await RunnerDeployment(name=name, flow_name="etl", **fields).aapply()
        elif route == "POST":
            flow_id = await self.client.create_flow_from_name("etl")
            body = {"name": name, "flow_id": str(flow_id), **fields}
            await self.client.request("POST", "/deployments/", json=body)
        else:
            deployment_id = await self.deployment_id(name)
            await self.client.request(
                "PATCH", f"/deployments/{deployment_id}", json=fields
            )

    async def attach_by_id_leaving_own_limit(self, name: str, limit_id: UUID) -> None:
        deployment_id = await self.deployment_id(name)
        db = provide_database_interface()
        async with db.session_context(begin_transaction=True) as session:
            await session.execute(
                sa.update(db.Deployment)
                .where(db.Deployment.id == deployment_id)
                .values(concurrency_limit_id=limit_id)
            )

    async def lease_id(self, run_id: UUID) -> Optional[UUID]:
        response = await self.client.request("GET", f"/flow_runs/{run_id}")
        details = response.json()["state"]["state_details"]
        lease_id = details["deployment_concurrency_lease_id"]
        return UUID(lease_id) if lease_id else None

    async def reap_in_two_hours(self, lease_id: UUID) -> None:
        with time_machine.travel(datetime.now(timezone.utc) + timedelta(hours=2)):
            await revoke_expired_lease(
                lease_id,
                db=provide_database_interface(),
                lease_storage=get_concurrency_lease_storage(),
            )

    async def expire_lease(self, lease_id: Optional[UUID]) -> None:
        assert lease_id is not None
        await self.reap_in_two_hours(lease_id)

    async def end_run(self, run_id: UUID, state: str, ending: str) -> None:
        if ending == "finished" and state != "cancelling":
            if state == "waiting to retry":
                await self.set_state(run_id, Running(name="Retrying"))
            elif state in ("pending", "paused"):
                assert await self.set_state(run_id, Running()) == "Running"
            assert await self.set_state(run_id, Completed()) == "Completed"
        else:
            force = ending == "forcibly cancelled"
            if force:
                await self.set_state(run_id, Cancelling(), force=True)
            assert await self.set_state(run_id, Cancelled(), force) == "Cancelled"

    async def delete_run(self, run_id: UUID) -> None:
        await self.client.delete_flow_run(run_id)
        with pytest.raises(ObjectNotFound):
            await self.client.read_flow_run(run_id)

    async def delete_runs(self, *run_ids: UUID) -> None:
        response = await self.client.request(
            "POST",
            "/flow_runs/bulk_delete",
            json={"flow_runs": {"id": {"any_": [str(run_id) for run_id in run_ids]}}},
        )
        assert len(response.json()["deleted"]) == len(run_ids)

    async def delete_flow_by_id(self, flow_id: UUID, route: str) -> None:
        if route == "single":
            await self.client.request("DELETE", f"/flows/{flow_id}")
        else:
            await self.client.request(
                "POST",
                "/flows/bulk_delete",
                json={"flows": {"id": {"any_": [str(flow_id)]}}},
            )

    async def delete_flow(self, run_id: UUID, route: str) -> None:
        flow_id = (await self.client.read_flow_run(run_id)).flow_id
        await self.delete_flow_by_id(flow_id, route)
        with pytest.raises(ObjectNotFound):
            await self.client.read_flow_run(run_id)

    async def delete(self, name: str, route: str) -> None:
        deployment_id = await self.deployment_id(name)
        if route == "single":
            await self.client.delete_deployment(deployment_id)
        else:
            response = await self.client.request(
                "POST",
                "/deployments/bulk_delete",
                json={"deployments": {"id": {"any_": [str(deployment_id)]}}},
            )
            assert response.json() == {"deleted": [str(deployment_id)]}


@pytest.fixture
async def project(
    in_memory_prefect_client: PrefectClient,
    prefect_client: PrefectClient,
    tmp_path: Path,
) -> Project:
    await prefect_client.create_work_pool(WorkPoolCreate(name="pool", type="test"))
    (tmp_path / "flows.py").write_text(
        "from prefect import flow\n\n\n@flow\ndef etl():\n    pass\n"
    )
    return Project(in_memory_prefect_client, tmp_path)


@pytest.fixture
def shared_name() -> str:
    return "warehouse"


@pytest.fixture
async def shared(
    prefect_client: PrefectClient, shared_name: str
) -> GlobalConcurrencyLimitResponse:
    await prefect_client.create_global_concurrency_limit(
        GlobalConcurrencyLimitCreate(name=shared_name, limit=8, active_slots=1)
    )
    return await prefect_client.read_global_concurrency_limit_by_name(shared_name)


@pytest.fixture
def by_id(shared: GlobalConcurrencyLimitResponse) -> dict[str, str]:
    return {"global_concurrency_limit_id": str(shared.id)}


@pytest.fixture
def restart_server(monkeypatch: pytest.MonkeyPatch) -> Callable[[], None]:
    def restart() -> None:
        monkeypatch.setattr(memory.ConcurrencyLeaseStorage, "_instance", None)
        monkeypatch.setattr(memory.ConcurrencyLeaseStorage, "_initialized", False)

    return restart
