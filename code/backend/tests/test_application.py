from datetime import date, datetime, timedelta, timezone
from uuid import uuid4

import pytest
import sqlalchemy as sa
from fastapi.testclient import TestClient

from app.core.config import ConfigurationError, Settings
from app.main import create_app


def test_liveness_docs_and_missing_database_readiness():
    with TestClient(create_app(settings=Settings())) as client:
        assert client.get("/api/v1/health").json() == {"status": "ok"}
        assert client.get("/api/v1/health/ready").status_code == 503
        assert client.get("/docs").status_code == 200
        assert client.get("/openapi.json").status_code == 200


def test_ready_endpoint_uses_restricted_database(database):
    with TestClient(create_app(settings=Settings(), database=database.runtime)) as client:
        assert client.get("/api/v1/health/ready").json() == {"status": "ready"}


@pytest.mark.integration
@pytest.mark.parametrize("day,next_midnight", [
    (date(2026, 3, 8), datetime(2026, 3, 9, 4, tzinfo=timezone.utc)),
    (date(2026, 11, 1), datetime(2026, 11, 2, 5, tzinfo=timezone.utc)),
])
def test_attention_calculates_within_the_actual_local_day(database, users, signer, day, next_midnight):
    from app.modules.attention.focus import FocusSession

    owner = users[0]
    before_midnight = next_midnight - timedelta(minutes=15)
    after_midnight = next_midnight + timedelta(minutes=15)
    with database.admin.begin() as connection:
        for start, minutes in ((before_midnight, 10), (after_midnight, 30)):
            connection.execute(sa.insert(FocusSession).values(
                user_id=owner, start_time=start, end_time=start + timedelta(minutes=minutes),
                duration_minutes=minutes, status="COMPLETED",
            ))
    app = create_app(settings=Settings(modules=("app.modules.attention",)), database=database.runtime, verifier=signer.verifier)
    with TestClient(app) as client:
        response = client.post("/api/v1/attention/calculate",
                               headers={"Authorization": f"Bearer {signer.token(owner)}"}, json={
                                   "target_date": day.isoformat(), "timezone": "America/New_York",
                                   "calculation_key": str(uuid4()),
                               })
    assert response.status_code == 201
    assert response.json()["average_focus_duration"] == 10


@pytest.mark.integration
def test_distraction_uses_offset_timestamps_and_explicit_owner_review(database, users, signer):
    from app.modules.attention.focus import FocusSession
    from app.modules.attention.models import DistractionEvent

    owner, other = users
    start = datetime(2026, 11, 20, 9, tzinfo=timezone.utc)
    with database.admin.begin() as connection:
        focus_id = connection.scalar(sa.insert(FocusSession).values(
            user_id=owner, start_time=start, end_time=start + timedelta(minutes=30),
            duration_minutes=30, status="COMPLETED",
        ).returning(FocusSession.id))
    app = create_app(settings=Settings(modules=("app.modules.attention",)), database=database.runtime, verifier=signer.verifier)
    path = "/api/v1/attention/distractions"
    payload = {
        "focus_session_id": str(focus_id), "client_key": str(uuid4()),
        "start_at": "2026-11-20T11:05:00+02:00", "end_at": "2026-11-20T09:06:00Z",
    }
    headers = {"Authorization": f"Bearer {signer.token(owner)}"}
    other_headers = {"Authorization": f"Bearer {signer.token(other)}"}
    with TestClient(app, raise_server_exceptions=False) as client:
        invalid = client.post(path, headers=headers, json=payload | {"start_at": "2026-11-20T09:05:00"})
        assert invalid.status_code == 422
        created = client.post(path, headers=headers, json=payload)
        assert created.status_code == 201
        event = created.json()
        assert event["status"] == "PROBABLE"
        review_path = f"{path}/{event['id']}"
        assert client.patch(review_path, headers=other_headers, json={"status": "CONFIRMED"}).status_code == 404
        reviewed = client.patch(review_path, headers=headers, json={"status": "IGNORED"})
        assert reviewed.status_code == 200
        assert reviewed.json()["status"] == "IGNORED"
        replay = client.post(path, headers=headers, json=payload)
        assert replay.status_code == 201 and replay.json() == reviewed.json()

    with database.admin.connect() as connection:
        row = connection.execute(sa.select(DistractionEvent.start_at, DistractionEvent.reviewed_at)
                                 .where(DistractionEvent.id == event["id"])).one()
        assert row.start_at == start + timedelta(minutes=5)
        assert row.reviewed_at is not None


@pytest.mark.parametrize("settings", [
    dict(environment="production", supabase_url="http://127.0.0.1:54321"),
    dict(environment="development", supabase_url="http://attacker.example"),
    dict(supabase_url="https://user:secret@project.example"),
    dict(supabase_url="https://project.example?secret=hidden"),
    dict(supabase_key="sb_secret_FORBIDDEN"),
    dict(cors_origins=("*",)),
])
def test_unsafe_api_configuration_rejected(settings):
    with pytest.raises(ConfigurationError):
        Settings(**settings)


def test_local_supabase_requires_explicit_development_mode():
    Settings(environment="development", supabase_url="http://127.0.0.1:54321")


def test_invalid_secret_input_is_not_echoed():
    with TestClient(create_app(settings=Settings())) as client:
        response = client.post("/api/v1/auth/register", json={"email": "bad", "password": "secret"})
        assert response.status_code == 422
        assert "secret" not in response.text
        assert response.json()["error"]["code"] == "invalid_request"
        assert response.headers["cache-control"] == "no-store"


def test_openapi_describes_authenticated_endpoints():
    schema = create_app(settings=Settings()).openapi()
    assert schema["paths"]["/api/v1/tasks"]["get"]["security"]
    assert "401" in schema["paths"]["/api/v1/tasks"]["get"]["responses"]
    assert schema["paths"]["/api/v1/auth/login"]["post"]["requestBody"]


def test_every_api_operation_has_documented_examples():
    schema = create_app(settings=Settings()).openapi()
    for path, methods in schema["paths"].items():
        for method, operation in methods.items():
            assert operation["summary"] and operation["description"]
            if method in ("post", "patch"):
                assert operation["requestBody"]["content"]["application/json"]["examples"]
            for status, response in operation["responses"].items():
                if status != "204":
                    assert response["content"]["application/json"]["examples"]


@pytest.mark.parametrize("resource", ["tasks", "events"])
def test_openapi_creation_example_works_against_real_api(api, resource):
    operation = api.client.app.openapi()["paths"]["/api/v1/" + resource]["post"]
    body = operation["requestBody"]["content"]["application/json"]["examples"]["default"]["value"]
    assert api.client.post("/api/v1/" + resource, json=body, headers=api.headers).status_code == 201
