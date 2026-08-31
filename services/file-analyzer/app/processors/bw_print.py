from __future__ import annotations

from collections import Counter
from collections.abc import Callable
from dataclasses import dataclass
from decimal import Decimal, ROUND_HALF_UP
from enum import StrEnum
import math
from typing import Iterable

import fitz
import numpy as np

from ..models import AnalysisArtifact, AnalysisCancelled, ClaimContext, CoverageTier, ProcessorResult


class BwPrintProcessingError(RuntimeError):
    """The private validated artifact could not produce trustworthy page facts."""


class DetectionState(StrEnum):
    DETECTED = "DETECTED"
    NOT_DETECTED = "NOT_DETECTED"
    UNCERTAIN = "UNCERTAIN"


@dataclass(frozen=True)
class LayoutRegion:
    x0: float
    y0: float
    x1: float
    y1: float

    @property
    def area(self) -> float:
        return max(self.x1 - self.x0, 0) * max(self.y1 - self.y0, 0)


@dataclass(frozen=True)
class ImageRegion(LayoutRegion):
    digest: str | None
    pixel_width: int | None = None
    pixel_height: int | None = None
    qr_like: bool | None = None
    raster_entropy: float | None = None
    transition_density: float | None = None
    rendered_visible_mark: bool | None = None


@dataclass(frozen=True)
class PageObservation:
    page_number: int
    page_width: float
    page_height: float
    black_coverage_pct: Decimal
    native_text_characters: int
    image_regions: tuple[ImageRegion, ...]
    printable_area: LayoutRegion | None = None
    vector_region_count: int = 0
    text_flow_regions: tuple[LayoutRegion, ...] = ()
    vector_regions: tuple[LayoutRegion, ...] = ()
    visible_vector_mark_count: int = 0
    native_text_regions: tuple[LayoutRegion, ...] = ()
    text_span_count: int = 0
    bold_text_span_count: int = 0


@dataclass(frozen=True)
class PageReusableEvidence:
    """Page-local structures safe to reuse only while page state still matches."""

    document_identity: int
    page_number: int
    page_xref: int
    rotation: int
    image_info: tuple[dict[str, object], ...]
    drawings: tuple[dict[str, object], ...]


def page_reusable_evidence_matches(
    page: fitz.Page, evidence: PageReusableEvidence
) -> bool:
    parent = page.parent
    return (
        parent is not None
        and id(parent) == evidence.document_identity
        and page.number == evidence.page_number
        and page.xref == evidence.page_xref
        and page.rotation == evidence.rotation
    )


ALGORITHM_VERSION = "bw-printable-visual-v8"

# Retained for the frozen Colored V5 monochrome compatibility path. B&W v8
# uses the separated surcharge thresholds below.
VISUAL_SURCHARGE_LOW_MINIMUM = Decimal("30.00")
VISUAL_SURCHARGE_HIGH_MINIMUM = Decimal("50.00")

BW_VISUAL_SURCHARGE_QUARTER_MINIMUM = Decimal("8.58")
BW_VISUAL_SURCHARGE_MEDIUM_MINIMUM = Decimal("13.30")
BW_VISUAL_SURCHARGE_WHOLE_MINIMUM = Decimal("19.96")

# An unfilled vector path covering almost the complete page is commonly a page
# border or PDF-generation artifact, not commercial content occupancy.
_VECTOR_OUTLINE_MAX_PAGE_FRACTION = 0.90

# PDF line width zero is a visible device-space hairline. Preserve a small
# page-space footprint so a rendering stroke is not discarded as zero-area
# geometry before the established layout union runs.
_MINIMUM_VISIBLE_VECTOR_STROKE_WIDTH = 0.25

# A standalone branding mark must be anchored to a real document corner, not
# merely somewhere in the upper or lower part of the page.  These bands retain
# conventional header/footer seals while excluding ordinary content images.
_LOGO_HORIZONTAL_EDGE_FRACTION = 0.15
_LOGO_VERTICAL_EDGE_FRACTION = 0.15

# Raster complexity is supporting structural evidence.  Simple UI glyphs and
# document icons commonly satisfy the size/aspect tests but have materially
# less tonal and edge structure than the trusted institutional-seal case.
_LOGO_MINIMUM_ENTROPY = 4.50
_LOGO_MINIMUM_TRANSITION_DENSITY = Decimal("0.060")

# Containment inside a large image is negative screenshot context, not an
# absolute exclusion.  Only a substantially stronger, seal-like raster may be
# independently confirmed while contained.
_CONTAINED_LOGO_MINIMUM_ENTROPY = 5.25
_CONTAINED_LOGO_MINIMUM_TRANSITION_DENSITY = Decimal("0.080")

# Repeated document branding may be centered in a header or footer rather than
# horizontally corner-anchored.  Normalized geometry must remain within two
# percent of the page dimensions on distinct pages before repetition can
# support that separate path.
_REPEATED_BRANDING_GEOMETRY_TOLERANCE = 0.02


def _rounded_percentage(value: float | Decimal) -> Decimal:
    return Decimal(str(value)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def _page_area(observation: PageObservation) -> float:
    if (
        not math.isfinite(observation.page_width)
        or not math.isfinite(observation.page_height)
        or observation.page_width <= 0
        or observation.page_height <= 0
    ):
        raise BwPrintProcessingError("page geometry is invalid")
    return observation.page_width * observation.page_height


def _bounded_regions(
    regions: Iterable[LayoutRegion], page_width: float, page_height: float
) -> list[LayoutRegion]:
    bounded: list[LayoutRegion] = []
    for region in regions:
        coordinates = (region.x0, region.y0, region.x1, region.y1)
        if not all(math.isfinite(coordinate) for coordinate in coordinates):
            continue
        x0 = max(region.x0, 0.0)
        y0 = max(region.y0, 0.0)
        x1 = min(region.x1, page_width)
        y1 = min(region.y1, page_height)
        if x1 <= x0 or y1 <= y0:
            continue
        bounded.append(LayoutRegion(x0, y0, x1, y1))
    return bounded


def _regions_within_area(
    regions: Iterable[LayoutRegion], area: LayoutRegion
) -> list[LayoutRegion]:
    bounded: list[LayoutRegion] = []
    for region in regions:
        coordinates = (region.x0, region.y0, region.x1, region.y1)
        if not all(math.isfinite(coordinate) for coordinate in coordinates):
            continue
        x0 = max(region.x0, area.x0)
        y0 = max(region.y0, area.y0)
        x1 = min(region.x1, area.x1)
        y1 = min(region.y1, area.y1)
        if x1 > x0 and y1 > y0:
            bounded.append(LayoutRegion(x0, y0, x1, y1))
    return bounded


def _union_area(regions: Iterable[LayoutRegion]) -> float:
    rectangles = [region for region in regions if region.area > 0]
    if not rectangles:
        return 0.0
    x_values = sorted({coordinate for region in rectangles for coordinate in (region.x0, region.x1)})
    area = 0.0
    for left, right in zip(x_values, x_values[1:], strict=False):
        if right <= left:
            continue
        intervals = sorted(
            (region.y0, region.y1)
            for region in rectangles
            if region.x0 < right and region.x1 > left
        )
        covered = 0.0
        current_start: float | None = None
        current_end: float | None = None
        for start, end in intervals:
            if current_start is None:
                current_start, current_end = start, end
            elif current_end is not None and start <= current_end:
                current_end = max(current_end, end)
            else:
                covered += max((current_end or 0) - current_start, 0)
                current_start, current_end = start, end
        if current_start is not None and current_end is not None:
            covered += max(current_end - current_start, 0)
        area += (right - left) * covered
    return area


def printable_content_area(observation: PageObservation) -> LayoutRegion:
    """Return the trusted denominator for visual occupancy.

    Explicit PDF ArtBox/TrimBox geometry is retained by ``_observe``. When the
    source supplies no smaller content box, the semantic content band spans
    the printable page width and the vertical extent of actual document
    content. This excludes outer blank page area without inventing printer-
    specific margins or changing commercial-coverage semantics.
    """
    _page_area(observation)
    if observation.printable_area is not None:
        bounded = _regions_within_area(
            (observation.printable_area,),
            LayoutRegion(0.0, 0.0, observation.page_width, observation.page_height),
        )
        if bounded and bounded[0].area > 0:
            return bounded[0]

    content = _bounded_regions(
        (
            *observation.text_flow_regions,
            *observation.image_regions,
            *observation.vector_regions,
        ),
        observation.page_width,
        observation.page_height,
    )
    if not content:
        return LayoutRegion(0.0, 0.0, observation.page_width, observation.page_height)
    return LayoutRegion(
        0.0,
        min(region.y0 for region in content),
        observation.page_width,
        max(region.y1 for region in content),
    )


def visual_union_percentage(observation: PageObservation) -> Decimal:
    printable_area = printable_content_area(observation)
    regions = _regions_within_area(observation.image_regions, printable_area)
    return _rounded_percentage(
        min((_union_area(regions) / printable_area.area) * 100, 100)
    )


def _pricing_visual_regions(observation: PageObservation) -> tuple[LayoutRegion, ...]:
    """Return existing trusted non-text regions eligible for B&W pricing."""
    return (
        *(
            region
            for region in observation.image_regions
            if region.rendered_visible_mark is not False
        ),
        *observation.vector_regions,
    )


def _percentage_within_area(
    regions: Iterable[LayoutRegion], area: LayoutRegion
) -> Decimal:
    bounded = _regions_within_area(regions, area)
    return _rounded_percentage(min((_union_area(bounded) / area.area) * 100, 100))


def text_base_coverage_percentage(observation: PageObservation) -> Decimal:
    """Apply the established layout-union method to trusted text only."""
    page_area = _page_area(observation)
    regions = _bounded_regions(
        observation.text_flow_regions,
        observation.page_width,
        observation.page_height,
    )
    return _rounded_percentage(min((_union_area(regions) / page_area) * 100, 100))


def visual_base_coverage_percentage(observation: PageObservation) -> Decimal:
    """Price visual-only pages from their trusted visual occupancy union."""
    return _percentage_within_area(
        _pricing_visual_regions(observation), printable_content_area(observation)
    )


def ordinary_visual_coverage_percentage(
    observation: PageObservation, logo_regions: Iterable[ImageRegion]
) -> Decimal:
    """Subtract confirmed logo geometry before rounding surcharge coverage."""
    printable_area = printable_content_area(observation)
    visual_regions = _regions_within_area(
        _pricing_visual_regions(observation), printable_area
    )
    confirmed_logo_regions = _regions_within_area(logo_regions, printable_area)
    ordinary_area = max(
        _union_area(visual_regions) - _union_area(confirmed_logo_regions), 0.0
    )
    return _rounded_percentage(min((ordinary_area / printable_area.area) * 100, 100))


def logo_coverage_percentage(
    observation: PageObservation, logo_regions: Iterable[ImageRegion]
) -> Decimal:
    return _percentage_within_area(
        logo_regions, printable_content_area(observation)
    )


def commercial_coverage_percentage(observation: PageObservation) -> Decimal:
    """Retain the v7 combined-layout metric for frozen Colored V5 reuse."""
    page_area = _page_area(observation)
    regions = _bounded_regions(
        (
            *observation.text_flow_regions,
            *observation.image_regions,
            *observation.vector_regions,
        ),
        observation.page_width,
        observation.page_height,
    )
    return _rounded_percentage(min((_union_area(regions) / page_area) * 100, 100))


def is_blank_page(observation: PageObservation) -> bool:
    """Return the conservative trusted printable-content state.

    Structural text and vector evidence protects tiny real marks even when the
    rendered percentage rounds to zero. Raster containers count only when the
    clipped rendered pixels contain a visible mark; unknown raster evidence is
    deliberately treated as nonblank. Rendered toner is the final fail-safe.
    """
    has_text = (
        observation.native_text_characters > 0
        or bool(observation.text_flow_regions)
    )
    has_visible_raster = any(
        region.rendered_visible_mark is not False
        for region in observation.image_regions
    )
    has_visible_vector = (
        observation.visible_vector_mark_count > 0
        or bool(observation.vector_regions)
        or (
            observation.vector_region_count > 0
            and observation.black_coverage_pct > Decimal("0.00")
        )
    )
    raster_is_explicitly_blank = bool(observation.image_regions) and all(
        region.rendered_visible_mark is False
        for region in observation.image_regions
    )
    has_rendered_mark = (
        observation.black_coverage_pct > Decimal("0.00")
        and not raster_is_explicitly_blank
    )
    return not (
        has_text
        or has_visible_raster
        or has_visible_vector
        or has_rendered_mark
    )


def classify_base_tier(
    coverage: Decimal,
    tiers: list[CoverageTier],
    *,
    visual_only: bool,
    is_blank: bool = False,
) -> CoverageTier:
    # ``visual_only`` remains in the compatibility signature, but B&W v8
    # prices visual-only occupancy through the ordinary base percentage tiers.
    tier_code = "bw_blank" if is_blank else None
    if tier_code:
        match = next((tier for tier in tiers if tier.tier_code == tier_code), None)
    else:
        match = next(
            (
                tier
                for tier in tiers
                if tier.trigger_type == "percentage_range"
                and tier.minimum_coverage_pct is not None
                and tier.maximum_coverage_pct is not None
                and Decimal(str(tier.minimum_coverage_pct)) <= coverage
                <= Decimal(str(tier.maximum_coverage_pct))
            ),
            None,
        )
    if match is None:
        raise BwPrintProcessingError("active B&W coverage tiers are incomplete")
    return match


def _is_materially_contained(
    candidate: ImageRegion, observation: PageObservation
) -> bool:
    for container in observation.image_regions:
        if container is candidate or container.area <= candidate.area * 4:
            continue
        overlap = _union_area(
            _regions_within_area(
                (candidate,),
                LayoutRegion(container.x0, container.y0, container.x1, container.y1),
            )
        )
        if overlap >= candidate.area * 0.95:
            return True
    return False


def _has_adjacent_header_text(
    candidate: ImageRegion, observation: PageObservation
) -> bool:
    candidate_height = max(candidate.y1 - candidate.y0, 0.001)
    maximum_gap = observation.page_width * 0.05
    for text_region in observation.native_text_regions:
        vertical_overlap = min(candidate.y1, text_region.y1) - max(
            candidate.y0, text_region.y0
        )
        if vertical_overlap < min(candidate_height, text_region.y1 - text_region.y0) * 0.30:
            continue
        gap_to_right = text_region.x0 - candidate.x1
        gap_to_left = candidate.x0 - text_region.x1
        if 0 <= gap_to_right <= maximum_gap or 0 <= gap_to_left <= maximum_gap:
            return True
    return False


def _has_strong_seal_profile(region: ImageRegion, *, repeated: bool) -> bool:
    aspect_ratio = (region.x1 - region.x0) / max(region.y1 - region.y0, 0.001)
    return (
        0.75 <= aspect_ratio <= 1.35
        and (region.raster_entropy or 0)
        >= (
            _CONTAINED_LOGO_MINIMUM_ENTROPY
            if repeated
            else _CONTAINED_LOGO_MINIMUM_ENTROPY + 0.25
        )
        and Decimal(str(region.transition_density or 0))
        >= _CONTAINED_LOGO_MINIMUM_TRANSITION_DENSITY
    )


def _normalized_image_geometry(
    region: ImageRegion, observation: PageObservation
) -> tuple[float, float, float, float]:
    return (
        region.x0 / observation.page_width,
        region.y0 / observation.page_height,
        (region.x1 - region.x0) / observation.page_width,
        (region.y1 - region.y0) / observation.page_height,
    )


def _is_repeated_header_branding_candidate(
    region: ImageRegion, observation: PageObservation
) -> bool:
    page_area = _page_area(observation)
    area_fraction = region.area / page_area
    in_header_or_footer = (
        region.y0 <= observation.page_height * _LOGO_VERTICAL_EDGE_FRACTION
        or region.y1
        >= observation.page_height * (1 - _LOGO_VERTICAL_EDGE_FRACTION)
    )
    return (
        Decimal("0.0025") <= Decimal(str(area_fraction)) <= Decimal("0.20")
        and in_header_or_footer
        and region.qr_like is False
        and (region.pixel_width or 0) >= 24
        and (region.pixel_height or 0) >= 24
        and region.raster_entropy is not None
        and region.raster_entropy <= 6.75
        and region.transition_density is not None
        and Decimal(str(region.transition_density)) <= Decimal("0.65")
        and _has_strong_seal_profile(region, repeated=True)
        and not _is_materially_contained(region, observation)
    )


def _stable_repeated_header_branding_ids(
    observations: list[PageObservation],
) -> set[int]:
    occurrences: dict[str, list[tuple[PageObservation, ImageRegion]]] = {}
    for observation in observations:
        for region in observation.image_regions:
            if region.digest and _is_repeated_header_branding_candidate(
                region, observation
            ):
                occurrences.setdefault(region.digest, []).append(
                    (observation, region)
                )

    stable_ids: set[int] = set()
    for digest_occurrences in occurrences.values():
        for observation, region in digest_occurrences:
            geometry = _normalized_image_geometry(region, observation)
            for other_observation, other_region in digest_occurrences:
                if other_observation.page_number == observation.page_number:
                    continue
                other_geometry = _normalized_image_geometry(
                    other_region, other_observation
                )
                if all(
                    abs(value - other_value)
                    <= _REPEATED_BRANDING_GEOMETRY_TOLERANCE
                    for value, other_value in zip(
                        geometry, other_geometry, strict=True
                    )
                ):
                    stable_ids.add(id(region))
                    stable_ids.add(id(other_region))
    return stable_ids


def _is_structural_logo(
    region: ImageRegion,
    observation: PageObservation,
    *,
    repeated: bool,
) -> bool:
    page_area = _page_area(observation)
    area_fraction = region.area / page_area
    aspect_ratio = (region.x1 - region.x0) / max(region.y1 - region.y0, 0.001)
    horizontally_anchored = (
        region.x0 <= observation.page_width * _LOGO_HORIZONTAL_EDGE_FRACTION
        or region.x1
        >= observation.page_width * (1 - _LOGO_HORIZONTAL_EDGE_FRACTION)
    )
    vertically_anchored = (
        region.y0 <= observation.page_height * _LOGO_VERTICAL_EDGE_FRACTION
        or region.y1
        >= observation.page_height * (1 - _LOGO_VERTICAL_EDGE_FRACTION)
    )
    has_baseline_raster_evidence = (
        region.qr_like is False
        and (region.pixel_width or 0) >= 24
        and (region.pixel_height or 0) >= 24
        and region.raster_entropy is not None
        and region.raster_entropy >= _LOGO_MINIMUM_ENTROPY
        and region.raster_entropy <= 6.75
        and region.transition_density is not None
        and _LOGO_MINIMUM_TRANSITION_DENSITY
        <= Decimal(str(region.transition_density))
        <= Decimal("0.65")
    )
    has_independent_branding_structure = (
        Decimal("0.0025") <= Decimal(str(area_fraction)) <= Decimal("0.20")
        and 0.50 <= aspect_ratio <= 2.00
        and horizontally_anchored
        and vertically_anchored
        and has_baseline_raster_evidence
    )
    if not has_independent_branding_structure:
        return False

    if not _is_materially_contained(region, observation):
        # A one-off mark also needs independent document-header context.
        # Repetition can support that context, but cannot replace the edge,
        # geometry, QR, and raster-structure evidence already required above.
        return (
            repeated
            or _has_adjacent_header_text(region, observation)
            or _has_strong_seal_profile(region, repeated=False)
        )

    # Repetition remains only supporting evidence and cannot override
    # screenshot context.  A contained candidate needs an independently
    # strong seal profile so visible real branding inside a screenshot is not
    # universally suppressed.
    return _has_strong_seal_profile(region, repeated=repeated)


@dataclass(frozen=True)
class LogoEvidence:
    state: DetectionState
    regions: tuple[ImageRegion, ...]


def _logo_evidence(observations: list[PageObservation]) -> list[LogoEvidence]:
    repeated_header_branding_ids = _stable_repeated_header_branding_ids(
        observations
    )
    evidence: list[LogoEvidence] = []
    for observation in observations:
        page_area = _page_area(observation)
        candidates = [
            region
            for region in observation.image_regions
            if region.digest and region.qr_like is not True and region.area / page_area <= 0.20
        ]
        confirmed_regions = tuple(
            region
            for region in candidates
            if (
                id(region) in repeated_header_branding_ids
                or _is_structural_logo(
                    region,
                    observation,
                    repeated=id(region) in repeated_header_branding_ids,
                )
            )
        )
        if confirmed_regions:
            evidence.append(
                LogoEvidence(DetectionState.DETECTED, confirmed_regions)
            )
        elif observation.image_regions and all(
            region.qr_like is True for region in observation.image_regions
        ):
            evidence.append(LogoEvidence(DetectionState.NOT_DETECTED, ()))
        elif observation.image_regions or observation.vector_region_count > 0:
            evidence.append(LogoEvidence(DetectionState.UNCERTAIN, ()))
        else:
            evidence.append(LogoEvidence(DetectionState.NOT_DETECTED, ()))
    return evidence


def _logo_states(observations: list[PageObservation]) -> list[DetectionState]:
    """Compatibility projection used by the frozen Colored V5 analyzer."""
    return [item.state for item in _logo_evidence(observations)]


def bw_visual_surcharge_tier(coverage: Decimal) -> str | None:
    if coverage >= BW_VISUAL_SURCHARGE_WHOLE_MINIMUM:
        return "WHOLE_VISUAL"
    if coverage >= BW_VISUAL_SURCHARGE_MEDIUM_MINIMUM:
        return "MEDIUM_VISUAL"
    if coverage >= BW_VISUAL_SURCHARGE_QUARTER_MINIMUM:
        return "QUARTER_VISUAL"
    return None


def classify_observations(
    observations: list[PageObservation], tiers: list[CoverageTier]
) -> list[dict[str, object]]:
    logo_evidence = _logo_evidence(observations)
    results: list[dict[str, object]] = []
    for observation, page_logo_evidence in zip(
        observations, logo_evidence, strict=True
    ):
        page_area = _page_area(observation)
        printable_area = printable_content_area(observation)
        is_blank = is_blank_page(observation)
        pricing_visual_regions = _pricing_visual_regions(observation)
        dominant_raster = any(
            region.area / page_area >= 0.85
            for region in observation.image_regions
            if region.rendered_visible_mark is not False
        )
        visual_only = (
            not is_blank
            and bool(pricing_visual_regions)
            and observation.native_text_characters <= 20
        )
        scan_state = (
            DetectionState.DETECTED
            if dominant_raster and observation.native_text_characters <= 20
            else DetectionState.NOT_DETECTED
        )
        image_state = (
            DetectionState.DETECTED
            if observation.image_regions
            else DetectionState.NOT_DETECTED
        )
        safe_logo_state = (
            DetectionState.NOT_DETECTED if is_blank else page_logo_evidence.state
        )
        logo_pct = (
            Decimal("0.00")
            if is_blank
            else logo_coverage_percentage(observation, page_logo_evidence.regions)
        )
        visual_pct = (
            Decimal("0.00")
            if is_blank
            else ordinary_visual_coverage_percentage(
                observation, page_logo_evidence.regions
            )
        )
        visual_surcharge_tier = (
            None if visual_only else bw_visual_surcharge_tier(visual_pct)
        )
        visual_state = (
            DetectionState.DETECTED
            if visual_surcharge_tier is not None
            else DetectionState.NOT_DETECTED
        )
        commercial_coverage = (
            Decimal("0.00")
            if is_blank
            else visual_base_coverage_percentage(observation)
            if visual_only
            else text_base_coverage_percentage(observation)
        )
        tier = classify_base_tier(
            commercial_coverage,
            tiers,
            visual_only=visual_only,
            is_blank=is_blank,
        )
        results.append(
            {
                "page_number": observation.page_number,
                "coverage_tier_id": str(tier.coverage_tier_id),
                "has_graphic": bool(observation.image_regions) and not is_blank,
                "black_coverage_pct": float(observation.black_coverage_pct),
                "colored_coverage_pct": 0.0,
                "analysis_payload": {
                    "algorithm_version": ALGORITHM_VERSION,
                    "is_blank": is_blank,
                    "commercial_coverage_pct": float(commercial_coverage),
                    "visual_content_union_pct": float(visual_pct),
                    "logo_coverage_pct": float(logo_pct),
                    "visual_content_state": visual_state.value,
                    "visual_surcharge_tier": visual_surcharge_tier,
                    "visual_only": visual_only,
                    "scan_state": scan_state.value,
                    "image_state": image_state.value,
                    "logo_state": safe_logo_state.value,
                    "evidence": {
                        "native_text_characters": observation.native_text_characters,
                        "text_span_count": observation.text_span_count,
                        "bold_text_span_count": observation.bold_text_span_count,
                        "bold_text_detected": observation.bold_text_span_count > 0,
                        "image_region_count": len(observation.image_regions),
                        "vector_region_count": observation.vector_region_count,
                        "visible_vector_mark_count": observation.visible_vector_mark_count,
                        "dominant_raster": dominant_raster,
                        "printable_area": {
                            "x0": printable_area.x0,
                            "y0": printable_area.y0,
                            "x1": printable_area.x1,
                            "y1": printable_area.y1,
                        },
                    },
                },
            }
        )
    return results


def _grayscale_darkness(samples: memoryview) -> int:
    sample_values = np.frombuffer(samples, dtype=np.uint8)
    # uint64 is exact for any sample buffer possible within the bounded worker memory.
    sample_total = int(np.sum(sample_values, dtype=np.uint64))
    return 255 * sample_values.size - sample_total


def _black_coverage(page: fitz.Page) -> Decimal:
    pixmap = page.get_pixmap(matrix=fitz.Matrix(4 / 3, 4 / 3), colorspace=fitz.csGRAY, alpha=False)
    samples = pixmap.samples_mv
    if not samples:
        raise BwPrintProcessingError("page rendering returned no pixels")
    darkness = _grayscale_darkness(samples)
    return _rounded_percentage((darkness / (255 * samples.nbytes)) * 100)


def _region_from_bbox(
    bbox: object, page_rect: fitz.Rect
) -> LayoutRegion | None:
    if isinstance(bbox, fitz.Rect):
        values = (bbox.x0, bbox.y0, bbox.x1, bbox.y1)
    elif isinstance(bbox, (tuple, list)) and len(bbox) == 4:
        values = bbox
    else:
        return None
    try:
        x0, y0, x1, y1 = (float(value) for value in values)
    except (TypeError, ValueError):
        return None
    if not all(math.isfinite(value) for value in (x0, y0, x1, y1)):
        return None
    x0 = max(x0, float(page_rect.x0))
    y0 = max(y0, float(page_rect.y0))
    x1 = min(x1, float(page_rect.x1))
    y1 = min(y1, float(page_rect.y1))
    if x1 <= x0 or y1 <= y0:
        return None
    return LayoutRegion(
        x0 - float(page_rect.x0),
        y0 - float(page_rect.y0),
        x1 - float(page_rect.x0),
        y1 - float(page_rect.y0),
    )


def _span_is_bold(span: dict[str, object]) -> bool:
    """Use the PDF engine's font flag, never a font-family substring alone."""
    flags = span.get("flags")
    return isinstance(flags, int) and bool(flags & fitz.TEXT_FONT_BOLD)


def _text_flow_regions(
    page: fitz.Page, page_rect: fitz.Rect
) -> tuple[tuple[LayoutRegion, ...], int, tuple[LayoutRegion, ...], int, int]:
    text = page.get_text("dict")
    lines: list[LayoutRegion] = []
    native_text_characters = 0
    text_span_count = 0
    bold_text_span_count = 0
    for block in text.get("blocks", []):
        if not isinstance(block, dict) or block.get("type") != 0:
            continue
        for line in block.get("lines", []):
            if not isinstance(line, dict):
                continue
            meaningful_spans = [
                span
                for span in line.get("spans", [])
                if isinstance(span, dict)
                and isinstance(span.get("text"), str)
                and span["text"].strip()
            ]
            characters = sum(len(span["text"].strip()) for span in meaningful_spans)
            region = _region_from_bbox(line.get("bbox"), page_rect)
            if characters == 0 or region is None:
                continue
            native_text_characters += characters
            text_span_count += len(meaningful_spans)
            bold_text_span_count += sum(_span_is_bold(span) for span in meaningful_spans)
            lines.append(region)

    if not lines:
        return (), native_text_characters, (), bold_text_span_count, text_span_count

    # Exact rendered line boxes preserve semantic text occupancy without
    # promoting paragraph whitespace, trailing line whitespace, or disconnected
    # layout gaps into content. Font metrics therefore let heavier typography
    # affect commercial occupancy naturally, while raster darkness remains the
    # independent physical toner fact.
    return (
        tuple(lines),
        native_text_characters,
        tuple(lines),
        bold_text_span_count,
        text_span_count,
    )


def _vector_regions(
    drawings: list[dict[str, object]], page_rect: fitz.Rect
) -> tuple[LayoutRegion, ...]:
    page_area = float(page_rect.width * page_rect.height)
    regions: list[LayoutRegion] = []
    for drawing in drawings:
        if not _drawing_has_visible_mark(drawing):
            continue

        bbox = drawing.get("rect")
        if isinstance(bbox, fitz.Rect):
            values = (bbox.x0, bbox.y0, bbox.x1, bbox.y1)
        elif isinstance(bbox, (tuple, list)) and len(bbox) == 4:
            values = bbox
        else:
            continue
        try:
            x0, y0, x1, y1 = (float(value) for value in values)
        except (TypeError, ValueError):
            continue
        if not all(math.isfinite(value) for value in (x0, y0, x1, y1)):
            continue

        stroke = drawing.get("color")
        stroke_opacity = drawing.get("stroke_opacity", 1.0)
        has_visible_stroke = (
            isinstance(stroke, (tuple, list))
            and isinstance(stroke_opacity, (int, float))
            and float(stroke_opacity) > 0
            and any(
                isinstance(channel, (int, float)) and float(channel) < 0.97
                for channel in stroke
            )
        )
        if has_visible_stroke:
            raw_width = drawing.get("width", 1.0)
            stroke_width = (
                float(raw_width)
                if isinstance(raw_width, (int, float))
                and math.isfinite(float(raw_width))
                and float(raw_width) > 0
                else _MINIMUM_VISIBLE_VECTOR_STROKE_WIDTH
            )
            half_stroke = stroke_width / 2
            if x1 <= x0:
                x0 -= half_stroke
                x1 += half_stroke
            if y1 <= y0:
                y0 -= half_stroke
                y1 += half_stroke

        region = _region_from_bbox((x0, y0, x1, y1), page_rect)
        if region is None:
            continue
        fill = drawing.get("fill")
        fill_opacity = drawing.get("fill_opacity", 1.0)
        is_filled = (
            isinstance(fill, (tuple, list))
            and isinstance(fill_opacity, (int, float))
            and float(fill_opacity) > 0
            and any(
                isinstance(channel, (int, float)) and float(channel) < 0.97
                for channel in fill
            )
        )
        page_fraction = region.area / page_area if page_area > 0 else 1.0
        if not is_filled and page_fraction >= _VECTOR_OUTLINE_MAX_PAGE_FRACTION:
            continue
        regions.append(region)
    return tuple(regions)


def _drawing_has_visible_mark(drawing: dict[str, object]) -> bool:
    fill = drawing.get("fill")
    stroke = drawing.get("color")
    fill_opacity = drawing.get("fill_opacity", 1.0)
    stroke_opacity = drawing.get("stroke_opacity", 1.0)

    def visible_color(value: object, opacity: object) -> bool:
        return (
            isinstance(value, (tuple, list))
            and isinstance(opacity, (int, float))
            and float(opacity) > 0
            and any(
                isinstance(channel, (int, float)) and float(channel) < 0.97
                for channel in value
            )
        )

    return visible_color(fill, fill_opacity) or visible_color(stroke, stroke_opacity)


def _finder_pattern_centers(line: list[bool]) -> list[float]:
    runs: list[tuple[bool, int, int]] = []
    start = 0
    for index in range(1, len(line) + 1):
        if index == len(line) or line[index] != line[start]:
            runs.append((line[start], start, index - start))
            start = index
    centers: list[float] = []
    for index in range(len(runs) - 4):
        window = runs[index : index + 5]
        if [run[0] for run in window] != [True, False, True, False, True]:
            continue
        unit = sum(run[2] for run in window) / 7
        expected = (1, 1, 3, 1, 1)
        if unit <= 0 or any(abs(run[2] - ratio * unit) > max(unit * 0.75, 1.0) for run, ratio in zip(window, expected, strict=True)):
            continue
        centers.append(window[2][1] + window[2][2] / 2)
    return centers


def _looks_like_qr_bitmap(bitmap: list[list[bool]]) -> bool:
    if len(bitmap) < 21 or not bitmap[0] or len(bitmap[0]) < 21:
        return False
    height = len(bitmap)
    width = len(bitmap[0])
    if any(len(row) != width for row in bitmap) or not 0.80 <= width / height <= 1.25:
        return False
    row_centers = [
        (center, y)
        for y, row in enumerate(bitmap)
        for center in _finder_pattern_centers(row)
    ]
    columns = [[bitmap[y][x] for y in range(height)] for x in range(width)]
    column_centers = [
        (x, center)
        for x, column in enumerate(columns)
        for center in _finder_pattern_centers(column)
    ]
    points = [
        (row_x, row_y)
        for row_x, row_y in row_centers
        if any(abs(row_x - column_x) <= max(width * 0.06, 2) and abs(row_y - column_y) <= max(height * 0.06, 2) for column_x, column_y in column_centers)
    ]
    return all(
        any(
            (x < width * 0.45 if left else x > width * 0.55)
            and (y < height * 0.45 if top else y > height * 0.55)
            for x, y in points
        )
        for left, top in ((True, True), (False, True), (True, False))
    )


def _raster_features(pixmap: fitz.Pixmap) -> tuple[bool, float, float, bool]:
    width, height = pixmap.width, pixmap.height
    channel_count = max(pixmap.n - int(pixmap.alpha), 1)
    samples = pixmap.samples
    grayscale: list[int] = []
    for offset in range(0, len(samples), pixmap.n):
        channels = samples[offset : offset + min(channel_count, 3)]
        grayscale.append(sum(channels) // len(channels))
    if not grayscale or width * height != len(grayscale):
        return False, 8.0, 0.0, True
    minimum, maximum = min(grayscale), max(grayscale)
    rendered_visible_mark = minimum < 250
    if maximum - minimum < 24:
        return False, 0.0, 0.0, rendered_visible_mark
    threshold = (minimum + maximum) / 2
    bitmap = [
        [grayscale[y * width + x] < threshold for x in range(width)]
        for y in range(height)
    ]
    histogram = Counter(grayscale)
    entropy = -sum((count / len(grayscale)) * math.log2(count / len(grayscale)) for count in histogram.values())
    transitions = 0
    comparisons = 0
    for y, row in enumerate(bitmap):
        transitions += sum(left != right for left, right in zip(row, row[1:], strict=False))
        comparisons += max(width - 1, 0)
        if y:
            transitions += sum(bitmap[y - 1][x] != row[x] for x in range(width))
            comparisons += width
    return (
        _looks_like_qr_bitmap(bitmap),
        entropy,
        transitions / max(comparisons, 1),
        rendered_visible_mark,
    )


def _explicit_printable_box(page: fitz.Page, page_rect: fitz.Rect) -> LayoutRegion | None:
    source = page.parent.xref_object(page.xref, compressed=False)
    for key, box in (("/ArtBox", page.artbox), ("/TrimBox", page.trimbox)):
        if key not in source:
            continue
        region = _region_from_bbox(box, page_rect)
        if region is not None and region.area < float(page_rect.width * page_rect.height) * 0.995:
            return region
    return None


def _image_regions(
    page: fitz.Page,
    page_rect: fitz.Rect,
    feature_predicate: Callable[[ImageRegion], bool] | None = None,
    *,
    image_info: tuple[dict[str, object], ...] | None = None,
) -> tuple[ImageRegion, ...]:
    image_regions: list[ImageRegion] = []
    images = (
        image_info
        if image_info is not None
        else tuple(page.get_image_info(hashes=True, xrefs=True))
    )
    for image in images:
        region = _region_from_bbox(image.get("bbox"), page_rect)
        if region is None:
            continue
        digest_value = image.get("digest")
        digest = digest_value.hex() if isinstance(digest_value, bytes) else None
        base_region = ImageRegion(region.x0, region.y0, region.x1, region.y1, digest)
        if feature_predicate is not None and not feature_predicate(base_region):
            image_regions.append(base_region)
            continue
        raster = page.get_pixmap(
            matrix=fitz.Matrix(1, 1),
            colorspace=fitz.csGRAY,
            alpha=False,
            clip=fitz.Rect(
                region.x0 + float(page_rect.x0),
                region.y0 + float(page_rect.y0),
                region.x1 + float(page_rect.x0),
                region.y1 + float(page_rect.y0),
            ),
        )
        (
            qr_like,
            raster_entropy,
            transition_density,
            rendered_visible_mark,
        ) = _raster_features(raster)
        image_regions.append(
            ImageRegion(
                region.x0,
                region.y0,
                region.x1,
                region.y1,
                digest,
                raster.width,
                raster.height,
                qr_like,
                raster_entropy,
                transition_density,
                rendered_visible_mark,
            )
        )
    return tuple(image_regions)


def _observe(
    document: fitz.Document,
    cancellation_checkpoint: Callable[[], None] | None = None,
    *,
    raster_feature_predicate: Callable[[int, ImageRegion], bool] | None = None,
    reusable_evidence_sink: list[PageReusableEvidence] | None = None,
) -> list[PageObservation]:
    observations: list[PageObservation] = []
    for index, page in enumerate(document):
        if cancellation_checkpoint:
            cancellation_checkpoint()
        page_rect = page.rect
        image_info = (
            tuple(page.get_image_info(hashes=True, xrefs=True))
            if reusable_evidence_sink is not None
            else None
        )
        image_regions = _image_regions(
            page,
            page_rect,
            None
            if raster_feature_predicate is None
            else lambda region: raster_feature_predicate(index, region),
            image_info=image_info,
        )
        (
            text_flow_regions,
            native_text_characters,
            native_text_regions,
            bold_text_span_count,
            text_span_count,
        ) = _text_flow_regions(page, page_rect)
        drawings = page.get_drawings()
        if reusable_evidence_sink is not None:
            if image_info is None or page.number is None:
                raise BwPrintProcessingError("page reusable evidence is incomplete")
            reusable_evidence_sink.append(
                PageReusableEvidence(
                    document_identity=id(document),
                    page_number=page.number,
                    page_xref=page.xref,
                    rotation=page.rotation,
                    image_info=image_info,
                    drawings=tuple(drawings),
                )
            )
        observations.append(
            PageObservation(
                page_number=index + 1,
                page_width=float(page_rect.width),
                page_height=float(page_rect.height),
                black_coverage_pct=_black_coverage(page),
                native_text_characters=native_text_characters,
                image_regions=image_regions,
                printable_area=_explicit_printable_box(page, page_rect),
                vector_region_count=len(drawings),
                text_flow_regions=text_flow_regions,
                vector_regions=_vector_regions(drawings, page_rect),
                visible_vector_mark_count=sum(
                    _drawing_has_visible_mark(drawing) for drawing in drawings
                ),
                native_text_regions=native_text_regions,
                text_span_count=text_span_count,
                bold_text_span_count=bold_text_span_count,
            )
        )
        if cancellation_checkpoint:
            cancellation_checkpoint()
    return observations


class BwPrintProcessor:
    service_code = "bw_print"
    requires_artifact = True

    def process(
        self, context: ClaimContext, artifact: AnalysisArtifact | None = None,
        cancellation_checkpoint: Callable[[], None] | None = None,
    ) -> ProcessorResult:
        if artifact is None or context.coverage_tiers is None:
            raise BwPrintProcessingError("trusted B&W inputs are incomplete")
        try:
            document = fitz.open(stream=artifact.content, filetype="pdf")
            if document.needs_pass or document.page_count != context.page_count:
                raise BwPrintProcessingError("validated page identity changed")
            observations = _observe(document, cancellation_checkpoint)
        except (AnalysisCancelled, BwPrintProcessingError):
            raise
        except Exception as error:
            raise BwPrintProcessingError("PDF analysis failed") from error
        finally:
            if "document" in locals():
                document.close()

        page_results = classify_observations(observations, context.coverage_tiers)
        return ProcessorResult(
            total_pages=context.page_count,
            summary={
                "processor": "bw_print",
                "algorithm_version": ALGORITHM_VERSION,
                "artifact_source": artifact.source,
                "page_count": context.page_count,
                "printable_page_count": sum(
                    result["analysis_payload"]["is_blank"] is False  # type: ignore[index]
                    for result in page_results
                ),
                "blank_page_count": sum(
                    result["analysis_payload"]["is_blank"] is True  # type: ignore[index]
                    for result in page_results
                ),
                "bold_text_page_count": sum(
                    result["analysis_payload"]["evidence"]["bold_text_detected"] is True  # type: ignore[index]
                    for result in page_results
                ),
                "uncertain_logo_pages": sum(
                    result["analysis_payload"]["logo_state"] == DetectionState.UNCERTAIN.value  # type: ignore[index]
                    for result in page_results
                ),
            },
            page_results=page_results,
        )
