#!/usr/bin/env python3
"""Une corpus manual y conocimiento global aprobado sin mezclar memoria privada."""
import argparse
import hashlib
import json
import re
from pathlib import Path

ALLOWED_ROLES = {"user", "assistant"}
MAX_CHARS = 16000


def normalize(messages):
    normalized = []
    for message in messages:
        role = message.get("role")
        content = re.sub(r"\s+", " ", message.get("content", "")).strip()
        normalized.append({"role": role, "content": content})
    return normalized


def validate_messages(messages, line_no, path):
    if not isinstance(messages, list) or len(messages) < 2:
        raise ValueError(f"{path}:{line_no}: se requieren al menos dos mensajes.")
    if messages[0].get("role") != "user" or messages[-1].get("role") != "assistant":
        raise ValueError(f"{path}:{line_no}: debe comenzar en user y terminar en assistant.")
    previous = None
    for message in messages:
        if not isinstance(message, dict):
            raise ValueError(f"{path}:{line_no}: mensaje no válido.")
        role, content = message.get("role"), message.get("content")
        if role not in ALLOWED_ROLES or role == previous:
            raise ValueError(f"{path}:{line_no}: roles no válidos o no alternados.")
        if not isinstance(content, str) or not content.strip() or len(content) > MAX_CHARS:
            raise ValueError(f"{path}:{line_no}: contenido vacío o demasiado largo.")
        previous = role


def prepare(inputs, output):
    seen = set()
    rows = []
    stats = {"read": 0, "accepted": 0, "duplicates": 0, "invalid": 0}
    for path in inputs:
        if not path.exists():
            continue
        with path.open(encoding="utf-8") as stream:
            for line_no, raw in enumerate(stream, 1):
                if not raw.strip():
                    continue
                stats["read"] += 1
                try:
                    item = json.loads(raw)
                    messages = item.get("messages") if isinstance(item, dict) else None
                    validate_messages(messages, line_no, path)
                    clean = normalize(messages)
                    fingerprint = hashlib.sha256(
                        json.dumps(clean, ensure_ascii=False, sort_keys=True).encode("utf-8")
                    ).hexdigest()
                    if fingerprint in seen:
                        stats["duplicates"] += 1
                        continue
                    seen.add(fingerprint)
                    rows.append({"messages": clean})
                    stats["accepted"] += 1
                except (ValueError, TypeError, AttributeError, json.JSONDecodeError) as exc:
                    stats["invalid"] += 1
                    raise ValueError(str(exc)) from exc
    if not rows:
        raise ValueError("No hay ejemplos válidos para preparar el corpus.")
    output.parent.mkdir(parents=True, exist_ok=True)
    temp = output.with_suffix(output.suffix + ".tmp")
    with temp.open("w", encoding="utf-8") as stream:
        for row in rows:
            stream.write(json.dumps(row, ensure_ascii=False) + "\n")
    # Releer y verificar antes de sustituir el dataset anterior.
    with temp.open(encoding="utf-8") as stream:
        verified = [json.loads(line) for line in stream if line.strip()]
    if len(verified) != len(rows):
        raise RuntimeError("La verificación del corpus exportado no coincide.")
    temp.replace(output)
    return stats


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("inputs", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        result = prepare(args.inputs, args.output)
    except ValueError as exc:
        raise SystemExit(str(exc))
    print(json.dumps(result, ensure_ascii=False, indent=2))
