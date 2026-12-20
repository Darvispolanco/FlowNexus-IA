from app.research_quality import (
    PageTextParser,
    PageEvidence,
    _score_source,
    compare_evidence,
    auto_publish_eligible,\n    relevant_excerpt,
)


def test_page_parser_extracts_main_text_and_metadata():
    parser = PageTextParser()
    parser.feed("""
    <html><head><title>Research page</title>
    <meta name="author" content="A. Author">
    <meta property="article:published_time" content="2026-01-02">
    </head><body><nav>Ignore navigation</nav>
    <main><h1>Research</h1><p>Evidence and references in the article body.</p></main>
    <script>ignore_script()</script></body></html>
    """)
    text = " ".join(parser.parts)
    assert "Evidence" in text
    assert "Ignore navigation" not in text
    assert parser.meta["author"] == "A. Author"
    assert parser.title.strip() == "Research page"


def test_source_score_explains_signals():
    parser = PageTextParser()
    parser.feed('<meta name="author" content="Researcher"><meta name="date" content="2026-01-01">')
    score, reasons = _score_source(
        "https://example.edu/research",
        parser,
        "A long article with references and bibliography. " * 60,
    )
    assert score >= 0.8
    assert "autor identificado" in reasons
    assert "dominio gubernamental o educativo" in reasons


def test_independent_sources_required_for_auto_publish():
    pages = [
        PageEvidence(
            url=f"https://source{i}.edu/article",
            final_url=f"https://source{i}.edu/article",
            domain=f"source{i}.edu",
            title="Research",
            text="La fotosíntesis transforma energía lumínica en energía química en plantas.",
            author="Researcher",
            published="2026-01-01",
            score=0.9,
            score_reasons=["test"],
        )
        for i in range(3)
    ]
    metrics = compare_evidence(
        "La fotosíntesis transforma energía lumínica en energía química.",
        pages,
    )
    assert metrics["independent_domains"] == 3
    assert auto_publish_eligible(metrics, pages)


def test_two_domains_cannot_auto_publish():
    pages = [
        PageEvidence(
            url=f"https://source{i}.org/article",
            final_url=f"https://source{i}.org/article",
            domain="same.org",
            title="Research",
            text="La fotosíntesis transforma energía lumínica en energía química.",
            author=None,
            published=None,
            score=0.9,
            score_reasons=[],
        )
        for i in range(2)
    ]
    metrics = compare_evidence("La fotosíntesis transforma energía lumínica en energía química.", pages)
    assert not auto_publish_eligible(metrics, pages)



def test_relevant_excerpt_selects_matching_sentences_from_full_page():
    text = (
        "A long unrelated introduction about unrelated historical background. "
        "La fotosíntesis transforma energía lumínica en energía química en las plantas. "
        "Another unrelated paragraph about a different subject. "
    ) * 5
    excerpt = relevant_excerpt("¿Cómo funciona la fotosíntesis y qué energía transforma?", text, 500)
    assert "fotosíntesis" in excerpt
    assert len(excerpt) <= 500
