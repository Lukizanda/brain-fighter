#!/usr/bin/env python3
"""Collect every line declared in code into the translation CSV.

Engine-agnostic half of the framework in ../FRAMEWORK.md. A line is declared
in code as  L("area.key", "The source text")  (the call shape is configurable).
This script scans the source trees for those calls and rewrites the Key,
Source, Context and Example columns of the CSV, keeping every locale column
(es-es, pt-br, ...) exactly as it is. Roblox, Godot and most spreadsheet
tools read this CSV shape directly.

    python extract.py --config localization.json           # rewrite the CSV
    python extract.py --config localization.json --check   # exit 1 if stale

The config is JSON; paths are relative to the config file:

    {
      "src": ["src"],                                  source trees to scan
      "csv": "src/shared/Localization/Strings.csv",    the table
      "extensions": [".luau"],                         files to read
      "skipDirs": ["tests", "playtest"],               folder names to skip
      "pattern": "(?:\\bL|Locale\\.line)\\(",          optional: what precedes ("key", "text")
      "lint": {                                        optional: raw text reaching a label
        "dirs": ["src/shared/Hud", "src/client"],      trees to lint
        "patterns": ["\\.Text\\s*=\\s*\"(?P<text>...)\""]  what a raw assignment looks like
      }
    }

With --check (or --lint alone) every line under the lint dirs that assigns a
string literal with two or more letters to a text property fails, unless the
code line ends with the comment  -- loc: exempt  (letters, names, digits and
symbols that must never be translated).
"""

from __future__ import annotations

import argparse
import csv
import io
import json
import re
import sys
from pathlib import Path

FIXED_COLUMNS = ["Key", "Source", "Context", "Example"]
EXEMPT_MARK = "loc: exempt"
LETTERS = re.compile(r"[A-Za-z].*[A-Za-z]")
DEFAULT_LINT_PATTERNS = [
    r'\.Text\s*=\s*"(?P<text>(?:[^"\\]|\\.)*)"',
    r'\.Text\s*=\s*string\.format\(\s*"(?P<text>(?:[^"\\]|\\.)*)"',
]
DEFAULT_CALL_PREFIX = r"(?:\bL|Locale\.line)\("
ARGUMENTS = r"""\s*"(?P<key>[^"\\]+)"\s*,\s*"(?P<source>(?:[^"\\]|\\.)*)"\s*\)"""


class Config:
    def __init__(self, path: Path) -> None:
        raw = json.loads(path.read_text(encoding="utf-8"))
        base = path.parent
        self.src = [base / entry for entry in raw.get("src", ["src"])]
        self.csv = base / raw.get("csv", "Strings.csv")
        self.extensions = tuple(raw.get("extensions", [".luau"]))
        self.skip_dirs = set(raw.get("skipDirs", []))
        self.call = re.compile(raw.get("pattern", DEFAULT_CALL_PREFIX) + ARGUMENTS)
        self.base = base
        lint = raw.get("lint", {})
        self.lint_dirs = [base / entry for entry in lint.get("dirs", [])]
        self.lint_patterns = [re.compile(pattern) for pattern in lint.get("patterns", DEFAULT_LINT_PATTERNS)]


def unescape(literal: str) -> str:
    return (
        literal.replace("\\n", "\n")
        .replace("\\t", "\t")
        .replace('\\"', '"')
        .replace("\\\\", "\\")
    )


def scan(config: Config) -> dict[str, tuple[str, str]]:
    """key -> (source, file:line)"""
    found: dict[str, tuple[str, str]] = {}
    errors: list[str] = []
    for root in config.src:
        for path in sorted(root.rglob("*")):
            if path.suffix not in config.extensions or not path.is_file():
                continue
            if any(part in config.skip_dirs for part in path.relative_to(root).parts):
                continue
            text = path.read_text(encoding="utf-8")
            for number, line in enumerate(text.splitlines(), 1):
                for match in config.call.finditer(line):
                    key = match.group("key")
                    source = unescape(match.group("source"))
                    where = f"{path.relative_to(config.base).as_posix()}:{number}"
                    if key in found and found[key][0] != source:
                        errors.append(f"{where}: key {key!r} already declared with other text at {found[key][1]}")
                    found.setdefault(key, (source, where))
    if errors:
        for error in errors:
            print(f"extract: {error}", file=sys.stderr)
        sys.exit(2)
    return found


def lint(config: Config) -> list[str]:
    """Raw string literals with letters assigned to a text property."""
    problems: list[str] = []
    for root in config.lint_dirs:
        for path in sorted(root.rglob("*")):
            if path.suffix not in config.extensions or not path.is_file():
                continue
            if any(part in config.skip_dirs for part in path.relative_to(root).parts):
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if EXEMPT_MARK in line:
                    continue
                for pattern in config.lint_patterns:
                    match = pattern.search(line)
                    if match and LETTERS.search(match.group("text")):
                        where = f"{path.relative_to(config.base).as_posix()}:{number}"
                        problems.append(f"{where}: raw text {match.group('text')!r} reaches a label; declare it with L(key, text) or end the line with -- {EXEMPT_MARK}")
                        break
    return problems


def read_csv(path: Path) -> tuple[list[str], dict[str, dict[str, str]]]:
    if not path.exists():
        return FIXED_COLUMNS[:], {}
    with path.open(encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        columns = reader.fieldnames or FIXED_COLUMNS[:]
        rows = {row["Key"]: row for row in reader if row.get("Key")}
    return list(columns), rows


def render(columns: list[str], rows: list[dict[str, str]]) -> str:
    buffer = io.StringIO()
    writer = csv.DictWriter(buffer, fieldnames=columns, lineterminator="\n")
    writer.writeheader()
    for row in rows:
        writer.writerow({column: row.get(column, "") for column in columns})
    return buffer.getvalue()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--config", required=True, type=Path, help="JSON config (see the docstring)")
    parser.add_argument("--check", action="store_true", help="fail instead of writing when the CSV is stale, and lint")
    parser.add_argument("--lint", action="store_true", help="only lint for raw text reaching labels")
    args = parser.parse_args()
    config = Config(args.config.resolve())

    if args.check or args.lint:
        problems = lint(config)
        for problem in problems:
            print(f"extract: {problem}", file=sys.stderr)
        if args.lint:
            return 1 if problems else 0
        if problems:
            return 1

    found = scan(config)
    columns, existing = read_csv(config.csv)
    locale_columns = [column for column in columns if column not in FIXED_COLUMNS]
    columns = FIXED_COLUMNS + locale_columns

    rows: list[dict[str, str]] = []
    for key in sorted(found):
        source, _where = found[key]
        row = dict(existing.get(key, {}))
        row["Key"] = key
        row["Source"] = source
        row.setdefault("Context", "")
        row.setdefault("Example", "")
        rows.append(row)

    dropped = sorted(set(existing) - set(found))
    rendered = render(columns, rows)
    current = config.csv.read_text(encoding="utf-8") if config.csv.exists() else ""
    shown = config.csv.relative_to(config.base).as_posix()

    if args.check:
        if rendered != current:
            print(f"extract: {shown} is stale; run extract.py without --check", file=sys.stderr)
            return 1
        return 0

    config.csv.parent.mkdir(parents=True, exist_ok=True)
    config.csv.write_text(rendered, encoding="utf-8", newline="")
    print(f"extract: {len(rows)} lines, {len(locale_columns)} locale column(s) [{', '.join(locale_columns)}] -> {shown}")
    for key in dropped:
        print(f"extract: dropped {key!r} (no longer declared)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
