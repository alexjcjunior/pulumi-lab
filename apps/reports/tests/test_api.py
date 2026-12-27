from concurrent.futures import ThreadPoolExecutor

from fastapi.testclient import TestClient

from app.main import app, create_app
from app.models import ReportInput
from app.repository import Repository


def test_endpoints():
    with TestClient(app) as client:
        assert client.get("/health/live").status_code == 200
        assert client.get("/health/ready").status_code == 200
        assert client.get("/docs").status_code == 200
        result = client.post("/api/v1/reports", json={"name": "test", "type": "csv"})
        assert result.status_code == 201
        ident = result.json()["id"]
        assert client.get("/api/v1/reports/" + ident).json()["id"] == ident
        assert len(client.get("/api/v1/reports").json()) == 1
        assert client.get("/api/v1/reports/00000000-0000-0000-0000-000000000000").status_code == 404
        assert client.post("/api/v1/reports", json={"name": 3}).status_code == 422
        assert client.post("/api/v1/reports", content="{").status_code == 422


def test_limit(monkeypatch):
    monkeypatch.setenv("REPORTS_MAX_BODY_BYTES", "8")
    with TestClient(create_app()) as client:
        assert client.post("/api/v1/reports", content="a" * 9).status_code == 413


def test_concurrent_repository():
    repo = Repository()
    with ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(lambda _: repo.create(ReportInput(name="x", type="csv")), range(100)))
    assert len(repo.list()) == 100


def test_invalid_and_isolation():
    with TestClient(create_app()) as client:
        assert client.get("/api/v1/reports").json() == []
        for body in ({}, {"name": 3, "type": "csv"}, {"name": " ", "type": "csv"}):
            result = client.post("/api/v1/reports", json=body)
            assert result.status_code == 422
            assert result.json()["request_id"] == result.headers["x-request-id"]
        assert client.get("/api/v1/reports/not-a-uuid").status_code == 422
        client.post("/api/v1/reports", json={"name": "x", "type": "csv"})
    with TestClient(create_app()) as client:
        assert client.get("/api/v1/reports").json() == []


def test_lifecycle_and_configuration(monkeypatch):
    monkeypatch.setenv("REPORTS_MAX_BODY_BYTES", "42")
    application = create_app()
    assert not getattr(application.state, "ready", False)
    with TestClient(application):
        assert application.state.ready is True
    assert application.state.ready is False
    monkeypatch.setenv("REPORTS_MAX_BODY_BYTES", "0")
    import pytest

    with pytest.raises(ValueError):
        create_app()


def test_error_response():
    application = create_app()
    from app.main import repository

    def broken():
        raise RuntimeError("sensitive internal detail")

    application.dependency_overrides[repository] = broken
    with TestClient(application, raise_server_exceptions=False) as client:
        result = client.get("/api/v1/reports")
        assert result.status_code == 500
        assert result.json()["error"] == "internal_error"
        assert "sensitive" not in result.text


def test_model_is_immutable():
    import pytest

    repo = Repository()
    report = repo.create(ReportInput(name="x", type="csv"))
    from pydantic import ValidationError

    with pytest.raises(ValidationError):
        report.name = "altered"
    assert repo.get(report.id).name == "x"
