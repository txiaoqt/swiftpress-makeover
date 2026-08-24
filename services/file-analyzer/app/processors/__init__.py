"""Service-specific AFA processors."""

from .book_binding import BookBindingProcessor
from .bw_print import BwPrintProcessor

__all__ = ["BookBindingProcessor", "BwPrintProcessor"]
