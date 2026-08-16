from __future__ import annotations

from pathlib import Path


SERVICE_ROOT = Path(__file__).resolve().parents[1]
APP_ROOT = SERVICE_ROOT / "app"


def source_text() -> str:
    return "\n".join(path.read_text() for path in APP_ROOT.rglob("*.py"))


def test_no_direct_application_table_api() -> None:
    text = source_text()
    assert ".table(" not in text
    assert ".from_(" not in text


def test_no_storage_access_or_document_processing() -> None:
    text = source_text().lower()
    for forbidden in (".storage", "pypdf", "python-docx", "pillow", "libreoffice", "ocr"):
        assert forbidden not in text


def test_no_pricing_payment_order_queue_or_estimate_authority() -> None:
    gateway = (APP_ROOT / "supabase_gateway.py").read_text()
    for forbidden in (
        "submission_cost_items",
        "payments",
        "orders",
        "queue_entries",
        "order_estimates",
        "calculate_submission_cost",
    ):
        assert forbidden not in gateway


def test_gateway_rpc_allowlist_is_exact() -> None:
    gateway = (APP_ROOT / "supabase_gateway.py").read_text()
    expected = {
        "queue_registered_customer_file_analysis",
        "get_registered_customer_file_analysis_state",
        "claim_registered_customer_file_analysis",
        "complete_registered_customer_file_analysis",
        "fail_registered_customer_file_analysis",
    }
    assert {line.strip().strip('",') for line in gateway.splitlines() if "registered_customer_file_analysis" in line} == expected


def test_environment_example_has_placeholders_and_no_public_secret_names() -> None:
    example = (SERVICE_ROOT / ".env.example").read_text()
    assert "replace-with" in example
    assert "NEXT_PUBLIC" not in example
    assert "SUPABASE_SERVICE_ROLE_KEY=" in example
    assert "SWIFTPRESS_AFA_SHARED_SECRET=" in example


def test_dependencies_are_minimal() -> None:
    requirements = (SERVICE_ROOT / "requirements.txt").read_text().lower()
    assert "pypdf" not in requirements
    assert "pillow" not in requirements
    assert "python-docx" not in requirements


def test_container_runs_as_non_root_user() -> None:
    dockerfile = (SERVICE_ROOT / "Dockerfile").read_text()
    assert "USER analyzer" in dockerfile
    assert "USER root" not in dockerfile

