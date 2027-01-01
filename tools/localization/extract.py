#!/usr/bin/env python3
"""Collect every player-facing line declared in code into Strings.csv.

A line is declared as  L("area.key", "The English text")  (or Locale.line(...)).
This script scans src/ for those calls and rewrites the Key, Source, Context and
Example columns of src/shared/Localization/Strings.csv, keeping every locale
column (es-es, pt-br, ...) as it is. Rojo syncs the CSV as a LocalizationTable.

    python tools/localization/extract.py           # rewrite the CSV
    python tools/localization/extract.py --check   # exit 1 if the CSV is stale

See wiki/design/localization.md.
"""

from __future__ import annotations

import argparse
import csv
import io
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "src"
CSV_PATH = ROOT / "src" / "shared" / "Localization" / "Strings.csv"
FIXED_COLUMNS = ["Key", "Source", "Context", "Example"]
# Folders whose code players never run.
SKIP_DIRS = {"tests", "tests_client", "playtest", "testharness"}

# L("key", "text")  or  Locale.line("key", "text"), one call per line of code.
CALL = re.compile(
    r"""(?:\bL|Locale\.line)\(\s*"(?P<key>[^"\\]+)"\s*,\s*"(?P<source>(?:[^"\\]|\\.)*)"\s*\)"""
)


def unescape(luau: str) -> str:
    return (
        luau.replace("\\n", "\n")
        .replace("\\t", "\t")
        .replace('\\"', '"')
        .replace("\\\\", "\\")
    )


def scan() -> dict[str, tuple[str, str]]:
    """key -> (source, file:line)"""
    found: dict[str, tuple[str, str]] = {}
    errors: list[str] = []
    for path in sorted(SRC.rglob("*.luau")):
        if any(part in SKIP_DIRS for part in path.relative_to(SRC).parts):
            continue
        text = path.read_text(encoding="utf-8")
        for number, line in enumerate(text.splitlines(), 1):
            for match in CALL.finditer(line):
                key = match.group("key")
                source = unescape(match.group("source"))
                where = f"{path.relative_to(ROOT).as_posix()}:{number}"
                if key in found and found[key][0] != source:
                    errors.append(f"{where}: key {key!r} already declared with other text at {found[key][1]}")
                found.setdefault(key, (source, where))
    if errors:
        for error in errors:
            print(f"extract: {error}", file=sys.stderr)
        sys.exit(2)
    return found


def read_csv() -> tuple[list[str], dict[str, dict[str, str]]]:
    if not CSV_PATH.exists():
        return FIXED_COLUMNS[:], {}
    with CSV_PATH.open(encoding="utf-8", newline="") as handle:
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
    parser.add_argument("--check", action="store_true", help="fail instead of writing when the CSV is stale")
    args = parser.parse_args()

    found = scan()
    columns, existing = read_csv()
    for column in FIXED_COLUMNS:
        if column not in columns:
            columns.append(column)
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
    current = CSV_PATH.read_text(encoding="utf-8") if CSV_PATH.exists() else ""

    if args.check:
        if rendered != current:
            print(
                f"extract: {CSV_PATH.relative_to(ROOT).as_posix()} is stale; run python tools/localization/extract.py",
                file=sys.stderr,
            )
            return 1
        return 0

    CSV_PATH.write_text(rendered, encoding="utf-8", newline="")
    print(f"extract: {len(rows)} lines, {len(locale_columns)} locale column(s) [{', '.join(locale_columns)}]")
    for key in dropped:
        print(f"extract: dropped {key!r} (no longer declared)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
