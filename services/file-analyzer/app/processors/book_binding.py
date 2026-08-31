from __future__ import annotations

from collections.abc import Callable

import fitz

from ..models import AnalysisArtifact, ClaimContext, ProcessorResult


class BookBindingProcessingError(ValueError):
    """The canonical PDF cannot establish the trusted physical page count."""


class BookBindingProcessor:
    """Count the exact canonical PDF that the customer will approve and staff print."""

    service_code = "book_binding"
    requires_artifact = True

    def process(
        self, context: ClaimContext, artifact: AnalysisArtifact | None = None,
        cancellation_checkpoint: Callable[[], None] | None = None,
    ) -> ProcessorResult:
        if cancellation_checkpoint:
            cancellation_checkpoint()
        if artifact is None:
            raise BookBindingProcessingError("canonical PDF is required")
        try:
            document = fitz.open(stream=artifact.content, filetype="pdf")
            total_pages = document.page_count
            document.close()
        except Exception as error:
            raise BookBindingProcessingError("canonical PDF is unreadable") from error
        if total_pages <= 0 or total_pages != context.page_count:
            raise BookBindingProcessingError("canonical PDF page count is inconsistent")
        if cancellation_checkpoint:
            cancellation_checkpoint()
        return ProcessorResult(
            total_pages=total_pages,
            summary={
                "processor": "book_binding",
                "result": "canonical_pdf_page_count",
            },
            page_results=[],
        )

