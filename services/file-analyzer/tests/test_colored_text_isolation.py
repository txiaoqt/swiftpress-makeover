"""Sanitized CP-01 layered-render regressions; no customer artifacts."""
from decimal import Decimal

import fitz
import numpy as np
import pytest

from app.models import AnalysisArtifact
from app.processors import colored_print as v5
from app.processors.colored_print_v6 import ColoredPrintV6Processor
from app.processors.colored_print_v7 import ColoredPrintV7Processor
from app.processors.colored_print_v8 import ColoredPrintV8Processor, _CommercialTextPage
from test_colored_print import context
from test_colored_v6 import tiers


def layered_pdf(*, chromatic=False, ordinary_text=False):
    with fitz.open() as document:
        page = document.new_page(width=150, height=150)
        page.draw_rect(fitz.Rect(0, 0, 150, 100), color=None, fill=(0.99, 0.99, 0.99))
        if chromatic:
            page.insert_text((5, 25), "Navy", fontsize=15, color=(0.04, 0.08, 0.1))
        page.insert_text((5, 75), "Layered TEXT", fontsize=20, color=(0.24, 0.24, 0.24))
        # Apply blending only to this text operation. Its lightened background
        # contains exact-white pixels absent from the text-suppressed render.
        stream = page.get_contents()[-1]
        document.update_stream(stream, document.xref_stream(stream).replace(b"q\n", b"q\n/CP gs\n", 1))
        resources = int(document.xref_get_key(page.xref, "Resources")[1].split()[0])
        document.xref_set_key(resources, "ExtGState", "<</CP <</BM /ColorDodge>>>>")
        if ordinary_text:
            page.insert_text((5, 130), "Ordinary", fontsize=20, color=(0, 0, 0))
        return document.tobytes()


@pytest.mark.parametrize("processor", [v5.ColoredPrintProcessor, ColoredPrintV6Processor,
                                      ColoredPrintV7Processor, ColoredPrintV8Processor])
@pytest.mark.parametrize("chromatic", [False, True])
@pytest.mark.parametrize("ordinary_text", [False, True])
def test_layered_pixels_partition_original_ink_once(tiers, processor, chromatic, ordinary_text):
    content = layered_pdf(chromatic=chromatic, ordinary_text=ordinary_text)
    with fitz.open(stream=content, filetype="pdf") as document:
        page = document[0]
        original = page.get_pixmap(matrix=fitz.Matrix(v5.RENDER_SCALE, v5.RENDER_SCALE),
                                   colorspace=fitz.csRGB, alpha=False)
        selector_page = _CommercialTextPage(page) if processor is ColoredPrintV8Processor else page
        regions, _, _ = v5._visible_native_text_regions(selector_page)
        isolated = v5._render_without_eligible_native_text(page, regions)
        printed = np.any(v5._pixmap_pixels(original) != 255, axis=2)
        visual = np.any(v5._pixmap_pixels(isolated) != 255, axis=2)
        assert np.count_nonzero(~printed & visual) > 0
        if not ordinary_text:
            # The pre-correction subtraction necessarily raised its guard.
            assert int(np.count_nonzero(printed)) - int(np.count_nonzero(visual)) < 0
        expected_q = int(np.count_nonzero(printed & visual))
        expected_x = int(np.count_nonzero(printed & ~visual))
        physical = v5.rendered_color_evidence(page, pixmap=original)
        observation = v5._observe(document)[0]
        n = original.width * original.height
        white = v5._exact_white_pixel_count(original)

    result = processor().process(context(tiers, 1), AnalysisArtifact(content=content, source="validated_original"))
    page = result.page_results[0]
    evidence = page["analysis_payload"]["evidence"]
    assert evidence["pricing_qualifying_pixel_count"] == expected_q
    assert evidence["excluded_native_near_black_text_pixel_count"] == expected_x
    assert white + expected_q + expected_x == n
    assert evidence["exact_white_pixel_count"] == white
    numerator = expected_q + expected_x if processor is ColoredPrintV6Processor else expected_q
    assert page["colored_pricing_coverage_pct"] == float(v5._rounded_percentage(Decimal(numerator) * 100 / n))
    assert page["black_coverage_pct"] == float(observation.black_coverage_pct)
    assert page["colored_coverage_pct"] == float(physical.coverage_pct)
    assert evidence["qualifying_gray_or_color_pixel_count"] == physical.qualifying_pixel_count
    assert evidence.get("commercial_render_pixel_count", n) == n


def test_cached_white_count_and_changed_geometry_fail_closed():
    with fitz.open(stream=layered_pdf(), filetype="pdf") as document:
        page = document[0]
        original = page.get_pixmap(matrix=fitz.Matrix(v5.RENDER_SCALE, v5.RENDER_SCALE),
                                   colorspace=fitz.csRGB, alpha=False)
        with pytest.raises(v5.ColoredPrintProcessingError, match="inconsistent"):
            v5.rendered_pricing_evidence(page, pixmap=original, exact_white_pixel_count=0)
        regions, _, _ = v5._visible_native_text_regions(page)
        wrong_geometry = fitz.Pixmap(fitz.csRGB, fitz.IRect(0, 0, original.height, original.width + 1), False)
        with pytest.raises(v5.ColoredPrintProcessingError, match="inconsistent"):
            v5._isolated_pixel_partition(original, wrong_geometry, regions,
                                         v5._exact_white_pixel_count(original), v5._source_visual_regions(page))


def test_source_edge_redraw_is_not_attributed_to_text_and_unbacked_ink_fails():
    with fitz.open(stream=layered_pdf(), filetype="pdf") as document:
        page = document[0]
        original = page.get_pixmap(matrix=fitz.Matrix(v5.RENDER_SCALE, v5.RENDER_SCALE),
                                   colorspace=fitz.csRGB, alpha=False)
        regions, _, _ = v5._visible_native_text_regions(page)
        isolated = v5._render_without_eligible_native_text(page, regions)
        white = v5._exact_white_pixel_count(original)
        visual_regions = v5._source_visual_regions(page)
        reference = v5._isolated_pixel_partition(original, isolated, regions, white, visual_regions)
        # Simulate the exact-file redaction seam: a visual pixel changes white
        # membership outside all eligible glyphs. Canonical ink stays visual.
        assert original.pixel(10, 10) != (255, 255, 255)
        isolated.set_pixel(10, 10, (255, 255, 255))
        assert v5._isolated_pixel_partition(original, isolated, regions, white, visual_regions) == reference
        # No source operation accounts for ink in the lower-right empty margin.
        isolated.set_pixel(195, 195, (0, 0, 0))
        with pytest.raises(v5.ColoredPrintProcessingError, match="inconsistent"):
            v5._isolated_pixel_partition(original, isolated, regions, white, visual_regions)


def test_rotated_layered_page_retains_partition_and_restores_rotation():
    content = layered_pdf()
    with fitz.open(stream=content, filetype="pdf") as document:
        page = document[0]
        reference = v5.rendered_pricing_evidence(page)
        page.set_rotation(90)
        assert v5.rendered_pricing_evidence(page) == reference
        assert page.rotation == 90
