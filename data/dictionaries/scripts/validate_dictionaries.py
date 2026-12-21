#!/usr/bin/env python3
"""Validate patent dictionary JSON files and generate or verify manifest.json."""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import sys
from typing import Any

DICTIONARIES_DIR = Path(__file__).resolve().parent.parent
MANIFEST_PATH = DICTIONARIES_DIR / "manifest.json"
SCHEMA_VERSION = "1.0.0"
MANIFEST_VERSION = "1.0.0"

SEMVER_RE = re.compile(r"^\d+\.\d+\.\d+$")
EXPECTED_IPC_SECTIONS = {"A", "B", "C", "D", "E", "F", "G", "H"}
MIN_GLOSSARY_ENTRIES = 150
MIN_IPC_ENTRIES = 100


class ValidationError(Exception):
    """Raised when dictionary validation fails."""


def _require_non_empty_str(obj: dict[str, Any], key: str, ctx: str) -> str:
    val = obj.get(key)
    if not isinstance(val, str) or not val.strip():
        raise ValidationError(f"{ctx}: '{key}' must be a non-empty string")
    return val


def _require_str_list(
    obj: dict[str, Any],
    key: str,
    ctx: str,
    *,
    allow_empty: bool = False,
) -> list[str]:
    val = obj.get(key)
    if not isinstance(val, list) or not all(isinstance(x, str) and x.strip() for x in val):
        raise ValidationError(f"{ctx}: '{key}' must be a list of non-empty strings")
    if not allow_empty and not val:
        raise ValidationError(f"{ctx}: '{key}' must not be empty")
    return val


def _validate_header(data: Any, expected_id: str, filename: str) -> dict[str, Any]:
    if not isinstance(data, dict):
        raise ValidationError(f"{filename}: root JSON value must be an object")

    schema_ver = _require_non_empty_str(data, "schemaVersion", filename)
    if not SEMVER_RE.match(schema_ver):
        raise ValidationError(f"{filename}: invalid schemaVersion '{schema_ver}'")

    version = _require_non_empty_str(data, "version", filename)
    if not SEMVER_RE.match(version):
        raise ValidationError(f"{filename}: invalid version '{version}'")

    dict_id = _require_non_empty_str(data, "dictionaryId", filename)
    if dict_id != expected_id:
        raise ValidationError(f"{filename}: expected dictionaryId '{expected_id}', got '{dict_id}'")

    _require_non_empty_str(data, "updatedAt", filename)
    return data


def validate_glossary(path: Path) -> int:
    data = _validate_header(
        json.loads(path.read_text(encoding="utf-8")),
        "patent_glossary_ru_en",
        path.name,
    )
    entries = data.get("entries")
    if not isinstance(entries, list):
        raise ValidationError(f"{path.name}: 'entries' must be a list")
    if len(entries) < MIN_GLOSSARY_ENTRIES:
        raise ValidationError(
            f"{path.name}: expected at least {MIN_GLOSSARY_ENTRIES} entries, found {len(entries)}"
        )

    seen_ids: set[str] = set()
    for idx, entry in enumerate(entries):
        ctx = f"{path.name} entries[{idx}]"
        if not isinstance(entry, dict):
            raise ValidationError(f"{ctx}: entry must be an object")
        entry_id = _require_non_empty_str(entry, "id", ctx)
        if entry_id in seen_ids:
            raise ValidationError(f"{ctx}: duplicate id '{entry_id}'")
        seen_ids.add(entry_id)

        _require_non_empty_str(entry, "en", ctx)
        _require_non_empty_str(entry, "ru", ctx)
        _require_non_empty_str(entry, "domain", ctx)
        _require_non_empty_str(entry, "pos", ctx)

        for opt_list in ("enVariants", "ruVariants", "ipcHints"):
            if opt_list in entry:
                _require_str_list(entry, opt_list, ctx, allow_empty=True)
        if "notes" in entry and not isinstance(entry["notes"], str):
            raise ValidationError(f"{ctx}: 'notes' must be a string")

    return len(entries)


def validate_synonyms(path: Path, expected_lang: str) -> int:
    expected_id = f"synonyms_{expected_lang}"
    data = _validate_header(
        json.loads(path.read_text(encoding="utf-8")),
        expected_id,
        path.name,
    )
    lang = _require_non_empty_str(data, "language", path.name)
    if lang != expected_lang:
        raise ValidationError(f"{path.name}: expected language '{expected_lang}', got '{lang}'")

    groups = data.get("groups")
    if not isinstance(groups, list) or not groups:
        raise ValidationError(f"{path.name}: 'groups' must be a non-empty list")

    seen_ids: set[str] = set()
    for idx, group in enumerate(groups):
        ctx = f"{path.name} groups[{idx}]"
        if not isinstance(group, dict):
            raise ValidationError(f"{ctx}: group must be an object")
        group_id = _require_non_empty_str(group, "id", ctx)
        if group_id in seen_ids:
            raise ValidationError(f"{ctx}: duplicate id '{group_id}'")
        seen_ids.add(group_id)

        _require_non_empty_str(group, "canonical", ctx)
        _require_non_empty_str(group, "domain", ctx)
        terms = _require_str_list(group, "terms", ctx)
        if len(terms) < 2:
            raise ValidationError(f"{ctx}: 'terms' must contain at least 2 terms")
        weight = group.get("weight")
        if not isinstance(weight, (int, float)) or weight <= 0:
            raise ValidationError(f"{ctx}: 'weight' must be a positive number")

    return len(groups)


def validate_ipc_index(path: Path) -> int:
    data = _validate_header(
        json.loads(path.read_text(encoding="utf-8")),
        "ipc_cpc_index",
        path.name,
    )
    entries = data.get("entries")
    if not isinstance(entries, list):
        raise ValidationError(f"{path.name}: 'entries' must be a list")
    if len(entries) < MIN_IPC_ENTRIES:
        raise ValidationError(
            f"{path.name}: expected at least {MIN_IPC_ENTRIES} entries, found {len(entries)}"
        )

    seen_ids: set[str] = set()
    seen_codes: set[str] = set()
    sections_found: set[str] = set()
    parents_to_check: list[tuple[str, str]] = []

    for idx, entry in enumerate(entries):
        ctx = f"{path.name} entries[{idx}]"
        if not isinstance(entry, dict):
            raise ValidationError(f"{ctx}: entry must be an object")

        entry_id = _require_non_empty_str(entry, "id", ctx)
        if entry_id in seen_ids:
            raise ValidationError(f"{ctx}: duplicate id '{entry_id}'")
        seen_ids.add(entry_id)

        code = _require_non_empty_str(entry, "code", ctx)
        if code in seen_codes:
            raise ValidationError(f"{ctx}: duplicate code '{code}'")
        seen_codes.add(code)

        level = _require_non_empty_str(entry, "level", ctx)
        if level not in {"section", "class", "subclass"}:
            raise ValidationError(f"{ctx}: invalid level '{level}'")

        section = _require_non_empty_str(entry, "section", ctx)
        if section not in EXPECTED_IPC_SECTIONS:
            raise ValidationError(f"{ctx}: invalid section '{section}'")

        parent_code = entry.get("parentCode")
        if level == "section":
            if parent_code is not None:
                raise ValidationError(f"{ctx}: section entry must have parentCode=null")
            sections_found.add(code)
        else:
            if not isinstance(parent_code, str) or not parent_code.strip():
                raise ValidationError(f"{ctx}: non-section entry must have non-empty parentCode")
            parents_to_check.append((ctx, parent_code))

        _require_non_empty_str(entry, "system", ctx)
        _require_non_empty_str(entry, "titleEn", ctx)
        _require_non_empty_str(entry, "titleRu", ctx)
        _require_str_list(entry, "keywordsEn", ctx)
        _require_str_list(entry, "keywordsRu", ctx)

    missing_sections = EXPECTED_IPC_SECTIONS - sections_found
    if missing_sections:
        raise ValidationError(f"{path.name}: missing IPC sections {sorted(missing_sections)}")

    for ctx, parent_code in parents_to_check:
        if parent_code not in seen_codes:
            raise ValidationError(f"{ctx}: parentCode '{parent_code}' not found in index")

    return len(entries)


def compute_sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build_manifest(dictionaries_dir: Path = DICTIONARIES_DIR) -> dict[str, Any]:
    specs = [
        ("patent_glossary_ru_en.json", lambda p: validate_glossary(p)),
        ("synonyms_en.json", lambda p: validate_synonyms(p, "en")),
        ("synonyms_ru.json", lambda p: validate_synonyms(p, "ru")),
        ("ipc_cpc_index.json", lambda p: validate_ipc_index(p)),
    ]

    records: dict[str, dict[str, Any]] = {}
    total_entries = 0

    for filename, validator in specs:
        file_path = dictionaries_dir / filename
        if not file_path.exists():
            raise ValidationError(f"Missing required dictionary file: {file_path}")
        count = validator(file_path)
        raw_json = json.loads(file_path.read_text(encoding="utf-8"))
        sha256 = compute_sha256(file_path)
        byte_size = file_path.stat().st_size

        dict_id = raw_json["dictionaryId"]
        records[dict_id] = {
            "id": dict_id,
            "file": filename,
            "version": raw_json["version"],
            "schemaVersion": raw_json["schemaVersion"],
            "updatedAt": raw_json["updatedAt"],
            "sha256": sha256,
            "byteSize": byte_size,
            "entryCount": count,
        }
        total_entries += count

    return {
        "schemaVersion": SCHEMA_VERSION,
        "version": MANIFEST_VERSION,
        "updatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "dictionaries": records,
        "totals": {
            "dictionaryCount": len(records),
            "entryCount": total_entries,
        },
    }


def verify_manifest(
    manifest_path: Path = MANIFEST_PATH,
    dictionaries_dir: Path = DICTIONARIES_DIR,
) -> dict[str, Any]:
    if not manifest_path.exists():
        raise ValidationError(f"Missing manifest file: {manifest_path}")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    expected = build_manifest(dictionaries_dir)

    if manifest.get("schemaVersion") != expected["schemaVersion"]:
        raise ValidationError("manifest.json schemaVersion mismatch")
    if manifest.get("dictionaries") != expected["dictionaries"]:
        raise ValidationError(
            "manifest.json dictionaries metadata/hashes do not match files on disk; "
            "re-run validate_dictionaries.py"
        )
    if manifest.get("totals") != expected["totals"]:
        raise ValidationError("manifest.json totals mismatch")
    return manifest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate patent dictionaries and update manifest.json.")
    parser.add_argument(
        "--check",
        action="store_true",
        help="Validate dictionaries and verify existing manifest.json without modifying it.",
    )
    parser.add_argument(
        "--dir",
        type=Path,
        default=DICTIONARIES_DIR,
        help="Path to dictionaries directory.",
    )
    args = parser.parse_args(argv)

    dictionaries_dir = args.dir.resolve()
    manifest_path = dictionaries_dir / "manifest.json"

    try:
        if args.check:
            manifest = verify_manifest(manifest_path, dictionaries_dir)
            mode = "checked"
        else:
            manifest = build_manifest(dictionaries_dir)
            manifest_path.write_text(
                json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
            )
            mode = "validated and updated"
    except (OSError, json.JSONDecodeError, ValidationError) as exc:
        print(f"VALIDATION FAILED: {exc}", file=sys.stderr)
        return 1

    print(
        f"OK ({mode}): {manifest['totals']['dictionaryCount']} dictionaries, "
        f"{manifest['totals']['entryCount']} total entries."
    )
    for dict_id, info in manifest["dictionaries"].items():
        print(
            f"  - {dict_id}: {info['entryCount']} entries, "
            f"{info['byteSize']} bytes, sha256={info['sha256'][:12]}..."
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
