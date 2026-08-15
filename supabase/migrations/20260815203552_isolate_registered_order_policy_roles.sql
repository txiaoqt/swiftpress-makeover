BEGIN;

DO $do$
DECLARE
  v_policy record;
BEGIN
  FOR v_policy IN
    SELECT policy_record.polname,
           policy_record.polrelid::regclass AS relation_name
    FROM pg_catalog.pg_policy AS policy_record
    WHERE policy_record.polroles @> ARRAY[
      'swiftpress_function_owner'::regrole::oid,
      'swiftpress_registered_order_owner'::regrole::oid
    ]
  LOOP
    EXECUTE pg_catalog.format(
      'ALTER POLICY %I ON %s TO swiftpress_registered_order_owner',
      v_policy.polname,
      v_policy.relation_name
    );
  END LOOP;
END;
$do$;

REVOKE SELECT (
  display_name, allows_registered_orders, requires_afa,
  maximum_files, queue_lane, estimate_mode
)
ON public.services FROM swiftpress_function_owner;
GRANT SELECT (code, is_active)
ON public.services TO swiftpress_function_owner;

REVOKE SELECT (name, address)
ON public.branches FROM swiftpress_function_owner;

REVOKE SELECT ON public.book_binding_rates
FROM swiftpress_function_owner;

COMMIT;
