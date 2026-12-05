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
