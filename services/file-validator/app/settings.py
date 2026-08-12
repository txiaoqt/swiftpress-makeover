from __future__ import annotations

from pydantic import Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Server-only validator configuration."""

    model_config = SettingsConfigDict(
        env_file=None,
        extra="ignore",
        frozen=True,
    )

    supabase_url: str = Field(validation_alias="SUPABASE_URL")
    supabase_service_role_key: SecretStr = Field(
        validation_alias="SUPABASE_SERVICE_ROLE_KEY"
    )
    swiftpress_validator_shared_secret: SecretStr = Field(
        validation_alias="SWIFTPRESS_VALIDATOR_SHARED_SECRET"
    )
    libreoffice_binary: str = Field(validation_alias="LIBREOFFICE_BINARY")

    @field_validator("supabase_url", "libreoffice_binary")
    @classmethod
    def reject_blank_text(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("required configuration is blank")
        return cleaned

    @field_validator(
        "supabase_service_role_key", "swiftpress_validator_shared_secret"
    )
    @classmethod
    def reject_blank_secret(cls, value: SecretStr) -> SecretStr:
        if not value.get_secret_value().strip():
            raise ValueError("required secret configuration is blank")
        return value
