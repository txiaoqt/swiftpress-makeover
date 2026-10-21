"""MR-02 commercial routing; V5 physical measurements remain unchanged."""
from __future__ import annotations

from collections.abc import Callable
from decimal import Decimal

import fitz

from ..models import AnalysisArtifact, ClaimContext, ProcessorResult
from . import bw_print as bw
from . import bw_print_v9 as v9
from . import colored_print as v5

ALGORITHM_VERSION = "colored-printable-color-v7"
COMMERCIAL_TIER_POLICY = "colored-v7-mr02-visual-only-bw-text-v1"


class ColoredPrintV7Processor:
    service_code = "colored_print"
    requires_artifact = True

    def process(self, context: ClaimContext, artifact: AnalysisArtifact | None = None,
                cancellation_checkpoint: Callable[[], None] | None = None) -> ProcessorResult:
        if artifact is None or context.coverage_tiers is None:
            raise v5.ColoredPrintProcessingError("trusted Colored inputs are incomplete")
        result = v5.ColoredPrintProcessor().process(
            context, artifact, cancellation_checkpoint).model_copy(deep=True)
        with fitz.open(stream=artifact.content, filetype="pdf") as document:
            for index, page_result in enumerate(result.page_results):
                if cancellation_checkpoint:
                    cancellation_checkpoint()
                payload = page_result["analysis_payload"]
                evidence = payload["evidence"]
                white, qualifying, excluded = (evidence.get(key) for key in (
                    "exact_white_pixel_count", "pricing_qualifying_pixel_count",
                    "excluded_native_near_black_text_pixel_count"))
                if not all(type(value) is int and value >= 0 for value in (white, qualifying, excluded)):
                    raise v5.ColoredPrintProcessingError("rendered pixel partition is incomplete")
                denominator = white + qualifying + excluded
                blank = payload["page_classification"] == "BLANK"
                if denominator == 0 and not blank:
                    raise v5.ColoredPrintProcessingError("nonblank rendered page is empty")
                coverage = (Decimal("0.00") if not denominator else
                            v5._rounded_percentage(Decimal(qualifying) * 100 / denominator))
                uncertain = payload["color_detection_state"] == "UNCERTAIN"
                mode = "blank" if blank else "colored_visual" if qualifying or uncertain else "bw_text"
                text_base = Decimal("0.00")
                native = v9.native_lines(document[index])
                if mode == "bw_text":
                    if excluded <= 0 or not native.regions:
                        raise v5.ColoredPrintProcessingError("ordinary text-only evidence is incomplete")
                    # Exactly the V9 native-line + supported paragraph-gap union,
                    # whole-page denominator and approved 20/35/50 tier policy.
                    text_base = bw._rounded_percentage(min(bw._union_area(bw._bounded_regions(
                        (*native.regions, *native.gaps), document[index].rect.width,
                        document[index].rect.height)) / (document[index].rect.width * document[index].rect.height) * 100, 100))
                tier = v5._coverage_tier(context.coverage_tiers, v5.colored_tier_code(blank, coverage))
                page_result.update(coverage_tier_id=str(tier.coverage_tier_id), colored_pricing_coverage_pct=float(coverage))
                payload.update(algorithm_version=ALGORITHM_VERSION, commercial_tier_policy=COMMERCIAL_TIER_POLICY,
                               commercial_pricing_mode=mode,
                               commercial_pricing_family="blank" if blank else "bw" if mode == "bw_text" else "colored",
                               colored_pricing_coverage_pct=float(coverage), colored_tier_code=tier.tier_code,
                               commercial_coverage_pct=float(text_base) if mode == "bw_text" else float(coverage),
                               bw_text_base_coverage_pct=float(text_base),
                               bw_text_tier_code="bw_minimum" if text_base <= 20 else "bw_quarter" if text_base <= 35 else "bw_half" if text_base <= 50 else "bw_whole",
                               visual_surcharge_tier=None)
                evidence.update(commercial_render_pixel_count=denominator,
                                commercial_visual_pixel_count=qualifying,
                                native_text_line_count=len(native.regions), paragraph_gap_count=len(native.gaps))
        result.summary.update(algorithm_version=ALGORITHM_VERSION, commercial_tier_policy=COMMERCIAL_TIER_POLICY)
        return result
