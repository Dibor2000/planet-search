"""Corpus collection and license-audited ingestion for the offline patent translator.

Supports:
1. Local parallel text files (--src-file + --tgt-file)
2. Pre-aligned JSONL files (--jsonl)
3. Patent family dumps (--family-jsonl) grouped by family_id across languages
4. HuggingFace Datasets (--hf-dataset) with explicit commercial license gating

Every output JSONL record carries provenance and licensing metadata:
{
  "src_lang": "en",
  "tgt_lang": "ru",
  "source": "...",
  "target": "...",
  "section": "abstract",
  "family_id": "FAM-123",
  "source_name": "google_patents_public_data",
  "license": "public_domain",
  "commercial_allowed": true
}
"""

from __future__ import annotations

import argparse
import json
from collections import defaultdict
from pathlib import Path
from typing import Any, Iterable

# Known license classifications for common MT datasets/corpora.
KNOWN_NONCOMMERCIAL_SOURCES = {
    "wipo_coppa",
    "coppa",
    "nllb",
    "cc-by-nc",
    "cc-by-nc-4.0",
}


def is_commercial_allowed(license_name: str, source_name: str) -> bool:
    """Return False if license or source name is known to restrict commercial use."""
    lic = license_name.strip().lower()
    src = source_name.strip().lower()
    if "nc" in lic and ("cc-by-nc" in lic or "noncommercial" in lic or "non-commercial" in lic):
        return False
    if "research" in lic and "only" in lic:
        return False
    if src in KNOWN_NONCOMMERCIAL_SOURCES:
        return False
    return True


def collect_parallel_files(
    src_file: Path,
    tgt_file: Path,
    src_lang: str,
    tgt_lang: str,
    source_name: str,
    license_name: str,
    section: str = "general",
) -> Iterable[dict[str, Any]]:
    """Yield aligned records from line-paired source and target text files."""
    commercial = is_commercial_allowed(license_name, source_name)
    with src_file.open("r", encoding="utf-8") as sf, tgt_file.open("r", encoding="utf-8") as tf:
        for idx, (s_line, t_line) in enumerate(zip(sf, tf), start=1):
            src_text = s_line.strip()
            tgt_text = t_line.strip()
            if not src_text or not tgt_text:
                continue
            yield {
                "id": f"{source_name}:{idx}",
                "src_lang": src_lang,
                "tgt_lang": tgt_lang,
                "source": src_text,
                "target": tgt_text,
                "section": section,
                "family_id": None,
                "source_name": source_name,
                "license": license_name,
                "commercial_allowed": commercial,
            }


def collect_patent_families(
    family_jsonl: Path,
    src_lang: str,
    tgt_lang: str,
    source_name: str,
    license_name: str,
    sections: tuple[str, ...] = ("title", "abstract"),
) -> Iterable[dict[str, Any]]:
    """Align patent texts sharing the same family_id across src_lang and tgt_lang."""
    commercial = is_commercial_allowed(license_name, source_name)
    by_family: dict[str, dict[str, list[dict[str, Any]]]] = defaultdict(
        lambda: defaultdict(list)
    )

    with family_jsonl.open("r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            rec = json.loads(line)
            fam = rec.get("family_id")
            lang = str(rec.get("language", "")).lower()
            if not fam or lang not in {src_lang.lower(), tgt_lang.lower()}:
                continue
            by_family[str(fam)][lang].append(rec)

    for fam_id, lang_map in by_family.items():
        src_docs = lang_map.get(src_lang.lower(), [])
        tgt_docs = lang_map.get(tgt_lang.lower(), [])
        if not src_docs or not tgt_docs:
            continue
        # Pair first available canonical member per language for each requested section.
        src_doc = src_docs[0]
        tgt_doc = tgt_docs[0]
        for section in sections:
            src_val = str(src_doc.get(section) or "").strip()
            tgt_val = str(tgt_doc.get(section) or "").strip()
            if not src_val or not tgt_val:
                continue
            yield {
                "id": f"{fam_id}:{section}",
                "src_lang": src_lang,
                "tgt_lang": tgt_lang,
                "source": src_val,
                "target": tgt_val,
                "section": section,
                "family_id": fam_id,
                "source_name": source_name,
                "license": license_name,
                "commercial_allowed": commercial,
            }


def collect_jsonl(
    jsonl_path: Path,
    src_lang: str,
    tgt_lang: str,
    default_source: str,
    default_license: str,
) -> Iterable[dict[str, Any]]:
    """Normalize an existing JSONL parallel corpus into canonical schema."""
    with jsonl_path.open("r", encoding="utf-8") as fh:
        for idx, line in enumerate(fh, start=1):
            line = line.strip()
            if not line:
                continue
            rec = json.loads(line)
            src_text = str(rec.get("source") or rec.get(src_lang) or "").strip()
            tgt_text = str(rec.get("target") or rec.get(tgt_lang) or "").strip()
            if not src_text or not tgt_text:
                continue
            src_name = str(rec.get("source_name") or default_source)
            lic_name = str(rec.get("license") or default_license)
            commercial = rec.get("commercial_allowed")
            if commercial is None:
                commercial = is_commercial_allowed(lic_name, src_name)
            yield {
                "id": rec.get("id") or f"{src_name}:{idx}",
                "src_lang": rec.get("src_lang") or src_lang,
                "tgt_lang": rec.get("tgt_lang") or tgt_lang,
                "source": src_text,
                "target": tgt_text,
                "section": rec.get("section") or "general",
                "family_id": rec.get("family_id"),
                "source_name": src_name,
                "license": lic_name,
                "commercial_allowed": bool(commercial),
            }


def collect_hf_dataset(
    dataset_name: str,
    config_name: str | None,
    split: str,
    src_lang: str,
    tgt_lang: str,
    license_name: str,
    max_samples: int | None = None,
) -> Iterable[dict[str, Any]]:
    """Stream parallel records from HuggingFace Datasets."""
    from datasets import load_dataset  # Lazy import so unit tests stay lightweight.

    commercial = is_commercial_allowed(license_name, dataset_name)
    ds = load_dataset(dataset_name, config_name, split=split, streaming=True)
    for idx, row in enumerate(ds, start=1):
        if max_samples is not None and idx > max_samples:
            break
        translation = row.get("translation") if isinstance(row, dict) else None
        if isinstance(translation, dict):
            src_text = str(translation.get(src_lang, "")).strip()
            tgt_text = str(translation.get(tgt_lang, "")).strip()
        else:
            src_text = str(row.get(src_lang) or row.get("source") or "").strip()
            tgt_text = str(row.get(tgt_lang) or row.get("target") or "").strip()
        if not src_text or not tgt_text:
            continue
        yield {
            "id": f"{dataset_name}:{idx}",
            "src_lang": src_lang,
            "tgt_lang": tgt_lang,
            "source": src_text,
            "target": tgt_text,
            "section": "general",
            "family_id": None,
            "source_name": dataset_name,
            "license": license_name,
            "commercial_allowed": commercial,
        }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Collect and license-audit parallel patent corpora.")
    parser.add_argument("--src-lang", default="en", help="Source ISO-639-1 language code.")
    parser.add_argument("--tgt-lang", default="ru", help="Target ISO-639-1 language code.")
    parser.add_argument("--output", required=True, type=Path, help="Output JSONL path.")

    # Input sources (choose one)
    parser.add_argument("--src-file", type=Path, help="Line-aligned source text file.")
    parser.add_argument("--tgt-file", type=Path, help="Line-aligned target text file.")
    parser.add_argument("--jsonl", type=Path, help="Pre-aligned JSONL corpus.")
    parser.add_argument("--family-jsonl", type=Path, help="Patent metadata JSONL with family_id.")
    parser.add_argument("--hf-dataset", help="HuggingFace dataset identifier (e.g. opus100).")
    parser.add_argument("--hf-config", default=None, help="HuggingFace dataset config (e.g. en-ru).")
    parser.add_argument("--hf-split", default="train", help="HuggingFace dataset split.")
    parser.add_argument("--max-samples", type=int, default=None, help="Optional cap on collected pairs.")

    parser.add_argument("--source-name", default="custom_patent_corpus", help="Provenance label.")
    parser.add_argument("--license", default="public_domain", help="Dataset license identifier.")
    parser.add_argument("--section", default="general", help="Default section tag for plain text.")
    parser.add_argument(
        "--allow-noncommercial",
        action="store_true",
        help="Explicitly allow non-commercial datasets (e.g. WIPO COPPA research tier).",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    if args.src_file and args.tgt_file:
        records = collect_parallel_files(
            args.src_file,
            args.tgt_file,
            args.src_lang,
            args.tgt_lang,
            args.source_name,
            args.license,
            section=args.section,
        )
    elif args.family_jsonl:
        records = collect_patent_families(
            args.family_jsonl,
            args.src_lang,
            args.tgt_lang,
            args.source_name,
            args.license,
        )
    elif args.jsonl:
        records = collect_jsonl(
            args.jsonl,
            args.src_lang,
            args.tgt_lang,
            args.source_name,
            args.license,
        )
    elif args.hf_dataset:
        records = collect_hf_dataset(
            args.hf_dataset,
            args.hf_config,
            args.hf_split,
            args.src_lang,
            args.tgt_lang,
            args.license,
            max_samples=args.max_samples,
        )
    else:
        raise SystemExit(
            "Provide one input source: (--src-file & --tgt-file), --family-jsonl, --jsonl, or --hf-dataset."
        )

    args.output.parent.mkdir(parents=True, exist_ok=True)
    written = 0
    skipped_nc = 0
    with args.output.open("w", encoding="utf-8") as out:
        for rec in records:
            if not rec["commercial_allowed"] and not args.allow_noncommercial:
                skipped_nc += 1
                continue
            out.write(json.dumps(rec, ensure_ascii=False) + "\n")
            written += 1
            if args.max_samples is not None and written >= args.max_samples:
                break

    print(
        f"Collected {written} pairs ({args.src_lang}->{args.tgt_lang}) into {args.output} "
        f"[skipped_noncommercial={skipped_nc}]"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
