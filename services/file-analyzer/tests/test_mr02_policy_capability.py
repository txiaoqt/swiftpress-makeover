from __future__ import annotations

import pytest

from app.supabase_gateway import GatewayUnavailable
from test_gateway import ANALYSIS_ID, SUBMISSION_ID, claim_data, gateway

POLICY = "colored-v7-mr02-visual-only-bw-text-v1"


def claim(subject):
    return subject.claim_next_analysis(
        "worker-test", "afa-book-binding-test-v1", "interactive", 120, 3, 10, 10_485_760
    )


def setup_claim(settings, *, guest=False, service="colored_print"):
    subject, client = gateway(settings)
    registered = "claim_next_registered_customer_file_analysis_lane"
    guest_rpc = "claim_next_guest_file_analysis_lane"
    client.responses[guest_rpc if guest else registered] = claim_data(service_code=service)
    release_rpc = "release_guest_file_analysis_attempt" if guest else "release_registered_customer_file_analysis_attempt"
    client.responses[release_rpc] = {"released": True, "canceled_submission_id": None}
    return subject, client, release_rpc


@pytest.mark.parametrize("guest", [False, True])
def test_present_policy_activates_v7_and_preserves_completion_route(settings, guest):
    subject, client, release_rpc = setup_claim(settings, guest=guest)
    client.responses["get_file_analyzer_colored_commercial_policy"] = POLICY
    context = claim(subject)
    assert context.colored_commercial_policy == POLICY
    assert context.worker_id == "worker-test"
    assert (ANALYSIS_ID in subject._guest_analysis_ids) == guest
    assert not any(name == release_rpc for name, _ in client.calls)
    assert subject.release_analysis(ANALYSIS_ID, context.worker_id).released
    assert client.calls[-1] == (release_rpc, {"p_analysis_id": str(ANALYSIS_ID), "p_worker_id": "worker-test"})
    assert not subject._guest_analysis_ids


@pytest.mark.parametrize("guest", [False, True])
@pytest.mark.parametrize("code", ["PGRST202", "42883"])
def test_only_missing_contract_retains_v6_without_release(settings, guest, code):
    subject, client, release_rpc = setup_claim(settings, guest=guest)
    error = RuntimeError("missing")
    error.code = code
    client.errors["get_file_analyzer_colored_commercial_policy"] = error
    assert claim(subject).colored_commercial_policy is None
    assert not any(name == release_rpc for name, _ in client.calls)


@pytest.mark.parametrize("guest", [False, True])
@pytest.mark.parametrize("response", [None, {}, False, "colored-printable-color-v6", "unapproved-v7"])
def test_malformed_present_policy_fails_closed_and_releases_owned_route(settings, guest, response, caplog):
    subject, client, release_rpc = setup_claim(settings, guest=guest)
    client.responses["get_file_analyzer_colored_commercial_policy"] = response
    with pytest.raises(GatewayUnavailable, match="malformed"):
        claim(subject)
    assert client.calls[-1] == (release_rpc, {"p_analysis_id": str(ANALYSIS_ID), "p_worker_id": "worker-test"})
    assert sum(name == release_rpc for name, _ in client.calls) == 1
    assert not subject._guest_analysis_ids
    record = next(record for record in caplog.records if record.message == "Colored policy blocked claimed analysis")
    assert record.released and not record.lease_recovery_pending


@pytest.mark.parametrize("guest", [False, True])
@pytest.mark.parametrize("code", ["42501", "55000", "PT409", None])
def test_unexpected_policy_failures_never_fall_back_and_release_once(settings, guest, code):
    subject, client, release_rpc = setup_claim(settings, guest=guest)
    error = RuntimeError("dependency unavailable")
    error.code = code
    client.errors["get_file_analyzer_colored_commercial_policy"] = error
    with pytest.raises(GatewayUnavailable, match="policy is unavailable"):
        claim(subject)
    assert client.calls[-1][0] == release_rpc
    assert sum(name == release_rpc for name, _ in client.calls) == 1
    assert not subject._guest_analysis_ids


@pytest.mark.parametrize("guest", [False, True])
@pytest.mark.parametrize("release_response", ["network", "ineligible", None, {"released": False, "canceled_submission_id": None}])
def test_unconfirmed_release_leaves_bounded_recovery_and_no_local_orphan(settings, guest, release_response, caplog):
    subject, client, release_rpc = setup_claim(settings, guest=guest)
    client.responses["get_file_analyzer_colored_commercial_policy"] = None
    if release_response in ("network", "ineligible"):
        error = RuntimeError("release unavailable")
        if release_response == "ineligible":
            error.code = "P0002"
        client.errors[release_rpc] = error
    else:
        client.responses[release_rpc] = release_response
    with pytest.raises(GatewayUnavailable, match="malformed"):
        claim(subject)
    assert sum(name == release_rpc for name, _ in client.calls) == 1
    assert not subject._guest_analysis_ids
    record = next(record for record in caplog.records if record.message == "Colored policy blocked claimed analysis")
    assert not record.released and record.lease_recovery_pending
    assert not any("complete" in name or "fail_" in name for name, _ in client.calls)


@pytest.mark.parametrize("service", ["bw_print", "book_binding"])
def test_non_colored_claim_does_not_probe_policy(settings, service):
    subject, client, _ = setup_claim(settings, service=service)
    assert claim(subject).service_code == service
    assert len(client.calls) == 2  # Missing additive claim probe, then unchanged lane claim.


def test_empty_queue_does_not_probe_policy(settings):
    subject, client = gateway(settings)
    assert claim(subject) is None
    assert [name for name, _ in client.calls] == ["claim_next_file_analysis_lane", "claim_next_registered_customer_file_analysis_lane", "claim_next_guest_file_analysis_lane"]


def test_different_returned_owner_never_receives_unowned_release(settings, caplog):
    subject, client, release_rpc = setup_claim(settings)
    client.responses["claim_next_registered_customer_file_analysis_lane"] = claim_data(service_code="colored_print", worker_id="different-worker")
    with pytest.raises(GatewayUnavailable):
        claim(subject)
    assert not any(name == release_rpc for name, _ in client.calls)
    assert next(record for record in caplog.records if record.message == "Colored policy blocked claimed analysis").lease_recovery_pending


@pytest.mark.parametrize("guest", [False, True])
def test_canceled_release_uses_existing_cleanup_only_after_confirmed_release(settings, guest):
    subject, client, release_rpc = setup_claim(settings, guest=guest)
    client.responses[release_rpc] = {"released": True, "canceled_submission_id": str(SUBMISSION_ID)}
    client.responses["finalize_registered_customer_active_order_cancellation"] = {"cleanup_ready": False}
    with pytest.raises(GatewayUnavailable):
        claim(subject)
    assert client.calls[-1][0] == "finalize_registered_customer_active_order_cancellation"
    assert not subject._guest_analysis_ids
