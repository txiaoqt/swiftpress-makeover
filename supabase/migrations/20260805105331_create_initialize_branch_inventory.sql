BEGIN;

-- ============================================================
-- SWIFTPRESS
-- New-branch inventory initialization.
--
-- Creates zero-balance branch_inventory rows whenever a new
-- branch is inserted.
--
-- Every current inventory item participates regardless of its
-- active or provisional state. Each balance inherits the item's
-- configured default minimum threshold.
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
--   - backfill existing branches
--   - initialize new inventory items for existing branches
--   - create inventory movements
--   - change existing inventory balances
--   - implement stock-operation idempotency
--   - enable Row Level Security or create policies
--   - create application-facing execution grants
--   - leave migration-runner role membership behind
--   - leave CREATE privilege on schema public behind
--   - create seed data
-- ============================================================

-- Permanent minimum runtime privileges.

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  default_minimum_threshold
)
ON TABLE public.inventory_items
TO swiftpress_function_owner;

GRANT INSERT (
  branch_id,
  inventory_item_id,
  minimum_threshold
)
ON TABLE public.branch_inventory
TO swiftpress_function_owner;

-- Protected trigger function.

CREATE FUNCTION public.initialize_branch_inventory()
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
    NEW.id,
    inventory_item.id,
    inventory_item.default_minimum_threshold
  FROM public.inventory_items AS inventory_item;

  RETURN NEW;
END;
$function$;

REVOKE ALL
ON FUNCTION public.initialize_branch_inventory()
FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION public.initialize_branch_inventory() IS
  'Creates zero-balance inventory rows for every inventory item when a new SwiftPress branch is inserted.';

CREATE TRIGGER initialize_branch_inventory_after_insert
AFTER INSERT
ON public.branches
FOR EACH ROW
EXECUTE FUNCTION public.initialize_branch_inventory();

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

ALTER FUNCTION public.initialize_branch_inventory()
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;