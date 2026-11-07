from __future__ import annotations

from typing import Self

from pydantic import AnyHttpUrl, Field, SecretStr, field_validator, model_validator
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
    swiftpress_afa_bus_namespace: str | None = Field(default=None, validation_alias="SWIFTPRESS_AFA_BUS_NAMESPACE")
    swiftpress_afa_bus_identity_client_id: str | None = Field(default=None, validation_alias="SWIFTPRESS_AFA_BUS_IDENTITY_CLIENT_ID")
    swiftpress_afa_bus_connection_string: SecretStr | None = Field(default=None, validation_alias="SWIFTPRESS_AFA_BUS_CONNECTION_STRING")
    swiftpress_afa_bus_interactive_queue: str = Field(default="afa-interactive", min_length=1, validation_alias="SWIFTPRESS_AFA_BUS_INTERACTIVE_QUEUE")
    swiftpress_afa_bus_general_queue: str = Field(default="afa-general", min_length=1, validation_alias="SWIFTPRESS_AFA_BUS_GENERAL_QUEUE")
    swiftpress_afa_max_active_analyses: int = Field(
        default=1,
        ge=1,
        le=32,
        validation_alias="SWIFTPRESS_AFA_MAX_ACTIVE_ANALYSES",
    )
    swiftpress_afa_max_active_book_binding_analyses: int = Field(
        default=4,
        ge=1,
        le=32,
        validation_alias="SWIFTPRESS_AFA_MAX_ACTIVE_BOOK_BINDING_ANALYSES",
    )
    swiftpress_afa_poll_interval_seconds: float = Field(
        default=2.0,
        ge=0.25,
        le=60.0,
        validation_alias="SWIFTPRESS_AFA_POLL_INTERVAL_SECONDS",
    )
    swiftpress_afa_lease_seconds: int = Field(
        default=120,
        ge=30,
        le=3600,
        validation_alias="SWIFTPRESS_AFA_LEASE_SECONDS",
    )
    swiftpress_afa_idle_max_seconds: float = Field(
        default=30.0, ge=0.25, le=60.0,
        validation_alias="SWIFTPRESS_AFA_IDLE_MAX_SECONDS",
    )
    swiftpress_afa_recovery_seconds: float = Field(
        default=60.0, ge=10.0, le=120.0,
        validation_alias="SWIFTPRESS_AFA_RECOVERY_SECONDS",
    )
    swiftpress_afa_heartbeat_seconds: int = Field(
        default=30,
        ge=5,
        le=1200,
        validation_alias="SWIFTPRESS_AFA_HEARTBEAT_SECONDS",
    )
    swiftpress_afa_max_attempts: int = Field(
        default=3,
        ge=1,
        le=10,
        validation_alias="SWIFTPRESS_AFA_MAX_ATTEMPTS",
    )
    swiftpress_afa_interactive_max_pages: int = Field(
        default=10,
        ge=1,
        le=100,
        validation_alias="SWIFTPRESS_AFA_INTERACTIVE_MAX_PAGES",
    )
    swiftpress_afa_interactive_max_bytes: int = Field(
        default=10_485_760,
        ge=1,
        le=104_857_600,
        validation_alias="SWIFTPRESS_AFA_INTERACTIVE_MAX_BYTES",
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

    @model_validator(mode="after")
    def validate_bus_routing(self) -> Self:
        if self.swiftpress_afa_bus_interactive_queue == self.swiftpress_afa_bus_general_queue:
            raise ValueError("Interactive and General require distinct Service Bus queues")
        if self.swiftpress_afa_bus_connection_string is not None and not self.swiftpress_afa_bus_connection_string.get_secret_value().strip():
            raise ValueError("Service Bus connection string is blank")
        return self

    @model_validator(mode="after")
    def validate_lease_heartbeat_ratio(self) -> Self:
        if self.swiftpress_afa_heartbeat_seconds * 3 > self.swiftpress_afa_lease_seconds:
            raise ValueError("analysis lease must be at least three heartbeat intervals")
        return self
