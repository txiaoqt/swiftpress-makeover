import http.client
import io
import json
import unittest
from unittest.mock import patch
from uuid import UUID

from app.exclusive_writer import WriteAdmission, SingleRequestStorage, WriterUnavailable, execute_once

ATTEMPT = UUID('00000000-0000-4000-8000-000000236001')
GENERATION = UUID('00000000-0000-4000-8000-000000236002')
OBJECT = UUID('00000000-0000-4000-8000-000000236003')
PATH = f'registered/{GENERATION}/{OBJECT}/1/{ATTEMPT}'


def admission():
    return WriteAdmission(ATTEMPT, GENERATION, 'order-files', PATH, 7, 'application/pdf')


class Gateway:
    def __init__(self, fail_start=False, fail_ack=False):
        self.calls = []
        self.fail_start = fail_start
        self.fail_ack = fail_ack

    def start_managed_write(self, value):
        self.calls.append('start')
        if self.fail_start:
            raise TimeoutError('Ambiguous DB acknowledgement')

    def observe_managed_write(self, value, outcome, object_id=None):
        self.calls.append(outcome)
        if self.fail_ack:
            raise TimeoutError('Ambiguous observation acknowledgement')

    def renew_managed_write_presence(self, value):
        self.calls.append('presence')


class Storage:
    def __init__(self, fail=False):
        self.calls = 0
        self.fail = fail

    def upload_once(self, value, content):
        self.calls += 1
        if self.fail:
            raise TimeoutError('May already be accepted by Storage')
        return OBJECT


class ExclusiveWriterTests(unittest.TestCase):
    def test_only_actual_read_progress_renews_presence(self):
        class ReadingStorage:
            def upload_once(self, value, source):
                self.content = source.read(7)
                self.end = source.read(7)
                return OBJECT
        gateway, storage = Gateway(), ReadingStorage()
        with patch('app.exclusive_writer.time.monotonic', side_effect=[0, 241, 600]):
            execute_once(admission(), io.BytesIO(b'content'), gateway, storage)
        self.assertEqual(storage.content, b'content')
        self.assertEqual(storage.end, b'')
        self.assertEqual(gateway.calls, ['start', 'presence', 'accepted'])

    def test_failed_presence_stops_dispatch_and_retains_uncertain_state(self):
        class FailedPresence(Gateway):
            def renew_managed_write_presence(self, value):
                raise TimeoutError('Participation closed or acknowledgement lost')
        class ReadingStorage:
            def upload_once(self, value, source):
                source.read(7)
                raise AssertionError('Must not continue after lost authority')
        gateway = FailedPresence()
        with patch('app.exclusive_writer.time.monotonic', side_effect=[0, 241]), self.assertRaises(WriterUnavailable):
            execute_once(admission(), io.BytesIO(b'content'), gateway, ReadingStorage())
        self.assertEqual(gateway.calls, ['start', 'uncertain'])

    def test_success_is_one_request_and_an_observation_only(self):
        gateway, storage = Gateway(), Storage()
        execute_once(admission(), io.BytesIO(b'content'), gateway, storage)
        self.assertEqual(storage.calls, 1)
        self.assertEqual(gateway.calls, ['start', 'accepted'])

    def test_ambiguous_start_never_sends_storage_bytes(self):
        gateway, storage = Gateway(fail_start=True), Storage()
        with self.assertRaises(WriterUnavailable):
            execute_once(admission(), io.BytesIO(b'content'), gateway, storage)
        self.assertEqual(storage.calls, 0)
        self.assertEqual(gateway.calls, ['start', 'uncertain'])

    def test_accepted_but_unacknowledged_storage_never_retries(self):
        gateway, storage = Gateway(), Storage(fail=True)
        with self.assertRaises(WriterUnavailable):
            execute_once(admission(), io.BytesIO(b'content'), gateway, storage)
        self.assertEqual(storage.calls, 1)
        self.assertEqual(gateway.calls, ['start', 'uncertain'])

    def test_observation_failure_never_repeats_upload(self):
        gateway, storage = Gateway(fail_ack=True), Storage()
        with self.assertRaises(WriterUnavailable):
            execute_once(admission(), io.BytesIO(b'content'), gateway, storage)
        self.assertEqual(storage.calls, 1)

    def test_exact_admission_is_parsed(self):
        value = dict(protocol=1, attempt_id=str(ATTEMPT), generation=str(GENERATION), bucket='order-files',
                     path=PATH, size_bytes=7, mime_type='application/pdf')
        self.assertEqual(WriteAdmission.parse(value, ATTEMPT), admission())
        for field, invalid in [('path', PATH + '/extra'), ('bucket', 'avatars'), ('size_bytes', True),
                               ('mime_type', 'application/pdf\r\nInjected: x'), ('generation', None), ('attempt_id', str(OBJECT))]:
            with self.subTest(field=field):
                with self.assertRaises(WriterUnavailable):
                    WriteAdmission.parse({**value, field: invalid}, ATTEMPT)

    def test_legacy_fixed_slot_is_not_managed_admission(self):
        with self.assertRaises(WriterUnavailable):
            WriteAdmission.parse(dict(protocol=1, attempt_id=str(ATTEMPT), generation=str(GENERATION), bucket='order-files',
                                     path=PATH.rsplit('/', 1)[0], size_bytes=7, mime_type='application/pdf'), ATTEMPT)

    def test_manual_branch_path_reuses_writer_without_fabricated_customer_or_guest(self):
        path = PATH.replace('registered/', 'manual/')
        value = dict(protocol=1, attempt_id=str(ATTEMPT), generation=str(GENERATION), bucket='order-files',
                     path=path, size_bytes=7, mime_type='application/pdf')
        parsed = WriteAdmission.parse(value, ATTEMPT)
        self.assertEqual(parsed.path, path)
        gateway, storage = Gateway(), Storage()
        execute_once(parsed, io.BytesIO(b'content'), gateway, storage)
        self.assertEqual(storage.calls, 1)
        self.assertEqual(gateway.calls, ['start', 'accepted'])
        for invalid in [path.replace(str(GENERATION), 'not-a-branch'), path + '/extra',
                        path.replace(str(ATTEMPT), str(OBJECT))]:
            with self.assertRaises(WriterUnavailable):
                WriteAdmission.parse({**value, 'path': invalid}, ATTEMPT)

    def test_preview_admission_is_bound_to_a_distinct_attempt(self):
        path = f'validation-previews/registered/{GENERATION}/{OBJECT}/{ATTEMPT}.pdf'
        value = dict(protocol=1, attempt_id=str(ATTEMPT), generation=str(GENERATION), bucket='order-files',
                     path=path, size_bytes=7, mime_type='application/pdf')
        self.assertEqual(WriteAdmission.parse(value, ATTEMPT).path, path)
        with self.assertRaises(WriterUnavailable):
            WriteAdmission.parse({**value, 'path': path.replace(f'{ATTEMPT}.pdf', f'{OBJECT}.pdf')}, ATTEMPT)

    def test_transport_requires_an_exact_object_receipt(self):
        class Response:
            status = 200
            def read(self, size): return b'{"Id":"00000000-0000-4000-8000-000000236003","Key":"wrong/path"}'
        class Connection:
            calls = 0
            def __init__(self, *args, **kwargs): pass
            def request(self, *args, **kwargs): Connection.calls += 1
            def getresponse(self): return Response()
            def close(self): pass
        with patch('http.client.HTTPSConnection', Connection), self.assertRaises(WriterUnavailable):
            SingleRequestStorage('https://storage.example', 'synthetic-secret').upload_once(admission(), io.BytesIO(b'content'))
        self.assertEqual(Connection.calls, 1)

    def test_storage_origin_cannot_redirect_credentials(self):
        for origin in ['http://untrusted.example', 'https://key@storage.example', 'https://storage.example/?next=x', 'https://storage.example/path']:
            with self.subTest(origin=origin), self.assertRaises(WriterUnavailable):
                SingleRequestStorage(origin, 'synthetic-secret')

    def test_transport_does_not_follow_redirects_or_retry(self):
        class Response:
            status = 307
            def read(self, size):
                return b'{}'
        class Connection:
            calls = 0
            def __init__(self, *args, **kwargs): pass
            def request(self, *args, **kwargs): Connection.calls += 1
            def getresponse(self): return Response()
            def close(self): pass
        with patch('http.client.HTTPSConnection', Connection), self.assertRaises(WriterUnavailable):
            SingleRequestStorage('https://storage.example', 'synthetic-secret').upload_once(admission(), io.BytesIO(b'content'))
        self.assertEqual(Connection.calls, 1)

    def test_transport_acceptance_preserves_exact_path_and_create_only_headers(self):
        class Response:
            status = 201
            def read(self, size):
                return json.dumps({'Id': str(OBJECT), 'Key': 'order-files/' + PATH}).encode()
        class Connection:
            calls = []
            closed = False
            def __init__(self, *args, **kwargs): pass
            def request(self, *args, **kwargs): Connection.calls.append((args, kwargs))
            def getresponse(self): return Response()
            def close(self): Connection.closed = True
        with patch('http.client.HTTPSConnection', Connection):
            result = SingleRequestStorage('https://storage.example', 'synthetic-secret').upload_once(admission(), io.BytesIO(b'content'))
        self.assertEqual(result, OBJECT)  # Acceptance observation, not finality.
        self.assertEqual(len(Connection.calls), 1)
        args, kwargs = Connection.calls[0]
        self.assertEqual(args, ('POST', '/storage/v1/object/order-files/' + PATH))
        self.assertEqual(kwargs['headers']['x-upsert'], 'false')
        self.assertEqual(kwargs['headers']['Content-Length'], '7')
        self.assertTrue(Connection.closed)

    def test_transport_lost_http_acknowledgment_closes_without_replay(self):
        class Connection:
            calls = 0
            closed = False
            def __init__(self, *args, **kwargs): pass
            def request(self, *args, **kwargs): Connection.calls += 1
            def getresponse(self):
                raise http.client.RemoteDisconnected('Storage may have accepted the request')
            def close(self): Connection.closed = True
        with patch('http.client.HTTPSConnection', Connection), self.assertRaises(WriterUnavailable):
            SingleRequestStorage('https://storage.example', 'synthetic-secret').upload_once(admission(), io.BytesIO(b'content'))
        self.assertEqual(Connection.calls, 1)
        self.assertTrue(Connection.closed)


if __name__ == '__main__':
    unittest.main()
