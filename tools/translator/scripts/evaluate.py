"""Evaluate patent translation quality (BLEU, chrF++, placeholder fidelity, glossary adherence)."""

from __future__ import annotations

import argparse
import json
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

_ROOT = Path(__file__).resolve().parents[1]
if str(_ROOT) not in sys.path:
    sys.path.insert(0, str(_ROOT))

from src.text_protection import (  # noqa: E402
    GlossaryEntry,
    enforce_glossary,
    load_glossary,
    protect_text,
    restore_text,
    verify_placeholders,
)


def load_benchmark(
    path: Path,
    src_lang: str | None = None,
    tgt_lang: str | None = None,
) -> list[dict[str, Any]]:
    """Load benchmark JSONL records, optionally filtering by language pair."""
    records: list[dict[str, Any]] = []
    with path.open("r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            rec = json.loads(line)
            if src_lang and str(rec.get("src_lang", "")).lower() != src_lang.lower():
                continue
            if tgt_lang and str(rec.get("tgt_lang", "")).lower() != tgt_lang.lower():
                continue
            records.append(rec)
    return records


def compute_sacrebleu_metrics(hypotheses: list[str], references: list[str]) -> dict[str, float]:
    """Compute corpus BLEU and chrF++ using sacrebleu."""
    import sacrebleu

    bleu = sacrebleu.corpus_bleu(hypotheses, [references])
    chrf = sacrebleu.corpus_chrf(hypotheses, [references], word_order=2)
    return {
        "bleu": round(float(bleu.score), 3),
        "chrf_pp": round(float(chrf.score), 3),
    }


def evaluate_predictions(
    records: list[dict[str, Any]],
    predictions: list[str],
    glossary: list[GlossaryEntry] | None = None,
) -> dict[str, Any]:
    """Compute aggregate & per-domain/section metrics over benchmark pairs."""
    if len(records) != len(predictions):
        raise ValueError(f"Mismatch: {len(records)} benchmark items vs {len(predictions)} predictions")

    refs = [str(r["reference"]) for r in records]
    overall = compute_sacrebleu_metrics(predictions, refs)

    # Placeholder & expected-token retention check
    expected_token_total = 0
    expected_token_hits = 0
    by_domain: dict[str, tuple[list[str], list[str]]] = defaultdict(lambda: ([], []))
    by_section: dict[str, tuple[list[str], list[str]]] = defaultdict(lambda: ([], []))

    glossary_checked = 0
    glossary_hits = 0

    for rec, pred in zip(records, predictions):
        dom = str(rec.get("domain", "general"))
        sec = str(rec.get("section", "general"))
        by_domain[dom][0].append(pred)
        by_domain[dom][1].append(str(rec["reference"]))
        by_section[sec][0].append(pred)
        by_section[sec][1].append(str(rec["reference"]))

        for tok in rec.get("protected_tokens", []):
            expected_token_total += 1
            if str(tok) in pred:
                expected_token_hits += 1

        if glossary:
            _, events = enforce_glossary(str(rec["source"]), pred, glossary)
            for ev in events:
                glossary_checked += 1
                if ev["status"] in {"present", "enforced"}:
                    glossary_hits += 1

    domain_scores = {
        dom: {"count": len(hyps), **compute_sacrebleu_metrics(hyps, rs)}
        for dom, (hyps, rs) in sorted(by_domain.items())
    }
    section_scores = {
        sec: {"count": len(hyps), **compute_sacrebleu_metrics(hyps, rs)}
        for sec, (hyps, rs) in sorted(by_section.items())
    }

    return {
        "count": len(records),
        **overall,
        "protected_token_retention": (
            round(expected_token_hits / expected_token_total, 4)
            if expected_token_total
            else 1.0
        ),
        "protected_tokens_checked": expected_token_total,
        "glossary_adherence": (
            round(glossary_hits / glossary_checked, 4) if glossary_checked else None
        ),
        "by_domain": domain_scores,
        "by_section": section_scores,
    }


def translate_with_hf(
    sources: list[str],
    model_path: str,
    *,
    beam_size: int = 4,
    max_length: int = 256,
    glossary: list[GlossaryEntry] | None = None,
) -> tuple[list[str], float]:
    """Translate source strings via HuggingFace Seq2Seq model with text protection."""
    import torch
    from transformers import AutoModelForSeq2SeqLM, AutoTokenizer

    tokenizer = AutoTokenizer.from_pretrained(model_path)
    model = AutoModelForSeq2SeqLM.from_pretrained(model_path)
    device = "cuda" if torch.cuda.is_available() else "cpu"
    model.to(device)
    model.eval()

    outputs: list[str] = []
    ph_total = 0
    ph_ok = 0

    for src in sources:
        prot = protect_text(src)
        inputs = tokenizer(prot.text, return_tensors="pt", truncation=True, max_length=max_length).to(device)
        with torch.no_grad():
            gen_ids = model.generate(**inputs, num_beams=beam_size, max_new_tokens=max_length)
        raw_out = tokenizer.decode(gen_ids[0], skip_special_tokens=True)
        report = verify_placeholders(raw_out, prot)
        ph_total += report.expected
        ph_ok += report.restored
        restored = restore_text(raw_out, prot)
        if glossary:
            restored, _ = enforce_glossary(src, restored, glossary)
        outputs.append(restored)

    survival = round(ph_ok / ph_total, 4) if ph_total else 1.0
    return outputs, survival


def translate_with_ct2(
    sources: list[str],
    ct2_dir: Path,
    tokenizer_dir: Path,
    *,
    beam_size: int = 4,
    max_length: int = 256,
    glossary: list[GlossaryEntry] | None = None,
) -> tuple[list[str], float]:
    """Translate source strings via CTranslate2 Translator with text protection."""
    import ctranslate2
    from transformers import AutoTokenizer

    tokenizer = AutoTokenizer.from_pretrained(str(tokenizer_dir))
    translator = ctranslate2.Translator(str(ct2_dir), device="cpu")

    protected_items = [protect_text(src) for src in sources]
    tokenized = [tokenizer.convert_ids_to_tokens(tokenizer.encode(p.text)) for p in protected_items]
    results = translator.translate_batch(tokenized, beam_size=beam_size, max_decoding_length=max_length)

    outputs: list[str] = []
    ph_total = 0
    ph_ok = 0
    for src, prot, res in zip(sources, protected_items, results):
        hyp_tokens = res.hypotheses[0]
        raw_out = tokenizer.decode(tokenizer.convert_tokens_to_ids(hyp_tokens), skip_special_tokens=True)
        report = verify_placeholders(raw_out, prot)
        ph_total += report.expected
        ph_ok += report.restored
        restored = restore_text(raw_out, prot)
        if glossary:
            restored, _ = enforce_glossary(src, restored, glossary)
        outputs.append(restored)

    survival = round(ph_ok / ph_total, 4) if ph_total else 1.0
    return outputs, survival


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Evaluate patent translation models with sacrebleu.")
    parser.add_argument("--benchmark", required=True, type=Path)
    parser.add_argument("--src-lang", default="en")
    parser.add_argument("--tgt-lang", default="ru")
    parser.add_argument("--predictions", type=Path, help="Pre-generated predictions (.txt or .jsonl).")
    parser.add_argument("--hf-model", help="HuggingFace model directory or repo ID.")
    parser.add_argument("--ct2-model", type=Path, help="CTranslate2 language pack or ct2_model dir.")
    parser.add_argument("--tokenizer-dir", type=Path, help="Tokenizer dir (defaults to pack/tokenizer).")
    parser.add_argument("--glossary", type=Path, help="Optional JSON glossary for post-enforcement.")
    parser.add_argument("--beam-size", type=int, default=4)
    parser.add_argument("--max-length", type=int, default=256)
    parser.add_argument("--report-out", type=Path, help="Optional JSON path to write evaluation report.")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    records = load_benchmark(args.benchmark, args.src_lang, args.tgt_lang)
    if not records:
        raise SystemExit(f"No benchmark records found for {args.src_lang}->{args.tgt_lang} in {args.benchmark}")

    glossary = load_glossary(args.glossary, args.src_lang, args.tgt_lang) if args.glossary else None
    sources = [str(r["source"]) for r in records]
    ph_survival: float | None = None

    if args.predictions:
        if args.predictions.suffix == ".jsonl":
            preds = [
                str(json.loads(line).get("prediction") or json.loads(line).get("translation", ""))
                for line in args.predictions.read_text(encoding="utf-8").splitlines()
                if line.strip()
            ]
        else:
            preds = [
                line.strip()
                for line in args.predictions.read_text(encoding="utf-8").splitlines()
                if line.strip()
            ]
    elif args.ct2_model:
        ct2_dir = args.ct2_model / "ct2_model" if (args.ct2_model / "ct2_model").is_dir() else args.ct2_model
        tok_dir = args.tokenizer_dir or (
            args.ct2_model / "tokenizer" if (args.ct2_model / "tokenizer").is_dir() else ct2_dir
        )
        preds, ph_survival = translate_with_ct2(
            sources, ct2_dir, tok_dir, beam_size=args.beam_size, max_length=args.max_length, glossary=glossary
        )
    elif args.hf_model:
        preds, ph_survival = translate_with_hf(
            sources, args.hf_model, beam_size=args.beam_size, max_length=args.max_length, glossary=glossary
        )
    else:
        raise SystemExit("Provide one of --predictions, --ct2-model, or --hf-model.")

    report = evaluate_predictions(records, preds, glossary=glossary)
    if ph_survival is not None:
        report["placeholder_survival_rate"] = ph_survival

    if args.report_out:
        args.report_out.parent.mkdir(parents=True, exist_ok=True)
        args.report_out.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")

    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
