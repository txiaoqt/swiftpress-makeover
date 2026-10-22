"""One admitted execution, one immutable path, one outbound Storage request.

No retry, signed URL, browser Storage credential, or timeout-based finality.
This module records observations only; it does not authorize physical cleanup.
"""
from __future__ import annotations

import http.client
import json
import re
import time
from dataclasses import dataclass
from typing import BinaryIO, Protocol
from urllib.parse import quote, urlsplit
from uuid import UUID


class WriterUnavailable(RuntimeError):
    pass


@dataclass(frozen=True)
class WriteAdmission:
    attempt_id: UUID
    generation: UUID
    bucket: str
    path: str
    size_bytes: int
    mime_type: str

    @classmethod
    def parse(cls, value: object, attempt_id: UUID) -> "WriteAdmission":
        keys = {"protocol", "attempt_id", "generation", "bucket", "path", "size_bytes", "mime_type"}
        if not isinstance(value, dict) or set(value) != keys or value["protocol"] != 1:
            raise WriterUnavailable("Invalid writer admission")
        try:
            admitted_id = UUID(value["attempt_id"])
            generation = UUID(value["generation"])
        except (ValueError, TypeError, AttributeError) as error:
            raise WriterUnavailable("Invalid writer identity") from error
        path = value["path"]
        if admitted_id != attempt_id or value["bucket"] != "order-files" or not isinstance(path, str):
            raise WriterUnavailable("Invalid writer identity")
        parts = path.split("/")
        preview = len(parts) == 5 and parts[:2] == ["validation-previews", "registered"] and parts[4] == f"{attempt_id}.pdf"
        # Manual originals use the authoritative branch UUID, never a fabricated
        # customer or Guest identity. Admission remains a protected RPC decision.
        original = len(parts) == 5 and parts[0] in {"registered", "walk-in", "manual"} and parts[4] == str(attempt_id)
        if not original and not preview:
            raise WriterUnavailable("Invalid immutable writer path")
        try:
            UUID(parts[3] if preview else parts[1])
            UUID(parts[2])
        except ValueError as error:
            raise WriterUnavailable("Invalid immutable writer path") from error
        if not preview and not re.fullmatch(r"[1-9][0-9]*", parts[3]):
            raise WriterUnavailable("Invalid logical file sequence")
        size = value["size_bytes"]
        mime = value["mime_type"]
        if type(size) is not int or size < 1 or not isinstance(mime, str) or not re.fullmatch(r"[a-z0-9.+-]+/[a-z0-9.+-]+", mime):
            raise WriterUnavailable("Invalid writer declaration")
        return cls(attempt_id, generation, "order-files", path, size, mime)


class WriterGateway(Protocol):
    def start_managed_write(self, admission: WriteAdmission) -> None: ...
    def observe_managed_write(self, admission: WriteAdmission, outcome: str, object_id: UUID | None = None) -> None: ...
    def renew_managed_write_presence(self, admission: WriteAdmission) -> None: ...


class StorageTransport(Protocol):
    def upload_once(self, admission: WriteAdmission, source: BinaryIO) -> UUID: ...


class SingleRequestStorage:
    """Explicit stdlib HTTP transport: no SDK retry/redirect/replay behavior."""

    def __init__(self, base_url: str, service_key: str) -> None:
        parsed = urlsplit(base_url)
        local = parsed.hostname in {"localhost", "127.0.0.1", "::1", "kong"}
        if parsed.scheme != "https" and not (local and parsed.scheme == "http"):
            raise WriterUnavailable("Storage origin must use HTTPS")
        if not parsed.hostname or parsed.username or parsed.password or parsed.query or parsed.fragment or parsed.path not in {"", "/"}:
            raise WriterUnavailable("Invalid Storage origin")
        self._origin = parsed
        self._key = service_key

    def upload_once(self, admission: WriteAdmission, source: BinaryIO) -> UUID:
        origin = self._origin
        connection_type = http.client.HTTPSConnection if origin.scheme == "https" else http.client.HTTPConnection
        # Socket inactivity timeout, NOT a retention/finality deadline.
        connection = connection_type(origin.hostname, origin.port, timeout=60)
        try:
            source.seek(0)
            connection.request("POST", "/storage/v1/object/order-files/" + quote(admission.path, safe="/"), body=source, headers={
                "Authorization": "Bearer " + self._key, "apikey": self._key,
                "Content-Type": admission.mime_type, "Content-Length": str(admission.size_bytes), "x-upsert": "false",
            })
            response = connection.getresponse()
            payload = response.read(4097)
            if response.status not in {200, 201} or len(payload) > 4096:
                raise WriterUnavailable("Storage acceptance unavailable")
            result = json.loads(payload)
            if not isinstance(result, dict) or result.get("Key") != "order-files/" + admission.path:
                raise WriterUnavailable("Storage receipt path mismatch")
            return UUID(result["Id"])
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError) as error:
            raise WriterUnavailable("Storage write outcome uncertain") from error
        finally:
            connection.close()


def execute_once(admission: WriteAdmission, source: BinaryIO, gateway: WriterGateway, storage: StorageTransport) -> None:
    """Never repeat a request after ambiguous DB/Storage acknowledgements."""
    try:
        gateway.start_managed_write(admission)
        class ActiveSource:
            def __init__(self): self.last_presence = time.monotonic()
            def seek(self, *args): return source.seek(*args)
            def tell(self): return source.tell()
            def read(self, size=-1):
                content = source.read(size)
                now = time.monotonic()
                if content and now-self.last_presence >= 240:
                    gateway.renew_managed_write_presence(admission)
                    self.last_presence = now
                return content
        object_id = storage.upload_once(admission, ActiveSource())
        gateway.observe_managed_write(admission, "accepted", object_id)
    except Exception as error:
        try:
            gateway.observe_managed_write(admission, "uncertain")
        except Exception:
            pass  # Durable receiving/storage_started state still prevents reuse.
        raise WriterUnavailable("Managed write unavailable; retain attempt") from error
