"""MR-01 page evidence, independent of worker/claim execution versions.

base_content_coverage_pct is the full-page union of eligible native text,
supported paragraph gaps and vectors. commercial_coverage_pct equals that
measurement except for the retained image/logo Base fallbacks. Ordinary visual
coverage is the clipped image union minus confirmed logos, on the V8 printable
denominator. ordinary_image_present records positive area before rounding.
native_text_line_count counts extracted eligible lines, never spans/characters.
pricing_mode and charge-applicability booleans govern V9 components;
visual_only retains its V8 composition meaning solely for logo compatibility.
black_coverage_pct remains the unchanged V8 physical rendering measurement.
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass, replace
from decimal import Decimal
import math

import fitz

from ..models import AnalysisArtifact, AnalysisCancelled, ClaimContext, CoverageTier, ProcessorResult
from . import bw_print as v8


ALGORITHM_VERSION = "bw-printable-visual-v9"
COMMERCIAL_TIER_POLICY = "bw-v9-commercial-20-35-50-v1"


def classify_commercial_tier(coverage: Decimal, tiers: list[CoverageTier], *, is_blank: bool) -> CoverageTier:
    """Select stable registered identities using the immutable new V9 policy.

    Measurements already use the approved two-decimal quantization. Shared
    database tier bounds remain historical V8/original V9 configuration.
    """
    if not coverage.is_finite() or not 0 <= coverage <= 100 or coverage != coverage.quantize(Decimal("0.01")):
        raise v8.BwPrintProcessingError("V9 commercial coverage is invalid")
    code = ("bw_blank" if is_blank else "bw_minimum" if coverage <= 20
            else "bw_quarter" if coverage <= 35 else "bw_half" if coverage <= 50 else "bw_whole")
    matches = [tier for tier in tiers if tier.tier_code == code]
    if len(matches) != 1:
        raise v8.BwPrintProcessingError("active B&W coverage tiers are incomplete")
    return matches[0]


@dataclass(frozen=True)
class NativeLines:
    regions: tuple[v8.LayoutRegion, ...]
    gaps: tuple[v8.LayoutRegion, ...]
    characters: int


def native_lines(page: fitz.Page) -> NativeLines:
    """Bridge compatible horizontal lines sharing a PDF block or native text run.

    A shared block alone is insufficient: font metrics, alignment, baseline
    distance and a preceding full line must also support paragraph continuity.
    Uncertain gaps (including separate blocks) remain unoccupied. Gap width is
    the overlap of the two actual lines, never the page or block width.
    """
    # Normalize each rectangle once. PyMuPDF's intersects constructs another
    # rectangle for every pair, even if the input is already a Rect.
    visible = []
    for trace in page.get_texttrace():
        if (trace.get("type") != 3 and trace.get("opacity", 1) > 0
                and any(c < .97 for c in trace.get("color", (0,)))):
            box = fitz.Rect(trace["bbox"])
            if not box.is_empty and not box.is_infinite:
                visible.append((box, trace["seqno"]))
    regions: list[v8.LayoutRegion] = []
    gaps: list[v8.LayoutRegion] = []
    characters = 0
    previous = None
    for block_index, block in enumerate(page.get_text("dict").get("blocks", [])):
        if block.get("type") != 0:
            continue
        for line in block.get("lines", []):
            spans = []
            runs = set()
            for span in line.get("spans", []):
                if not span.get("text", "").strip():
                    continue
                box = fitz.Rect(span["bbox"])
                if box.is_empty or box.is_infinite:
                    continue
                # Strict overlap: touching edges are not an intersection.
                matches = {seq for other, seq in visible
                           if box.y0 < other.y1 and other.y0 < box.y1
                           and box.x0 < other.x1 and other.x0 < box.x1}
                if matches:
                    spans.append(span)
                    runs.update(matches)
            region = v8._region_from_bbox(line.get("bbox"), page.rect)
            if not spans or region is None:
                previous = None
                continue
            regions.append(region)
            characters += sum(len(s["text"].strip()) for s in spans)
            size = max(float(s["size"]) for s in spans)
            signature = {(s["font"], round(float(s["size"]), 2)) for s in spans}
            horizontal = tuple(line.get("dir", ())) == (1.0, 0.0) and page.rotation == 0
            baseline = float(spans[0]["origin"][1])
            if previous and horizontal:
                old, old_size, old_signature, old_baseline, old_horizontal, old_block, old_runs = previous
                width = min(old.x1, region.x1) - max(old.x0, region.x0)
                distance = baseline - old_baseline
                if (old_horizontal and (old_block == block_index or bool(runs & old_runs))
                        and signature == old_signature and math.isfinite(size)
                        and size > 0 and abs(old_size - size) <= .01
                        and abs(old.x0 - region.x0) <= size * .5
                        and old.x1 - old.x0 >= (region.x1 - region.x0) * .8
                        and size * .9 <= distance <= size * 2.4
                        and region.y0 > old.y1 and width > size * 2):
                    gaps.append(v8.LayoutRegion(max(old.x0, region.x0), old.y1,
                                                min(old.x1, region.x1), region.y0))
            previous = (region, size, signature, baseline, horizontal, block_index, runs)
    return NativeLines(tuple(regions), tuple(gaps), characters)


def classify_observations(
    observations: list[v8.PageObservation], lines: list[NativeLines], tiers: list[CoverageTier],
) -> list[dict[str, object]]:
    if len(observations) != len(lines):
        raise v8.BwPrintProcessingError("native line evidence is incomplete")
    # Retain V8 composition and confirmed-logo decisions independently of V9 billing.
    legacy = v8.classify_observations(observations, tiers)
    logos = v8._logo_evidence(observations)
    results = []
    for index, (observation, native, old, logo) in enumerate(zip(observations, lines, legacy, logos, strict=True), 1):
        if observation.page_number != index:
            raise v8.BwPrintProcessingError("source page numbering changed")
        eligible = replace(observation, native_text_characters=native.characters,
                           native_text_regions=native.regions, text_flow_regions=native.regions)
        blank = v8.is_blank_page(eligible)
        area = v8.printable_content_area(observation)
        images = tuple(r for r in observation.image_regions if r.rendered_visible_mark is not False)
        clipped_images = v8._regions_within_area(images, area)
        clipped_logos = v8._regions_within_area(logo.regions, area)
        image_area = max(v8._union_area(clipped_images) - v8._union_area(clipped_logos), 0)
        visual = Decimal("0.00") if blank else v8._rounded_percentage(min(image_area / area.area * 100, 100))
        base_regions = (*native.regions, *native.gaps, *observation.vector_regions)
        base = v8._rounded_percentage(min(v8._union_area(v8._bounded_regions(
            base_regions, observation.page_width, observation.page_height
        )) / v8._page_area(observation) * 100, 100))
        visual_tier = None if blank else v8.bw_visual_surcharge_tier(visual)
        has_vectors = bool(observation.vector_regions)
        has_non_image = bool(native.regions) or has_vectors
        if blank:
            mode = "blank"
        elif visual_tier:
            mode = "base_and_visual" if has_vectors or len(native.regions) >= 5 else "visual_only"
        elif has_non_image:
            mode = "base_only"
        elif images and image_area > 0:
            mode = "base_fallback_subthreshold_image"
        elif logo.regions:
            mode = "base_fallback_logo_only"
        else:
            mode = "base_only"  # Conservative rendered-mark fallback stays Minimum.
        commercial = (v8.visual_base_coverage_percentage(observation)
                      if mode.startswith("base_fallback_") else base)
        if blank:
            commercial = base = Decimal("0.00")
        tier = classify_commercial_tier(commercial, tiers, is_blank=blank)
        payload = dict(old["analysis_payload"])
        payload.update(
            algorithm_version=ALGORITHM_VERSION, commercial_tier_policy=COMMERCIAL_TIER_POLICY, is_blank=blank,
            native_text_line_count=len(native.regions),
            base_content_coverage_pct=float(base), commercial_coverage_pct=float(commercial),
            visual_content_union_pct=float(visual), visual_surcharge_tier=visual_tier,
            visual_content_state="DETECTED" if visual_tier else "NOT_DETECTED",
            pricing_mode=mode, base_charge_applicable=mode not in ("blank", "visual_only"),
            visual_charge_applicable=visual_tier is not None,
            eligible_vector_content=has_vectors,
            ordinary_image_present=image_area > 0 and not blank,
            logo_charge_applicable=not blank and not payload["visual_only"] and payload["logo_state"] == "DETECTED",
        )
        if blank:
            payload.update(visual_only=False, logo_state="NOT_DETECTED", logo_coverage_pct=0.0)
        payload["evidence"] = {**payload["evidence"], "paragraph_gap_count": len(native.gaps)}
        results.append({**old, "coverage_tier_id": str(tier.coverage_tier_id), "analysis_payload": payload})
    return results


class BwPrintV9Processor:
    service_code = "bw_print"
    requires_artifact = True

    def process(self, context: ClaimContext, artifact: AnalysisArtifact | None = None,
                cancellation_checkpoint: Callable[[], None] | None = None) -> ProcessorResult:
        if artifact is None or context.coverage_tiers is None:
            raise v8.BwPrintProcessingError("trusted B&W inputs are incomplete")
        try:
            with fitz.open(stream=artifact.content, filetype="pdf") as document:
                if document.needs_pass or document.page_count != context.page_count:
                    raise v8.BwPrintProcessingError("validated page identity changed")
                observations = v8._observe(document, cancellation_checkpoint)
                lines = []
                for page in document:
                    if cancellation_checkpoint:
                        cancellation_checkpoint()
                    lines.append(native_lines(page))
                pages = classify_observations(observations, lines, context.coverage_tiers)
                if cancellation_checkpoint:
                    cancellation_checkpoint()
        except (AnalysisCancelled, v8.BwPrintProcessingError):
            raise
        except Exception as error:
            # Propagate cooperative worker shutdown/lease loss just as V8 does.
            from ..orchestrator import WorkerStopping
            if isinstance(error, WorkerStopping):
                raise
            raise v8.BwPrintProcessingError("PDF analysis failed") from error
        return ProcessorResult(total_pages=context.page_count, page_results=pages, summary={
            "processor": "bw_print", "algorithm_version": ALGORITHM_VERSION,
            "commercial_tier_policy": COMMERCIAL_TIER_POLICY,
            "artifact_source": artifact.source, "page_count": context.page_count,
            "printable_page_count": sum(not p["analysis_payload"]["is_blank"] for p in pages),
            "blank_page_count": sum(p["analysis_payload"]["is_blank"] for p in pages),
            "uncertain_logo_pages": sum(p["analysis_payload"]["logo_state"] == "UNCERTAIN" for p in pages),
            "bold_text_page_count": sum(p["analysis_payload"]["evidence"]["bold_text_detected"] for p in pages),
        })
