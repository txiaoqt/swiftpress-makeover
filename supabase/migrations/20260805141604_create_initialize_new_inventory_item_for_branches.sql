BEGIN;

-- ============================================================
-- SWIFTPRESS
-- New-inventory-item branch initialization.
--
-- Creates zero-balance branch_inventory rows whenever a new
-- inventory item is inserted.
--
-- Every current branch participates regardless of its active
-- state. Each balance inherits the new item's configured
-- default minimum threshold.
--
-- The dedicated SECURITY DEFINER owner receives only the
-- permanent runtime privileges required by this function.
--
-- PostgreSQL requires the migration executor to be able to
-- SET ROLE to a new function owner and requires the new owner
-- to have CREATE on the target schema during ownership transfer.
-- Both capabilities are granted only temporarily and are revoked
-- before this transaction commits.
--
-- This migration intentionally does not:
--   - backfill existing inventory items
--   - create inventory movements
--   - change existing inventory balances
--   - implement stock-operation idempotency
--   - implement inventory usage calculation or deductions
--   - enable Row Level Security or create policies
--   - create application-facing execution grants
--   - leave unsafe migration-runner role membership behind
--   - leave CREATE privilege on schema public behind
--   - create seed data
-- ============================================================

-- Permanent minimum runtime privileges.

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT SELECT (
  id
)
ON TABLE public.branches
TO swiftpress_function_owner;

GRANT INSERT (
  branch_id,
  inventory_item_id,
  minimum_threshold
)
ON TABLE public.branch_inventory
TO swiftpress_function_owner;

-- Protected trigger function.

CREATE FUNCTION public.initialize_new_inventory_item_for_branches()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  INSERT INTO public.branch_inventory (
    branch_id,
    inventory_item_id,
    minimum_threshold
  )
  SELECT
    branch_record.id,
    NEW.id,
    NEW.default_minimum_threshold
  FROM public.branches AS branch_record;

  RETURN NEW;
END;
$function$;

REVOKE ALL
ON FUNCTION public.initialize_new_inventory_item_for_branches()
FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION
  public.initialize_new_inventory_item_for_branches() IS
  'Creates a zero-balance inventory row at every SwiftPress branch when a new inventory item is inserted.';

CREATE TRIGGER initialize_item_for_branches_after_insert
AFTER INSERT
ON public.inventory_items
FOR EACH ROW
EXECUTE FUNCTION
  public.initialize_new_inventory_item_for_branches();

-- ============================================================
-- TEMPORARY OWNERSHIP-TRANSFER AUTHORITY
--
-- PostgreSQL requires:
--   1. the new owner to have CREATE on the function schema; and
--   2. the executing role to be able to SET ROLE to the new owner.
--
-- Neither authority may survive this transaction.
-- ============================================================

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.initialize_new_inventory_item_for_branches()
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;