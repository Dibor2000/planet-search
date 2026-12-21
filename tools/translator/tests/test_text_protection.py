"""Unit tests for patent text protection, glossary enforcement, benchmarks, and manifest export."""

from __future__ import annotations

import hashlib
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

TRANSLATOR_ROOT = Path(__file__).resolve().parents[1]
if str(TRANSLATOR_ROOT) not in sys.path:
    sys.path.insert(0, str(TRANSLATOR_ROOT))

from scripts.clean_align import clean_and_split_records  # noqa: E402
from scripts.collect_corpus import is_commercial_allowed  # noqa: E402
from scripts.export_ctranslate2 import package_language_pack  # noqa: E402
from scripts.train import check_model_license  # noqa: E402
from src.text_protection import (  # noqa: E402
    GlossaryEntry,
    enforce_glossary,
    load_glossary,
    protect_text,
    restore_text,
    segment_sentences,
    verify_placeholders,
)


class TestSentenceSegmentation(unittest.TestCase):
    def test_en_patent_abbreviations_and_claim_numbers(self) -> None:
        text = (
            "1. A hydraulic actuator shown in Fig. 2 comprises a piston (10), "
            "e.g. coated with SiO2 at 3.14 mm thickness. The housing (12) seals the chamber."
        )
        sents = segment_sentences(text, lang="en")
        self.assertEqual(len(sents), 2)
        self.assertTrue(sents[0].startswith("1. A hydraulic actuator"))
        self.assertTrue(sents[0].endswith("thickness."))
        self.assertEqual(sents[1], "The housing (12) seals the chamber.")

    def test_ru_patent_abbreviations_and_claim_numbers(self) -> None:
        text = (
            "1. Способ по п. 2, показанный на фиг. 1, т.е. без нагрева. "
            "Затем корпус (10) охлаждают."
        )
        sents = segment_sentences(text, lang="ru")
        self.assertEqual(len(sents), 2)
        self.assertTrue(sents[0].startswith("1. Способ по п. 2"))
        self.assertEqual(sents[1], "Затем корпус (10) охлаждают.")


class TestPlaceholderProtection(unittest.TestCase):
    def test_round_trip_claims_figures_numerals_chem_math(self) -> None:
        source = (
            "1. The cathode according to claims 1-3 comprises LiFePO4 and SiO2 "
            "inside housing (10) and sleeve 12a as shown in fig. 2, "
            "operated at 650-750 °C where R <= 0.35 and $S(q, d) = \\cos(\\theta)$."
        )
        protected = protect_text(source)
        self.assertGreaterEqual(len(protected.placeholders), 8)
        categories = {p.category for p in protected.placeholders}
        self.assertIn("claim_number", categories)
        self.assertIn("figure_ref", categories)
        self.assertIn("ref_numeral", categories)
        self.assertIn("chemical_formula", categories)
        self.assertIn("math_expr", categories)

        # No original sensitive tokens should remain exposed in masked text.
        self.assertNotIn("LiFePO4", protected.text)
        self.assertNotIn("fig. 2", protected.text)
        self.assertNotIn("(10)", protected.text)
        self.assertNotIn("650-750 °C", protected.text)

        report = verify_placeholders(protected.text, protected)
        self.assertTrue(report.is_valid)
        self.assertEqual(restore_text(protected.text, protected), source)

    def test_russian_fig_and_bare_numeral_protection(self) -> None:
        ru_text = "Клапан 10, показанный на фиг. 1, пропускает H2O и Ca(OH)2."
        prot = protect_text(ru_text)
        originals = [p.original for p in prot.placeholders]
        self.assertIn("10", originals)
        self.assertIn("фиг. 1", originals)
        self.assertIn("H2O", originals)
        self.assertIn("Ca(OH)2", originals)
        self.assertEqual(restore_text(prot.text, prot), ru_text)

        bare = protect_text("10")
        self.assertEqual(len(bare.placeholders), 1)
        self.assertEqual(bare.placeholders[0].original, "10")
        self.assertEqual(restore_text(bare.text, bare), "10")

    def test_no_false_positive_on_camelcase_words(self) -> None:
        text = "The PowerPoint module connects to GitHub via HTTPS."
        prot = protect_text(text)
        self.assertEqual(prot.placeholders, [])
        self.assertEqual(prot.text, text)

    def test_tolerant_placeholder_restoration_and_missing_detection(self) -> None:
        source = "Housing (10) uses NaCl in fig. 2."
        prot = protect_text(source)
        # Simulate NMT tokenizer spacing/lowercasing drift on placeholders.
        mutated = prot.text.replace("[[PT0001]]", "[ [ pt0001 ] ]")
        report_ok = verify_placeholders(mutated, prot)
        self.assertTrue(report_ok.is_valid)
        restored = restore_text(mutated, prot)
        self.assertIn("NaCl", restored)
        self.assertIn("(10)", restored)
        self.assertIn("fig. 2", restored)

        dropped = prot.text.replace("[[PT0001]]", "")
        report_bad = verify_placeholders(dropped, prot)
        self.assertFalse(report_bad.is_valid)
        self.assertEqual(report_bad.missing, ["[[PT0001]]"])


class TestGlossaryEnforcement(unittest.TestCase):
    def test_enforce_glossary_preserves_case_and_placeholders(self) -> None:
        entries = [
            GlossaryEntry(
                source="embodiment",
                target="вариант осуществления",
                aliases=("воплощение", "реализация"),
            ),
            GlossaryEntry(
                source="claim",
                target="пункт формулы",
                aliases=("претензия", "требование"),
            ),
        ]
        src = "In one embodiment, the device of claim 1 includes housing 10."
        raw_mt = "В одном воплощение устройство по претензия [[PT0001]] включает корпус [[PT0002]]."
        enforced, events = enforce_glossary(src, raw_mt, entries)
        self.assertIn("вариант осуществления", enforced)
        self.assertIn("пункт формулы", enforced)
        self.assertIn("[[PT0001]]", enforced)
        self.assertIn("[[PT0002]]", enforced)
        statuses = {ev["source"]: ev["status"] for ev in events}
        self.assertEqual(statuses["embodiment"], "enforced")
        self.assertEqual(statuses["claim"], "enforced")

    def test_load_glossary_both_schemas(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            p1 = Path(tmp) / "simple.json"
            p1.write_text(
                json.dumps([{"source": "prior art", "target": "уровень техники", "aliases": ["прошлый опыт"]}]),
                encoding="utf-8",
            )
            e1 = load_glossary(p1)
            self.assertEqual(len(e1), 1)
            self.assertEqual(e1[0].target, "уровень техники")

            p2 = Path(tmp) / "dict_schema.json"
            p2.write_text(
                json.dumps(
                    {
                        "entries": [
                            {
                                "en": "comprising",
                                "ru": "содержащий",
                                "ru_synonyms": ["включающий в себя"],
                                "domain": "legal",
                            }
                        ]
                    }
                ),
                encoding="utf-8",
            )
            e2 = load_glossary(p2, src_lang="en", tgt_lang="ru")
            self.assertEqual(len(e2), 1)
            self.assertEqual(e2[0].source, "comprising")
            self.assertEqual(e2[0].aliases, ("включающий в себя",))


class TestBenchmarkAndPipelineHelpers(unittest.TestCase):
    def test_benchmark_jsonl_validity_and_token_roundtrip(self) -> None:
        bench_path = TRANSLATOR_ROOT / "benchmarks" / "patent_eval_en_ru_sample.jsonl"
        self.assertTrue(bench_path.is_file())
        lines = [line.strip() for line in bench_path.read_text(encoding="utf-8").splitlines() if line.strip()]
        self.assertGreaterEqual(len(lines), 25)

        seen_ids: set[str] = set()
        pairs: set[tuple[str, str]] = set()
        domains: set[str] = set()
        for idx, line in enumerate(lines, start=1):
            rec = json.loads(line)
            for req in ("id", "src_lang", "tgt_lang", "domain", "section", "source", "reference"):
                self.assertIn(req, rec, f"Missing {req} on line {idx}")
                self.assertTrue(str(rec[req]).strip(), f"Empty {req} on line {idx}")
            self.assertNotIn(rec["id"], seen_ids)
            seen_ids.add(rec["id"])
            pairs.add((rec["src_lang"], rec["tgt_lang"]))
            domains.add(rec["domain"])

            prot = protect_text(rec["source"])
            self.assertEqual(restore_text(prot.text, prot), rec["source"])
            for tok in rec.get("protected_tokens", []):
                self.assertIn(tok, rec["source"])

        self.assertIn(("en", "ru"), pairs)
        self.assertIn(("ru", "en"), pairs)
        self.assertGreaterEqual(len(domains), 5)

    def test_license_gates_and_family_split(self) -> None:
        self.assertFalse(is_commercial_allowed("research-only", "wipo_coppa"))
        self.assertFalse(is_commercial_allowed("CC-BY-NC-4.0", "opus"))
        self.assertTrue(is_commercial_allowed("CC-BY-4.0", "opus-mt"))

        with self.assertRaises(PermissionError):
            check_model_license("facebook/nllb-200-distilled-600M", allow_noncommercial=False)
        check_model_license("facebook/nllb-200-distilled-600M", allow_noncommercial=True)
        check_model_license("Helsinki-NLP/opus-mt-en-ru", allow_noncommercial=False)

        records = [
            {"source": "Hydraulic piston assembly.", "target": "Гидравлический поршневой узел.", "family_id": "FAM1"},
            {"source": "Hydraulic piston assembly.", "target": "Гидравлический поршневой узел.", "family_id": "FAM1"},
            {"source": "Optical lens with coating.", "target": "Оптическая линза с покрытием.", "family_id": "FAM1"},
            {"source": "Lithium cathode powder.", "target": "Литиевый катодный порошок.", "family_id": "FAM2"},
            {"source": "Semiconductor gate oxide.", "target": "Оксид затвора полупроводника.", "family_id": "FAM3"},
        ]
        splits, stats = clean_and_split_records(records, "en", "ru", valid_ratio=0.25, test_ratio=0.25, seed=7)
        self.assertEqual(stats["dropped_duplicate"], 1)
        fam1_splits = {
            split_name
            for split_name, rows in splits.items()
            for r in rows
            if r.get("family_id") == "FAM1"
        }
        self.assertEqual(len(fam1_splits), 1)

    def test_manifest_and_zip_generation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            ct2_dir = root / "ct2_src"
            tok_dir = root / "tok_src"
            out_dir = root / "dist"
            ct2_dir.mkdir()
            tok_dir.mkdir()

            model_bytes = b"CT2_INT8_MOCK_MODEL_WEIGHTS"
            (ct2_dir / "model.bin").write_bytes(model_bytes)
            (ct2_dir / "config.json").write_text('{"model_type": "marian"}', encoding="utf-8")
            (tok_dir / "source.spm").write_bytes(b"SPM_SRC")
            (tok_dir / "target.spm").write_bytes(b"SPM_TGT")
            glossary_file = root / "glossary.json"
            glossary_file.write_text('[{"source": "claim", "target": "пункт формулы"}]', encoding="utf-8")

            zip_path, manifest_path, manifest = package_language_pack(
                ct2_dir,
                out_dir,
                src_lang="en",
                tgt_lang="ru",
                version="0.2.0",
                base_model="Helsinki-NLP/opus-mt-en-ru",
                license_name="CC-BY-4.0",
                quantization="int8",
                tokenizer_dir=tok_dir,
                glossary_path=glossary_file,
            )

            self.assertTrue(zip_path.is_file())
            self.assertTrue(manifest_path.is_file())
            self.assertEqual(manifest["schemaVersion"], 1)
            self.assertEqual(manifest["version"], "0.2.0")
            self.assertEqual(manifest["quantization"], "int8")
            self.assertTrue(manifest["commercialAllowed"])

            expected_zip_sha = hashlib.sha256(zip_path.read_bytes()).hexdigest()
            self.assertEqual(manifest["archive"]["sha256"], expected_zip_sha)
            self.assertEqual(manifest["archive"]["sizeBytes"], zip_path.stat().st_size)

            file_map = {f["path"]: f for f in manifest["files"]}
            self.assertIn("ct2_model/model.bin", file_map)
            self.assertIn("tokenizer/source.spm", file_map)
            self.assertIn("glossary.json", file_map)
            self.assertEqual(
                file_map["ct2_model/model.bin"]["sha256"],
                hashlib.sha256(model_bytes).hexdigest(),
            )
            self.assertEqual(file_map["ct2_model/model.bin"]["sizeBytes"], len(model_bytes))

            with zipfile.ZipFile(zip_path, "r") as zf:
                names = set(zf.namelist())
                self.assertIn("patent-translator-en-ru-0.2.0/manifest.json", names)
                self.assertIn("patent-translator-en-ru-0.2.0/ct2_model/model.bin", names)


if __name__ == "__main__":
    unittest.main()
