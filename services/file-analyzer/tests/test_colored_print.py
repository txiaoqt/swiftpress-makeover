from __future__ import annotations

from decimal import Decimal
from uuid import UUID

import fitz
import pytest

from app.models import AnalysisArtifact, ClaimContext, CoverageTier
from app.processors.bw_print import ImageRegion, LayoutRegion, PageObservation
from app.processors.colored_print import (
    ALGORITHM_VERSION,
    RGB_CHROMA_NOISE_TOLERANCE,
    ColorDetectionState,
    ColorEvidence,
    ColoredPageClassification,
    ColoredPrintProcessor,
    classify_observations,
    colored_tier_code,
    rendered_color_evidence,
    resolve_page_classification,
)


def tier(code: str, minimum: float | None, maximum: float | None, trigger: str) -> CoverageTier:
    return CoverageTier(
        coverage_tier_id=UUID(int=sum((index + 1) * ord(char) for index, char in enumerate(code))),
        tier_code=code,
        display_name=code,
        trigger_type=trigger,
        minimum_coverage_pct=minimum,
        maximum_coverage_pct=maximum,
    )


@pytest.fixture
def tiers() -> list[CoverageTier]:
    return [
        tier("colored_blank", None, None, "blank_content"),
        tier("colored_minimum", 0.01, 8.57, "percentage_range"),
        tier("colored_quarter", 8.58, 13.29, "percentage_range"),
        tier("colored_medium", 13.30, 19.95, "percentage_range"),
        tier("colored_whole", 19.96, 100, "percentage_range"),
    ]


def observation(
    page: int = 1,
    occupancy: float = 25,
    *,
    text: int = 20,
    images: tuple[ImageRegion, ...] = (),
    vectors: tuple[LayoutRegion, ...] = (),
    black: str = "2.00",
) -> PageObservation:
    return PageObservation(
        page_number=page,
        page_width=100,
        page_height=100,
        black_coverage_pct=Decimal(black),
        native_text_characters=text,
        image_regions=images,
        vector_region_count=len(vectors),
        text_flow_regions=(LayoutRegion(0, 0, 100, occupancy),) if occupancy else (),
        vector_regions=vectors,
        visible_vector_mark_count=len(vectors),
    )


def pdf(configurations: list[object]) -> bytes:
    document = fitz.open()
    for configuration in configurations:
        page = document.new_page(width=300, height=400)
        if callable(configuration):
            configuration(page)
    content = document.tobytes()
    document.close()
    return content


def context(tiers: list[CoverageTier], pages: int, extension: str = "pdf") -> ClaimContext:
    return ClaimContext(
        analysis_id=UUID(int=701), file_id=UUID(int=702), submission_id=UUID(int=703),
        service_code="colored_print", extension=extension, mime_type="application/pdf",
        page_count=pages, original_bucket="order-files", original_object_path="source.pdf",
        preview_bucket="order-files" if extension == "docx" else None,
        preview_object_path="canonical.pdf" if extension == "docx" else None,
        engine_version="afa-test", coverage_tiers=tiers,
    )


def result_payload(result: dict[str, object]) -> dict[str, object]:
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    return payload


def test_genuine_blank_page_is_preserved_and_free(tiers: list[CoverageTier]) -> None:
    result = ColoredPrintProcessor().process(context(tiers, 1), AnalysisArtifact(content=pdf([None]), source="validated_original"))
    assert result.summary["blank_page_count"] == 1
    assert result_payload(result.page_results[0])["page_classification"] == "BLANK"


def test_all_white_raster_is_blank(tiers: list[CoverageTier]) -> None:
    pixmap = fitz.Pixmap(fitz.csRGB, fitz.IRect(0, 0, 20, 20), False)
    pixmap.clear_with(255)
    image = pixmap.tobytes("png")
    result = ColoredPrintProcessor().process(context(tiers, 1), AnalysisArtifact(content=pdf([lambda page: page.insert_image(fitz.Rect(20, 20, 100, 100), stream=image)]), source="validated_original"))
    assert result_payload(result.page_results[0])["page_classification"] == "BLANK"


def test_black_text_is_monochrome_without_antialias_color_coverage(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.insert_text((20, 40), "Black text", color=(0, 0, 0))])
    result = ColoredPrintProcessor().process(context(tiers, 1), AnalysisArtifact(content=content, source="validated_original"))
    assert result_payload(result.page_results[0])["page_classification"] == "MONOCHROME"
    assert result.page_results[0]["colored_coverage_pct"] == 0


def test_genuine_gray_text_is_actual_color(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.insert_text((20, 40), "Gray text", color=(0.4, 0.4, 0.4))])
    result = ColoredPrintProcessor().process(context(tiers, 1), AnalysisArtifact(content=content, source="validated_original"))
    assert result_payload(result.page_results[0])["page_classification"] == "ACTUAL_COLOR"
    assert result.page_results[0]["colored_coverage_pct"] > 0


def test_grayscale_image_is_actual_color(tiers: list[CoverageTier]) -> None:
    pixmap = fitz.Pixmap(fitz.csGRAY, fitz.IRect(0, 0, 20, 20), False); pixmap.clear_with(90)
    content = pdf([lambda page: page.insert_image(fitz.Rect(20, 20, 120, 120), stream=pixmap.tobytes("png"))])
    result = ColoredPrintProcessor().process(context(tiers, 1), AnalysisArtifact(content=content, source="validated_original"))
    assert result_payload(result.page_results[0])["page_classification"] == "ACTUAL_COLOR"


def test_neutral_vector_is_actual_color(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.draw_rect(fitz.Rect(20, 20, 100, 100), color=(0.5, 0.5, 0.5), fill=(0.5, 0.5, 0.5))])
    result = ColoredPrintProcessor().process(context(tiers, 1), AnalysisArtifact(content=content, source="validated_original"))
    assert result_payload(result.page_results[0])["page_classification"] == "ACTUAL_COLOR"


@pytest.mark.parametrize("accent", [(0.5, 0.5, 0.5), (1, 0, 0)])
def test_black_plus_gray_or_chromatic_counts_only_the_accent(
    tiers: list[CoverageTier], accent: tuple[float, float, float]
) -> None:
    def accent_only(page: fitz.Page) -> None:
        page.draw_rect(fitz.Rect(20, 20, 120, 120), color=accent, fill=accent)

    def accent_plus_black(page: fitz.Page) -> None:
        accent_only(page)
        page.draw_rect(fitz.Rect(160, 20, 260, 120), color=(0, 0, 0), fill=(0, 0, 0))

    artifact_only = AnalysisArtifact(content=pdf([accent_only]), source="validated_original")
    artifact_mixed = AnalysisArtifact(content=pdf([accent_plus_black]), source="validated_original")
    only = ColoredPrintProcessor().process(context(tiers, 1), artifact_only).page_results[0]
    mixed = ColoredPrintProcessor().process(context(tiers, 1), artifact_mixed).page_results[0]
    assert result_payload(mixed)["page_classification"] == "ACTUAL_COLOR"
    assert abs(float(mixed["colored_coverage_pct"]) - float(only["colored_coverage_pct"])) <= 0.01


@pytest.mark.parametrize("kind", ["text", "image", "vector"])
def test_colored_text_image_and_vector_are_actual_color(tiers: list[CoverageTier], kind: str) -> None:
    def configure(page: fitz.Page) -> None:
        if kind == "text": page.insert_text((20, 40), "Blue", color=(0, 0, 1))
        elif kind == "vector": page.draw_rect(fitz.Rect(20, 20, 100, 100), color=(1, 0, 0), fill=(1, 0, 0))
        else:
            pixmap = fitz.Pixmap(fitz.csRGB, fitz.IRect(0, 0, 20, 20), False)
            pixmap.set_rect(pixmap.irect, (0, 160, 255))
            page.insert_image(fitz.Rect(20, 20, 120, 120), stream=pixmap.tobytes("png"))
    result = ColoredPrintProcessor().process(context(tiers, 1), AnalysisArtifact(content=pdf([configure]), source="validated_original"))
    assert result_payload(result.page_results[0])["page_classification"] == "ACTUAL_COLOR"


def test_mixed_document_preserves_source_order_and_blank_pages(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.insert_text((20, 40), "Black"), None, lambda page: page.insert_text((20, 40), "Red", color=(1, 0, 0))])
    result = ColoredPrintProcessor().process(context(tiers, 3), AnalysisArtifact(content=content, source="validated_original"))
    assert [page["page_number"] for page in result.page_results] == [1, 2, 3]
    assert [result_payload(page)["page_classification"] for page in result.page_results] == ["MONOCHROME", "BLANK", "ACTUAL_COLOR"]


def test_chroma_tolerance_is_small_named_and_deterministic() -> None:
    assert RGB_CHROMA_NOISE_TOLERANCE == 3
    assert resolve_page_classification(is_blank=False, color_state=ColorDetectionState.NOT_DETECTED) is ColoredPageClassification.MONOCHROME


def test_uncertain_color_fails_to_actual_color() -> None:
    assert resolve_page_classification(is_blank=False, color_state=ColorDetectionState.UNCERTAIN) is ColoredPageClassification.ACTUAL_COLOR


def test_pricing_occupancy_is_independent_from_chromatic_pixel_load(tiers: list[CoverageTier]) -> None:
    classified = classify_observations([observation(occupancy=40)], [ColorEvidence(ColorDetectionState.DETECTED, Decimal("0.01"), 1, 1, 0, 0)], tiers)[0]
    payload = result_payload(classified)
    assert payload["commercial_coverage_pct"] == 40.0
    assert classified["colored_coverage_pct"] == 0.01


def test_tiny_positive_color_evidence_is_minimum_not_blank(tiers: list[CoverageTier]) -> None:
    classified = classify_observations(
        [observation(occupancy=1)],
        [ColorEvidence(ColorDetectionState.DETECTED, Decimal("0.00"), 1, 1, 0, 0)],
        tiers,
    )[0]
    assert result_payload(classified)["page_classification"] == "ACTUAL_COLOR"
    assert result_payload(classified)["colored_tier_code"] == "colored_minimum"


@pytest.mark.parametrize(("coverage", "expected"), [("0.00", "colored_minimum"), ("8.57", "colored_minimum"), ("8.58", "colored_quarter"), ("13.29", "colored_quarter"), ("13.30", "colored_medium"), ("19.92", "colored_medium"), ("19.95", "colored_medium"), ("19.96", "colored_whole"), ("100.00", "colored_whole")])
def test_colored_occupancy_boundaries(coverage: str, expected: str) -> None:
    assert colored_tier_code(False, Decimal(coverage)) == expected


def test_monochrome_retains_bw_signals_but_actual_color_isolates_them(tiers: list[CoverageTier]) -> None:
    image = ImageRegion(0, 0, 60, 100, "visual", rendered_visible_mark=True)
    observed = observation(occupancy=60, text=10, images=(image,))
    mono, color = classify_observations([observed, observed], [ColorEvidence(ColorDetectionState.NOT_DETECTED, Decimal("0"), 0, 0, 0, 0), ColorEvidence(ColorDetectionState.DETECTED, Decimal("5"), 10, 1, 0, 0)], tiers)
    assert result_payload(mono)["visual_surcharge_tier"] == "HIGH"
    assert result_payload(color)["visual_surcharge_tier"] is None
    assert result_payload(color)["logo_state"] == "NOT_DETECTED"


def test_repeat_output_is_deterministic(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.insert_text((20, 40), "Green", color=(0, 0.5, 0))])
    artifact = AnalysisArtifact(content=content, source="validated_original")
    assert ColoredPrintProcessor().process(context(tiers, 1), artifact) == ColoredPrintProcessor().process(context(tiers, 1), artifact)


@pytest.mark.parametrize(("extension", "source"), [("pdf", "validated_original"), ("docx", "validated_preview")])
def test_direct_pdf_and_docx_canonical_pdf_use_same_processor(tiers: list[CoverageTier], extension: str, source: str) -> None:
    result = ColoredPrintProcessor().process(context(tiers, 1, extension), AnalysisArtifact(content=pdf([lambda page: page.insert_text((20, 40), "Blue", color=(0, 0, 1))]), source=source))  # type: ignore[arg-type]
    assert result.summary["algorithm_version"] == ALGORITHM_VERSION
    assert result.summary["artifact_source"] == source


def test_all_blank_result_has_zero_printable_pages(tiers: list[CoverageTier]) -> None:
    result = ColoredPrintProcessor().process(context(tiers, 2), AnalysisArtifact(content=pdf([None, None]), source="validated_original"))
    assert result.summary["printable_page_count"] == 0
    assert result.summary["blank_page_count"] == 2


def test_color_load_is_inventory_signal_not_pricing_tier() -> None:
    document = fitz.open(stream=pdf([lambda page: page.draw_rect(fitz.Rect(20, 20, 30, 30), fill=(1, 0, 0))]), filetype="pdf")
    try: evidence = rendered_color_evidence(document[0])
    finally: document.close()
    assert evidence.state is ColorDetectionState.DETECTED and evidence.coverage_pct > 0 and evidence.qualifying_pixel_count > 0
