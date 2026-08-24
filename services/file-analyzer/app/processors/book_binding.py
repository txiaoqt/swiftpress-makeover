from __future__ import annotations

from ..models import AnalysisArtifact, ClaimContext, ProcessorResult


class BookBindingProcessor:
    """Materialize the database-authoritative validated page count."""

    service_code = "book_binding"
    requires_artifact = False

    def process(
        self, context: ClaimContext, artifact: AnalysisArtifact | None = None
    ) -> ProcessorResult:
        return ProcessorResult(
            total_pages=context.page_count,
            summary={
                "processor": "book_binding",
                "result": "trusted_validated_page_count",
            },
            page_results=[],
        )

