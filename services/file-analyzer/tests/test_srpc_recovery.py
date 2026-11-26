from types import SimpleNamespace

import pytest
from httpx import ConnectError, ReadTimeout

from app.models import AnalysisLifecycleStatus, AnalyzeOutcome
from app.orchestrator import AnalysisOrchestrator
from app.supabase_gateway import (
    AnalysisNotEligible, GatewayUnavailable, SupabaseGateway,
    classify_rpc_failure, transaction_rolled_back,
)
from test_gateway import Client
from test_orchestrator import Gateway, Processor, context


@pytest.mark.parametrize("code,category", [
    ("57014", "statement_timeout"), ("40001", "serialization_failure"),
    ("40P01", "deadlock"), ("55P03", "lock_contention"),
    ("PT409", "business_state"), ("42501", "authorization"),
    ("28000", "invalid_session"), ("22023", "invalid_input"),
    ("PGRST202", "missing_contract"), ("08006", "uncertain_transport"),
    ("PGRST003", "temporary_unavailability"),
])
def test_structured_failure_categories_match_typescript(code, category):
    assert classify_rpc_failure(RuntimeError({"code": code, "message": "private"})) == category


@pytest.mark.parametrize("code", ["57014", "40001", "40P01", "55P03"])
@pytest.mark.parametrize("structured", [False, True])
def test_proven_rollback_retries_only_same_computed_result_once(settings, code, structured):
    failure = RuntimeError({"code": code}) if structured else RuntimeError("private")
    if not structured:
        failure.code = code

    class Aborted(Gateway):
        def complete_analysis(self, analysis_id, worker_id, result):
            super().complete_analysis(analysis_id, worker_id, result)
            if sum(call[0] == "complete" for call in self.calls) == 1:
                raise GatewayUnavailable("aborted") from failure
            return analysis_id

    gateway, processor = Aborted(), Processor()
    result = AnalysisOrchestrator(gateway, settings, {"book_binding": processor}).execute_claimed(context())
    assert result.status is AnalyzeOutcome.COMPLETED
    completions = [call[1] for call in gateway.calls if call[0] == "complete"]
    assert len(completions) == 2 and completions[0] == completions[1]
    assert processor.checkpoints == 1


@pytest.mark.parametrize("failure", [TimeoutError("lost reply"), RuntimeError({"code": "PT409"}), RuntimeError({"code": "08006"})])
def test_uncertain_completion_reconciles_commit_without_replay(settings, failure):
    claim = context()

    class Committed(Gateway):
        def complete_analysis(self, analysis_id, worker_id, result):
            super().complete_analysis(analysis_id, worker_id, result)
            raise GatewayUnavailable("reply unavailable") from failure

        def get_analysis_state(self, analysis_id):
            return SimpleNamespace(analysis_id=analysis_id, file_id=claim.file_id, status=AnalysisLifecycleStatus.COMPLETED)

    gateway, processor = Committed(), Processor()
    result = AnalysisOrchestrator(gateway, settings, {"book_binding": processor}).execute_claimed(claim)
    assert result.status is AnalyzeOutcome.COMPLETED
    assert sum(call[0] == "complete" for call in gateway.calls) == 1
    assert not transaction_rolled_back(failure)


@pytest.mark.parametrize("code", ["57014", "40001", "40P01", "55P03", "08006", "PGRST003"])
def test_safe_state_read_has_two_attempt_budget(settings, monkeypatch, code):
    delays = []
    monkeypatch.setattr("app.supabase_gateway.time.sleep", delays.append)
    client = Client()
    client.errors["get_registered_customer_file_analysis_state"] = RuntimeError({"code": code})
    with pytest.raises(GatewayUnavailable):
        SupabaseGateway(settings, client)._execute("get_registered_customer_file_analysis_state", {})
    assert len(client.calls) == 2
    assert len(delays) == 1 and 0.1 <= delays[0] <= 0.25


@pytest.mark.parametrize("code", ["PT409", "42501", "28000", "PGRST202", "22023", "P0002"])
def test_permanent_state_read_errors_never_retry(settings, code):
    client = Client()
    client.errors["get_registered_customer_file_analysis_state"] = RuntimeError({"code": code})
    with pytest.raises((GatewayUnavailable, AnalysisNotEligible)):
        SupabaseGateway(settings, client)._execute("get_registered_customer_file_analysis_state", {})
    assert len(client.calls) == 1


@pytest.mark.parametrize("operation", ["prepare_file_analysis_dispatch", "claim_file_analysis_event",
    "renew_registered_customer_file_analysis_lease", "complete_registered_customer_file_analysis_attempt"])
def test_gateway_never_adds_nested_write_retries(settings, operation):
    client = Client()
    client.errors[operation] = RuntimeError({"code": "57014"})
    with pytest.raises(GatewayUnavailable):
        SupabaseGateway(settings, client)._execute(operation, {})
    assert len(client.calls) == 1


@pytest.mark.parametrize("error", [ReadTimeout("private transport details"), ConnectError("private transport details")])
def test_sdk_transport_failures_are_uncertain_and_never_rollback_proof(error):
    assert classify_rpc_failure(error) == "uncertain_transport"
    assert not transaction_rolled_back(error)


def test_failure_correlation_logs_only_valid_durable_ids(settings, caplog):
    client = Client()
    client.errors["claim_file_analysis_event"] = RuntimeError({"code": "57014", "message": "private"})
    with pytest.raises(GatewayUnavailable):
        SupabaseGateway(settings, client)._execute("claim_file_analysis_event", {
            "p_analysis_id": "00000000-0000-4000-8000-000000000001",
            "p_event_id": "not-an-id-private-secret", "p_file_id": "private-file", "p_access_token": "private-token",
        })
    record = caplog.records[-1]
    assert record.analysis_id == "00000000-0000-4000-8000-000000000001"
    assert not hasattr(record, "event_id")
    assert not hasattr(record, "p_file_id")
    assert "private" not in caplog.text
