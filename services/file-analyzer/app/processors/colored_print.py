from __future__ import annotations

from dataclasses import dataclass, replace
from decimal import Decimal, ROUND_HALF_UP
from enum import StrEnum
import logging
import math
from collections.abc import Callable
from time import perf_counter

import fitz
import numpy as np
from numpy.typing import NDArray

from ..models import AnalysisArtifact, AnalysisCancelled, ClaimContext, CoverageTier, ProcessorResult
from .bw_print import (
    DetectionState,
    ImageRegion,
    PageObservation,
    PageReusableEvidence,
    LayoutRegion,
    _logo_states,
    _image_regions,
    _observe,
    _region_from_bbox,
    page_reusable_evidence_matches,
    commercial_coverage_percentage,
    is_blank_page,
    visual_union_percentage,
    VISUAL_SURCHARGE_HIGH_MINIMUM,
    VISUAL_SURCHARGE_LOW_MINIMUM,
)


class ColoredPrintProcessingError(RuntimeError):
    """The canonical artifact could not produce trustworthy Colored facts."""


class ColorDetectionState(StrEnum):
    NOT_DETECTED = "NOT_DETECTED"
    DETECTED = "DETECTED"
    UNCERTAIN = "UNCERTAIN"


class ColoredPageClassification(StrEnum):
    BLANK = "BLANK"
    MONOCHROME = "MONOCHROME"
    ACTUAL_COLOR = "ACTUAL_COLOR"


ALGORITHM_VERSION = "colored-printable-color-v5"

# PyMuPDF anti-aliasing can introduce very small RGB channel differences around
# otherwise neutral marks. Differences up to three channel values are treated
# as render noise. Anything stronger is real chroma; uncertainty is never
# allowed to enter the cheaper Monochrome branch.
RGB_CHROMA_NOISE_TOLERANCE = 3
RENDER_SCALE = 4 / 3
SOURCE_BLACK_MAXIMUM = 0
SOURCE_WHITE_MINIMUM = 255
NATIVE_TEXT_NEAR_BLACK_MAXIMUM = 64
NATIVE_TEXT_NEUTRALITY_MAXIMUM = 16

LOGGER = logging.getLogger("swiftpress.file_analyzer.colored_print")


@dataclass(frozen=True)
class ColorEvidence:
    state: ColorDetectionState
    coverage_pct: Decimal
    qualifying_pixel_count: int
    source_gray_or_color_object_count: int
    qualifying_raster_count: int
    uninspectable_raster_count: int
    render_width: int = 0
    render_height: int = 0
    qualifying_mask: bytes = b""


@dataclass(frozen=True)
class PricingEvidence:
    coverage_pct: Decimal
    qualifying_pixel_count: int
    exact_white_pixel_count: int
    excluded_native_text_pixel_count: int
    visible_native_text_character_count: int
    eligible_near_black_text_character_count: int
    render_width: int
    render_height: int
    qualifying_mask: bytes


@dataclass(frozen=True)
class ColoredDocumentContext:
    """Small immutable contract shared by document-owned page computations."""

    page_count: int
    algorithm_version: str = ALGORITHM_VERSION
    render_scale: float = RENDER_SCALE


@dataclass(frozen=True)
class PageAnalysisInput:
    """Serializable page identity; the owning execution context opens the PDF."""

    document: ColoredDocumentContext
    page_index: int
    observation: PageObservation
    reusable_evidence: PageReusableEvidence | None = None


@dataclass(frozen=True)
class RawPageEvidence:
    """Plain deterministic evidence returned before document-level enrichment."""

    page_index: int
    observation: PageObservation
    color: ColorEvidence
    pricing: PricingEvidence


def _rounded_percentage(value: float | Decimal) -> Decimal:
    return Decimal(str(value)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def colored_tier_code(is_blank: bool, occupancy: Decimal) -> str:
    if is_blank:
        return "colored_blank"
    if occupancy <= Decimal("17.29"):
        return "colored_minimum"
    if occupancy <= Decimal("26.73"):
        return "colored_quarter"
    if occupancy <= Decimal("40.97"):
        return "colored_medium"
    return "colored_whole"


def _coverage_tier(tiers: list[CoverageTier], code: str) -> CoverageTier:
    tier = next((candidate for candidate in tiers if candidate.tier_code == code), None)
    if tier is None:
        raise ColoredPrintProcessingError("active Colored coverage tiers are incomplete")
    return tier


def resolve_page_classification(
    *, is_blank: bool, color_state: ColorDetectionState
) -> ColoredPageClassification:
    if is_blank:
        return ColoredPageClassification.BLANK
    if color_state is ColorDetectionState.NOT_DETECTED:
        return ColoredPageClassification.MONOCHROME
    return ColoredPageClassification.ACTUAL_COLOR


def _source_rgb(value: object) -> tuple[int, int, int] | None:
    if isinstance(value, int):
        return ((value >> 16) & 255, (value >> 8) & 255, value & 255)
    if isinstance(value, (tuple, list)) and len(value) in (1, 3, 4) and all(
        isinstance(channel, (int, float)) for channel in value
    ):
        source_channels = value[:3] if len(value) >= 3 else (value[0],) * 3
        channels = tuple(float(channel) for channel in source_channels)
        multiplier = 255 if max(channels) <= 1 else 1
        return tuple(round(max(0, min(channel * multiplier, 255))) for channel in channels)  # type: ignore[return-value]
    return None


def _qualifying_source_color(value: object) -> bool:
    rgb = _source_rgb(value)
    if rgb is None:
        return False
    return not (
        max(rgb) <= SOURCE_BLACK_MAXIMUM
        or min(rgb) >= SOURCE_WHITE_MINIMUM
    )


def _source_color_regions(
    page: fitz.Page,
    drawings: tuple[dict[str, object], ...] | None = None,
) -> tuple[list[LayoutRegion], int]:
    page_rect = page.rect
    regions: list[LayoutRegion] = []
    count = 0
    text = page.get_text("dict")
    for block in text.get("blocks", []):
        if not isinstance(block, dict) or block.get("type") != 0:
            continue
        for line in block.get("lines", []):
            if not isinstance(line, dict):
                continue
            for span in line.get("spans", []):
                if (
                    isinstance(span, dict)
                    and isinstance(span.get("text"), str)
                    and span["text"].strip()
                    and _qualifying_source_color(span.get("color"))
                ):
                    region = _region_from_bbox(span.get("bbox"), page_rect)
                    if region is not None:
                        regions.append(region)
                        count += 1
    page_drawings = drawings if drawings is not None else tuple(page.get_drawings())
    for drawing in page_drawings:
        colors = (
            (drawing.get("fill"), drawing.get("fill_opacity", 1.0)),
            (drawing.get("color"), drawing.get("stroke_opacity", 1.0)),
        )
        if any(
            isinstance(opacity, (int, float))
            and float(opacity) > 0
            and _qualifying_source_color(color)
            for color, opacity in colors
        ):
            region = _region_from_bbox(drawing.get("rect"), page_rect)
            if region is not None:
                regions.append(region)
                count += 1
    return regions, count


def _pixmap_pixels(pixmap: fitz.Pixmap) -> NDArray[np.uint8]:
    """Expose the complete immutable MuPDF sample buffer without copying it."""
    channel_count = pixmap.n - int(pixmap.alpha)
    pixel_count = pixmap.width * pixmap.height
    if (
        channel_count not in (1, 3)
        or pixel_count <= 0
        or pixmap.samples_mv.nbytes != pixel_count * channel_count
    ):
        raise ColoredPrintProcessingError("rendered pixel buffer is incomplete")
    return np.frombuffer(pixmap.samples_mv, dtype=np.uint8).reshape(
        pixmap.height, pixmap.width, channel_count
    )


def _rgb_printed_mask(pixmap: fitz.Pixmap) -> NDArray[np.bool_]:
    channel_count = pixmap.n - int(pixmap.alpha)
    row_pixel_bytes = pixmap.width * channel_count
    if (
        channel_count != 3
        or pixmap.alpha
        or pixmap.colorspace is None
        or pixmap.colorspace.n != 3
        or pixmap.width <= 0
        or pixmap.height <= 0
        or pixmap.stride < row_pixel_bytes
        or pixmap.samples_mv.nbytes != pixmap.height * pixmap.stride
    ):
        raise ColoredPrintProcessingError("rendered RGB pixel buffer is incomplete")
    rows = np.frombuffer(pixmap.samples_mv, dtype=np.uint8).reshape(
        pixmap.height, pixmap.stride
    )
    pixels = rows[:, :row_pixel_bytes].reshape(pixmap.height, pixmap.width, 3)
    return (pixels[..., 0] & pixels[..., 1] & pixels[..., 2]) != SOURCE_WHITE_MINIMUM


def _exact_white_pixel_count(pixmap: fitz.Pixmap) -> int:
    printed = _rgb_printed_mask(pixmap)
    return printed.size - int(np.count_nonzero(printed))


def _pixmap_has_qualifying_source_pixels(pixmap: fitz.Pixmap) -> bool:
    channel_count = pixmap.n - int(pixmap.alpha)
    if channel_count <= 0 or pixmap.width <= 0 or pixmap.height <= 0:
        return False
    pixels = _pixmap_pixels(pixmap)
    if channel_count == 1:
        channel = pixels[:, :, 0]
        return bool(np.any((channel > SOURCE_BLACK_MAXIMUM) & (channel < SOURCE_WHITE_MINIMUM)))
    red = pixels[:, :, 0]
    green = pixels[:, :, 1]
    blue = pixels[:, :, 2]
    above_black = (
        (red > SOURCE_BLACK_MAXIMUM)
        | (green > SOURCE_BLACK_MAXIMUM)
        | (blue > SOURCE_BLACK_MAXIMUM)
    )
    below_white = (
        (red < SOURCE_WHITE_MINIMUM)
        | (green < SOURCE_WHITE_MINIMUM)
        | (blue < SOURCE_WHITE_MINIMUM)
    )
    return bool(
        np.any(above_black & below_white)
    )


def _qualifying_raster_regions(
    page: fitz.Page,
    qualification_cache: dict[int, bool] | None = None,
    image_info: tuple[dict[str, object], ...] | None = None,
) -> tuple[list[LayoutRegion], int, int]:
    regions: list[LayoutRegion] = []
    qualifying = 0
    uninspectable = 0
    images = (
        image_info
        if image_info is not None
        else tuple(page.get_image_info(hashes=True, xrefs=True))
    )
    for image in images:
        region = _region_from_bbox(image.get("bbox"), page.rect)
        if region is None:
            continue
        xref = image.get("xref")
        if not isinstance(xref, int) or xref <= 0:
            uninspectable += 1
            continue
        has_qualifying = (
            qualification_cache.get(xref)
            if qualification_cache is not None
            else None
        )
        if has_qualifying is None:
            try:
                pixmap = fitz.Pixmap(page.parent, xref)
                if pixmap.n - int(pixmap.alpha) not in (1, 3):
                    pixmap = fitz.Pixmap(fitz.csRGB, pixmap)
                has_qualifying = _pixmap_has_qualifying_source_pixels(pixmap)
            except Exception:
                uninspectable += 1
                continue
            if qualification_cache is not None:
                qualification_cache[xref] = has_qualifying
        if has_qualifying:
            regions.append(region)
            qualifying += 1
    return regions, qualifying, uninspectable


def _pixel_region_rectangles(
    regions: list[LayoutRegion],
    width: int,
    height: int,
    page_width: float,
    page_height: float,
) -> list[tuple[int, int, int, int]]:
    """Return disjoint pixel rectangles covering the exact region-mask union."""
    scale_x = width / max(page_width, 1)
    scale_y = height / max(page_height, 1)
    events: dict[int, list[tuple[int, int, int]]] = {}
    for region in regions:
        left = max(0, min(math.floor(region.x0 * scale_x), width))
        right = max(0, min(math.ceil(region.x1 * scale_x), width))
        top = max(0, min(math.floor(region.y0 * scale_y), height))
        bottom = max(0, min(math.ceil(region.y1 * scale_y), height))
        if right <= left or bottom <= top:
            continue
        events.setdefault(top, []).append((left, right, 1))
        events.setdefault(bottom, []).append((left, right, -1))

    active: dict[tuple[int, int], int] = {}
    rectangles: list[tuple[int, int, int, int]] = []
    boundaries = sorted(events)
    for boundary_index, top in enumerate(boundaries[:-1]):
        for left, right, delta in events[top]:
            key = (left, right)
            count = active.get(key, 0) + delta
            if count:
                active[key] = count
            else:
                active.pop(key, None)
        bottom = boundaries[boundary_index + 1]
        if bottom <= top or not active:
            continue
        merged: list[list[int]] = []
        for left, right in sorted(active):
            if not merged or left > merged[-1][1]:
                merged.append([left, right])
            else:
                merged[-1][1] = max(merged[-1][1], right)
        rectangles.extend((left, top, right, bottom) for left, right in merged)
    return rectangles


def _color_counts(
    pixmap: fitz.Pixmap, clip: fitz.IRect | None = None
) -> dict[bytes, int]:
    """Use MuPDF's compiled color histogram instead of decoding pixels in Python."""
    counts = pixmap.color_count(colors=True, clip=clip)
    if not isinstance(counts, dict):
        raise ColoredPrintProcessingError("rendered color histogram is incomplete")
    return counts


def _count_matching_colors(
    counts: dict[bytes, int], predicate: Callable[[tuple[int, int, int]], bool]
) -> int:
    return sum(
        count
        for color, count in counts.items()
        if predicate(tuple(color[:3]))
    )


def _count_matching_region_pixels(
    pixmap: fitz.Pixmap,
    rectangles: list[tuple[int, int, int, int]],
    predicate: Callable[[tuple[int, int, int]], bool],
) -> int:
    return sum(
        _count_matching_colors(
            _color_counts(
                pixmap,
                fitz.IRect(
                    pixmap.x + left,
                    pixmap.y + top,
                    pixmap.x + right,
                    pixmap.y + bottom,
                ),
            ),
            predicate,
        )
        for left, top, right, bottom in rectangles
    )


def _count_vectorized_color_pixels(
    pixmap: fitz.Pixmap,
    rectangles: list[tuple[int, int, int, int]],
) -> int:
    """Evaluate the exact V5 chroma and neutral-region masks in native code.

    The rectangles are the disjoint union produced by
    ``_pixel_region_rectangles``. Consequently neutral source pixels are
    counted once, exactly as the historical clipped-histogram implementation.
    Every rendered pixel participates in the whole-page chroma mask.
    """
    pixels = _pixmap_pixels(pixmap)
    if pixels.shape[2] != 3:
        raise ColoredPrintProcessingError("rendered RGB evidence is incomplete")

    # Element-wise operations avoid a reduction over the three interleaved channels.
    red, green, blue = pixels[..., 0], pixels[..., 1], pixels[..., 2]
    channel_min = np.minimum(np.minimum(red, green), blue)
    channel_max = np.maximum(np.maximum(red, green), blue)
    chroma = (
        (channel_max > SOURCE_BLACK_MAXIMUM)
        & (channel_min < SOURCE_WHITE_MINIMUM)
        & ((channel_max.astype(np.int16) - channel_min) > RGB_CHROMA_NOISE_TOLERANCE)
    )
    detected_pixels = int(np.count_nonzero(chroma))

    for left, top, right, bottom in rectangles:
        region_min = channel_min[top:bottom, left:right]
        region_max = channel_max[top:bottom, left:right]
        neutral = (
            (region_max > SOURCE_BLACK_MAXIMUM)
            & (region_min < SOURCE_WHITE_MINIMUM)
            & (
                (region_max.astype(np.int16) - region_min)
                <= RGB_CHROMA_NOISE_TOLERANCE
            )
        )
        detected_pixels += int(np.count_nonzero(neutral))
    return detected_pixels


def rendered_color_evidence(
    page: fitz.Page,
    *,
    pixmap: fitz.Pixmap | None = None,
    raster_qualification_cache: dict[int, bool] | None = None,
    reusable_evidence: PageReusableEvidence | None = None,
) -> ColorEvidence:
    """Return source-aware gray/chromatic area over the complete page render.

    Source colors identify genuine gray/color text and vectors, while embedded
    source pixels identify genuine grayscale/color raster content. This keeps
    renderer-created gray edges around source-black objects out of Color
    Coverage without discarding intentional gray.
    """
    pixmap = pixmap or page.get_pixmap(
        matrix=fitz.Matrix(RENDER_SCALE, RENDER_SCALE),
        colorspace=fitz.csRGB,
        alpha=False,
    )
    if pixmap.n != 3 or pixmap.width <= 0 or pixmap.height <= 0:
        return ColorEvidence(ColorDetectionState.UNCERTAIN, Decimal("0.00"), 0, 0, 0, 0)

    pixel_count = pixmap.width * pixmap.height
    if pixmap.samples_mv.nbytes != pixel_count * 3:
        return ColorEvidence(ColorDetectionState.UNCERTAIN, Decimal("0.00"), 0, 0, 0, 0)

    matching_evidence = (
        reusable_evidence
        if reusable_evidence is not None
        and page_reusable_evidence_matches(page, reusable_evidence)
        else None
    )
    source_regions, source_object_count = _source_color_regions(
        page,
        None if matching_evidence is None else matching_evidence.drawings,
    )
    raster_regions, qualifying_raster_count, uninspectable_raster_count = (
        _qualifying_raster_regions(
            page,
            raster_qualification_cache,
            None if matching_evidence is None else matching_evidence.image_info,
        )
    )
    qualifying_regions = [*source_regions, *raster_regions]
    qualifying_rectangles = _pixel_region_rectangles(
        qualifying_regions,
        pixmap.width,
        pixmap.height,
        float(page.rect.width),
        float(page.rect.height),
    )
    detected_pixels = _count_vectorized_color_pixels(pixmap, qualifying_rectangles)

    state = (
        ColorDetectionState.DETECTED
        if detected_pixels > 0
        else ColorDetectionState.UNCERTAIN
        if uninspectable_raster_count > 0
        else ColorDetectionState.NOT_DETECTED
    )
    coverage = _rounded_percentage((detected_pixels / max(pixel_count, 1)) * 100)
    return ColorEvidence(
        state,
        coverage,
        detected_pixels,
        source_object_count,
        qualifying_raster_count,
        uninspectable_raster_count,
        pixmap.width,
        pixmap.height,
        b"",
    )


def _near_black(rgb: tuple[int, int, int]) -> bool:
    return (
        max(rgb) <= NATIVE_TEXT_NEAR_BLACK_MAXIMUM
        and max(rgb) - min(rgb) <= NATIVE_TEXT_NEUTRALITY_MAXIMUM
    )


def _trace_source_rgb(value: object) -> tuple[int, int, int] | None:
    if isinstance(value, int):
        return ((value >> 16) & 255, (value >> 8) & 255, value & 255)
    if isinstance(value, (tuple, list)) and len(value) >= 3 and all(
        isinstance(channel, (int, float)) for channel in value[:3]
    ):
        channels = tuple(float(channel) for channel in value[:3])
        multiplier = 255 if max(channels) <= 1 else 1
        return tuple(round(max(0, min(channel * multiplier, 255))) for channel in channels)  # type: ignore[return-value]
    return None


def _regions_intersect(left: LayoutRegion, right: LayoutRegion) -> bool:
    return (
        left.x0 < right.x1
        and left.x1 > right.x0
        and left.y0 < right.y1
        and left.y1 > right.y0
    )


def _region_union(left: LayoutRegion, right: LayoutRegion) -> LayoutRegion:
    return LayoutRegion(
        min(left.x0, right.x0),
        min(left.y0, right.y0),
        max(left.x1, right.x1),
        max(left.y1, right.y1),
    )


def _coalesce_eligible_text_runs(
    runs: list[list[LayoutRegion]], protected_text_regions: list[LayoutRegion]
) -> list[LayoutRegion]:
    """Coalesce same-span glyph selectors without widening text removal.

    A merged rectangle is safe only when every protected text character it
    intersects was already intersected by one of the original character
    rectangles. This preserves the old selector union for gray, chromatic,
    invisible, hidden, and otherwise ineligible native text.
    """
    selectors: list[LayoutRegion] = []
    for run in runs:
        run_bounds = run[0]
        for region in run[1:]:
            run_bounds = _region_union(run_bounds, region)
        relevant_protected_regions = [
            protected
            for protected in protected_text_regions
            if _regions_intersect(run_bounds, protected)
        ]
        current: LayoutRegion | None = None
        current_component_intersections: set[int] = set()
        for region in run:
            region_intersections = {
                index
                for index, protected in enumerate(relevant_protected_regions)
                if _regions_intersect(region, protected)
            }
            if current is None:
                current = region
                current_component_intersections = region_intersections
                continue
            candidate = _region_union(current, region)
            candidate_component_intersections = (
                current_component_intersections | region_intersections
            )
            newly_intersects_protected_text = any(
                index not in candidate_component_intersections
                and _regions_intersect(candidate, protected)
                for index, protected in enumerate(relevant_protected_regions)
            )
            if newly_intersects_protected_text:
                selectors.append(current)
                current = region
                current_component_intersections = region_intersections
            else:
                current = candidate
                current_component_intersections = candidate_component_intersections
        if current is not None:
            selectors.append(current)
    return selectors


def _visible_native_text_regions(
    page: fitz.Page,
    drawings: tuple[dict[str, object], ...] | None = None,
) -> tuple[list[LayoutRegion], int, int]:
    eligible_near_black_runs: list[list[LayoutRegion]] = []
    protected_text_regions: list[LayoutRegion] = []
    visible_characters: set[tuple[object, ...]] = set()
    eligible_near_black_characters: set[tuple[object, ...]] = set()
    page_rect = page.rect
    page_drawings = drawings if drawings is not None else tuple(page.get_drawings())
    later_opaque_fills = [
        (drawing.get("seqno"), _region_from_bbox(drawing.get("rect"), page_rect))
        for drawing in page_drawings
        if drawing.get("fill") is not None
        and drawing.get("fill_opacity") == 1.0
        and isinstance(drawing.get("seqno"), int)
    ]

    for span in page.get_texttrace():
        if not isinstance(span, dict):
            continue
        render_type = span.get("type")
        opacity = span.get("opacity")
        source_is_visible = (
            render_type in (0, 1)
            and isinstance(opacity, (int, float))
            and opacity > 0
        )
        source_rgb = _trace_source_rgb(span.get("color"))
        source_is_near_black = (
            source_is_visible and source_rgb is not None and _near_black(source_rgb)
        )
        span_sequence = span.get("seqno")
        chars = span.get("chars")
        if not isinstance(chars, (tuple, list)):
            continue
        # Sequence eligibility depends on the span, so select candidate fills once.
        covering_fills = tuple(
            fill_region for sequence, fill_region in later_opaque_fills
            if isinstance(span_sequence, int) and sequence > span_sequence and fill_region is not None
        )
        current_run: list[LayoutRegion] = []
        for char in chars:
            if not isinstance(char, (tuple, list)) or len(char) < 4:
                if current_run:
                    eligible_near_black_runs.append(current_run)
                    current_run = []
                continue
            codepoint = char[0]
            if not isinstance(codepoint, int):
                if current_run:
                    eligible_near_black_runs.append(current_run)
                    current_run = []
                continue
            try:
                if chr(codepoint).isspace():
                    continue
            except ValueError:
                if current_run:
                    eligible_near_black_runs.append(current_run)
                    current_run = []
                continue
            region = _region_from_bbox(char[3], page_rect)
            if region is None:
                if current_run:
                    eligible_near_black_runs.append(current_run)
                    current_run = []
                continue
            hidden_by_later_fill = any(
                fill_region.x0 <= region.x0
                and fill_region.y0 <= region.y0
                and fill_region.x1 >= region.x1
                and fill_region.y1 >= region.y1
                for fill_region in covering_fills
            )
            if not source_is_visible or hidden_by_later_fill:
                protected_text_regions.append(region)
                if current_run:
                    eligible_near_black_runs.append(current_run)
                    current_run = []
                continue
            key = (
                codepoint,
                round(region.x0, 4),
                round(region.y0, 4),
                round(region.x1, 4),
                round(region.y1, 4),
            )
            visible_characters.add(key)
            if source_is_near_black:
                eligible_near_black_characters.add(key)
                current_run.append(region)
            else:
                protected_text_regions.append(region)
                if current_run:
                    eligible_near_black_runs.append(current_run)
                    current_run = []
        if current_run:
            eligible_near_black_runs.append(current_run)

    return (
        _coalesce_eligible_text_runs(
            eligible_near_black_runs, protected_text_regions
        ),
        len(visible_characters),
        len(eligible_near_black_characters),
    )


def _render_without_eligible_native_text(
    page: fitz.Page, text_regions: list[LayoutRegion]
) -> fitz.Pixmap:
    """Render the page with only eligible native text removed.

    Redaction rectangles select safe same-span runs of qualified text; they
    are not a pixel mask. MuPDF removes intersecting text operators while
    preserving images and vector graphics, then re-renders the content
    underneath each glyph. The canonical document is never modified.
    """
    source_document = page.parent
    if source_document is None or page.number is None:
        raise ColoredPrintProcessingError("native text isolation source is unavailable")

    isolated_document = fitz.open()
    try:
        isolated_document.insert_pdf(
            source_document, from_page=page.number, to_page=page.number
        )
        isolated_page = isolated_document[0]
        isolated_page.set_rotation(0)
        for region in text_regions:
            isolated_page.add_redact_annot(
                fitz.Rect(region.x0, region.y0, region.x1, region.y1),
                fill=False,
                cross_out=False,
            )
        if not isolated_page.apply_redactions(
            images=fitz.PDF_REDACT_IMAGE_NONE,
            graphics=fitz.PDF_REDACT_LINE_ART_NONE,
            text=fitz.PDF_REDACT_TEXT_REMOVE,
        ):
            raise ColoredPrintProcessingError("native text isolation was not applied")
        return isolated_page.get_pixmap(
            matrix=fitz.Matrix(RENDER_SCALE, RENDER_SCALE),
            colorspace=fitz.csRGB,
            alpha=False,
        )
    finally:
        isolated_document.close()


def _isolated_pixel_partition(
    original: fitz.Pixmap,
    isolated: fitz.Pixmap,
    text_regions: list[LayoutRegion],
    exact_white_pixel_count: int,
    visual_regions: list[LayoutRegion],
) -> tuple[int, int]:
    """Partition only ink visible in the canonical render, once per pixel.

    Suppression can expose non-white background where blending native text
    originally produced white. Those newly exposed pixels are not printed ink.
    Conversely, ink shared by both renders is visual content, even beneath text.
    Text attribution stays inside eligible selectors. MuPDF may also redraw
    existing image/path edges during redaction; retain canonical pixels there.
    White-membership changes outside text and source visual bounds fail closed.
    All masks are page-local and discarded before returning scalar evidence.
    """
    if (
        (original.width, original.height, original.x, original.y)
        != (isolated.width, isolated.height, isolated.x, isolated.y)
        or original.n != 3 or isolated.n != 3
        or original.alpha or isolated.alpha
        or original.stride != original.width * 3 or isolated.stride != isolated.width * 3
    ):
        raise ColoredPrintProcessingError("native text isolation render is inconsistent")
    # Validate and derive each mask once. The same count proves the original
    # white-pixel invariant and supplies the final partition total.
    printed = _rgb_printed_mask(original)
    visual = _rgb_printed_mask(isolated)
    printed_count = int(np.count_nonzero(printed))
    original_white = printed.size - printed_count
    if original_white != exact_white_pixel_count:
        raise ColoredPrintProcessingError("rendered v4 pricing coverage is inconsistent")

    def region_mask(regions: list[LayoutRegion]) -> NDArray[np.bool_]:
        mask = np.zeros(printed.shape, dtype=bool)
        for region in regions:
            x0 = max(0, math.floor(region.x0 * RENDER_SCALE) - original.x - 1)
            y0 = max(0, math.floor(region.y0 * RENDER_SCALE) - original.y - 1)
            x1 = min(original.width, math.ceil(region.x1 * RENDER_SCALE) - original.x + 1)
            y1 = min(original.height, math.ceil(region.y1 * RENDER_SCALE) - original.y + 1)
            mask[y0:y1, x0:x1] = True
        return mask

    text_mask = region_mask(text_regions)
    allowed = text_mask | region_mask(visual_regions)
    if np.any((printed != visual) & ~allowed):
        raise ColoredPrintProcessingError("rendered v4 pricing coverage is inconsistent")
    excluded = int(np.count_nonzero(printed & ~visual & text_mask))
    qualifying = printed_count - excluded
    if qualifying + excluded + original_white != original.width * original.height:
        raise ColoredPrintProcessingError("rendered v4 pricing coverage is inconsistent")
    return qualifying, excluded


def _source_visual_regions(page: fitz.Page) -> list[LayoutRegion]:
    """Source bounds, used only to validate redaction redraws, never coverage."""
    rotation = page.rotation
    try:
        if rotation:
            page.set_rotation(0)
        return [region for kind, bbox in page.get_bboxlog()
                if kind in {"fill-path", "stroke-path", "fill-image", "fill-shade"}
                for region in [_region_from_bbox(bbox, page.rect)] if region is not None]
    finally:
        if rotation:
            page.set_rotation(rotation)


def rendered_pricing_evidence(
    page: fitz.Page,
    *,
    pixmap: fitz.Pixmap | None = None,
    exact_white_pixel_count: int | None = None,
    reusable_evidence: PageReusableEvidence | None = None,
) -> PricingEvidence:
    """Apply v4 pricing to actual rendered pixels over the whole page.

    Source color qualifies visible native text for exclusion. Its complete
    rendered contribution is partitioned against a text-suppressed render,
    retaining only pixels printed in the original canonical render.
    """
    original_rotation = page.rotation
    try:
        if original_rotation:
            page.set_rotation(0)
        matching_drawings = (
            reusable_evidence.drawings
            if reusable_evidence is not None
            and page_reusable_evidence_matches(page, reusable_evidence)
            else None
        )
        text_regions, visible_characters, eligible_characters = (
            _visible_native_text_regions(page, matching_drawings)
        )
        pixmap = pixmap or page.get_pixmap(
            matrix=fitz.Matrix(RENDER_SCALE, RENDER_SCALE),
            colorspace=fitz.csRGB,
            alpha=False,
        )
    finally:
        if original_rotation:
            page.set_rotation(original_rotation)

    pixel_count = pixmap.width * pixmap.height
    if (
        pixmap.n != 3
        or pixel_count <= 0
        or pixmap.samples_mv.nbytes != pixel_count * 3
    ):
        raise ColoredPrintProcessingError("rendered v4 pricing coverage is incomplete")

    if exact_white_pixel_count is None:
        exact_white_pixel_count = _exact_white_pixel_count(pixmap)
    original_non_white_pixel_count = pixel_count - exact_white_pixel_count

    if text_regions:
        without_text = _render_without_eligible_native_text(page, text_regions)
        without_text_pixel_count = without_text.width * without_text.height
        if (
            without_text.n != 3
            or without_text_pixel_count != pixel_count
            or without_text.samples_mv.nbytes != without_text_pixel_count * 3
        ):
            raise ColoredPrintProcessingError(
                "native text isolation render is inconsistent"
            )
        qualifying_pixel_count, excluded_text_pixel_count = _isolated_pixel_partition(
            pixmap, without_text, text_regions, exact_white_pixel_count,
            _source_visual_regions(page),
        )
    else:
        qualifying_pixel_count = original_non_white_pixel_count
        excluded_text_pixel_count = 0

    if (
        qualifying_pixel_count < 0 or excluded_text_pixel_count < 0
        or not 0 <= exact_white_pixel_count <= pixel_count
        or qualifying_pixel_count + excluded_text_pixel_count != original_non_white_pixel_count
    ):
        raise ColoredPrintProcessingError("rendered v4 pricing coverage is inconsistent")

    return PricingEvidence(
        coverage_pct=_rounded_percentage(
            (qualifying_pixel_count / pixel_count) * 100
        ),
        qualifying_pixel_count=qualifying_pixel_count,
        exact_white_pixel_count=exact_white_pixel_count,
        excluded_native_text_pixel_count=excluded_text_pixel_count,
        visible_native_text_character_count=visible_characters,
        eligible_near_black_text_character_count=eligible_characters,
        render_width=pixmap.width,
        render_height=pixmap.height,
        qualifying_mask=b"",
    )


def _blank_color_evidence() -> ColorEvidence:
    return ColorEvidence(
        ColorDetectionState.NOT_DETECTED,
        Decimal("0.00"),
        0,
        0,
        0,
        0,
    )


def _blank_pricing_evidence() -> PricingEvidence:
    return PricingEvidence(
        coverage_pct=Decimal("0.00"),
        qualifying_pixel_count=0,
        exact_white_pixel_count=0,
        excluded_native_text_pixel_count=0,
        visible_native_text_character_count=0,
        eligible_near_black_text_character_count=0,
        render_width=0,
        render_height=0,
        qualifying_mask=b"",
    )


def _is_conclusively_empty_page(observation: PageObservation) -> bool:
    """Use the shared blank proof only when no Colored-sensitive mark exists.

    B&W deliberately treats very light raster pixels as blank, while Colored
    counts every non-white raster pixel. Restricting this shortcut to pages
    without text, raster, or vector evidence preserves the exact-white rule.
    """
    return (
        is_blank_page(observation)
        and observation.native_text_characters == 0
        and not observation.text_flow_regions
        and not observation.image_regions
        and observation.vector_region_count == 0
        and not observation.vector_regions
        and observation.black_coverage_pct == Decimal("0.00")
    )


def analyze_raw_page(
    document: fitz.Document,
    page_input: PageAnalysisInput,
    *,
    raster_qualification_cache: dict[int, bool] | None = None,
    cancellation_checkpoint: Callable[[], None] | None = None,
) -> RawPageEvidence:
    """Compute one page without relying on another page's mutable fitz state.

    The immutable observation is produced by the established document prepass.
    A separately opened page document therefore does not repeat image metadata
    access before its canonical render, avoiding MuPDF's mutable ordering seam.
    """
    expected = page_input.document
    if (
        expected.algorithm_version != ALGORITHM_VERSION
        or expected.render_scale != RENDER_SCALE
        or document.needs_pass
        or document.page_count != expected.page_count
        or page_input.page_index < 0
        or page_input.page_index >= expected.page_count
        or page_input.observation.page_number != page_input.page_index + 1
    ):
        raise ColoredPrintProcessingError("independent page context is inconsistent")
    if cancellation_checkpoint:
        cancellation_checkpoint()

    observation = page_input.observation
    if _is_conclusively_empty_page(observation):
        return RawPageEvidence(
            page_input.page_index,
            observation,
            _blank_color_evidence(),
            _blank_pricing_evidence(),
        )

    page = document.load_page(page_input.page_index)
    if page.rotation:
        color = rendered_color_evidence(
            page,
            raster_qualification_cache=raster_qualification_cache,
            reusable_evidence=page_input.reusable_evidence,
        )
        pricing = rendered_pricing_evidence(
            page, reusable_evidence=page_input.reusable_evidence
        )
    else:
        shared_pixmap = page.get_pixmap(
            matrix=fitz.Matrix(RENDER_SCALE, RENDER_SCALE),
            colorspace=fitz.csRGB,
            alpha=False,
        )
        shared_exact_white_pixel_count = _exact_white_pixel_count(shared_pixmap)
        color = rendered_color_evidence(
            page,
            pixmap=shared_pixmap,
            raster_qualification_cache=raster_qualification_cache,
            reusable_evidence=page_input.reusable_evidence,
        )
        pricing = rendered_pricing_evidence(
            page,
            pixmap=shared_pixmap,
            exact_white_pixel_count=shared_exact_white_pixel_count,
            reusable_evidence=page_input.reusable_evidence,
        )

    if cancellation_checkpoint:
        cancellation_checkpoint()
    return RawPageEvidence(page_input.page_index, observation, color, pricing)


def _canonical_raw_page_evidence(
    raw_pages: list[RawPageEvidence], page_count: int
) -> list[RawPageEvidence]:
    """Validate completeness and restore canonical ordering after page work."""
    if len(raw_pages) != page_count:
        raise ColoredPrintProcessingError("raw page evidence is incomplete")
    ordered = sorted(raw_pages, key=lambda raw: raw.page_index)
    if [raw.page_index for raw in ordered] != list(range(page_count)):
        raise ColoredPrintProcessingError("raw page evidence identity is inconsistent")
    return ordered


def classify_observations(
    observations: list[PageObservation],
    color_evidence: list[ColorEvidence],
    tiers: list[CoverageTier],
    pricing_evidence: list[PricingEvidence],
) -> list[dict[str, object]]:
    if len(observations) != len(color_evidence):
        raise ColoredPrintProcessingError("rendered color evidence is incomplete")
    if len(observations) != len(pricing_evidence):
        raise ColoredPrintProcessingError("rendered pricing evidence is incomplete")

    logo_states = _logo_states(observations)
    results: list[dict[str, object]] = []
    for observation, evidence, pricing, logo_state in zip(
        observations,
        color_evidence,
        pricing_evidence,
        logo_states,
        strict=True,
    ):
        physical_color_coverage = evidence.coverage_pct
        pricing_color_coverage = pricing.coverage_pct
        color_state = (
            ColorDetectionState.DETECTED
            if pricing.qualifying_pixel_count > 0
            else ColorDetectionState.UNCERTAIN
            if evidence.state is ColorDetectionState.UNCERTAIN
            else ColorDetectionState.NOT_DETECTED
        )
        blank = (
            pricing.qualifying_pixel_count == 0
            and pricing.excluded_native_text_pixel_count == 0
        )
        occupancy = (
            Decimal("0.00") if blank else commercial_coverage_percentage(observation)
        )
        classification = resolve_page_classification(
            is_blank=blank, color_state=color_state
        )
        tier = _coverage_tier(tiers, colored_tier_code(blank, pricing_color_coverage))

        monochrome = classification is ColoredPageClassification.MONOCHROME
        visual_only = (
            monochrome
            and any(
                region.rendered_visible_mark is not False
                for region in observation.image_regions
            )
            and observation.native_text_characters <= 20
        )
        visual_pct = (
            visual_union_percentage(observation) if monochrome else Decimal("0.00")
        )
        visual_state = (
            DetectionState.DETECTED
            if monochrome and visual_pct >= VISUAL_SURCHARGE_LOW_MINIMUM
            else DetectionState.NOT_DETECTED
        )
        safe_logo_state = (
            logo_state if monochrome else DetectionState.NOT_DETECTED
        )

        results.append(
            {
                "page_number": observation.page_number,
                "coverage_tier_id": None if tier is None else str(tier.coverage_tier_id),
                "has_graphic": bool(observation.image_regions) and not blank,
                "black_coverage_pct": float(observation.black_coverage_pct),
                "colored_coverage_pct": float(physical_color_coverage),
                "colored_pricing_coverage_pct": float(pricing_color_coverage),
                "analysis_payload": {
                    "algorithm_version": ALGORITHM_VERSION,
                    "is_blank": blank,
                    "page_classification": classification.value,
                    "color_detection_state": color_state.value,
                    "commercial_coverage_pct": float(occupancy),
                    "colored_coverage_pct": float(physical_color_coverage),
                    "colored_pricing_coverage_pct": float(pricing_color_coverage),
                    "pricing_family": (
                        "blank"
                        if blank
                        else "bw"
                        if monochrome
                        else "colored"
                    ),
                    "colored_tier_code": tier.tier_code,
                    "visual_only": visual_only,
                    "visual_content_union_pct": float(visual_pct),
                    "visual_content_state": visual_state.value,
                    "visual_surcharge_tier": (
                        "HIGH"
                        if monochrome and visual_pct >= VISUAL_SURCHARGE_HIGH_MINIMUM
                        else "LOW"
                        if monochrome and visual_pct >= VISUAL_SURCHARGE_LOW_MINIMUM
                        else None
                    ),
                    "logo_state": safe_logo_state.value,
                    "evidence": {
                        "rgb_chroma_noise_tolerance": RGB_CHROMA_NOISE_TOLERANCE,
                        "qualifying_gray_or_color_pixel_count": evidence.qualifying_pixel_count,
                        "physical_color_detection_state": evidence.state.value,
                        "pricing_qualifying_pixel_count": pricing.qualifying_pixel_count,
                        "exact_white_pixel_count": pricing.exact_white_pixel_count,
                        "excluded_native_near_black_text_pixel_count": pricing.excluded_native_text_pixel_count,
                        "visible_native_text_character_count": pricing.visible_native_text_character_count,
                        "eligible_near_black_text_character_count": pricing.eligible_near_black_text_character_count,
                        "native_text_near_black_maximum": NATIVE_TEXT_NEAR_BLACK_MAXIMUM,
                        "native_text_neutrality_maximum": NATIVE_TEXT_NEUTRALITY_MAXIMUM,
                        "source_gray_or_color_object_count": evidence.source_gray_or_color_object_count,
                        "qualifying_raster_count": evidence.qualifying_raster_count,
                        "uninspectable_raster_count": evidence.uninspectable_raster_count,
                        "native_text_characters": observation.native_text_characters,
                        "image_region_count": len(observation.image_regions),
                        "vector_region_count": observation.vector_region_count,
                        "coverage_denominator": "entire_canonical_page",
                    },
                },
            }
        )
    return results


def _with_required_monochrome_raster_features(
    document: fitz.Document,
    observations: list[PageObservation],
    color_evidence: list[ColorEvidence],
    pricing_evidence: list[PricingEvidence],
    cancellation_checkpoint: Callable[[], None] | None = None,
    reusable_evidence: list[PageReusableEvidence] | None = None,
) -> list[PageObservation]:
    """Materialize B&W-only raster facts only where they can affect output.

    Actual-color and blank pages always publish NOT_DETECTED logo/visual facts.
    A monochrome page still receives the complete established B&W raster
    analysis. Matching digest occurrences on other pages are also analyzed so
    repeated-branding support remains identical in mixed-color documents.
    """
    monochrome_indexes = {
        index
        for index, (color, pricing) in enumerate(
            zip(color_evidence, pricing_evidence, strict=True)
        )
        if pricing.qualifying_pixel_count == 0
        and pricing.excluded_native_text_pixel_count > 0
        and color.state is not ColorDetectionState.UNCERTAIN
    }
    if not monochrome_indexes:
        return observations

    candidate_digests = {
        region.digest
        for index in monochrome_indexes
        for region in observations[index].image_regions
        if region.digest
        and region.area
        / (observations[index].page_width * observations[index].page_height)
        <= 0.20
    }
    enriched = list(observations)
    for index, (page, observation) in enumerate(
        zip(document, observations, strict=True)
    ):
        if cancellation_checkpoint:
            cancellation_checkpoint()
        if index not in monochrome_indexes and not candidate_digests:
            continue
        feature_predicate: Callable[[ImageRegion], bool] | None = (
            None
            if index in monochrome_indexes
            else lambda region: region.digest in candidate_digests
        )
        enriched[index] = replace(
            observation,
            image_regions=_image_regions(
                page,
                page.rect,
                feature_predicate,
                image_info=(
                    reusable_evidence[index].image_info
                    if reusable_evidence is not None
                    and page_reusable_evidence_matches(
                        page, reusable_evidence[index]
                    )
                    else None
                ),
            ),
        )
    return enriched


class ColoredPrintProcessor:
    service_code = "colored_print"
    requires_artifact = True

    def process(
        self, context: ClaimContext, artifact: AnalysisArtifact | None = None,
        cancellation_checkpoint: Callable[[], None] | None = None,
    ) -> ProcessorResult:
        if artifact is None or context.coverage_tiers is None:
            raise ColoredPrintProcessingError("trusted Colored inputs are incomplete")
        processor_started = perf_counter()
        try:
            document = fitz.open(stream=artifact.content, filetype="pdf")
            if document.needs_pass or document.page_count != context.page_count:
                raise ColoredPrintProcessingError("validated page identity changed")
            document_context = ColoredDocumentContext(page_count=context.page_count)
            observation_started = perf_counter()
            reusable_evidence: list[PageReusableEvidence] = []
            observations = _observe(
                document,
                cancellation_checkpoint,
                raster_feature_predicate=lambda _index, _region: False,
                reusable_evidence_sink=reusable_evidence,
            )
            if len(reusable_evidence) != context.page_count:
                raise ColoredPrintProcessingError(
                    "page reusable evidence is incomplete"
                )
            observation_seconds = perf_counter() - observation_started
            raster_qualification_cache: dict[int, bool] = {}
            evidence_started = perf_counter()
            raw_pages = [
                analyze_raw_page(
                    document,
                    PageAnalysisInput(
                        document_context,
                        page_index,
                        observations[page_index],
                        reusable_evidence[page_index],
                    ),
                    raster_qualification_cache=raster_qualification_cache,
                    cancellation_checkpoint=cancellation_checkpoint,
                )
                for page_index in range(context.page_count)
            ]
            raw_pages = _canonical_raw_page_evidence(raw_pages, context.page_count)
            evidence_seconds = perf_counter() - evidence_started
            observations = [raw.observation for raw in raw_pages]
            color_evidence = [raw.color for raw in raw_pages]
            pricing_evidence = [raw.pricing for raw in raw_pages]
            raster_feature_started = perf_counter()
            observations = _with_required_monochrome_raster_features(
                document,
                observations,
                color_evidence,
                pricing_evidence,
                cancellation_checkpoint,
                reusable_evidence,
            )
            raster_feature_seconds = perf_counter() - raster_feature_started
        except (AnalysisCancelled, ColoredPrintProcessingError):
            raise
        except Exception as error:
            raise ColoredPrintProcessingError("canonical PDF analysis failed") from error
        finally:
            if "document" in locals():
                document.close()

        classification_started = perf_counter()
        pages = classify_observations(
            observations,
            color_evidence,
            context.coverage_tiers,
            pricing_evidence,
        )
        classification_seconds = perf_counter() - classification_started
        LOGGER.info(
            "colored analysis stage timings",
            extra={
                "analysis_id": str(context.analysis_id),
                "page_count": context.page_count,
                "observation_seconds": round(observation_seconds, 6),
                "evidence_seconds": round(evidence_seconds, 6),
                "raster_feature_seconds": round(raster_feature_seconds, 6),
                "classification_seconds": round(classification_seconds, 6),
                "processor_seconds": round(perf_counter() - processor_started, 6),
                "raster_qualification_cache_entries": len(
                    raster_qualification_cache
                ),
            },
        )
        classifications = [page["analysis_payload"]["page_classification"] for page in pages]  # type: ignore[index]
        return ProcessorResult(
            total_pages=context.page_count,
            summary={
                "processor": "colored_print",
                "algorithm_version": ALGORITHM_VERSION,
                "artifact_source": artifact.source,
                "page_count": context.page_count,
                "printable_page_count": sum(value != "BLANK" for value in classifications),
                "blank_page_count": classifications.count("BLANK"),
                "monochrome_page_count": classifications.count("MONOCHROME"),
                "actual_color_page_count": classifications.count("ACTUAL_COLOR"),
            },
            page_results=pages,
        )
