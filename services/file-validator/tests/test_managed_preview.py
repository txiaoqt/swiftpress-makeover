"""Native gateway/validator contract tests with fake RPCs, not Storage proof."""
from dataclasses import replace
from types import SimpleNamespace
from uuid import UUID

import pytest

from app.exclusive_writer import WriteAdmission
from app.managed_preview import managed_preview_matches
from app.settings import Settings
from app.supabase_gateway import GatewayUnavailable, SupabaseGateway

SUBMISSION = UUID('00000000-0000-4000-8000-000000000501')
FILE = UUID('00000000-0000-4000-8000-000000000502')
ATTEMPT = UUID('00000000-0000-4000-8000-000000000503')
OTHER = UUID('00000000-0000-4000-8000-000000000504')
PATH = f'validation-previews/registered/{SUBMISSION}/{FILE}/{ATTEMPT}.pdf'


@pytest.mark.parametrize('path', [None, {}, '', PATH + '/extra', PATH + '?x=1',
    PATH.replace(str(FILE), str(OTHER)), PATH.replace(str(ATTEMPT), str(UUID(int=1))),
    PATH.replace(str(SUBMISSION), '../elsewhere')])
def test_malformed_or_foreign_preview_identity_rejected(path):
    assert not managed_preview_matches(path, FILE, SUBMISSION)


def test_exact_preview_identity_and_submission_required():
    assert managed_preview_matches(PATH, FILE, SUBMISSION, ATTEMPT)
    assert not managed_preview_matches(PATH, FILE, OTHER)
    assert not managed_preview_matches(PATH, FILE, SUBMISSION, OTHER)


def gateway(result):
    class Client:
        def rpc(self, name, args):
            return SimpleNamespace(execute=lambda: SimpleNamespace(data=result))
    settings = Settings.model_validate(dict(SUPABASE_URL='http://127.0.0.1:9',
        SUPABASE_SERVICE_ROLE_KEY='synthetic-nonprivileged',
        SWIFTPRESS_VALIDATOR_SHARED_SECRET='synthetic-test-secret',
        LIBREOFFICE_BINARY='/usr/bin/libreoffice', SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED=True))
    return SupabaseGateway(settings, Client())


def issued():
    return dict(protocol=1, attempt_id=str(ATTEMPT), ticket='a' * 64, path=PATH)


@pytest.mark.parametrize('patch', [dict(protocol=True), dict(ticket='bad'),
    dict(path=PATH.replace(str(FILE), str(OTHER))), dict(extra=True), dict(attempt_id=str(OTHER))])
def test_bad_issuance_never_claims_or_dispatches(monkeypatch, patch):
    row=issued();row.update(patch);g=gateway(row)
    def forbidden(*args):
        raise AssertionError('Malformed issuance must not claim or dispatch')
    monkeypatch.setattr(g, 'claim_managed_write', forbidden)
    monkeypatch.setattr('app.supabase_gateway.execute_once', forbidden)
    with pytest.raises(GatewayUnavailable):
        g.upload_managed_preview(FILE, b'content')


@pytest.mark.parametrize('patch', [dict(path=PATH.replace(str(SUBMISSION), str(OTHER))),
    dict(path=f'registered/{SUBMISSION}/{FILE}/1/{ATTEMPT}'),
    dict(size_bytes=8), dict(mime_type='image/png')])
def test_generic_claim_must_match_preview_declaration_before_dispatch(monkeypatch, patch):
    g=gateway(issued())
    admission=replace(WriteAdmission(ATTEMPT, OTHER, 'order-files', PATH, 7, 'application/pdf'), **patch)
    monkeypatch.setattr(g, 'claim_managed_write', lambda *args: admission)
    def forbidden(*args):
        raise AssertionError('Mismatched claim must not dispatch')
    monkeypatch.setattr('app.supabase_gateway.execute_once', forbidden)
    with pytest.raises(GatewayUnavailable):
        g.upload_managed_preview(FILE, b'content')


def test_bound_preview_dispatches_once(monkeypatch):
    g=gateway(issued());calls=[]
    admission=WriteAdmission(ATTEMPT, OTHER, 'order-files', PATH, 7, 'application/pdf')
    monkeypatch.setattr(g, 'claim_managed_write', lambda *args: admission)
    monkeypatch.setattr('app.supabase_gateway.execute_once',
        lambda a, source, *_: calls.append((a.path, source.read())))
    assert g.upload_managed_preview(FILE, b'content') == PATH
    assert calls == [(PATH, b'content')]


@pytest.mark.parametrize('value', ['', {}, PATH.replace(str(FILE), str(OTHER))])
def test_bad_recovery_mapping_is_not_a_missing_preview(value):
    with pytest.raises(GatewayUnavailable):
        gateway(value).find_managed_preview(FILE)


def test_recovery_distinguishes_absent_from_valid_mapping():
    assert gateway(None).find_managed_preview(FILE) is None
    assert gateway(PATH).find_managed_preview(FILE) == PATH
