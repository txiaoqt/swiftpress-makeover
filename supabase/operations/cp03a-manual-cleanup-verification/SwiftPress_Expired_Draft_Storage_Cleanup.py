#!/usr/bin/env python3
"""One-time bounded live Supabase Storage cleanup of fresh, narrowly-qualified expired Registered files.

Repository correction of the preserved Downloads script. NOT EXECUTION APPROVAL.
Exactly one explicitly selected CSV identity, no retry or unversioned fallback.
Provider-reported absence is not SQL reconciliation or physical-finality proof.
"""
import argparse
import hashlib
import csv
import datetime as dt
import json
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

UTC = dt.timezone.utc
FIELDS = ['storage_id','storage_version','object_path','size_bytes','file_id','submission_id','submission_status','exported_at']

def abort(message):
    raise RuntimeError('STOP: ' + str(message))

def api_request(base, key, method, route, payload=None, timeout=20):
    url = base + '/storage/v1/' + route
    body = None if payload is None else json.dumps(payload, separators=(',', ':')).encode('utf-8')
    req = urllib.request.Request(url, data=body, method=method, headers={
        'Authorization': 'Bearer ' + key,
        'apikey': key,
        'Content-Type': 'application/json',
    })
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read(3_000_000)
            return resp.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as exc:
        # Keep the structured error, not just the outer HTTP status. Storage
        # gateways can return HTTP 400 around a semantic object-not-found error.
        with exc:
            content = exc.read(65537)
        if len(content) > 65536:
            return exc.code, None
        try:
            return exc.code, json.loads(content)
        except (ValueError, UnicodeDecodeError):
            return exc.code, None


def provider_summary(body):
    """Whitelisted error evidence; never persist arbitrary server error bodies."""
    if not isinstance(body, dict):
        return {'structured': False}
    def token(value):
        return value if isinstance(value, str) and re.fullmatch(r'[A-Za-z_]{1,64}', value) else None
    code = body.get('statusCode')
    status = int(str(code)) if re.fullmatch(r'[1-5][0-9]{2}', str(code)) else None
    message = body.get('message')
    return {'structured': True, 'statusCode': status, 'code': token(body.get('code')),
            'error': token(body.get('error')),
            'message': message if message in ('Object not found', 'Bucket not found', 'Access denied') else None,
            'body_sha256': hashlib.sha256(json.dumps(body, sort_keys=True).encode()).hexdigest()}


def classify_after_delete(status, body, expected):
    if status == 200:
        actual = identity(body)
        return 'EXPECTED_OBJECT_STILL_PRESENT' if actual == expected else 'REPLACEMENT_OR_INVALID_INFO'
    p = provider_summary(body)
    # Never accept a generic HTTP 400/404, permission error, missing bucket,
    # malformed body, or a contradictory provider status as object absence.
    if status in (400, 404) and p.get('structured'):
        modern = (p.get('code') == 'NoSuchKey' or p.get('error') == 'NoSuchKey') and p.get('statusCode') in (None, 404) and p.get('error') in (None, 'NoSuchKey', 'not_found')
        legacy = p.get('statusCode') == 404 and p.get('error') == 'not_found' and p.get('message') == 'Object not found' and p.get('code') in (None, 'NoSuchKey')
        if (modern or legacy) and p.get('code') not in ('NoSuchBucket', 'AccessDenied') and p.get('error') not in ('NoSuchBucket', 'AccessDenied'):
            return 'PROVIDER_OBJECT_ABSENCE_REPORTED'
    return 'UNCERTAIN_AFTER_DELETE'

def identity(info):
    if not isinstance(info, dict):
        return None
    size = info.get('size')
    if size is None:
        size = (info.get('metadata') or {}).get('size')
    return str(info.get('id') or ''), str(info.get('version') or ''), str(size) if size is not None else ''

def safe_path(path):
    if not path or '\\' in path or path.startswith('/') or '..' in path.split('/'):
        return False
    return bool(re.fullmatch(r'(registered|validation-previews/registered)/[a-zA-Z0-9_./\-]+', path))

def log(path, record):
    with open(path, 'a', encoding='utf-8') as out:
        out.write(json.dumps(record, sort_keys=True) + '\n')
        out.flush()
        os.fsync(out.fileno())

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--csv', required=True)
    p.add_argument('--url', required=True)
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument('--execute', action='store_true')
    mode.add_argument('--verify-only', action='store_true')
    p.add_argument('--object-path', required=True)
    p.add_argument('--storage-id', required=True)
    p.add_argument('--storage-version', required=True)
    args = p.parse_args()
    url = args.url.strip().rstrip('/')
    if not re.fullmatch(r'https://[a-z0-9-]+\.supabase\.co', url):
        abort('Supply exact HTTPS hosted Supabase project URL (*.supabase.co); never localhost/r3')
    key = os.environ.get('SWIFTPRESS_CLEANUP_SERVICE_KEY', '')
    if not key or len(key) < 40:
        abort('Set SWIFTPRESS_CLEANUP_SERVICE_KEY locally without printing or saving the secret')
    source = pathlib.Path(args.csv).expanduser().resolve()
    if not source.is_file():
        abort('CSV file missing')
    with source.open('r', encoding='utf-8-sig', newline='') as f:
        reader = csv.DictReader(f)
        if not reader.fieldnames or set(reader.fieldnames) != set(FIELDS):
            abort('CSV header mismatch; expected: ' + ','.join(FIELDS))
        rows = list(reader)
    if not (1 <= len(rows) <= 30):
        abort('Expected between 1 and 30 narrowly-qualified objects, not a full bucket export')
    rows = [r for r in rows if r['object_path'] == args.object_path]
    if len(rows) != 1 or rows[0]['storage_id'] != args.storage_id or rows[0]['storage_version'] != args.storage_version:
        abort('Exactly one explicitly selected CSV path/id/version is required; no bulk execution')
    now = dt.datetime.now(UTC)
    seen = set()
    entries = []
    for r in rows:
        path = r['object_path']
        if r['submission_status'] != 'expired':
            abort('CSV contains non-expired submission')
        if not safe_path(path) or path in seen:
            abort('Invalid or duplicated path')
        seen.add(path)
        try:
            exported = dt.datetime.fromisoformat(r['exported_at'].replace('Z', '+00:00'))
            if exported.tzinfo is None:
                abort('CSV exported_at lacks timezone')
            age = (now - exported.astimezone(UTC)).total_seconds()
            nbytes = int(r['size_bytes'])
        except (ValueError, TypeError) as e:
            abort('Invalid CSV timestamp/size: ' + str(e))
        if args.execute and (age < -120 or age > 900):
            abort('CSV is not fresh (must be exported within 15 minutes); rerun the one candidate query')
        if nbytes <= 0 or not r['storage_id'] or not r['storage_version']:
            abort('Missing exact object identity/version/size')
        entries.append((nbytes, r))
    entries.sort(reverse=True, key=lambda t: t[0])
    total = sum(size for size, _ in entries)
    print(f'PINNED BUCKET: order-files | CANDIDATES: {len(rows)} | POSSIBLE MB: {total / 1048576:.2f}')
    if total > 200 * 1048576:
        abort('Candidate volume over 200 MB; unexpected export, no deletion performed')
    logfile = source.with_name('SwiftPress_storage_cleanup_results_' + now.strftime('%Y%m%dT%H%M%SZ') + '.jsonl')
    print('RESULT LOG:', logfile)
    print('READ ONLY: zero DELETE requests.' if args.verify_only else 'ONE selected version-targeted request only; no retries. Atomic provider enforcement is not qualified.')
    removed = 0
    deleted = 0
    for size, r in entries:
        path = r['object_path']
        encoded = '/'.join(urllib.parse.quote(part, safe='') for part in path.split('/'))
        status, body = api_request(url, key, 'GET', 'object/info/order-files/' + encoded)
        if args.verify_only:
            observed = classify_after_delete(status, body, (r['storage_id'], r['storage_version'], str(size)))
            log(logfile, {'path': path, 'version': r['storage_version'], 'mode': 'READ_ONLY',
                          'result': observed, 'http': status, 'provider': provider_summary(body) if status != 200 else None})
            print('READ-ONLY RESULT:', observed, '| SQL reference reconciliation remains separate; no physical-finality claim.')
            if observed != 'PROVIDER_OBJECT_ABSENCE_REPORTED':
                abort('Object is present or outcome uncertain; no DELETE was attempted')
            return
        if status != 200:
            log(logfile, {'path':path,'result':'SKIP_INFO_ERROR','http':status,'provider':provider_summary(body)})
            abort(f'Info check HTTP {status}: stop without retries')
        actual = identity(body)
        expected = (r['storage_id'], r['storage_version'], str(size))
        if actual != expected:
            log(logfile, {'path':path,'result':'SKIPPED_IDENTITY_CHANGED','expected':expected,'observed':actual})
            print('SKIP changed Storage identity/version/size:',path)
            continue
        # Preserve the version-targeted payload. This is not independent proof
        # that the provider atomically enforces the expected version.
        log(logfile, {'path':path,'version':r['storage_version'],'size_bytes':size,'result':'DELETE_INTENT'})
        try:
            status, result = api_request(url, key, 'DELETE', 'object/order-files',
                                         {'prefixes':[{'path':path,'versionId':r['storage_version']}]})
        except Exception as exc:
            log(logfile, {'path':path,'result':'AMBIGUOUS_DELETE_TRANSPORT','error_type':type(exc).__name__})
            abort('Ambiguous Storage DELETE. STOP; do not retry. Review outcome in dashboard.')
        if status < 200 or status >= 300:
            log(logfile, {'path':path,'result':'DELETE_REJECTED','http':status,'provider':provider_summary(result)})
            abort(f'Storage DELETE HTTP {status}; stop without retry or unversioned fallback')
        status2, body2 = api_request(url, key, 'GET', 'object/info/order-files/' + encoded)
        classification = classify_after_delete(status2, body2, expected)
        if classification != 'PROVIDER_OBJECT_ABSENCE_REPORTED':
            log(logfile, {'path':path,'result':classification,'http':status2,'identity':identity(body2) if status2 == 200 else None,
                          'provider':provider_summary(body2) if status2 != 200 else None})
            abort('DELETE returned success but current object still accessible or ambiguous. STOP.')
        removed += size
        deleted += 1
        log(logfile, {'path':path,'version':r['storage_version'],'result':classification,'size_bytes':size,
                      'http':status2,'provider':provider_summary(body2),'sql_reference_reconciliation_required':True,'physical_finality':False})
        print(f'PROVIDER REPORTS {deleted} absent | ~{removed/1048576:.2f} MB declared bytes; SQL reconciliation required')
    print(f'FINISHED: {deleted} provider-reported absence observation(s); no physical-finality proof.')
    print('JSONL AUDIT:', logfile)

if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
