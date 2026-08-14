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


def test_settings_do_not_read_an_env_file() -> None:
    assert Settings.model_config["env_file"] is None
