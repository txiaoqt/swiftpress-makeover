-- UNVERSIONED GUARDED SUCCESSOR. Not a release migration; hosted catalog acceptance pending.
-- Follows MR03-UNITS and MR03-LOCK. No balance or ledger rewrite.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
DO $guard$
BEGIN
 IF to_regprocedure('public.set_super_admin_inventory_threshold_unit(uuid,uuid,numeric,public.inventory_unit,numeric,public.inventory_unit,public.inventory_unit,numeric)') IS NOT NULL
  OR to_regprocedure('public.swiftpress_mr03_lock_threshold_item(uuid)') IS NOT NULL
  OR to_regrole('swiftpress_mr03_item_lock_owner') IS NULL
  OR (SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid='public.inventory_items'::regclass)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)'::regprocedure
    AND pg_catalog.pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner'
    AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND md5(replace(prosrc,E'\r\n',E'\n'))='cbaddf6cecd0187a792638b94aae7b50') THEN
  RAISE EXCEPTION 'MR-03 threshold prerequisite or partial lineage mismatch' USING ERRCODE='55000';
 END IF;
END $guard$;
-- Preserve pre-existing postgres memberships (including ADMIN-only memberships).
DO $membership_guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.roleid
  WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option
   AND r.rolname IN ('swiftpress_mr03_item_lock_owner','swiftpress_super_admin_inventory_owner')) THEN
  RAISE EXCEPTION 'Unexpected inherited owner authority; reconcile catalog' USING ERRCODE='55000'; END IF;
END $membership_guard$;
CREATE TEMP TABLE mr03_threshold_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_catalog.pg_roles r
 LEFT JOIN pg_catalog.pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_mr03_item_lock_owner','swiftpress_super_admin_inventory_owner');
GRANT swiftpress_mr03_item_lock_owner,swiftpress_super_admin_inventory_owner
 TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT SELECT(id,base_unit,reporting_unit,units_per_reporting_unit,is_active)
 ON public.inventory_items TO swiftpress_mr03_item_lock_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_mr03_item_lock_owner;
SET LOCAL ROLE swiftpress_mr03_item_lock_owner;
CREATE FUNCTION public.swiftpress_mr03_lock_threshold_item(p_item_id uuid)
RETURNS TABLE(base_unit public.inventory_unit,reporting_unit public.inventory_unit,
 units_per_reporting_unit numeric,is_active boolean)
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.is_super_admin() THEN
  RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT i.base_unit,i.reporting_unit,i.units_per_reporting_unit,i.is_active
  FROM public.inventory_items i WHERE i.id=p_item_id FOR SHARE;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr03_lock_threshold_item(uuid)
 FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr03_lock_threshold_item(uuid)
 TO swiftpress_super_admin_inventory_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_mr03_item_lock_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
CREATE FUNCTION public.set_super_admin_inventory_threshold_unit(
 p_branch_id uuid,p_inventory_item_id uuid,p_expected_minimum_threshold numeric,
 p_unit public.inventory_unit,p_quantity numeric,p_expected_base_unit public.inventory_unit,
 p_expected_reporting_unit public.inventory_unit,p_expected_conversion numeric) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record; v_target numeric;
BEGIN
 IF NOT public.is_super_admin() THEN
  RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_branch_id IS NULL OR p_inventory_item_id IS NULL OR p_unit IS NULL OR p_quantity IS NULL
  OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<0
  OR p_quantity<>trunc(p_quantity) OR p_quantity>9999999999.9999 THEN
  RAISE EXCEPTION 'Invalid selected threshold' USING ERRCODE='22023'; END IF;
 SELECT * INTO i FROM public.swiftpress_mr03_lock_threshold_item(p_inventory_item_id);
 IF NOT FOUND OR NOT i.is_active THEN
  RAISE EXCEPTION 'Active item unavailable' USING ERRCODE='P0002'; END IF;
 IF i.base_unit IS DISTINCT FROM p_expected_base_unit
  OR i.reporting_unit IS DISTINCT FROM p_expected_reporting_unit
  OR i.units_per_reporting_unit IS DISTINCT FROM p_expected_conversion THEN
  RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
 IF p_unit IS DISTINCT FROM coalesce(i.reporting_unit,i.base_unit) THEN
  RAISE EXCEPTION 'Configured Reporting/Package unit required' USING ERRCODE='22023'; END IF;
 IF i.units_per_reporting_unit IS NULL OR i.units_per_reporting_unit<=0
  OR i.units_per_reporting_unit::text IN ('NaN','Infinity','-Infinity') THEN
  RAISE EXCEPTION 'Invalid authoritative conversion' USING ERRCODE='22023'; END IF;
 v_target:=p_quantity*CASE WHEN p_unit=i.base_unit THEN 1 ELSE i.units_per_reporting_unit END;
 IF v_target>9999999999.9999 OR v_target<>trunc(v_target) THEN
  RAISE EXCEPTION 'Exact whole Base threshold required; no rounding' USING ERRCODE='22023'; END IF;
 -- The item SHARE lock remains held while the existing authority locks the balance,
 -- checks expected threshold, mutates and emits the existing transactional events.
 RETURN public.set_super_admin_inventory_minimum_threshold(p_branch_id,p_inventory_item_id,
  p_expected_minimum_threshold,v_target);
END $f$;
REVOKE ALL ON FUNCTION public.set_super_admin_inventory_threshold_unit(uuid,uuid,numeric,public.inventory_unit,numeric,public.inventory_unit,public.inventory_unit,numeric)
 FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.set_super_admin_inventory_threshold_unit(uuid,uuid,numeric,public.inventory_unit,numeric,public.inventory_unit,public.inventory_unit,numeric)
 TO authenticated;
-- Owner retains authority for the wrapper; callers cannot bypass selected units.
REVOKE EXECUTE ON FUNCTION public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)
 FROM PUBLIC,anon,authenticated,service_role,postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.mr03_threshold_memberships LOOP
  IF r.set_option IS NULL THEN
   EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN
   EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname);
  END IF;
 END LOOP;
END $restore$;
COMMIT;
