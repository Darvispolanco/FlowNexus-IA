#!/usr/bin/env python3
"""Prototipo GPT de caracteres inicializado aleatoriamente; no es un modelo listo para usuarios."""
import argparse
import json
import random
from pathlib import Path

import torch
from torch import nn


class TinyGPT(nn.Module):
    def __init__(self, vocab_size, block_size=64, width=64, heads=4, layers=2):
        super().__init__()
        self.block_size = block_size
        self.token = nn.Embedding(vocab_size, width)
        self.position = nn.Embedding(block_size, width)
        layer = nn.TransformerEncoderLayer(
            d_model=width, nhead=heads, dim_feedforward=4 * width,
            dropout=0.0, batch_first=True, norm_first=True, activation="gelu",
        )
        self.blocks = nn.TransformerEncoder(layer, num_layers=layers)
        self.norm = nn.LayerNorm(width)
        self.output = nn.Linear(width, vocab_size, bias=False)
        self.output.weight = self.token.weight

    def forward(self, ids, targets=None):
        batch, length = ids.shape
        positions = torch.arange(length, device=ids.device)
        hidden = self.token(ids) + self.position(positions)[None, :, :]
        causal = torch.triu(torch.ones(length, length, device=ids.device, dtype=torch.bool), diagonal=1)
        hidden = self.blocks(hidden, mask=causal)
        logits = self.output(self.norm(hidden))
        loss = None
        if targets is not None:
            loss = nn.functional.cross_entropy(logits.reshape(-1, logits.size(-1)), targets.reshape(-1))
        return logits, loss


def load_text(path):
    parts = []
    with path.open(encoding="utf-8") as stream:
        for number, line in enumerate(stream, 1):
            if not line.strip():
                continue
            row = json.loads(line)
            messages = row.get("messages", [])
            if len(messages) < 2 or messages[0].get("role") != "user" or messages[-1].get("role") != "assistant":
                raise ValueError(f"Conversación inválida en línea {number}")
            for message in messages:
                role = "Usuario" if message["role"] == "user" else "FlowNexus"
                parts.append(f"{role}: {message['content']}\n")
    text = "".join(parts)
    if len(text) < 4:
        raise ValueError("Añade al menos una conversación con texto suficiente (por ejemplo, usuario: hola / FlowNexus: ¡Hola!).")
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--steps", type=int, default=300)
    parser.add_argument("--block-size", type=int, default=64)
    parser.add_argument("--batch-size", type=int, default=16)
    parser.add_argument("--learning-rate", type=float, default=3e-4)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--device", choices=["auto", "cpu", "cuda"], default="auto")
    args = parser.parse_args()
    if args.steps < 1 or args.block_size < 2 or args.batch_size < 1:
        raise SystemExit("steps y batch-size deben ser positivos; block-size debe ser >= 2.")
    random.seed(args.seed)
    torch.manual_seed(args.seed)
    device = "cuda" if args.device == "auto" and torch.cuda.is_available() else args.device
    if device == "auto":
        device = "cpu"
    if device == "cuda" and not torch.cuda.is_available():
        raise SystemExit("Se solicitó CUDA pero no hay GPU disponible.")

    text = load_text(Path(args.dataset))
    alphabet = sorted(set(text))
    stoi = {char: index for index, char in enumerate(alphabet)}
    ids = torch.tensor([stoi[char] for char in text], dtype=torch.long, device=device)
    block = min(args.block_size, len(ids) - 1)
    if block < 2:
        raise SystemExit("El texto debe contener al menos tres caracteres.")
    model = TinyGPT(len(alphabet), block_size=args.block_size).to(device)
    optimizer = torch.optim.AdamW(model.parameters(), lr=args.learning_rate)
    model.train()
    for step in range(1, args.steps + 1):
        # Keep slice offsets on CPU; the token tensor itself may live on CUDA.
        starts = torch.randint(0, len(ids) - block, (args.batch_size,))
        x = torch.stack([ids[int(start):int(start) + block] for start in starts])
        y = torch.stack([ids[int(start) + 1:int(start) + block + 1] for start in starts])
        _, loss = model(x, y)
        optimizer.zero_grad(set_to_none=True)
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        optimizer.step()
        if step == 1 or step % 50 == 0 or step == args.steps:
            print(f"step={step}/{args.steps} loss={loss.item():.4f}")
    destination = Path(args.output)
    destination.mkdir(parents=True, exist_ok=True)
    torch.save({
        "model_state": model.cpu().state_dict(),
        "vocab": alphabet,
        "config": {"vocab_size": len(alphabet), "block_size": args.block_size, "width": 64, "heads": 4, "layers": 2},
        "training": {"steps": args.steps, "seed": args.seed, "dataset": str(Path(args.dataset).name), "method": "random-init-char-gpt"},
    }, destination / "flownexus-bootstrap.pt")
    (destination / "vocab.json").write_text(json.dumps(alphabet, ensure_ascii=False), encoding="utf-8")
    print(f"Checkpoint experimental guardado en: {destination}")
    print("AVISO: memoriza un corpus diminuto; no es un asistente conversacional competente ni un GGUF para Android.")


if __name__ == "__main__":
    main()
