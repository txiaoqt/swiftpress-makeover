from __future__ import annotations

import logging
import random
import time
from concurrent.futures import ThreadPoolExecutor
from collections.abc import Callable

from typing import Any
from uuid import UUID

from pydantic import TypeAdapter, ValidationError
from httpx import TransportError
import httpx
from supabase import Client, ClientOptions, create_client

from .canonical_artifact import CanonicalArtifactError, resolve_canonical_artifact
from .models import (
    AnalysisArtifact,
    AnalysisState,
    CanonicalArtifactContext,
    ClaimContext,
    ProcessorResult,
    RecoveryResult,
    ReleaseResult,
)
from .settings import Settings


class GatewayUnavailable(RuntimeError):
    """A protected dependency did not produce a safe authoritative answer."""


class AnalysisNotEligible(RuntimeError):
    """The protected database boundary rejected the file or analysis."""


LOGGER = logging.getLogger("swiftpress.file_analyzer.gateway")

_UUID_ADAPTER = TypeAdapter(UUID)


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


def classify_rpc_failure(error: Exception) -> str:
    code = _error_code(error) or ""
    if code == "57014": return "statement_timeout"
    if code == "40001": return "serialization_failure"
    if code == "40P01": return "deadlock"
    if code == "55P03": return "lock_contention"
    if code in {"PGRST202", "42883", "PGRST205"}: return "missing_contract"
    if code in {"28000", "28P01", "PGRST301", "PGRST302"}: return "invalid_session"
    if code == "42501": return "authorization"
    if code.startswith("22"): return "invalid_input"
    if code in {"P0002", "55000", "PT409", "23505", "23514"}: return "business_state"
    if code.startswith("08") or isinstance(error, (TimeoutError, ConnectionError, TransportError)): return "uncertain_transport"
    if code in {"PGRST000", "PGRST001", "PGRST002", "PGRST003"}: return "temporary_unavailability"
    return "unknown_failure"


def transaction_rolled_back(error: Exception | None) -> bool:
    # Only genuine PostgreSQL transaction/statement abort responses. A transport
    # failure, PT409, missing function or malformed reply is never rollback proof.
    return error is not None and _error_code(error) in {"57014", "40001", "40P01", "55P03"}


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
        postgrest_client_timeout=15, storage_client_timeout=120,
        httpx_client=httpx.Client(
            transport=transport, event_hooks={"request": [set_deadline]},
        ),
    )


class SupabaseGateway:
    """Sole service-role boundary for protected RPC state and private artifacts."""

    def __init__(self, settings: Settings, client: Client | None = None) -> None:
        self._client = client or create_client(
            str(settings.supabase_url),
            settings.supabase_service_role_key.get_secret_value(),
            options=_provider_options(),
        )
        self._guest_analysis_ids: set[UUID] = set()
        self._combined_claim_missing_until = 0.0

    def check_readiness(self) -> None:
        """Read-only provider checks, distinct from process liveness."""
        try:
            try:
                self._client.rpc("get_registered_customer_file_analysis_state", {"p_analysis_id": "00000000-0000-4000-8000-000000000000"}).execute()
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

    def _execute(self, name: str, parameters: dict[str, object]) -> Any:
        read_only = name in {
            "get_registered_customer_file_analysis_state", "get_guest_file_analysis_state",
            "get_manual_file_analysis_state", "get_registered_customer_canonical_analysis_artifact",
            "get_guest_canonical_analysis_artifact",
        }
        for attempt in range(2):
            started = time.monotonic()
            try:
                return self._client.rpc(name, parameters).execute().data
            except Exception as error:
                code = _error_code(error)
                category = classify_rpc_failure(error)
                correlation = {}
                for key in ("p_analysis_id", "p_event_id"):
                    try:
                        correlation[key[2:]] = str(UUID(str(parameters.get(key))))
                    except (ValueError, TypeError, AttributeError):
                        pass
                LOGGER.warning("protected analyzer RPC failed", extra={
                    "operation": name, "failure_category": category,
                    "duration_ms": round((time.monotonic() - started) * 1000, 1),
                    "attempt": attempt + 1,
                    **correlation,
                })
                if read_only and attempt == 0 and category in {
                    "statement_timeout", "serialization_failure", "deadlock", "lock_contention",
                    "uncertain_transport", "temporary_unavailability",
                }:
                    time.sleep(random.uniform(0.1, 0.25))
                    continue
                if code == "P0002":
                    raise AnalysisNotEligible("analysis is not eligible") from error
                raise GatewayUnavailable(f"{name} is unavailable") from error

    def queue_analysis(self, file_id: UUID) -> UUID:
        parameters = {"p_file_id": str(file_id)}
        try:
            data = self._execute("queue_registered_customer_file_analysis", parameters)
        except AnalysisNotEligible:
            data = self._execute("queue_guest_file_analysis", parameters)
        try:
            return _UUID_ADAPTER.validate_python(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis queue returned an invalid response") from error

    def get_analysis_state(self, analysis_id: UUID) -> AnalysisState:
        parameters = {"p_analysis_id": str(analysis_id)}
        try:
            data = self._execute("get_registered_customer_file_analysis_state", parameters)
        except AnalysisNotEligible:
            try:
                data = self._execute("get_guest_file_analysis_state", parameters)
            except AnalysisNotEligible:
                data = self._execute("get_manual_file_analysis_state", parameters)
        try:
            return AnalysisState.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis state returned an invalid response") from error

    def prepare_dispatch(self, file_id: UUID, settings: Settings):
        from .dispatch import DispatchState
        data = self._execute("prepare_file_analysis_dispatch", {
            "p_file_id": str(file_id), "p_engine_version": settings.swiftpress_afa_engine_version,
            "p_max_attempts": settings.swiftpress_afa_max_attempts,
            "p_interactive_max_pages": settings.swiftpress_afa_interactive_max_pages,
            "p_interactive_max_bytes": settings.swiftpress_afa_interactive_max_bytes,
        })
        try:
            state = DispatchState.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("dispatch state returned an invalid response") from error
        if state.file_id != file_id:
            raise GatewayUnavailable("dispatch file identity mismatch")
        return state

    def claim_event(self, event, worker_id: str, settings: Settings):
        data = self._execute("claim_file_analysis_event", {
            "p_analysis_id": str(event.analysis_id), "p_event_id": str(event.event_id),
            "p_worker_id": worker_id, "p_engine_version": settings.swiftpress_afa_engine_version,
            "p_workload_class": event.lane, "p_lease_seconds": settings.swiftpress_afa_lease_seconds,
            "p_max_attempts": settings.swiftpress_afa_max_attempts,
        })
        if (not isinstance(data, dict) or set(data) != {"state", "audience", "claim"}
                or data["state"] not in {"claimed", "busy", "parked", "settled", "invalid"}
                or data["audience"] not in {None, "registered", "guest"}):
            raise GatewayUnavailable("exact analysis claim envelope is invalid")
        if data["state"] != "claimed":
            if data["claim"] is not None or data["audience"] is not None:
                raise GatewayUnavailable("unclaimed analysis contains ownership")
            return data["state"], None
        if data["audience"] not in {"registered", "guest"} or data["claim"] is None:
            raise GatewayUnavailable("exact analysis claim route is invalid")
        context = self._validate_claim(data["claim"], data["audience"] == "guest", worker_id)
        if (context.analysis_id != event.analysis_id or context.worker_id != worker_id
                or context.engine_version != settings.swiftpress_afa_engine_version):
            raise GatewayUnavailable("exact analysis claim identity mismatch")
        return "claimed", context

    def continue_dispatch(self, event, settings: Settings):
        from .dispatch import DispatchState
        data = self._execute("continue_file_analysis_dispatch", {
            "p_analysis_id": str(event.analysis_id), "p_event_id": str(event.event_id),
            "p_engine_version": settings.swiftpress_afa_engine_version,
            "p_max_attempts": settings.swiftpress_afa_max_attempts,
        })
        if data is None:
            return None
        try:
            state = DispatchState.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("continuation state is invalid") from error
        if state.state != "queued" or state.lanes != ["general"]:
            raise GatewayUnavailable("continuation is not an eligible wakeup")
        return state

    def claim_next_analysis(
        self,
        worker_id: str,
        engine_version: str,
        workload_class: str,
        lease_seconds: int,
        max_attempts: int,
        interactive_max_pages: int | None = None,
        interactive_max_bytes: int | None = None,
    ) -> ClaimContext | None:
        parameters: dict[str, object] = {
                "p_worker_id": worker_id,
                "p_engine_version": engine_version,
                "p_workload_class": workload_class,
                "p_lease_seconds": lease_seconds,
                "p_max_attempts": max_attempts,
        }
        if workload_class in {"interactive", "general"}:
            parameters.update(
                {
                    "p_interactive_max_pages": interactive_max_pages,
                    "p_interactive_max_bytes": interactive_max_bytes,
                }
            )
            combined = time.monotonic() >= self._combined_claim_missing_until
            if combined:
                try:
                    envelope = self._execute("claim_next_file_analysis_lane", parameters)
                except GatewayUnavailable as error:
                    # Only an absent function proves no claim occurred. Never
                    # fall back after a timeout, malformed result or lost reply.
                    if _error_code(error.__cause__) not in {"PGRST202", "42883"}:
                        raise
                    self._combined_claim_missing_until = time.monotonic() + 60
                    combined = False
                else:
                    if envelope is None:
                        return None
                    if (not isinstance(envelope, dict)
                        or set(envelope) != {"audience", "claim"}
                        or envelope["audience"] not in {"registered", "guest"}):
                        raise GatewayUnavailable("combined analysis claim response is invalid")
                    data = envelope["claim"]
                    if data is None:
                        raise GatewayUnavailable("combined analysis claim is missing")
                    guest_claim = envelope["audience"] == "guest"
            if not combined:
                data = self._execute(
                    "claim_next_registered_customer_file_analysis_lane",
                    parameters,
                )
                guest_claim = data is None
                if guest_claim:
                    data = self._execute("claim_next_guest_file_analysis_lane", parameters)
        else:
            guest_claim = False
            data = self._execute(
                "claim_next_registered_customer_file_analysis",
                parameters,
            )
        return self._validate_claim(data, guest_claim, worker_id)

    def _validate_claim(self, data, guest_claim: bool, worker_id: str):
        if data is None:
            return None
        try:
            context = ClaimContext.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis claim returned an invalid response") from error
        # Record the route before any post-claim dependency can fail. Release
        # must use the same protected Registered/Guest boundary that claimed it.
        if guest_claim:
            self._guest_analysis_ids.add(context.analysis_id)
        if context.service_code == "colored_print":
            try:
                try:
                    policy = self._client.rpc("get_file_analyzer_colored_commercial_policy", {}).execute().data
                except Exception as error:
                    if _error_code(error) not in {"PGRST202", "42883"}:
                        raise GatewayUnavailable("Colored commercial policy is unavailable") from error
                    policy = None
                else:
                    if not isinstance(policy, str) or policy not in {"colored-v7-mr02-visual-only-bw-text-v1", "colored-v8-mr02-neutral-black-text-v1"}:
                        raise GatewayUnavailable("Colored commercial policy is malformed")
            except GatewayUnavailable:
                self._release_policy_blocked_claim(context, worker_id)
                raise
            context = context.model_copy(update={"colored_commercial_policy": policy})
        return context

    def _release_policy_blocked_claim(
        self, context: ClaimContext, worker_id: str
    ) -> None:
        # One controlled release only; never turn a policy failure into V6 or
        # reclaim here. If ownership/backend confirmation is unavailable, the
        # existing bounded stale-lease recovery remains authoritative.
        released = False
        canceled_submission_id = None
        try:
            if context.worker_id == worker_id:
                release = self.release_analysis(context.analysis_id, worker_id)
                released = release.released
                canceled_submission_id = release.canceled_submission_id
        except (GatewayUnavailable, AnalysisNotEligible):
            pass
        finally:
            # This claim is not being handed to a consumer. Guest routing state
            # must not outlive it, even if the database lease must expire.
            self._guest_analysis_ids.discard(context.analysis_id)
        LOGGER.warning(
            "Colored policy blocked claimed analysis",
            extra={
                "analysis_id": str(context.analysis_id),
                "worker_id": worker_id,
                "released": released,
                "lease_recovery_pending": not released,
            },
        )
        if released and canceled_submission_id is not None:
            try:
                self.finalize_canceled_submission(canceled_submission_id)
            except (GatewayUnavailable, AnalysisNotEligible):
                LOGGER.warning("Canceled policy-blocked analysis cleanup remains pending")

    def renew_analysis_lease(
        self, analysis_id: UUID, worker_id: str, lease_seconds: int
    ) -> bool:
        data = self._execute(
            "renew_registered_customer_file_analysis_lease",
            {
                "p_analysis_id": str(analysis_id),
                "p_worker_id": worker_id,
                "p_lease_seconds": lease_seconds,
            },
        )
        if not isinstance(data, bool):
            raise GatewayUnavailable("analysis lease renewal returned an invalid response")
        return data

    def recover_stale_analyses(self, max_attempts: int) -> RecoveryResult:
        data = self._execute(
            "recover_stale_registered_customer_file_analyses",
            {"p_max_attempts": max_attempts, "p_limit": 25},
        )
        try:
            return RecoveryResult.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis recovery returned an invalid response") from error

    def _artifact_identity(self, context: ClaimContext) -> CanonicalArtifactContext:
        parameters = {"p_analysis_id": str(context.analysis_id)}
        try:
            data = self._execute(
                "get_registered_customer_canonical_analysis_artifact", parameters
            )
        except AnalysisNotEligible:
            data = self._execute("get_guest_canonical_analysis_artifact", parameters)
        try:
            canonical = CanonicalArtifactContext.model_validate(data)
        except ValidationError as error:
            raise AnalysisNotEligible("canonical artifact identity is unavailable") from error
        if canonical.file_id != context.file_id:
            raise AnalysisNotEligible("canonical artifact file identity does not match")
        return canonical

    def download_analysis_artifact(self, context: ClaimContext, *,
                                   before_download: Callable[[], None] | None = None) -> AnalysisArtifact:
        if before_download is None:
            canonical = self._artifact_identity(context)
        else:
            # The claim already belongs to this worker. Only overlap the two
            # protected reads. No Storage request until both checks finish.
            with ThreadPoolExecutor(max_workers=1) as reads:
                identity = reads.submit(self._artifact_identity, context)
                before_download()
                canonical = identity.result()

        try:
            bucket = self._client.storage.from_(canonical.canonical_bucket)
            try:
                content = bucket.download(canonical.canonical_object_path)
            except (httpx.ReadError, httpx.RemoteProtocolError):
                time.sleep(random.uniform(0.1, 0.25))
                content = bucket.download(canonical.canonical_object_path)
        except Exception as error:
            raise GatewayUnavailable("analysis artifact download is unavailable") from error
        if not isinstance(content, bytes):
            raise AnalysisNotEligible("canonical artifact bytes are unavailable")
        try:
            return resolve_canonical_artifact(canonical, content)
        except CanonicalArtifactError as error:
            raise AnalysisNotEligible("canonical artifact integrity check failed") from error

    def complete_analysis(
        self, analysis_id: UUID, worker_id: str, result: ProcessorResult
    ) -> UUID:
        parameters = {
            "p_analysis_id": str(analysis_id),
            "p_worker_id": worker_id,
            "p_total_pages": result.total_pages,
            "p_summary": result.summary,
            "p_page_results": result.page_results,
        }
        try:
            data = self._execute(
                "complete_registered_customer_file_analysis_attempt", parameters
            )
        except AnalysisNotEligible:
            data = self._execute("complete_guest_file_analysis_attempt", parameters)
        try:
            completed_id = _UUID_ADAPTER.validate_python(data)
        except ValidationError as error:
            raise GatewayUnavailable(
                "analysis completion returned an invalid response"
            ) from error
        if completed_id != analysis_id:
            raise GatewayUnavailable("analysis completion identity does not match")
        self._guest_analysis_ids.discard(analysis_id)
        return completed_id

    def fail_analysis(
        self, analysis_id: UUID, worker_id: str, error_code: str, error_message: str
    ) -> UUID:
        data = self._execute(
            "fail_registered_customer_file_analysis_attempt",
            {
                "p_analysis_id": str(analysis_id),
                "p_worker_id": worker_id,
                "p_error_code": error_code,
                "p_error_message": error_message,
            },
        )
        try:
            failed_id = _UUID_ADAPTER.validate_python(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis failure returned an invalid response") from error
        if failed_id != analysis_id:
            raise GatewayUnavailable("analysis failure identity does not match")
        self._guest_analysis_ids.discard(analysis_id)
        return failed_id

    def release_analysis(self, analysis_id: UUID, worker_id: str) -> ReleaseResult:
        rpc = (
            "release_guest_file_analysis_attempt"
            if analysis_id in self._guest_analysis_ids
            else "release_registered_customer_file_analysis_attempt"
        )
        data = self._execute(
            rpc,
            {"p_analysis_id": str(analysis_id), "p_worker_id": worker_id},
        )
        try:
            result = ReleaseResult.model_validate(data)
        except ValidationError as error:
            raise GatewayUnavailable("analysis release returned an invalid response") from error
        self._guest_analysis_ids.discard(analysis_id)
        return result

    def is_cancellation_requested(self, analysis_id: UUID) -> bool:
        data = self._execute(
            "is_registered_customer_analysis_cancellation_requested",
            {"p_analysis_id": str(analysis_id)},
        )
        if not isinstance(data, bool):
            raise GatewayUnavailable("analysis cancellation state is invalid")
        return data

    def retire_canceled_analysis(self, analysis_id: UUID) -> UUID:
        data = self._execute(
            "retire_registered_customer_canceled_analysis",
            {"p_analysis_id": str(analysis_id)},
        )
        try:
            return _UUID_ADAPTER.validate_python(data)
        except ValidationError as error:
            raise GatewayUnavailable("canceled analysis retirement is invalid") from error

    def finalize_canceled_submission(self, submission_id: UUID) -> None:
        """Close logical metadata only; no legacy or flagged Storage fallback."""
        data = self._execute(
            "finalize_registered_customer_active_order_cancellation",
            {"p_submission_id": str(submission_id)},
        )
        expected = {"protocol", "logical_closed", "cleanup_pending", "physical_deleted", "cleanup_ready", "objects"}
        if (
            not isinstance(data, dict)
            or set(data) != expected
            or type(data.get("protocol")) is not int
            or data["protocol"] != 1
            or data.get("logical_closed") is not True
            or data.get("cleanup_pending") is not True
            or data.get("physical_deleted") is not False
            or data.get("cleanup_ready") is not False
            or data.get("objects") != []
        ):
            raise GatewayUnavailable("canceled submission metadata closure requires recovery")
