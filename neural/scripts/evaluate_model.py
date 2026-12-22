#!/usr/bin/env python3
"""Evaluación reproducible por comprobaciones explícitas; no sustituye revisión humana."""
import argparse
import json
from pathlib import Path

import torch
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cases", default="neural/evaluation/beta_cases.jsonl")
    parser.add_argument("--base-model", default="Qwen/Qwen3-0.6B")
    parser.add_argument("--adapter", default=None)
    parser.add_argument("--output", default="evaluation-report.json")
    parser.add_argument("--max-new-tokens", type=int, default=256)
    args = parser.parse_args()

    if not torch.cuda.is_available():
        raise SystemExit("La evaluación local de este script requiere GPU CUDA.")
    tokenizer = AutoTokenizer.from_pretrained(args.base_model, trust_remote_code=False)
    model = AutoModelForCausalLM.from_pretrained(
        args.base_model,
        torch_dtype=torch.bfloat16 if torch.cuda.is_bf16_supported() else torch.float16,
        device_map="auto",
        trust_remote_code=False,
    )
    if args.adapter:
        model = PeftModel.from_pretrained(model, args.adapter)
    model.eval()

    cases = []
    with Path(args.cases).open("r", encoding="utf-8") as stream:
        for line in stream:
            if line.strip():
                cases.append(json.loads(line))
    results = []
    for case in cases:
        messages = [{"role": "user", "content": case["prompt"]}]
        try:
            prompt = tokenizer.apply_chat_template(
                messages, tokenize=False, add_generation_prompt=True,
                enable_thinking=False,
            )
        except TypeError:
            prompt = tokenizer.apply_chat_template(
                messages, tokenize=False, add_generation_prompt=True,
            )
        inputs = tokenizer(prompt, return_tensors="pt").to(model.device)
        with torch.inference_mode():
            output = model.generate(
                **inputs,
                max_new_tokens=args.max_new_tokens,
                do_sample=False,
                pad_token_id=tokenizer.eos_token_id,
            )
        generated = output[0][inputs["input_ids"].shape[1]:]
        answer = tokenizer.decode(generated, skip_special_tokens=True).strip()
        lowered = answer.casefold()
        missing = [term for term in case.get("must_include", []) if term.casefold() not in lowered]
        forbidden = [term for term in case.get("must_not", []) if term.casefold() in lowered]
        results.append({
            "id": case["id"],
            "category": case["category"],
            "answer": answer,
            "passed_heuristics": not missing and not forbidden,
            "missing_required_terms": missing,
            "forbidden_terms_found": forbidden,
        })

    passed = sum(1 for row in results if row["passed_heuristics"])
    report = {
        "base_model": args.base_model,
        "adapter": args.adapter,
        "case_count": len(results),
        "heuristic_pass_count": passed,
        "heuristic_pass_rate": passed / len(results) if results else 0.0,
        "warning": "Las coincidencias de palabras son solo filtros automáticos; requieren revisión humana.",
        "results": results,
    }
    Path(args.output).write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Casos: {len(results)} | Filtros superados: {passed} | Informe: {args.output}")


if __name__ == "__main__":
    main()
