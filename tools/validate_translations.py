#!/usr/bin/env python3
"""Check invariants that must survive Learn GDScript translations.

This intentionally does not judge prose. It protects the parts of a lesson that
are executable or interpolated at runtime: GDScript identifiers, format
placeholders, and BBCode code spans.
"""

from __future__ import annotations

import ast
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[1]
TRANSLATION_DIRECTORY = ROOT / "i18n" / "zh_Hans"

FIELD_RE = re.compile(r'^(msgid|msgstr)\s+(".*")$')
CALL_RE = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\(")
IDENTIFIER_RE = re.compile(r"\b[A-Za-z_][A-Za-z0-9_]*\b")
PLACEHOLDER_RE = re.compile(r"%(?:\d+\$)?[a-zA-Z]|\{[A-Za-z_][A-Za-z0-9_]*\}")
CODE_RE = re.compile(r"\[code\](.*?)\[/code\]", re.DOTALL | re.IGNORECASE)
BBCODE_TAG_RE = re.compile(r"\[(/?)([A-Za-z]+)(?:\s+[^\]]+)?\]")
QUOTED_STRING_RE = re.compile(r"(['\"])(?:\\.|(?!\1).)*\1", re.DOTALL)
STANDALONE_CODE_RE = re.compile(
    r"(?:"
    r"[A-Za-z_][A-Za-z0-9_]*_[A-Za-z0-9_]+"
    r"|[A-Za-z_][A-Za-z0-9_]*\s*=.+"
    r"|(?:func|var|const|for|while|if|elif|return)\b.+"
    r"|[A-Za-z_][A-Za-z0-9_]*\([^\n]*\)"
    r")",
    re.DOTALL,
)
CODE_KEYWORD_RE = re.compile(
    r"\b(?:func|var|const|for|while|if|elif|else|match|return|break|continue|"
    r"pass|in|is|as|await|signal|class_name|extends|true|false|null|self)\b"
)
CODE_OPERATOR_RE = re.compile(r"(?:==|!=|<=|>=|\+=|-=|\*=|/=|->|=|\.[A-Za-z_])")
CODE_IDENTIFIER_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*")
CODE_LITERAL_RE = re.compile(r"(?:-?\d+(?:\.\d+)?|(['\"])(?:\\.|(?!\1).)*\1)", re.DOTALL)
CODE_PUNCTUATION_RE = re.compile(r"(?:==|!=|<=|>=|[+\-*/%<>]=?|=)")
TRANSLATABLE_DATA_FIELDS = {"error_explanation", "error_suggestion"}


@dataclass(frozen=True)
class Entry:
    path: Path
    line: int
    msgid: str
    msgstr: str


def _decode_po_string(value: str, path: Path, line: int) -> str:
    try:
        decoded = ast.literal_eval(value)
    except (SyntaxError, ValueError) as error:
        raise ValueError(f"{path}:{line}: invalid PO string: {error}") from error
    if not isinstance(decoded, str):
        raise ValueError(f"{path}:{line}: PO value is not a string")
    return decoded


def _read_field(lines: list[str], start: int, field: str, path: Path) -> tuple[str, int]:
    match = FIELD_RE.match(lines[start])
    if match is None or match.group(1) != field:
        raise ValueError(f"{path}:{start + 1}: malformed {field}")

    chunks = [_decode_po_string(match.group(2), path, start + 1)]
    index = start + 1
    while index < len(lines) and lines[index].startswith('"'):
        chunks.append(_decode_po_string(lines[index], path, index + 1))
        index += 1
    return "".join(chunks), index


def parse_po(path: Path) -> list[Entry]:
    lines = path.read_text(encoding="utf-8").splitlines()
    entries: list[Entry] = []
    index = 0
    while index < len(lines):
        if not lines[index].startswith("msgid "):
            index += 1
            continue

        line = index + 1
        msgid, index = _read_field(lines, index, "msgid", path)
        while index < len(lines) and not lines[index].startswith("msgstr "):
            index += 1
        if index == len(lines):
            raise ValueError(f"{path}:{line}: msgid has no msgstr")
        msgstr, index = _read_field(lines, index, "msgstr", path)
        if msgid and msgstr:
            entries.append(Entry(path, line, msgid, msgstr))
    return entries


def _relative(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def _code_fragments(text: str) -> list[str]:
    return CODE_RE.findall(text)


def _is_syntactic_code(fragment: str) -> bool:
    stripped = fragment.strip()
    return bool(
        CODE_IDENTIFIER_RE.fullmatch(stripped)
        or CODE_LITERAL_RE.fullmatch(stripped)
        or CODE_PUNCTUATION_RE.fullmatch(stripped)
        or CALL_RE.search(stripped)
        or CODE_KEYWORD_RE.search(stripped)
        or CODE_OPERATOR_RE.search(stripped)
        or STANDALONE_CODE_RE.fullmatch(stripped)
    )


def _identifiers(text: str) -> Counter[str]:
    without_strings = QUOTED_STRING_RE.sub("", text)
    return Counter(IDENTIFIER_RE.findall(without_strings))


def _normalized_code(text: str) -> str:
    # String contents are user-facing data and may be translated. The quotes and
    # all other GDScript syntax still have to stay intact.
    without_string_contents = QUOTED_STRING_RE.sub(
        lambda match: f"{match.group(1)}<translated string>{match.group(1)}",
        text,
    )
    normalized = " ".join(without_string_contents.split())
    # One source lesson accidentally includes its sentence-ending period in a
    # function-call span. Do not require translations to reproduce that typo.
    if normalized.endswith("()."):
        normalized = normalized[:-1]
    return normalized


def _missing(source: Counter[str], target: Counter[str]) -> list[str]:
    missing = source - target
    return [name if count == 1 else f"{name}×{count}" for name, count in sorted(missing.items())]


def validate_entry(entry: Entry) -> list[str]:
    errors: list[str] = []
    prefix = f"{_relative(entry.path)}:{entry.line}"

    source_placeholders = Counter(PLACEHOLDER_RE.findall(entry.msgid))
    target_placeholders = Counter(PLACEHOLDER_RE.findall(entry.msgstr))
    if source_placeholders != target_placeholders:
        errors.append(f"{prefix}: format placeholders changed")

    source_open = len(re.findall(r"\[code\]", entry.msgid, re.IGNORECASE))
    source_close = len(re.findall(r"\[/code\]", entry.msgid, re.IGNORECASE))
    target_open = len(re.findall(r"\[code\]", entry.msgstr, re.IGNORECASE))
    target_close = len(re.findall(r"\[/code\]", entry.msgstr, re.IGNORECASE))
    if source_open == source_close and target_open != target_close:
        errors.append(f"{prefix}: translation has unbalanced [code] tags")
    if target_open < source_open or target_close < source_close:
        errors.append(f"{prefix}: [code] span omitted")

    source_tags = Counter(
        (match.group(1), match.group(2).lower())
        for match in BBCODE_TAG_RE.finditer(entry.msgid)
        if match.group(2).lower() != "code"
    )
    target_tags = Counter(
        (match.group(1), match.group(2).lower())
        for match in BBCODE_TAG_RE.finditer(entry.msgstr)
        if match.group(2).lower() != "code"
    )
    omitted_tags = source_tags - target_tags
    if omitted_tags:
        names = sorted({name for (_, name) in omitted_tags})
        errors.append(f"{prefix}: BBCode tag omitted: {', '.join(names)}")

    source_calls = Counter(CALL_RE.findall(entry.msgid))
    target_calls = Counter(CALL_RE.findall(entry.msgstr))
    missing_calls = _missing(source_calls, target_calls)
    if missing_calls:
        errors.append(f"{prefix}: function name changed or omitted: {', '.join(missing_calls)}")

    source_fragments = [
        fragment
        for fragment in _code_fragments(entry.msgid)
        if _is_syntactic_code(fragment)
    ]
    target_fragments = [
        fragment
        for fragment in _code_fragments(entry.msgstr)
        if _is_syntactic_code(fragment)
    ]
    normalized_source = Counter(_normalized_code(fragment) for fragment in source_fragments)
    normalized_target = Counter(
        _normalized_code(fragment) for fragment in _code_fragments(entry.msgstr)
    )
    changed_fragments = normalized_source - normalized_target
    if changed_fragments:
        examples = list(changed_fragments)[:3]
        details = ", ".join(repr(value) for value in examples)
        errors.append(f"{prefix}: executable [code] text changed: {details}")

    missing_identifiers = _missing(
        sum((_identifiers(fragment) for fragment in source_fragments), Counter()),
        sum((_identifiers(fragment) for fragment in target_fragments), Counter()),
    )
    if missing_identifiers:
        details = ", ".join(missing_identifiers)
        errors.append(f"{prefix}: code identifier changed or omitted: {details}")

    source_standalone = entry.msgid.strip()
    if (
        source_standalone not in TRANSLATABLE_DATA_FIELDS
        and STANDALONE_CODE_RE.fullmatch(source_standalone)
    ):
        missing_standalone = _missing(_identifiers(source_standalone), _identifiers(entry.msgstr))
        if missing_standalone:
            errors.append(f"{prefix}: standalone code changed: {', '.join(missing_standalone)}")

    return errors


def main() -> int:
    paths = sorted(TRANSLATION_DIRECTORY.glob("*.po"))
    if not paths:
        print(f"No PO files found in {_relative(TRANSLATION_DIRECTORY)}", file=sys.stderr)
        return 1

    errors: list[str] = []
    entry_count = 0
    try:
        for path in paths:
            entries = parse_po(path)
            entry_count += len(entries)
            for entry in entries:
                errors.extend(validate_entry(entry))
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1

    if errors:
        print("Translation validation failed:", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1

    print(f"Validated {entry_count} translated entries in {len(paths)} PO files.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
