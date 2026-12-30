"""Versioned commercial correction; historical V5 physical and V7 evidence stay frozen.

Neutral native source colors have equal RGB channels. Chromatic source letters
must not be suppressed by V5's wider native-text neutrality selector.
Raster/outlines remain unclassified rendered content under the supported V7
conservative route; native text identity is never inferred from extraction failure.
"""
from __future__ import annotations

from collections.abc import Callable
from decimal import Decimal
import fitz

from ..models import AnalysisArtifact, ClaimContext, ProcessorResult
from . import colored_print as v5
from . import colored_print_v7 as v7

ALGORITHM_VERSION = "colored-printable-color-v8"
COMMERCIAL_TIER_POLICY = "colored-v8-mr02-neutral-black-text-v1"
PIXEL_POLICY = "native-neutral-black-exclusion-source-rgb-v1"

class _CommercialTextPage:
    """Use the frozen visibility/selector logic with stricter source-color eligibility.

    This view changes neither the PDF nor V5's physical observations. Chromatic
    characters stay protected during native-text selector coalescing.
    """
    def __init__(self, page: fitz.Page, texttrace: list[dict] | None = None):
        self.page = page
        self.rect = page.rect
        self.texttrace = texttrace

    def get_drawings(self):
        return self.page.get_drawings()

    def get_texttrace(self):
        for original in self.texttrace if self.texttrace is not None else self.page.get_texttrace():
            span = dict(original)
            rgb = v5._trace_source_rgb(span.get("color"))
            if rgb is not None and max(rgb) - min(rgb) > 0:
                span["color"] = (1.0, 1.0, 1.0)
            yield span

class ColoredPrintV8Processor:
    service_code = "colored_print"
    requires_artifact = True

    def process(self, context: ClaimContext, artifact: AnalysisArtifact | None = None,
                cancellation_checkpoint: Callable[[], None] | None = None) -> ProcessorResult:
        result = v7.ColoredPrintV7Processor().process(context, artifact, cancellation_checkpoint)
        assert artifact is not None
        with fitz.open(stream=artifact.content, filetype="pdf") as document:
            for index, page_result in enumerate(result.page_results):
                if cancellation_checkpoint:
                    cancellation_checkpoint()
                page = document[index]
                payload = page_result["analysis_payload"]
                evidence = payload["evidence"]
                # Ordinary V7 pages retain identical commercial counts. Only a
                # dark chromatic native span can change the former suppression.
                texttrace = page.get_texttrace()
                suspect = any(rgb is not None and v5._near_black(rgb)
                              and max(rgb) - min(rgb) > 0
                              for span in texttrace
                              for rgb in [v5._trace_source_rgb(span.get("color"))])
                if suspect:
                    rotation = page.rotation
                    try:
                        page.set_rotation(0)
                        pixmap = page.get_pixmap(matrix=fitz.Matrix(v5.RENDER_SCALE, v5.RENDER_SCALE), colorspace=fitz.csRGB, alpha=False)
                        white = v5._exact_white_pixel_count(pixmap)
                        n = pixmap.width * pixmap.height
                        regions, _, _ = v5._visible_native_text_regions(_CommercialTextPage(page, texttrace if rotation == 0 else None))
                        if regions:
                            without = v5._render_without_eligible_native_text(page, regions)
                            if (without.width, without.height) != (pixmap.width, pixmap.height):
                                raise v5.ColoredPrintProcessingError("commercial text isolation dimensions are inconsistent")
                            q, x = v5._isolated_pixel_partition(
                                pixmap, without, regions, white, v5._source_visual_regions(page))
                            del without
                        else:
                            q = n - white
                            x = 0
                        del pixmap
                        if x < 0 or q < 0:
                            raise v5.ColoredPrintProcessingError("commercial pixel partition is inconsistent")
                        coverage = v5._rounded_percentage(Decimal(q) * 100 / n)
                        mode = "blank" if q + x == 0 else "colored_visual" if q else "bw_text"
                        tier = v5._coverage_tier(context.coverage_tiers, v5.colored_tier_code(mode == "blank", coverage))
                        page_result.update(colored_pricing_coverage_pct=float(coverage), coverage_tier_id=str(tier.coverage_tier_id))
                        payload.update(colored_pricing_coverage_pct=float(coverage), colored_tier_code=tier.tier_code,
                                       commercial_pricing_mode=mode,
                                       commercial_pricing_family="blank" if mode == "blank" else "bw" if mode == "bw_text" else "colored",
                                       commercial_coverage_pct=payload["bw_text_base_coverage_pct"] if mode == "bw_text" else float(coverage),
                                       bw_text_base_coverage_pct=payload["bw_text_base_coverage_pct"] if mode == "bw_text" else 0.0)
                        evidence.update(exact_white_pixel_count=white, pricing_qualifying_pixel_count=q,
                                        excluded_native_near_black_text_pixel_count=x, commercial_render_pixel_count=n,
                                        commercial_visual_pixel_count=q)
                    finally:
                        page.set_rotation(rotation)
                payload.update(algorithm_version=ALGORITHM_VERSION, commercial_tier_policy=COMMERCIAL_TIER_POLICY)
                evidence.update(commercial_pixel_policy=PIXEL_POLICY,
                                commercial_content_pixel_count=evidence["pricing_qualifying_pixel_count"])
        result.summary.update(algorithm_version=ALGORITHM_VERSION, commercial_tier_policy=COMMERCIAL_TIER_POLICY)
        return result
