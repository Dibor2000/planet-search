"""Clean, filter, deduplicate, and leak-free split parallel patent corpora."""

from __future__ import annotations

import argparse
import hashlib
import json
import random
import re
import unicodedata
from pathlib import Path
from typing import Any

_CONTROL_CHAR_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
_WHITESPACE_RE = re.compile(r"\s+")

_CYRILLIC_RE = re.compile(r"[\u0400-\u04FF]")
_LATIN_RE = re.compile(r"[A-Za-zÀ-ÖØ-öø-ÿ]")
_CJK_RE = re.compile(r"[\u4e00-\u9fff\u3040-\u30ff\uac00-\ud7af]")


def normalize_segment(text: str) -> str:
    """Apply Unicode NFC normalization and collapse redundant whitespace."""
    cleaned = unicodedata.normalize("NFC", text)
    cleaned = _CONTROL_CHAR_RE.sub(" ", cleaned)
    cleaned = _WHITESPACE_RE.sub(" ", cleaned).strip()
    return cleaned


def script_sanity_ok(text: str, lang: str, min_ratio: float = 0.25) -> bool:
    """Verify the segment contains expected script characters for its target language."""
    alpha_chars = [ch for ch in text if ch.isalpha()]
    if not alpha_chars:
        return False
    total = len(alpha_chars)
    code = lang.lower()
    if code in {"ru", "uk", "bg", "sr"}:
        hits = len(_CYRILLIC_RE.findall(text))
    elif code in {"en", "de", "fr", "es", "it", "pt"}:
        hits = len(_LATIN_RE.findall(text))
    elif code in {"zh", "ja", "ko"}:
        hits = len(_CJK_RE.findall(text))
    else:
        return True
    return (hits / total) >= min_ratio


def pair_passes_filters(
    source: str,
    target: str,
    src_lang: str,
    tgt_lang: str,
    *,
    min_chars: int = 8,
    max_chars: int = 2048,
    max_length_ratio: float = 3.0,
) -> tuple[bool, str]:
    """Check length, length ratio, non-identity, and script sanity."""
    if len(source) < min_chars or len(target) < min_chars:
        return False, "too_short"
    if len(source) > max_chars or len(target) > max_chars:
        return False, "too_long"
    if source.lower() == target.lower():
        return False, "identical_src_tgt"

    # CJK characters carry higher information density; relax char ratio when CJK is involved.
    ratio_limit = max_length_ratio * (2.0 if "zh" in {src_lang, tgt_lang} or "ja" in {src_lang, tgt_lang} else 1.0)
    shorter = max(1, min(len(source), len(target)))
    longer = max(len(source), len(target))
    if (longer / shorter) > ratio_limit:
        return False, "length_ratio"

    if not script_sanity_ok(source, src_lang):
        return False, "src_script"
    if not script_sanity_ok(target, tgt_lang):
        return False, "tgt_script"

    return True, "ok"


def clean_and_split_records(
    records: list[dict[str, Any]],
    src_lang: str,
    tgt_lang: str,
    *,
    valid_ratio: float = 0.05,
    test_ratio: float = 0.05,
    seed: int = 42,
    min_chars: int = 8,
    max_chars: int = 2048,
    max_length_ratio: float = 3.0,
) -> tuple[dict[str, list[dict[str, Any]]], dict[str, int]]:
    """Clean, deduplicate, and split records into train/valid/test without family_id leakage."""
    stats: dict[str, int] = {
        "input": len(records),
        "kept": 0,
        "dropped_duplicate": 0,
    }
    seen_hashes: set[str] = set()
    cleaned: list[dict[str, Any]] = []

    for rec in records:
        src = normalize_segment(str(rec.get("source", "")))
        tgt = normalize_segment(str(rec.get("target", "")))
        ok, reason = pair_passes_filters(
            src,
            tgt,
            src_lang,
            tgt_lang,
            min_chars=min_chars,
            max_chars=max_chars,
            max_length_ratio=max_length_ratio,
        )
        if not ok:
            key = f"dropped_{reason}"
            stats[key] = stats.get(key, 0) + 1
            continue

        pair_hash = hashlib.sha256(f"{src.lower()}\t{tgt.lower()}".encode("utf-8")).hexdigest()
        if pair_hash in seen_hashes:
            stats["dropped_duplicate"] += 1
            continue
        seen_hashes.add(pair_hash)

        updated = dict(rec)
        updated["source"] = src
        updated["target"] = tgt
        cleaned.append(updated)

    stats["kept"] = len(cleaned)

    # Group by family_id (or record index if no family_id) so family members stay in one split.
    groups: dict[str, list[dict[str, Any]]] = {}
    for idx, rec in enumerate(cleaned):
        group_key = str(rec.get("family_id") or f"__row_{idx}")
        groups.setdefault(group_key, []).append(rec)

    group_keys = list(groups.keys())
    rng = random.Random(seed)
    rng.shuffle(group_keys)

    total = len(cleaned)
    n_test = int(round(total * test_ratio))
    n_valid = int(round(total * valid_ratio))

    splits: dict[str, list[dict[str, Any]]] = {"train": [], "valid": [], "test": []}
    for gk in group_keys:
        bucket = groups[gk]
        if len(splits["test"]) < n_test:
            splits["test"].extend(bucket)
        elif len(splits["valid"]) < n_valid:
            splits["valid"].extend(bucket)
        else:
            splits["train"].extend(bucket)

    return splits, stats


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Clean, deduplicate, and split parallel patent JSONL.")
    parser.add_argument("--input", required=True, type=Path, help="Input JSONL from collect_corpus.py.")
    parser.add_argument("--output-dir", required=True, type=Path, help="Directory for train/valid/test JSONL.")
    parser.add_argument("--src-lang", default="en")
    parser.add_argument("--tgt-lang", default="ru")
    parser.add_argument("--valid-ratio", type=float, default=0.05)
    parser.add_argument("--test-ratio", type=float, default=0.05)
    parser.add_argument("--min-chars", type=int, default=8)
    parser.add_argument("--max-chars", type=int, default=2048)
    parser.add_argument("--max-length-ratio", type=float, default=3.0)
    parser.add_argument("--seed", type=int, default=42)
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    records: list[dict[str, Any]] = []
    with args.input.open("r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line:
                records.append(json.loads(line))

    splits, stats = clean_and_split_records(
        records,
        args.src_lang,
        args.tgt_lang,
        valid_ratio=args.valid_ratio,
        test_ratio=args.test_ratio,
        seed=args.seed,
        min_chars=args.min_chars,
        max_chars=args.max_chars,
        max_length_ratio=args.max_length_ratio,
    )

    args.output_dir.mkdir(parents=True, exist_ok=True)
    for split_name, rows in splits.items():
        out_path = args.output_dir / f"{split_name}.jsonl"
        with out_path.open("w", encoding="utf-8") as out:
            for row in rows:
                out.write(json.dumps(row, ensure_ascii=False) + "\n")

    summary_path = args.output_dir / "clean_stats.json"
    summary_path.write_text(json.dumps(stats, indent=2), encoding="utf-8")
    print(f"Cleaned {stats['input']} -> {stats['kept']} pairs. Splits written to {args.output_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
