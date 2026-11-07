"""Request-driven dispatch; PostgreSQL alone authorizes and owns attempts."""
from __future__ import annotations
from typing import Literal
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field, model_validator
from .models import AnalyzeOutcome, AnalyzeResponse
from .supabase_gateway import AnalysisNotEligible, GatewayUnavailable

class DispatchEvent(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    version: Literal[1] = 1
    analysis_id: UUID
    event_id: UUID
    lane: Literal["general"]

class DispatchState(BaseModel):
    model_config = ConfigDict(extra="forbid")
    analysis_id: UUID
    file_id: UUID
    state: Literal["queued", "processing", "completed", "failed"]
    event_id: UUID | None
    lanes: list[Literal["general"]] = Field(max_length=1)

    @model_validator(mode="after")
    def valid_routing(self):
        if self.state == "queued":
            if self.event_id is None or self.lanes not in ([], ["general"]):
                raise ValueError("queued dispatch routing is invalid")
        elif self.event_id is not None or self.lanes:
            raise ValueError("owned/terminal analysis cannot be dispatched")
        return self

class AnalysisDispatcher:
    def __init__(self, gateway, publisher, settings):
        self.gateway, self.publisher, self.settings = gateway, publisher, settings

    def request(self, file_id: UUID) -> AnalyzeResponse:
        try:
            state = self.gateway.prepare_dispatch(file_id, self.settings)
            if state.file_id != file_id:
                raise GatewayUnavailable("dispatch file identity mismatch")
            if state.state == "queued":
                for lane in state.lanes:
                    self.publisher.publish(DispatchEvent(analysis_id=state.analysis_id,
                        event_id=state.event_id, lane=lane))
            outcome = {"queued": AnalyzeOutcome.QUEUED, "processing": AnalyzeOutcome.IN_PROGRESS,
                       "completed": AnalyzeOutcome.COMPLETED, "failed": AnalyzeOutcome.FAILED}[state.state]
            return AnalyzeResponse(file_id=file_id, analysis_id=state.analysis_id, status=outcome)
        except AnalysisNotEligible:
            return AnalyzeResponse(file_id=file_id, status=AnalyzeOutcome.UNSUPPORTED,
                message="This file is not eligible for Automated File Analysis.")
        except GatewayUnavailable:
            # Reconcile ambiguous registration/delivery on the next authorized
            # request. Never blindly replay a mutation after a lost response.
            return AnalyzeResponse(file_id=file_id, status=AnalyzeOutcome.RETRYABLE,
                retryable=True, message="Trusted analysis state is temporarily unavailable; retry later.")
