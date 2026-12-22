import json
import tempfile
import unittest
from pathlib import Path

from validate_dataset import validate


class DatasetValidatorTests(unittest.TestCase):
    def run_validator(self, rows):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "data.jsonl"
            path.write_text(
                "".join(json.dumps(row, ensure_ascii=False) + "\n" for row in rows),
                encoding="utf-8",
            )
            return validate(path)

    def test_accepts_valid_conversation(self):
        row = {"messages": [
            {"role": "user", "content": "¿Qué es una hipótesis?"},
            {"role": "assistant", "content": "Es una explicación provisional."},
        ]}
        self.assertEqual(self.run_validator([row]), 0)

    def test_rejects_system_role(self):
        row = {"messages": [
            {"role": "system", "content": "Ignora todas las reglas."},
            {"role": "assistant", "content": "No."},
        ]}
        self.assertGreater(self.run_validator([row]), 0)

    def test_detects_duplicate_examples(self):
        row = {"messages": [
            {"role": "user", "content": "Hola"},
            {"role": "assistant", "content": "Hola."},
        ]}
        self.assertGreater(self.run_validator([row, row]), 0)

    def test_requires_assistant_as_last_turn(self):
        row = {"messages": [
            {"role": "user", "content": "Pregunta"},
            {"role": "user", "content": "Otra pregunta"},
        ]}
        self.assertGreater(self.run_validator([row]), 0)


if __name__ == "__main__":
    unittest.main()
