-- UNVERSIONED / NON-EXECUTABLE FORWARD-ONLY SUCCESSOR CANDIDATE — MR03-LOCK.
-- Preserves approved SQL body from 20261010120000_mr03_legacy_restock_item_lock.sql; final version allocation is pending.

BEGIN;

-- The legacy SA-4 owner intentionally has no UPDATE privilege on inventory_items.
-- PostgreSQL requires UPDATE on one column even for SELECT ... FOR SHARE.
DO $guard$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_mr03_item_lock_owner') THEN
    RAISE EXCEPTION 'MR-03 item lock owner already exists' USING ERRCODE='55000';
  END IF;
  IF (SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid='public.inventory_items'::pg_catalog.regclass) THEN
    RAISE EXCEPTION 'Inventory item RLS changed; review MR-03 item lock' USING ERRCODE='55000';
  END IF;
END;
$guard$;

CREATE ROLE swiftpress_mr03_item_lock_owner NOLOGIN NOINHERIT;
GRANT USAGE ON SCHEMA public TO swiftpress_mr03_item_lock_owner;
GRANT USAGE ON TYPE public.inventory_unit TO swiftpress_mr03_item_lock_owner;
GRANT SELECT(id,reporting_unit,is_active), UPDATE(reporting_unit)
  ON public.inventory_items TO swiftpress_mr03_item_lock_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.is_super_admin(), public.current_user_role()
  TO swiftpress_mr03_item_lock_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;
GRANT swiftpress_mr03_item_lock_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_mr03_item_lock_owner;
SET ROLE swiftpress_mr03_item_lock_owner;

CREATE FUNCTION public.swiftpress_mr03_lock_restock_item_unit(p_item_id uuid)
RETURNS public.inventory_unit
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_unit public.inventory_unit; v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501';
  END IF;
  -- Lock by identity, including an item whose reporting unit is still NULL.
  SELECT reporting_unit,is_active INTO v_unit,v_active
    FROM public.inventory_items WHERE id=p_item_id FOR SHARE;
  IF NOT FOUND OR NOT v_active THEN
    RAISE EXCEPTION 'Branch or active item unavailable' USING ERRCODE='P0002';
  END IF;
  RETURN v_unit;
END;
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_mr03_lock_restock_item_unit(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr03_lock_restock_item_unit(uuid)
  TO swiftpress_super_admin_inventory_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_mr03_item_lock_owner;
REVOKE swiftpress_mr03_item_lock_owner FROM postgres;

GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
DO $replace$
DECLARE v_definition text; v_old text; v_new text;
BEGIN
  SELECT pg_catalog.pg_get_functiondef(p.oid) INTO STRICT v_definition
    FROM pg_catalog.pg_proc p
    WHERE p.oid='public.restock_super_admin_branch_inventory(uuid,uuid,numeric,text,text)'::pg_catalog.regprocedure
      AND p.prosecdef
      AND pg_catalog.pg_get_userbyid(p.proowner)='swiftpress_super_admin_inventory_owner'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[];
  v_old := 'IF EXISTS (SELECT 1 FROM public.inventory_items WHERE id=p_inventory_item_id'
    || E'\n' || '    AND reporting_unit IS NOT NULL FOR SHARE) THEN';
  v_new := 'IF public.swiftpress_mr03_lock_restock_item_unit(p_inventory_item_id) IS NOT NULL THEN';
  IF pg_catalog.length(v_definition)-pg_catalog.length(pg_catalog.replace(v_definition,v_old,''))
      <> pg_catalog.length(v_old) THEN
    RAISE EXCEPTION 'Unexpected MR-03 legacy restock guard' USING ERRCODE='55000';
  END IF;
  EXECUTE 'SET ROLE swiftpress_super_admin_inventory_owner';
  EXECUTE pg_catalog.replace(v_definition,v_old,v_new);
  EXECUTE 'RESET ROLE';
END;
$replace$;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres;

COMMIT;
