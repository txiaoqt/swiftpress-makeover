from types import SimpleNamespace
from unittest.mock import Mock
import pytest
from fastapi.testclient import TestClient
from app.settings import Settings
from app.main import create_app
import app.supabase_gateway as gateway_module


def configured():
    return Settings.model_validate({"SUPABASE_URL":"http://127.0.0.1:9", "SUPABASE_SERVICE_ROLE_KEY":"synthetic", "SWIFTPRESS_AFA_SHARED_SECRET":"afa-internal-test-secret", "SWIFTPRESS_VALIDATOR_SHARED_SECRET":"internal-test-secret", "SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED":False, "SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED":False})


def test_provider_transport_has_explicit_budgets_without_enabling_session_refresh(monkeypatch):
    factory=Mock(return_value=SimpleNamespace())
    monkeypatch.setattr(gateway_module,"create_client",factory)
    gateway_module.SupabaseGateway(configured())
    options=factory.call_args.kwargs["options"]
    assert options.postgrest_client_timeout==15
    assert options.storage_client_timeout==120
    assert options.auto_refresh_token is False and options.persist_session is False


def test_private_bucket_and_database_are_checked_without_business_mutation():
    client=Mock()
    client.storage.get_bucket.return_value=SimpleNamespace(id="order-files",public=False)
    gateway=gateway_module.SupabaseGateway(configured(),client)
    gateway.check_readiness()
    assert client.rpc.call_count==1
    assert client.storage.get_bucket.call_args.args==("order-files",)
    client.storage.get_bucket.return_value=SimpleNamespace(id="order-files",public=True)
    with pytest.raises(gateway_module.GatewayUnavailable):gateway.check_readiness()


def test_readiness_requires_auth_and_does_not_expose_provider_errors():
    gateway=Mock()
    publisher=Mock()
    api=TestClient(create_app(configured(),gateway,publisher=publisher))
    assert api.get("/healthz").json()=={"status":"ok"}
    assert api.get("/readyz").status_code==401
    gateway.check_readiness.assert_not_called()
    headers={"Authorization":"Bearer afa-internal-test-secret"}
    assert api.get("/readyz",headers=headers).json()=={"status":"ready"}
    gateway.check_readiness.side_effect=RuntimeError("SENSITIVE_PROVIDER_DETAIL")
    response=api.get("/readyz",headers=headers)
    assert response.status_code==503 and response.json()=={"status":"unavailable"}
    assert "SENSITIVE" not in response.text
    gateway.check_readiness.side_effect=None
    publisher.check_readiness.side_effect=RuntimeError("SENSITIVE_BROKER_DETAIL")
    response=api.get("/readyz",headers=headers)
    assert response.status_code==503 and response.json()=={"status":"unavailable"}


@pytest.mark.parametrize("expired,failed", [(False, False), (True, False), (False, True)])
def test_managed_sender_is_single_use_and_never_replays(monkeypatch, expired, failed):
    from unittest.mock import MagicMock
    import azure.identity
    import azure.servicebus
    from app import service_bus
    client = MagicMock()
    factory = Mock(return_value=client)
    monkeypatch.setattr(azure.servicebus, "ServiceBusClient", factory)
    monkeypatch.setattr(azure.identity, "ManagedIdentityCredential", MagicMock())
    clock = [0]
    monkeypatch.setattr(service_bus, "monotonic", lambda: clock[0])
    transport = service_bus.ServiceBusTransport(configured().model_copy(update={
        "swiftpress_afa_bus_namespace": "example.invalid",
    }))
    transport.check_readiness()
    sender = client.__enter__.return_value.get_queue_sender.return_value
    send = sender.__enter__.return_value.send_messages
    send.assert_not_called()
    event = Mock(lane="general")
    event.model_dump_json.return_value = "{}"
    if expired:
        clock[0] += 46
    if failed:
        send.side_effect = TimeoutError()
        with pytest.raises(gateway_module.GatewayUnavailable):
            transport.publish(event)
    else:
        transport.publish(event)
    send.assert_called_once()
    assert factory.call_count == 1 + int(expired)
    assert sender.__exit__.call_count == factory.call_count
    transport.close()
    assert sender.__exit__.call_count == factory.call_count


def test_broker_readiness_uses_only_general_send_authority_without_messages(monkeypatch):
    from unittest.mock import MagicMock
    from pydantic import SecretStr
    import azure.servicebus
    from app.service_bus import ServiceBusTransport
    client = MagicMock()
    factory = Mock(return_value=client)
    monkeypatch.setattr(azure.servicebus.ServiceBusClient, "from_connection_string", factory)
    settings = SimpleNamespace(swiftpress_afa_bus_connection_string=SecretStr("synthetic"),
        swiftpress_afa_bus_general_queue="afa-general")
    ServiceBusTransport(settings).check_readiness()
    client.get_queue_sender.assert_called_once_with("afa-general", socket_timeout=5)
    client.get_queue_sender.return_value.__enter__.assert_called_once()
    client.get_queue_sender.return_value.send_messages.assert_not_called()
    client.get_queue_receiver.assert_not_called()
    client.get_queue_sender.return_value.__enter__.side_effect = RuntimeError("SENSITIVE")
    with pytest.raises(gateway_module.GatewayUnavailable, match="broker readiness unavailable"):
        ServiceBusTransport(settings).check_readiness()
