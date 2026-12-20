import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from prepare_corpus import prepare


def write_jsonl(path: Path, rows):
    path.write_text("".join(json.dumps(row, ensure_ascii=False) + "\n" for row in rows), encoding="utf-8")


def example(prompt="¿Qué es FlowNexus?", answer="Es un asistente local en desarrollo."):
    return {"messages": [
        {"role": "user", "content": prompt},
        {"role": "assistant", "content": answer},
    ], "category": "general", "privacy": "candidate"}


def test_merges_and_deduplicates_manual_and_global_data(tmp_path):
    manual = tmp_path / "manual.jsonl"
    global_data = tmp_path / "global.jsonl"
    output = tmp_path / "prepared.jsonl"
    write_jsonl(manual, [example(), example("¿Qué es IA?", "Inteligencia artificial.")])
    write_jsonl(global_data, [example(), example("¿Qué es GPU?", "Procesador para cómputo paralelo.")])

    stats = prepare([manual, global_data], output)

    rows = [json.loads(line) for line in output.read_text(encoding="utf-8").splitlines()]
    assert stats == {"read": 4, "accepted": 3, "duplicates": 1, "invalid": 0}
    assert len(rows) == 3
    assert set(rows[0]) == {"messages"}


def test_rejects_invalid_roles_without_overwriting_previous_output(tmp_path):
    bad = tmp_path / "bad.jsonl"
    output = tmp_path / "prepared.jsonl"
    output.write_text("previous-good-corpus", encoding="utf-8")
    write_jsonl(bad, [{"messages": [
        {"role": "assistant", "content": "Respuesta sin pregunta."},
        {"role": "user", "content": "Pregunta"},
    ]}])

    with pytest.raises(ValueError):
        prepare([bad], output)
    assert output.read_text(encoding="utf-8") == "previous-good-corpus"
