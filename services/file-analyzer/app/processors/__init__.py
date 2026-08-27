"""Service-specific AFA processors."""

from .book_binding import BookBindingProcessor
from .bw_print import BwPrintProcessor
from .colored_print import ColoredPrintProcessor

__all__ = ["BookBindingProcessor", "BwPrintProcessor", "ColoredPrintProcessor"]
