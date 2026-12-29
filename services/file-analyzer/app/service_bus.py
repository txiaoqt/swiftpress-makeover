"""Peek-Lock messaging adapter, with no database discovery or recovery timers."""
from __future__ import annotations
from contextlib import asynccontextmanager, ExitStack
from threading import Lock
from time import monotonic
from datetime import timedelta
from uuid import uuid4
from .supabase_gateway import GatewayUnavailable


def queue_name(settings, lane):
    return (settings.swiftpress_afa_bus_interactive_queue if lane == "interactive"
            else settings.swiftpress_afa_bus_general_queue)

class ServiceBusTransport:
    def __init__(self, settings):
        self.settings = settings
        self._lock = Lock()
        self._prepared = None

    def _take_sender(self):
        # A synchronous sender must have exactly one owner. Never share it
        # between concurrent requests or replay a send after an uncertain reply.
        with self._lock:
            prepared, self._prepared = self._prepared, None
            return prepared

    def close(self):
        prepared = self._take_sender()
        if prepared:
            prepared[2].close()

    def publish(self, event):
        from azure.servicebus import ServiceBusClient, ServiceBusMessage
        from azure.identity import ManagedIdentityCredential
        settings = self.settings
        try:
            with ExitStack() as stack:
                prepared = self._take_sender() if event.lane == "general" else None
                if prepared:
                    stack.enter_context(prepared[2])
                if prepared and monotonic() < prepared[0]:
                    sender = prepared[1]
                else:
                    if settings.swiftpress_afa_bus_connection_string is not None:
                        client = ServiceBusClient.from_connection_string(
                            settings.swiftpress_afa_bus_connection_string.get_secret_value(), retry_total=2)
                    else:
                        if not settings.swiftpress_afa_bus_namespace:
                            raise GatewayUnavailable("Service Bus is not configured")
                        credential = ManagedIdentityCredential(client_id=settings.swiftpress_afa_bus_identity_client_id)
                        stack.callback(credential.close)
                        client = ServiceBusClient(settings.swiftpress_afa_bus_namespace, credential, retry_total=2)
                    client = stack.enter_context(client)
                    sender = stack.enter_context(client.get_queue_sender(queue_name(settings, event.lane)))
                sender.send_messages(ServiceBusMessage(event.model_dump_json(), content_type="application/json",
                    # Retries must remain deliverable with broker deduplication
                    # enabled. PostgreSQL handles execution deduplication.
                    message_id=str(uuid4()), time_to_live=timedelta(days=1)), timeout=10)
        except Exception as error:
            raise GatewayUnavailable("analysis dispatch unavailable") from error

    def check_readiness(self):
        """Open the active General sender link without publishing any message."""
        from azure.servicebus import ServiceBusClient
        from azure.identity import ManagedIdentityCredential
        settings = self.settings
        try:
            if settings.swiftpress_afa_bus_connection_string is not None:
                client = ServiceBusClient.from_connection_string(
                    settings.swiftpress_afa_bus_connection_string.get_secret_value(), retry_total=0)
            else:
                if not settings.swiftpress_afa_bus_namespace:
                    raise GatewayUnavailable("Service Bus is not configured")
                self.close()
                with ExitStack() as stack:
                    credential = ManagedIdentityCredential(client_id=settings.swiftpress_afa_bus_identity_client_id)
                    stack.callback(credential.close)
                    client = stack.enter_context(ServiceBusClient(
                        settings.swiftpress_afa_bus_namespace, credential, retry_total=2))
                    sender = stack.enter_context(client.get_queue_sender(
                        queue_name(settings, "general"), socket_timeout=5))
                    with self._lock:
                        self._prepared = (monotonic() + 45, sender, stack.pop_all())
                return
            # DispatchEvent permits only General. Opening its sender link checks
            # the API's actual send authority; no receive permission or retired
            # Interactive queue is required, and no message is published.
            with client, client.get_queue_sender(queue_name(settings, "general"), socket_timeout=5):
                pass
        except Exception as error:
            raise GatewayUnavailable("broker readiness unavailable") from error

    @asynccontextmanager
    async def receiver(self, lane):
        from azure.servicebus import ServiceBusReceiveMode
        from azure.servicebus.aio import ServiceBusClient, AutoLockRenewer
        from azure.identity.aio import ManagedIdentityCredential
        settings, credential = self.settings, None
        if settings.swiftpress_afa_bus_connection_string is not None:
            client = ServiceBusClient.from_connection_string(
                settings.swiftpress_afa_bus_connection_string.get_secret_value(), retry_total=2)
        else:
            if not settings.swiftpress_afa_bus_namespace:
                raise GatewayUnavailable("Service Bus is not configured")
            credential = ManagedIdentityCredential(client_id=settings.swiftpress_afa_bus_identity_client_id)
            client = ServiceBusClient(settings.swiftpress_afa_bus_namespace, credential, retry_total=2)
        try:
            async with client, client.get_queue_receiver(queue_name(settings, lane),
                receive_mode=ServiceBusReceiveMode.PEEK_LOCK, prefetch_count=0, max_wait_time=5) as receiver:
                async with AutoLockRenewer(max_lock_renewal_duration=3600) as renewer:
                    yield BusReceiver(receiver, renewer)
        finally:
            if credential is not None:
                await credential.close()

class BusReceiver:
    def __init__(self, receiver, renewer):
        self.receiver, self.renewer = receiver, renewer
    async def receive(self):
        messages = await self.receiver.receive_messages(max_message_count=1, max_wait_time=5)
        return messages[0] if messages else None
    def renew(self, message, on_failure):
        self.renewer.register(self.receiver, message, on_lock_renew_failure=on_failure)
    async def complete(self, message):
        await self.receiver.complete_message(message)
    async def abandon(self, message):
        await self.receiver.abandon_message(message)
    async def dead_letter(self, message):
        await self.receiver.dead_letter_message(message, reason="InvalidDispatchContract")
