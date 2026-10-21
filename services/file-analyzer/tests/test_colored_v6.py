"""Focused V6 commercial-coverage checks; frozen V5 tests remain separate."""

from __future__ import annotations

import fitz
import pytest

from app.models import AnalysisArtifact, CoverageTier
from app.processors.colored_print import ColoredPrintProcessor
from app.processors.colored_print_v6 import ALGORITHM_VERSION, ColoredPrintV6Processor
from test_colored_print import context, pdf, solid_pixmap, tier


@pytest.fixture
def tiers() -> list[CoverageTier]:
    return [
        tier("colored_blank", None, None, "blank_content"),
        tier("colored_minimum", 0.01, 17.29, "percentage_range"),
        tier("colored_quarter", 17.30, 26.73, "percentage_range"),
        tier("colored_medium", 26.74, 40.97, "percentage_range"),
        tier("colored_whole", 40.98, 100, "percentage_range"),
    ]


def analyze(content: bytes, tiers: list[CoverageTier], *, converted_docx: bool = False):
    claim = context(tiers, 1)
    if converted_docx:
        claim = claim.model_copy(update={"extension": "docx"})
    return ColoredPrintV6Processor().process(
        claim,
        AnalysisArtifact(content=content, source="validated_preview" if converted_docx else "validated_original"),
    )


@pytest.mark.parametrize("rgb", [(0, 0, 0), (64, 64, 64)])
def test_native_black_text_adds_exact_rendered_coverage_without_changing_monochrome(
    tiers: list[CoverageTier], rgb: tuple[int, int, int]
) -> None:
    content = pdf([lambda page: page.insert_text(
        (20, 80), "Visible native text", fontsize=30,
        color=tuple(channel / 255 for channel in rgb),
    )])
    result = analyze(content, tiers)
    page = result.page_results[0]
    payload = page["analysis_payload"]
    evidence = payload["evidence"]
    assert result.summary["algorithm_version"] == ALGORITHM_VERSION
    assert payload["algorithm_version"] == ALGORITHM_VERSION
    assert page["colored_pricing_coverage_pct"] > 0
    assert payload["page_classification"] == "MONOCHROME"
    assert payload["pricing_family"] == "bw"
    assert evidence["pricing_qualifying_pixel_count"] == 0
    assert evidence["commercial_non_white_pixel_count"] == evidence["excluded_native_near_black_text_pixel_count"]
    v5_result = ColoredPrintProcessor().process(
        context(tiers, 1), AnalysisArtifact(content=content, source="validated_original")
    )
    assert page["colored_coverage_pct"] == v5_result.page_results[0]["colored_coverage_pct"]
    assert page["black_coverage_pct"] == v5_result.page_results[0]["black_coverage_pct"]
    assert {key: value for key, value in evidence.items() if key not in (
        "commercial_non_white_pixel_count", "commercial_render_pixel_count"
    )} == v5_result.page_results[0]["analysis_payload"]["evidence"]
    with fitz.open(stream=content, filetype="pdf") as document:
        pixmap = document[0].get_pixmap(matrix=fitz.Matrix(4 / 3, 4 / 3), colorspace=fitz.csRGB, alpha=False)
        expected = 100 * (pixmap.width * pixmap.height - pixmap.color_count(colors=True)[b"\xff\xff\xff"]) / (pixmap.width * pixmap.height)
    assert page["colored_pricing_coverage_pct"] == pytest.approx(expected, abs=0.01)


def test_black_text_can_advance_mixed_color_tier_without_double_counting(
    tiers: list[CoverageTier],
) -> None:
    def graphic(page: fitz.Page) -> None:
        page.draw_rect(fitz.Rect(0, 0, 48, 400), color=None, fill=(1, 0, 0))

    def mixed(page: fitz.Page) -> None:
        graphic(page)
        for row in range(6):
            page.insert_text((70, 60 + row * 45), "BLACK TEXT", fontsize=30, color=(0, 0, 0))

    plain = analyze(pdf([graphic]), tiers).page_results[0]
    content = pdf([mixed])
    result = analyze(content, tiers)
    page = result.page_results[0]
    assert plain["analysis_payload"]["colored_tier_code"] == "colored_minimum"
    assert page["analysis_payload"]["colored_tier_code"] in ("colored_quarter", "colored_medium", "colored_whole")
    assert page["analysis_payload"]["page_classification"] == "ACTUAL_COLOR"
    assert page["colored_pricing_coverage_pct"] > plain["colored_pricing_coverage_pct"]
    assert page["colored_coverage_pct"] == plain["colored_coverage_pct"]

    def overlay(page: fitz.Page) -> None:
        page.draw_rect(fitz.Rect(0, 0, 150, 400), color=None, fill=(1, 0, 0))
        page.insert_text((20, 80), "Ink", fontsize=30, color=(0, 0, 0))

    background = analyze(pdf([lambda page: page.draw_rect(
        fitz.Rect(0, 0, 150, 400), color=None, fill=(1, 0, 0)
    )]), tiers).page_results[0]
    overlaid = analyze(pdf([overlay]), tiers).page_results[0]
    assert overlaid["colored_pricing_coverage_pct"] == background["colored_pricing_coverage_pct"]


def test_raster_colored_text_blank_and_invisible_ocr_keep_their_meaning(
    tiers: list[CoverageTier],
) -> None:
    raster = analyze(pdf([lambda page: page.insert_image(
        fitz.Rect(0, 0, 60, 400), pixmap=solid_pixmap((20, 80, 160))
    )]), tiers).page_results[0]
    assert raster["colored_pricing_coverage_pct"] == pytest.approx(20, abs=0.1)
    assert raster["analysis_payload"]["page_classification"] == "ACTUAL_COLOR"
    colored_text = analyze(pdf([lambda page: page.insert_text(
        (20, 80), "Colored text", fontsize=30, color=(1, 0, 0)
    )]), tiers).page_results[0]
    assert colored_text["colored_pricing_coverage_pct"] > 0
    assert colored_text["analysis_payload"]["page_classification"] == "ACTUAL_COLOR"
    blank = analyze(pdf([lambda page: page.insert_text(
        (20, 80), "Hidden OCR", render_mode=3
    )]), tiers).page_results[0]
    assert blank["colored_pricing_coverage_pct"] == 0
    assert blank["analysis_payload"]["page_classification"] == "BLANK"
    hidden = analyze(pdf([lambda page: (
        page.insert_text((20, 80), "Covered text", fontsize=30, color=(0, 0, 0)),
        page.draw_rect(fitz.Rect(0, 0, 300, 400), color=None, fill=(1, 1, 1)),
    )]), tiers).page_results[0]
    assert hidden["colored_pricing_coverage_pct"] == 0
    assert hidden["analysis_payload"]["page_classification"] == "BLANK"


def test_rotated_and_docx_canonical_pdf_paths(tiers: list[CoverageTier]) -> None:
    document = fitz.open()
    page = document.new_page(width=300, height=400)
    page.insert_text((20, 80), "Converted DOCX text", fontsize=30, color=(0, 0, 0))
    page.set_rotation(90)
    content = document.tobytes()
    document.close()
    result = analyze(content, tiers, converted_docx=True)
    assert result.page_results[0]["colored_pricing_coverage_pct"] > 0
    assert result.page_results[0]["analysis_payload"]["page_classification"] == "MONOCHROME"
    assert result.summary["artifact_source"] == "validated_preview"


def test_v5_processor_contract_is_unchanged(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.insert_text((20, 80), "Black text", fontsize=30)])
    result = ColoredPrintProcessor().process(
        context(tiers, 1), AnalysisArtifact(content=content, source="validated_original")
    )
    assert result.summary["algorithm_version"] == "colored-printable-color-v5"
    assert result.page_results[0]["colored_pricing_coverage_pct"] == 0
