#!/usr/bin/env python3
"""Entrenamiento SFT + LoRA progresivo con pérdida solo sobre respuestas del asistente."""
import argparse
import json
from pathlib import Path

import torch
from datasets import Dataset
from peft import LoraConfig, get_peft_model
from transformers import AutoModelForCausalLM, AutoTokenizer, Trainer, TrainingArguments


def read_examples(path: Path):
    rows = []
    with path.open("r", encoding="utf-8") as stream:
        for line_no, line in enumerate(stream, 1):
            if not line.strip():
                continue
            try:
                item = json.loads(line)
                messages = item["messages"]
            except (json.JSONDecodeError, KeyError, TypeError) as exc:
                raise ValueError(f"Ejemplo inválido en línea {line_no}: {exc}") from exc
            rows.append({"messages": messages})
    if not rows:
        raise ValueError("El conjunto de entrenamiento está vacío.")
    return rows


def render(tokenizer, messages, generation_prompt=False):
    kwargs = {"tokenize": False, "add_generation_prompt": generation_prompt}
    try:
        return tokenizer.apply_chat_template(messages, enable_thinking=False, **kwargs)
    except TypeError:
        return tokenizer.apply_chat_template(messages, **kwargs)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dataset", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--base-model", default="Qwen/Qwen3-0.6B")
    parser.add_argument("--epochs", type=float, default=2)
    parser.add_argument("--batch-size", type=int, default=1)
    parser.add_argument("--grad-accum", type=int, default=8)
    parser.add_argument("--learning-rate", type=float, default=1e-4)
    parser.add_argument("--max-length", type=int, default=2048)
    parser.add_argument(
        "--min-examples", type=int, default=1,
        help="Mínimo técnico configurable; 1 permite iniciar el corpus progresivamente.",
    )
    args = parser.parse_args()

    if not torch.cuda.is_available():
        raise SystemExit("El entrenamiento requiere GPU CUDA; no se iniciará en CPU.")
    if args.min_examples < 1:
        raise SystemExit("--min-examples debe ser al menos 1.")
    examples = read_examples(Path(args.dataset))
    if len(examples) < args.min_examples:
        raise SystemExit(
            f"Corpus insuficiente: {len(examples)} ejemplos; "
            f"el mínimo configurado es {args.min_examples}."
        )

    tokenizer = AutoTokenizer.from_pretrained(args.base_model, trust_remote_code=False)
    if tokenizer.pad_token is None:
        tokenizer.pad_token = tokenizer.eos_token

    model = AutoModelForCausalLM.from_pretrained(
        args.base_model,
        torch_dtype=torch.bfloat16 if torch.cuda.is_bf16_supported() else torch.float16,
        trust_remote_code=False,
    )
    model.config.use_cache = False
    model.gradient_checkpointing_enable()
    model = get_peft_model(model, LoraConfig(
        r=16,
        lora_alpha=32,
        lora_dropout=0.05,
        target_modules=[
            "q_proj", "k_proj", "v_proj", "o_proj",
            "gate_proj", "up_proj", "down_proj",
        ],
        task_type="CAUSAL_LM",
    ))
    model.print_trainable_parameters()

    def tokenize(example):
        messages = example["messages"]
        # apply_chat_template ya inserta los tokens de control del formato.
        # Evita que el tokenizer añada BOS/EOS duplicados al volver a codificar.
        encoded = tokenizer(
            render(tokenizer, messages, generation_prompt=False),
            add_special_tokens=False,
            truncation=True,
            max_length=args.max_length,
            padding="max_length",
        )
        full_ids = encoded["input_ids"]
        attention_mask = encoded["attention_mask"]
        prompt_ids = tokenizer(
            render(tokenizer, messages[:-1], generation_prompt=True),
            truncation=True,
            max_length=args.max_length,
            add_special_tokens=False,
        )["input_ids"]
        labels = list(full_ids)
        prompt_len = min(len(prompt_ids), len(labels))
        labels[:prompt_len] = [-100] * prompt_len
        labels = [
            token if attended else -100
            for token, attended in zip(labels, attention_mask)
        ]
        if all(token == -100 for token in labels):
            raise ValueError("Un ejemplo no contiene tokens de respuesta entrenables.")
        return {
            "input_ids": full_ids,
            "attention_mask": attention_mask,
            "labels": labels,
        }

    dataset = Dataset.from_list(examples).map(
        tokenize, remove_columns=["messages"]
    )
    eval_dataset = None
    train_dataset = dataset
    if len(dataset) >= 2:
        eval_count = max(1, round(len(dataset) * 0.1))
        eval_count = min(eval_count, len(dataset) - 1)
        split = dataset.train_test_split(test_size=eval_count, seed=42)
        train_dataset = split["train"]
        eval_dataset = split["test"]
        print(
            f"Entrenamiento progresivo: {len(train_dataset)} ejemplos de train, "
            f"{len(eval_dataset)} de evaluación."
        )
    else:
        print(
            "Entrenamiento inicial con 1 ejemplo. No se separa evaluación porque "
            "eso dejaría vacío el entrenamiento; el resultado será altamente limitado "
            "y deberá reentrenarse al crecer el corpus."
        )

    has_eval = eval_dataset is not None
    training_args = TrainingArguments(
        output_dir=args.output,
        num_train_epochs=args.epochs,
        per_device_train_batch_size=args.batch_size,
        per_device_eval_batch_size=1,
        gradient_accumulation_steps=args.grad_accum,
        learning_rate=args.learning_rate,
        logging_steps=1 if len(train_dataset) < 10 else 10,
        save_strategy="epoch",
        eval_strategy="epoch" if has_eval else "no",
        report_to="none",
        remove_unused_columns=True,
        gradient_checkpointing=True,
        fp16=not torch.cuda.is_bf16_supported(),
        bf16=torch.cuda.is_bf16_supported(),
        optim="adamw_torch",
        seed=42,
        load_best_model_at_end=has_eval,
        metric_for_best_model="eval_loss" if has_eval else None,
        greater_is_better=False if has_eval else None,
    )
    trainer = Trainer(
        model=model,
        args=training_args,
        train_dataset=train_dataset,
        eval_dataset=eval_dataset,
    )
    trainer.train()
    output = Path(args.output) / "adapter-final"
    trainer.model.save_pretrained(output)
    tokenizer.save_pretrained(output)
    print(f"Adaptador LoRA guardado en: {output}")
    print("No es un GGUF autónomo. Debe fusionarse, convertirse y evaluarse antes de Android.")


if __name__ == "__main__":
    main()
