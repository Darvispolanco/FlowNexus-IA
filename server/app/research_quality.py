"""Safe public-page extraction and deterministic evidence scoring.

Scores are triage signals, not proof of truth. The auto-publish gate is deliberately
strict and requires independent domains plus corroboration of the submitted claim.
"""
from __future__ import annotations

import ipaddress
import re
import socket
from collections import Counter
from dataclasses import dataclass
from html.parser import HTMLParser
from urllib.parse import urljoin, urlparse

import httpx


class PageTextParser(HTMLParser):
    SKIP = {"script", "style", "noscript", "svg", "nav", "footer", "header", "form", "aside"}
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.skip = 0
        self.parts: list[str] = []
        self.meta: dict[str, str] = {}
        self.title = ""
        self.in_title = False
        self.in_main = False
        self.main_depth = 0

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag in self.SKIP:
            self.skip += 1
        if tag == "main" or (tag == "article"):
            self.in_main = True
            self.main_depth += 1
        if tag == "title":
            self.in_title = True
        if tag == "meta":
            key = (attrs.get("name") or attrs.get("property") or "").lower()
            value = (attrs.get("content") or "").strip()
            if key and value:
                self.meta[key] = value[:500]

    def handle_endtag(self, tag):
        if tag in self.SKIP and self.skip:
            self.skip -= 1
        if tag in {"main", "article"} and self.main_depth:
            self.main_depth -= 1
            if self.main_depth == 0:
                self.in_main = False
        if tag == "title":
            self.in_title = False

    def handle_data(self, data):
        value = re.sub(r"\\s+", " ", data).strip()
        if not value or self.skip:
            return
        if self.in_title:
            self.title += " " + value
        if self.in_main:
            self.parts.append(value)
        elif not self.parts:
            self.parts.append(value)


@dataclass
class PageEvidence:
    url: str
    final_url: str
    domain: str
    title: str
    text: str
    author: str | None
    published: str | None
    score: float
    score_reasons: list[str]
    relevance: float = 0.0


def _public_host(host: str) -> bool:
    try:
        literal = ipaddress.ip_address(host)
        return literal.is_global
    except ValueError:
        try:
            addresses = {item[4][0] for item in socket.getaddrinfo(host, None, type=socket.SOCK_STREAM)}
        except OSError:
            return False
        return bool(addresses) and all(ipaddress.ip_address(value).is_global for value in addresses)


def _validate_url(url: str) -> str:
    parsed = urlparse(url)
    if parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password:
        raise ValueError("Solo se admiten URL HTTPS públicas.")
    if not _public_host(parsed.hostname):
        raise ValueError("El host no es público o no pudo validarse.")
    return parsed.geturl()


def _score_source(url: str, parser: PageTextParser, text: str) -> tuple[float, list[str]]:
    host = (urlparse(url).hostname or "").lower()
    score = 0.35
    reasons = ["HTTPS"]
    if host.endswith(".gov") or host.endswith(".gov.ni") or host.endswith(".edu") or host.endswith(".edu.ni"):
        score += 0.25
        reasons.append("dominio gubernamental o educativo")
    elif host.endswith(".int"):
        score += 0.25
        reasons.append("organismo internacional")
    elif host.endswith(".org"):
        score += 0.08
        reasons.append("dominio .org (no verificado por sí solo)")
    if parser.meta.get("author") or parser.meta.get("article:author"):
        score += 0.08
        reasons.append("autor identificado")
    if any(k in parser.meta for k in ("date", "article:published_time", "pubdate", "datepublished")):
        score += 0.08
        reasons.append("fecha de publicación declarada")
    if len(text) >= 1800:
        score += 0.12
        reasons.append("contenido sustancial")
    elif len(text) >= 700:
        score += 0.06
        reasons.append("contenido suficiente")
    if re.search(r"\\b(referencias|bibliografía|bibliography|references|doi:)\\b", text, re.I):
        score += 0.08
        reasons.append("indicios de referencias")
    return min(score, 1.0), reasons


def _terms(text: str) -> set[str]:
    return {w for w in re.findall(r"[a-záéíóúñ0-9]{4,}", text.casefold())}


async def fetch_page(url: str) -> PageEvidence:
    current = _validate_url(url)
    timeout = httpx.Timeout(15.0, connect=8.0)
    headers = {"User-Agent": "FlowNexusResearch/0.3 (+https://github.com/Darvispolanco/FlowNexus-IA)", "Accept": "text/html"}
    async with httpx.AsyncClient(timeout=timeout, follow_redirects=False, headers=headers) as client:
        for _ in range(4):
            response = await client.get(current)
            if response.status_code in {301, 302, 303, 307, 308}:
                location = response.headers.get("location")
                if not location:
                    raise ValueError("Redirección sin destino.")
                current = _validate_url(urljoin(current, location))
                continue
            response.raise_for_status()
            content_type = response.headers.get("content-type", "").lower()
            if "text/html" not in content_type and "application/xhtml+xml" not in content_type:
                raise ValueError("La URL no devolvió una página HTML.")
            if len(response.content) > 2_000_000:
                raise ValueError("La página supera el límite de 2 MB.")
            parser = PageTextParser()
            parser.feed(response.text[:2_000_000])
            text = re.sub(r"\\s+", " ", " ".join(parser.parts)).strip()
            if len(text) < 250:
                raise ValueError("No se pudo extraer suficiente texto legible.")
            final = response.url
            score, reasons = _score_source(str(final), parser, text)
            host = (final.host or "").lower()
            return PageEvidence(
                url=url, final_url=str(final), domain=host.removeprefix("www."),
                title=(parser.title.strip() or parser.meta.get("og:title") or host)[:500],
                text=text[:24000],
                author=parser.meta.get("author") or parser.meta.get("article:author"),
                published=parser.meta.get("article:published_time") or parser.meta.get("date") or parser.meta.get("datepublished"),
                score=round(score, 3), score_reasons=reasons,
            )
    raise ValueError("Demasiadas redirecciones.")


def compare_evidence(claim: str, pages: list[PageEvidence]) -> dict:
    claim_terms = _terms(claim)
    if not claim_terms:
        return {"independent_domains": 0, "support_ratio": 0.0, "agreement": 0.0, "source_score": 0.0}
    for page in pages:
        page_terms = _terms(page.text)
        page.relevance = len(claim_terms & page_terms) / len(claim_terms)
    domains = {p.domain for p in pages}
    support = [p for p in pages if p.relevance >= 0.45]
    scores = [p.score for p in pages]
    return {
        "independent_domains": len(domains),
        "supporting_sources": len({p.domain for p in support}),
        "support_ratio": round(len(support) / max(len(pages), 1), 3),
        "agreement": round(sum(p.relevance for p in pages) / max(len(pages), 1), 3),
        "source_score": round(sum(scores) / max(len(scores), 1), 3),
    }


def auto_publish_eligible(metrics: dict, pages: list[PageEvidence]) -> bool:
    # Deterministic gate only. It is not semantic fact-checking and cannot
    # reliably detect copied sources, coordinated misinformation or nuance.
    independent = {p.domain for p in pages if p.relevance >= 0.45 and p.score >= 0.65}
    return (
        len(independent) >= 3
        and metrics["support_ratio"] >= 0.8
        and metrics["agreement"] >= 0.65
        and metrics["source_score"] >= 0.72
    )

def relevant_excerpt(query: str, text: str, max_chars: int = 1600) -> str:
    """Select evidence-bearing sentences after scoring the entire extracted page."""
    query_terms = _terms(query)
    sentences = [part.strip() for part in re.split(r"(?<=[.!?])\\s+", text) if len(part.strip()) >= 35]
    ranked = []
    for index, sentence in enumerate(sentences):
        terms = _terms(sentence)
        overlap = len(query_terms & terms) / max(len(query_terms), 1)
        if overlap > 0:
            ranked.append((overlap, index, sentence))
    if not ranked:
        return text[:max_chars]
    selected = []
    used = 0
    for _, _, sentence in sorted(ranked, key=lambda row: (-row[0], row[1])):
        remaining = max_chars - used
        if remaining <= 0:
            break
        piece = sentence[:remaining]
        selected.append(piece)
        used += len(piece) + 1
    return " … ".join(selected)[:max_chars]

