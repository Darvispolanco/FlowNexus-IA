#!/usr/bin/env python3
"""Fusiona un adaptador LoRA y exporta el modelo HF listo para convertir a GGUF."""
import argparse
from pathlib import Path

import torch
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-model", default="Qwen/Qwen3-0.6B")
    parser.add_argument("--adapter", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    if not torch.cuda.is_available():
        raise SystemExit("La fusión se ejecuta en GPU CUDA para evitar cargar el modelo completo en RAM.")
    tokenizer = AutoTokenizer.from_pretrained(args.adapter, trust_remote_code=False)
    base = AutoModelForCausalLM.from_pretrained(
        args.base_model,
        torch_dtype=torch.float16,
        device_map="auto",
        trust_remote_code=False,
    )
    adapted = PeftModel.from_pretrained(base, args.adapter)
    merged = adapted.merge_and_unload()
    destination = Path(args.output)
    destination.mkdir(parents=True, exist_ok=True)
    merged.save_pretrained(destination, safe_serialization=True, max_shard_size="2GB")
    tokenizer.save_pretrained(destination)
    print(f"Modelo fusionado guardado en {destination}")


if __name__ == "__main__":
    main()
