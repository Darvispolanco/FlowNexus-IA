#!/usr/bin/env python3
"""Entrenamiento SFT + LoRA reproducible para FlowNexus Neural Beta."""
import argparse
import json
from pathlib import Path

import torch
from datasets import Dataset
from peft import LoraConfig, get_peft_model
from transformers import (
    AutoModelForCausalLM,
    AutoTokenizer,
    Trainer,
    TrainingArguments,
)


def read_examples(path: Path):
    rows = []
    with path.open("r", encoding="utf-8") as stream:
        for line_no, line in enumerate(stream, 1):
            if not line.strip():
                continue
            obj = json.loads(line)
            messages = obj["messages"]
            rendered = None
            try:
                rendered = tokenizer.apply_chat_template(
                    messages, tokenize=False, add_generation_prompt=False,
                    enable_thinking=False,
                )
            except TypeError:
                rendered = tokenizer.apply_chat_template(
                    messages, tokenize=False, add_generation_prompt=False,
                )
            rows.append({"text": rendered})
    if not rows:
        raise ValueError("El conjunto de entrenamiento está vacío.")
    return rows


def main():
    global tokenizer
    parser = argparse.ArgumentParser()
    parser.add_argument("--dataset", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--base-model", default="Qwen/Qwen3-0.6B")
    parser.add_argument("--epochs", type=float, default=2)
    parser.add_argument("--batch-size", type=int, default=1)
    parser.add_argument("--grad-accum", type=int, default=8)
    parser.add_argument("--learning-rate", type=float, default=2e-4)
    parser.add_argument("--max-length", type=int, default=2048)
    args = parser.parse_args()

    if not torch.cuda.is_available():
        raise SystemExit("Este flujo de entrenamiento requiere GPU CUDA; no entrenará silenciosamente en CPU.")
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
        r=16, lora_alpha=32, lora_dropout=0.05,
        target_modules=["q_proj", "k_proj", "v_proj", "o_proj",
                        "gate_proj", "up_proj", "down_proj"],
        task_type="CAUSAL_LM",
    ))
    raw = Dataset.from_list(read_examples(Path(args.dataset)))

    def tokenize(batch):
        encoded = tokenizer(
            batch["text"], truncation=True, max_length=args.max_length,
            padding="max_length",
        )
        encoded["labels"] = [ids.copy() for ids in encoded["input_ids"]]
        return encoded

    train_data = raw.map(tokenize, batched=True, remove_columns=["text"])
    training_args = TrainingArguments(
        output_dir=args.output,
        num_train_epochs=args.epochs,
        per_device_train_batch_size=args.batch_size,
        gradient_accumulation_steps=args.grad_accum,
        learning_rate=args.learning_rate,
        logging_steps=10,
        save_strategy="epoch",
        report_to="none",
        remove_unused_columns=True,
        gradient_checkpointing=True,
        fp16=not torch.cuda.is_bf16_supported(),
        bf16=torch.cuda.is_bf16_supported(),
        optim="adamw_torch",
        seed=42,
    )
    trainer = Trainer(model=model, args=training_args, train_dataset=train_data)
    trainer.train()
    output = Path(args.output) / "adapter-final"
    trainer.model.save_pretrained(output)
    tokenizer.save_pretrained(output)
    print(f"Adaptador guardado en: {output}")
    print("Esto es un adaptador LoRA, no un GGUF autónomo. Debe fusionarse, convertirse y evaluarse antes de Android.")


if __name__ == "__main__":
    main()
