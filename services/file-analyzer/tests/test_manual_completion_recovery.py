from types import SimpleNamespace
from uuid import UUID
import json
import logging
import pytest
from app.supabase_gateway import SupabaseGateway, AnalysisNotEligible, GatewayUnavailable
from app.worker_process import WorkerLogFormatter
ANALYSIS = UUID("00000000-0000-4000-8000-000000304001")
FILE = UUID("00000000-0000-4000-8000-000000304002")

def state():
    return {"analysis_id": str(ANALYSIS), "file_id": str(FILE), "service_code": "book_binding",
            "status": "completed", "engine_version": "test", "validated_page_count": 1,
            "total_pages": 1, "summary": {}, "error_code": None, "error_message": None,
            "started_at": None, "completed_at": None, "page_analysis_count": 0}

def test_manual_state_follows_both_existing_eligibility_rejections(settings):
    subject = SupabaseGateway(settings, client=SimpleNamespace())
    calls = []
    def execute(name, parameters):
        calls.append(name)
        if name != "get_manual_file_analysis_state":
            raise AnalysisNotEligible("not this audience")
        return state()
    subject._execute = execute
    assert subject.get_analysis_state(ANALYSIS).status.value == "completed"
    assert calls == ["get_registered_customer_file_analysis_state", "get_guest_file_analysis_state", "get_manual_file_analysis_state"]

def test_unavailable_existing_state_never_falls_through_to_another_audience(settings):
    subject = SupabaseGateway(settings, client=SimpleNamespace())
    calls = []
    def execute(name, parameters):
        calls.append(name)
        raise GatewayUnavailable("dependency down")
    subject._execute = execute
    with pytest.raises(GatewayUnavailable):
        subject.get_analysis_state(ANALYSIS)
    assert calls == ["get_registered_customer_file_analysis_state"]

def test_worker_formatter_keeps_failure_fields_without_serializing_arguments():
    record = logging.LogRecord("audit", logging.WARNING, "", 1, "protected analyzer RPC failed", (), None)
    record.operation = "complete_registered_customer_file_analysis_attempt"
    record.failure_category = "statement_timeout"
    record.duration_ms = 15
    record.attempt = 1
    record.event_id = str(ANALYSIS)
    record.arguments = {"token": "must-not-log"}
    formatted = WorkerLogFormatter().format(record)
    parsed = json.loads(formatted)
    assert parsed["failure_category"] == "statement_timeout"
    assert parsed["operation"] == record.operation
    assert "must-not-log" not in formatted
    assert "arguments" not in parsed
