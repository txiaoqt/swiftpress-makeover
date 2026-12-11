"""Mock HTTP-boundary regressions; NEVER evidence of physical finality."""
import os
import asyncio
from uuid import UUID

os.environ.setdefault('SUPABASE_URL', 'http://127.0.0.1:58321')
os.environ.setdefault('SUPABASE_SERVICE_ROLE_KEY', 'synthetic-only-key')
os.environ.setdefault('SWIFTPRESS_VALIDATOR_SHARED_SECRET', 'synthetic-only-secret')
os.environ.setdefault('LIBREOFFICE_BINARY', '/usr/bin/libreoffice')

from fastapi.testclient import TestClient
from app.main import create_app
from app.settings import Settings
from app.exclusive_writer import WriteAdmission

ATTEMPT = UUID('00000000-0000-4000-8000-000000236001')
GENERATION = UUID('00000000-0000-4000-8000-000000236002')
OBJECT = UUID('00000000-0000-4000-8000-000000236003')
TOKEN = 'a' * 64


class Gateway:
    def __init__(self, size): self.size, self.claimed, self.calls = size, False, []
    def claim_managed_write(self, attempt_id, ticket):
        if self.claimed or ticket != TOKEN: raise RuntimeError('Consumed')
        self.claimed = True
        return WriteAdmission(attempt_id, GENERATION, 'order-files', f'registered/{GENERATION}/{OBJECT}/1/{attempt_id}', self.size, 'application/pdf')
    def start_managed_write(self, admission): self.calls.append('start')
    def observe_managed_write(self, admission, outcome, object_id=None): self.calls.append(outcome)
    def renew_managed_write_presence(self, admission): self.calls.append('presence')


def client(gateway, enabled=True):
    settings = Settings.model_validate(dict(SUPABASE_URL='http://127.0.0.1:58321', SUPABASE_SERVICE_ROLE_KEY='synthetic-key',
        SWIFTPRESS_VALIDATOR_SHARED_SECRET='synthetic-secret', LIBREOFFICE_BINARY='/usr/bin/libreoffice',
        SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED=enabled, SWIFTPRESS_DRAFT_UPLOAD_ORIGINS=['https://swiftpress.example']))
    return TestClient(create_app(settings, gateway))


def test_disabled_ingress_does_not_claim():
    gateway = Gateway(7)
    response = client(gateway, enabled=False).put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content')
    assert response.status_code == 404 and not gateway.claimed


def test_missing_admission_never_claims():
    gateway = Gateway(7)
    response = client(gateway).put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content')
    assert response.status_code == 401 and not gateway.claimed


def test_short_or_excess_body_never_dispatches_storage():
    for content in [b'short', b'long content']:
        gateway = Gateway(7)
        response = client(gateway).put(f'/v1/draft-uploads/{ATTEMPT}', content=content,
            headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'})
        assert response.status_code == 503 and gateway.calls == ['not_started']


def test_large_body_bypasses_vercel_and_ticket_cannot_repeat(monkeypatch):
    content = b'x' * (5 * 1024 * 1024)
    calls = []
    class Storage:
        def __init__(self, *args): pass
        def upload_once(self, admission, source):
            source.seek(0, 2)
            calls.append(source.tell())
            return OBJECT
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = Gateway(len(content))
    http = client(gateway)
    headers = {'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'}
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=content, headers=headers).status_code == 200
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=content, headers=headers).status_code == 409
    assert calls == [len(content)] and gateway.calls == ['start', 'accepted']


def test_wrong_mime_consumes_admission_without_starting_storage(monkeypatch):
    def forbidden_transport(*args):
        raise AssertionError('Mismatched declaration must not create a transport')
    monkeypatch.setattr('app.main.SingleRequestStorage', forbidden_transport)
    gateway = Gateway(7)
    http = client(gateway)
    response = http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content',
        headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'image/png'})
    assert response.status_code == 503 and gateway.calls == ['not_started']
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content',
        headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'}).status_code == 409


def test_closed_admission_before_dispatch_never_calls_storage(monkeypatch):
    class CanceledGateway(Gateway):
        def start_managed_write(self, admission):
            self.calls.append('start_denied')
            raise RuntimeError('Authoritative cancellation won the race')
    class Storage:
        def __init__(self, *args): pass
        def upload_once(self, admission, source):
            raise AssertionError('Canceled admission must not dispatch bytes')
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = CanceledGateway(7)
    response = client(gateway).put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content',
        headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'})
    assert response.status_code == 503
    assert gateway.calls == ['start_denied', 'uncertain', 'not_started']
    # The final not_started is only an attempted observation. The production
    # RPC must reject it if start was accepted before its response was lost.


def test_lost_storage_acknowledgment_retains_attempt_without_resending(monkeypatch):
    calls = []
    class Storage:
        def __init__(self, *args): pass
        def upload_once(self, admission, source):
            source.seek(0)  # Match SingleRequestStorage's staged-file contract.
            calls.append(source.read())
            raise TimeoutError('Storage may have committed; response was lost')
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = Gateway(7)
    http = client(gateway)
    headers = {'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'}
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content', headers=headers).status_code == 503
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content', headers=headers).status_code == 409
    assert calls == [b'content']
    assert gateway.calls == ['start', 'uncertain', 'not_started']


def test_lost_database_observation_acknowledgment_never_resends(monkeypatch):
    calls = []
    class UnacknowledgedGateway(Gateway):
        def observe_managed_write(self, admission, outcome, object_id=None):
            self.calls.append(outcome)
            raise TimeoutError('Database observation acknowledgment lost')
    class Storage:
        def __init__(self, *args): pass
        def upload_once(self, admission, source):
            source.seek(0)  # Match SingleRequestStorage's staged-file contract.
            calls.append(source.read())
            return OBJECT
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = UnacknowledgedGateway(7)
    http = client(gateway)
    headers = {'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'}
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content', headers=headers).status_code == 503
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content', headers=headers).status_code == 409
    assert calls == [b'content']
    assert gateway.calls == ['start', 'accepted', 'uncertain', 'not_started']


def asgi_upload(gateway, frames):
    """Exercise real Request.stream handling with deterministic ASGI events.

    This is not a browser/Storage/DB integration test. No socket is opened.
    """
    application = client(gateway).app
    responses = []
    async def receive():
        frame = frames.pop(0)
        if callable(frame):
            return frame()
        return frame
    async def send(message): responses.append(message)
    scope = dict(type='http', asgi={'version': '3.0'}, http_version='1.1', method='PUT',
        scheme='http', path=f'/v1/draft-uploads/{ATTEMPT}', query_string=b'', root_path='',
        headers=[(b'authorization', f'Bearer {TOKEN}'.encode()), (b'content-type', b'application/pdf')],
        client=('127.0.0.1', 1), server=('unit-test', 80))
    asyncio.run(application(scope, receive, send))
    return next(row['status'] for row in responses if row['type'] == 'http.response.start')


def test_actual_request_stream_disconnect_never_dispatches(monkeypatch):
    class Storage:
        def __init__(self, *args): raise AssertionError('Incomplete body cannot construct Storage')
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = Gateway(7)
    status = asgi_upload(gateway, [
        {'type': 'http.request', 'body': b'con', 'more_body': True},
        {'type': 'http.disconnect'},
    ])
    assert status == 503 and gateway.calls == ['not_started']


def test_cancellation_on_final_body_frame_is_rechecked_before_storage_dispatch(monkeypatch):
    class CanceledGateway(Gateway):
        canceled = False
        def start_managed_write(self, admission):
            assert self.canceled
            self.calls.append('start_denied')
            raise RuntimeError('Cancellation was committed before start')
    class Storage:
        def __init__(self, *args): pass
        def upload_once(self, *args): raise AssertionError('No bytes may dispatch after denied start')
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = CanceledGateway(7)
    def cancel_then_finish_body():
        gateway.canceled = True
        return {'type': 'http.request', 'body': b'tent', 'more_body': False}
    status = asgi_upload(gateway, [
        {'type': 'http.request', 'body': b'con', 'more_body': True}, cancel_then_finish_body,
    ])
    assert status == 503
    assert gateway.calls == ['start_denied', 'uncertain', 'not_started']


def test_lost_claim_acknowledgment_consumes_no_storage_request(monkeypatch):
    class LostClaim(Gateway):
        claims = 0
        def claim_managed_write(self, attempt_id, ticket):
            self.claims += 1
            super().claim_managed_write(attempt_id, ticket)
            raise TimeoutError('Claim may have committed; response lost')
    class Storage:
        def __init__(self, *args): raise AssertionError('Unknown claim cannot construct Storage')
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = LostClaim(7); http = client(gateway)
    headers = {'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'}
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content', headers=headers).status_code == 409
    assert http.put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content', headers=headers).status_code == 409
    assert gateway.claims == 2 and gateway.calls == []


def test_lost_start_acknowledgment_cannot_be_reclassified_as_no_write(monkeypatch):
    class LostStart(Gateway):
        phase = 'receiving'
        def start_managed_write(self, admission):
            self.phase = 'storage_started'
            self.calls.append('start_committed_ack_lost')
            raise TimeoutError('Start acknowledgment lost')
        def observe_managed_write(self, admission, outcome, object_id=None):
            self.calls.append(outcome)
            if outcome == 'not_started':
                raise RuntimeError('Cannot prove a dispatched writer absent')
            self.phase = 'uncertain'
    class Storage:
        def __init__(self, *args): pass
        def upload_once(self, *args): raise AssertionError('No start acknowledgment, no client dispatch')
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = LostStart(7)
    assert client(gateway).put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content',
        headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'}).status_code == 503
    assert gateway.phase == 'uncertain'
    assert gateway.calls == ['start_committed_ack_lost', 'uncertain', 'not_started']


def test_rolled_back_admission_contention_retries_before_one_storage_dispatch(monkeypatch):
    from app.supabase_gateway import WriterAdmissionBusy
    class BusyGateway(Gateway):
        attempts = 0
        def claim_managed_write(self, attempt_id, ticket):
            self.attempts += 1
            if self.attempts < 3:
                raise WriterAdmissionBusy('rolled back')
            return super().claim_managed_write(attempt_id, ticket)
    calls = []
    class Storage:
        def __init__(self, *args): pass
        def upload_once(self, admission, source):
            calls.append(admission.attempt_id)
            return OBJECT
    monkeypatch.setattr('app.main.SingleRequestStorage', Storage)
    gateway = BusyGateway(7)
    response = client(gateway).put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content',
        headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'})
    assert response.status_code == 200
    assert gateway.attempts == 3 and calls == [ATTEMPT]
    assert gateway.calls == ['start', 'accepted']


def test_admission_contention_has_bounded_attempts_and_never_writes(monkeypatch):
    from app.supabase_gateway import WriterAdmissionBusy
    class BusyGateway(Gateway):
        attempts = 0
        def claim_managed_write(self, attempt_id, ticket):
            self.attempts += 1
            raise WriterAdmissionBusy('rolled back')
    gateway = BusyGateway(7)
    response = client(gateway).put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content',
        headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'})
    assert response.status_code == 409
    assert gateway.attempts == 3 and gateway.calls == []


def test_unknown_claim_failure_is_never_retried():
    class UnknownGateway(Gateway):
        attempts = 0
        def claim_managed_write(self, attempt_id, ticket):
            self.attempts += 1
            raise RuntimeError('lost acknowledgment')
    gateway = UnknownGateway(7)
    response = client(gateway).put(f'/v1/draft-uploads/{ATTEMPT}', content=b'content',
        headers={'Authorization': f'Bearer {TOKEN}', 'Content-Type': 'application/pdf'})
    assert response.status_code == 409 and gateway.attempts == 1 and gateway.calls == []
