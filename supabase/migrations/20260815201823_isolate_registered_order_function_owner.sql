BEGIN;

-- Isolate the Registered-Customer order vertical from the legacy shared
-- function owner. This preserves the repository's existing least-privilege
-- contracts while giving this vertical a non-login, non-inheriting owner.
DO $do$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_registered_order_owner'
  ) THEN
    CREATE ROLE swiftpress_registered_order_owner
      NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
  END IF;
END;
$do$;

GRANT USAGE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT USAGE ON TYPE
  public.user_role, public.order_type, public.submission_status,
  public.file_validation_status, public.analysis_status, public.paper_size,
  public.cost_item_type, public.book_binding_block_policy,
  public.payment_method, public.payment_status, public.order_status,
  public.queue_lane, public.estimate_mode, public.estimate_status,
  public.status_change_actor, public.notification_type,
  public.etc_baseline_type, public.claim_token_status,
  public.claim_token_invalidation_reason, public.release_action_type,
  public.verification_method, public.inventory_consumption_basis,
  public.inventory_transaction_type
TO swiftpress_registered_order_owner;

GRANT SELECT ON public.branches, public.services, public.book_binding_rates,
  public.order_submissions, public.order_files, public.file_analyses,
  public.submission_cost_items, public.profiles, public.etc_baselines,
  public.payments, public.orders, public.queue_entries,
  public.order_estimates, public.order_status_history, public.notifications,
  public.claim_tokens, public.release_records, public.inventory_items,
  public.branch_inventory, public.inventory_usage_rules,
  public.inventory_transactions
TO swiftpress_registered_order_owner;

GRANT INSERT ON public.submission_cost_items, public.payments, public.orders,
  public.queue_entries, public.order_estimates, public.order_status_history,
  public.notifications, public.claim_tokens, public.release_records,
  public.inventory_transactions
TO swiftpress_registered_order_owner;

GRANT UPDATE ON public.order_submissions, public.order_files, public.payments,
  public.orders, public.queue_entries, public.order_estimates,
  public.claim_tokens, public.branch_inventory
TO swiftpress_registered_order_owner;

GRANT DELETE ON public.submission_cost_items, public.order_estimates
TO swiftpress_registered_order_owner;

GRANT USAGE, SELECT ON SEQUENCE public.submission_cost_items_id_seq,
  public.order_status_history_id_seq, public.release_records_id_seq,
  public.inventory_transactions_id_seq
TO swiftpress_registered_order_owner;

GRANT EXECUTE ON FUNCTION
  public.current_profile_id(), public.current_user_role(),
  public.can_access_branch(uuid), public.is_branch_admin_for(uuid)
TO swiftpress_registered_order_owner;

ALTER POLICY submission_cost_items_commercial_owner_select ON public.submission_cost_items
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY submission_cost_items_commercial_owner_insert ON public.submission_cost_items
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY submission_cost_items_commercial_owner_delete ON public.submission_cost_items
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_submissions_commercial_owner_update ON public.order_submissions
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_submissions_gateway_owner_select ON public.order_submissions
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_submissions_gateway_owner_update ON public.order_submissions
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_files_gateway_owner_select ON public.order_files
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_files_gateway_owner_update ON public.order_files
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY submission_cost_items_gateway_owner_select ON public.submission_cost_items
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY payments_lifecycle_owner_all ON public.payments
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY orders_lifecycle_owner_select ON public.orders
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY orders_lifecycle_owner_insert ON public.orders
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY queue_entries_lifecycle_owner_all ON public.queue_entries
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_estimates_lifecycle_owner_all ON public.order_estimates
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_status_history_lifecycle_owner_select ON public.order_status_history
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_status_history_lifecycle_owner_insert ON public.order_status_history
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY notifications_lifecycle_owner_select ON public.notifications
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY notifications_lifecycle_owner_insert ON public.notifications
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY payments_operations_owner_select ON public.payments
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY orders_operations_owner_update ON public.orders
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_files_operations_owner_update ON public.order_files
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY order_files_customer_order_owner_select ON public.order_files
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY notifications_operations_owner_insert ON public.notifications
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY claim_tokens_operations_owner_all ON public.claim_tokens
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY release_records_operations_owner_select ON public.release_records
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY release_records_operations_owner_insert ON public.release_records
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY branch_inventory_operations_owner_all ON public.branch_inventory
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY inventory_usage_rules_operations_owner_select ON public.inventory_usage_rules
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY inventory_transactions_operations_owner_select ON public.inventory_transactions
  TO swiftpress_function_owner, swiftpress_registered_order_owner;
ALTER POLICY inventory_transactions_operations_owner_insert ON public.inventory_transactions
  TO swiftpress_function_owner, swiftpress_registered_order_owner;

-- Branch creation legitimately initializes zero balances through the existing
-- protected trigger, including after RLS is enabled on branch_inventory.
CREATE POLICY branch_inventory_initializer_owner_insert
ON public.branch_inventory FOR INSERT TO swiftpress_function_owner
WITH CHECK (true);

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT swiftpress_registered_order_owner TO swiftpress_function_owner
  WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_function_owner;

ALTER FUNCTION public.calculate_registered_customer_book_binding_cost(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_book_binding_cost_preview(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.proceed_registered_customer_book_binding_submission(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_is_service_role_request() OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_order_duration_seconds(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_recalculate_standard_estimates(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_or_create_registered_customer_paymongo_payment(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.attach_registered_customer_paymongo_checkout(uuid, text, text) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.confirm_registered_customer_paymongo_payment(uuid, text, text, bigint, timestamptz, text, boolean) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_payment_state(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_orders() OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_order_detail(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_branch_book_binding_queue() OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.start_next_book_binding_order(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.mark_book_binding_order_ready(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_claim_token(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.release_book_binding_order(uuid, text, public.verification_method) OWNER TO swiftpress_registered_order_owner;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;
REVOKE swiftpress_registered_order_owner FROM postgres;

-- Remove only the broad/extra privileges introduced by this vertical from the
-- legacy shared owner; older narrow column grants remain intact.
REVOKE SELECT, INSERT, UPDATE ON public.payments FROM swiftpress_function_owner;
REVOKE SELECT, INSERT ON public.orders FROM swiftpress_function_owner;
REVOKE SELECT, UPDATE ON public.order_files FROM swiftpress_function_owner;
REVOKE SELECT, INSERT, UPDATE ON public.queue_entries FROM swiftpress_function_owner;
REVOKE SELECT, INSERT, UPDATE, DELETE ON public.order_estimates FROM swiftpress_function_owner;
REVOKE SELECT, INSERT ON public.order_status_history FROM swiftpress_function_owner;
REVOKE SELECT, INSERT ON public.notifications FROM swiftpress_function_owner;
REVOKE SELECT, INSERT, UPDATE ON public.claim_tokens FROM swiftpress_function_owner;
REVOKE SELECT, INSERT ON public.release_records FROM swiftpress_function_owner;
REVOKE SELECT ON public.inventory_items FROM swiftpress_function_owner;
REVOKE SELECT, UPDATE ON public.branch_inventory FROM swiftpress_function_owner;
REVOKE SELECT ON public.inventory_usage_rules FROM swiftpress_function_owner;
REVOKE SELECT, INSERT ON public.inventory_transactions FROM swiftpress_function_owner;
REVOKE SELECT, INSERT, DELETE ON public.submission_cost_items FROM swiftpress_function_owner;
REVOKE UPDATE (status, total_pages, subtotal_amount, finishing_amount,
  addon_amount, total_amount, calculation_snapshot,
  uses_provisional_configuration, configuration_locked_at)
ON public.order_submissions FROM swiftpress_function_owner;
REVOKE SELECT (engine_version, summary, completed_at)
ON public.file_analyses FROM swiftpress_function_owner;

COMMIT;
