from __future__ import annotations

from datetime import UTC, datetime, timedelta
from decimal import Decimal
import pickle
from uuid import UUID

import fitz
import numpy as np
import pytest

from app.models import AnalysisArtifact, ClaimContext, CoverageTier
from app.processors import bw_print, colored_print
from app.processors.colored_print import (
    ALGORITHM_VERSION,
    NATIVE_TEXT_NEAR_BLACK_MAXIMUM,
    NATIVE_TEXT_NEUTRALITY_MAXIMUM,
    ColoredDocumentContext,
    ColoredPrintProcessingError,
    ColoredPrintProcessor,
    PageAnalysisInput,
    _canonical_raw_page_evidence,
    _color_counts,
    _exact_white_pixel_count,
    _pixmap_has_qualifying_source_pixels,
    _qualifying_raster_regions,
    _near_black,
    _with_required_monochrome_raster_features,
    _visible_native_text_regions,
    analyze_raw_page,
    classify_observations,
    colored_tier_code,
    rendered_pricing_evidence,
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
        tier("colored_minimum", 0.01, 17.29, "percentage_range"),
        tier("colored_quarter", 17.30, 26.73, "percentage_range"),
        tier("colored_medium", 26.74, 40.97, "percentage_range"),
        tier("colored_whole", 40.98, 100, "percentage_range"),
    ]


def pdf(configurations: list[object]) -> bytes:
    document = fitz.open()
    for configuration in configurations:
        page = document.new_page(width=300, height=400)
        if callable(configuration):
            configuration(page)
    content = document.tobytes()
    document.close()
    return content


def solid_pixmap(rgb: tuple[int, int, int], *, alpha: int | None = None) -> fitz.Pixmap:
    pixmap = fitz.Pixmap(fitz.csRGB, fitz.IRect(0, 0, 20, 20), alpha is not None)
    pixmap.set_rect(pixmap.irect, (*rgb, alpha) if alpha is not None else rgb)
    return pixmap


def graded_alpha_pixmap(rgb: tuple[int, int, int]) -> fitz.Pixmap:
    pixmap = fitz.Pixmap(fitz.csRGB, fitz.IRect(0, 0, 20, 20), True)
    for y in range(20):
        for x in range(20):
            pixmap.set_pixel(x, y, (*rgb, 1 + round((x / 19) * 127)))
    return pixmap


def rgb_pixmap(samples: bytes) -> fitz.Pixmap:
    assert len(samples) % 3 == 0
    return fitz.Pixmap(fitz.csRGB, len(samples) // 3, 1, samples, False)


def old_source_raster_qualification(pixmap: fitz.Pixmap) -> bool:
    pixels = colored_print._pixmap_pixels(pixmap)
    channel_count = pixmap.n - int(pixmap.alpha)
    if channel_count == 1:
        channel = pixels[:, :, 0]
        return bool(
            np.any(
                (channel > colored_print.SOURCE_BLACK_MAXIMUM)
                & (channel < colored_print.SOURCE_WHITE_MINIMUM)
            )
        )
    channel_min = pixels.min(axis=2)
    channel_max = pixels.max(axis=2)
    return bool(
        np.any(
            (channel_max > colored_print.SOURCE_BLACK_MAXIMUM)
            & (channel_min < colored_print.SOURCE_WHITE_MINIMUM)
        )
    )


@pytest.mark.parametrize(
    "rgb",
    [
        (0, 0, 0),
        (255, 255, 255),
        (255, 0, 0),
        (0, 255, 0),
        (0, 0, 255),
        (64, 64, 64),
        (65, 64, 64),
        (64, 65, 64),
        (64, 64, 65),
        (254, 255, 255),
        (255, 254, 255),
        (255, 255, 254),
        (127, 127, 127),
        (10, 20, 30),
        (240, 200, 250),
    ],
)
def test_direct_source_raster_predicate_matches_min_max_for_edge_rgb(
    rgb: tuple[int, int, int],
) -> None:
    pixmap = solid_pixmap(rgb)
    assert _pixmap_has_qualifying_source_pixels(pixmap) == old_source_raster_qualification(
        pixmap
    )


def test_direct_source_raster_predicate_matches_min_max_for_mixed_buffer() -> None:
    edge_pixels = [
        (0, 0, 0),
        (255, 255, 255),
        (65, 64, 64),
        (64, 65, 64),
        (64, 64, 65),
        (254, 255, 255),
        (255, 254, 255),
        (255, 255, 254),
        (127, 127, 127),
        (10, 20, 30),
        (240, 200, 250),
    ]
    samples = bytes(channel for _ in range(4096) for rgb in edge_pixels for channel in rgb)
    pixmap = rgb_pixmap(samples)
    assert _pixmap_has_qualifying_source_pixels(pixmap) == old_source_raster_qualification(
        pixmap
    )


def test_direct_source_raster_predicate_preserves_grayscale_behavior() -> None:
    pixmap = fitz.Pixmap(fitz.csGRAY, 8, 1, bytes((0, 64, 65, 127, 254, 255, 1, 63)), False)
    assert _pixmap_has_qualifying_source_pixels(pixmap) == old_source_raster_qualification(
        pixmap
    )


@pytest.mark.parametrize(
    "pixmap",
    [
        fitz.Pixmap(fitz.csRGB, fitz.IRect(0, 0, 2, 2), True),
        fitz.Pixmap(fitz.csCMYK, fitz.IRect(0, 0, 2, 2), False),
    ],
)
def test_direct_source_raster_predicate_preserves_unsupported_layout_failure(
    pixmap: fitz.Pixmap,
) -> None:
    with pytest.raises(ColoredPrintProcessingError, match="rendered pixel buffer is incomplete"):
        _pixmap_has_qualifying_source_pixels(pixmap)


def test_direct_source_raster_predicate_preserves_padded_buffer_failure() -> None:
    class PaddedRgbBuffer:
        n = 3
        alpha = 0
        width = 2
        height = 1
        samples_mv = memoryview(bytes(7))

    with pytest.raises(ColoredPrintProcessingError, match="rendered pixel buffer is incomplete"):
        _pixmap_has_qualifying_source_pixels(PaddedRgbBuffer())  # type: ignore[arg-type]


def inline_image_pdf() -> bytes:
    document = fitz.open()
    page = document.new_page(width=300, height=400)
    content_xref = document.get_new_xref()
    document.update_object(content_xref, "<<>>")
    document.update_stream(
        content_xref,
        (
            "q\n150 0 0 400 0 0 cm\n"
            "BI /W 2 /H 2 /CS /RGB /BPC 8 /F /AHx ID\n"
            + "000000202020" * 2
            + ">\nEI\nQ\n"
        ).encode("ascii"),
    )
    page.set_contents(content_xref)
    content = document.tobytes()
    document.close()
    return content


def test_reusable_image_and_drawing_evidence_is_exact_and_unmodified() -> None:
    def configure(page: fitz.Page) -> None:
        page.insert_text((20, 70), "Mixed native text", color=(0.2, 0.3, 0.4))
        page.insert_image(
            fitz.Rect(20, 100, 140, 220), pixmap=solid_pixmap((30, 80, 160))
        )
        page.draw_rect(
            fitz.Rect(160, 100, 280, 220),
            color=(0.2, 0.2, 0.2),
            fill=(0.8, 0.8, 0.8),
        )

    content = pdf([configure])
    with fitz.open(stream=content, filetype="pdf") as document:
        reusable: list[bw_print.PageReusableEvidence] = []
        bw_print._observe(
            document,
            raster_feature_predicate=lambda _index, _region: False,
            reusable_evidence_sink=reusable,
        )
        page = document[0]
        evidence = reusable[0]
        snapshot = pickle.dumps(evidence)

        assert bw_print.page_reusable_evidence_matches(page, evidence)
        assert evidence.image_info == tuple(
            page.get_image_info(hashes=True, xrefs=True)
        )
        assert evidence.drawings == tuple(page.get_drawings())
        assert colored_print._qualifying_raster_regions(
            page, {}, evidence.image_info
        ) == colored_print._qualifying_raster_regions(page, {})
        assert colored_print._source_color_regions(
            page, evidence.drawings
        ) == colored_print._source_color_regions(page)
        assert _visible_native_text_regions(
            page, evidence.drawings
        ) == _visible_native_text_regions(page)
        assert pickle.dumps(evidence) == snapshot


def test_colored_processor_reuses_only_image_and_same_state_drawings(
    tiers: list[CoverageTier], monkeypatch: pytest.MonkeyPatch
) -> None:
    calls = {"text": 0, "image": 0, "drawings": 0, "texttrace": 0}
    original_get_text = fitz.Page.get_text
    original_get_image_info = fitz.Page.get_image_info
    original_get_drawings = fitz.Page.get_drawings
    original_get_texttrace = fitz.Page.get_texttrace

    def counted_get_text(page: fitz.Page, *args: object, **kwargs: object) -> object:
        if (args[0] if args else kwargs.get("option", "text")) == "dict":
            calls["text"] += 1
        return original_get_text(page, *args, **kwargs)  # type: ignore[arg-type]

    def counted_get_image_info(
        page: fitz.Page, *args: object, **kwargs: object
    ) -> object:
        calls["image"] += 1
        return original_get_image_info(page, *args, **kwargs)  # type: ignore[arg-type]

    def counted_get_drawings(
        page: fitz.Page, *args: object, **kwargs: object
    ) -> object:
        calls["drawings"] += 1
        return original_get_drawings(page, *args, **kwargs)  # type: ignore[arg-type]

    def counted_get_texttrace(
        page: fitz.Page, *args: object, **kwargs: object
    ) -> object:
        calls["texttrace"] += 1
        return original_get_texttrace(page, *args, **kwargs)  # type: ignore[arg-type]

    monkeypatch.setattr(fitz.Page, "get_text", counted_get_text)
    monkeypatch.setattr(fitz.Page, "get_image_info", counted_get_image_info)
    monkeypatch.setattr(fitz.Page, "get_drawings", counted_get_drawings)
    monkeypatch.setattr(fitz.Page, "get_texttrace", counted_get_texttrace)

    result = process(
        pdf(
            [
                lambda page: (
                    page.insert_text((20, 70), "Native text"),
                    page.insert_image(
                        fitz.Rect(20, 100, 140, 220),
                        pixmap=solid_pixmap((30, 80, 160)),
                    ),
                    page.draw_rect(
                        fitz.Rect(160, 100, 280, 220), fill=(0.5, 0.5, 0.5)
                    ),
                )
            ]
        ),
        tiers,
    )

    assert classification(result) == "ACTUAL_COLOR"
    assert calls == {"text": 2, "image": 1, "drawings": 1, "texttrace": 1}


def test_rotated_pricing_does_not_reuse_different_state_drawings(
    tiers: list[CoverageTier], monkeypatch: pytest.MonkeyPatch
) -> None:
    drawing_calls = 0
    original_get_drawings = fitz.Page.get_drawings

    def counted_get_drawings(
        page: fitz.Page, *args: object, **kwargs: object
    ) -> object:
        nonlocal drawing_calls
        drawing_calls += 1
        return original_get_drawings(page, *args, **kwargs)  # type: ignore[arg-type]

    monkeypatch.setattr(fitz.Page, "get_drawings", counted_get_drawings)

    def configure(page: fitz.Page) -> None:
        page.insert_text((20, 70), "Native text")
        page.draw_rect(fitz.Rect(20, 100, 280, 220), fill=(0.5, 0.5, 0.5))
        page.set_rotation(90)

    result = process(pdf([configure]), tiers)

    assert classification(result) == "ACTUAL_COLOR"
    assert drawing_calls == 2


def context(tiers: list[CoverageTier], pages: int) -> ClaimContext:
    queued_at = datetime(2026, 8, 29, tzinfo=UTC)
    return ClaimContext(
        analysis_id=UUID(int=701),
        file_id=UUID(int=702),
        submission_id=UUID(int=703),
        service_code="colored_print",
        extension="pdf",
        mime_type="application/pdf",
        page_count=pages,
        original_bucket="order-files",
        original_object_path="source.pdf",
        preview_bucket=None,
        preview_object_path=None,
        engine_version="afa-test",
        worker_id="test-worker",
        attempt_count=1,
        queued_at=queued_at,
        lease_expires_at=queued_at + timedelta(minutes=2),
        coverage_tiers=tiers,
    )


def process(content: bytes, tiers: list[CoverageTier]):
    return ColoredPrintProcessor().process(
        context(tiers, 1),
        AnalysisArtifact(content=content, source="validated_original"),
    )


def first_page(result: object) -> dict[str, object]:
    return result.page_results[0]  # type: ignore[attr-defined,no-any-return]


def payload(result: object) -> dict[str, object]:
    value = first_page(result)["analysis_payload"]
    assert isinstance(value, dict)
    return value


def classification(result: object) -> str:
    value = payload(result)["page_classification"]
    assert isinstance(value, str)
    return value


def test_algorithm_and_near_black_contract_are_exact() -> None:
    assert ALGORITHM_VERSION == "colored-printable-color-v5"
    assert NATIVE_TEXT_NEAR_BLACK_MAXIMUM == 64
    assert NATIVE_TEXT_NEUTRALITY_MAXIMUM == 16
    assert _near_black((0, 0, 0))
    assert _near_black((32, 32, 32))
    assert _near_black((64, 64, 64))
    assert not _near_black((80, 80, 80))
    assert not _near_black((64, 47, 64))


def test_direct_exact_white_count_matches_full_histogram() -> None:
    deterministic_samples = [
        bytes((255, 255, 255) * 32),
        bytes((0, 0, 0) * 32),
        bytes((255, 0, 0) * 32),
        bytes((127, 127, 127) * 32),
        bytes((255, 255, 255, 0, 0, 0) * 16),
        bytes((255, 255, 255)),
        bytes((254, 255, 255)),
        bytes((255, 254, 255)),
        bytes((255, 255, 254)),
        bytes((254, 254, 254)),
        bytes(
            (
                1, 2, 3,
                255, 255, 255,
                64, 128, 192,
                254, 255, 255,
                255, 255, 255,
                17, 17, 17,
            )
        ),
        bytes((255, 255, 255, 254, 255, 255, 0, 0, 0, 255, 0, 0) * 250_000),
    ]
    for samples in deterministic_samples:
        pixmap = rgb_pixmap(samples)
        expected = _color_counts(pixmap).get(b"\xff\xff\xff", 0)
        assert _exact_white_pixel_count(pixmap) == expected


def test_direct_exact_white_count_rejects_alpha_channel() -> None:
    with pytest.raises(
        ColoredPrintProcessingError,
        match="rendered RGB pixel buffer is incomplete",
    ):
        _exact_white_pixel_count(solid_pixmap((255, 255, 255), alpha=255))


def test_exact_white_is_excluded_and_resolves_as_blank(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.insert_image(page.rect, pixmap=solid_pixmap((255, 255, 255)))])
    result = process(content, tiers)
    assert classification(result) == "BLANK"
    assert first_page(result)["colored_pricing_coverage_pct"] == 0
    assert payload(result)["pricing_family"] == "blank"


def test_near_white_non_text_pixels_are_counted(tiers: list[CoverageTier]) -> None:
    content = pdf([lambda page: page.insert_image(fitz.Rect(0, 0, 150, 400), pixmap=solid_pixmap((254, 254, 254)))])
    result = process(content, tiers)
    assert classification(result) == "ACTUAL_COLOR"
    assert first_page(result)["colored_pricing_coverage_pct"] == pytest.approx(50.0, abs=0.1)


@pytest.mark.parametrize("rgb", [(0, 0, 0), (64, 64, 64)])
def test_native_black_and_near_black_text_antialiasing_is_fully_excluded(
    tiers: list[CoverageTier], rgb: tuple[int, int, int]
) -> None:
    color = tuple(channel / 255 for channel in rgb)
    content = pdf([lambda page: page.insert_text((20, 80), "Visible native text", fontsize=30, color=color)])
    document = fitz.open(stream=content, filetype="pdf")
    try:
        rendered = document[0].get_pixmap(
            matrix=fitz.Matrix(4 / 3, 4 / 3),
            colorspace=fitz.csRGB,
            alpha=False,
        )
        rendered_shades = rendered.color_count(colors=True)
        assert isinstance(rendered_shades, dict)
        assert any(
            max(shade[:3]) > NATIVE_TEXT_NEAR_BLACK_MAXIMUM
            and shade[:3] != b"\xff\xff\xff"
            for shade in rendered_shades
        )
        evidence = rendered_pricing_evidence(document[0], pixmap=rendered)
    finally:
        document.close()
    assert evidence.excluded_native_text_pixel_count > 0
    assert evidence.eligible_near_black_text_character_count == len("Visiblenativetext")
    assert evidence.qualifying_pixel_count == 0
    assert evidence.coverage_pct == Decimal("0.00")

    result = process(content, tiers)
    assert classification(result) == "MONOCHROME"
    assert first_page(result)["colored_pricing_coverage_pct"] == 0


@pytest.mark.parametrize("rgb", [(80, 80, 80), (64, 0, 64)])
def test_native_text_outside_near_black_contract_is_counted(
    tiers: list[CoverageTier], rgb: tuple[int, int, int]
) -> None:
    color = tuple(channel / 255 for channel in rgb)
    result = process(pdf([lambda page: page.insert_text((20, 80), "Visible native text", fontsize=30, color=color)]), tiers)
    assert classification(result) == "ACTUAL_COLOR"
    evidence = payload(result)["evidence"]
    assert isinstance(evidence, dict)
    assert evidence["eligible_near_black_text_character_count"] == 0
    assert first_page(result)["colored_pricing_coverage_pct"] > 0


def test_black_native_text_over_colored_background_preserves_background_coverage(
    tiers: list[CoverageTier],
) -> None:
    def background_only(page: fitz.Page) -> None:
        page.draw_rect(
            fitz.Rect(0, 0, 150, 400), color=None, fill=(1, 0, 0)
        )

    def background_with_text(page: fitz.Page) -> None:
        background_only(page)
        page.insert_text(
            (20, 80), "Native black text", fontsize=30, color=(0, 0, 0)
        )

    background_result = process(pdf([background_only]), tiers)
    overlaid_result = process(pdf([background_with_text]), tiers)

    assert classification(overlaid_result) == "ACTUAL_COLOR"
    assert first_page(overlaid_result)["colored_pricing_coverage_pct"] == (
        first_page(background_result)["colored_pricing_coverage_pct"]
    )
    evidence = payload(overlaid_result)["evidence"]
    assert isinstance(evidence, dict)
    assert evidence["eligible_near_black_text_character_count"] == len(
        "Nativeblacktext"
    )


def test_text_run_selector_does_not_remove_overlapping_colored_text() -> None:
    def colored_text_only(page: fitz.Page) -> None:
        page.insert_text((70, 100), "X", fontsize=28, color=(1, 0, 0))

    def colored_text_between_black_glyphs(page: fitz.Page) -> None:
        page.insert_text(
            (20, 100), "A          A", fontsize=28, color=(0, 0, 0)
        )
        colored_text_only(page)

    baseline = fitz.open(stream=pdf([colored_text_only]), filetype="pdf")
    overlaid = fitz.open(
        stream=pdf([colored_text_between_black_glyphs]), filetype="pdf"
    )
    try:
        selectors, _, eligible_characters = _visible_native_text_regions(
            overlaid[0]
        )
        baseline_evidence = rendered_pricing_evidence(baseline[0])
        overlaid_evidence = rendered_pricing_evidence(overlaid[0])
    finally:
        baseline.close()
        overlaid.close()

    assert eligible_characters == 2
    assert len(selectors) == 2
    assert overlaid_evidence.qualifying_pixel_count == (
        baseline_evidence.qualifying_pixel_count
    )
    assert overlaid_evidence.coverage_pct == baseline_evidence.coverage_pct


def test_text_heavy_native_black_page_uses_bounded_run_selectors() -> None:
    source = fitz.open()
    page = source.new_page(width=612, height=792)
    for row in range(50):
        page.insert_text(
            (20, 20 + row * 14),
            "Native black text run " * 3,
            fontsize=9,
            color=(0, 0, 0),
        )
    content = source.tobytes()
    source.close()

    document = fitz.open(stream=content, filetype="pdf")
    try:
        selectors, visible_characters, eligible_characters = (
            _visible_native_text_regions(document[0])
        )
        evidence = rendered_pricing_evidence(document[0])
    finally:
        document.close()

    assert eligible_characters >= 2_000
    assert eligible_characters == visible_characters
    assert len(selectors) * 20 < eligible_characters
    assert evidence.eligible_near_black_text_character_count == eligible_characters
    assert evidence.qualifying_pixel_count == 0
    assert evidence.coverage_pct == Decimal("0.00")


def test_later_opaque_fill_does_not_reclassify_hidden_text_pixels(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        page.insert_text((20, 80), "Hidden native text", fontsize=30, color=(0, 0, 0))
        page.draw_rect(page.rect, color=None, fill=(0, 0, 0), overlay=True)

    result = process(pdf([configure]), tiers)
    evidence = payload(result)["evidence"]
    assert isinstance(evidence, dict)
    assert evidence["visible_native_text_character_count"] == 0
    assert evidence["excluded_native_near_black_text_pixel_count"] == 0


@pytest.mark.parametrize("rgb", [(0, 0, 0), (32, 32, 32)])
def test_black_and_near_black_raster_pixels_are_counted(
    tiers: list[CoverageTier], rgb: tuple[int, int, int]
) -> None:
    content = pdf([lambda page: page.insert_image(fitz.Rect(0, 0, 150, 400), pixmap=solid_pixmap(rgb))])
    result = process(content, tiers)
    assert classification(result) == "ACTUAL_COLOR"
    assert first_page(result)["colored_pricing_coverage_pct"] == pytest.approx(50.0, abs=0.1)


def test_full_page_raster_uses_normal_whole_color_pricing(
    tiers: list[CoverageTier],
) -> None:
    result = process(pdf([lambda page: page.insert_image(page.rect, pixmap=solid_pixmap((0, 0, 0)))]), tiers)
    assert classification(result) == "ACTUAL_COLOR"
    assert payload(result)["colored_tier_code"] == "colored_whole"
    assert payload(result)["pricing_family"] == "colored"
    assert "pricing_override" not in payload(result)
    assert first_page(result)["coverage_tier_id"] is not None


def test_optimized_colored_path_matches_full_bw_observation_reference(
    tiers: list[CoverageTier], monkeypatch: pytest.MonkeyPatch
) -> None:
    content = pdf(
        [
            lambda page: page.insert_image(
                page.rect, pixmap=solid_pixmap((30, 80, 160))
            ),
            lambda page: page.insert_text(
                (20, 80), "Native black text", fontsize=30, color=(0, 0, 0)
            ),
            lambda page: page.insert_image(
                page.rect, pixmap=solid_pixmap((255, 255, 255))
            ),
        ]
    )
    claim = context(tiers, 3)
    optimized_observe = colored_print._observe

    def full_observe(
        document: fitz.Document,
        cancellation_checkpoint: object = None,
        **kwargs: object,
    ) -> list[object]:
        return bw_print._observe(
            document,
            cancellation_checkpoint,  # type: ignore[arg-type]
            reusable_evidence_sink=kwargs.get("reusable_evidence_sink"),  # type: ignore[arg-type]
        )  # type: ignore[return-value]

    monkeypatch.setattr(colored_print, "_observe", full_observe)
    reference = ColoredPrintProcessor().process(
        claim, AnalysisArtifact(content=content, source="validated_original")
    )
    monkeypatch.setattr(colored_print, "_observe", optimized_observe)
    optimized = ColoredPrintProcessor().process(
        claim, AnalysisArtifact(content=content, source="validated_original")
    )

    assert optimized == reference
    assert [classification(optimized)] == ["ACTUAL_COLOR"]
    assert [
        page["analysis_payload"]["page_classification"]
        for page in optimized.page_results
    ] == ["ACTUAL_COLOR", "MONOCHROME", "BLANK"]


def test_actual_color_skips_irrelevant_bw_raster_features_and_logs_timings(
    tiers: list[CoverageTier], monkeypatch: pytest.MonkeyPatch
) -> None:
    raster_feature_calls = 0
    page_evidence_calls = 0
    timing_record: dict[str, object] = {}
    original_raster_features = bw_print._raster_features
    original_color_evidence = colored_print.rendered_color_evidence

    def counted_raster_features(pixmap: fitz.Pixmap) -> tuple[bool, float, float, bool]:
        nonlocal raster_feature_calls
        raster_feature_calls += 1
        return original_raster_features(pixmap)

    def counted_color_evidence(*args: object, **kwargs: object) -> object:
        nonlocal page_evidence_calls
        page_evidence_calls += 1
        return original_color_evidence(*args, **kwargs)  # type: ignore[arg-type]

    def capture_timing(_message: str, *, extra: dict[str, object]) -> None:
        timing_record.update(extra)

    monkeypatch.setattr(bw_print, "_raster_features", counted_raster_features)
    monkeypatch.setattr(
        colored_print, "rendered_color_evidence", counted_color_evidence
    )
    monkeypatch.setattr(colored_print.LOGGER, "info", capture_timing)

    content = pdf(
        [
            lambda page: page.insert_image(
                page.rect, pixmap=solid_pixmap((30, 80, 160))
            ),
            lambda page: page.insert_image(
                page.rect, pixmap=solid_pixmap((160, 80, 30))
            ),
        ]
    )
    result = ColoredPrintProcessor().process(
        context(tiers, 2),
        AnalysisArtifact(content=content, source="validated_original"),
    )

    assert all(
        page["analysis_payload"]["page_classification"] == "ACTUAL_COLOR"
        for page in result.page_results
    )
    assert raster_feature_calls == 0
    assert page_evidence_calls == 2
    assert timing_record["page_count"] == 2
    assert isinstance(timing_record["processor_seconds"], float)
    assert timing_record["observation_seconds"] >= 0
    assert timing_record["evidence_seconds"] >= 0
    assert timing_record["raster_feature_seconds"] >= 0


def test_independent_raw_page_evidence_is_order_neutral_and_serializable(
    tiers: list[CoverageTier],
) -> None:
    content = pdf(
        [
            lambda page: page.insert_image(
                page.rect, pixmap=solid_pixmap((30, 80, 160))
            ),
            lambda page: page.insert_text(
                (20, 80), "Native black text", fontsize=30, color=(0, 0, 0)
            ),
            None,
        ]
    )
    document_context = ColoredDocumentContext(page_count=3)
    with fitz.open(stream=content, filetype="pdf") as document:
        observations = bw_print._observe(
            document,
            raster_feature_predicate=lambda _index, _region: False,
        )
        forward = [
            analyze_raw_page(
                document,
                PageAnalysisInput(document_context, index, observations[index]),
            )
            for index in range(3)
        ]

    reverse = []
    for index in reversed(range(3)):
        with fitz.open(stream=content, filetype="pdf") as independent_document:
            reverse.append(
                analyze_raw_page(
                    independent_document,
                    PageAnalysisInput(document_context, index, observations[index]),
                )
            )

    ordered_reverse = _canonical_raw_page_evidence(reverse, 3)
    assert ordered_reverse == forward
    assert pickle.loads(
        pickle.dumps(PageAnalysisInput(document_context, 1, observations[1]))
    ) == (
        PageAnalysisInput(document_context, 1, observations[1])
    )
    assert pickle.loads(pickle.dumps(ordered_reverse[1])) == ordered_reverse[1]

    with fitz.open(stream=content, filetype="pdf") as document:
        observations = _with_required_monochrome_raster_features(
            document,
            [raw.observation for raw in ordered_reverse],
            [raw.color for raw in ordered_reverse],
            [raw.pricing for raw in ordered_reverse],
        )
    assembled = classify_observations(
        observations,
        [raw.color for raw in ordered_reverse],
        tiers,
        [raw.pricing for raw in ordered_reverse],
    )
    serial = ColoredPrintProcessor().process(
        context(tiers, 3),
        AnalysisArtifact(content=content, source="validated_original"),
    )
    assert assembled == serial.page_results
    assert [page["page_number"] for page in assembled] == [1, 2, 3]


def test_rendered_pricing_consistency_guard_remains_fail_closed(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    content = pdf(
        [
            lambda page: page.insert_text(
                (20, 80), "Native black text", fontsize=30, color=(0, 0, 0)
            )
        ]
    )
    with fitz.open(stream=content, filetype="pdf") as document:
        page = document[0]
        original = page.get_pixmap(
            matrix=fitz.Matrix(colored_print.RENDER_SCALE, colored_print.RENDER_SCALE),
            colorspace=fitz.csRGB,
            alpha=False,
        )

        def impossible_without_text(
            _page: fitz.Page, _regions: list[object]
        ) -> fitz.Pixmap:
            pixmap = fitz.Pixmap(
                fitz.csRGB,
                fitz.IRect(0, 0, original.width, original.height),
                False,
            )
            pixmap.set_rect(pixmap.irect, (0, 0, 0))
            return pixmap

        monkeypatch.setattr(
            colored_print,
            "_render_without_eligible_native_text",
            impossible_without_text,
        )
        with pytest.raises(
            ColoredPrintProcessingError,
            match="rendered v4 pricing coverage is inconsistent",
        ):
            rendered_pricing_evidence(page, pixmap=original)


def test_repeated_source_xref_qualification_is_cached_without_pixmap_retention(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    source = fitz.open()
    first = source.new_page(width=300, height=400)
    xref = first.insert_image(
        fitz.Rect(0, 0, 150, 400), pixmap=solid_pixmap((30, 80, 160))
    )
    second = source.new_page(width=300, height=400)
    second.insert_image(fitz.Rect(0, 0, 150, 400), xref=xref)
    content = source.tobytes()
    source.close()

    qualification_calls = 0
    original_qualification = colored_print._pixmap_has_qualifying_source_pixels

    def counted_qualification(pixmap: fitz.Pixmap) -> bool:
        nonlocal qualification_calls
        qualification_calls += 1
        return original_qualification(pixmap)

    monkeypatch.setattr(
        colored_print,
        "_pixmap_has_qualifying_source_pixels",
        counted_qualification,
    )
    document = fitz.open(stream=content, filetype="pdf")
    cache: dict[int, bool] = {}
    try:
        first_regions = _qualifying_raster_regions(document[0], cache)
        second_regions = _qualifying_raster_regions(document[1], cache)
    finally:
        document.close()

    assert qualification_calls == 1
    assert first_regions[1:] == (1, 0)
    assert second_regions[1:] == (1, 0)
    assert cache == {xref: True}
    assert all(isinstance(value, bool) for value in cache.values())


def test_invisible_ocr_does_not_exclude_raster_pixels(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        page.insert_image(page.rect, pixmap=solid_pixmap((0, 0, 0)))
        page.insert_text((20, 80), "Invisible OCR searchable text with many characters", render_mode=3)

    result = process(pdf([configure]), tiers)
    assert classification(result) == "ACTUAL_COLOR"
    evidence = payload(result)["evidence"]
    assert isinstance(evidence, dict)
    assert evidence["visible_native_text_character_count"] == 0
    assert evidence["excluded_native_near_black_text_pixel_count"] == 0


def test_blank_scanned_sheet_with_invisible_ocr_remains_blank(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        page.insert_image(page.rect, pixmap=solid_pixmap((255, 255, 255)))
        page.insert_text((20, 80), "Invisible OCR searchable text", render_mode=3)

    result = process(pdf([configure]), tiers)
    assert classification(result) == "BLANK"
    assert first_page(result)["colored_pricing_coverage_pct"] == 0


def test_quarter_coverage_raster_uses_quarter_tier_without_fixed_override(
    tiers: list[CoverageTier],
) -> None:
    result = process(pdf([lambda page: page.insert_image(fitz.Rect(0, 0, 60, 400), pixmap=solid_pixmap((0, 0, 0)))]), tiers)
    assert classification(result) == "ACTUAL_COLOR"
    assert first_page(result)["colored_pricing_coverage_pct"] == pytest.approx(20.0, abs=0.1)
    assert payload(result)["colored_tier_code"] == "colored_quarter"
    assert "pricing_override" not in payload(result)


def test_low_coverage_raster_uses_minimum_tier(tiers: list[CoverageTier]) -> None:
    result = process(pdf([lambda page: page.insert_image(fitz.Rect(0, 0, 30, 400), pixmap=solid_pixmap((0, 0, 0)))]), tiers)
    assert classification(result) == "ACTUAL_COLOR"
    assert first_page(result)["colored_pricing_coverage_pct"] == pytest.approx(10.0, abs=0.1)
    assert payload(result)["colored_tier_code"] == "colored_minimum"


def test_page_dominating_raster_with_meaningful_visible_text_uses_normal_pricing(
    tiers: list[CoverageTier],
) -> None:
    def configure(page: fitz.Page) -> None:
        page.insert_image(page.rect, pixmap=solid_pixmap((30, 80, 160)))
        page.insert_text((20, 80), "Meaningful visible native hybrid text", fontsize=20, color=(1, 1, 1))

    result = process(pdf([configure]), tiers)
    assert classification(result) == "ACTUAL_COLOR"
    assert payload(result)["colored_tier_code"] == "colored_whole"


def test_graded_soft_mask_and_inline_image_no_longer_use_v3_rejection(
    tiers: list[CoverageTier],
) -> None:
    soft_mask = pdf([lambda page: page.insert_image(fitz.Rect(0, 0, 150, 400), pixmap=graded_alpha_pixmap((30, 80, 160)))])
    assert classification(process(soft_mask, tiers)) == "ACTUAL_COLOR"
    assert classification(process(inline_image_pdf(), tiers)) == "ACTUAL_COLOR"


@pytest.mark.parametrize(
    ("coverage", "expected"),
    [
        ("0.00", "colored_minimum"),
        ("17.29", "colored_minimum"),
        ("17.30", "colored_quarter"),
        ("26.73", "colored_quarter"),
        ("26.74", "colored_medium"),
        ("40.97", "colored_medium"),
        ("40.98", "colored_whole"),
        ("100.00", "colored_whole"),
    ],
)
def test_normal_colored_tier_boundaries_are_unchanged(coverage: str, expected: str) -> None:
    assert colored_tier_code(False, Decimal(coverage)) == expected
