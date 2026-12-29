from __future__ import annotations

from dataclasses import dataclass
import io
import re
from datetime import datetime
from enum import StrEnum
from typing import Any
from uuid import UUID

import httpx
from supabase import Client, ClientOptions, create_client
from postgrest.exceptions import APIError

from .models import CanonicalArtifactState, Completion, ValidationContext
from .settings import Settings
from .exclusive_writer import WriteAdmission, SingleRequestStorage, execute_once
from .managed_preview import managed_preview_matches


class GatewayUnavailable(RuntimeError):
    """A trusted dependency did not produce a safe authoritative answer."""


class WriterAdmissionBusy(GatewayUnavailable):
    """Postgres explicitly rolled back a pre-write claim; no writer was acquired."""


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


def _provider_options() -> ClientOptions:
    # Retry only TCP/TLS establishment. Never replay a sent RPC or Storage write.
    # Use the same pool across PostgREST and Storage for this service process.
    def set_deadline(request: httpx.Request) -> None:
        seconds = 120 if request.url.path.startswith("/storage/v1/") else 15
        request.extensions["timeout"] = httpx.Timeout(seconds, connect=1.5).as_dict()

    transport = httpx.HTTPTransport(
        http2=True, retries=3, limits=httpx.Limits(keepalive_expiry=60),
    )
    return ClientOptions(
        auto_refresh_token=False, persist_session=False,
        httpx_client=httpx.Client(
            transport=transport, event_hooks={"request": [set_deadline]},
        ),
    )


class SupabaseGateway:
    """The sole service-role boundary for database RPCs and private Storage."""

    def __init__(self, settings: Settings, client: Client | None = None) -> None:
        self._track_draft_writes = settings.abandoned_draft_write_tracking
        self._exclusive_writer = settings.exclusive_draft_writer_enabled
        self._writer_settings = settings
        self._client = client or create_client(
            settings.supabase_url,
            settings.supabase_service_role_key.get_secret_value(),
            options=_provider_options(),
        )

    def check_readiness(self) -> None:
        """Read-only provider checks, distinct from process liveness."""
        try:
            try:
                self._client.rpc("get_registered_customer_file_validation_context", {"p_file_id": "00000000-0000-4000-8000-000000000000"}).execute()
            except Exception as error:
                # Missing identity proves the existing protected DB route answered;
                # missing function, permission and transport failures do not.
                if _error_code(error) != "P0002":
                    raise
            bucket = self._client.storage.get_bucket("order-files")
            if getattr(bucket, "id", None) != "order-files" or getattr(bucket, "public", None) is not False:
                raise GatewayUnavailable("private storage contract unavailable")
        except Exception as error:
            raise GatewayUnavailable("provider readiness unavailable") from error

    def claim_managed_write(self, attempt_id: UUID, ticket: str) -> WriteAdmission:
        try:
            data = self._client.rpc("claim_managed_draft_write", {"p_attempt_id": str(attempt_id), "p_ticket": ticket}).execute().data
            return WriteAdmission.parse(data, attempt_id)
        except Exception as error:
            if isinstance(error, APIError) and error.code in {"55P03", "57014"}:
                raise WriterAdmissionBusy("Upload claim rolled back") from None
            raise GatewayUnavailable("Writer admission unavailable") from error

    def start_managed_write(self, admission: WriteAdmission) -> None:
        result = self._client.rpc("start_managed_draft_storage_write", {
            "p_attempt_id": str(admission.attempt_id), "p_generation": str(admission.generation),
        }).execute().data
        if result is not True:
            raise GatewayUnavailable("Storage writer admission unavailable")

    def renew_managed_write_presence(self, admission: WriteAdmission) -> None:
        result = self._client.rpc("renew_managed_draft_writer_presence", {
            "p_attempt_id": str(admission.attempt_id), "p_generation": str(admission.generation),
        }).execute().data
        if result is not True:
            raise GatewayUnavailable("Writer presence unavailable")

    def observe_managed_write(self, admission: WriteAdmission, outcome: str, object_id: UUID | None = None) -> None:
        result = self._client.rpc("observe_managed_draft_write", {
            "p_attempt_id": str(admission.attempt_id), "p_generation": str(admission.generation),
            "p_outcome": outcome, "p_storage_object_id": str(object_id) if object_id else None,
        }).execute().data
        if result is not True:
            raise GatewayUnavailable("Writer observation unavailable")

    def find_managed_preview(self, file_id: UUID) -> str | None:
        try:
            result = self._client.rpc("find_managed_draft_preview", {"p_file_id": str(file_id)}).execute().data
            if result is not None and not managed_preview_matches(result, file_id):
                raise GatewayUnavailable("Managed preview mapping invalid")
            return result
        except Exception as error:
            raise GatewayUnavailable("Managed preview recovery unavailable") from error

    def upload_managed_preview(self, file_id: UUID, content: bytes) -> str:
        try:
            if not self._exclusive_writer:
                raise GatewayUnavailable("Managed preview writer disabled")
            issued = self._client.rpc("issue_managed_draft_preview", {"p_file_id": str(file_id), "p_size_bytes": len(content)}).execute().data
            if (not isinstance(issued, dict)
                or set(issued) != {"protocol", "attempt_id", "ticket", "path"}
                or type(issued["protocol"]) is not int or issued["protocol"] != 1
                or not isinstance(issued["ticket"], str)
                or not re.fullmatch(r"[0-9a-f]{64}", issued["ticket"])):
                raise GatewayUnavailable("Managed preview admission invalid")
            attempt_id = UUID(issued["attempt_id"])
            if (str(attempt_id) != issued["attempt_id"]
                or not managed_preview_matches(issued["path"], file_id, attempt_id=attempt_id)):
                raise GatewayUnavailable("Managed preview identity invalid")
            admission = self.claim_managed_write(attempt_id, issued["ticket"])
            # A valid generic admission can still belong to another producer,
            # logical file or declaration. Bind the preview before Storage starts.
            if (admission.path != issued["path"] or admission.size_bytes != len(content)
                or admission.mime_type != "application/pdf"):
                raise GatewayUnavailable("Managed preview declaration changed")
            settings = self._writer_settings
            execute_once(admission, io.BytesIO(content), self,
                         SingleRequestStorage(settings.supabase_url, settings.supabase_service_role_key.get_secret_value()))
            return admission.path
        except Exception as error:
            raise GatewayUnavailable("Managed preview write unavailable") from error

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
            if self._track_draft_writes:
                parts = object_path.split("/")
                if bucket != "order-files" or len(parts) != 4 or parts[:2] != ["validation-previews", "registered"] or not parts[3].endswith(".pdf"):
                    raise GatewayUnavailable("preview admission identity is invalid")
                file_id = UUID(parts[3][:-4])
                admission = self._client.rpc("admit_draft_preview_write", {
                    "p_file_id": str(file_id), "p_object_path": object_path,
                }).execute().data
                if not isinstance(admission, str):
                    raise GatewayUnavailable("preview admission is unavailable")
                UUID(admission)
                # Even a successful upload remains uncertain in the ledger.
                # An acknowledgement is not a reviewed byte-write exclusion.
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
