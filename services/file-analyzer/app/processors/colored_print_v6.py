"""V6 commercial coverage over the canonical rendered page.

V5 remains the source of color classification, monochrome raster enrichment,
and physical ink evidence. Its exact-white and text-isolation counts partition
the same rendered pixels, so their sum gives the non-white commercial numerator
without counting overlapping marks twice or filling text bounding boxes.
"""

from __future__ import annotations

from collections.abc import Callable
from decimal import Decimal

from ..models import AnalysisArtifact, ClaimContext, ProcessorResult
from . import colored_print as v5


ALGORITHM_VERSION = "colored-printable-color-v6"


class ColoredPrintV6Processor:
    service_code = "colored_print"
    requires_artifact = True

    def process(
        self,
        context: ClaimContext,
        artifact: AnalysisArtifact | None = None,
        cancellation_checkpoint: Callable[[], None] | None = None,
    ) -> ProcessorResult:
        if context.coverage_tiers is None:
            raise v5.ColoredPrintProcessingError("trusted Colored tiers are incomplete")
        result = v5.ColoredPrintProcessor().process(
            context, artifact, cancellation_checkpoint
        ).model_copy(deep=True)
        for page in result.page_results:
            payload = page["analysis_payload"]
            if not isinstance(payload, dict) or not isinstance(payload.get("evidence"), dict):
                raise v5.ColoredPrintProcessingError("V5 rendered evidence is incomplete")
            evidence = payload["evidence"]
            white = evidence.get("exact_white_pixel_count")
            qualifying = evidence.get("pricing_qualifying_pixel_count")
            excluded_text = evidence.get("excluded_native_near_black_text_pixel_count")
            if not all(type(count) is int and count >= 0 for count in (white, qualifying, excluded_text)):
                raise v5.ColoredPrintProcessingError("V5 rendered pixel counts are invalid")
            non_white = qualifying + excluded_text
            denominator = white + non_white
            if denominator == 0 and payload.get("page_classification") == "BLANK":
                coverage = Decimal("0.00")  # V5's conclusive empty-page shortcut.
            elif denominator <= 0 or non_white > denominator:
                raise v5.ColoredPrintProcessingError("V6 rendered pixel counts are inconsistent")
            else:
                coverage = v5._rounded_percentage(Decimal(non_white) * 100 / denominator)
            blank = payload.get("page_classification") == "BLANK"
            if blank and non_white:
                raise v5.ColoredPrintProcessingError("V6 blank page has printed pixels")
            tier = v5._coverage_tier(
                context.coverage_tiers, v5.colored_tier_code(blank, coverage)
            )
            page["coverage_tier_id"] = str(tier.coverage_tier_id)
            page["colored_pricing_coverage_pct"] = float(coverage)
            payload["algorithm_version"] = ALGORITHM_VERSION
            payload["colored_pricing_coverage_pct"] = float(coverage)
            payload["colored_tier_code"] = tier.tier_code
            evidence["commercial_non_white_pixel_count"] = non_white
            evidence["commercial_render_pixel_count"] = denominator
        result.summary["algorithm_version"] = ALGORITHM_VERSION
        return result
