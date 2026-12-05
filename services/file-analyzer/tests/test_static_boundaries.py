from __future__ import annotations

from pathlib import Path
import ast
import re


SERVICE_ROOT = Path(__file__).resolve().parents[1]
APP_ROOT = SERVICE_ROOT / "app"
REPOSITORY_ROOT = SERVICE_ROOT.parents[1]


def source_text() -> str:
    return "\n".join(path.read_text() for path in APP_ROOT.rglob("*.py"))


def test_no_direct_application_table_api() -> None:
    text = source_text()

    assert ".table(" not in text

    non_storage_source = text.replace(".storage.from_(", "")
    assert ".from_(" not in non_storage_source


def test_private_storage_access_is_confined_to_the_gateway() -> None:
    text = source_text().lower()
    for forbidden in ("pypdf", "python-docx", "pillow", "libreoffice", "ocr"):
        assert forbidden not in text
    storage_users = [
        path.name
        for path in APP_ROOT.rglob("*.py")
        if ".storage" in path.read_text().lower()
    ]
    assert storage_users == ["supabase_gateway.py"]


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
        "claim_next_registered_customer_file_analysis",
        "claim_next_registered_customer_file_analysis_lane",
        "renew_registered_customer_file_analysis_lease",
        "recover_stale_registered_customer_file_analyses",
        "complete_registered_customer_file_analysis_attempt",
        "fail_registered_customer_file_analysis_attempt",
        "release_registered_customer_file_analysis_attempt",
    }
    rpc_lines = {
        node.value for node in ast.walk(ast.parse(gateway))
        if isinstance(node, ast.Constant) and isinstance(node.value, str)
        and ("registered_customer_file_analysis" in node.value
             or "recover_stale_registered_customer_file_analyses" in node.value)
    }
    assert rpc_lines == expected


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
    assert "pymupdf==1.26.7" in requirements
    assert "numpy==2.4.2" in requirements


def test_control_plane_and_document_workers_are_separate_processes() -> None:
    compose = (REPOSITORY_ROOT / "docker-compose.yml").read_text(encoding="utf-8")
    main = (APP_ROOT / "main.py").read_text(encoding="utf-8")
    worker_process = (APP_ROOT / "worker_process.py").read_text(encoding="utf-8")
    assert 'start_worker: bool = False' in main
    assert '"--lane", "interactive"' in compose
    assert '"--lane", "general"' in compose
    assert "max_workers=1" in (APP_ROOT / "worker.py").read_text(encoding="utf-8")
    assert "choices=(\"interactive\", \"general\")" in worker_process


def test_container_runs_as_non_root_user() -> None:
    dockerfile = (SERVICE_ROOT / "Dockerfile").read_text()
    assert "USER analyzer" in dockerfile
    assert "USER root" not in dockerfile


def test_customer_frontend_never_renders_internal_uncertain_state() -> None:
    frontend_roots = [REPOSITORY_ROOT / "app", REPOSITORY_ROOT / "components"]
    rendered_source = "\n".join(
        path.read_text(encoding="utf-8")
        for root in frontend_roots
        for path in root.rglob("*.tsx")
    )
    assert re.search(r"\bUncertain\b", rendered_source) is None
    assert re.search(r"\bUNCERTAIN\b", rendered_source) is None


def test_dashboard_orders_shortcut_is_an_accessible_next_link() -> None:
    dashboard = (REPOSITORY_ROOT / "app" / "dashboard" / "page.tsx").read_text(encoding="utf-8")
    assert '<Link href="/orders"' in dashboard
    assert "Track your print orders — coming soon" not in dashboard
    assert "focus-visible:ring-2" in dashboard

