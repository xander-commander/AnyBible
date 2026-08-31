#!/usr/bin/env python3
"""Generate publisher-neutral, individual KJV scripture PDFs from eBible USFM.

The layout is based on the supplied AnyBible Revelation reference: 5.5 x 8.5
inch pages, a single justified column, and verse numbers hanging in a narrow
gutter immediately to the left of the scripture text.
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, Sequence

from reportlab.lib.colors import Color, black
from reportlab.lib.enums import TA_CENTER, TA_JUSTIFY, TA_LEFT
from reportlab.lib.pagesizes import inch
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas
from reportlab.platypus import (
    BaseDocTemplate,
    Flowable,
    Frame,
    KeepTogether,
    PageTemplate,
    Paragraph,
    Spacer,
)
from pypdf import PdfWriter


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE_DIR = ROOT / "source" / "ebible" / "usfm"
DEFAULT_OUTPUT_DIR = ROOT / "output" / "kjv"


@dataclass(frozen=True)
class FontConfig:
    family_label: str
    regular_path: Path
    bold_path: Path
    regular_name: str
    bold_name: str
    pdf_regular_suffix: str


FONT_CONFIGS = {
    "eb-garamond": FontConfig(
        "EB Garamond",
        ROOT / "vendor" / "fonts" / "EBGaramond-Regular.ttf",
        ROOT / "vendor" / "fonts" / "EBGaramond-Bold.ttf",
        "EBGaramond",
        "EBGaramond-Bold",
        "EBGaramond-Regular",
    ),
    "source-serif-4": FontConfig(
        "Source Serif 4",
        ROOT / "vendor" / "fonts" / "SourceSerif4-Regular.ttf",
        ROOT / "vendor" / "fonts" / "SourceSerif4-Semibold.ttf",
        "SourceSerif4",
        "SourceSerif4-Semibold",
        "SourceSerif4-Regular",
    ),
}
ACTIVE_FONT = FONT_CONFIGS["source-serif-4"]
ADDITIONAL_CHAPTER_TEXT_GAP = 0.0

PAGE_WIDTH = 5.5 * inch  # 396 pt
PAGE_HEIGHT = 8.5 * inch  # 612 pt
BODY_SIZE = 10.5
LEADING = 12.15
VERSE_GUTTER = 14.0
TEXT_WIDTH = 292.0
BODY_FRAME_WIDTH = VERSE_GUTTER + TEXT_WIDTH
BOTTOM_MARGIN = 34.0
LATER_TOP = 568.0
FIRST_TOP = 568.0


@dataclass(frozen=True)
class Book:
    code: str
    slug: str
    title: str
    section: str


BOOKS: tuple[Book, ...] = (
    Book("GEN", "genesis", "Genesis", "Old Testament"),
    Book("EXO", "exodus", "Exodus", "Old Testament"),
    Book("LEV", "leviticus", "Leviticus", "Old Testament"),
    Book("NUM", "numbers", "Numbers", "Old Testament"),
    Book("DEU", "deuteronomy", "Deuteronomy", "Old Testament"),
    Book("JOS", "joshua", "Joshua", "Old Testament"),
    Book("JDG", "judges", "Judges", "Old Testament"),
    Book("RUT", "ruth", "Ruth", "Old Testament"),
    Book("1SA", "1-samuel", "1 Samuel", "Old Testament"),
    Book("2SA", "2-samuel", "2 Samuel", "Old Testament"),
    Book("1KI", "1-kings", "1 Kings", "Old Testament"),
    Book("2KI", "2-kings", "2 Kings", "Old Testament"),
    Book("1CH", "1-chronicles", "1 Chronicles", "Old Testament"),
    Book("2CH", "2-chronicles", "2 Chronicles", "Old Testament"),
    Book("EZR", "ezra", "Ezra", "Old Testament"),
    Book("NEH", "nehemiah", "Nehemiah", "Old Testament"),
    Book("EST", "esther", "Esther", "Old Testament"),
    Book("JOB", "job", "Job", "Old Testament"),
    Book("PSA", "psalms", "Psalms", "Old Testament"),
    Book("PRO", "proverbs", "Proverbs", "Old Testament"),
    Book("ECC", "ecclesiastes", "Ecclesiastes", "Old Testament"),
    Book("SNG", "song-of-songs", "Song of Songs", "Old Testament"),
    Book("ISA", "isaiah", "Isaiah", "Old Testament"),
    Book("JER", "jeremiah", "Jeremiah", "Old Testament"),
    Book("LAM", "lamentations", "Lamentations", "Old Testament"),
    Book("EZK", "ezekiel", "Ezekiel", "Old Testament"),
    Book("DAN", "daniel", "Daniel", "Old Testament"),
    Book("HOS", "hosea", "Hosea", "Old Testament"),
    Book("JOL", "joel", "Joel", "Old Testament"),
    Book("AMO", "amos", "Amos", "Old Testament"),
    Book("OBA", "obadiah", "Obadiah", "Old Testament"),
    Book("JON", "jonah", "Jonah", "Old Testament"),
    Book("MIC", "micah", "Micah", "Old Testament"),
    Book("NAM", "nahum", "Nahum", "Old Testament"),
    Book("HAB", "habakkuk", "Habakkuk", "Old Testament"),
    Book("ZEP", "zephaniah", "Zephaniah", "Old Testament"),
    Book("HAG", "haggai", "Haggai", "Old Testament"),
    Book("ZEC", "zechariah", "Zechariah", "Old Testament"),
    Book("MAL", "malachi", "Malachi", "Old Testament"),
    Book("1ES", "1-esdras", "1 Esdras", "Apocrypha"),
    Book("2ES", "2-esdras", "2 Esdras", "Apocrypha"),
    Book("TOB", "tobit", "Tobit", "Apocrypha"),
    Book("JDT", "judith", "Judith", "Apocrypha"),
    Book("ESG", "additions-to-esther", "Additions to Esther", "Apocrypha"),
    Book("WIS", "wisdom-of-solomon", "Wisdom of Solomon", "Apocrypha"),
    Book("SIR", "sirach", "Sirach", "Apocrypha"),
    Book("BAR", "baruch", "Baruch", "Apocrypha"),
    Book(
        "S3Y",
        "song-of-the-three-holy-children",
        "Song of the Three Holy Children",
        "Apocrypha",
    ),
    Book("SUS", "susanna", "Susanna", "Apocrypha"),
    Book("BEL", "bel-and-the-dragon", "Bel and the Dragon", "Apocrypha"),
    Book("MAN", "prayer-of-manasseh", "Prayer of Manasseh", "Apocrypha"),
    Book("1MA", "1-maccabees", "1 Maccabees", "Apocrypha"),
    Book("2MA", "2-maccabees", "2 Maccabees", "Apocrypha"),
    Book("MAT", "matthew", "Matthew", "New Testament"),
    Book("MRK", "mark", "Mark", "New Testament"),
    Book("LUK", "luke", "Luke", "New Testament"),
    Book("JHN", "john", "John", "New Testament"),
    Book("ACT", "acts", "Acts", "New Testament"),
    Book("ROM", "romans", "Romans", "New Testament"),
    Book("1CO", "1-corinthians", "1 Corinthians", "New Testament"),
    Book("2CO", "2-corinthians", "2 Corinthians", "New Testament"),
    Book("GAL", "galatians", "Galatians", "New Testament"),
    Book("EPH", "ephesians", "Ephesians", "New Testament"),
    Book("PHP", "philippians", "Philippians", "New Testament"),
    Book("COL", "colossians", "Colossians", "New Testament"),
    Book("1TH", "1-thessalonians", "1 Thessalonians", "New Testament"),
    Book("2TH", "2-thessalonians", "2 Thessalonians", "New Testament"),
    Book("1TI", "1-timothy", "1 Timothy", "New Testament"),
    Book("2TI", "2-timothy", "2 Timothy", "New Testament"),
    Book("TIT", "titus", "Titus", "New Testament"),
    Book("PHM", "philemon", "Philemon", "New Testament"),
    Book("HEB", "hebrews", "Hebrews", "New Testament"),
    Book("JAS", "james", "James", "New Testament"),
    Book("1PE", "1-peter", "1 Peter", "New Testament"),
    Book("2PE", "2-peter", "2 Peter", "New Testament"),
    Book("1JN", "1-john", "1 John", "New Testament"),
    Book("2JN", "2-john", "2 John", "New Testament"),
    Book("3JN", "3-john", "3 John", "New Testament"),
    Book("JUD", "jude", "Jude", "New Testament"),
    Book("REV", "revelation", "Revelation", "New Testament"),
)


@dataclass(frozen=True)
class Event:
    kind: str
    value: str
    text: str = ""


FOOTNOTE_RE = re.compile(r"\\f\s.*?\\f\*", re.DOTALL)
CROSSREF_RE = re.compile(r"\\x\s.*?\\x\*", re.DOTALL)
WORD_RE = re.compile(r"\\\+?w\s+([^|\\]*?)(?:\|[^\\]*?)?\\\+?w\*")
MARKER_RE = re.compile(r"\\\+?[A-Za-z][A-Za-z0-9]*\*?")
ATTRIBUTE_RE = re.compile(r"\|[A-Za-z]+=(?:\"[^\"]*\"|'[^']*')")


def clean_usfm_text(value: str) -> str:
    """Strip USFM markup while retaining the displayed scripture wording."""
    value = FOOTNOTE_RE.sub("", value)
    value = CROSSREF_RE.sub("", value)
    # Word-level Strong's markup contains the visible word before the pipe.
    previous = None
    while value != previous:
        previous = value
        value = WORD_RE.sub(lambda match: match.group(1), value)
    value = ATTRIBUTE_RE.sub("", value)
    value = MARKER_RE.sub("", value)
    value = value.replace("¶", "")  # Reference design omits source paragraph pilcrows.
    value = value.replace("\u00a0", " ")
    value = re.sub(r"\s+", " ", value).strip()
    return value


def parse_usfm(path: Path) -> tuple[list[Event], dict[str, str]]:
    events: list[Event] = []
    metadata: dict[str, str] = {}
    for raw_line in path.read_text(encoding="utf-8-sig").splitlines():
        line = raw_line.strip()
        if not line:
            continue
        match = re.match(r"\\(\S+)\s*(.*)", line)
        if not match:
            continue
        marker, value = match.groups()
        if marker in {"id", "h", "toc1", "toc2", "toc3", "mt1", "mt2"}:
            metadata.setdefault(marker, clean_usfm_text(value))
        elif marker == "c":
            events.append(Event("chapter", value.strip()))
        elif marker == "v":
            verse_match = re.match(r"(\S+)\s*(.*)", value)
            if not verse_match:
                raise ValueError(f"Malformed verse in {path}: {raw_line}")
            number, verse_text = verse_match.groups()
            events.append(Event("verse", number, clean_usfm_text(verse_text)))
        elif marker == "d":
            text = clean_usfm_text(value)
            if text:
                events.append(Event("superscription", "", text))
        elif marker in {"s1", "ms1", "is1", "imt1"}:
            text = clean_usfm_text(value)
            if text:
                # The production fonts do not contain Hebrew. The English acrostic labels
                # retain the source's identifying wording without a fallback font.
                text = re.sub(r"^[\u0590-\u05ff]+\s*", "", text)
                events.append(Event("section", "", text))
        elif marker in {"ip", "p"} and value.strip():
            text = clean_usfm_text(value)
            if text:
                events.append(Event("prose", "", text))
    return events, metadata


def find_usfm(source_dir: Path, code: str) -> Path:
    matches = sorted(source_dir.glob(f"*-{code}eng-kjv.usfm"))
    if len(matches) != 1:
        raise FileNotFoundError(
            f"Expected one USFM source for {code} in {source_dir}, found {len(matches)}"
        )
    return matches[0]


def register_fonts() -> None:
    for path in (ACTIVE_FONT.regular_path, ACTIVE_FONT.bold_path):
        if not path.exists():
            raise FileNotFoundError(f"Missing required font: {path}")
    pdfmetrics.registerFont(TTFont(ACTIVE_FONT.regular_name, str(ACTIVE_FONT.regular_path)))
    pdfmetrics.registerFont(TTFont(ACTIVE_FONT.bold_name, str(ACTIVE_FONT.bold_path)))
    pdfmetrics.registerFontFamily(
        ACTIVE_FONT.regular_name,
        normal=ACTIVE_FONT.regular_name,
        bold=ACTIVE_FONT.bold_name,
        italic=ACTIVE_FONT.regular_name,
        boldItalic=ACTIVE_FONT.bold_name,
    )


def xml_text(text: str) -> str:
    return html.escape(text, quote=False)


BODY_STYLE = ParagraphStyle(
    "Scripture",
    fontName=ACTIVE_FONT.regular_name,
    fontSize=BODY_SIZE,
    leading=LEADING,
    alignment=TA_JUSTIFY,
    textColor=black,
    spaceBefore=0,
    spaceAfter=0,
    splitLongWords=False,
    allowWidows=1,
    allowOrphans=1,
)


class VerseFlowable(Flowable):
    """A splittable scripture paragraph with a separately drawn verse number."""

    def __init__(
        self,
        number: str,
        text: str | None = None,
        paragraph: Paragraph | None = None,
        show_number: bool = True,
    ) -> None:
        super().__init__()
        self.number = number
        self.paragraph = paragraph or Paragraph(xml_text(text or ""), BODY_STYLE)
        self.show_number = show_number
        self._paragraph_height = 0.0

    def wrap(self, avail_width: float, avail_height: float) -> tuple[float, float]:
        _, height = self.paragraph.wrap(TEXT_WIDTH, avail_height)
        self._paragraph_height = height
        self.width = min(avail_width, BODY_FRAME_WIDTH)
        self.height = height
        return self.width, self.height

    def split(self, avail_width: float, avail_height: float) -> list[Flowable]:
        parts = self.paragraph.split(TEXT_WIDTH, avail_height)
        if len(parts) <= 1:
            return []
        result: list[Flowable] = []
        for index, part in enumerate(parts):
            result.append(
                VerseFlowable(
                    self.number,
                    paragraph=part,
                    show_number=self.show_number and index == 0,
                )
            )
        return result

    def draw(self) -> None:
        self.paragraph.drawOn(self.canv, VERSE_GUTTER, 0)
        if self.show_number:
            self.canv.saveState()
            self.canv.setFillColor(black)
            self.canv.setFont(ACTIVE_FONT.regular_name, 7.5)
            # Three points of clear space between the number and scripture.
            number_x = VERSE_GUTTER - 3.0
            number_y = self.height - LEADING + 3.2
            self.canv.drawRightString(number_x, number_y, self.number)
            self.canv.restoreState()


class ScriptureDocTemplate(BaseDocTemplate):
    def __init__(self, filename: str, book: Book, **kwargs: object) -> None:
        super().__init__(
            filename,
            pagesize=(PAGE_WIDTH, PAGE_HEIGHT),
            leftMargin=0,
            rightMargin=0,
            topMargin=0,
            bottomMargin=0,
            title=f"{book.title} — KJV",
            author="",
            subject="King James Version scripture interior",
            creator="",
            **kwargs,
        )
        self.book = book


class EmbeddedFontCanvas(Canvas):
    """Canvas whose initial font is the selected embedded face, never Helvetica."""

    def __init__(self, *args: object, **kwargs: object) -> None:
        kwargs.setdefault("initialFontName", ACTIVE_FONT.regular_name)
        kwargs.setdefault("initialFontSize", BODY_SIZE)
        kwargs.setdefault("initialLeading", LEADING)
        super().__init__(*args, **kwargs)


def set_page_boxes(canvas: Canvas) -> None:
    canvas.setPageSize((PAGE_WIDTH, PAGE_HEIGHT))
    canvas.setCropBox((0, 0, PAGE_WIDTH, PAGE_HEIGHT))
    canvas.setTrimBox((0, 0, PAGE_WIDTH, PAGE_HEIGHT))


def header_font_size(title: str) -> float:
    size = 8.5
    while size > 6.5 and pdfmetrics.stringWidth(title.upper(), ACTIVE_FONT.regular_name, size) > 112:
        size -= 0.25
    return size


def draw_later_page(canvas: Canvas, doc: ScriptureDocTemplate) -> None:
    set_page_boxes(canvas)
    canvas.saveState()
    canvas.setFillColor(black)
    size = header_font_size(doc.book.title)
    canvas.setFont(ACTIVE_FONT.regular_name, size)
    header_x = 34.0 if doc.page % 2 == 0 else 42.0
    canvas.drawString(header_x, PAGE_HEIGHT - 29.0, doc.book.title.upper())
    canvas.setFont(ACTIVE_FONT.regular_name, 8.0)
    if doc.page % 2 == 0:
        canvas.drawString(34.0, 16.0, str(doc.page))
    else:
        canvas.drawRightString(PAGE_WIDTH - 34.0, 16.0, str(doc.page))
    canvas.restoreState()


def draw_first_page(canvas: Canvas, doc: ScriptureDocTemplate) -> None:
    set_page_boxes(canvas)


def title_size(title: str) -> float:
    size = 19.0
    available = 308.0
    while size > 13.0 and pdfmetrics.stringWidth(title.upper(), ACTIVE_FONT.bold_name, size) > available:
        size -= 0.25
    return size


def styles() -> dict[str, ParagraphStyle]:
    return {
        "title": ParagraphStyle(
            "BookTitle",
            fontName=ACTIVE_FONT.bold_name,
            fontSize=20,
            leading=24,
            alignment=TA_CENTER,
            textColor=black,
            spaceBefore=0,
            spaceAfter=0,
        ),
        "version": ParagraphStyle(
            "Version",
            fontName=ACTIVE_FONT.regular_name,
            fontSize=9,
            leading=11,
            alignment=TA_CENTER,
            textColor=Color(0.62, 0.62, 0.62),
            spaceBefore=0,
            spaceAfter=0,
        ),
        "chapter": ParagraphStyle(
            "Chapter",
            fontName=ACTIVE_FONT.bold_name,
            fontSize=12,
            leading=14.4,
            alignment=TA_CENTER,
            textColor=black,
            spaceBefore=12.15,
            spaceAfter=ADDITIONAL_CHAPTER_TEXT_GAP,
            keepWithNext=True,
        ),
        "opening_chapter": ParagraphStyle(
            "OpeningChapter",
            fontName=ACTIVE_FONT.bold_name,
            fontSize=12,
            leading=14.4,
            alignment=TA_CENTER,
            textColor=black,
            spaceBefore=0,
            spaceAfter=ADDITIONAL_CHAPTER_TEXT_GAP,
            keepWithNext=True,
        ),
        "superscription": ParagraphStyle(
            "Superscription",
            fontName=ACTIVE_FONT.regular_name,
            fontSize=9.25,
            leading=10.8,
            alignment=TA_CENTER,
            textColor=black,
            leftIndent=12,
            rightIndent=12,
            spaceBefore=2.5,
            spaceAfter=2.5,
            keepWithNext=True,
        ),
        "section": ParagraphStyle(
            "Section",
            fontName=ACTIVE_FONT.bold_name,
            fontSize=9.25,
            leading=11.2,
            alignment=TA_CENTER,
            textColor=black,
            leftIndent=8,
            rightIndent=8,
            spaceBefore=6,
            spaceAfter=3,
            keepWithNext=True,
        ),
        "prose": ParagraphStyle(
            "Prose",
            fontName=ACTIVE_FONT.regular_name,
            fontSize=BODY_SIZE,
            leading=LEADING,
            alignment=TA_JUSTIFY,
            textColor=black,
            leftIndent=VERSE_GUTTER,
            rightIndent=0,
            spaceBefore=0,
            spaceAfter=LEADING * 0.5,
        ),
    }


def build_story(book: Book, events: Sequence[Event]) -> list[Flowable]:
    style = styles()
    style["title"].fontSize = title_size(book.title)
    style["title"].leading = max(18.0, style["title"].fontSize + 5.0)
    story: list[Flowable] = [
        Paragraph(xml_text(book.title.upper()), style["title"]),
        Spacer(1, 1.8),
        Paragraph("KJV", style["version"]),
        Spacer(1, 15.375),
    ]

    trailing_verse_indexes = [
        index for index, event in enumerate(events) if event.kind == "verse"
    ][-3:]
    balanced_ending_start = (
        trailing_verse_indexes[0]
        if len(trailing_verse_indexes) == 3
        and trailing_verse_indexes == list(range(trailing_verse_indexes[0], len(events)))
        else None
    )

    first_chapter_seen = False
    for index, event in enumerate(events):
        if balanced_ending_start is not None and index == balanced_ending_start:
            story.append(
                KeepTogether(
                    [
                        VerseFlowable(trailing.value, trailing.text)
                        for trailing in events[balanced_ending_start:]
                    ]
                )
            )
            break
        if event.kind == "chapter":
            chapter_style = style["opening_chapter"] if not first_chapter_seen else style["chapter"]
            story.append(Paragraph(f"CHAPTER {xml_text(event.value)}", chapter_style))
            first_chapter_seen = True
        elif event.kind == "verse":
            story.append(VerseFlowable(event.value, event.text))
        elif event.kind == "superscription":
            story.append(Paragraph(xml_text(event.text), style["superscription"]))
        elif event.kind == "section":
            story.append(Paragraph(xml_text(event.text), style["section"]))
        elif event.kind == "prose":
            story.append(Paragraph(xml_text(event.text), style["prose"]))
    return story


def make_document(path: Path, book: Book, events: Sequence[Event]) -> None:
    first_bottom = 46.15
    first_frame = Frame(
        38.0,
        first_bottom,
        320.0,
        FIRST_TOP - first_bottom,
        leftPadding=0,
        rightPadding=0,
        topPadding=0,
        bottomPadding=0,
        id="FirstFrame",
    )
    verso_frame = Frame(
        34.0,
        BOTTOM_MARGIN,
        BODY_FRAME_WIDTH,
        LATER_TOP - BOTTOM_MARGIN,
        leftPadding=0,
        rightPadding=0,
        topPadding=0,
        bottomPadding=0,
        id="VersoFrame",
    )
    recto_frame = Frame(
        42.0,
        BOTTOM_MARGIN,
        BODY_FRAME_WIDTH,
        LATER_TOP - BOTTOM_MARGIN,
        leftPadding=0,
        rightPadding=0,
        topPadding=0,
        bottomPadding=0,
        id="RectoFrame",
    )
    doc = ScriptureDocTemplate(
        str(path),
        book,
        pageCompression=1,
        pdfVersion=(1, 4),
    )
    doc.addPageTemplates(
        [
            PageTemplate(
                id="First",
                frames=[first_frame],
                onPage=draw_first_page,
                autoNextPageTemplate="Verso",
            ),
            PageTemplate(
                id="Verso",
                frames=[verso_frame],
                onPage=draw_later_page,
                autoNextPageTemplate="Recto",
            ),
            PageTemplate(
                id="Recto",
                frames=[recto_frame],
                onPage=draw_later_page,
                autoNextPageTemplate="Verso",
            ),
        ]
    )
    doc.build(build_story(book, events), canvasmaker=EmbeddedFontCanvas)
    remove_fallback_font_and_neutralize_metadata(path)


def remove_fallback_font_and_neutralize_metadata(path: Path) -> None:
    """Remap ReportLab's initial font to the embedded face and neutralize metadata."""
    writer = PdfWriter(clone_from=str(path))
    writer.pdf_header = "%PDF-1.4"
    for page in writer.pages:
        resources = page.get("/Resources")
        if not resources:
            continue
        resources = resources.get_object()
        fonts = resources.get("/Font")
        if not fonts:
            continue
        fonts = fonts.get_object()
        regular_reference = next(
            (
                reference
                for reference in fonts.values()
                if str(reference.get_object().get("/BaseFont", "")).endswith(
                    ACTIVE_FONT.pdf_regular_suffix
                )
            ),
            None,
        )
        if regular_reference is None:
            raise ValueError(f"Embedded regular font resource missing from {path}")
        for key, reference in list(fonts.items()):
            font = reference.get_object()
            if str(font.get("/BaseFont", "")) == "/Helvetica":
                # The content streams contain harmless initial /F1 font-setting
                # operators. Mapping F1 to the already embedded regular face
                # keeps those streams valid without retaining a fallback font.
                fonts[key] = regular_reference
    writer.add_metadata(
        {
            "/Title": f"{path.stem}",
            "/Subject": "King James Version scripture interior",
            "/Author": "",
            "/Creator": "",
            "/Producer": "",
        }
    )
    temporary_path = path.with_suffix(".postflight.pdf")
    with temporary_path.open("wb") as handle:
        writer.write(handle)
    temporary_path.replace(path)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def generate_book(
    book: Book,
    index: int,
    source_dir: Path,
    output_dir: Path,
) -> dict[str, object]:
    source_path = find_usfm(source_dir, book.code)
    events, metadata = parse_usfm(source_path)
    chapters = [event for event in events if event.kind == "chapter"]
    verses = [event for event in events if event.kind == "verse"]
    if not chapters or not verses:
        raise ValueError(f"No chapter/verse content parsed from {source_path}")
    output_path = output_dir / f"{index:02d}-kjv-{book.slug}.pdf"
    make_document(output_path, book, events)
    return {
        "number": index,
        "section": book.section,
        "code": book.code,
        "title": book.title,
        "filename": output_path.name,
        "source": source_path.name,
        "source_sha256": sha256(source_path),
        "pdf_sha256": sha256(output_path),
        "chapters": len(chapters),
        "verses": len(verses),
        "source_title": metadata.get("toc2", metadata.get("h", "")),
        "first_reference": f"{chapters[0].value}:{verses[0].value}",
        "last_chapter": chapters[-1].value,
        "last_verse": verses[-1].value,
    }


def select_books(values: Iterable[str]) -> list[tuple[int, Book]]:
    requested = {value.lower() for value in values}
    selected = [
        (index, book)
        for index, book in enumerate(BOOKS, start=1)
        if not requested
        or book.code.lower() in requested
        or book.slug.lower() in requested
        or str(index) in requested
    ]
    if requested and not selected:
        raise ValueError(f"No books matched: {', '.join(sorted(requested))}")
    return selected


def write_manifest(output_dir: Path, records: list[dict[str, object]]) -> None:
    manifest = {
        "translation": "King James Version + Apocrypha",
        "abbreviation": "KJV",
        "source": "https://ebible.org/eng-kjv/",
        "source_package": "eng-kjv_usfm.zip",
        "public_domain": True,
        "typeface": ACTIVE_FONT.family_label,
        "additional_chapter_text_gap_points": ADDITIONAL_CHAPTER_TEXT_GAP,
        "book_count": len(records),
        "books": records,
    }
    (output_dir / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def main(argv: Sequence[str] | None = None) -> int:
    global ACTIVE_FONT, ADDITIONAL_CHAPTER_TEXT_GAP

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--book",
        action="append",
        default=[],
        help="Generate only a code, slug, or number (repeatable); default: all 80",
    )
    parser.add_argument("--source-dir", type=Path, default=DEFAULT_SOURCE_DIR)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    parser.add_argument(
        "--font",
        choices=sorted(FONT_CONFIGS),
        default="source-serif-4",
        help="Embedded typeface; default: source-serif-4",
    )
    parser.add_argument(
        "--additional-chapter-text-gap",
        type=float,
        default=0.0,
        help="Extra points between each chapter heading and its first verse",
    )
    args = parser.parse_args(argv)

    ACTIVE_FONT = FONT_CONFIGS[args.font]
    ADDITIONAL_CHAPTER_TEXT_GAP = max(0.0, args.additional_chapter_text_gap)
    BODY_STYLE.fontName = ACTIVE_FONT.regular_name
    register_fonts()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    selected = select_books(args.book)
    records: list[dict[str, object]] = []
    for index, book in selected:
        record = generate_book(book, index, args.source_dir, args.output_dir)
        records.append(record)
        print(
            f"[{index:02d}/80] {book.title}: "
            f"{record['chapters']} chapters, {record['verses']} verses -> {record['filename']}",
            flush=True,
        )
    write_manifest(args.output_dir, records)
    return 0


if __name__ == "__main__":
    sys.exit(main())
