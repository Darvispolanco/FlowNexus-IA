import os
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.database import Base, get_db, _database_url
from app.main import app, _parse_duckduckgo


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("postgres://u:p@db:5432/app", "postgresql+psycopg://u:p@db:5432/app"),
        ("postgresql://u:p@db:5432/app", "postgresql+psycopg://u:p@db:5432/app"),
        ("sqlite:///./local.db", "sqlite:///./local.db"),
    ],
)
def test_database_url_uses_installed_driver(raw, expected):
    assert _database_url(raw) == expected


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
    assert response.json()["database"] == "ok"


def test_research_parser_extracts_and_sanitizes_results():
    source = """
    <a class="result__a" href="https://duckduckgo.com/l/?uddg=https%3A%2F%2Fexample.org%2Fpaper">
      Investigación &amp; ciencia
    </a>
    <div class="result__snippet">Resumen <b>verificable</b> de la fuente.</div>
    <a class="result__a" href="javascript:alert(1)">Enlace inválido</a>
    """
    results = _parse_duckduckgo(source, 5)
    assert len(results) == 1
    assert results[0].title == "Investigación & ciencia"
    assert results[0].url == "https://example.org/paper"
    assert results[0].snippet == "Resumen verificable de la fuente."


def test_research_endpoint_validates_query_length(client):
    response = client.get("/research/search", params={"q": "x"})
    assert response.status_code == 422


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


def test_full_page_inspection_returns_extracted_evidence(client, monkeypatch):
    from app import research_quality

    async def fake_fetch(url):
        from app.research_quality import PageEvidence
        domain = url.split("/")[2]
        return PageEvidence(
            url=url, final_url=url, domain=domain, title="Article",
            text="La fotosíntesis transforma energía lumínica en energía química. " * 20,
            author="Researcher", published="2026-01-01", score=0.9,
            score_reasons=["test"],
        )

    monkeypatch.setattr(research_quality, "fetch_page", fake_fetch)
    response = client.post("/research/inspect", json={
        "query": "La fotosíntesis transforma energía lumínica en energía química.",
        "source_urls": ["https://one.example/article", "https://two.example/article"],
    })
    assert response.status_code == 200
    assert response.json()["metrics"]["independent_domains"] == 2
    assert "fotosíntesis" in response.json()["sources"][0]["content"]


def test_research_candidate_stays_pending_until_auto_publish_enabled(client, monkeypatch):
    from app import research_quality
    from app.research_quality import PageEvidence

    async def fake_fetch(url):
        domain = url.split("/")[2]
        return PageEvidence(
            url=url, final_url=url, domain=domain, title="Article",
            text="La fotosíntesis transforma energía lumínica en energía química. " * 20,
            author="Researcher", published="2026-01-01", score=0.9,
            score_reasons=["test"],
        )

    monkeypatch.setattr(research_quality, "fetch_page", fake_fetch)
    monkeypatch.setenv("FLOWNEXUS_AUTO_PUBLISH", "false")
    response = client.post("/research/verify", json={
        "claim": "La fotosíntesis transforma energía lumínica en energía química.",
        "summary": "La fotosíntesis transforma energía lumínica en energía química en plantas y algas.",
        "source_urls": [
            "https://one.example/article",
            "https://two.example/article",
            "https://three.example/article",
        ],
    })
    assert response.status_code == 200
    assert response.json()["automatic_publish_eligible"] is True
    assert response.json()["status"] == "pending"


def test_research_candidate_can_be_auto_published_when_gate_is_enabled(client, monkeypatch):
    from app import research_quality
    from app.research_quality import PageEvidence

    async def fake_fetch(url):
        domain = url.split("/")[2]
        return PageEvidence(
            url=url, final_url=url, domain=domain, title="Article",
            text="La fotosíntesis transforma energía lumínica en energía química. " * 20,
            author="Researcher", published="2026-01-01", score=0.9,
            score_reasons=["test"],
        )

    monkeypatch.setattr(research_quality, "fetch_page", fake_fetch)
    monkeypatch.setenv("FLOWNEXUS_AUTO_PUBLISH", "true")
    response = client.post("/research/verify", json={
        "claim": "La fotosíntesis transforma energía lumínica en energía química.",
        "summary": "La fotosíntesis transforma energía lumínica en energía química en plantas y algas.",
        "source_urls": [
            "https://one.example/article",
            "https://two.example/article",
            "https://three.example/article",
        ],
    })
    assert response.status_code == 200
    assert response.json()["status"] == "approved"
    assert len(client.get("/knowledge", params={"q": "fotosíntesis"}).json()) == 1
