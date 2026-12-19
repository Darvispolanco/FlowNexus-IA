import os
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.database import Base, get_db
from app.main import app

@pytest.fixture()
def client(monkeypatch):
    monkeypatch.setenv("FLOWNEXUS_ADMIN_TOKEN", "test-secret-that-is-longer-than-32-chars")
    engine = create_engine(
        "sqlite://",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    TestingSession = sessionmaker(bind=engine, autoflush=False, autocommit=False)
    Base.metadata.create_all(bind=engine)

    def override_db():
        db = TestingSession()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = override_db
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()


def headers():
    return {"Authorization": "Bearer test-secret-that-is-longer-than-32-chars"}


def candidate():
    return {
        "claim": "La fotosíntesis transforma energía lumínica en energía química.",
        "summary": "Proceso biológico mediante el cual plantas, algas y algunas bacterias convierten energía lumínica en energía química.",
        "category": "biology",
        "language": "es",
        "source_urls": ["https://example.org/photosynthesis"],
    }


def test_health(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_candidates_are_private_until_approved(client):
    created = client.post("/knowledge/candidates", json=candidate(), headers=headers())
    assert created.status_code == 202
    item_id = created.json()["id"]

    assert client.get("/knowledge", params={"q": "fotosíntesis"}).json() == []
    pending = client.get("/admin/candidates", headers=headers())
    assert pending.status_code == 200
    assert len(pending.json()) == 1

    approved = client.post(f"/admin/candidates/{item_id}/approve", headers=headers())
    assert approved.status_code == 200
    results = client.get("/knowledge", params={"q": "¿Qué es la fotosíntesis y cómo funciona?"})
    assert results.status_code == 200
    assert results.json()[0]["id"] == item_id


def test_reject_duplicate_claim(client):
    first = client.post("/knowledge/candidates", json=candidate(), headers=headers())
    second = client.post("/knowledge/candidates", json=candidate(), headers=headers())
    assert first.status_code == 202
    assert second.status_code == 409


def test_submission_requires_admin_token(client):
    response = client.post("/knowledge/candidates", json=candidate())
    assert response.status_code == 401


def test_invalid_source_url_is_rejected(client):
    data = candidate()
    data["source_urls"] = ["javascript:alert(1)"]
    response = client.post("/knowledge/candidates", json=data, headers=headers())
    assert response.status_code == 422
