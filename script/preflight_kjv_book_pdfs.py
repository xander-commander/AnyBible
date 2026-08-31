#!/usr/bin/env python3
"""Preflight all generated KJV book PDFs and write a machine-readable report."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

from pypdf import PdfReader


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT_DIR = ROOT / "output" / "kjv"
EXPECTED_BOX = (0.0, 0.0, 396.0, 612.0)


def box_tuple(box: object) -> tuple[float, float, float, float]:
    return tuple(round(float(value), 4) for value in box)  # type: ignore[arg-type,return-value]


FONT_EXPECTATIONS = {
    "EB Garamond": {
        "family": "EBGaramond",
        "regular": "EBGaramond-Regular",
        "bold": "EBGaramond-Bold",
    },
    "Source Serif 4": {
        "family": "SourceSerif4",
        "regular": "SourceSerif4-Regular",
        "bold": "SourceSerif4-Semibold",
    },
}


def preflight_pdf(path: Path, expected_fonts: dict[str, str]) -> dict[str, object]:
    reader = PdfReader(str(path))
    errors: list[str] = []
    font_names: set[str] = set()
    blank_pages: list[int] = []

    if not reader.pages:
        errors.append("PDF has no pages")
    for page_number, page in enumerate(reader.pages, start=1):
        if box_tuple(page.mediabox) != EXPECTED_BOX:
            errors.append(f"page {page_number}: MediaBox is {box_tuple(page.mediabox)}")
        if box_tuple(page.cropbox) != EXPECTED_BOX:
            errors.append(f"page {page_number}: CropBox is {box_tuple(page.cropbox)}")
        if box_tuple(page.trimbox) != EXPECTED_BOX:
            errors.append(f"page {page_number}: TrimBox is {box_tuple(page.trimbox)}")
        if page.get("/BleedBox") is not None:
            errors.append(f"page {page_number}: unexpected BleedBox")

        resources = page.get("/Resources")
        fonts = resources.get_object().get("/Font", {}) if resources else {}
        for reference in fonts.get_object().values() if fonts else []:
            font = reference.get_object()
            name = str(font.get("/BaseFont", ""))
            font_names.add(name)
            if expected_fonts["family"] not in name:
                errors.append(
                    f"page {page_number}: unexpected font {name}; "
                    f"expected {expected_fonts['family']}"
                )
            descriptor = font.get("/FontDescriptor")
            descriptor = descriptor.get_object() if descriptor else None
            if not descriptor or descriptor.get("/FontFile2") is None:
                errors.append(f"page {page_number}: font {name} is not embedded as TrueType")
            if not re.match(r"^/[A-Z]{6}\+", name):
                errors.append(f"page {page_number}: font {name} is not subset")

        extracted = re.sub(r"\s+", "", page.extract_text() or "")
        if not extracted:
            blank_pages.append(page_number)

    if blank_pages:
        errors.append(f"blank pages: {blank_pages}")
    if not any(expected_fonts["regular"] in name for name in font_names):
        errors.append(f"embedded {expected_fonts['regular']} face not found")
    if not any(expected_fonts["bold"] in name for name in font_names):
        errors.append(f"embedded {expected_fonts['bold']} face not found")

    first_text = re.sub(r"\s+", " ", reader.pages[0].extract_text() or "").strip()
    if "KJV" not in first_text or "CHAPTER" not in first_text:
        errors.append("opening page hierarchy is incomplete")

    return {
        "filename": path.name,
        "pages": len(reader.pages),
        "page_size_points": [396, 612],
        "fonts": sorted(font_names),
        "blank_pages": blank_pages,
        "status": "PASS" if not errors else "FAIL",
        "errors": errors,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    args = parser.parse_args()

    manifest_path = args.output_dir / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    typeface = manifest.get("typeface")
    if typeface not in FONT_EXPECTATIONS:
        raise ValueError(f"Unsupported manifest typeface: {typeface}")
    expected_fonts = FONT_EXPECTATIONS[typeface]
    expected = [book["filename"] for book in manifest["books"]]
    actual = sorted(path.name for path in args.output_dir.glob("[0-9][0-9]-kjv-*.pdf"))
    results: list[dict[str, object]] = []
    suite_errors: list[str] = []

    if len(expected) != 80:
        suite_errors.append(f"manifest contains {len(expected)} books, expected 80")
    if actual != sorted(expected):
        suite_errors.append("PDF filenames do not match the 80-book manifest")

    for filename in expected:
        result = preflight_pdf(args.output_dir / filename, expected_fonts)
        results.append(result)
        if result["status"] != "PASS":
            suite_errors.append(f"{filename} failed PDF preflight")

    report = {
        "status": "PASS" if not suite_errors else "FAIL",
        "typeface": typeface,
        "pdf_count": len(actual),
        "total_pages": sum(int(result["pages"]) for result in results),
        "suite_errors": suite_errors,
        "pdfs": results,
    }
    report_path = args.output_dir / "preflight-report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(
        f"{report['status']}: {report['pdf_count']} PDFs, "
        f"{report['total_pages']} pages; report: {report_path}"
    )
    return 0 if not suite_errors else 1


if __name__ == "__main__":
    sys.exit(main())
