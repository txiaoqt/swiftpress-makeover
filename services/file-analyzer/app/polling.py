from __future__ import annotations

import random


class IdleBackoff:
    """Bounded fallback polling; jitter never exceeds the pickup latency bound."""

    def __init__(self, initial: float, maximum: float) -> None:
        self.initial = initial
        self.maximum = max(initial, maximum)
        self.ceiling = initial

    def reset(self) -> None:
        self.ceiling = self.initial

    def delay(self) -> float:
        delay = random.uniform(self.ceiling * 0.8, self.ceiling)
        self.ceiling = min(self.maximum, self.ceiling * 2)
        return delay
