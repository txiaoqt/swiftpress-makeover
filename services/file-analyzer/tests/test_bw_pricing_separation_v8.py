from __future__ import annotations

from dataclasses import replace
from decimal import Decimal
from typing import Callable
from uuid import UUID

import fitz
import pytest

from app.models import CoverageTier
from app.processors.bw_print import (
    ALGORITHM_VERSION,
    DetectionState,
    ImageRegion,
    LayoutRegion,
    PageObservation,
    _observe,
    bw_visual_surcharge_tier,
    classify_observations,
    commercial_coverage_percentage,
    text_base_coverage_percentage,
)


def _tier(code: str, minimum: float | None, maximum: float | None, trigger: str) -> CoverageTier:
    return CoverageTier(
        coverage_tier_id=UUID(
            int=sum((index + 1) * ord(char) for index, char in enumerate(code))
        ),
        tier_code=code,
        display_name=code,
        trigger_type=trigger,
        minimum_coverage_pct=minimum,
        maximum_coverage_pct=maximum,
    )


@pytest.fixture
def tiers() -> list[CoverageTier]:
    return [
        _tier("bw_blank", None, None, "blank_content"),
        _tier("bw_minimum", 0, 25, "percentage_range"),
        _tier("bw_quarter", 25.01, 50, "percentage_range"),
        _tier("bw_half", 50.01, 75, "percentage_range"),
        _tier("bw_whole", 75.01, 100, "percentage_range"),
    ]


def _observation(
    *,
    text_coverage: float = 0,
    text_characters: int = 0,
    images: tuple[ImageRegion, ...] = (),
    vectors: tuple[LayoutRegion, ...] = (),
    black_coverage: str = "7.25",
) -> PageObservation:
    text_regions = (
        (LayoutRegion(0, 0, text_coverage, 100),) if text_coverage > 0 else ()
    )
    return PageObservation(
        page_number=1,
        page_width=100,
        page_height=100,
        black_coverage_pct=Decimal(black_coverage),
        native_text_characters=text_characters,
        image_regions=images,
        printable_area=LayoutRegion(0, 0, 100, 100),
        text_flow_regions=text_regions,
        native_text_regions=text_regions,
        vector_region_count=len(vectors),
        vector_regions=vectors,
        visible_vector_mark_count=len(vectors),
    )


def _observed_pdf(configure: Callable[[fitz.Page], None]) -> PageObservation:
    document = fitz.open()
    page = document.new_page(width=100, height=100)
    configure(page)
    content = document.tobytes()
    document.close()

    document = fitz.open(stream=content, filetype="pdf")
    try:
        observed = _observe(document)[0]
    finally:
        document.close()
    return replace(observed, printable_area=LayoutRegion(0, 0, 100, 100))


def _black_image_bytes() -> bytes:
    pixmap = fitz.Pixmap(fitz.csGRAY, fitz.IRect(0, 0, 8, 8), False)
    pixmap.clear_with(0)
    return pixmap.tobytes("png")


def _add_qualifying_text(page: fitz.Page) -> None:
    page.insert_text(
        (5, 12),
        "Qualifying native text remains owned by Base Price Coverage only.",
        fontsize=6,
    )


def _payload(
    observation: PageObservation, tiers: list[CoverageTier]
) -> tuple[dict[str, object], str]:
    result = classify_observations([observation], tiers)[0]
    payload = result["analysis_payload"]
    assert isinstance(payload, dict)
    tier_id = result["coverage_tier_id"]
    tier_code = next(
        tier.tier_code for tier in tiers if str(tier.coverage_tier_id) == tier_id
    )
    return payload, tier_code


def _confirmed_logo(*, x1: float = 10, y1: float = 10) -> ImageRegion:
    return ImageRegion(
        0,
        0,
        x1,
        y1,
        "trusted-logo",
        64,
        64,
        False,
        5.8,
        0.12,
        True,
    )


def test_blank_has_zero_base_and_no_surcharges(tiers: list[CoverageTier]) -> None:
    payload, tier_code = _payload(
        _observation(black_coverage="0.00"), tiers
    )
    assert tier_code == "bw_blank"
    assert payload["commercial_coverage_pct"] == 0.0
    assert payload["visual_surcharge_tier"] is None
    assert payload["logo_state"] == DetectionState.NOT_DETECTED.value


@pytest.mark.parametrize(
    ("coverage", "characters", "expected_tier"),
    [
        (0, 1, "bw_minimum"),
        (35, 100, "bw_quarter"),
        (60, 100, "bw_half"),
        (80, 100, "bw_whole"),
    ],
)
def test_text_only_uses_base_price_coverage_without_visual_surcharge(
    tiers: list[CoverageTier],
    coverage: float,
    characters: int,
    expected_tier: str,
) -> None:
    payload, tier_code = _payload(
        _observation(text_coverage=coverage, text_characters=characters), tiers
    )
    assert tier_code == expected_tier
    assert payload["commercial_coverage_pct"] == float(coverage)
    assert payload["visual_content_union_pct"] == 0.0
    assert payload["visual_surcharge_tier"] is None


def test_mixed_visual_does_not_inflate_text_base_price_coverage(
    tiers: list[CoverageTier],
) -> None:
    payload, tier_code = _payload(
        _observation(
            text_coverage=35,
            text_characters=100,
            images=(ImageRegion(90, 0, 100, 100, "ordinary-visual"),),
        ),
        tiers,
    )
    assert tier_code == "bw_quarter"
    assert payload["commercial_coverage_pct"] == 35.0
    assert payload["visual_content_union_pct"] == 10.0
    assert payload["visual_surcharge_tier"] == "QUARTER_VISUAL"


def test_mixed_text_and_extracted_raster_keep_separate_region_ownership(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        _add_qualifying_text(page)
        page.insert_image(
            fitz.Rect(80, 0, 90, 100), stream=_black_image_bytes()
        )

    observed = _observed_pdf(configure)
    payload, _ = _payload(observed, tiers)
    assert payload["commercial_coverage_pct"] == float(
        text_base_coverage_percentage(observed)
    )
    assert commercial_coverage_percentage(observed) > Decimal(
        str(payload["commercial_coverage_pct"])
    )
    assert payload["visual_content_union_pct"] == 10.0
    assert payload["visual_surcharge_tier"] == "QUARTER_VISUAL"


def test_mixed_text_and_extracted_vector_shape_count_shape_as_visual(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        _add_qualifying_text(page)
        page.draw_rect(
            fitz.Rect(80, 0, 90, 100), color=(0, 0, 0), width=1
        )

    observed = _observed_pdf(configure)
    payload, _ = _payload(observed, tiers)
    assert observed.vector_regions == (LayoutRegion(80, 0, 90, 100),)
    assert payload["commercial_coverage_pct"] == float(
        text_base_coverage_percentage(observed)
    )
    assert payload["visual_content_union_pct"] == 10.0
    assert payload["visual_surcharge_tier"] == "QUARTER_VISUAL"


def test_extracted_vector_diagram_lines_boxes_and_arrows_reach_visual_union(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        _add_qualifying_text(page)
        page.draw_rect(fitz.Rect(10, 30, 35, 50), color=(0, 0, 0), width=1)
        page.draw_rect(fitz.Rect(65, 30, 90, 50), color=(0, 0, 0), width=1)
        page.draw_line((35, 40), (65, 40), color=(0, 0, 0), width=2)
        page.draw_polyline(
            [(58, 35), (65, 40), (58, 45)], color=(0, 0, 0), width=2
        )

    observed = _observed_pdf(configure)
    payload, _ = _payload(observed, tiers)
    assert len(observed.vector_regions) == 4
    assert all(region.area > 0 for region in observed.vector_regions)
    assert payload["visual_content_union_pct"] > 0
    assert payload["commercial_coverage_pct"] == float(
        text_base_coverage_percentage(observed)
    )


def test_extracted_chart_primitives_contribute_to_visual_coverage(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        _add_qualifying_text(page)
        page.draw_line((15, 85), (15, 30), color=(0, 0, 0), width=2)
        page.draw_line((15, 85), (90, 85), color=(0, 0, 0), width=2)
        page.draw_polyline(
            [(20, 75), (40, 55), (60, 65), (85, 35)],
            color=(0, 0, 0),
            width=2,
        )

    observed = _observed_pdf(configure)
    payload, _ = _payload(observed, tiers)
    assert len(observed.vector_regions) == 3
    assert all(region.area > 0 for region in observed.vector_regions)
    assert payload["visual_content_union_pct"] > 0


def test_table_text_stays_base_while_extracted_rules_stay_visual(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        _add_qualifying_text(page)
        page.insert_text((20, 45), "Cell text", fontsize=6)
        for y in (30, 50, 70):
            page.draw_line((10, y), (90, y), color=(0, 0, 0), width=2)
        for x in (10, 50, 90):
            page.draw_line((x, 30), (x, 70), color=(0, 0, 0), width=2)

    observed = _observed_pdf(configure)
    payload, _ = _payload(observed, tiers)
    assert observed.native_text_characters > 20
    assert len(observed.vector_regions) == 6
    assert all(region.area > 0 for region in observed.vector_regions)
    assert payload["commercial_coverage_pct"] == float(
        text_base_coverage_percentage(observed)
    )
    assert payload["visual_content_union_pct"] > 0


@pytest.mark.parametrize(
    ("coverage", "expected"),
    [
        ("8.57", None),
        ("8.58", "QUARTER_VISUAL"),
        ("13.29", "QUARTER_VISUAL"),
        ("13.30", "MEDIUM_VISUAL"),
        ("19.95", "MEDIUM_VISUAL"),
        ("19.96", "WHOLE_VISUAL"),
    ],
)
def test_new_visual_surcharge_boundaries(coverage: str, expected: str | None) -> None:
    assert bw_visual_surcharge_tier(Decimal(coverage)) == expected


def test_visual_only_uses_base_tier_and_cannot_receive_surcharge(
    tiers: list[CoverageTier],
) -> None:
    payload, tier_code = _payload(
        _observation(images=(ImageRegion(0, 0, 35, 100, "visual-only"),)),
        tiers,
    )
    assert tier_code == "bw_quarter"
    assert payload["visual_only"] is True
    assert payload["commercial_coverage_pct"] == 35.0
    assert payload["visual_content_state"] == DetectionState.NOT_DETECTED.value
    assert payload["visual_surcharge_tier"] is None


def test_mixed_text_and_logo_keeps_logo_out_of_both_base_and_visual_surcharge(
    tiers: list[CoverageTier],
) -> None:
    payload, tier_code = _payload(
        _observation(
            text_coverage=35,
            text_characters=100,
            images=(_confirmed_logo(),),
        ),
        tiers,
    )
    assert tier_code == "bw_quarter"
    assert payload["commercial_coverage_pct"] == 35.0
    assert payload["logo_state"] == DetectionState.DETECTED.value
    assert payload["logo_coverage_pct"] == 1.0
    assert payload["visual_content_union_pct"] == 0.0
    assert payload["visual_surcharge_tier"] is None


def test_logo_is_subtracted_before_other_visual_surcharge_rounding(
    tiers: list[CoverageTier],
) -> None:
    logo = _confirmed_logo()
    containing_visual = ImageRegion(0, 0, 11, 100, "ordinary-container")
    payload, tier_code = _payload(
        _observation(
            text_coverage=35,
            text_characters=100,
            images=(logo, containing_visual),
        ),
        tiers,
    )
    assert tier_code == "bw_quarter"
    assert payload["logo_state"] == DetectionState.DETECTED.value
    assert payload["logo_coverage_pct"] == 1.0
    assert payload["visual_content_union_pct"] == 10.0
    assert payload["visual_surcharge_tier"] == "QUARTER_VISUAL"


def test_mixed_text_logo_and_vector_keep_logo_out_and_vector_in(
    tiers: list[CoverageTier],
) -> None:
    payload, tier_code = _payload(
        _observation(
            text_coverage=35,
            text_characters=100,
            images=(_confirmed_logo(),),
            vectors=(LayoutRegion(90, 0, 100, 100),),
        ),
        tiers,
    )
    assert tier_code == "bw_quarter"
    assert payload["commercial_coverage_pct"] == 35.0
    assert payload["logo_state"] == DetectionState.DETECTED.value
    assert payload["logo_coverage_pct"] == 1.0
    assert payload["visual_content_union_pct"] == 10.0
    assert payload["visual_surcharge_tier"] == "QUARTER_VISUAL"


def test_visual_only_logo_is_in_base_and_not_charged_as_logo_or_visual_surcharge(
    tiers: list[CoverageTier],
) -> None:
    payload, tier_code = _payload(
        _observation(images=(_confirmed_logo(),)), tiers
    )
    assert tier_code == "bw_minimum"
    assert payload["visual_only"] is True
    assert payload["commercial_coverage_pct"] == 1.0
    assert payload["logo_state"] == DetectionState.DETECTED.value
    assert payload["visual_content_state"] == DetectionState.NOT_DETECTED.value
    assert payload["visual_surcharge_tier"] is None


def test_extracted_visual_only_vector_uses_base_without_visual_surcharge(
    tiers: list[CoverageTier],
) -> None:
    observed = _observed_pdf(
        lambda page: page.draw_rect(
            fitz.Rect(0, 0, 35, 100), color=(0, 0, 0), width=1
        )
    )
    payload, tier_code = _payload(observed, tiers)
    assert tier_code == "bw_quarter"
    assert payload["visual_only"] is True
    assert payload["commercial_coverage_pct"] == 35.0
    assert payload["visual_content_union_pct"] == 35.0
    assert payload["visual_content_state"] == DetectionState.NOT_DETECTED.value
    assert payload["visual_surcharge_tier"] is None


def test_extracted_true_blank_behavior_is_unchanged(
    tiers: list[CoverageTier],
) -> None:
    payload, tier_code = _payload(_observed_pdf(lambda page: None), tiers)
    assert tier_code == "bw_blank"
    assert payload["commercial_coverage_pct"] == 0.0
    assert payload["visual_content_union_pct"] == 0.0
    assert payload["visual_surcharge_tier"] is None


def test_nonrendering_white_vector_path_is_not_promoted_to_visual(
    tiers: list[CoverageTier],
) -> None:
    observed = _observed_pdf(
        lambda page: page.draw_line(
            (10, 50), (90, 50), color=(1, 1, 1), width=2
        )
    )
    payload, tier_code = _payload(observed, tiers)
    assert observed.vector_region_count == 1
    assert observed.vector_regions == ()
    assert tier_code == "bw_blank"
    assert payload["visual_content_union_pct"] == 0.0


def test_pricing_separation_does_not_change_black_coverage_payload(
    tiers: list[CoverageTier],
) -> None:
    observation = _observation(
        text_coverage=35,
        text_characters=100,
        images=(ImageRegion(90, 0, 100, 100, "ordinary-visual"),),
        black_coverage="6.37",
    )
    result = classify_observations([observation], tiers)[0]
    assert result["black_coverage_pct"] == 6.37
    assert result["analysis_payload"]["algorithm_version"] == ALGORITHM_VERSION  # type: ignore[index]
    assert ALGORITHM_VERSION == "bw-printable-visual-v8"
