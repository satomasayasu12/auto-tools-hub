#!/usr/bin/env python3
"""
Local Finance CSV Cleaner (FREE Lite Edition)
Normalizes date formats to YYYY-MM-DD and removes exact duplicate rows in a single CSV.
Zero external dependencies.

Upgrade to Pro for multi-bank/Stripe merging, tax expense categorization,
and formula-powered Excel tax summaries.
"""

import argparse
import csv
from datetime import datetime
from pathlib import Path

DATE_FORMATS = ("%Y-%m-%d", "%Y/%m/%d", "%m/%d/%Y", "%m-%d-%Y", "%Y-%m-%d %H:%M:%S")


def normalize_date(val: str) -> str:
    s = val.strip()
    for fmt in DATE_FORMATS:
        try:
            return datetime.strptime(s, fmt).strftime("%Y-%m-%d")
        except ValueError:
            continue
    return s


def clean_single_csv(input_path: Path, output_path: Path, date_column: str) -> None:
    seen = set()
    kept_rows = []
    removed = 0

    with input_path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        fieldnames = reader.fieldnames or []
        for row in reader:
            if date_column in row and row[date_column]:
                row[date_column] = normalize_date(row[date_column])
            key = tuple((k, (row.get(k) or "").strip()) for k in fieldnames)
            if key in seen:
                removed += 1
                continue
            seen.add(key)
            kept_rows.append(row)

    with output_path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(kept_rows)

    print(f"Cleaned {len(kept_rows)} rows (removed {removed} exact duplicates) -> {output_path}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Free Lite CSV Date Normalizer & Deduplicator")
    parser.add_argument("input_csv", type=Path, help="Input CSV file")
    parser.add_argument("-o", "--output", type=Path, default=Path("cleaned_lite.csv"))
    parser.add_argument("--date-col", default="Date", help="Exact name of the date column")
    args = parser.parse_args()
    clean_single_csv(args.input_csv, args.output, args.date_col)