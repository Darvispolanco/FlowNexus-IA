#!/usr/bin/env python3
"""Download approved public knowledge and convert it to the FlowNexus SFT JSONL format."""
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


def main() -> int:
    base = os.environ.get("FLOWNEXUS_API_URL", "").rstrip("/")
    token = os.environ.get("FLOWNEXUS_ADMIN_TOKEN", "")
    output = Path(sys.argv[1] if len(sys.argv) > 1 else "neural/data/global-approved.jsonl")
    if not base.startswith("https://"):
        raise SystemExit("FLOWNEXUS_API_URL debe ser una URL HTTPS.")
    if len(token) < 32:
        raise SystemExit("Falta FLOWNEXUS_ADMIN_TOKEN como secreto de GitHub Actions.")
    url = base + "/admin/training/export?" + urllib.parse.urlencode({"limit": 20000})
    request = urllib.request.Request(url, headers={"Authorization": "Bearer " + token, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=45) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
        raise SystemExit(f"No se pudo descargar el corpus aprobado: {exc}") from exc

    examples = payload.get("examples")
    if not isinstance(examples, list):
        raise SystemExit("La API devolvió un formato inesperado.")
    output.parent.mkdir(parents=True, exist_ok=True)
    seen = set()
    written = 0
    with output.open("w", encoding="utf-8") as stream:
        for item in examples:
            messages = item.get("messages") if isinstance(item, dict) else None
            if not isinstance(messages, list) or len(messages) != 2:
                continue
            clean = [{"role": m.get("role"), "content": m.get("content")} for m in messages]
            if any(not isinstance(m["content"], str) or not m["content"].strip() for m in clean):
                continue
            fingerprint = json.dumps(clean, ensure_ascii=False, sort_keys=True)
            if fingerprint in seen:
                continue
            seen.add(fingerprint)
            stream.write(json.dumps({"messages": clean}, ensure_ascii=False) + "\\n")
            written += 1
    print(f"Ejemplos públicos aprobados exportados: {written}")
    if written == 0:
        raise SystemExit("No hay conocimientos aprobados para entrenar.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
