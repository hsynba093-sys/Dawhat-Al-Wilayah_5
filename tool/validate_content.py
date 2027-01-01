#!/usr/bin/env python3
"""
Validates all local JSON content files under assets/data/ for Dawhat Al-Wilayah.
Checks:
- File exists and is valid UTF-8
- Valid JSON array of objects
- Required non-empty fields per file type
- No duplicate IDs within the same file
- If `review_status` is present, it must be one of: draft, pending, verified
Uses Python standard library only.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

VALID_REVIEW_STATUSES = {"draft", "pending", "verified"}

READER_FILES = [
    "quran.json",
    "duas.json",
    "ziyarat.json",
    "adhkar.json",
    "taqeebat.json",
    "narrations.json",
    "deeds.json",
    "rakaat.json",
    "guide.json",
]


def _check_non_empty_str(item: dict, key: str, label: str, idx: int, errors: list[str]) -> bool:
    val = item.get(key)
    if not isinstance(val, str) or not val.strip():
        errors.append(f"{label}[{idx}]: الحقل المطلوب '{key}' مفقود أو فارغ.")
        return False
    return True


def _check_review_status(item: dict, label: str, idx: int, errors: list[str]) -> None:
    if "review_status" not in item:
        return
    val = item.get("review_status")
    if not isinstance(val, str) or val.strip().lower() not in VALID_REVIEW_STATUSES:
        errors.append(
            f"{label}[{idx}]: قيمة 'review_status' غير صالحة ({val!r}). "
            f"القيم المسموحة: draft, pending, verified."
        )


def validate_file(path: Path, kind: str) -> tuple[int, list[str]]:
    label = path.name
    errors: list[str] = []

    if not path.is_file():
        return 0, [f"{label}: الملف غير موجود."]

    try:
        raw = path.read_text(encoding="utf-8")
    except UnicodeDecodeError as exc:
        return 0, [f"{label}: ترميز UTF-8 غير صالح ({exc})."]
    except OSError as exc:
        return 0, [f"{label}: تعذر قراءة الملف ({exc})."]

    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        return 0, [f"{label}: صيغة JSON غير صالحة عند السطر {exc.lineno}: {exc.msg}."]

    if not isinstance(data, list):
        return 0, [f"{label}: يجب أن يكون الملف قائمة JSON تبدأ بـ [ وتنتهي بـ ]."]

    seen_ids: set[str] = set()
    for idx, item in enumerate(data):
        if not isinstance(item, dict):
            errors.append(f"{label}[{idx}]: كل عنصر يجب أن يكون كائناً يبدأ بـ {{ وينتهي بـ }}.")
            continue

        if _check_non_empty_str(item, "id", label, idx, errors):
            item_id = item["id"].strip()
            if item_id in seen_ids:
                errors.append(f"{label}[{idx}]: المعرّف '{item_id}' مكرر داخل الملف.")
            seen_ids.add(item_id)

        if kind == "reader":
            for key in ("title", "text", "source"):
                _check_non_empty_str(item, key, label, idx, errors)
            _check_review_status(item, label, idx, errors)
        elif kind == "banner":
            for key in ("text", "source"):
                _check_non_empty_str(item, key, label, idx, errors)
            _check_review_status(item, label, idx, errors)
        elif kind == "hijri":
            _check_non_empty_str(item, "title", label, idx, errors)
            month = item.get("month")
            day = item.get("day")
            if not isinstance(month, int) or isinstance(month, bool) or not (1 <= month <= 12):
                errors.append(f"{label}[{idx}]: الحقل 'month' يجب أن يكون رقماً بين 1 و 12.")
            if not isinstance(day, int) or isinstance(day, bool) or not (1 <= day <= 30):
                errors.append(f"{label}[{idx}]: الحقل 'day' يجب أن يكون رقماً بين 1 و 30.")

    return len(data), errors


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("assets/data")
    targets: list[tuple[Path, str]] = [
        (root / name, "reader") for name in READER_FILES
    ]
    targets.append((root / "banner_items.json", "banner"))
    targets.append((root / "hijri_events.json", "hijri"))

    total_errors = 0
    for path, kind in targets:
        count, errors = validate_file(path, kind)
        if errors:
            total_errors += len(errors)
            print(f"ERROR {path.name} ({count} items):")
            for err in errors:
                print(f"  - {err}")
        else:
            print(f"OK {path.name} ({count} items)")

    if total_errors > 0:
        print(f"\nFAILED: {total_errors} error(s) found.", file=sys.stderr)
        return 1

    print("\nALL CONTENT FILES VALID.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
