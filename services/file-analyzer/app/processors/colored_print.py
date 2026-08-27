from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal, ROUND_HALF_UP
from enum import StrEnum
import math

import fitz

from ..models import AnalysisArtifact, ClaimContext, CoverageTier, ProcessorResult
from .bw_print import (
    DetectionState,
    PageObservation,
    LayoutRegion,
    _logo_states,
    _observe,
    _region_from_bbox,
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


ALGORITHM_VERSION = "colored-printable-color-v2"

# PyMuPDF anti-aliasing can introduce very small RGB channel differences around
# otherwise neutral marks. Differences up to three channel values are treated
# as render noise. Anything stronger is real chroma; uncertainty is never
# allowed to enter the cheaper Monochrome branch.
RGB_CHROMA_NOISE_TOLERANCE = 3
RENDER_SCALE = 4 / 3
SOURCE_BLACK_MAXIMUM = 0
SOURCE_WHITE_MINIMUM = 255


@dataclass(frozen=True)
class ColorEvidence:
    state: ColorDetectionState
    coverage_pct: Decimal
    qualifying_pixel_count: int
    source_gray_or_color_object_count: int
    qualifying_raster_count: int
    uninspectable_raster_count: int


def _rounded_percentage(value: float | Decimal) -> Decimal:
    return Decimal(str(value)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def colored_tier_code(is_blank: bool, occupancy: Decimal) -> str:
    if is_blank:
        return "colored_blank"
    if occupancy <= Decimal("8.57"):
        return "colored_minimum"
    if occupancy <= Decimal("13.29"):
        return "colored_quarter"
    if occupancy <= Decimal("19.95"):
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


def _source_color_regions(page: fitz.Page) -> tuple[list[LayoutRegion], int]:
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
    for drawing in page.get_drawings():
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


def _pixmap_has_qualifying_source_pixels(pixmap: fitz.Pixmap) -> bool:
    channel_count = pixmap.n - int(pixmap.alpha)
    if channel_count <= 0 or not pixmap.samples:
        return False
    for offset in range(0, len(pixmap.samples), pixmap.n):
        channels = pixmap.samples[offset : offset + min(channel_count, 3)]
        if not channels:
            continue
        rgb = (channels[0], channels[0], channels[0]) if len(channels) == 1 else tuple(channels[:3])
        if not (max(rgb) <= SOURCE_BLACK_MAXIMUM or min(rgb) >= SOURCE_WHITE_MINIMUM):
            return True
    return False


def _qualifying_raster_regions(page: fitz.Page) -> tuple[list[LayoutRegion], int, int]:
    regions: list[LayoutRegion] = []
    qualifying = 0
    uninspectable = 0
    for image in page.get_image_info(hashes=True, xrefs=True):
        region = _region_from_bbox(image.get("bbox"), page.rect)
        if region is None:
            continue
        xref = image.get("xref")
        if not isinstance(xref, int) or xref <= 0:
            uninspectable += 1
            continue
        try:
            pixmap = fitz.Pixmap(page.parent, xref)
            if pixmap.n - int(pixmap.alpha) not in (1, 3):
                pixmap = fitz.Pixmap(fitz.csRGB, pixmap)
            has_qualifying = _pixmap_has_qualifying_source_pixels(pixmap)
        except Exception:
            uninspectable += 1
            continue
        if has_qualifying:
            regions.append(region)
            qualifying += 1
    return regions, qualifying, uninspectable


def _region_mask(
    regions: list[LayoutRegion],
    width: int,
    height: int,
    page_width: float,
    page_height: float,
) -> bytearray:
    mask = bytearray(width * height)
    scale_x = width / max(page_width, 1)
    scale_y = height / max(page_height, 1)
    for region in regions:
        left = max(0, min(math.floor(region.x0 * scale_x), width))
        right = max(0, min(math.ceil(region.x1 * scale_x), width))
        top = max(0, min(math.floor(region.y0 * scale_y), height))
        bottom = max(0, min(math.ceil(region.y1 * scale_y), height))
        if right <= left or bottom <= top:
            continue
        covered = b"\x01" * (right - left)
        for y in range(top, bottom):
            start = y * width + left
            mask[start : start + len(covered)] = covered
    return mask


def rendered_color_evidence(page: fitz.Page) -> ColorEvidence:
    """Return source-aware gray/chromatic area over the complete page render.

    Source colors identify genuine gray/color text and vectors, while embedded
    source pixels identify genuine grayscale/color raster content. This keeps
    renderer-created gray edges around source-black objects out of Color
    Coverage without discarding intentional gray.
    """
    pixmap = page.get_pixmap(
        matrix=fitz.Matrix(RENDER_SCALE, RENDER_SCALE),
        colorspace=fitz.csRGB,
        alpha=False,
    )
    if pixmap.n != 3 or not pixmap.samples:
        return ColorEvidence(ColorDetectionState.UNCERTAIN, Decimal("0.00"), 0, 0, 0, 0)

    detected_pixels = 0
    pixel_count = pixmap.width * pixmap.height
    if len(pixmap.samples) != pixel_count * 3:
        return ColorEvidence(ColorDetectionState.UNCERTAIN, Decimal("0.00"), 0, 0, 0, 0)

    source_regions, source_object_count = _source_color_regions(page)
    raster_regions, qualifying_raster_count, uninspectable_raster_count = _qualifying_raster_regions(page)
    qualifying_regions = [*source_regions, *raster_regions]
    qualifying_mask = _region_mask(
        qualifying_regions,
        pixmap.width,
        pixmap.height,
        float(page.rect.width),
        float(page.rect.height),
    )
    samples = pixmap.samples
    for pixel_index, offset in enumerate(range(0, len(samples), 3)):
        red, green, blue = samples[offset : offset + 3]
        chroma = max(red, green, blue) - min(red, green, blue)
        is_black = max(red, green, blue) <= SOURCE_BLACK_MAXIMUM
        is_white = min(red, green, blue) >= SOURCE_WHITE_MINIMUM
        if not is_black and not is_white and (
            chroma > RGB_CHROMA_NOISE_TOLERANCE
            or qualifying_mask[pixel_index]
        ):
            detected_pixels += 1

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
    )


def classify_observations(
    observations: list[PageObservation],
    color_evidence: list[ColorEvidence],
    tiers: list[CoverageTier],
) -> list[dict[str, object]]:
    if len(observations) != len(color_evidence):
        raise ColoredPrintProcessingError("rendered color evidence is incomplete")

    logo_states = _logo_states(observations)
    results: list[dict[str, object]] = []
    for observation, evidence, logo_state in zip(
        observations, color_evidence, logo_states, strict=True
    ):
        color_state = evidence.state
        color_coverage = evidence.coverage_pct
        blank = is_blank_page(observation)
        occupancy = (
            Decimal("0.00") if blank else commercial_coverage_percentage(observation)
        )
        classification = resolve_page_classification(
            is_blank=blank, color_state=color_state
        )
        tier = _coverage_tier(tiers, colored_tier_code(blank, color_coverage))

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
                "coverage_tier_id": str(tier.coverage_tier_id),
                "has_graphic": bool(observation.image_regions) and not blank,
                "black_coverage_pct": float(observation.black_coverage_pct),
                "colored_coverage_pct": float(color_coverage),
                "analysis_payload": {
                    "algorithm_version": ALGORITHM_VERSION,
                    "is_blank": blank,
                    "page_classification": classification.value,
                    "color_detection_state": color_state.value,
                    "commercial_coverage_pct": float(occupancy),
                    "colored_coverage_pct": float(color_coverage),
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


class ColoredPrintProcessor:
    service_code = "colored_print"
    requires_artifact = True

    def process(
        self, context: ClaimContext, artifact: AnalysisArtifact | None = None
    ) -> ProcessorResult:
        if artifact is None or context.coverage_tiers is None:
            raise ColoredPrintProcessingError("trusted Colored inputs are incomplete")
        try:
            document = fitz.open(stream=artifact.content, filetype="pdf")
            if document.needs_pass or document.page_count != context.page_count:
                raise ColoredPrintProcessingError("validated page identity changed")
            observations = _observe(document)
            color_evidence = [rendered_color_evidence(page) for page in document]
        except ColoredPrintProcessingError:
            raise
        except Exception as error:
            raise ColoredPrintProcessingError("canonical PDF analysis failed") from error
        finally:
            if "document" in locals():
                document.close()

        pages = classify_observations(observations, color_evidence, context.coverage_tiers)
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
