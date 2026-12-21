"""Unit tests for patent dictionaries, manifest integrity, lookup, and IPC matching."""

from __future__ import annotations

import json
from pathlib import Path
import sys
import unittest

DICTIONARIES_DIR = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = DICTIONARIES_DIR / "scripts"
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import validate_dictionaries as vd  # noqa: E402


def _load_json(filename: str) -> dict:
    return json.loads((DICTIONARIES_DIR / filename).read_text(encoding="utf-8"))


def lookup_glossary(glossary: dict, term: str, lang: str = "en") -> list[dict]:
    needle = term.strip().lower()
    matches: list[dict] = []
    variants_key = "enVariants" if lang == "en" else "ruVariants"
    for entry in glossary["entries"]:
        primary = entry[lang].lower()
        variants = [v.lower() for v in entry.get(variants_key, [])]
        if needle == primary or needle in variants:
            matches.append(entry)
    return matches


def expand_synonyms(synonyms_doc: dict, term: str) -> list[str]:
    needle = term.strip().lower()
    expanded: list[str] = []
    seen: set[str] = set()
    for group in synonyms_doc["groups"]:
        lower_terms = [t.lower() for t in group["terms"]]
        if needle == group["canonical"].lower() or needle in lower_terms:
            for item in group["terms"]:
                low = item.lower()
                if low not in seen:
                    seen.add(low)
                    expanded.append(low)
    return expanded


def match_ipc_codes(ipc_doc: dict, query: str, top_k: int = 5) -> list[tuple[str, int]]:
    q_lower = query.lower()
    scored: list[tuple[str, int]] = []
    for entry in ipc_doc["entries"]:
        score = 0
        for kw in entry["keywordsEn"] + entry["keywordsRu"]:
            if kw.lower() in q_lower:
                score += 2 if entry["level"] == "subclass" else 1
        if score > 0:
            scored.append((entry["code"], score))
    scored.sort(key=lambda item: (-item[1], item[0]))
    return scored[:top_k]


class TestPatentDictionaries(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.glossary = _load_json("patent_glossary_ru_en.json")
        cls.synonyms_en = _load_json("synonyms_en.json")
        cls.synonyms_ru = _load_json("synonyms_ru.json")
        cls.ipc_index = _load_json("ipc_cpc_index.json")

    def test_glossary_schema_counts_and_domains(self) -> None:
        count = vd.validate_glossary(DICTIONARIES_DIR / "patent_glossary_ru_en.json")
        self.assertGreaterEqual(count, 150)
        domains = {entry["domain"] for entry in self.glossary["entries"]}
        expected_domains = {
            "legal",
            "structural",
            "mechanics",
            "electronics",
            "it_software",
            "chemistry",
            "biotech",
            "optics",
        }
        self.assertTrue(expected_domains.issubset(domains))

    def test_glossary_required_core_terms_lookup(self) -> None:
        core_pairs = [
            ("apparatus", "устройство"),
            ("method", "способ"),
            ("claims", "формула изобретения"),
            ("embodiment", "вариант осуществления"),
            ("comprising", "содержащий"),
            ("prior art", "уровень техники"),
        ]
        for en_term, ru_term in core_pairs:
            en_hits = lookup_glossary(self.glossary, en_term, lang="en")
            self.assertTrue(any(h["ru"] == ru_term for h in en_hits), f"Missing EN->RU for {en_term}")
            ru_hits = lookup_glossary(self.glossary, ru_term, lang="ru")
            self.assertTrue(any(h["en"] == en_term for h in ru_hits), f"Missing RU->EN for {ru_term}")

    def test_synonyms_schema_and_query_expansion(self) -> None:
        en_count = vd.validate_synonyms(DICTIONARIES_DIR / "synonyms_en.json", "en")
        ru_count = vd.validate_synonyms(DICTIONARIES_DIR / "synonyms_ru.json", "ru")
        self.assertGreaterEqual(en_count, 30)
        self.assertGreaterEqual(ru_count, 30)

        en_expanded = expand_synonyms(self.synonyms_en, "apparatus")
        self.assertIn("device", en_expanded)
        self.assertIn("unit", en_expanded)

        ru_expanded = expand_synonyms(self.synonyms_ru, "способ")
        self.assertIn("метод", ru_expanded)
        self.assertIn("процесс", ru_expanded)

    def test_ipc_cpc_index_sections_and_hierarchy(self) -> None:
        count = vd.validate_ipc_index(DICTIONARIES_DIR / "ipc_cpc_index.json")
        self.assertGreaterEqual(count, 100)
        sections = {e["code"] for e in self.ipc_index["entries"] if e["level"] == "section"}
        self.assertEqual(sections, {"A", "B", "C", "D", "E", "F", "G", "H"})

    def test_ipc_keyword_matching_en_and_ru(self) -> None:
        battery_hits = [code for code, _ in match_ipc_codes(self.ipc_index, "lithium-ion battery electrolyte cathode")]
        self.assertIn("H01M", battery_hits)

        ai_hits = [code for code, _ in match_ipc_codes(self.ipc_index, "нейронная сеть машинное обучение")]
        self.assertIn("G06N", ai_hits)

        biotech_hits = [code for code, _ in match_ipc_codes(self.ipc_index, "моноклональное антитело белок")]
        self.assertIn("C07K", biotech_hits)

        optics_hits = [code for code, _ in match_ipc_codes(self.ipc_index, "optical fiber waveguide lens")]
        self.assertIn("G02B", optics_hits)

    def test_manifest_integrity(self) -> None:
        manifest = vd.verify_manifest(DICTIONARIES_DIR / "manifest.json", DICTIONARIES_DIR)
        self.assertEqual(manifest["totals"]["dictionaryCount"], 4)
        for info in manifest["dictionaries"].values():
            file_path = DICTIONARIES_DIR / info["file"]
            self.assertEqual(info["sha256"], vd.compute_sha256(file_path))
            self.assertEqual(info["byteSize"], file_path.stat().st_size)

    def test_cli_check_mode_succeeds(self) -> None:
        exit_code = vd.main(["--check", "--dir", str(DICTIONARIES_DIR)])
        self.assertEqual(exit_code, 0)


if __name__ == "__main__":
    unittest.main()
