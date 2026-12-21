"""Export fine-tuned seq2seq models to CTranslate2 int8 language packs with SHA-256 manifest."""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import tempfile
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

TOKENIZER_FILENAMES = (
    "source.spm",
    "target.spm",
    "sentencepiece.bpe.model",
    "spiece.model",
    "tokenizer.json",
    "tokenizer_config.json",
    "special_tokens_map.json",
    "vocab.json",
    "added_tokens.json",
)


def compute_sha256(path: Path) -> str:
    """Compute hex SHA-256 digest of a file using 1 MiB chunks."""
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(1024 * 1024)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def collect_file_entries(root_dir: Path, exclude_names: set[str] | None = None) -> list[dict[str, Any]]:
    """Return sorted relative file metadata (path, sizeBytes, sha256) under root_dir."""
    excluded = exclude_names or set()
    entries: list[dict[str, Any]] = []
    for file_path in sorted(p for p in root_dir.rglob("*") if p.is_file()):
        rel = file_path.relative_to(root_dir).as_posix()
        if rel in excluded or file_path.name in excluded:
            continue
        entries.append(
            {
                "path": rel,
                "sizeBytes": file_path.stat().st_size,
                "sha256": compute_sha256(file_path),
            }
        )
    return entries


def build_manifest(
    pack_dir: Path,
    *,
    src_lang: str,
    tgt_lang: str,
    version: str,
    base_model: str,
    license_name: str,
    quantization: str = "int8",
    commercial_allowed: bool | None = None,
    beam_size: int = 4,
    max_decoding_length: int = 256,
    ctranslate2_min_version: str = "4.4.0",
) -> dict[str, Any]:
    """Build a versioned manifest.json dictionary for a staged language pack directory."""
    if commercial_allowed is None:
        lic_low = license_name.lower()
        commercial_allowed = not ("nc" in lic_low and "cc-by-nc" in lic_low)

    pack_id = f"patent-translator-{src_lang.lower()}-{tgt_lang.lower()}"
    files = collect_file_entries(pack_dir, exclude_names={"manifest.json"})
    total_size = sum(int(f["sizeBytes"]) for f in files)

    return {
        "schemaVersion": 1,
        "packId": pack_id,
        "srcLang": src_lang.lower(),
        "tgtLang": tgt_lang.lower(),
        "version": version,
        "baseModel": base_model,
        "license": license_name,
        "commercialAllowed": bool(commercial_allowed),
        "quantization": quantization,
        "createdAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat(),
        "totalUncompressedBytes": total_size,
        "files": files,
        "runtime": {
            "engine": "ctranslate2",
            "ctranslate2MinVersion": ctranslate2_min_version,
            "beamSize": beam_size,
            "maxDecodingLength": max_decoding_length,
            "placeholderFormat": "[[PT0001]]",
        },
    }


def package_language_pack(
    ct2_dir: Path,
    output_dir: Path,
    *,
    src_lang: str,
    tgt_lang: str,
    version: str,
    base_model: str,
    license_name: str,
    quantization: str = "int8",
    tokenizer_dir: Path | None = None,
    glossary_path: Path | None = None,
    commercial_allowed: bool | None = None,
) -> tuple[Path, Path, dict[str, Any]]:
    """Stage ct2_model + tokenizer + manifest.json and create a deterministic zip pack.

    Returns ``(zip_path, manifest_path, manifest_dict)``.
    """
    if not ct2_dir.is_dir():
        raise FileNotFoundError(f"CTranslate2 directory does not exist: {ct2_dir}")

    output_dir.mkdir(parents=True, exist_ok=True)
    pack_id = f"patent-translator-{src_lang.lower()}-{tgt_lang.lower()}"
    pack_slug = f"{pack_id}-{version}"

    with tempfile.TemporaryDirectory() as tmp_root:
        stage_dir = Path(tmp_root) / pack_slug
        stage_ct2 = stage_dir / "ct2_model"
        shutil.copytree(ct2_dir, stage_ct2)

        if tokenizer_dir and tokenizer_dir.is_dir():
            stage_tok = stage_dir / "tokenizer"
            stage_tok.mkdir(parents=True, exist_ok=True)
            copied_any = False
            for fname in TOKENIZER_FILENAMES:
                src_file = tokenizer_dir / fname
                if src_file.is_file():
                    shutil.copy2(src_file, stage_tok / fname)
                    copied_any = True
            if not copied_any:
                # Copy all non-weight files as fallback if custom tokenizer filenames exist.
                for item in tokenizer_dir.iterdir():
                    if item.is_file() and item.suffix not in {".bin", ".safetensors", ".pt"}:
                        shutil.copy2(item, stage_tok / item.name)

        if glossary_path and glossary_path.is_file():
            shutil.copy2(glossary_path, stage_dir / "glossary.json")

        manifest = build_manifest(
            stage_dir,
            src_lang=src_lang,
            tgt_lang=tgt_lang,
            version=version,
            base_model=base_model,
            license_name=license_name,
            quantization=quantization,
            commercial_allowed=commercial_allowed,
        )
        internal_manifest = stage_dir / "manifest.json"
        internal_manifest.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")

        zip_path = output_dir / f"{pack_slug}.zip"
        with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            for file_path in sorted(p for p in stage_dir.rglob("*") if p.is_file()):
                arcname = f"{pack_slug}/{file_path.relative_to(stage_dir).as_posix()}"
                zf.write(file_path, arcname=arcname)

        manifest["archive"] = {
            "filename": zip_path.name,
            "sizeBytes": zip_path.stat().st_size,
            "sha256": compute_sha256(zip_path),
        }
        manifest_out = output_dir / f"{pack_slug}.manifest.json"
        manifest_out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")

        # Also write an index manifest.json in output_dir for quick inspection.
        (output_dir / "manifest.json").write_text(
            json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8"
        )

    return zip_path, manifest_out, manifest


def convert_hf_to_ctranslate2(
    model_dir: Path,
    ct2_out_dir: Path,
    *,
    quantization: str = "int8",
    force: bool = True,
) -> None:
    """Convert a HuggingFace Transformers Seq2Seq model directory to CTranslate2 format."""
    import ctranslate2

    converter = ctranslate2.converters.TransformersConverter(str(model_dir))
    converter.convert(str(ct2_out_dir), quantization=quantization, force=force)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Export HF model to CTranslate2 int8 language pack zip.")
    parser.add_argument("--model-dir", type=Path, help="HuggingFace fine-tuned model + tokenizer dir.")
    parser.add_argument("--ct2-dir", type=Path, help="Pre-converted CTranslate2 dir (skips conversion).")
    parser.add_argument("--tokenizer-dir", type=Path, help="Tokenizer dir (defaults to --model-dir).")
    parser.add_argument("--output-dir", required=True, type=Path, help="Output directory for zip & manifest.")
    parser.add_argument("--src-lang", default="en")
    parser.add_argument("--tgt-lang", default="ru")
    parser.add_argument("--version", default="0.1.0")
    parser.add_argument("--quantization", default="int8", choices=["int8", "int8_float16", "float16", "float32"])
    parser.add_argument("--base-model", default="Helsinki-NLP/opus-mt-en-ru")
    parser.add_argument("--license", default="CC-BY-4.0")
    parser.add_argument("--glossary", type=Path, help="Optional glossary JSON file to bundle in pack.")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    if args.ct2_dir:
        zip_path, manifest_path, manifest = package_language_pack(
            args.ct2_dir,
            args.output_dir,
            src_lang=args.src_lang,
            tgt_lang=args.tgt_lang,
            version=args.version,
            base_model=args.base_model,
            license_name=args.license,
            quantization=args.quantization,
            tokenizer_dir=args.tokenizer_dir or args.model_dir,
            glossary_path=args.glossary,
        )
    elif args.model_dir:
        with tempfile.TemporaryDirectory() as tmp:
            ct2_tmp = Path(tmp) / "ct2_model"
            convert_hf_to_ctranslate2(args.model_dir, ct2_tmp, quantization=args.quantization)
            zip_path, manifest_path, manifest = package_language_pack(
                ct2_tmp,
                args.output_dir,
                src_lang=args.src_lang,
                tgt_lang=args.tgt_lang,
                version=args.version,
                base_model=args.base_model,
                license_name=args.license,
                quantization=args.quantization,
                tokenizer_dir=args.tokenizer_dir or args.model_dir,
                glossary_path=args.glossary,
            )
    else:
        raise SystemExit("Provide either --model-dir or --ct2-dir.")

    print(
        f"Exported {zip_path} ({manifest['archive']['sizeBytes']} bytes, "
        f"sha256={manifest['archive']['sha256'][:12]}...) and {manifest_path}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
