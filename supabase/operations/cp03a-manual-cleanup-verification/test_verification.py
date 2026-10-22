"""Only the changed one-time tool. All HTTP is mocked; no native proof."""
import contextlib
import csv
import datetime as dt
import importlib.util
import io
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch
import urllib.error

path = Path(__file__).with_name('SwiftPress_Expired_Draft_Storage_Cleanup.py')
spec = importlib.util.spec_from_file_location('manual_cleanup_fixed', path)
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)
EXPECTED = ('object-id', 'accepted-version', '12')


class Verification(unittest.TestCase):
    def test_http400_object_specific_legacy_error(self):
        self.assertEqual(tool.classify_after_delete(400, {'statusCode': '404', 'error': 'not_found', 'message': 'Object not found'}, EXPECTED), 'PROVIDER_OBJECT_ABSENCE_REPORTED')

    def test_http404_modern_error(self):
        self.assertEqual(tool.classify_after_delete(404, {'code': 'NoSuchKey', 'message': 'Object not found'}, EXPECTED), 'PROVIDER_OBJECT_ABSENCE_REPORTED')

    def test_http400_modern_error(self):
        self.assertEqual(tool.classify_after_delete(400, {'code': 'NoSuchKey', 'statusCode': 404}, EXPECTED), 'PROVIDER_OBJECT_ABSENCE_REPORTED')

    def test_generic400_is_uncertain(self):
        self.assertEqual(tool.classify_after_delete(400, {'message': 'Bad Request'}, EXPECTED), 'UNCERTAIN_AFTER_DELETE')

    def test_bare404_is_uncertain(self):
        self.assertEqual(tool.classify_after_delete(404, None, EXPECTED), 'UNCERTAIN_AFTER_DELETE')

    def test_denied_is_not_absent(self):
        self.assertEqual(tool.classify_after_delete(400, {'statusCode': '403', 'error': 'Unauthorized'}, EXPECTED), 'UNCERTAIN_AFTER_DELETE')

    def test_missing_bucket_is_not_missing_object(self):
        self.assertEqual(tool.classify_after_delete(404, {'code': 'NoSuchBucket', 'message': 'Bucket not found'}, EXPECTED), 'UNCERTAIN_AFTER_DELETE')

    def test_contradictory_provider_error_is_uncertain(self):
        self.assertEqual(tool.classify_after_delete(400, {'code': 'NoSuchKey', 'statusCode': '403'}, EXPECTED), 'UNCERTAIN_AFTER_DELETE')

    def test_contradictory_error_type_is_uncertain(self):
        self.assertEqual(tool.classify_after_delete(400, {'code': 'NoSuchKey', 'error': 'Unauthorized'}, EXPECTED), 'UNCERTAIN_AFTER_DELETE')

    def test_generic_legacy_not_found_is_uncertain(self):
        self.assertEqual(tool.classify_after_delete(400, {'statusCode': 404, 'error': 'not_found'}, EXPECTED), 'UNCERTAIN_AFTER_DELETE')

    def test_original_still_present(self):
        self.assertEqual(tool.classify_after_delete(200, {'id': EXPECTED[0], 'version': EXPECTED[1], 'size': 12}, EXPECTED), 'EXPECTED_OBJECT_STILL_PRESENT')

    def test_replacement_not_redeleted(self):
        self.assertEqual(tool.classify_after_delete(200, {'id': 'new-id', 'version': 'new-version', 'size': 12}, EXPECTED), 'REPLACEMENT_OR_INVALID_INFO')

    def test_error_body_is_parsed(self):
        body = {'statusCode': '404', 'error': 'not_found', 'message': 'Object not found'}
        error = urllib.error.HTTPError('https://example.supabase.co', 400, 'Bad Request', {}, io.BytesIO(json.dumps(body).encode()))
        with patch.object(tool.urllib.request, 'urlopen', side_effect=error):
            self.assertEqual(tool.api_request('https://example.supabase.co', 'never-logged', 'GET', 'object/info/order-files/path'), (400, body))
        self.assertTrue(error.closed)

    def test_log_summary_drops_arbitrary_error_values(self):
        summary = tool.provider_summary({'error': 'Bearer SECRET', 'message': 'SECRET', 'originalError': {'headers': 'SECRET'}})
        self.assertNotIn('SECRET', json.dumps(summary))

    def run_tool(self, verify=False, ambiguous=False):
        # Exercise the real CSV parser/selection/control flow in memory. No
        # native credential, network request or Windows temporary-directory ACL.
        csv_path = path.with_name('synthetic-not-created.csv')
        now = dt.datetime.now(dt.timezone.utc).isoformat()
        row = dict(zip(tool.FIELDS, ['object-id', 'accepted-version', 'registered/customer/draft/1', '12', 'file', 'draft', 'expired', now]))
        contents = io.StringIO()
        writer = csv.DictWriter(contents, tool.FIELDS); writer.writeheader(); writer.writerow(row)
        writer.writerow({**row, 'object_path': 'registered/other/draft/1', 'storage_id': 'other'})
        args = ['fixed', '--csv', str(csv_path), '--url', 'https://example.supabase.co', '--object-path', row['object_path'], '--storage-id', row['storage_id'], '--storage-version', row['storage_version'], '--verify-only' if verify else '--execute']
        replies = [(400, {'code': 'NoSuchKey', 'statusCode': '404'})] if verify else [
            (200, {'id': 'object-id', 'version': 'accepted-version', 'size': 12}),
            RuntimeError('transport') if ambiguous else (200, {}),
            (400, {'statusCode': '404', 'error': 'not_found', 'message': 'Object not found'})]
        with patch.object(sys, 'argv', args), patch.dict(tool.os.environ, {'SWIFTPRESS_CLEANUP_SERVICE_KEY': 'x' * 64}), patch.object(tool, 'api_request', side_effect=replies) as request, patch.object(tool.pathlib.Path, 'is_file', return_value=True), patch.object(tool.pathlib.Path, 'open', side_effect=lambda *a, **k: io.StringIO(contents.getvalue())), patch.object(tool, 'log'), contextlib.redirect_stdout(io.StringIO()):
            if ambiguous:
                with self.assertRaisesRegex(RuntimeError, 'Ambiguous Storage DELETE'):
                    tool.main()
            else:
                tool.main()
        return request.call_args_list

    def test_single_selection_preserves_exact_version_payload_and_ignores_other_rows(self):
        calls = self.run_tool()
        self.assertEqual([call.args[2] for call in calls], ['GET', 'DELETE', 'GET'])
        self.assertEqual(calls[1].args[4], {'prefixes': [{'path': 'registered/customer/draft/1', 'versionId': 'accepted-version'}]})

    def test_verify_only_never_deletes_already_absent_object(self):
        self.assertEqual([call.args[2] for call in self.run_tool(verify=True)], ['GET'])

    def test_transport_ambiguity_stops_without_retry_or_second_object(self):
        self.assertEqual([call.args[2] for call in self.run_tool(ambiguous=True)], ['GET', 'DELETE'])


if __name__ == '__main__':
    unittest.main()
