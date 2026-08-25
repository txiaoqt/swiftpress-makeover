from __future__ import annotations

import hashlib

from .models import AnalysisArtifact, CanonicalArtifactContext


class CanonicalArtifactError(ValueError):
    """Trusted canonical metadata or downloaded bytes are inconsistent."""


def resolve_canonical_artifact(
    context: CanonicalArtifactContext, content: bytes
) -> AnalysisArtifact:
    if context.canonical_mime_type != "application/pdf":
        raise CanonicalArtifactError("canonical artifact MIME type is not PDF")
    if not content.startswith(b"%PDF-"):
        raise CanonicalArtifactError("canonical artifact bytes are not PDF")
    if hashlib.sha256(content).hexdigest() != context.canonical_sha256_hex:
        raise CanonicalArtifactError("canonical artifact fingerprint does not match")
    return AnalysisArtifact(
        content=content,
        source=(
            "validated_original" if context.extension == "pdf" else "validated_preview"
        ),
    )
