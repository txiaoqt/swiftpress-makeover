from __future__ import annotations

import pytest
from pydantic import ValidationError

from app.settings import Settings


def values() -> dict[str, str]:
    return {
        "SUPABASE_URL": "http://127.0.0.1:54321",
        "SUPABASE_SERVICE_ROLE_KEY": "server-only-key",
        "SWIFTPRESS_AFA_SHARED_SECRET": "dedicated-afa-secret",
        "SWIFTPRESS_AFA_ENGINE_VERSION": "afa-book-binding-v1",
    }


@pytest.mark.parametrize("missing", list(values()))
def test_every_configuration_value_is_required(
    missing: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    configured = values()
    configured.pop(missing)
    monkeypatch.delenv(missing, raising=False)
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)


@pytest.mark.parametrize(
    "field",
    ["SUPABASE_SERVICE_ROLE_KEY", "SWIFTPRESS_AFA_SHARED_SECRET"],
)
def test_blank_secrets_are_rejected(field: str) -> None:
    configured = values()
    configured[field] = "   "
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)


@pytest.mark.parametrize("url", ["not-a-url", "ftp://example.com", "example.com"])
def test_malformed_or_non_http_supabase_url_is_rejected(url: str) -> None:
    configured = values()
    configured["SUPABASE_URL"] = url
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)


@pytest.mark.parametrize("version", ["", "   ", "bad\nversion", "x" * 256])
def test_blank_or_unsafe_engine_version_is_rejected(version: str) -> None:
    configured = values()
    configured["SWIFTPRESS_AFA_ENGINE_VERSION"] = version
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)


def test_valid_engine_version_is_trimmed_and_server_only() -> None:
    configured = values()
    configured["SWIFTPRESS_AFA_ENGINE_VERSION"] = "  analyzer-v2  "
    subject = Settings.model_validate(configured)
    assert subject.swiftpress_afa_engine_version == "analyzer-v2"
    assert not any(name.startswith("next_public") for name in Settings.model_fields)


def test_active_analysis_limit_defaults_to_one() -> None:
    subject = Settings.model_validate(values())
    assert subject.swiftpress_afa_max_active_analyses == 1
    assert subject.swiftpress_afa_max_active_book_binding_analyses == 4
    assert subject.swiftpress_afa_poll_interval_seconds == 2
    assert subject.swiftpress_afa_lease_seconds == 120
    assert subject.swiftpress_afa_heartbeat_seconds == 30
    assert subject.swiftpress_afa_max_attempts == 3
    assert subject.swiftpress_afa_interactive_max_pages == 10
    assert subject.swiftpress_afa_interactive_max_bytes == 10_485_760


@pytest.mark.parametrize("limit", ["0", "-1", "1.5", "many"])
def test_active_analysis_limit_rejects_nonpositive_or_noninteger_values(
    limit: str,
) -> None:
    configured = values()
    configured["SWIFTPRESS_AFA_MAX_ACTIVE_ANALYSES"] = limit
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)


def test_active_analysis_limit_accepts_positive_integer_configuration() -> None:
    configured = values()
    configured["SWIFTPRESS_AFA_MAX_ACTIVE_ANALYSES"] = "2"
    subject = Settings.model_validate(configured)
    assert subject.swiftpress_afa_max_active_analyses == 2


def test_lease_requires_three_heartbeat_intervals() -> None:
    configured = values()
    configured["SWIFTPRESS_AFA_LEASE_SECONDS"] = "60"
    configured["SWIFTPRESS_AFA_HEARTBEAT_SECONDS"] = "30"
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)


@pytest.mark.parametrize(
    ("name", "value"),
    [
        ("SWIFTPRESS_AFA_INTERACTIVE_MAX_PAGES", "0"),
        ("SWIFTPRESS_AFA_INTERACTIVE_MAX_PAGES", "101"),
        ("SWIFTPRESS_AFA_INTERACTIVE_MAX_BYTES", "0"),
        ("SWIFTPRESS_AFA_INTERACTIVE_MAX_BYTES", "104857601"),
    ],
)
def test_interactive_lane_thresholds_are_bounded(name: str, value: str) -> None:
    configured = values()
    configured[name] = value
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)


def test_settings_do_not_read_an_env_file() -> None:
    assert Settings.model_config["env_file"] is None


@pytest.mark.parametrize(('field','value'), [
    ('SWIFTPRESS_AFA_IDLE_MAX_SECONDS','0'),
    ('SWIFTPRESS_AFA_IDLE_MAX_SECONDS','61'),
    ('SWIFTPRESS_AFA_RECOVERY_SECONDS','9'),
    ('SWIFTPRESS_AFA_RECOVERY_SECONDS','121'),
])
def test_idle_and_recovery_latency_bounds_are_validated(field, value):
    configured = values()
    configured[field] = value
    with pytest.raises(ValidationError):
        Settings.model_validate(configured)
