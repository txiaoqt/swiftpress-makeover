BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Append-only audit and inventory-ledger integrity foundation.
--
-- This migration creates one reusable trigger function and
-- attaches the approved append-only mutation trigger to every
-- table whose final contract is fully append-only:
--   - public.order_status_history
--   - public.release_records
--   - public.inventory_transactions
--
-- This migration intentionally does not:
--   - restrict INSERT operations
--   - implement workflow authorization
--   - implement claim-token state validation
--   - protect conditionally mutable records
--   - enable Row Level Security or create policies
--   - grant application-facing table privileges
--   - create inventory calculation or deduction workflows
--   - modify any completed migration or permanent test
-- ============================================================

CREATE FUNCTION public.prevent_update_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
BEGIN
  RAISE EXCEPTION USING
    ERRCODE = '55000',
    MESSAGE = pg_catalog.format(
      'SwiftPress append-only table %I.%I does not allow %s operations',
      TG_TABLE_SCHEMA,
      TG_TABLE_NAME,
      TG_OP
    ),
    HINT =
      'Insert a new audit or ledger row instead of modifying or deleting an existing row.';
END;
$function$;

COMMENT ON FUNCTION public.prevent_update_delete() IS
  'Rejects UPDATE and DELETE operations on approved SwiftPress append-only tables.';

REVOKE ALL
ON FUNCTION public.prevent_update_delete()
FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER prevent_append_only_mutation
BEFORE UPDATE OR DELETE
ON public.order_status_history
FOR EACH ROW
EXECUTE FUNCTION public.prevent_update_delete();

CREATE TRIGGER prevent_append_only_mutation
BEFORE UPDATE OR DELETE
ON public.release_records
FOR EACH ROW
EXECUTE FUNCTION public.prevent_update_delete();

CREATE TRIGGER prevent_append_only_mutation
BEFORE UPDATE OR DELETE
ON public.inventory_transactions
FOR EACH ROW
EXECUTE FUNCTION public.prevent_update_delete();

-- PostgreSQL requires the new function owner to have CREATE on
-- the containing schema during ownership transfer. The privilege
-- and role membership below are temporary and are revoked before
-- this transaction commits.
GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.prevent_update_delete()
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;