#!/usr/bin/env python3
"""Validador básico de corpus JSONL de FlowNexus Neural."""
import json
import sys
from pathlib import Path

ALLOWED_ROLES = {"user", "assistant"}
MAX_CHARS_PER_MESSAGE = 16000


def validate(path: Path) -> int:
    errors = 0
    seen = set()
    with path.open("r", encoding="utf-8") as stream:
        for line_no, raw in enumerate(stream, 1):
            if not raw.strip():
                continue
            try:
                item = json.loads(raw)
            except json.JSONDecodeError as exc:
                print(f"Línea {line_no}: JSON inválido: {exc}")
                errors += 1
                continue
            messages = item.get("messages") if isinstance(item, dict) else None
            if not isinstance(messages, list) or len(messages) < 2:
                print(f"Línea {line_no}: se requieren al menos dos mensajes.")
                errors += 1
                continue
            valid = True
            for message in messages:
                if not isinstance(message, dict) or set(message) != {"role", "content"}:
                    valid = False
                    break
                if message["role"] not in ALLOWED_ROLES:
                    valid = False
                    break
                if not isinstance(message["content"], str) or not message["content"].strip():
                    valid = False
                    break
                if len(message["content"]) > MAX_CHARS_PER_MESSAGE:
                    valid = False
                    break
            alternating = all(
                messages[index]["role"] != messages[index - 1]["role"]
                for index in range(1, len(messages))
            )
            if (
                not valid
                or messages[-1]["role"] != "assistant"
                or messages[0]["role"] != "user"
                or not alternating
            ):
                print(f"Línea {line_no}: estructura, alternancia o roles no válidos.")
                errors += 1
                continue
            fingerprint = json.dumps(messages, ensure_ascii=False, sort_keys=True)
            if fingerprint in seen:
                print(f"Línea {line_no}: ejemplo duplicado.")
                errors += 1
            seen.add(fingerprint)
    if not seen:
        print("El conjunto no contiene ejemplos válidos.")
        errors += 1
    print(f"Ejemplos únicos válidos: {len(seen)}")
    print(f"Errores: {errors}")
    return errors


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Uso: python scripts/validate_dataset.py data/train.jsonl")
    raise SystemExit(1 if validate(Path(sys.argv[1])) else 0)
