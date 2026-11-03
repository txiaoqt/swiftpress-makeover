from uuid import UUID

import pytest

from app.supabase_gateway import GatewayUnavailable, SupabaseGateway

SUBMISSION = UUID("00000000-0000-4000-8000-000000264999")
VALID = {"protocol": 1, "logical_closed": True, "cleanup_pending": True,
         "physical_deleted": False, "cleanup_ready": False, "objects": []}


class NoStorage:
    @property
    def storage(self):
        pytest.fail("cancellation must never access physical Storage")


def subject(response):
    gateway = object.__new__(SupabaseGateway)
    gateway._client = NoStorage()
    calls = []

    def execute(name, arguments):
        calls.append((name, arguments))
        return response

    gateway._execute = execute
    return gateway, calls


def test_cancellation_accepts_only_logical_pending_closure():
    gateway, calls = subject(VALID)
    assert gateway.finalize_canceled_submission(SUBMISSION) is None
    assert calls == [("finalize_registered_customer_active_order_cancellation", {"p_submission_id": str(SUBMISSION)})]


@pytest.mark.parametrize("response", [
    None,
    {"cleanup_ready": True, "objects": [{"bucket": "order-files", "path": "legacy/path"}]},
    {**VALID, "physical_deleted": True},
    {**VALID, "logical_closed": False},
    {**VALID, "protocol": True},
    {**VALID, "objects": [{"bucket": "order-files", "path": "legacy/path"}]},
])
def test_cancellation_never_consumes_legacy_or_invalid_deletion_authority(response):
    gateway, calls = subject(response)
    with pytest.raises(GatewayUnavailable):
        gateway.finalize_canceled_submission(SUBMISSION)
    assert len(calls) == 1


def test_cancellation_transport_loss_has_no_mutation_replay_or_storage_fallback():
    gateway, calls = subject(None)

    def unavailable(name, arguments):
        calls.append(name)
        raise GatewayUnavailable("simulated transport loss")

    gateway._execute = unavailable
    with pytest.raises(GatewayUnavailable):
        gateway.finalize_canceled_submission(SUBMISSION)
    assert calls == ["finalize_registered_customer_active_order_cancellation"]
