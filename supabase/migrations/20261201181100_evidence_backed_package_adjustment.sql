-- Correction #2: explicitly verified package evidence with a manual adjustment.
-- Only this new entry point can preserve verification through an adjustment.
-- Ordinary adjustments keep the existing conservative Unverified behavior.
-- Production execution is forbidden until architecture and disposable QA approval.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='45s';

DO $preflight$
BEGIN
 IF current_user <> 'postgres'
 OR to_regprocedure('public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text)') IS NULL
 OR to_regprocedure('public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid)') IS NULL
 OR to_regrole('swiftpress_super_admin_inventory_owner') IS NULL
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
      WHERE oid=to_regprocedure('public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid)'))
      IS DISTINCT FROM 'swiftpress_super_admin_inventory_owner'
 OR to_regprocedure('public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)') IS NOT NULL
 OR NOT has_function_privilege('swiftpress_super_admin_inventory_owner',
   'public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'Package adjustment prerequisite mismatch; stop for Architecture review' USING ERRCODE='55000'; END IF;
END $preflight$;

-- No broad service privileges. Only the existing dedicated package owner
-- receives permission to invoke the already protected physical adjustment.
GRANT EXECUTE ON FUNCTION public.adjust_physical_inventory_unit(
 uuid,uuid,public.inventory_unit,numeric,uuid,text,text) TO swiftpress_super_admin_inventory_owner;
GRANT swiftpress_super_admin_inventory_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;

CREATE FUNCTION public.adjust_inventory_with_package_evidence(
 p_branch uuid,p_item uuid,p_unit public.inventory_unit,p_quantity numeric,
 p_request uuid,p_reason text,p_direction text,p_expected_balance numeric,
 p_expected_version bigint,p_packages jsonb,p_evidence text,p_reconciliation_request uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $adjust$
DECLARE s swiftpress_inventory_packages.scopes%ROWTYPE;
 i record; conversion numeric; delta numeric; target_balance numeric;
 adjustment jsonb; reconciliation jsonb; already_done boolean:=false;
BEGIN
 IF NOT public.is_super_admin() THEN
   RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_branch IS NULL OR p_item IS NULL OR p_request IS NULL OR p_reconciliation_request IS NULL
 OR p_request=p_reconciliation_request OR p_expected_version IS NULL OR p_expected_version<0
 OR p_expected_balance IS NULL OR p_expected_balance<0 OR p_expected_balance>9999999999.9999
 OR p_quantity IS NULL OR p_quantity<>trunc(p_quantity) OR p_quantity<=0 OR p_quantity>9999999999
 OR p_direction NOT IN ('increase','decrease') OR p_direction IS NULL
 OR p_reason IS NULL OR btrim(p_reason)='' OR char_length(btrim(p_reason))>200
 OR p_evidence IS NULL OR btrim(p_evidence)='' OR char_length(p_evidence)>2000
 OR jsonb_typeof(p_packages) IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Explicit adjustment and package evidence required' USING ERRCODE='22023'; END IF;
 -- The existing reconciliation RPC validates every group, original capacity,
 -- package unit, remaining count, precise total and immutable evidence record.
 -- A successful prior reconciliation permits idempotent replay of exactly
 -- the same original operation; its own protected RPC checks payload identity.
 SELECT EXISTS(SELECT 1 FROM swiftpress_inventory_packages.reconciliations
   WHERE id=p_reconciliation_request) INTO already_done;

 PERFORM public.swiftpress_mr03_lock_restock_item_unit(p_item);
 SELECT base_unit,reporting_unit,units_per_reporting_unit,is_active INTO i
   FROM public.inventory_items WHERE id=p_item;
 IF NOT FOUND OR NOT i.is_active OR NOT swiftpress_inventory_packages.supports(p_item)
   OR swiftpress_inventory_packages.photo_supports(p_item)
   OR i.reporting_unit IS NULL OR i.reporting_unit=i.base_unit THEN
   RAISE EXCEPTION 'Eligible packaged inventory required' USING ERRCODE='P0002'; END IF;
 IF p_unit IS DISTINCT FROM i.base_unit AND p_unit IS DISTINCT FROM i.reporting_unit THEN
   RAISE EXCEPTION 'Adjustment unit changed' USING ERRCODE='PT409'; END IF;
 conversion:=CASE WHEN p_unit=i.base_unit THEN 1 ELSE i.units_per_reporting_unit END;
 delta:=p_quantity*conversion*CASE WHEN p_direction='decrease' THEN -1 ELSE 1 END;
 target_balance:=p_expected_balance+delta;
 IF conversion IS NULL OR conversion<=0 OR delta<>round(delta,4)
 OR (i.base_unit NOT IN ('meter','milliliter') AND delta<>trunc(delta))
 OR target_balance<0 OR target_balance>9999999999.9999 THEN
   RAISE EXCEPTION 'Invalid exact adjustment conversion' USING ERRCODE='22023'; END IF;

 -- Read the verified package version without locking scope ahead of the balance.
 -- The original writer takes balance then scope locks; reconciliation rechecks
 -- the version after the write, and any mismatch rolls back the whole transaction.
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes
   WHERE branch_id=p_branch AND item_id=p_item;
 IF NOT already_done AND (NOT FOUND OR NOT s.verified OR
   s.base_balance IS DISTINCT FROM p_expected_balance OR
   s.version IS DISTINCT FROM p_expected_version) THEN
   RAISE EXCEPTION 'Package inventory changed or lacks verified evidence' USING ERRCODE='PT409'; END IF;

 adjustment:=public.adjust_physical_inventory_unit(
   p_branch,p_item,p_unit,p_quantity,p_request,p_reason,p_direction);
 IF (adjustment->>'quantity_on_hand')::numeric IS DISTINCT FROM target_balance THEN
   RAISE EXCEPTION 'Adjusted balance differs from verified target' USING ERRCODE='PT409'; END IF;

 reconciliation:=public.reconcile_inventory_packages(p_branch,p_item,target_balance,
   p_expected_version+1,p_packages,p_evidence,p_reconciliation_request);
 IF reconciliation IS NULL OR (reconciliation->>'already_applied')::boolean IS NULL THEN
   RAISE EXCEPTION 'Package reconciliation outcome unavailable' USING ERRCODE='55000'; END IF;

 RETURN jsonb_build_object('branch_id',p_branch,'inventory_item_id',p_item,
   'quantity_on_hand',target_balance,'already_applied',already_done,
   'package_verified',NOT already_done,
   'reconciliation_version',p_expected_version+2);
END $adjust$;
REVOKE ALL ON FUNCTION public.adjust_inventory_with_package_evidence(
 uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.adjust_inventory_with_package_evidence(
 uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)
 TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE')
 OR NOT has_function_privilege('authenticated',
  'public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)','EXECUTE')
 OR has_function_privilege('anon',
  'public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
  WHERE oid=to_regprocedure('public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)'))
    IS DISTINCT FROM 'swiftpress_super_admin_inventory_owner'
 THEN RAISE EXCEPTION 'Package adjustment postflight mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
COMMIT;
