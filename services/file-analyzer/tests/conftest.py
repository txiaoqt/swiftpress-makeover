from __future__ import annotations

import os

import pytest

os.environ.setdefault("SUPABASE_URL", "http://127.0.0.1:54321")
os.environ.setdefault("SUPABASE_SERVICE_ROLE_KEY", "server-only-test-key")
os.environ.setdefault("SWIFTPRESS_AFA_SHARED_SECRET", "afa-internal-test-secret")
os.environ.setdefault("SWIFTPRESS_AFA_ENGINE_VERSION", "afa-book-binding-test-v1")

from app.settings import Settings  # noqa: E402


@pytest.fixture
def settings() -> Settings:
    return Settings()

