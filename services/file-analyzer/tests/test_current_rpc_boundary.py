"""Current RPC identity coverage; preserves the historical source-line test."""
from __future__ import annotations
import ast
from pathlib import Path


def test_current_gateway_rpc_identities_are_exact() -> None:
    tree = ast.parse((Path(__file__).resolve().parents[1] / 'app' / 'supabase_gateway.py').read_text())
    assignments = {target.id: node.value for node in ast.walk(tree) if isinstance(node, ast.Assign) for target in node.targets if isinstance(target, ast.Name) and target.id == 'rpc'}
    parents = {child: parent for parent in ast.walk(tree) for child in ast.iter_child_nodes(parent)}
    identities: set[str] = set()
    transport_count = 0
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call) or not isinstance(node.func, ast.Attribute) or node.func.attr not in {'rpc', '_execute'}:
            continue
        argument = node.args[0]
        if isinstance(argument, ast.Name):
            if argument.id == 'name':
                assert node.func.attr == 'rpc'
                parent = parents[node]
                while not isinstance(parent, ast.FunctionDef):
                    parent = parents[parent]
                assert parent.name == '_execute'
                transport_count += 1
                continue
            assert argument.id in assignments, 'unrecognized dynamic RPC identity'
            argument = assignments[argument.id]
        assert isinstance(argument, (ast.Constant, ast.IfExp))
        identities.update(item.value for item in ast.walk(argument) if isinstance(item, ast.Constant) and isinstance(item.value, str))
    assert transport_count == 1
    assert identities == {
        'claim_next_file_analysis_lane', 'prepare_file_analysis_dispatch', 'claim_file_analysis_event', 'continue_file_analysis_dispatch',
        'queue_registered_customer_file_analysis', 'queue_guest_file_analysis',
        'get_registered_customer_file_analysis_state', 'get_guest_file_analysis_state', 'get_manual_file_analysis_state',
        'claim_next_registered_customer_file_analysis', 'claim_next_registered_customer_file_analysis_lane', 'claim_next_guest_file_analysis_lane',
        'renew_registered_customer_file_analysis_lease', 'recover_stale_registered_customer_file_analyses',
        'complete_registered_customer_file_analysis_attempt', 'complete_guest_file_analysis_attempt',
        'fail_registered_customer_file_analysis_attempt', 'release_registered_customer_file_analysis_attempt', 'release_guest_file_analysis_attempt',
        'get_registered_customer_canonical_analysis_artifact', 'get_guest_canonical_analysis_artifact',
        'get_file_analyzer_colored_commercial_policy', 'is_registered_customer_analysis_cancellation_requested',
        'retire_registered_customer_canceled_analysis', 'finalize_registered_customer_active_order_cancellation',
    }


def test_server_template_requires_explicit_local_configuration() -> None:
    template = (Path(__file__).resolve().parents[1] / '.env.example').read_bytes()
    assert b'\x00' not in template
    text = template.decode('utf-8')
    assert 'NEXT_PUBLIC' not in text
    for name in ('SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'SWIFTPRESS_AFA_SHARED_SECRET', 'SWIFTPRESS_AFA_ENGINE_VERSION'):
        assert f'{name}=replace-with-' in text


def test_repository_provider_template_uses_an_explicit_placeholder() -> None:
    root = Path(__file__).resolve().parents[3]
    values = dict(line.split('=', 1) for line in (root / '.env.example').read_text().splitlines() if line and not line.startswith('#'))
    assert values['PAYMONGO_SECRET_KEY'] == 'replace-with-paymongo-test-secret-key'
