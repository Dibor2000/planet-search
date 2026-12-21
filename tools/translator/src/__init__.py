"""Offline patent translator package (text protection, segmentation, glossary enforcement)."""

from .text_protection import (
    GlossaryEntry,
    Placeholder,
    PlaceholderReport,
    ProtectedText,
    enforce_glossary,
    load_glossary,
    protect_text,
    restore_text,
    segment_sentences,
    verify_placeholders,
)

__all__ = [
    "GlossaryEntry",
    "Placeholder",
    "PlaceholderReport",
    "ProtectedText",
    "enforce_glossary",
    "load_glossary",
    "protect_text",
    "restore_text",
    "segment_sentences",
    "verify_placeholders",
]
