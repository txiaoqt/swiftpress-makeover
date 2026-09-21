from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from enum import StrEnum
from typing import Any
from uuid import UUID

from supabase import Client, create_client

from .models import CanonicalArtifactState, Completion, ValidationContext
from .settings import Settings


class GatewayUnavailable(RuntimeError):
    """A trusted dependency did not produce a safe authoritative answer."""


class PreviewState(StrEnum):
    ABSENT = "absent"
    PRESENT = "present"


@dataclass(frozen=True)
class PreviewLookup:
    state: PreviewState
    content: bytes | None = None


def _is_not_found(error: Exception) -> bool:
    """Recognize only explicit Storage not-found responses; otherwise fail closed."""
    candidates: list[Any] = [
        getattr(error, "status", None),
        getattr(error, "status_code", None),
        getattr(error, "code", None),
    ]
    possible_dicts = [getattr(error, "error", None)]
    if error.args:
        possible_dicts.append(error.args[0])
    for error_dict in possible_dicts:
        if isinstance(error_dict, dict):
            candidates.extend(
                [
                    error_dict.get("status"),
                    error_dict.get("statusCode"),
                    error_dict.get("code"),
                ]
            )
    return any(str(value) in {"404", "NoSuchKey", "not_found"} for value in candidates)


def _error_code(error: Exception) -> str | None:
    candidates: list[Any] = [getattr(error, "code", None)]
    possible_dicts = [getattr(error, "error", None)]
    if error.args:
        possible_dicts.append(error.args[0])
    for value in possible_dicts:
        if isinstance(value, dict):
            candidates.append(value.get("code"))
    return next(
        (str(candidate) for candidate in candidates if candidate is not None),
        None,
    )


class SupabaseGateway:
    """The sole service-role boundary for database RPCs and private Storage."""

    def __init__(self, settings: Settings, client: Client | None = None) -> None:
        self._client = client or create_client(
            settings.supabase_url,
            settings.supabase_service_role_key.get_secret_value(),
        )

    def _execute_actor_fallback(
        self,
        registered_rpc: str,
        guest_rpc: str,
        parameters: dict[str, object],
    ) -> Any:
        try:
            return self._client.rpc(registered_rpc, parameters).execute().data
        except Exception as error:
            if _error_code(error) != "P0002":
                raise GatewayUnavailable(f"{registered_rpc} is unavailable") from error
        try:
            return self._client.rpc(guest_rpc, parameters).execute().data
        except Exception as error:
            raise GatewayUnavailable(f"{guest_rpc} is unavailable") from error

    def get_validation_context(self, file_id: UUID) -> ValidationContext:
        try:
            data = self._execute_actor_fallback(
                "get_registered_customer_file_validation_context",
                "get_guest_file_validation_context",
                {"p_file_id": str(file_id)},
            )
            return ValidationContext.model_validate(data)
        except Exception as error:
            raise GatewayUnavailable("validation context is unavailable") from error

    def download_original(self, bucket: str, object_path: str) -> bytes:
        try:
            content = self._client.storage.from_(bucket).download(object_path)
        except Exception as error:
            raise GatewayUnavailable("original file download is unavailable") from error
        if not isinstance(content, bytes):
            raise GatewayUnavailable("original file download returned an invalid response")
        return content

    def get_canonical_artifact_state(self, file_id: UUID) -> CanonicalArtifactState:
        try:
            data = self._execute_actor_fallback(
                "get_registered_customer_canonical_artifact_state",
                "get_guest_canonical_artifact_state",
                {"p_file_id": str(file_id)},
            )
            return CanonicalArtifactState.model_validate(data)
        except Exception as error:
            raise GatewayUnavailable("canonical artifact state is unavailable") from error

    def lookup_preview(self, bucket: str, object_path: str) -> PreviewLookup:
        try:
            content = self._client.storage.from_(bucket).download(object_path)
        except Exception as error:
            if _is_not_found(error):
                return PreviewLookup(PreviewState.ABSENT)
            raise GatewayUnavailable("preview lookup is unavailable") from error
        if not isinstance(content, bytes):
            raise GatewayUnavailable("preview lookup returned an invalid response")
        return PreviewLookup(PreviewState.PRESENT, content)

    def upload_preview(self, bucket: str, object_path: str, content: bytes) -> None:
        try:
            self._client.storage.from_(bucket).upload(
                path=object_path,
                file=content,
                file_options={
                    "content-type": "application/pdf",
                    "upsert": "false",
                },
            )
        except Exception as error:
            raise GatewayUnavailable("preview upload is unavailable") from error

    def complete_validation(self, completion: Completion) -> None:
        generated_at: datetime | None = completion.preview_generated_at
        parameters = {
            "p_file_id": str(completion.file_id),
            "p_expected_original_object_path": completion.expected_original_object_path,
            "p_validation_status": completion.validation_status.value,
            "p_sha256_hex": completion.sha256_hex,
            "p_page_count": completion.page_count,
            "p_validation_message": completion.validation_message,
            "p_preview_bucket": completion.preview_bucket,
            "p_preview_object_path": completion.preview_object_path,
            "p_preview_generated_at": generated_at.isoformat() if generated_at else None,
        }
        try:
            self._execute_actor_fallback(
                "complete_registered_customer_file_validation",
                "complete_guest_file_validation",
                parameters,
            )
        except Exception as error:
            raise GatewayUnavailable("validation completion is unavailable") from error

    def record_canonical_artifact(
        self,
        file_id: UUID,
        expected_original_object_path: str,
        canonical_sha256_hex: str,
    ) -> None:
        parameters = {
            "p_file_id": str(file_id),
            "p_expected_original_object_path": expected_original_object_path,
            "p_canonical_sha256_hex": canonical_sha256_hex,
        }
        try:
            self._execute_actor_fallback(
                "record_registered_customer_canonical_artifact",
                "record_guest_canonical_artifact",
                parameters,
            )
        except Exception as error:
            raise GatewayUnavailable("canonical artifact completion is unavailable") from error

    def record_tarpaulin_layout_revision(
        self,
        *,
        order_id: UUID,
        uploaded_by: UUID,
        expected_version: int,
        file_name: str,
        object_path: str,
        mime_type: str,
        size_bytes: int,
        sha256_hex: str,
    ) -> int:
        try:
            response = self._client.rpc(
                "record_tarpaulin_layout_revision",
                {
                    "p_order_id": str(order_id),
                    "p_uploaded_by": str(uploaded_by),
                    "p_expected_version": expected_version,
                    "p_file_name": file_name,
                    "p_object_path": object_path,
                    "p_mime_type": mime_type,
                    "p_size_bytes": size_bytes,
                    "p_sha256_hex": sha256_hex,
                },
            ).execute()
            version = response.data.get("version") if isinstance(response.data, dict) else None
            if not isinstance(version, int) or version < 1:
                raise ValueError("revision response is invalid")
            return version
        except Exception as error:
            raise GatewayUnavailable("revision completion is unavailable") from error
