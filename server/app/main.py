import hashlib
import html
import json
import os
import re
from datetime import datetime, timezone
from typing import Literal
from urllib.parse import parse_qs, urlparse

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException, Query, status
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, Field, field_validator
from sqlalchemy import or_, select, text
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from .database import Base, engine, get_db
from .models import KnowledgeItem

app = FastAPI(
    title="FlowNexus Global Knowledge API",
    version="0.2.0",
    description="Shared reviewed knowledge and web research. Private conversations are never stored here.",
    docs_url="/docs" if os.getenv("FLOWNEXUS_ENV", "development") != "production" else None,
    redoc_url=None,
)


# Public, read-only research access for the hosted web interface.
# Administrative endpoints still require their server-side bearer token.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["https://darvispolanco.github.io"],
    allow_methods=["GET", "POST"],
    allow_headers=["Content-Type"],
    allow_credentials=False,
)


@app.on_event("startup")
def create_tables():
    Base.metadata.create_all(bind=engine)


class CandidateInput(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")
    claim: str = Field(min_length=20, max_length=3000)
    summary: str = Field(min_length=20, max_length=8000)
    category: str = Field(default="general", min_length=2, max_length=80)
    language: str = Field(default="es", pattern=r"^[a-z]{2,3}$")
    source_urls: list[str] = Field(min_length=1, max_length=12)

    @field_validator("source_urls")
    @classmethod
    def validate_sources(cls, values: list[str]) -> list[str]:
        cleaned = []
        for value in values:
            parsed = urlparse(value)
            if parsed.scheme not in {"http", "https"} or not parsed.netloc:
                raise ValueError("Cada fuente debe ser una URL HTTP o HTTPS válida.")
            if value not in cleaned:
                cleaned.append(value)
        if not cleaned:
            raise ValueError("Se requiere al menos una fuente.")
        return cleaned


class KnowledgeOutput(BaseModel):
    id: int
    claim: str
    summary: str
    category: str
    language: str
    source_urls: list[str]
    created_at: datetime

    @classmethod
    def from_item(cls, item: KnowledgeItem):
        return cls(
            id=item.id,
            claim=item.claim,
            summary=item.summary,
            category=item.category,
            language=item.language,
            source_urls=json.loads(item.source_urls),
            created_at=item.created_at,
        )


class CandidateCreated(BaseModel):
    id: int
    status: Literal["pending"]


class ResearchResult(BaseModel):
    title: str
    snippet: str
    url: str


def _admin_required(authorization: str | None = Header(default=None)):
    expected = os.getenv("FLOWNEXUS_ADMIN_TOKEN", "")
    if len(expected) < 32:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="La recepción de propuestas no está habilitada: falta configurar FLOWNEXUS_ADMIN_TOKEN.",
        )
    supplied = authorization.removeprefix("Bearer ").strip() if authorization else ""
    import secrets
    if not secrets.compare_digest(supplied, expected):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="No autorizado.")


def _fingerprint(claim: str) -> str:
    normalized = re.sub(r"\s+", " ", claim).strip().casefold()
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()


def _search_terms(query: str) -> list[str]:
    stopwords = {
        "que", "qué", "como", "cómo", "cual", "cuál", "cuando", "donde",
        "quien", "quién", "para", "por", "con", "sin", "una", "uno",
        "las", "los", "del", "sobre", "the", "and", "for", "with",
        "what", "who", "when", "where", "how", "does", "are",
    }
    terms = [
        term for term in re.findall(r"\w{3,}", query.casefold())
        if term not in stopwords
    ]
    return list(dict.fromkeys(terms))[:8] or [query.strip()]


def _decode_search_url(raw: str) -> str | None:
    value = html.unescape(raw)
    parsed = urlparse(value if not value.startswith("//") else f"https:{value}")
    target = parse_qs(parsed.query).get("uddg", [None])[0]
    candidate = urlparse(target or value)
    if candidate.scheme not in {"http", "https"} or not candidate.netloc:
        return None
    if candidate.hostname and candidate.hostname.endswith("duckduckgo.com"):
        return None
    return candidate.geturl()


def _parse_duckduckgo(html_text: str, limit: int) -> list[ResearchResult]:
    anchors = re.findall(
        r'<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>(.*?)</a>',
        html_text,
        flags=re.IGNORECASE | re.DOTALL,
    )
    snippets = re.findall(
        r'<(?:a|div)[^>]*class="result__snippet"[^>]*>(.*?)</(?:a|div)>',
        html_text,
        flags=re.IGNORECASE | re.DOTALL,
    )

    def clean(value: str) -> str:
        value = re.sub(r"<[^>]*>", " ", value)
        return re.sub(r"\s+", " ", html.unescape(value)).strip()

    results: list[ResearchResult] = []
    for href, raw_title in anchors:
        url = _decode_search_url(href)
        title = clean(raw_title)
        if not url or not title or any(item.url == url for item in results):
            continue
        snippet = clean(snippets[len(results)]) if len(results) < len(snippets) else ""
        results.append(ResearchResult(title=title[:500], snippet=snippet[:2000], url=url))
        if len(results) >= limit:
            break
    return results


@app.get("/health")
def health(db: Session = Depends(get_db)):
    try:
        db.execute(text("SELECT 1"))
    except SQLAlchemyError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="La base de datos no está disponible.",
        ) from exc
    return {"status": "ok", "database": "ok", "service": "flownexus-global-knowledge", "version": "0.2.0"}


@app.get("/research/search", response_model=list[ResearchResult])
async def research_search(
    q: str = Query(min_length=2, max_length=300),
    limit: int = Query(default=5, ge=1, le=8),
):
    """Search the public web. Only the current query is sent; no chat history is accepted."""
    try:
        async with httpx.AsyncClient(
            timeout=httpx.Timeout(12.0),
            follow_redirects=True,
            headers={"User-Agent": "FlowNexusAI/0.2 (+web research)", "Accept": "text/html"},
        ) as client:
            response = await client.get("https://html.duckduckgo.com/html/", params={"q": q.strip()})
            response.raise_for_status()
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="El proveedor de búsqueda no está disponible.") from exc
    return _parse_duckduckgo(response.text, limit)


class ResearchInspectInput(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")
    query: str = Field(min_length=2, max_length=300)
    source_urls: list[str] = Field(min_length=2, max_length=6)


@app.post("/research/inspect")
async def inspect_research_pages(payload: ResearchInspectInput):
    """Read complete public HTML pages and return extracted evidence for local synthesis."""
    import asyncio
    from .research_quality import fetch_page, compare_evidence, relevant_excerpt

    async def inspect(url):
        try:
            return await fetch_page(url), None
        except (ValueError, httpx.HTTPError, OSError) as exc:
            return None, {"url": url, "reason": str(exc)[:240]}

    results = await asyncio.gather(*(inspect(url) for url in payload.source_urls))
    pages = [page for page, error in results if page is not None]
    failures = [error for page, error in results if error is not None]
    if not pages:
        raise HTTPException(status_code=422, detail={"message": "No se pudo leer ninguna página.", "failures": failures})
    metrics = compare_evidence(payload.query, pages)
    return {
        "metrics": metrics,
        "sources": [
            {
                "title": p.title, "url": p.final_url, "domain": p.domain,
                "author": p.author, "published": p.published,
                "source_score": p.score, "score_reasons": p.score_reasons,
                "query_relevance": round(p.relevance, 3),
                "content": relevant_excerpt(payload.query, p.text),
                "content_chars_analyzed": len(p.text),
            }
            for p in pages
        ],
        "failures": failures,
        "notice": "Las puntuaciones son heurísticas; el modelo debe contrastar el contenido y señalar discrepancias.",
    }


class ResearchSubmission(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")
    claim: str = Field(min_length=20, max_length=3000)
    summary: str = Field(min_length=20, max_length=8000)
    category: str = Field(default="general", min_length=2, max_length=80)
    language: str = Field(default="es", pattern=r"^[a-z]{2,3}$")
    source_urls: list[str] = Field(min_length=3, max_length=8)


@app.post("/research/verify")
async def verify_research(payload: ResearchSubmission, db: Session = Depends(get_db)):
    """Fetch complete public pages, compare independent evidence and store a candidate."""
    from .research_quality import fetch_page, compare_evidence, auto_publish_eligible

    pages = []
    failures = []
    seen_domains = set()
    for url in payload.source_urls:
        try:
            page = await fetch_page(url)
            if page.domain in seen_domains:
                continue
            seen_domains.add(page.domain)
            pages.append(page)
        except (ValueError, httpx.HTTPError, OSError) as exc:
            failures.append({"url": url, "reason": str(exc)[:240]})

    if len(pages) < 2:
        raise HTTPException(
            status_code=422,
            detail={"message": "No se pudieron leer al menos dos páginas independientes.", "failures": failures},
        )

    metrics = compare_evidence(payload.claim, pages)
    eligible = auto_publish_eligible(metrics, pages)
    automatic_enabled = os.getenv("FLOWNEXUS_AUTO_PUBLISH", "false").lower() == "true"
    approved = eligible and automatic_enabled

    item = KnowledgeItem(
        claim=payload.claim,
        summary=payload.summary,
        category=payload.category,
        language=payload.language,
        source_urls=json.dumps([p.final_url for p in pages], ensure_ascii=False),
        fingerprint=_fingerprint(payload.claim),
        status="approved" if approved else "pending",
        reviewed_at=datetime.now(timezone.utc) if approved else None,
    )
    db.add(item)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="Esta afirmación ya existe en la biblioteca global.")
    db.refresh(item)

    return {
        "id": item.id,
        "status": item.status,
        "automatic_publish_eligible": eligible,
        "automatic_publish_enabled": automatic_enabled,
        "metrics": metrics,
        "sources": [
            {
                "title": p.title, "url": p.final_url, "domain": p.domain,
                "author": p.author, "published": p.published,
                "source_score": p.score, "score_reasons": p.score_reasons,
                "claim_relevance": round(p.relevance, 3),
                "extracted_text": p.text,
            }
            for p in pages
        ],
        "failures": failures,
        "notice": "La puntuación es heurística; no constituye una verificación semántica infalible.",
    }


@app.get("/admin/training/export", dependencies=[Depends(_admin_required)])
def export_approved_training_data(
    limit: int = Query(default=5000, ge=1, le=20000),
    db: Session = Depends(get_db),
):
    """Export approved public knowledge as JSONL-compatible supervised examples."""
    items = db.scalars(
        select(KnowledgeItem)
        .where(KnowledgeItem.status == "approved")
        .order_by(KnowledgeItem.reviewed_at.asc())
        .limit(limit)
    ).all()
    rows = []
    for item in items:
        sources = json.loads(item.source_urls)
        source_note = "Fuentes consultadas: " + ", ".join(sources)
        rows.append({
            "messages": [
                {"role": "user", "content": f"Explica: {item.claim}"},
                {"role": "assistant", "content": f"{item.summary}\\n\\n{source_note}"},
            ],
            "metadata": {"knowledge_id": item.id, "category": item.category, "language": item.language},
        })
    return {"count": len(rows), "format": "jsonl-compatible", "examples": rows}


@app.get("/knowledge", response_model=list[KnowledgeOutput])
def search_knowledge(
    q: str = Query(min_length=2, max_length=300),
    language: str | None = Query(default=None, pattern=r"^[a-z]{2,3}$"),
    limit: int = Query(default=10, ge=1, le=50),
    db: Session = Depends(get_db),
):
    terms = _search_terms(q)
    matches = [
        (KnowledgeItem.claim.ilike(f"%{term}%") | KnowledgeItem.summary.ilike(f"%{term}%"))
        for term in terms
    ]
    statement = select(KnowledgeItem).where(
        KnowledgeItem.status == "approved",
        or_(*matches),
    )
    if language:
        statement = statement.where(KnowledgeItem.language == language)
    items = db.scalars(statement.order_by(KnowledgeItem.reviewed_at.desc()).limit(limit)).all()
    return [KnowledgeOutput.from_item(item) for item in items]


@app.post("/knowledge/candidates", response_model=CandidateCreated, status_code=202, dependencies=[Depends(_admin_required)])
def submit_candidate(payload: CandidateInput, db: Session = Depends(get_db)):
    item = KnowledgeItem(
        claim=payload.claim,
        summary=payload.summary,
        category=payload.category,
        language=payload.language,
        source_urls=json.dumps(payload.source_urls, ensure_ascii=False),
        fingerprint=_fingerprint(payload.claim),
        status="pending",
    )
    db.add(item)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="Ya existe una propuesta con esta afirmación.")
    db.refresh(item)
    return CandidateCreated(id=item.id, status="pending")


@app.get("/admin/candidates", dependencies=[Depends(_admin_required)])
def list_candidates(
    limit: int = Query(default=50, ge=1, le=200),
    db: Session = Depends(get_db),
):
    items = db.scalars(
        select(KnowledgeItem).where(KnowledgeItem.status == "pending").order_by(KnowledgeItem.created_at).limit(limit)
    ).all()
    return [
        {"id": item.id, "claim": item.claim, "summary": item.summary, "category": item.category,
         "language": item.language, "source_urls": json.loads(item.source_urls)}
        for item in items
    ]


@app.post("/admin/candidates/{item_id}/approve", dependencies=[Depends(_admin_required)])
def approve_candidate(item_id: int, db: Session = Depends(get_db)):
    item = db.get(KnowledgeItem, item_id)
    if item is None:
        raise HTTPException(status_code=404, detail="Propuesta no encontrada.")
    if item.status != "pending":
        raise HTTPException(status_code=409, detail="La propuesta ya fue revisada.")
    item.status = "approved"
    item.reviewed_at = datetime.now(timezone.utc)
    db.commit()
    return {"id": item.id, "status": item.status}


@app.post("/admin/candidates/{item_id}/reject", dependencies=[Depends(_admin_required)])
def reject_candidate(item_id: int, db: Session = Depends(get_db)):
    item = db.get(KnowledgeItem, item_id)
    if item is None:
        raise HTTPException(status_code=404, detail="Propuesta no encontrada.")
    if item.status != "pending":
        raise HTTPException(status_code=409, detail="La propuesta ya fue revisada.")
    item.status = "rejected"
    item.reviewed_at = datetime.now(timezone.utc)
    db.commit()
    return {"id": item.id, "status": item.status}
