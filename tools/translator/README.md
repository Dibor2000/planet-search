# Offline Patent Translator Pipeline (`tools/translator`)

Reproducible Python training, evaluation, text-protection, and CTranslate2 `int8` packaging pipeline for the **local-first offline patent translator**.

- **Primary target (v1):** `en -> ru` (English patent titles, abstracts, claims, and descriptions into Russian).
- **Extensible target matrix:** `zh/ja/ko/de/fr/es -> ru` and `ru -> en` via the same language-pack schema, text-protection rules, and CTranslate2 runtime contract.

---

## 1. Corpus Sources & License Audit

Before training any model intended for commercial distribution, every dataset **must** pass a commercial-viability check. Our `collect_corpus.py` script enforces `--allow-noncommercial` as an explicit opt-in guard so restricted datasets are never mixed into a commercial build by accident.

| Source | Coverage | License / Terms | Commercial Use? | Pipeline Role |
| :--- | :--- | :--- | :--- | :--- |
| **WIPO COPPA** (Corpus of Parallel Patent Applications) | Multilingual PCT patent titles & abstracts (incl. EN-RU, ZH-EN, JA-EN, DE-EN, FR-EN, ES-EN, KO-EN) | Free tier is **strictly non-commercial / academic research**; redistribution prohibited; commercial use requires a separate WIPO data license. | **No** (without paid WIPO commercial license) | Benchmark / research baseline only unless commercial license is obtained. |
| **Google Patents Public Data** (BigQuery `patents-public-data`) & **USPTO / EPO / Роспатент Open Data** | Patent bibliographic metadata, titles, abstracts, full texts, and DOCDB/INPADOC `family_id` links | Government patent publications (USPTO public domain; EPO/WIPO/ФИПС open patent data under respective open-data notices). | **Yes** (verify attribution & raw-data ToS per office) | **Primary commercial training corpus**: align title/abstract pairs across patent families (`family_id`). |
| **OPUS Corpora** (e.g., MultiUN, DGT, Europarl, Paracrawl, CCAligned, WikiMatrix) | General, legal, technical, and UN/EU parallel segments | **Mixed per sub-corpus**: e.g. UN/EU institutional texts (public/permissive), CC-BY-4.0, vs. CC-BY-NC or web-scraped datasets with unclear copyright. | **Audit per dataset** | Supplementary general/technical pretraining & regularization after filtering to permissive subsets. |
| **curated Patent Glossaries** (`data/dictionaries/`) | Domain-specific EN↔RU patent terminology | Project-owned / curated | **Yes** | Post-translation glossary enforcement & synthetic terminology augmentation. |

> [!IMPORTANT]
> Never mix WIPO COPPA (research tier) or `CC-BY-NC` datasets into a commercially shipped checkpoint. Tag every ingested record with `source`, `license`, and `commercial_allowed` in `collect_corpus.py`.

---

## 2. Base Model License Audit

| Model Family | Typical Checkpoint | License | Commercial Use? | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **OPUS-MT (Marian)** | `Helsinki-NLP/opus-mt-en-ru`, `Helsinki-NLP/opus-mt-tc-big-en-ru`, `Helsinki-NLP/opus-mt-ru-en` | **CC-BY-4.0** (or **Apache-2.0** on selected checkpoints; always verify model card) | **Yes** (with attribution + modification notice) | **Recommended for v1 commercial desktop offline packs**: ~75–110 MB in CTranslate2 `int8`, fast CPU inference, 4–8 GB VRAM to fine-tune. |
| **MADLAD-400** | `google/madlad400-3b-mt` | **Apache-2.0** | **Yes** | Strong multilingual (`zh/ja/ko/de/fr/es/en <-> ru`) teacher or QLoRA base; heavier for desktop CPU unless distilled. |
| **NLLB-200 Distilled 600M** | `facebook/nllb-200-distilled-600M` | **CC-BY-NC-4.0** | **NO (Non-Commercial Only)** | Explicitly prohibits commercial use of weights, derivatives, and commercial product integration. Supported in `train.py` strictly behind `--allow-noncommercial` for internal research/eval baselines only. |

### Recommended Model Strategy
1. **Commercial v1 (`en->ru`, `ru->en`, `de/fr/es->ru`):** Fine-tune `Helsinki-NLP/opus-mt-*` (or `opus-mt-tc-big-*`) on commercial patent-family pairs + curated glossary synthetic pairs, then quantize to CTranslate2 `int8`.
2. **Asian languages (`zh/ja/ko->ru`):** Either fine-tune `Helsinki-NLP/opus-mt-zh-ru` / `ja-ru` / `ko-ru` (or pivot `xx->en->ru` with commercial OPUS-MT checkpoints, or distill from an `Apache-2.0` teacher like MADLAD-400 into a small Marian student).

---

## 3. Training Hardware Notes

| Configuration | Model | Method | Min VRAM | Disk (FP32 / CT2 int8) | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Entry GPU / Laptop** | OPUS-MT Marian (~75M–240M params) | Full fine-tune (`fp16`) or LoRA | 6–8 GB | ~300–900 MB / **~75–220 MB** | Recommended v1 path; 100k–500k patent pairs train in a few hours on RTX 3060/4060+. |
| **Mid-range GPU** | OPUS-MT TC-Big (~240M) | Full fine-tune (`bf16`/`fp16`) | 12–16 GB | ~950 MB / ~240 MB | Use `--gradient-accumulation-steps` to reach effective batch size 64–128. |
| **Research Baseline (NC)** | NLLB-200 distilled 600M | LoRA (`peft`) / Full | 12 GB (LoRA) / 24 GB (Full) | ~2.4 GB / ~620 MB | Requires `--allow-noncommercial`. |
| **Workstation GPU** | MADLAD-400 3B | QLoRA / LoRA (`bf16`) | 24 GB | ~12 GB / ~3 GB | Suitable as a commercial (`Apache-2.0`) teacher to generate silver patent-family translations for Marian distillation. |

CPU-only mode works for text protection, corpus cleaning, evaluation (`--ct2-model`), and CTranslate2 `int8` inference/packaging, though training requires a CUDA GPU for reasonable throughput.

---

## 4. Pipeline Workflow

```powershell
# 1. Install dependencies
pip install -r tools\translator\requirements.txt

# 2. Collect patent-family & permissive parallel data
python tools\translator\scripts\collect_corpus.py `
  --family-jsonl data\raw\patent_families.jsonl `
  --src-lang en --tgt-lang ru `
  --output data\processed\raw_en_ru.jsonl

# 3. Clean, normalize, deduplicate, and leak-free split by family_id
python tools\translator\scripts\clean_align.py `
  --input data\processed\raw_en_ru.jsonl `
  --output-dir data\processed\splits_en_ru `
  --src-lang en --tgt-lang ru

# 4. Fine-tune OPUS-MT (full or --use-lora)
python tools\translator\scripts\train.py `
  --model-name Helsinki-NLP/opus-mt-en-ru `
  --train-file data\processed\splits_en_ru\train.jsonl `
  --valid-file data\processed\splits_en_ru\valid.jsonl `
  --output-dir models\patent-opus-en-ru `
  --src-lang en --tgt-lang ru --fp16

# 5. Evaluate BLEU & chrF++ on gold benchmark
python tools\translator\scripts\evaluate.py `
  --benchmark tools\translator\benchmarks\patent_eval_en_ru_sample.jsonl `
  --hf-model models\patent-opus-en-ru `
  --src-lang en --tgt-lang ru `
  --report-out models\patent-opus-en-ru\eval_report.json

# 6. Export CTranslate2 int8 + language pack zip + manifest.json
python tools\translator\scripts\export_ctranslate2.py `
  --model-dir models\patent-opus-en-ru `
  --output-dir dist\packs `
  --src-lang en --tgt-lang ru `
  --version 0.1.0 `
  --quantization int8 `
  --base-model Helsinki-NLP/opus-mt-en-ru `
  --license CC-BY-4.0
```

---

## 5. CTranslate2 `int8` Export & Language Pack Layout

Each exported language pack is distributed as a `.zip` archive alongside a `manifest.json` (and contains `manifest.json` inside the archive):

```text
patent-translator-en-ru-0.1.0/
├── manifest.json          # schemaVersion, version, sha256, sizeBytes, runtime hints
├── ct2_model/
│   ├── model.bin          # CTranslate2 int8 quantized weights
│   ├── config.json
│   ├── shared_vocabulary.json (or source_vocabulary.json + target_vocabulary.json)
├── tokenizer/
│   ├── source.spm         # SentencePiece model (or tokenizer.json)
│   ├── target.spm
│   └── tokenizer_config.json
└── glossary.json          # Optional bundled patent term overrides
```

---

## 6. Dart FFI Integration Contract

The Flutter desktop app (`apps/desktop` / `packages/core`) interacts with CTranslate2 + SentencePiece through a thin C ABI shared library (`patent_translator_ffi.dll` on Windows, `libpatent_translator_ffi.so` on Linux, `libpatent_translator_ffi.dylib` on macOS).

### 6.1 Preprocessing / Postprocessing Parity
Before calling native FFI, the Dart `Translator` service applies the exact same deterministic pipeline as `src/text_protection.py`:
1. Segment input into sentences (`segment_sentences`).
2. Protect claim numbers, figure references, reference numerals, chemical formulas, and math expressions (`[[PT0001]]` tokens).
3. Translate protected sentences in batch via FFI.
4. Restore placeholders (`restore_text`) with whitespace/case-tolerant fallback.
5. Enforce curated patent glossary terms (`enforce_glossary`).

### 6.2 C ABI Surface

```c
#ifdef _WIN32
#define PT_EXPORT __declspec(dllexport)
#else
#define PT_EXPORT
#endif

typedef struct PtHandle PtHandle;

// Initialize a language pack directory (must contain manifest.json + ct2_model/ + tokenizer/).
// Verify manifest SHA-256 hashes in Dart before calling pt_init.
// compute_type: "int8" | "auto", inter_threads / intra_threads: CPU thread counts.
// Returns NULL on failure; inspect pt_last_error(NULL).
PT_EXPORT PtHandle* pt_init(
    const char* pack_dir_utf8,
    const char* compute_type_utf8,
    int32_t intra_threads,
    int32_t inter_threads
);

// Translate a JSON array of UTF-8 strings (e.g. ["sentence 1", "sentence 2"])
// with optional beam_size and max_decoding_length.
// Returns a newly allocated UTF-8 JSON string: {"translations": [...], "ok": true}
// Caller MUST free the returned pointer with pt_free_string().
PT_EXPORT char* pt_translate_batch(
    PtHandle* handle,
    const char* sentences_json_utf8,
    int32_t beam_size,
    int32_t max_decoding_length
);

// Free any string returned by pt_translate_batch or pt_last_error.
PT_EXPORT void pt_free_string(char* ptr);

// Return last error message for handle (or global init error if handle == NULL).
// Caller MUST free with pt_free_string().
PT_EXPORT char* pt_last_error(PtHandle* handle);

// Unload model and free native memory.
PT_EXPORT void pt_unload(PtHandle* handle);
```

### 6.3 Dart Runtime Rules
- **Verify integrity first:** Dart checks `manifest.json` (`schemaVersion == 1`, file `sizeBytes`, and `sha256` digests) before passing `pack_dir` to `pt_init`.
- **Background Isolate:** Run `pt_init` and `pt_translate_batch` on a dedicated worker `Isolate` (never on the Flutter UI isolate).
- **Thread safety:** One `PtHandle*` per worker isolate, or serialize `pt_translate_batch` calls per handle; CTranslate2 `Translator` supports `intra_threads` / `inter_threads` pooling internally.
- **Memory ownership:** Wrap `pt_translate_batch` in a `try / finally` block that always calls `pt_free_string(ptr)`.

---

## 7. Running Tests

```powershell
python -m unittest discover -s tools\translator\tests -v
```
