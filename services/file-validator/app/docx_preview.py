from __future__ import annotations

import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import quote


class PreviewInfrastructureError(RuntimeError):
    """LibreOffice could not be used reliably; the file must remain pending."""


class PreviewContentError(RuntimeError):
    """LibreOffice ran normally but could not convert this DOCX."""


@dataclass(frozen=True)
class GeneratedPreview:
    content: bytes


def generate_docx_preview(
    docx_bytes: bytes,
    libreoffice_binary: str,
    *,
    timeout_seconds: int = 60,
) -> GeneratedPreview:
    """Convert hostile DOCX bytes under generated names in an isolated temp tree."""
    try:
        return _generate_docx_preview(
            docx_bytes, libreoffice_binary, timeout_seconds=timeout_seconds
        )
    except (PreviewInfrastructureError, PreviewContentError):
        raise
    except OSError as error:
        raise PreviewInfrastructureError("temporary conversion storage failed") from error


def _generate_docx_preview(
    docx_bytes: bytes,
    libreoffice_binary: str,
    *,
    timeout_seconds: int,
) -> GeneratedPreview:
    with tempfile.TemporaryDirectory(prefix="swiftpress-validator-") as temp_root:
        root = Path(temp_root)
        input_dir = root / "input"
        output_dir = root / "output"
        profile_dir = root / "profile"
        home_dir = root / "home"
        temporary_dir = root / "tmp"
        input_dir.mkdir()
        output_dir.mkdir()
        profile_dir.mkdir()
        home_dir.mkdir()
        temporary_dir.mkdir()
        source_path = input_dir / "source.docx"
        source_path.write_bytes(docx_bytes)
        profile_uri = f"file://{quote(profile_dir.as_posix())}"

        arguments = [
            libreoffice_binary,
            "--headless",
            "--nologo",
            "--nodefault",
            "--nolockcheck",
            "--norestore",
            f"-env:UserInstallation={profile_uri}",
            "--convert-to",
            "pdf",
            "--outdir",
            str(output_dir),
            str(source_path),
        ]
        child_environment = {
            "PATH": "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
            "HOME": str(home_dir),
            "TMPDIR": str(temporary_dir),
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
        }
        try:
            completed = subprocess.run(
                arguments,
                check=False,
                capture_output=True,
                shell=False,
                timeout=timeout_seconds,
                env=child_environment,
            )
        except (FileNotFoundError, PermissionError, OSError) as error:
            raise PreviewInfrastructureError("document converter is unavailable") from error
        except subprocess.TimeoutExpired as error:
            raise PreviewInfrastructureError("document conversion timed out") from error

        preview_path = output_dir / "source.pdf"
        if completed.returncode != 0:
            raise PreviewInfrastructureError("document converter exited unexpectedly")
        if not preview_path.is_file():
            raise PreviewContentError("document did not produce a preview")

        try:
            content = preview_path.read_bytes()
        except OSError as error:
            raise PreviewInfrastructureError("generated preview could not be read") from error
        if not content:
            raise PreviewContentError("document produced an empty preview")
        return GeneratedPreview(content=content)
