"""Fine-tune OPUS-MT (Marian) or NLLB-200 seq2seq models on parallel patent corpora.

Supports full fine-tuning and PEFT LoRA fine-tuning, with automatic license gating
for non-commercial checkpoints (e.g., facebook/nllb-200-distilled-600M).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

_ROOT = Path(__file__).resolve().parents[1]
if str(_ROOT) not in sys.path:
    sys.path.insert(0, str(_ROOT))

from src.text_protection import protect_text  # noqa: E402

NLLB_LANG_MAP = {
    "en": "eng_Latn",
    "ru": "rus_Cyrl",
    "zh": "zho_Hans",
    "ja": "jpn_Jpan",
    "ko": "kor_Hang",
    "de": "deu_Latn",
    "fr": "fra_Latn",
    "es": "spa_Latn",
}

NONCOMMERCIAL_MODEL_PATTERNS = ("nllb-200", "cc-by-nc")


def check_model_license(model_name: str, allow_noncommercial: bool) -> None:
    """Block accidental commercial builds from non-commercial base models."""
    lowered = model_name.lower()
    if any(pat in lowered for pat in NONCOMMERCIAL_MODEL_PATTERNS) and not allow_noncommercial:
        raise PermissionError(
            f"Model '{model_name}' carries a non-commercial license (CC-BY-NC-4.0). "
            "Pass --allow-noncommercial explicitly for research-only runs, or use a "
            "commercial-friendly model such as Helsinki-NLP/opus-mt-en-ru (CC-BY-4.0) "
            "or google/madlad400-3b-mt (Apache-2.0)."
        )


def load_jsonl_pairs(
    path: Path,
    *,
    apply_protection: bool = True,
    max_samples: int | None = None,
) -> list[dict[str, str]]:
    """Load source/target pairs from JSONL and optionally mask patent tokens."""
    rows: list[dict[str, str]] = []
    with path.open("r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            rec = json.loads(line)
            src = str(rec.get("source", "")).strip()
            tgt = str(rec.get("target", "")).strip()
            if not src or not tgt:
                continue
            if apply_protection:
                # Only apply placeholder masking when both sides retain consistent tokens,
                # or mask source and copy matching literal tokens on target side.
                prot_src = protect_text(src)
                if prot_src.placeholders:
                    tgt_masked = tgt
                    all_present = True
                    for ph in prot_src.placeholders:
                        if ph.original in tgt_masked:
                            tgt_masked = tgt_masked.replace(ph.original, ph.token, 1)
                        else:
                            all_present = False
                            break
                    if all_present:
                        src = prot_src.text
                        tgt = tgt_masked
            rows.append({"source": src, "target": tgt})
            if max_samples is not None and len(rows) >= max_samples:
                break
    return rows


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Fine-tune OPUS-MT or NLLB-200 for patent MT.")
    parser.add_argument("--model-name", default="Helsinki-NLP/opus-mt-en-ru")
    parser.add_argument("--train-file", required=True, type=Path)
    parser.add_argument("--valid-file", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--src-lang", default="en")
    parser.add_argument("--tgt-lang", default="ru")

    parser.add_argument("--epochs", type=float, default=3.0)
    parser.add_argument("--batch-size", type=int, default=16)
    parser.add_argument("--eval-batch-size", type=int, default=16)
    parser.add_argument("--grad-accum", type=int, default=2)
    parser.add_argument("--lr", type=float, default=3e-5)
    parser.add_argument("--warmup-ratio", type=float, default=0.05)
    parser.add_argument("--max-source-len", type=int, default=256)
    parser.add_argument("--max-target-len", type=int, default=256)
    parser.add_argument("--seed", type=int, default=42)

    parser.add_argument("--fp16", action="store_true")
    parser.add_argument("--bf16", action="store_true")
    parser.add_argument("--gradient-checkpointing", action="store_true")
    parser.add_argument("--protect-placeholders", action="store_true")

    # LoRA options
    parser.add_argument("--use-lora", action="store_true")
    parser.add_argument("--lora-r", type=int, default=16)
    parser.add_argument("--lora-alpha", type=int, default=32)
    parser.add_argument("--lora-dropout", type=float, default=0.05)
    parser.add_argument(
        "--lora-target-modules",
        default="q_proj,k_proj,v_proj,out_proj",
        help="Comma-separated attention module names for LoRA.",
    )
    parser.add_argument("--merge-lora", action="store_true", default=True)

    parser.add_argument("--allow-noncommercial", action="store_true")
    parser.add_argument("--dry-run", action="store_true", help="Validate config & data without training.")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    check_model_license(args.model_name, args.allow_noncommercial)

    train_rows = load_jsonl_pairs(args.train_file, apply_protection=args.protect_placeholders)
    valid_rows = load_jsonl_pairs(args.valid_file, apply_protection=args.protect_placeholders)
    if not train_rows or not valid_rows:
        raise SystemExit("Training and validation files must each contain at least 1 valid pair.")

    if args.dry_run:
        print(
            f"[dry-run] model={args.model_name} pair={args.src_lang}->{args.tgt_lang} "
            f"train={len(train_rows)} valid={len(valid_rows)} lora={args.use_lora}"
        )
        return 0

    import torch
    from datasets import Dataset
    from transformers import (
        AutoModelForSeq2SeqLM,
        AutoTokenizer,
        DataCollatorForSeq2Seq,
        Seq2SeqTrainer,
        Seq2SeqTrainingArguments,
    )

    is_nllb = "nllb" in args.model_name.lower()
    tokenizer_kwargs: dict[str, Any] = {}
    if is_nllb:
        tokenizer_kwargs["src_lang"] = NLLB_LANG_MAP.get(args.src_lang, args.src_lang)
        tokenizer_kwargs["tgt_lang"] = NLLB_LANG_MAP.get(args.tgt_lang, args.tgt_lang)

    tokenizer = AutoTokenizer.from_pretrained(args.model_name, **tokenizer_kwargs)
    model = AutoModelForSeq2SeqLM.from_pretrained(args.model_name)

    if args.use_lora:
        from peft import LoraConfig, TaskType, get_peft_model

        target_modules = [m.strip() for m in args.lora_target_modules.split(",") if m.strip()]
        lora_cfg = LoraConfig(
            task_type=TaskType.SEQ_2_SEQ_LM,
            r=args.lora_r,
            lora_alpha=args.lora_alpha,
            lora_dropout=args.lora_dropout,
            target_modules=target_modules,
        )
        model = get_peft_model(model, lora_cfg)
        model.print_trainable_parameters()

    def tokenize_batch(batch: dict[str, list[str]]) -> dict[str, Any]:
        model_inputs = tokenizer(
            batch["source"],
            max_length=args.max_source_len,
            truncation=True,
        )
        labels = tokenizer(
            text_target=batch["target"],
            max_length=args.max_target_len,
            truncation=True,
        )
        model_inputs["labels"] = labels["input_ids"]
        return model_inputs

    train_ds = Dataset.from_list(train_rows).map(tokenize_batch, batched=True, remove_columns=["source", "target"])
    valid_ds = Dataset.from_list(valid_rows).map(tokenize_batch, batched=True, remove_columns=["source", "target"])

    args.output_dir.mkdir(parents=True, exist_ok=True)
    training_args = Seq2SeqTrainingArguments(
        output_dir=str(args.output_dir),
        num_train_epochs=args.epochs,
        per_device_train_batch_size=args.batch_size,
        per_device_eval_batch_size=args.eval_batch_size,
        gradient_accumulation_steps=args.grad_accum,
        learning_rate=args.lr,
        warmup_ratio=args.warmup_ratio,
        eval_strategy="epoch",
        save_strategy="epoch",
        save_total_limit=2,
        load_best_model_at_end=True,
        predict_with_generate=False,
        fp16=bool(args.fp16 and torch.cuda.is_available()),
        bf16=bool(args.bf16 and torch.cuda.is_available()),
        gradient_checkpointing=args.gradient_checkpointing,
        seed=args.seed,
        report_to="none",
    )

    collator = DataCollatorForSeq2Seq(tokenizer=tokenizer, model=model)
    trainer = Seq2SeqTrainer(
        model=model,
        args=training_args,
        train_dataset=train_ds,
        eval_dataset=valid_ds,
        processing_class=tokenizer,
        data_collator=collator,
    )

    trainer.train()

    if args.use_lora and args.merge_lora:
        adapter_dir = args.output_dir / "lora_adapter"
        model.save_pretrained(str(adapter_dir))
        merged = model.merge_and_unload()
        merged.save_pretrained(str(args.output_dir))
    else:
        trainer.save_model(str(args.output_dir))

    tokenizer.save_pretrained(str(args.output_dir))
    print(f"Training complete. Model and tokenizer saved to {args.output_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
