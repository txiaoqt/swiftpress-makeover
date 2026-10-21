-- UNVERSIONED / NON-EXECUTABLE FORWARD-ONLY SUCCESSOR CANDIDATE — MR03-UNITS.
-- Preserves approved SQL body from 20261009120000_mr03_inventory_units_and_permissions.sql; final version allocation is pending.

BEGIN;

-- MR-03 keeps the legacy signatures for callers on older application versions,
-- but no assigned Branch Admin may make a manual stock movement.
DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1 FROM (VALUES
      ('public.restock_branch_inventory(uuid,numeric,text,text)'),
      ('public.adjust_branch_inventory(uuid,numeric,text,text)')
    ) signatures(signature)
    LEFT JOIN pg_catalog.pg_proc p ON p.oid=pg_catalog.to_regprocedure(signatures.signature)
    WHERE p.oid IS NULL OR NOT p.prosecdef OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
      OR pg_catalog.pg_get_userbyid(p.proowner)<>'swiftpress_function_owner'
  ) THEN
    RAISE EXCEPTION 'Unexpected legacy Branch Admin inventory contract' USING ERRCODE='55000';
  END IF;
END;
$guard$;
-- Preserve pre-existing owner memberships; temporary SET authority has an explicit grantor.
DO $membership_guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.roleid
  WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option
   AND r.rolname IN ('swiftpress_function_owner','swiftpress_super_admin_inventory_owner','swiftpress_inventory_finishing_owner')) THEN
  RAISE EXCEPTION 'Unexpected inherited owner authority; reconcile catalog' USING ERRCODE='55000'; END IF;
END $membership_guard$;
CREATE TEMP TABLE mr03_units_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_catalog.pg_roles r
 LEFT JOIN pg_catalog.pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_function_owner','swiftpress_super_admin_inventory_owner','swiftpress_inventory_finishing_owner');
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.restock_branch_inventory(
  p_inventory_item_id uuid, p_quantity numeric, p_idempotency_key text,
  p_reason text DEFAULT NULL::text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $function$
BEGIN
  RAISE EXCEPTION 'Direct inventory restocking requires an active Super Admin'
    USING ERRCODE = '42501';
END;
$function$;

CREATE OR REPLACE FUNCTION public.adjust_branch_inventory(
  p_inventory_item_id uuid, p_quantity_delta numeric, p_idempotency_key text,
  p_reason text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $function$
BEGIN
  RAISE EXCEPTION 'Direct inventory adjustment requires an active Super Admin'
    USING ERRCODE = '42501';
END;
$function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;


-- Preserve the protected owners, signatures, grants and original stock/ledger
-- bodies. Guard each source replacement so an unexpected later definition
-- aborts the migration instead of silently weakening the contract.
GRANT swiftpress_super_admin_inventory_owner, swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner, swiftpress_inventory_finishing_owner;
DO $mr03$
DECLARE
  v_signature text;
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  v_signature := 'public.restock_super_admin_branch_inventory(uuid,uuid,numeric,text,text)';
  SELECT pg_catalog.pg_get_functiondef(p.oid) INTO STRICT v_definition
    FROM pg_catalog.pg_proc p WHERE p.oid = v_signature::pg_catalog.regprocedure
      AND p.prosecdef AND pg_catalog.pg_get_userbyid(p.proowner) = 'swiftpress_super_admin_inventory_owner'
      AND p.proconfig = ARRAY['search_path=pg_catalog']::text[];
  v_old := '  SELECT quantity_on_hand INTO v_before FROM public.branch_inventory';
  v_new := '  -- A base-quantity legacy call cannot prove a configured package was selected.' || E'\n' ||
    '  IF EXISTS (SELECT 1 FROM public.inventory_items WHERE id=p_inventory_item_id' || E'\n' ||
    '    AND reporting_unit IS NOT NULL FOR SHARE) THEN' || E'\n' ||
    '    RAISE EXCEPTION ''Inventory unit configuration changed; refresh and retry'' USING ERRCODE=''PT409'';' || E'\n' ||
    '  END IF;' || E'\n' || v_old;
  IF pg_catalog.length(v_definition) - pg_catalog.length(pg_catalog.replace(v_definition,v_old,'')) <> pg_catalog.length(v_old) THEN
    RAISE EXCEPTION 'Unexpected legacy Super Admin restock definition' USING ERRCODE='55000';
  END IF;
  EXECUTE 'SET ROLE swiftpress_super_admin_inventory_owner';
  EXECUTE pg_catalog.replace(v_definition,v_old,v_new);
  EXECUTE 'RESET ROLE';

  v_signature := 'public.restock_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text)';
  SELECT pg_catalog.pg_get_functiondef(p.oid) INTO STRICT v_definition
    FROM pg_catalog.pg_proc p WHERE p.oid = v_signature::pg_catalog.regprocedure
      AND p.prosecdef AND pg_catalog.pg_get_userbyid(p.proowner) = 'swiftpress_inventory_finishing_owner'
      AND p.proconfig = ARRAY['search_path=pg_catalog']::text[];
  v_old := 'IF NOT public.is_super_admin() AND NOT public.is_branch_admin_for(p_branch_id) THEN';
  v_new := 'IF NOT public.is_super_admin() THEN';
  IF pg_catalog.length(v_definition) - pg_catalog.length(pg_catalog.replace(v_definition,v_old,'')) <> pg_catalog.length(v_old) THEN
    RAISE EXCEPTION 'Unexpected physical restock authorization' USING ERRCODE='55000';
  END IF;
  v_definition := pg_catalog.replace(v_definition,v_old,v_new);
  v_old := ' IF p_unit=i.base_unit THEN delta:=p_quantity;';
  v_new := ' IF p_unit IS DISTINCT FROM COALESCE(i.reporting_unit,i.base_unit) THEN' || E'\n' ||
    '    RAISE EXCEPTION ''Inventory unit configuration changed; refresh and retry'' USING ERRCODE=''PT409'';' || E'\n' ||
    '  END IF;' || E'\n' || v_old;
  IF pg_catalog.length(v_definition) - pg_catalog.length(pg_catalog.replace(v_definition,v_old,'')) <> pg_catalog.length(v_old) THEN
    RAISE EXCEPTION 'Unexpected physical restock conversion' USING ERRCODE='55000';
  END IF;
  EXECUTE 'SET ROLE swiftpress_inventory_finishing_owner';
  EXECUTE pg_catalog.replace(v_definition,v_old,v_new);
  EXECUTE 'RESET ROLE';

  v_signature := 'public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text)';
  SELECT pg_catalog.pg_get_functiondef(p.oid) INTO STRICT v_definition
    FROM pg_catalog.pg_proc p WHERE p.oid = v_signature::pg_catalog.regprocedure
      AND p.prosecdef AND pg_catalog.pg_get_userbyid(p.proowner) = 'swiftpress_inventory_finishing_owner'
      AND p.proconfig = ARRAY['search_path=pg_catalog']::text[];
  v_old := 'IF NOT public.is_super_admin() AND NOT public.is_branch_admin_for(p_branch_id) THEN';
  IF pg_catalog.length(v_definition) - pg_catalog.length(pg_catalog.replace(v_definition,v_old,'')) <> pg_catalog.length(v_old) THEN
    RAISE EXCEPTION 'Unexpected physical adjustment authorization' USING ERRCODE='55000';
  END IF;
  EXECUTE 'SET ROLE swiftpress_inventory_finishing_owner';
  EXECUTE pg_catalog.replace(v_definition,v_old,'IF NOT public.is_super_admin() THEN');
  EXECUTE 'RESET ROLE';
END;
$mr03$;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner, swiftpress_inventory_finishing_owner;


DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.mr03_units_memberships LOOP
  IF r.set_option IS NULL THEN
   EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN
   EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname);
  END IF;
 END LOOP;
END $restore$;
COMMIT;
