import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from prepare_corpus import prepare


def write_jsonl(path, rows):
    path.write_text("".join(json.dumps(row, ensure_ascii=False) + "\n" for row in rows), encoding="utf-8")


def example(prompt="¿Qué es FlowNexus?", answer="Es un asistente local en desarrollo."):
    return {"messages": [
        {"role": "user", "content": prompt},
        {"role": "assistant", "content": answer},
    ], "category": "general", "privacy": "candidate"}


class PrepareCorpusTests(unittest.TestCase):
    def test_merges_and_deduplicates_manual_and_global_data(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            manual, global_data, output = root / "manual.jsonl", root / "global.jsonl", root / "prepared.jsonl"
            write_jsonl(manual, [example(), example("¿Qué es IA?", "Inteligencia artificial.")])
            write_jsonl(global_data, [example(), example("¿Qué es GPU?", "Procesador para cómputo paralelo.")])
            stats = prepare([manual, global_data], output)
            rows = [json.loads(line) for line in output.read_text(encoding="utf-8").splitlines()]
            self.assertEqual(stats, {"read": 4, "accepted": 3, "duplicates": 1, "invalid": 0})
            self.assertEqual(len(rows), 3)
            self.assertEqual(set(rows[0]), {"messages"})

    def test_invalid_roles_do_not_overwrite_previous_output(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            bad, output = root / "bad.jsonl", root / "prepared.jsonl"
            output.write_text("previous-good-corpus", encoding="utf-8")
            write_jsonl(bad, [{"messages": [
                {"role": "assistant", "content": "Respuesta sin pregunta."},
                {"role": "user", "content": "Pregunta"},
            ]}])
            with self.assertRaises(ValueError):
                prepare([bad], output)
            self.assertEqual(output.read_text(encoding="utf-8"), "previous-good-corpus")

    def test_missing_input_fails_instead_of_silently_training_on_partial_data(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            valid = root / "valid.jsonl"
            write_jsonl(valid, [example()])
            with self.assertRaises(FileNotFoundError):
                prepare([valid, root / "missing.jsonl"], root / "out.jsonl")


if __name__ == "__main__":
    unittest.main()
