"""Sentence segmentation, placeholder protection, and glossary enforcement for patent text.

Designed for parity between the Python training/evaluation pipeline and the Dart FFI
preprocessing/postprocessing layer.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Mapping, Sequence


# ---------------------------------------------------------------------------
# Data models
# ---------------------------------------------------------------------------


@dataclass(frozen=True)
class Placeholder:
    """Represents a single protected span replaced by an NMT-safe token."""

    token: str
    original: str
    category: str
    start: int
    end: int


@dataclass
class ProtectedText:
    """Result of protecting patent-sensitive tokens in a source string."""

    text: str
    original_text: str
    placeholders: list[Placeholder] = field(default_factory=list)

    def mapping(self) -> dict[str, str]:
        """Return a token -> original string dictionary."""
        return {p.token: p.original for p in self.placeholders}


@dataclass(frozen=True)
class PlaceholderReport:
    """Verification report checking placeholder survival after MT inference."""

    expected: int
    restored: int
    missing: list[str]
    extra: list[str]

    @property
    def is_valid(self) -> bool:
        return not self.missing and not self.extra


@dataclass(frozen=True)
class GlossaryEntry:
    """Curated patent terminology rule for post-translation enforcement."""

    source: str
    target: str
    aliases: tuple[str, ...] = ()
    domain: str = "general"
    case_sensitive: bool = False


# ---------------------------------------------------------------------------
# Sentence segmentation
# ---------------------------------------------------------------------------

_ABBREVIATIONS = (
    "fig",
    "figs",
    "no",
    "nos",
    "al",
    "approx",
    "wt",
    "vol",
    "mol",
    "pat",
    "appl",
    "pub",
    "ref",
    "refs",
    "sec",
    "eq",
    "eqs",
    "e.g",
    "i.e",
    "u.s",
    "dr",
    "mr",
    "vs",
    "etc",
    "рис",
    "фиг",
    "п",
    "пп",
    "т.е",
    "т.д",
    "т.п",
    "напр",
    "см",
    "гл",
    "ст",
    "др",
    "проф",
    "акад",
)

_ABBREV_SET = frozenset(a.lower() for a in _ABBREVIATIONS)

# Candidate sentence boundary: punctuation followed by whitespace and sentence starter.
_SENT_SPLIT_RE = re.compile(
    r"(?P<punct>[.!?]+|[。！？]+)\s+(?=(?:[\"'(\[«„]?[A-ZА-ЯЁ0-9\u4e00-\u9fff\u3040-\u30ff\uac00-\ud7af]))"
)

# Leading claim number like "1. A method..." or "12. Способ..."
_LEADING_CLAIM_NUM_RE = re.compile(r"(?:^|\n)\s*\d{1,3}$")


def _ends_with_abbreviation(prefix: str) -> bool:
    """Return True if prefix (before '.') ends with a known patent abbreviation."""
    # Check multi-part dotted abbreviations like "e.g" or "т.е" or "U.S"
    tail_match = re.search(r"([A-Za-zА-Яа-яЁё]+(?:\.[A-Za-zА-Яа-яЁё]+)?)$", prefix)
    if not tail_match:
        return False
    token = tail_match.group(1).lower()
    if token in _ABBREV_SET:
        return True
    # Single-letter initials like "J." or "А."
    if len(token) == 1 and token.isalpha():
        return True
    return False


def segment_sentences(text: str, lang: str = "en") -> list[str]:
    """Split patent text into sentences while respecting abbreviations and claim numbers.

    Preserves paragraph boundaries (`\\n\\n` or line breaks) and avoids splitting on
    decimal numbers (`3.14`), abbreviations (`fig.`, `фиг.`, `e.g.`, `п.`, `т.е.`),
    or leading claim numbers (`1. A method...`).
    """
    if not text or not text.strip():
        return []

    normalized = text.replace("\r\n", "\n").replace("\r", "\n")
    paragraphs = [p.strip() for p in re.split(r"\n+", normalized) if p.strip()]
    sentences: list[str] = []

    for para in paragraphs:
        # CJK punctuation splits directly without requiring whitespace.
        if lang.lower() in {"zh", "ja"}:
            parts = re.split(r"(?<=[。！？])\s*", para)
            sentences.extend(p.strip() for p in parts if p.strip())
            continue

        last_idx = 0
        for match in _SENT_SPLIT_RE.finditer(para):
            punct = match.group("punct")
            punct_start = match.start("punct")
            punct_end = match.end("punct")
            prefix = para[last_idx:punct_start]
            full_prefix = para[:punct_start]

            if punct == ".":
                # Do not split decimal numbers like 3.14 (no space anyway, but safe guard).
                after_char = para[punct_end : punct_end + 1]
                if prefix and prefix[-1].isdigit() and after_char.isdigit():
                    continue
                # Do not split leading claim numbers like "1. A method..."
                if _LEADING_CLAIM_NUM_RE.search(full_prefix):
                    continue
                # Do not split after patent abbreviations like "Fig." / "фиг." / "п."
                if _ends_with_abbreviation(prefix):
                    continue

            segment = para[last_idx:punct_end].strip()
            if segment:
                sentences.append(segment)
            last_idx = match.end()

        tail = para[last_idx:].strip()
        if tail:
            sentences.append(tail)

    return sentences


# ---------------------------------------------------------------------------
# Placeholder protection & restoration
# ---------------------------------------------------------------------------

_PLACEHOLDER_PREFIX = "[[PT"
_PLACEHOLDER_SUFFIX = "]]"
_PLACEHOLDER_TOKEN_RE = re.compile(r"\[\s*\[\s*PT\s*(\d{4})\s*\]\s*\]", re.IGNORECASE)

# Valid IUPAC chemical element symbols (1-2 letters) to avoid matching CamelCase words.
_ELEMENTS = frozenset(
    {
        "H", "He", "Li", "Be", "B", "C", "N", "O", "F", "Ne",
        "Na", "Mg", "Al", "Si", "P", "S", "Cl", "Ar", "K", "Ca",
        "Sc", "Ti", "V", "Cr", "Mn", "Fe", "Co", "Ni", "Cu", "Zn",
        "Ga", "Ge", "As", "Se", "Br", "Kr", "Rb", "Sr", "Y", "Zr",
        "Nb", "Mo", "Tc", "Ru", "Rh", "Pd", "Ag", "Cd", "In", "Sn",
        "Sb", "Te", "I", "Xe", "Cs", "Ba", "La", "Ce", "Pr", "Nd",
        "Pm", "Sm", "Eu", "Gd", "Tb", "Dy", "Ho", "Er", "Tm", "Yb",
        "Lu", "Hf", "Ta", "W", "Re", "Os", "Ir", "Pt", "Au", "Hg",
        "Tl", "Pb", "Bi", "Po", "At", "Rn", "Fr", "Ra", "Ac", "Th",
        "Pa", "U", "Np", "Pu", "Am", "Cm", "Bk", "Cf", "Es", "Fm",
    }
)

_COMMON_NO_DIGIT_FORMULAS = frozenset(
    {
        "NaCl", "KCl", "HCl", "HBr", "HF", "HI", "NaOH", "KOH", "LiOH",
        "SiC", "GaAs", "GaN", "InP", "BN", "TiN", "AlN", "ZnO", "CuO",
        "MgO", "FeO", "CaO", "BaO", "LiF", "NaF", "KF", "AgCl", "AgBr",
        "CO", "NO", "SO", "HF", "CN",
    }
)

# 1. Math / LaTeX / Equations / Physical measurement expressions
_LATEX_RE = re.compile(r"\$\$[^$]+\$\$|\$[^$\n]+\$")
_EQUATION_RE = re.compile(
    r"(?<![A-Za-zА-Яа-яЁё0-9])"
    r"(?:[A-Za-zα-ωΑ-Ω]\w*\([^)\n]{1,24}\)|[A-Za-zα-ωΑ-Ω](?:_[A-Za-z0-9]+)?)"
    r"\s*(?:=|<=|>=|!=|≤|≥|≈|±)\s*"
    r"[^\s,;.)\]]+(?:\s*[+\-*/^]\s*[^\s,;.)\]]+)*"
)
_RANGE_OR_UNIT_RE = re.compile(
    r"(?<!\w)"
    r"(?:\d+(?:[.,]\d+)?\s*(?:[-–—~±]|to|до)\s*\d+(?:[.,]\d+)?\s*(?:°C|°F|K|%|wt\.?%|mol\.?%|nm|µm|μm|mm|cm|m|km|mg|g|kg|ml|L|Hz|kHz|MHz|GHz|V|kV|mV|A|mA|W|kW|MW|Pa|kPa|MPa|GPa|bar|rpm|h|min|s|ms))"
    r"|"
    r"(?:\d+(?:[.,]\d+)?\s*(?:°C|°F|wt\.?%|mol\.?%|µm|μm|MHz|GHz|MPa|GPa|kV|mA|kW|MW))"
)

# 2. Chemical formulas (checked via validator function to eliminate false positives)
_CHEM_CANDIDATE_RE = re.compile(
    r"(?<![A-Za-zА-Яа-яЁё0-9])"
    r"(?:[A-Z][a-z]?\d*|\([A-Za-z0-9]+\)\d*){2,}"
    r"(?:[+-]|\^\d*[+-])?"
    r"(?![A-Za-zА-Яа-яЁё0-9])"
)
_SINGLE_ELEMENT_SUBSCRIPT_RE = re.compile(
    r"(?<![A-Za-zА-Яа-яЁё0-9])(?:H2|O2|N2|Cl2|Br2|F2|I2|S8|O3|D2|T2)(?![A-Za-zА-Яа-яЁё0-9])"
)

# 3. Figure references: "fig. 2", "Fig. 1A", "FIGS. 3-5", "фиг. 1", "рис. 2а"
_FIGURE_REF_RE = re.compile(
    r"(?<![A-Za-zА-Яа-яЁё])"
    r"(?:figs?\.?|figures?|фиг\.?|рис\.?)"
    r"\s*\d+[A-Za-zА-Яа-яЁё]?(?:['′]|\s*[-–—,/иand]+\s*\d+[A-Za-zА-Яа-яЁё]?['′]?)*",
    re.IGNORECASE,
)

# 4. Leading claim numbers ("1. A method...", "12. Способ...")
_LEADING_CLAIM_RE = re.compile(
    r"(?:(?<=^)|(?<=\n))(?P<num>\d{1,3}\.)(?=\s+[A-ZА-ЯЁ])"
)

# 5. Claim reference numerals inside "claim 1", "claims 1 to 3", "п. 1", "пп. 1-3"
_CLAIM_NUM_RE = re.compile(
    r"(?<![A-Za-zА-Яа-яЁё])"
    r"(?:claims?|пункт(?:у|а|е|ом|ов|ами|ах)?|пп?\.?)"
    r"\s+"
    r"(?P<num>\d+(?:\s*(?:[-–—,/]|to|and|or|и|или|до)\s*\d+)*)",
    re.IGNORECASE,
)

# 6. Patent reference numerals:
#    - Parenthesized: (10), (12a), (100'), (10, 12)
#    - Noun + numeral: "housing 10", "element 12a", "корпус 10", "элемент 12а", "10a"
_PAREN_REF_NUM_RE = re.compile(
    r"\(\s*\d{1,4}[A-Za-zА-Яа-яЁё]?(?:['′])?(?:\s*[,;]\s*\d{1,4}[A-Za-zА-Яа-яЁё]?(?:['′])?)*\s*\)"
)
_ALPHANUM_REF_RE = re.compile(
    r"(?<![A-Za-zА-Яа-яЁё0-9\-])\d{1,4}[a-zа-яё]['′]?(?![A-Za-zА-Яа-яЁё0-9])"
)
_CONTEXT_REF_NUM_RE = re.compile(
    r"(?<![A-Za-zА-Яа-яЁё0-9])"
    r"(?:[A-Za-zА-Яа-яЁё]{3,})"
    r"\s+"
    r"(?P<num>\d{1,4}(?:['′])?(?:\s*,\s*\d{1,4}(?:['′])?)*)"
    r"(?!(?:\s*(?:°C|°F|%|wt|mol|nm|µm|μm|mm|cm|m|km|mg|g|kg|ml|L|Hz|kHz|MHz|GHz|V|kV|mV|A|mA|W|kW|MW|Pa|kPa|MPa|GPa|bar|rpm|h|min|s|ms|years?|months?|days?|лет|год|г\.))\b)"
    r"(?![.\d])"
)
# Standalone numeral string (e.g. a bare token "10" or "10'" passed directly)
_BARE_NUMERAL_RE = re.compile(r"^\s*(?P<num>\d{1,4}[A-Za-zА-Яа-яЁё]?['′]?)\s*$")


def _is_valid_chemical_formula(token: str) -> bool:
    """Validate that a candidate token is a genuine chemical formula."""
    if token in _COMMON_NO_DIGIT_FORMULAS:
        return True
    has_digit = any(ch.isdigit() for ch in token)
    has_charge = token.endswith(("+", "-"))
    has_paren = "(" in token and ")" in token
    if not (has_digit or has_charge or has_paren):
        return False

    # Strip parentheses, digits, charge markers, and verify all parts are element symbols.
    stripped = re.sub(r"[\d()+\-^]", "", token)
    if not stripped:
        return False
    parts = re.findall(r"[A-Z][a-z]?", stripped)
    if "".join(parts) != stripped:
        return False
    return all(part in _ELEMENTS for part in parts)


def _overlaps(span: tuple[int, int], occupied: list[tuple[int, int]]) -> bool:
    s, e = span
    for os, oe in occupied:
        if s < oe and e > os:
            return True
    return False


def protect_text(
    text: str,
    *,
    protect_claims: bool = True,
    protect_figures: bool = True,
    protect_numerals: bool = True,
    protect_chemicals: bool = True,
    protect_math: bool = True,
) -> ProtectedText:
    """Replace patent-sensitive tokens with deterministic ASCII placeholders.

    Returns a ProtectedText instance containing the masked string and ordered
    Placeholder metadata for exact round-trip restoration.
    """
    if not text:
        return ProtectedText(text="", original_text=text, placeholders=[])

    candidates: list[tuple[int, int, str]] = []
    occupied: list[tuple[int, int]] = []

    def add_span(start: int, end: int, category: str) -> None:
        if start >= end:
            return
        if _overlaps((start, end), occupied):
            return
        occupied.append((start, end))
        candidates.append((start, end, category))

    if protect_math:
        for m in _LATEX_RE.finditer(text):
            add_span(m.start(), m.end(), "math_expr")
        for m in _EQUATION_RE.finditer(text):
            add_span(m.start(), m.end(), "math_expr")
        for m in _RANGE_OR_UNIT_RE.finditer(text):
            add_span(m.start(), m.end(), "math_expr")

    if protect_chemicals:
        for m in _CHEM_CANDIDATE_RE.finditer(text):
            if _is_valid_chemical_formula(m.group(0)):
                add_span(m.start(), m.end(), "chemical_formula")
        for m in _SINGLE_ELEMENT_SUBSCRIPT_RE.finditer(text):
            add_span(m.start(), m.end(), "chemical_formula")

    if protect_figures:
        for m in _FIGURE_REF_RE.finditer(text):
            add_span(m.start(), m.end(), "figure_ref")

    if protect_claims:
        for m in _LEADING_CLAIM_RE.finditer(text):
            add_span(m.start("num"), m.end("num"), "claim_number")
        for m in _CLAIM_NUM_RE.finditer(text):
            add_span(m.start("num"), m.end("num"), "claim_number")

    if protect_numerals:
        for m in _PAREN_REF_NUM_RE.finditer(text):
            add_span(m.start(), m.end(), "ref_numeral")
        for m in _ALPHANUM_REF_RE.finditer(text):
            add_span(m.start(), m.end(), "ref_numeral")
        for m in _CONTEXT_REF_NUM_RE.finditer(text):
            # Avoid protecting year numbers like "in 2024" or "от 2023"
            num_val = m.group("num").strip()
            if num_val.isdigit() and 1900 <= int(num_val) <= 2100:
                continue
            add_span(m.start("num"), m.end("num"), "ref_numeral")
        if not candidates:
            bare = _BARE_NUMERAL_RE.match(text)
            if bare:
                add_span(bare.start("num"), bare.end("num"), "ref_numeral")

    candidates.sort(key=lambda item: item[0])

    out_parts: list[str] = []
    placeholders: list[Placeholder] = []
    cursor = 0
    for idx, (start, end, category) in enumerate(candidates, start=1):
        out_parts.append(text[cursor:start])
        token = f"{_PLACEHOLDER_PREFIX}{idx:04d}{_PLACEHOLDER_SUFFIX}"
        original = text[start:end]
        out_parts.append(token)
        placeholders.append(
            Placeholder(
                token=token,
                original=original,
                category=category,
                start=start,
                end=end,
            )
        )
        cursor = end
    out_parts.append(text[cursor:])

    return ProtectedText(
        text="".join(out_parts),
        original_text=text,
        placeholders=placeholders,
    )


def _normalize_mapping(
    protected: ProtectedText | Mapping[str, str],
) -> dict[str, str]:
    if isinstance(protected, ProtectedText):
        return protected.mapping()
    return dict(protected)


def restore_text(
    translated_text: str,
    protected: ProtectedText | Mapping[str, str],
) -> str:
    """Restore placeholder tokens in translated text back to original strings.

    Tolerates whitespace or casing drift introduced by NMT tokenizers
    (e.g. ``[ [ pt0001 ] ]`` -> ``[[PT0001]]``).
    """
    if not translated_text:
        return translated_text

    mapping = _normalize_mapping(protected)
    if not mapping:
        return translated_text

    # Fast path for exact tokens plus regex fallback for spaced/lowercased tokens.
    def _replace_match(match: re.Match[str]) -> str:
        canonical = f"{_PLACEHOLDER_PREFIX}{match.group(1)}{_PLACEHOLDER_SUFFIX}"
        if canonical in mapping:
            return mapping[canonical]
        return match.group(0)

    restored = _PLACEHOLDER_TOKEN_RE.sub(_replace_match, translated_text)
    for token, original in mapping.items():
        if token in restored:
            restored = restored.replace(token, original)
    return restored


def verify_placeholders(
    translated_text: str,
    protected: ProtectedText | Mapping[str, str],
) -> PlaceholderReport:
    """Inspect whether all expected placeholders survived translation intact."""
    mapping = _normalize_mapping(protected)
    expected_tokens = set(mapping.keys())
    found_tokens = {
        f"{_PLACEHOLDER_PREFIX}{m.group(1)}{_PLACEHOLDER_SUFFIX}"
        for m in _PLACEHOLDER_TOKEN_RE.finditer(translated_text or "")
    }
    missing = sorted(expected_tokens - found_tokens)
    extra = sorted(found_tokens - expected_tokens)
    return PlaceholderReport(
        expected=len(expected_tokens),
        restored=len(expected_tokens & found_tokens),
        missing=missing,
        extra=extra,
    )


# ---------------------------------------------------------------------------
# Post-translation glossary enforcement
# ---------------------------------------------------------------------------


def load_glossary(
    path: str | Path,
    src_lang: str = "en",
    tgt_lang: str = "ru",
) -> list[GlossaryEntry]:
    """Load glossary entries from JSON (supports simple lists and dictionary schemas)."""
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    if isinstance(data, dict):
        raw_entries = data.get("entries") or data.get("terms") or []
    elif isinstance(data, list):
        raw_entries = data
    else:
        raise ValueError(f"Unsupported glossary JSON structure in {path}")

    src_key = src_lang.lower()
    tgt_key = tgt_lang.lower()
    entries: list[GlossaryEntry] = []

    for item in raw_entries:
        if not isinstance(item, dict):
            continue
        if "source" in item and "target" in item:
            source = str(item["source"]).strip()
            target = str(item["target"]).strip()
            aliases = tuple(str(a).strip() for a in item.get("aliases", []) if str(a).strip())
        elif src_key in item and tgt_key in item:
            source = str(item[src_key]).strip()
            target = str(item[tgt_key]).strip()
            syn_key = f"{tgt_key}_synonyms"
            alias_key = f"{tgt_key}_aliases"
            raw_aliases = item.get(alias_key) or item.get(syn_key) or []
            aliases = tuple(str(a).strip() for a in raw_aliases if str(a).strip())
        else:
            continue

        if not source or not target:
            continue
        entries.append(
            GlossaryEntry(
                source=source,
                target=target,
                aliases=aliases,
                domain=str(item.get("domain", "general")),
                case_sensitive=bool(item.get("case_sensitive", False)),
            )
        )
    return entries


def _match_case(replacement: str, matched: str) -> str:
    if matched.isupper() and len(matched) > 1:
        return replacement.upper()
    if matched[:1].isupper() and replacement[:1].islower():
        return replacement[:1].upper() + replacement[1:]
    if matched[:1].islower() and replacement[:1].isupper():
        return replacement[:1].lower() + replacement[1:]
    return replacement


def _word_boundary_pattern(term: str, case_sensitive: bool) -> re.Pattern[str]:
    flags = 0 if case_sensitive else re.IGNORECASE
    escaped = re.escape(term)
    return re.compile(rf"(?<!\w){escaped}(?!\w)", flags)


def enforce_glossary(
    source_text: str,
    translated_text: str,
    entries: Sequence[GlossaryEntry],
) -> tuple[str, list[dict[str, str]]]:
    """Enforce preferred target patent terminology when source terms are present.

    Replaces known non-preferred aliases in ``translated_text`` with ``entry.target``
    while preserving capitalization and leaving protected placeholders untouched.

    Returns ``(updated_translation, audit_events)``.
    """
    if not source_text or not translated_text or not entries:
        return translated_text, []

    # Longest source/alias phrases first to prevent partial-phrase collisions.
    ordered = sorted(entries, key=lambda e: len(e.source), reverse=True)
    updated = translated_text
    events: list[dict[str, str]] = []

    for entry in ordered:
        src_re = _word_boundary_pattern(entry.source, entry.case_sensitive)
        if not src_re.search(source_text):
            continue

        tgt_re = _word_boundary_pattern(entry.target, entry.case_sensitive)
        if tgt_re.search(updated):
            events.append(
                {
                    "source": entry.source,
                    "target": entry.target,
                    "status": "present",
                }
            )
            continue

        replaced = False
        # Sort aliases longest-first as well.
        for alias in sorted(entry.aliases, key=len, reverse=True):
            if alias.lower() == entry.target.lower():
                continue
            alias_re = _word_boundary_pattern(alias, entry.case_sensitive)
            if not alias_re.search(updated):
                continue

            # Protect any remaining [[PT...]] tokens during replacement.
            parts = _PLACEHOLDER_TOKEN_RE.split(updated)
            # re.split with one capturing group alternates text and captured digits.
            rebuilt: list[str] = []
            for idx, part in enumerate(parts):
                if idx % 2 == 1:
                    rebuilt.append(f"{_PLACEHOLDER_PREFIX}{part}{_PLACEHOLDER_SUFFIX}")
                else:
                    part_new = alias_re.sub(
                        lambda m: _match_case(entry.target, m.group(0)),
                        part,
                    )
                    if part_new != part:
                        replaced = True
                    rebuilt.append(part_new)
            updated = "".join(rebuilt)
            if replaced:
                events.append(
                    {
                        "source": entry.source,
                        "target": entry.target,
                        "replaced_alias": alias,
                        "status": "enforced",
                    }
                )
                break

        if not replaced:
            events.append(
                {
                    "source": entry.source,
                    "target": entry.target,
                    "status": "missing_in_target",
                }
            )

    return updated, events
