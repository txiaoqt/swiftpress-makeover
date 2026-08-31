from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal
from typing import Callable
from uuid import UUID

import fitz
import numpy as np
import pytest

from app.models import AnalysisArtifact, ClaimContext, CoverageTier
from app.processors.bw_print import (
    ALGORITHM_VERSION,
    BwPrintProcessor,
    DetectionState,
    ImageRegion,
    LayoutRegion,
    PageObservation,
    _grayscale_darkness,
    _looks_like_qr_bitmap,
    _observe,
    _span_is_bold,
    classify_base_tier,
    classify_observations,
    commercial_coverage_percentage,
    is_blank_page,
    printable_content_area,
    visual_union_percentage,
)


@pytest.mark.parametrize(
    "samples",
    [
        pytest.param(bytes([0, 1, 63, 64, 127, 128, 254, 255]), id="edge-values"),
        pytest.param(bytes([0]) * 4096, id="all-black"),
        pytest.param(bytes([255]) * 4096, id="all-white"),
        pytest.param(bytes([0, 255]) * 4096, id="alternating-black-white"),
        pytest.param(
            bytes((index * 73 + 19) % 256 for index in range(10_000)),
            id="deterministic-arbitrary",
        ),
    ],
)
def test_grayscale_darkness_matches_original_integer_accumulation(samples: bytes) -> None:
    expected = sum(255 - sample for sample in samples)
    assert _grayscale_darkness(memoryview(samples)) == expected


def test_grayscale_darkness_uses_wide_exact_accumulation() -> None:
    samples = bytes(17_000_000)
    expected = 255 * len(samples)
    assert expected > np.iinfo(np.uint32).max
    assert _grayscale_darkness(memoryview(samples)) == expected


def tier(
    code: str,
    minimum: float | None,
    maximum: float | None,
    trigger: str = "percentage_range",
) -> CoverageTier:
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
        tier("bw_blank", None, None, "blank_content"),
        tier("bw_minimum", 0, 25),
        tier("bw_quarter", 25.01, 50),
        tier("bw_half", 50.01, 75),
        tier("bw_whole", 75.01, 100),
        tier("bw_visual_content", None, None, "graphic_presence"),
        tier("bw_visual_low", None, None, "graphic_presence"),
        tier("bw_visual_high", None, None, "graphic_presence"),
        tier("bw_logo", None, None, "graphic_presence"),
    ]


@pytest.mark.parametrize(
    ("coverage", "expected"),
    [
        ("0.00", "bw_minimum"),
        ("25.00", "bw_minimum"),
        ("25.01", "bw_quarter"),
        ("50.00", "bw_quarter"),
        ("50.01", "bw_half"),
        ("75.00", "bw_half"),
        ("75.01", "bw_whole"),
        ("100.00", "bw_whole"),
    ],
)
def test_approved_continuous_boundaries(
    tiers: list[CoverageTier], coverage: str, expected: str
) -> None:
    assert classify_base_tier(Decimal(coverage), tiers, visual_only=False).tier_code == expected


def observation(
    *,
    page_number: int = 1,
    black_coverage: str = "6.00",
    commercial_coverage: float = 40.0,
    text: int = 100,
    regions: tuple[ImageRegion, ...] = (),
    vector_regions: tuple[LayoutRegion, ...] = (),
    vector_region_count: int = 0,
    printable_area: LayoutRegion | None = None,
    native_text_regions: tuple[LayoutRegion, ...] = (),
) -> PageObservation:
    text_regions = (
        (LayoutRegion(0, 0, 100, commercial_coverage),)
        if commercial_coverage > 0
        else ()
    )
    return PageObservation(
        page_number=page_number,
        page_width=100,
        page_height=100,
        black_coverage_pct=Decimal(black_coverage),
        native_text_characters=text,
        image_regions=regions,
        printable_area=printable_area,
        vector_region_count=vector_region_count,
        text_flow_regions=text_regions,
        vector_regions=vector_regions,
        native_text_regions=native_text_regions,
    )


def make_pdf(configure: Callable[[fitz.Page], None]) -> bytes:
    document = fitz.open()
    page = document.new_page(width=300, height=400)
    configure(page)
    content = document.tobytes()
    document.close()
    return content


def make_multi_page_pdf(configurations: list[Callable[[fitz.Page], None]]) -> bytes:
    document = fitz.open()
    for configure in configurations:
        configure(document.new_page(width=300, height=400))
    content = document.tobytes()
    document.close()
    return content


def claim_context(tiers: list[CoverageTier], page_count: int, *, extension: str = "pdf") -> ClaimContext:
    claimed_at = datetime(2026, 1, 1, tzinfo=timezone.utc)
    return ClaimContext(
        analysis_id=UUID(int=1001),
        file_id=UUID(int=1002),
        submission_id=UUID(int=1003),
        service_code="bw_print",
        extension=extension,
        mime_type=(
            "application/pdf"
            if extension == "pdf"
            else "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        ),
        page_count=page_count,
        original_bucket="private",
        original_object_path="customer/document.pdf",
        preview_bucket="private" if extension == "docx" else None,
        preview_object_path="customer/document-preview.pdf" if extension == "docx" else None,
        engine_version="afa-test-v2",
        worker_id="bw-test-worker",
        attempt_count=1,
        queued_at=claimed_at,
        lease_expires_at=claimed_at,
        coverage_tiers=tiers,
    )


def observe_pdf(configure: Callable[[fitz.Page], None]) -> PageObservation:
    document = fitz.open(stream=make_pdf(configure), filetype="pdf")
    try:
        return _observe(document)[0]
    finally:
        document.close()


def add_text_lines(page: fitz.Page, start: float, stop: float, step: float = 14) -> None:
    line_number = 1
    y = start
    while y <= stop:
        page.insert_text(
            (20, y),
            f"Meaningful document line {line_number:02d} fills the ordinary text column.",
            fontsize=10,
        )
        line_number += 1
        y += step


def black_image_bytes() -> bytes:
    pixmap = fitz.Pixmap(fitz.csGRAY, fitz.IRect(0, 0, 8, 8), False)
    pixmap.clear_with(0)
    return pixmap.tobytes("png")


def white_image_bytes(value: int = 255) -> bytes:
    pixmap = fitz.Pixmap(fitz.csGRAY, fitz.IRect(0, 0, 8, 8), False)
    pixmap.clear_with(value)
    return pixmap.tobytes("png")


def tier_code(result: dict[str, object], tiers: list[CoverageTier]) -> str:
    tier_id = result["coverage_tier_id"]
    return next(t.tier_code for t in tiers if str(t.coverage_tier_id) == tier_id)


def test_semantic_layout_not_toner_determines_commercial_tier(
    tiers: list[CoverageTier],
) -> None:
    result = classify_observations(
        [observation(black_coverage="6.00", commercial_coverage=82)], tiers
    )[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert result["black_coverage_pct"] == 6.0
    assert payload["commercial_coverage_pct"] == 82.0
    assert tier_code(result, tiers) == "bw_whole"


def test_concentrated_dark_content_does_not_inflate_commercial_tier(
    tiers: list[CoverageTier],
) -> None:
    result = classify_observations(
        [observation(black_coverage="80.00", commercial_coverage=10)], tiers
    )[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert result["black_coverage_pct"] == 80.0
    assert payload["commercial_coverage_pct"] == 10.0
    assert tier_code(result, tiers) == "bw_minimum"


def test_visual_union_does_not_double_count_overlap() -> None:
    page = observation(
        regions=(
            ImageRegion(0, 0, 60, 100, "a"),
            ImageRegion(40, 0, 100, 100, "b"),
        )
    )
    assert visual_union_percentage(page) == Decimal("100.00")


def test_visual_union_uses_printable_content_area_not_whole_physical_page(
    tiers: list[CoverageTier],
) -> None:
    page = observation(
        regions=(ImageRegion(0, 0, 45, 100, "visual"),),
        printable_area=LayoutRegion(0, 0, 80, 100),
    )
    assert page.image_regions[0].area / (page.page_width * page.page_height) < 0.50
    assert printable_content_area(page).area == 8000
    assert visual_union_percentage(page) == Decimal("56.25")
    payload = classify_observations([page], tiers)[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["visual_surcharge_tier"] == "WHOLE_VISUAL"


def test_visual_union_is_deterministic_with_overlap_inside_printable_area() -> None:
    page = observation(
        regions=(
            ImageRegion(10, 10, 60, 90, "a"),
            ImageRegion(40, 10, 90, 90, "b"),
        ),
        printable_area=LayoutRegion(10, 10, 90, 90),
    )
    assert visual_union_percentage(page) == Decimal("100.00")
    assert visual_union_percentage(page) == Decimal("100.00")


def test_commercial_union_does_not_double_count_text_image_or_vector_overlap() -> None:
    page = observation(
        commercial_coverage=60,
        regions=(ImageRegion(0, 40, 100, 100, "image"),),
        vector_regions=(LayoutRegion(0, 20, 100, 80),),
    )
    assert commercial_coverage_percentage(page) == Decimal("100.00")


def test_malformed_and_off_page_geometry_is_safely_bounded() -> None:
    page = PageObservation(
        1,
        100,
        100,
        Decimal("0"),
        0,
        (),
        text_flow_regions=(
            LayoutRegion(10, 10, 10, 90),
            LayoutRegion(float("nan"), 0, 100, 100),
            LayoutRegion(-50, -50, 50, 50),
            LayoutRegion(150, 150, 200, 200),
        ),
    )
    assert commercial_coverage_percentage(page) == Decimal("25.00")


@pytest.mark.parametrize(
    ("width", "expected_state", "expected_tier"),
    [
        (29.99, DetectionState.DETECTED.value, "WHOLE_VISUAL"),
        (30.00, DetectionState.DETECTED.value, "WHOLE_VISUAL"),
        (49.99, DetectionState.DETECTED.value, "WHOLE_VISUAL"),
        (50.00, DetectionState.DETECTED.value, "WHOLE_VISUAL"),
        (73.25, DetectionState.DETECTED.value, "WHOLE_VISUAL"),
    ],
)
def test_visual_surcharge_uses_approved_v8_boundaries(
    tiers: list[CoverageTier],
    width: float,
    expected_state: str,
    expected_tier: str | None,
) -> None:
    result = classify_observations(
        [observation(regions=(ImageRegion(0, 0, width, 100, "visual"),))], tiers
    )[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["visual_content_state"] == expected_state
    assert payload["visual_surcharge_tier"] == expected_tier


def test_visual_only_uses_normal_base_tier_without_visual_surcharge(
    tiers: list[CoverageTier],
) -> None:
    result = classify_observations(
        [
            observation(
                text=0,
                commercial_coverage=0,
                regions=(ImageRegion(0, 0, 100, 100, "scan"),),
            )
        ],
        tiers,
    )[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert tier_code(result, tiers) == "bw_whole"
    assert payload["visual_only"] is True
    assert payload["commercial_coverage_pct"] == 100.0
    assert payload["visual_content_state"] == DetectionState.NOT_DETECTED.value
    assert payload["visual_surcharge_tier"] is None
    assert payload["scan_state"] == DetectionState.DETECTED.value


def logo_region(
    x0: float = 2,
    y0: float = 2,
    x1: float = 20,
    y1: float = 20,
    digest: str = "logo",
) -> ImageRegion:
    return ImageRegion(
        x0,
        y0,
        x1,
        y1,
        digest,
        pixel_width=96,
        pixel_height=96,
        qr_like=False,
        raster_entropy=5.6,
        transition_density=0.10,
    )


def qr_region(digest: str = "qr") -> ImageRegion:
    return ImageRegion(
        78,
        2,
        96,
        20,
        digest,
        pixel_width=96,
        pixel_height=96,
        qr_like=True,
        raster_entropy=1.0,
        transition_density=0.30,
    )


def generic_icon_region(
    *,
    x0: float = 2,
    y0: float = 2,
    x1: float = 15,
    y1: float = 15,
    digest: str = "generic-icon",
    entropy: float = 3.6,
    transition_density: float = 0.03,
) -> ImageRegion:
    return ImageRegion(
        x0,
        y0,
        x1,
        y1,
        digest,
        pixel_width=64,
        pixel_height=64,
        qr_like=False,
        raster_entropy=entropy,
        transition_density=transition_density,
    )


def adjacent_header_text(region: ImageRegion) -> tuple[LayoutRegion, ...]:
    return (
        LayoutRegion(
            region.x1 + 1,
            region.y0 + 2,
            min(region.x1 + 35, 99),
            region.y1 - 2,
        ),
    )


def centered_header_seal(
    *,
    x0: float = 45,
    y0: float = 2,
    x1: float = 55,
    y1: float = 12,
    digest: str = "repeated-header-seal",
) -> ImageRegion:
    return ImageRegion(
        x0,
        y0,
        x1,
        y1,
        digest,
        pixel_width=63,
        pixel_height=63,
        qr_like=False,
        raster_entropy=6.10,
        transition_density=0.112,
    )


def test_single_small_image_without_sufficient_evidence_remains_uncertain(
    tiers: list[CoverageTier],
) -> None:
    result = classify_observations(
        [observation(regions=(ImageRegion(0, 0, 20, 20, "candidate"),))], tiers
    )[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.UNCERTAIN.value


def test_single_occurrence_corner_logo_is_detected_on_one_page(
    tiers: list[CoverageTier],
) -> None:
    seal = logo_region()
    result = classify_observations(
        [observation(regions=(seal,))], tiers
    )[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.DETECTED.value


def test_single_header_wordmark_uses_adjacent_text_context(
    tiers: list[CoverageTier],
) -> None:
    wordmark = generic_icon_region(
        x1=20,
        y1=12,
        digest="header-wordmark",
        entropy=4.8,
        transition_density=0.07,
    )
    payload = classify_observations(
        [
            observation(
                regions=(wordmark,),
                native_text_regions=adjacent_header_text(wordmark),
            )
        ],
        tiers,
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.DETECTED.value


def test_folder_like_content_image_in_upper_left_is_not_a_logo(
    tiers: list[CoverageTier],
) -> None:
    folder = generic_icon_region(
        x0=11.8,
        y0=21.6,
        x1=25.0,
        y1=27.2,
        digest="folder-like-content",
        entropy=3.66,
        transition_density=0.0295,
    )
    payload = classify_observations(
        [observation(regions=(folder,))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] != DetectionState.DETECTED.value


def test_two_repeated_folder_like_icons_are_not_logos(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=1,
                regions=(generic_icon_region(digest="repeated-folder"),),
            ),
            observation(
                page_number=2,
                regions=(generic_icon_region(digest="repeated-folder"),),
            ),
        ],
        tiers,
    )
    assert all(
        result["analysis_payload"]["logo_state"]
        != DetectionState.DETECTED.value
        for result in results
    )


def test_application_icon_at_true_upper_left_is_not_a_logo(
    tiers: list[CoverageTier],
) -> None:
    application_icon = generic_icon_region(
        digest="application-icon",
        entropy=3.9,
        transition_density=0.05,
    )
    payload = classify_observations(
        [observation(regions=(application_icon,))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] != DetectionState.DETECTED.value


def test_toolbar_glyph_at_page_edge_is_not_a_logo(
    tiers: list[CoverageTier],
) -> None:
    toolbar_glyph = generic_icon_region(
        x1=7,
        y1=7,
        digest="toolbar-glyph",
        entropy=2.4,
        transition_density=0.02,
    )
    payload = classify_observations(
        [observation(regions=(toolbar_glyph,))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] != DetectionState.DETECTED.value


def test_ordinary_small_content_image_is_not_automatically_a_logo(
    tiers: list[CoverageTier],
) -> None:
    content_image = generic_icon_region(
        x0=20,
        y0=35,
        x1=36,
        y1=51,
        digest="ordinary-content",
        entropy=5.8,
        transition_density=0.12,
    )
    payload = classify_observations(
        [observation(regions=(content_image,))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] != DetectionState.DETECTED.value


def test_page_one_only_logo_is_detected_only_where_present(
    tiers: list[CoverageTier],
) -> None:
    seal = logo_region()
    results = classify_observations(
        [
            observation(page_number=1, regions=(seal,)),
            observation(page_number=2),
            observation(page_number=3),
        ],
        tiers,
    )
    assert [result["analysis_payload"]["logo_state"] for result in results] == [
        DetectionState.DETECTED.value,
        DetectionState.NOT_DETECTED.value,
        DetectionState.NOT_DETECTED.value,
    ]


def test_qr_only_is_excluded_from_logo_classification(
    tiers: list[CoverageTier],
) -> None:
    payload = classify_observations(
        [observation(regions=(qr_region(),))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.NOT_DETECTED.value


def test_logo_plus_qr_detects_logo_and_excludes_qr(
    tiers: list[CoverageTier],
) -> None:
    seal = logo_region()
    payload = classify_observations(
        [observation(regions=(seal, qr_region()))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.DETECTED.value


def test_large_screenshot_is_not_automatically_a_logo(
    tiers: list[CoverageTier],
) -> None:
    screenshot = ImageRegion(
        5,
        5,
        95,
        85,
        "screenshot",
        pixel_width=900,
        pixel_height=800,
        qr_like=False,
        raster_entropy=7.2,
        transition_density=0.22,
    )
    payload = classify_observations(
        [observation(text=0, commercial_coverage=0, regions=(screenshot,))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.UNCERTAIN.value


def test_generic_icon_contained_in_larger_screenshot_is_not_a_logo(
    tiers: list[CoverageTier],
) -> None:
    screenshot = ImageRegion(0, 0, 100, 80, "screenshot")
    embedded_icon = generic_icon_region(
        digest="embedded-ui-icon",
        entropy=4.8,
        transition_density=0.07,
    )
    payload = classify_observations(
        [observation(regions=(screenshot, embedded_icon))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] != DetectionState.DETECTED.value


def test_strong_single_seal_inside_screenshot_is_not_absolutely_excluded(
    tiers: list[CoverageTier],
) -> None:
    screenshot = ImageRegion(0, 0, 100, 80, "screenshot")
    contained_seal = logo_region(x1=15, y1=15, digest="contained-seal")
    payload = classify_observations(
        [observation(regions=(screenshot, contained_seal))], tiers
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.DETECTED.value


def test_multiple_screenshot_heavy_images_with_ui_icons_have_no_logo(
    tiers: list[CoverageTier],
) -> None:
    screenshot_top = ImageRegion(5, 5, 95, 42, "screenshot-top")
    screenshot_bottom = ImageRegion(5, 48, 95, 90, "screenshot-bottom")
    embedded_icon = generic_icon_region(
        x0=8,
        y0=8,
        x1=18,
        y1=18,
        digest="screenshot-ui-icon",
        entropy=4.7,
        transition_density=0.07,
    )
    payload = classify_observations(
        [
            observation(
                text=0,
                commercial_coverage=0,
                regions=(screenshot_top, screenshot_bottom, embedded_icon),
            )
        ],
        tiers,
    )[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] != DetectionState.DETECTED.value


def test_qr_finder_pattern_detector_requires_three_structural_markers() -> None:
    bitmap = [[False for _ in range(21)] for _ in range(21)]

    def add_finder(left: int, top: int) -> None:
        for y in range(7):
            for x in range(7):
                bitmap[top + y][left + x] = (
                    x in (0, 6) or y in (0, 6) or (2 <= x <= 4 and 2 <= y <= 4)
                )

    add_finder(0, 0)
    add_finder(14, 0)
    add_finder(0, 14)
    assert _looks_like_qr_bitmap(bitmap) is True
    for y in range(14, 21):
        for x in range(7):
            bitmap[y][x] = False
    assert _looks_like_qr_bitmap(bitmap) is False


def test_visual_only_quarter_tier_uses_base_without_visual_surcharge(
    tiers: list[CoverageTier],
) -> None:
    result = classify_observations(
        [
            observation(
                text=0,
                commercial_coverage=0,
                regions=(ImageRegion(0, 0, 40, 100, "scan"),),
            )
        ],
        tiers,
    )[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["visual_only"] is True
    assert payload["commercial_coverage_pct"] == 40.0
    assert payload["visual_content_state"] == DetectionState.NOT_DETECTED.value
    assert payload["visual_surcharge_tier"] is None
    assert tier_code(result, tiers) == "bw_quarter"


def test_repeated_candidate_without_branding_evidence_is_not_a_logo(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(page_number=1, regions=(ImageRegion(0, 0, 20, 20, "logo"),)),
            observation(page_number=2, regions=(ImageRegion(0, 0, 20, 20, "logo"),)),
        ],
        tiers,
    )
    states = []
    for result in results:
        payload = result["analysis_payload"]
        assert isinstance(payload, dict)
        states.append(payload["logo_state"])
    assert states == [DetectionState.UNCERTAIN.value, DetectionState.UNCERTAIN.value]


def test_repeated_legitimate_logo_is_detected_once_per_page(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(page_number=1, regions=(logo_region(),)),
            observation(page_number=2, regions=(logo_region(),)),
        ],
        tiers,
    )
    assert [result["analysis_payload"]["logo_state"] for result in results] == [
        DetectionState.DETECTED.value,
        DetectionState.DETECTED.value,
    ]


def test_repeated_centered_header_seal_is_detected_at_stable_position(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=1,
                regions=(centered_header_seal(x0=45.0, x1=55.0),),
            ),
            observation(
                page_number=2,
                regions=(centered_header_seal(x0=45.8, x1=55.8),),
            ),
        ],
        tiers,
    )
    assert [result["analysis_payload"]["logo_state"] for result in results] == [
        DetectionState.DETECTED.value,
        DetectionState.DETECTED.value,
    ]


def test_repeated_centered_header_seal_is_detected_across_many_pages(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=page_number,
                regions=(
                    centered_header_seal(
                        x0=45 + (0.6 if page_number % 3 == 0 else 0),
                        x1=55 + (0.6 if page_number % 3 == 0 else 0),
                    ),
                ),
            )
            for page_number in range(1, 9)
        ],
        tiers,
    )
    assert all(
        result["analysis_payload"]["logo_state"]
        == DetectionState.DETECTED.value
        for result in results
    )


def test_reencoded_header_images_without_shared_digest_are_not_equated(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=1,
                regions=(centered_header_seal(digest="encoding-a"),),
            ),
            observation(
                page_number=2,
                regions=(centered_header_seal(digest="encoding-b"),),
            ),
        ],
        tiers,
    )
    assert all(
        result["analysis_payload"]["logo_state"]
        != DetectionState.DETECTED.value
        for result in results
    )


@pytest.mark.parametrize(
    ("digest", "entropy", "transition_density", "size"),
    [
        ("body-folder", 3.66, 0.0295, 12),
        ("body-application", 3.9, 0.05, 12),
        ("body-toolbar", 2.4, 0.02, 5),
    ],
)
def test_repeated_generic_body_icons_are_not_logos(
    tiers: list[CoverageTier],
    digest: str,
    entropy: float,
    transition_density: float,
    size: float,
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=1,
                regions=(
                    generic_icon_region(
                        x0=12,
                        y0=30,
                        x1=12 + size,
                        y1=30 + size,
                        digest=digest,
                        entropy=entropy,
                        transition_density=transition_density,
                    ),
                ),
            ),
            observation(
                page_number=2,
                regions=(
                    generic_icon_region(
                        x0=12,
                        y0=30,
                        x1=12 + size,
                        y1=30 + size,
                        digest=digest,
                        entropy=entropy,
                        transition_density=transition_density,
                    ),
                ),
            ),
        ],
        tiers,
    )
    assert all(
        result["analysis_payload"]["logo_state"]
        != DetectionState.DETECTED.value
        for result in results
    )


def test_repeated_generic_icons_inside_screenshots_are_not_logos(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=page_number,
                regions=(
                    ImageRegion(0, 0, 100, 80, f"screenshot-{page_number}"),
                    generic_icon_region(
                        digest="repeated-embedded-ui",
                        entropy=4.8,
                        transition_density=0.07,
                    ),
                ),
            )
            for page_number in (1, 2)
        ],
        tiers,
    )
    assert all(
        result["analysis_payload"]["logo_state"]
        != DetectionState.DETECTED.value
        for result in results
    )


def test_repeated_logo_like_content_at_changing_positions_is_not_branding(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=1,
                regions=(
                    centered_header_seal(
                        x0=20,
                        y0=30,
                        x1=30,
                        y1=40,
                        digest="moving-content",
                    ),
                ),
            ),
            observation(
                page_number=2,
                regions=(
                    centered_header_seal(
                        x0=55,
                        y0=45,
                        x1=65,
                        y1=55,
                        digest="moving-content",
                    ),
                ),
            ),
        ],
        tiers,
    )
    assert all(
        result["analysis_payload"]["logo_state"]
        != DetectionState.DETECTED.value
        for result in results
    )


def test_multiple_confirmed_logos_still_produce_one_page_condition(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=1,
                regions=(
                    logo_region(x1=15, y1=15, digest="logo-a"),
                    logo_region(x0=85, x1=98, y1=15, digest="logo-b"),
                ),
            ),
            observation(
                page_number=2,
                regions=(
                    logo_region(x1=15, y1=15, digest="logo-a"),
                    logo_region(x0=85, x1=98, y1=15, digest="logo-b"),
                ),
            ),
        ],
        tiers,
    )
    for result in results:
        payload = result["analysis_payload"]
        assert isinstance(payload, dict)
        assert payload["logo_state"] == DetectionState.DETECTED.value


def test_repeated_large_screenshot_is_not_promoted_to_logo_by_repetition(
    tiers: list[CoverageTier],
) -> None:
    results = classify_observations(
        [
            observation(
                page_number=1,
                regions=(ImageRegion(0, 0, 40, 100, "large-screenshot"),),
            ),
            observation(
                page_number=2,
                regions=(ImageRegion(0, 0, 40, 100, "large-screenshot"),),
            ),
        ],
        tiers,
    )
    for result in results:
        payload = result["analysis_payload"]
        assert isinstance(payload, dict)
        assert payload["logo_state"] == DetectionState.UNCERTAIN.value


def test_unclassified_vector_evidence_is_uncertain_and_not_detected(
    tiers: list[CoverageTier],
) -> None:
    result = classify_observations([observation(vector_region_count=2)], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["logo_state"] == DetectionState.UNCERTAIN.value


@pytest.mark.parametrize(
    ("start", "stop", "minimum", "maximum", "expected_tier"),
    [
        (30, 30, Decimal("0.01"), Decimal("10.00"), "bw_minimum"),
        (20, 118, Decimal("20.00"), Decimal("30.00"), "bw_minimum"),
        (20, 216, Decimal("40.00"), Decimal("55.00"), "bw_quarter"),
        (20, 370, Decimal("75.01"), Decimal("100.00"), "bw_whole"),
    ],
)
def test_synthetic_pdf_text_flow_tracks_human_page_usage(
    tiers: list[CoverageTier],
    start: float,
    stop: float,
    minimum: Decimal,
    maximum: Decimal,
    expected_tier: str,
) -> None:
    observed = observe_pdf(lambda page: add_text_lines(page, start, stop))
    commercial = commercial_coverage_percentage(observed)
    result = classify_observations([observed], tiers)[0]
    assert minimum <= commercial <= maximum
    assert commercial != observed.black_coverage_pct
    assert tier_code(result, tiers) == expected_tier


def test_synthetic_blank_page_is_explicit_and_zero(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(lambda page: None)
    result = classify_observations([observed], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert observed.black_coverage_pct == Decimal("0.00")
    assert commercial_coverage_percentage(observed) == Decimal("0.00")
    assert is_blank_page(observed) is True
    assert payload["is_blank"] is True
    assert payload["commercial_coverage_pct"] == 0.0
    assert tier_code(result, tiers) == "bw_blank"


@pytest.mark.parametrize("content", ["   ", "\n\t  "])
def test_synthetic_whitespace_only_text_is_blank(
    tiers: list[CoverageTier], content: str
) -> None:
    observed = observe_pdf(
        lambda page: page.insert_text((20, 30), content, fontsize=10)
    )
    result = classify_observations([observed], tiers)[0]
    assert is_blank_page(observed) is True
    assert tier_code(result, tiers) == "bw_blank"


def test_synthetic_empty_whitespace_textbox_is_blank(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(
        lambda page: page.insert_textbox(fitz.Rect(20, 20, 280, 80), " \n \t ")
    )
    assert tier_code(classify_observations([observed], tiers)[0], tiers) == "bw_blank"


@pytest.mark.parametrize("grayscale", [255, 253])
def test_synthetic_white_or_near_white_raster_container_is_blank(
    tiers: list[CoverageTier], grayscale: int
) -> None:
    observed = observe_pdf(
        lambda page: page.insert_image(page.rect, stream=white_image_bytes(grayscale))
    )
    result = classify_observations([observed], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert observed.image_regions[0].rendered_visible_mark is False
    assert payload["is_blank"] is True
    assert payload["visual_only"] is False
    assert payload["visual_content_state"] == DetectionState.NOT_DETECTED.value
    assert payload["logo_state"] == DetectionState.NOT_DETECTED.value
    assert tier_code(result, tiers) == "bw_blank"


@pytest.mark.parametrize("content", [".", "1", "tiny"])
def test_synthetic_tiny_visible_text_is_nonblank_minimum(
    tiers: list[CoverageTier], content: str
) -> None:
    observed = observe_pdf(
        lambda page: page.insert_text((20, 30), content, fontsize=4)
    )
    result = classify_observations([observed], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["is_blank"] is False
    assert tier_code(result, tiers) == "bw_minimum"


def test_nonblank_text_that_rounds_to_zero_coverage_remains_minimum(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(
        lambda page: page.insert_text((20, 30), ".", fontsize=0.01)
    )
    result = classify_observations([observed], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["commercial_coverage_pct"] == 0.0
    assert payload["is_blank"] is False
    assert tier_code(result, tiers) == "bw_minimum"


def test_synthetic_visible_vector_line_is_nonblank_minimum(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(
        lambda page: page.draw_line((20, 30), (21, 30), color=(0, 0, 0), width=0.5)
    )
    result = classify_observations([observed], tiers)[0]
    assert is_blank_page(observed) is False
    assert tier_code(result, tiers) == "bw_minimum"


def test_synthetic_visible_border_is_nonblank_minimum(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(
        lambda page: page.draw_rect(page.rect, color=(0, 0, 0), width=1)
    )
    result = classify_observations([observed], tiers)[0]
    assert is_blank_page(observed) is False
    assert tier_code(result, tiers) == "bw_minimum"


def test_synthetic_tiny_visible_image_is_nonblank(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(
        lambda page: page.insert_image(
            fitz.Rect(20, 20, 22, 22), stream=black_image_bytes()
        )
    )
    result = classify_observations([observed], tiers)[0]
    assert observed.image_regions[0].rendered_visible_mark is True
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["is_blank"] is False
    assert payload["visual_only"] is True
    assert payload["visual_content_state"] == DetectionState.NOT_DETECTED.value
    assert payload["visual_surcharge_tier"] is None
    assert tier_code(result, tiers) == "bw_minimum"


def test_synthetic_heading_plus_distant_footer_does_not_become_whole() -> None:
    def configure(page: fitz.Page) -> None:
        page.insert_text((20, 30), "Small heading", fontsize=12)
        page.insert_text((20, 385), "Tiny footer", fontsize=8)

    observed = observe_pdf(configure)
    assert commercial_coverage_percentage(observed) < Decimal("25.00")
    assert len(observed.text_flow_regions) == 2


def test_synthetic_image_only_page_preserves_visual_and_scan_semantics(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(
        lambda page: page.insert_image(page.rect, stream=black_image_bytes())
    )
    result = classify_observations([observed], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert visual_union_percentage(observed) == Decimal("100.00")
    assert payload["visual_only"] is True
    assert payload["scan_state"] == DetectionState.DETECTED.value


def test_synthetic_mixed_text_image_and_vector_geometry_is_extracted() -> None:
    def configure(page: fitz.Page) -> None:
        add_text_lines(page, 20, 160)
        page.insert_image(fitz.Rect(30, 120, 270, 280), stream=black_image_bytes())
        page.draw_rect(fitz.Rect(40, 260, 260, 350), color=(0, 0, 0), width=1)

    observed = observe_pdf(configure)
    assert observed.native_text_characters > 0
    assert len(observed.image_regions) == 1
    assert observed.vector_region_count > 0
    assert len(observed.vector_regions) > 0
    assert Decimal("0.00") <= commercial_coverage_percentage(observed) <= Decimal("100.00")


def test_synthetic_page_border_is_not_treated_as_whole_page_vector_content() -> None:
    observed = observe_pdf(
        lambda page: page.draw_rect(page.rect, color=(0, 0, 0), width=1)
    )
    assert observed.vector_region_count == 1
    assert observed.vector_regions == ()
    assert commercial_coverage_percentage(observed) == Decimal("0.00")


def test_synthetic_text_page_retains_independent_rendered_toner_fact(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(lambda page: add_text_lines(page, 20, 370))
    result = classify_observations([observed], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert result["black_coverage_pct"] == float(observed.black_coverage_pct)
    assert payload["commercial_coverage_pct"] > result["black_coverage_pct"]
    assert tier_code(result, tiers) == "bw_whole"


def test_synthetic_ordinary_text_keeps_commercial_and_toner_metrics_separate(
    tiers: list[CoverageTier],
) -> None:
    observed = observe_pdf(lambda page: add_text_lines(page, 20, 216))
    result = classify_observations([observed], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    assert Decimal("5.00") <= observed.black_coverage_pct <= Decimal("7.00")
    assert payload["commercial_coverage_pct"] == 44.2
    assert tier_code(result, tiers) == "bw_quarter"


def test_page_payload_and_processor_summary_use_v8_algorithm_version(
    tiers: list[CoverageTier],
) -> None:
    content = make_pdf(lambda page: add_text_lines(page, 20, 370))
    context = claim_context(tiers, 1)
    result = BwPrintProcessor().process(
        context,
        AnalysisArtifact(content=content, source="validated_original"),
    )
    payload = result.page_results[0]["analysis_payload"]
    assert isinstance(payload, dict)
    assert payload["algorithm_version"] == ALGORITHM_VERSION
    assert result.summary["algorithm_version"] == ALGORITHM_VERSION
    assert ALGORITHM_VERSION == "bw-printable-visual-v8"
    assert result.summary["printable_page_count"] == 1
    assert result.summary["blank_page_count"] == 0


def test_bold_pdf_uses_font_flags_and_rendered_metrics_without_artificial_toner_multiplier(
    tiers: list[CoverageTier],
) -> None:
    def page_with(font_name: str) -> PageObservation:
        return observe_pdf(
            lambda page: [
                page.insert_text(
                    (20, y),
                    "Meaningful document line fills the ordinary text column.",
                    fontname=font_name,
                    fontsize=10,
                )
                for y in range(20, 218, 14)
            ]
        )

    regular = page_with("helv")
    bold = page_with("hebo")
    regular_result, bold_result = classify_observations([regular, bold], tiers)
    regular_payload = regular_result["analysis_payload"]
    bold_payload = bold_result["analysis_payload"]
    assert isinstance(regular_payload, dict) and isinstance(bold_payload, dict)
    assert regular.bold_text_span_count == 0
    assert bold.bold_text_span_count == bold.text_span_count > 0
    assert bold_payload["commercial_coverage_pct"] > regular_payload["commercial_coverage_pct"]
    assert bold_result["black_coverage_pct"] > regular_result["black_coverage_pct"]
    assert bold_result["black_coverage_pct"] == float(bold.black_coverage_pct)


def test_mixed_bold_heading_and_regular_body_preserve_span_evidence(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        page.insert_text((20, 30), "Bold heading", fontname="hebo", fontsize=16)
        add_text_lines(page, 60, 172)

    observed = observe_pdf(configure)
    result = classify_observations([observed], tiers)[0]
    evidence = result["analysis_payload"]["evidence"]  # type: ignore[index]
    assert observed.bold_text_span_count == 1
    assert observed.text_span_count > observed.bold_text_span_count
    assert evidence["bold_text_detected"] is True


def test_font_name_alone_never_declares_bold() -> None:
    assert _span_is_bold({"font": "Misleading-Bold-Name", "flags": 0}) is False
    assert _span_is_bold({"font": "Subset+Unknown", "flags": fitz.TEXT_FONT_BOLD}) is True


def test_vectorized_text_like_marks_remain_visible_without_font_metadata(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        for offset in range(6):
            page.draw_rect(
                fitz.Rect(20 + offset * 8, 20, 24 + offset * 8, 38),
                color=(0, 0, 0),
                fill=(0, 0, 0),
            )

    observed = observe_pdf(configure)
    result = classify_observations([observed], tiers)[0]
    assert observed.native_text_characters == 0
    assert observed.bold_text_span_count == 0
    assert result["analysis_payload"]["is_blank"] is False  # type: ignore[index]
    assert result["black_coverage_pct"] > 0


def test_docx_preview_bold_uses_same_rendered_analysis_contract(
    tiers: list[CoverageTier],
) -> None:
    content = make_pdf(
        lambda page: page.insert_text(
            (20, 40), "Inherited bold preview text", fontname="hebo", fontsize=14
        )
    )
    result = BwPrintProcessor().process(
        claim_context(tiers, 1, extension="docx"),
        AnalysisArtifact(content=content, source="validated_preview"),
    )
    payload = result.page_results[0]["analysis_payload"]
    assert result.summary["artifact_source"] == "validated_preview"
    assert result.summary["bold_text_page_count"] == 1
    assert payload["evidence"]["bold_text_detected"] is True  # type: ignore[index]


@pytest.mark.parametrize("blank_positions", [{1}, {2}, {3}, {1, 3}, {1, 2, 3}])
def test_mixed_and_all_blank_documents_preserve_source_identity_and_production_count(
    tiers: list[CoverageTier], blank_positions: set[int]
) -> None:
    configurations = [
        (lambda page: None)
        if page_number in blank_positions
        else (lambda page, number=page_number: page.insert_text((20, 30), f"Page {number}"))
        for page_number in range(1, 4)
    ]
    result = BwPrintProcessor().process(
        claim_context(tiers, 3),
        AnalysisArtifact(
            content=make_multi_page_pdf(configurations), source="validated_original"
        ),
    )
    assert result.total_pages == 3
    assert [page["page_number"] for page in result.page_results] == [1, 2, 3]
    assert result.summary["blank_page_count"] == len(blank_positions)
    assert result.summary["printable_page_count"] == 3 - len(blank_positions)
    for page in result.page_results:
        payload = page["analysis_payload"]
        if page["page_number"] in blank_positions:
            assert payload["is_blank"] is True  # type: ignore[index]
            assert tier_code(page, tiers) == "bw_blank"
            assert page["black_coverage_pct"] == 0.0


def test_blank_docx_preview_is_completed_with_zero_printable_pages(
    tiers: list[CoverageTier],
) -> None:
    result = BwPrintProcessor().process(
        claim_context(tiers, 1, extension="docx"),
        AnalysisArtifact(content=make_pdf(lambda page: None), source="validated_preview"),
    )
    assert result.total_pages == 1
    assert result.summary["printable_page_count"] == 0
    assert result.summary["blank_page_count"] == 1
    assert result.page_results[0]["analysis_payload"]["is_blank"] is True  # type: ignore[index]
