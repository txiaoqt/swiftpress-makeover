from __future__ import annotations

from pydantic import AnyHttpUrl, Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Server-only analyzer configuration."""

    model_config = SettingsConfigDict(
        env_file=None,
        extra="ignore",
        frozen=True,
    )

    supabase_url: AnyHttpUrl = Field(validation_alias="SUPABASE_URL")
    supabase_service_role_key: SecretStr = Field(
        validation_alias="SUPABASE_SERVICE_ROLE_KEY"
    )
    swiftpress_afa_shared_secret: SecretStr = Field(
        validation_alias="SWIFTPRESS_AFA_SHARED_SECRET"
    )
    swiftpress_afa_engine_version: str = Field(
        validation_alias="SWIFTPRESS_AFA_ENGINE_VERSION"
    )

    @field_validator(
        "supabase_service_role_key", "swiftpress_afa_shared_secret"
    )
    @classmethod
    def reject_blank_secret(cls, value: SecretStr) -> SecretStr:
        if not value.get_secret_value().strip():
            raise ValueError("required secret configuration is blank")
        return value

    @field_validator("swiftpress_afa_engine_version")
    @classmethod
    def validate_engine_version(cls, value: str) -> str:
        cleaned = value.strip()
        if (
            not cleaned
            or len(cleaned) > 255
            or any(
                ord(character) < 32 or 127 <= ord(character) <= 159
                for character in cleaned
            )
        ):
            raise ValueError("analysis engine version must be safe and nonblank")
        return cleaned
